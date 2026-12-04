"""Real loopback HTTP tests. Native FPC owns serving; Python is test-only."""
import concurrent.futures
import datetime
import http.client
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import time
import urllib.parse
import uuid

ROOT = Path(__file__).resolve().parents[1]
EXE = Path(os.environ.get('SHARE_STATE_TEST_EXE', ROOT / 'lib/im-chat/bin/share_state_tests.exe'))
BASE = ROOT / 'lib/im-chat' / ('fixture-' + uuid.uuid4().hex)
checks = 0


def check(value, label):
    global checks
    assert value, label
    checks += 1
    print('PASS', label, flush=True)


class Service:
    def __init__(self, folder):
        self.folder = folder
        folder.mkdir(parents=True)
        self.proc = subprocess.Popen([str(EXE), 'serve', str(folder)], cwd=ROOT,
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True, encoding='utf8')
        self.url = urllib.parse.urlsplit(self.proc.stdout.readline().strip())
        assert self.url.hostname == '127.0.0.1'
        self.auth()

    def request(self, method='GET', query='?im=chat', body=None, headers=None, path=None):
        conn = http.client.HTTPConnection(self.url.hostname, self.url.port, timeout=15)
        try:
            conn.request(method, path if path is not None else self.url.path + query,
                         body, headers or {})
            r = conn.getresponse()
            return r.status, r.read(), dict(r.getheaders())
        finally:
            conn.close()

    def auth(self):
        status, page, _ = self.request(query='')
        assert status == 200
        # Shared page always receives this token, including download-only mode.
        self.csrf = re.search(rb"setRequestHeader\('X-CSRF-Token','([a-f0-9]+)'", page)[1].decode()
        self.headers = {'Origin': 'http://' + self.url.netloc,
                        'X-CSRF-Token': self.csrf, 'Content-Type': 'application/json; charset=utf-8'}

    def post(self, name, text, **kw):
        payload = json.dumps({'name': name, 'text': text}, ensure_ascii=False).encode('utf8')
        return self.request('POST', body=payload, headers=self.headers, **kw)

    def history(self, since=0):
        status, body, headers = self.request(query='?im=chat&since=' + str(since))
        assert status == 200
        assert headers['Content-Type'] == 'application/json; charset=utf-8'
        assert headers['Cache-Control'] == 'no-store'
        return json.loads(body)

    def command(self, line):
        self.proc.stdin.write(line + '\n')
        self.proc.stdin.flush()
        response = self.proc.stdout.readline().strip()
        self.url = urllib.parse.urlsplit(response)
        assert self.url.hostname == '127.0.0.1'
        return response

    def close(self):
        if self.proc is not None:
            self.proc.communicate('quit\n', timeout=12)
            assert self.proc.returncode == 0
            self.proc = None


a = b = None
try:
    a = Service(BASE / '甲方 中文 😀')
    h = a.history()
    check(h['messages'] == [] and h['lastId'] == 0 and re.fullmatch('[a-f0-9]{32}', h['session']),
          'new session starts empty with an independent opaque identifier')
    session = h['session']
    check(session not in (a.csrf, a.url.path.strip('/')), 'session identifier is not either access credential')
    st, body, _ = a.post('小明 😀', '你好，内网聊天！\nHello LAN 👋')
    first = json.loads(body)
    check(st == 201 and first['message']['name'] == '小明 😀' and first['message']['text'] == '你好，内网聊天！\nHello LAN 👋',
          'first client publishes exact Chinese, emoji and multiline text')
    stamp = first['message']['time']
    check(re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z', stamp) and
          datetime.datetime.fromisoformat(stamp.replace('Z', '+00:00')).tzinfo is not None,
          'messages carry UTC ISO8601 timestamps with milliseconds')
    st, body, _ = a.post('IM-42AB', 'Reply from another browser')
    second = json.loads(body)
    h = a.history(first['message']['id'])
    check(st == 201 and h['messages'] == [second['message']] and h['lastId'] == second['lastId'] and h['session'] == session,
          'independent clients exchange ordered messages using the since cursor')
    check(a.history(h['lastId'])['messages'] == [], 'caught-up polling returns immediately without duplicated messages')
    check(a.history(9223372036854775807)['messages'] == [], 'a future cursor never discloses unrelated state')

    # Permission is intentionally independent of file reception.
    a.command('upload-off')
    a.auth()
    check(a.post('IM-42AB', 'chat while upload is disabled')[0] == 201,
          'download-only file mode still permits authenticated chat')
    check(a.request('PUT', query='blocked.txt', body=b'no file', headers=a.headers)[0] == 403,
          'chat permission does not silently re-enable file uploads')
    check(a.history()['session'] == session, 'live upload permission toggles preserve the chat session')

    body = b'{"name":"IM-test","text":"hello"}'
    check(a.request('POST', body=body, headers={'Content-Type': 'application/json'})[0] == 403,
          'chat POST rejects absent CSRF and origin')
    check(a.request('POST', body=body, headers={**a.headers, 'X-CSRF-Token': 'wrong'})[0] == 403,
          'chat POST rejects a mismatched CSRF token')
    check(a.request('POST', body=body, headers={**a.headers, 'Origin': 'https://evil.invalid'})[0] == 403,
          'chat POST rejects a cross-origin sender')
    check(a.request('GET', path='/old-token/?im=chat')[0] == 404,
          'legacy token paths are not aliases for root chat history')
    check(a.request('POST', body=body, headers=a.headers, path='/old-token/?im=chat')[0] == 404,
          'legacy token paths cannot publish into root chat')
    check(a.request(path=a.url.path + 'nested/?im=chat')[0] == 404,
          'chat endpoint cannot be remapped into a shared subdirectory')
    check(a.request('HEAD')[0] == 405, 'chat only exposes its documented GET and POST methods')
    for suffix in ['&since=', '&since=-1', '&since=no', '&since=9223372036854775808',
                   '&since=1&since=2', '&other=x', '&im=other']:
        check(a.request(query='?im=chat' + suffix)[0] == 400, 'invalid or ambiguous chat query is rejected: ' + suffix)
    check(a.request('POST', body=body, headers={**a.headers, 'Content-Type': 'text/plain'})[0] == 400,
          'chat requires an application/json content type')
    check(a.request('POST', body=body, headers={**a.headers, 'Transfer-Encoding': 'chunked'})[0] == 400,
          'chat rejects ambiguous transfer encoding')

    invalid = [b'', b'{', b'[]', b'null', b'{"name":1,"text":"x"}', b'{"name":"x"}',
        b'{"name":"a","name":"b","text":"x"}', body + b'{}',
        b'{"name":"x","text":"\xc0\xaf"}', b'{"name":"x","text":"\x80"}',
        b'{"name":"x","text":"\xed\xa0\x80"}', b'{"name":"x","text":"\xf4\x90\x80\x80"}',
        b'{"name":"x","text":"\\ud800"}', b'{"name":"x","text":"\\udc00"}',
        b'{"name":"x","text":"\\u0000"}']
    for i, value in enumerate(invalid):
        check(a.request('POST', body=value, headers=a.headers)[0] == 400,
              'invalid JSON, scalar or UTF8 body is rejected: ' + str(i))
    for name, text in [('', 'a'), (' \t', 'a'), ('\u3000', 'a'), ('n', ''), ('n', '\r\n\t '),
                       ('n', '\u200b\ufeff'), ('n' * 25, 'a'), ('😀' * 25, 'a'),
                       ('n', 'a' * 1001), ('n', '😀' * 1001), ('two\nnames', 'a')]:
        check(a.post(name, text)[0] == 400, 'empty, control or over-limit fields are rejected')
    check(a.post('😀' * 24, '😀' * 1000)[0] == 201, 'limits count Unicode scalar values instead of UTF8 bytes or UTF16 halves')
    escaped = json.dumps({'name': '转义 😀', 'text': '中文和 emoji 👋'}, ensure_ascii=True).encode()
    st, out, _ = a.request('POST', body=escaped, headers=a.headers)
    check(st == 201 and json.loads(out)['message']['text'] == '中文和 emoji 👋',
          'escaped Unicode and surrogate pairs round-trip as real UTF8')
    markup = '<script>alert("test")</script><img src=x onerror=alert(1)>'
    st, out, headers = a.post('IM-html', markup)
    check(st == 201 and json.loads(out)['message']['text'] == markup and headers['X-Content-Type-Options'] == 'nosniff',
          'HTML-looking messages remain literal JSON text')
    exact = body + b' ' * (8192 - len(body))
    check(a.request('POST', body=exact, headers=a.headers)[0] == 201,
          'a valid request at the exact 8 KiB limit is accepted')
    check(a.request('POST', body=exact + b' ', headers=a.headers)[0] == 413,
          'one byte above 8 KiB is rejected before body allocation')

    def publish(i):
        st, payload, _ = a.post('IM-worker' + str(i % 5), 'parallel-' + str(i))
        assert st == 201
        return json.loads(payload)['message']['id']
    before = a.history()['lastId']
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        ids = list(pool.map(publish, range(50)))
    h = a.history(before)
    check(len(set(ids)) == 50 and sorted(ids) == list(range(before + 1, before + 51)) and
          [m['id'] for m in h['messages']] == sorted(ids),
          'concurrent clients receive unique monotonic IDs and ordered snapshots without lost messages')
    for i in range(205):
        assert a.post('IM-history', 'retention-' + str(i))[0] == 201
    h = a.history()
    check(len(h['messages']) == 200 and h['messages'][0]['id'] == h['lastId'] - 199,
          'only the most recent 200 messages are retained in memory')
    check(h['messages'][-1]['text'] == 'retention-204' and h['session'] == session,
          'history trimming preserves the current session and latest message')

    b = Service(BASE / '乙方 独立')
    check(b.history()['messages'] == [] and b.history()['session'] != session,
          'another server instance has an independent history and session')
    check(b.request('POST', body=body, headers={**a.headers,'Origin':'http://'+b.url.netloc})[0] == 403, 'one server CSRF credential cannot publish into another server instance')
    old_path, old_csrf = a.url.path, a.csrf
    # An incomplete in-flight POST must be cancelled before chat is reset.
    slow = socket.create_connection((a.url.hostname, a.url.port), timeout=5)
    slow.sendall((f'POST {old_path}?im=chat HTTP/1.1\r\nHost: {a.url.netloc}\r\n'
                  f'Origin: http://{a.url.netloc}\r\nX-CSRF-Token: {old_csrf}\r\n'
                  'Content-Type: application/json\r\nContent-Length: 2000\r\n\r\n{').encode())
    started = time.monotonic()
    a.command('restart')
    slow.close()
    check(time.monotonic() - started < 4, 'restart cancels a stalled chat request without waiting for its body deadline')
    a.auth()
    h = a.history()
    check(h['messages'] == [] and h['lastId'] == 0 and h['session'] != session and a.url.path == old_path == '/',
          'stop and restart clear memory and rotate the session while preserving the direct root URL')
    check(a.request('POST',body=body,headers={**a.headers,'X-CSRF-Token':old_csrf})[0] == 403, 'restart rejects the old CSRF credential even though the root URL is unchanged')
    check(a.post('IM-new', 'new session')[0] == 201 and a.history()['lastId'] == 1,
          'new chat continues normally after cleanup')
    original_url = a.url.geturl()
    h = a.history()
    original_session, original_csrf = h['session'], a.csrf
    a.command('access-url='+original_url)
    check(a.url.geturl() == original_url and a.history() == h,
          'applying the existing direct URL keeps the listener and chat session intact')
    a.auth()
    check(a.csrf == original_csrf, 'same-URL edits never rotate the active CSRF credential')
    share_config = next((a.folder / 'state').rglob('config.json'))
    stored = json.loads(share_config.read_text(encoding='utf8'))['share']
    check('fixedAddress' not in stored and 'fixedToken' not in stored,
          'direct sharing persists no obsolete address mode or access token')
    old_headers = a.headers.copy()
    a.command('restart')
    a.auth()
    h = a.history()
    check(a.url.geturl() == original_url and h['messages'] == [] and h['lastId'] == 0 and h['session'] != original_session,
          'stop/start keeps the direct URL but resets transient chat and rotates the session')
    check(a.csrf != original_csrf and a.request('POST', body=body, headers=old_headers)[0] == 403,
          'the same root URL never preserves a stale session CSRF credential')
    original_session, original_csrf = h['session'], a.csrf
    a.command('recreate')
    a.auth()
    h = a.history()
    check(a.url.geturl() == original_url and h['messages'] == [] and h['session'] != original_session and a.csrf != original_csrf,
          'reconstructing the service preserves the root URL with fresh CSRF and chat state')
    check(a.post('IM-root', 'direct address survives restart')[0] == 201,
          'chat publishing works after a direct-root service reconstruction')
    a.command('stop')
    check(a.url.geturl() == original_url, 'stopped service still previews its configured direct URL')
    a.command('start')
    a.auth()
    check(a.url.geturl() == original_url and a.history()['messages'] == [],
          'starting a stopped listener preserves its direct URL and clears chat')
    configs = list(BASE.rglob('config.json'))
    check(configs and all(b'retention-' not in p.read_bytes() and b'parallel-' not in p.read_bytes()
                         and b'new session' not in p.read_bytes() and b'direct address survives restart' not in p.read_bytes() for p in configs),
          'chat messages are never written into persistent user configuration')
    print('PASS', checks, 'real native IM chat HTTP checks', flush=True)
finally:
    if b is not None:
        b.close()
    if a is not None:
        a.close()
