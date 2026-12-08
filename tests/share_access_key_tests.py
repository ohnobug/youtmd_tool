"""Exercise access keys through the real native HTTP server; no user data."""
import http.client
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.parse
import uuid

root = Path(__file__).resolve().parents[1]
folder = root / 'lib' / 'tests' / ('share-key-' + uuid.uuid4().hex)
folder.mkdir(parents=True)
(folder / 'sub').mkdir()
(folder / 'sub' / 'sample.txt').write_text('original content', encoding='utf-8')
exe = Path(os.environ.get('SHARE_STATE_TEST_EXE', root / 'lib/test-bin/share_state_tests.exe'))
probe = subprocess.Popen([str(exe), 'serve', str(folder)], cwd=root,
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding='utf-8')
checks = 0

def check(condition, name):
    global checks
    assert condition, name
    checks += 1
    print('PASS', name, flush=True)

def command(value):
    probe.stdin.write(value + '\n')
    probe.stdin.flush()
    return probe.stdout.readline().strip()

def request(path, method='GET', body=None, headers=None):
    conn = http.client.HTTPConnection(endpoint.hostname, endpoint.port, timeout=5)
    try:
        conn.request(method, path, body, headers or {})
        response = conn.getresponse()
        return response.status, response.read()
    finally:
        conn.close()

try:
    endpoint = urllib.parse.urlsplit(probe.stdout.readline().strip())
    base = f'http://{endpoint.netloc}'
    check(request('/')[0] == 200, 'empty key retains the existing root endpoint')
    key = 'Meeting-09_Ab.~'
    url = base + '/' + key + '/'
    check(command('access-url=' + url) == url, 'editing URL applies a custom case-sensitive key')
    check(request('/')[0] == 404 and request('/wrong/')[0] == 404,
          'root and wrong key cannot bypass the configured access path')
    check(request('/' + key.lower() + '/')[0] == 404, 'key comparison is case sensitive')
    status, page = request('/' + key + '/')
    check(status == 200 and f'/{key}/sub/'.encode() in page, 'directory links keep the access prefix')
    csrf = re.search(rb"setRequestHeader\('X-CSRF-Token','([a-f0-9]+)'", page)[1].decode()
    headers = {'X-CSRF-Token': csrf, 'Origin': base}
    check(request('/' + key + '/sub/sample.txt') == (200, b'original content'),
          'native download resolves the path after the key')
    check(request('/' + key + '/sub/?im=qrcode')[0] == 200,
          'subdirectory QR generation remains available under the request key')
    check(request('/' + key + '/sub/%2e%2e/%2e%2e/outside.txt')[0] == 403,
          'key routing does not weaken directory traversal checks')
    check(request('/' + key + '/sent.txt', 'PUT', b'test upload', headers)[0] == 201,
          'upload uses the same access prefix and CSRF policy')
    message = json.dumps({'name': 'test guest', 'text': 'retained message'}).encode()
    chat_headers = {**headers, 'Content-Type': 'application/json'}
    check(request('/' + key + '/?im=chat&since=0', 'POST', message, chat_headers)[0] == 201,
          'native IM accepts text at the keyed service root')
    new_url = base + '/next-key/'
    check(command('access-url=' + new_url) == new_url, 'active key changes keep the same socket endpoint')
    check(request('/' + key + '/')[0] == 404, 'the previous key stops authorizing new requests')
    check(b'retained message' in request('/next-key/?im=chat&since=0')[1],
          'a key-only change preserves the running chat session')
    check(request('/next-key/sent.txt') == (200, b'test upload'), 'key changes preserve uploaded files')
    for bad in ['.', '..', 'a/b', 'a%2fb', 'a?x=1', 'a#x', 'a\\b', 'x' * 65, '/', 'bad key']:
        check(command('access-url=' + base + '/' + bad + '/').startswith('REJECTED '),
              'invalid path key is rejected without changing the active endpoint: ' + repr(bad))
    check(request('/next-key/')[0] == 200, 'invalid edits leave the existing listener usable')
    check(command('recreate') == new_url and request('/next-key/')[0] == 200,
          'recreating the service restores the key and enabled state from JSON')
    check(command('access-url=' + base + '/') == base + '/', 'clearing the key restores root access')
    check(request('/')[0] == 200, 'the root endpoint works after clearing the key')
    check((folder / 'sent.txt').read_bytes() == b'test upload', 'all configuration changes preserve user files')
    print(f'PASS {checks} native access-key checks')
finally:
    probe.communicate('quit\n', timeout=12)
    assert probe.returncode == 0
