"""Loopback-only direct-root address and chat-file regression against native FPC."""
import concurrent.futures
import ctypes
import hashlib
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
EXE = Path(os.environ.get('SHARE_STATE_TEST_EXE', ROOT / 'lib/share-direct/bin/share_state_tests.exe'))
FOLDER = ROOT / 'lib/share-direct' / ('http-fixture-' + uuid.uuid4().hex)
FOLDER.mkdir(parents=True)
checks = 0
proc = None


def check(ok, label):
    global checks
    assert ok, label
    checks += 1
    print('PASS', label, flush=True)


def request(method='GET', suffix='', body=None, headers=None, absolute=None):
    conn = http.client.HTTPConnection(url.hostname, url.port, timeout=12)
    try:
        conn.request(method, absolute if absolute is not None else url.path + suffix,
                     body=body, headers=headers or {})
        r = conn.getresponse()
        return r.status, r.read(), dict(r.getheaders())
    finally:
        conn.close()


def command(value):
    global url
    proc.stdin.write(value + '\n')
    proc.stdin.flush()
    answer = proc.stdout.readline().strip()
    if answer.startswith('http://'):
        url = urllib.parse.urlsplit(answer)
    return answer


def state():
    return json.loads(command('state'))


def auth():
    status, body, _ = request()
    assert status == 200
    matches = re.findall(rb"setRequestHeader\('X-CSRF-Token','([a-f0-9]{32})'", body)
    if matches:
        csrf = matches[0].decode()
    else:
        matches = set(re.findall(rb'[a-f0-9]{32}', body)) - {url.path.strip('/').encode()}
        assert len(matches) == 1
        csrf = matches.pop().decode()
    return {'Origin': 'http://' + url.netloc, 'X-CSRF-Token': csrf}


def history():
    status, payload, _ = request(suffix='?im=chat')
    assert status == 200
    return json.loads(payload)


def attachment_suffix(name, nickname='发送者 👋'):
    return urllib.parse.quote(name, safe='') + '?im=attachment&name=' + urllib.parse.quote(nickname, safe='')


def upload(name, data, nickname='发送者 👋', custom_headers=None):
    return request('PUT', attachment_suffix(name, nickname), data,
                   headers if custom_headers is None else custom_headers)


def partial(name, data, nickname='发送者 👋', as_attachment=True):
    before = set(FOLDER.glob('.upload-*.part'))
    s = socket.create_connection((url.hostname, url.port), timeout=8)
    suffix = attachment_suffix(name,nickname) if as_attachment else urllib.parse.quote(name,safe='')
    s.sendall((f'PUT {url.path}{suffix} HTTP/1.1\r\n'
               f'Host: {url.netloc}\r\nOrigin: http://{url.netloc}\r\n'
               f'X-CSRF-Token: {headers["X-CSRF-Token"]}\r\n'
               f'Content-Length: {len(data)}\r\n\r\n').encode() + data[:32768])
    deadline = time.monotonic() + 3
    while time.monotonic() < deadline:
        if set(FOLDER.glob('.upload-*.part')) - before:
            return s
        time.sleep(.01)
    s.close()
    raise AssertionError('Native upload staging did not start')


def finish_partial(s, data):
    try:
        s.sendall(data[32768:])
        r = http.client.HTTPResponse(s)
        r.begin()
        return r.status, r.read()
    finally:
        s.close()


def wait_no_parts():
    deadline = time.monotonic() + 4
    while time.monotonic() < deadline and list(FOLDER.glob('.upload-*.part')):
        time.sleep(.02)
    assert not list(FOLDER.glob('.upload-*.part'))


def decode_qr_svg(svg):
    # Decode the actual endpoint's numeric SVG modules with the independent
    # quirc backend. No browser, desktop or arbitrary URL is accessed.
    side = int(re.search(rb'viewBox="0 0 (\d+) \d+"', svg)[1])
    points = re.findall(rb'M(\d+) (\d+)h1v1h-1z', svg)
    assert points and side < 200
    class Point(ctypes.Structure):
        _fields_ = [('x',ctypes.c_int),('y',ctypes.c_int)]
    class Code(ctypes.Structure):
        _fields_ = [('corners',Point*4),('size',ctypes.c_int),('bitmap',ctypes.c_ubyte*3917)]
    class Data(ctypes.Structure):
        _fields_ = [('version',ctypes.c_int),('ecc',ctypes.c_int),('mask',ctypes.c_int),('type',ctypes.c_int),
                    ('payload',ctypes.c_ubyte*8896),('length',ctypes.c_int),('eci',ctypes.c_uint32)]
    api = ctypes.CDLL(str(ROOT/'runtime/qr/QRCodeNative.dll'))
    api.quirc_new.restype = ctypes.c_void_p
    api.quirc_destroy.argtypes = [ctypes.c_void_p]
    api.quirc_resize.argtypes = [ctypes.c_void_p,ctypes.c_int,ctypes.c_int]
    api.quirc_begin.argtypes = [ctypes.c_void_p,ctypes.c_void_p,ctypes.c_void_p]
    api.quirc_begin.restype = ctypes.c_void_p
    api.quirc_end.argtypes = [ctypes.c_void_p]
    api.quirc_count.argtypes = [ctypes.c_void_p]
    api.quirc_extract.argtypes = [ctypes.c_void_p,ctypes.c_int,ctypes.POINTER(Code)]
    api.quirc_decode.argtypes = [ctypes.POINTER(Code),ctypes.POINTER(Data)]
    assert api.owc_qr_code_size() == ctypes.sizeof(Code) and api.owc_qr_data_size() == ctypes.sizeof(Data)
    q = api.quirc_new()
    assert q
    try:
        width = side*6
        assert api.quirc_resize(q,width,width) == 0
        pixels = api.quirc_begin(q,None,None)
        ctypes.memset(pixels,255,width*width)
        for x,y in points:
            x,y = int(x)*6,int(y)*6
            for row in range(6):
                ctypes.memset(pixels+(y+row)*width+x,0,6)
        api.quirc_end(q)
        assert api.quirc_count(q) > 0
        code,data = Code(),Data()
        api.quirc_extract(q,0,ctypes.byref(code))
        assert api.quirc_decode(ctypes.byref(code),ctypes.byref(data)) == 0
        return bytes(data.payload[:data.length]).decode('utf8')
    finally:
        api.quirc_destroy(q)


try:
    proc = subprocess.Popen([str(EXE), 'serve', str(FOLDER)], cwd=ROOT,
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding='utf8')
    url = urllib.parse.urlsplit(proc.stdout.readline().strip())
    assert url.hostname == '127.0.0.1'
    headers = auth()
    base_state = state()
    before = history()
    check(before['uploadAllowed'] is True, 'chat polling exposes the real initial upload permission')
    check(url.path == '/' and request()[0] == 200, 'file sharing opens directly at the root without a path credential')
    before = history()
    command('access-url='+url.geturl())
    check(state() == base_state and history() == before and auth() == headers, 'applying the existing complete URL keeps listener, chat and CSRF intact')
    status,svg,svg_headers = request(suffix='?im=qrcode')
    check(status == 200 and svg_headers['Content-Type'] == 'image/svg+xml; charset=utf-8' and svg_headers['Cache-Control'] == 'no-store', 'the authenticated current-page QR endpoint returns noncached SVG')
    check(decode_qr_svg(svg) == url.geturl(), 'the actual root SVG decodes to the currently applied service URL')
    dirname = '子目录 & 😀';(FOLDER/dirname).mkdir()
    relative = urllib.parse.quote(dirname,safe='')+'/'
    status,svg,_ = request(suffix=relative+'?im=qrcode',headers={'Host':'evil.invalid'})
    check(status == 200 and decode_qr_svg(svg) == url.geturl()+relative, 'nested Unicode QR links encode the real directory and ignore a malicious Host header')
    check(b'<script' not in svg and b'xlink:' not in svg and b'evil.invalid' not in svg, 'QR SVG contains numeric modules without injected text or external content')
    for suffix in ['?im=qrcode&url=https://evil.invalid','?im=qrcode&text=payload','?im=qrcode&im=qrcode']:
        check(request(suffix=suffix)[0] == 400, 'QR generation refuses extra or ambiguous user-controlled encoding parameters')
    check(request(absolute='/wrong-path/?im=qrcode')[0] == 404, 'QR generation requires an actual shared directory rather than a legacy URL prefix')
    check(request(suffix='missing-folder/?im=qrcode')[0] == 404, 'QR generation refuses nonexistent directories')
    check(request('POST', '?im=qrcode', b'', headers)[0] == 405, 'QR generation is a read-only GET endpoint')

    data = bytes(range(256)) * 2400
    name = '测试附件 #1% 😀.bin'
    status, payload, response_headers = upload(name, data)
    result = json.loads(payload)
    message = result['message']
    item = message['attachment']
    check(status == 201 and message['type'] == 'file' and message['name'] == '发送者 👋' and message['text'] == '', 'one streamed upload produces a structured server-side file message')
    check(item == {'name': name, 'path': urllib.parse.quote(name, safe=''), 'size': len(data)}, 'attachment metadata contains the exact filename, encoded relative path and actual byte count')
    check(response_headers['Content-Type'] == 'application/json; charset=utf-8', 'attachment completion returns the documented JSON response')
    check((FOLDER / name).read_bytes() == data and request(suffix=item['path'])[:2] == (200, data), 'attachment bytes round-trip through native disk storage and authenticated download')
    check(request(suffix=item['path']+'?im=qrcode')[0] == 404, 'a shared file cannot masquerade as a directory QR page')
    check(history()['messages'][-1] == message, 'other clients receive the same immutable file message through polling')
    before = history()
    check(upload(name, b'overwrite')[0] == 409 and history() == before, 'duplicate filenames never overwrite files or append a misleading message')

    # An idempotent root URL edit must not interrupt an admitted upload.
    part_data = bytes(range(256)) * 4096
    s = partial('continued-file.bin', part_data)
    old = url.geturl()
    command('access-url='+old)
    status, payload = finish_partial(s, part_data)
    continued = json.loads(payload)['message']
    check(status == 201 and (FOLDER / 'continued-file.bin').read_bytes() == part_data, 'a partially received attachment continues across an unchanged URL apply')
    check(url.geturl() == old and request(suffix='?im=chat')[0] == 200, 'the direct root remains available after an unchanged address apply')
    check(request(suffix=item['path'])[:2] == (200, data) and history()['messages'][0]['attachment'] == item, 'older attachment messages stay downloadable through the direct service root')
    check(continued['attachment']['path'] == 'continued-file.bin' and result['session'] == history()['session'], 'continued upload messages contain no stale token or full external URL')

    # An already-open download also survives an idempotent URL apply.
    download_data = bytes(range(256)) * 32768
    (FOLDER / 'large-download.bin').write_bytes(download_data)
    stream = socket.create_connection((url.hostname, url.port), timeout=8)
    stream.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 32768)
    stream.sendall((f'GET {url.path}large-download.bin HTTP/1.1\r\nHost: {url.netloc}\r\n\r\n').encode())
    r = http.client.HTTPResponse(stream); r.begin()
    first = r.read(1)
    command('access-url='+url.geturl())
    received = first + r.read(); stream.close()
    check(r.status == 200 and hashlib.sha256(received).digest() == hashlib.sha256(download_data).digest(), 'an already-open download is not interrupted by an unchanged URL apply')
    check(auth() == headers, 'unchanged direct address applications never rotate CSRF credentials')

    before = history()
    s = partial('cancelled-attachment.bin', part_data)
    s.close(); wait_no_parts()
    check(not (FOLDER / 'cancelled-attachment.bin').exists() and history() == before, 'interrupted file reception deletes staging and emits no chat message')
    s = partial('revoked-attachment.bin', part_data)
    command('upload-off')
    response = http.client.HTTPResponse(s); response.begin(); response.read(); s.close(); wait_no_parts()
    check(response.status == 403 and not (FOLDER / 'revoked-attachment.bin').exists(), 'permission revocation cancels an in-flight attachment before publication')
    after = history()
    check(after['uploadAllowed'] is False and after['messages'] == before['messages'], 'polling reports revoked file permission without losing prior chat')
    check(upload('denied-file.bin', b'denied')[0] == 403, 'disabled file reception rejects new chat attachments')
    text_body = json.dumps({'name':'IM-text','text':'text remains available'}).encode()
    check(request('POST', '?im=chat', text_body, {**headers,'Content-Type':'application/json'})[0] == 201, 'text chat remains usable while file reception is disabled')
    command('upload-on')
    check(history()['uploadAllowed'] is True and upload('revoked-attachment.bin', b'fresh permit')[0] == 201, 'fresh uploads resume with a new permission generation')

    before = history()
    for bad_headers in [{}, {**headers,'X-CSRF-Token':'wrong'}, {**headers,'Origin':'https://evil.invalid'}]:
        check(upload('bad-auth.bin', b'x', custom_headers=bad_headers)[0] == 403, 'attachment publishing retains CSRF and origin checks at the direct root')
    check(request('PUT', body=b'x', headers=headers, absolute='/wrong-path/bad.bin?im=attachment&name=IM')[0] in (400,403), 'nested attachment destinations cannot publish bytes')
    for nickname in ['', ' ', '😀'*25, 'two\nnames']:
        check(upload('invalid-nickname.bin', b'x', nickname)[0] == 400, 'invalid attachment nicknames fail before creating files or messages')
    for query in ['?im=attachment', '?im=attachment&name=IM&name=other', '?im=attachment&name=IM&url=https://evil.invalid', '?im=attachment&name=%80']:
        check(request('PUT', 'invalid-query.bin'+query, b'x', headers)[0] == 400, 'unknown, ambiguous or invalid UTF8 attachment query is rejected')
    for path in ['../outside.bin', '%2e%2e/outside.bin', 'folder%2Ffile.bin', 'file%3Astream', '.hidden', 'bad%5Cname.bin']:
        check(request('PUT', path+'?im=attachment&name=IM', b'x', headers)[0] in (400,403), 'attachment path validation cannot escape or create nested shared paths')
    check(upload('too-large.bin', b'', custom_headers={**headers,'Content-Length':'104857601'})[0] == 413, 'chat attachment size limit is exactly the existing 100 MiB policy')
    for forged in [
        {'name':'IM','text':'','attachment':{'name':'fake','path':'https://evil.invalid','size':1}},
        {'name':'IM','text':'','type':'file','attachment':{'path':'../outside'}},
        {'name':'IM','text':{'type':'file','attachment':{'path':'secret'}}},
    ]:
        check(request('POST','?im=chat',json.dumps(forged).encode(),{**headers,'Content-Type':'application/json'})[0] == 400, 'chat JSON cannot forge file references, external URLs or structured attachment messages')
    check(history() == before, 'all rejected attachment requests leave history and permission state unchanged')
    check(upload('empty-file.txt', b'')[0] == 201 and (FOLDER/'empty-file.txt').stat().st_size == 0, 'an empty real file is supported without a base64 or JSON body')

    def send_file(i):
        st, body, _ = upload('parallel-'+str(i)+'.bin', ('payload-'+str(i)).encode(), 'IM-'+str(i))
        assert st == 201
        return json.loads(body)['message']
    before_id = history()['lastId']
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        messages = list(pool.map(send_file, range(16)))
    check(sorted(m['id'] for m in messages) == list(range(before_id+1,before_id+17)), 'parallel streamed attachments append unique gap-free chat IDs')
    check(all((FOLDER/m['attachment']['name']).stat().st_size == m['attachment']['size'] for m in messages), 'concurrent file metadata is generated from each completed native write')

    config = next((FOLDER/'state').rglob('config.json'))
    # Successful responses may precede their finally/journal cleanup by one
    # scheduling slice. Wait for those real workers before blocking the store.
    deadline = time.monotonic() + 4
    settled = False
    while time.monotonic() < deadline:
        try:
            snapshot = json.loads(config.read_text(encoding='utf8'))
        except (OSError, json.JSONDecodeError):
            time.sleep(.02)
            continue
        if not snapshot.get('share-uploads', {}).get('files', []) and not Path(str(config)+'.tmp').exists():
            settled = True
            break
        time.sleep(.02)
    assert settled, 'native upload journals did not finish before save-failure injection'
    old_state = state();old_chat = history();old_disk = config.read_bytes()
    candidate = socket.socket()
    candidate.bind(('127.0.0.1',0)); new_port=candidate.getsockname()[1]; candidate.close()
    next_url='http://127.0.0.1:'+str(new_port)+'/'
    (Path(str(config)+'.tmp')).mkdir()
    try:
        check(command('access-url='+next_url).startswith('REJECTED '), 'endpoint persistence failure is surfaced')
        check(state() == old_state and history() == old_chat and config.read_bytes() == old_disk, 'failed address persistence changes neither live state, chat nor config.json')
    finally:
        Path(str(config)+'.tmp').rmdir()
    for bad in ['', '/', '//bad', 'https://127.0.0.1:8080/', 'http://127.0.0.1:8080/path',
                'http://example.com:8080/', 'http://127.0.0.1:8080/?x=1', 'http://u@127.0.0.1:8080/',
                'http://127.0.0.1:8080/#f', 'http://203.0.113.1:8080/']:
        check(command('access-url='+bad).startswith('REJECTED ') and state() == old_state and config.read_bytes() == old_disk, 'invalid editable address is atomic and leaves the prior state intact')
    busy=socket.socket();busy.bind(('127.0.0.1',0));busy.listen();busy_port=busy.getsockname()[1]
    try:
        check(command('access-url=http://127.0.0.1:'+str(busy_port)+'/').startswith('REJECTED ') and state() == old_state and history() == old_chat, 'an occupied replacement endpoint preserves the active listener and chat')
    finally:
        busy.close()
    old_origin = 'http://'+url.netloc
    old_endpoint = (url.hostname,url.port)
    check(command('access-url='+next_url)==next_url and url.path=='/', 'a valid complete URL commits the replacement root listener')
    headers = auth()
    check(history()['messages']==[] and history()['session']!=old_chat['session'], 'an actual endpoint replacement starts a fresh independent chat session')
    try:
        socket.create_connection(old_endpoint,timeout=1).close()
    except OSError:
        pass
    else:
        raise AssertionError('old listener remained active after endpoint replacement')
    check(request('PUT','old-origin.bin',b'no',{**headers,'Origin':old_origin})[0]==403, 'the replaced service rejects requests bearing its old origin')
    stable_url=url.geturl(); session=history()['session']
    command('recreate');headers = auth()
    check(url.geturl() == stable_url and history()['session'] != session, 'root addresses survive object reconstruction while service sessions still rotate')
    check(history()['messages'] == [] and request(suffix=item['path'])[:2] == (200,data), 'chat remains transient while uploaded files remain available after service restart')
    request('POST','?im=chat',json.dumps({'name':'IM-retain','text':'keep history across chat switches'}).encode(),{**headers,'Content-Type':'application/json'})
    assert upload('retained-chat-file.txt',b'retained bytes')[0] == 201
    saved = history();saved_state = state();saved_headers = headers.copy()
    check(saved['chatEnabled'] is True, 'chat starts enabled for existing configurations')
    plain = partial('ordinary-during-chat-off.bin',part_data,as_attachment=False)
    chat_file = partial('attachment-during-chat-off.bin',part_data)
    command('chat-off')
    hidden = history();hidden_state = state()
    check(hidden['chatEnabled'] is False and hidden['messages'] == [] and hidden['lastId'] == saved['lastId'] and hidden['session'] == saved['session'] and hidden['uploadAllowed'] is True, 'disabled chat exposes only unchanged control metadata and no messages')
    check({k:v for k,v in hidden_state.items() if k!='chatEnabled'} == {k:v for k,v in saved_state.items() if k!='chatEnabled'} and auth() == saved_headers, 'chat permission changes neither listener, path, CSRF nor ordinary file settings')
    status,payload = finish_partial(plain,part_data)
    denied = http.client.HTTPResponse(chat_file);denied.begin();denied.read();chat_file.close();wait_no_parts()
    check(status == 201 and (FOLDER/'ordinary-during-chat-off.bin').read_bytes() == part_data, 'disabling chat never aborts an already-admitted ordinary file upload')
    check(denied.status == 403 and not (FOLDER/'attachment-during-chat-off.bin').exists(), 'disabling chat revokes its in-flight attachment generation before publication')
    check(request('POST','?im=chat',text_body,{**headers,'Content-Type':'application/json'})[0] == 403 and upload('new-while-chat-off.bin',b'no')[0] == 403, 'disabled chat rejects both new text and new attachment messages')
    check(request()[0] == 200 and request(suffix=item['path'])[:2] == (200,data) and request(suffix='?im=qrcode')[0] == 200, 'file browsing, downloading and page QR remain available while chat is disabled')
    check(b'data-chat-enabled="false"' in request()[1], 'the first HTML response includes the disabled chat state')
    command('upload-off');command('upload-on');command('access-url='+url.geturl())
    check(history()['chatEnabled'] is False, 'other configuration saves cannot discard the disabled chat flag')
    command('chat-on')
    check(history() == saved and auth() == saved_headers, 'reenabling chat restores exactly the retained messages and session without inventing an ordinary-upload message')
    chat_file = partial('cannot-revive-chat-epoch.bin',part_data)
    command('chat-off');command('chat-on')
    try:
        chat_file.sendall(part_data[32768:])
    except OSError:
        pass
    denied = http.client.HTTPResponse(chat_file);denied.begin();denied.read();chat_file.close();wait_no_parts()
    check(denied.status == 403 and not (FOLDER/'cannot-revive-chat-epoch.bin').exists() and history() == saved, 'reenabling chat cannot revive a revoked older attachment permit')
    slow_text = socket.create_connection((url.hostname,url.port),timeout=8)
    post = json.dumps({'name':'IM-delayed','text':'no delayed publish'}).encode()
    slow_text.sendall((f'POST {url.path}?im=chat HTTP/1.1\r\nHost: {url.netloc}\r\nOrigin: http://{url.netloc}\r\nX-CSRF-Token: {headers["X-CSRF-Token"]}\r\nContent-Type: application/json\r\nContent-Length: {len(post)}\r\n\r\n').encode()+post[:1])
    time.sleep(.05);command('chat-off')
    rejected = http.client.HTTPResponse(slow_text);rejected.begin();rejected.read();slow_text.close()
    check(rejected.status == 403 and history()['lastId'] == saved['lastId'], 'a partially received text request cannot publish after chat is disabled')
    command('recreate');headers = auth()
    check(history()['chatEnabled'] is False and history()['messages'] == [] and state()['chatEnabled'] is False, 'chat permission persists across complete service reconstruction')
    command('chat-on')
    check(history()['chatEnabled'] is True and request('POST','?im=chat',text_body,{**headers,'Content-Type':'application/json'})[0] == 201, 'chat can be enabled again normally after restart')
    print('PASS', checks, 'native editable-address and chat-attachment HTTP checks', flush=True)
finally:
    if proc is not None:
        proc.communicate('quit\n', timeout=15)
        assert proc.returncode == 0
