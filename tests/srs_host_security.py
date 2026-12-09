"""Real native SRS lifecycle/security checks, using ONLY a synthetic-capture DLL.

Build DesktopLive.lpr with -dOWC_SYNTHETIC_CAPTURE into an isolated FU/FE, then
set OWC_TEST_DLL to that DLL. No desktop capture or user program is started.
"""
import ctypes
from concurrent.futures import ThreadPoolExecutor
import http.client
import json
import os
from pathlib import Path
import re
import shutil
import socket
import tempfile
import time
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
DLL = Path(os.environ.get('OWC_TEST_DLL', ROOT / 'lib/srs-host/synthetic-bin/DesktopLive.dll'))
lib = ctypes.WinDLL(str(DLL.resolve()))
lib.Live_Start.argtypes = [ctypes.c_wchar_p]
lib.Live_Start.restype = ctypes.c_int
lib.Live_GetInfo.argtypes = [ctypes.c_wchar_p, ctypes.c_uint]
lib.Live_GetInfo.restype = ctypes.c_uint
checks = 0


def check(value, name):
    global checks
    assert value, name
    checks += 1
    print('PASS', name, flush=True)


def info():
    buffer = ctypes.create_unicode_buffer(20000)
    lib.Live_GetInfo(buffer, len(buffer))
    return json.loads(buffer.value)


def request(port, path, method='GET', body=b'', headers=None):
    client = http.client.HTTPConnection('127.0.0.1', port, timeout=5)
    try:
        client.request(method, path, body, headers or {})
        response = client.getresponse()
        return response.status, response.read(), dict(response.getheaders())
    finally:
        client.close()


def wait_ready():
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        state = lib.Live_Poll()
        if state == 2:
            return info()
        assert state >= 0, info().get('error', 'native startup failed')
        time.sleep(.1)
    raise AssertionError('SRS startup timeout')


def port_closed(port, host='127.0.0.1'):
    with socket.socket() as sock:
        sock.settimeout(.5)
        return sock.connect_ex((host, port)) != 0


def process_gone(pid):
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    kernel.OpenProcess.argtypes = [ctypes.c_uint, ctypes.c_int, ctypes.c_uint]
    kernel.OpenProcess.restype = ctypes.c_void_p
    kernel.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_uint]
    kernel.CloseHandle.argtypes = [ctypes.c_void_p]
    handle = kernel.OpenProcess(0x100000, 0, pid)
    if not handle:
        return True
    try:
        return kernel.WaitForSingleObject(handle, 2000) == 0
    finally:
        kernel.CloseHandle(handle)


check(info().get('captureSource') == 'synthetic', 'DLL verifies synthetic capture before Live_Start')
work = ROOT / 'lib/srs-host'
work.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='中文 便携 SRS-', dir=work) as directory:
    base = Path(directory)
    native = base / '软件 目录'
    (native / 'runtime/live').mkdir(parents=True)
    (native / 'web').mkdir()
    for name in ('srs.exe',):
        shutil.copy2(ROOT / 'runtime/live' / name, native / 'runtime/live' / name)
    for name in ('viewer.html', 'reader.js', 'control.js', 'remote-files.js', 'viewer-dock.js', 'viewer-i18n.js'):
        shutil.copy2(ROOT / 'web' / name, native / 'web' / name)
    session = base / '直播 会话'
    config = dict(root=str(native), session=str(session), left=0, top=0,
                  width=320, height=180, fps=10, quality=70, port=18777, maxViewers=2)
    try:
        previous_srs = {name: os.environ.get(name) for name in ('SRS_HTTP_API_AUTH_ENABLED', 'SRS_ENV_ONLY')}
        os.environ['SRS_HTTP_API_AUTH_ENABLED'] = 'off'
        os.environ['SRS_ENV_ONLY'] = 'on'
        try:
            check(lib.Live_Start(json.dumps(config)) == 1, 'escaped Unicode portable root and session start')
        finally:
            for name, value in previous_srs.items():
                if value is None:
                    os.environ.pop(name, None)
                else:
                    os.environ[name] = value
        data = wait_ready()
        check(data['server'] == 'SRS' and data['state'] == 2, 'real native RTMP publishes into SRS')
        check(len(data['processes']) == 1 and data['httpServer']=='Free Pascal native', 'only SRS is external; HTTP is native Free Pascal')
        check(not (native / 'runtime/live/mediamtx.exe').exists(), 'portable fixture contains no MediaMTX')
        public = urlsplit(data['urls'][-1])
        check(public.path == '/', 'an absent public access key stays empty and advertises the root viewer')
        token = public.path.strip('/')
        prefix = public.path
        port = public.port
        conf = (session / 'srs.conf').read_text(encoding='utf-8-sig')
        api = int(re.search(r'http_api\s*\{\s*enabled on; listen 127\.0\.0\.1:(\d+)', conf)[1])
        rtmp = int(re.search(r'rtmp\s*\{ listen 127\.0\.0\.1:(\d+)', conf)[1])
        secret = re.search(r'auth \{ enabled on; type bearer; token ([A-Fa-f0-9]+);', conf)[1]
        hook = urlsplit(re.search(r'on_publish (http://[^;]+);', conf)[1])
        auth = {'Authorization': 'Bearer ' + secret}
        check(request(api, '/api/v1/versions')[0] == 401, 'local SRS API rejects unauthenticated requests')
        check(request(api, '/api/v1/versions', headers=auth)[0] == 200, 'private bearer authenticates management probes')
        private_streams = json.loads(request(api, '/api/v1/streams/', headers=auth)[1]).get('streams', [])
        internal_token = next(stream['name'] for stream in private_streams if stream.get('app') == 'live')
        check(bool(internal_token) and internal_token != token, 'private ingest token stays distinct from the public root or custom key')
        check(request(api, '/rtc/v1/whep/?app=live&stream=' + token, 'POST', b'v=0', {'Content-Type': 'application/sdp'})[0] == 401,
              'direct local WHEP also requires private API bearer')
        addresses = set(socket.gethostbyname_ex(socket.gethostname())[2]) - {'127.0.0.1'}
        for address in addresses:
            check(port_closed(api, address) and port_closed(rtmp, address), 'API and RTMP listeners bind only loopback')
        for path in ('/api/v1/versions', '/rtc/v1/whep/', '/wrong-token/', prefix + 'srs.conf', hook.path,
                     prefix + '../srs.conf', prefix + '%2e%2e%5csrs.conf'):
            check(request(port, path)[0] in (400, 403, 404), 'public listener denies management, hooks or unlisted paths')
        endpoint = prefix + 'whep?app=live&stream=' + token
        check(request(port, endpoint)[0] == 405, 'public WHEP rejects GET')
        check(request(port, prefix + 'whep?app=other&stream=' + token, 'POST', b'v=0', {'Content-Type': 'application/sdp'})[0] == 403,
              'gateway rejects a different app')
        check(request(port, prefix + 'whep?app=live&stream=wrong', 'POST', b'v=0', {'Content-Type': 'application/sdp'})[0] == 403,
              'gateway rejects a different stream')
        check(request(port, prefix + 'whep?app=&app=live&stream=' + token, 'POST', b'v=0', {'Content-Type': 'application/sdp'})[0] == 403,
              'gateway rejects duplicate query keys even when the first value is empty')
        check(request(port, endpoint, 'POST', b'not SDP', {'Content-Type': 'text/html'})[0] == 415,
              'gateway requires SDP content type')
        check(request(port, endpoint, 'POST', b'invalid SDP', {'Content-Type': 'application/sdp'})[0] in (400, 500),
              'invalid offer returns a real SRS failure without opening a viewer')
        check(request(port, prefix + 'session/' + '0' * 32, 'DELETE')[0] == 404, 'unknown deletion lease cannot control an SRS session')
        check(request(hook.port, '/hooks/wrong', 'POST', b'{}')[0] == 404, 'hook callback has a separate unguessable URL')
        def callback(**fields):
            values = dict(action='on_publish', app='live', stream=internal_token, client_id='test-client', ip='127.0.0.1')
            values.update(fields)
            return request(hook.port, hook.path, 'POST', json.dumps(values).encode(), {'Content-Type': 'application/json'})[0]
        check(callback(param='?user=publisher&secret=wrong') == 403, 'publisher hook refuses an invalid independent secret')
        check(callback(action='on_play', type='rtc-play', param='?app=live&stream=' + token) == 403,
              'play hook requires a live gateway-created lease')
        check(callback(action='unknown') == 403, 'unknown hook actions are rejected')
        check(request(hook.port, hook.path, 'POST', b'{broken')[0] == 403, 'malformed hook JSON is rejected safely')
        with ThreadPoolExecutor(max_workers=16) as pool:
            results = list(pool.map(lambda _: callback(param='?user=publisher&secret=wrong'), range(48)))
        check(all(code == 403 for code in results), 'concurrent native callback workers consistently reject invalid credentials')
        lib.Live_Poll()
        check(info()['viewers'] == 0, 'failed offers, API probes and callbacks do not consume viewer slots')
        with socket.create_connection(('127.0.0.1', hook.port), timeout=4) as sock:
            sock.sendall(('POST ' + hook.path + ' HTTP/1.1\r\nHost: localhost\r\nContent-Length: 1\r\nContent-Length: 1\r\n\r\n0').encode())
            check(b' 400 ' in sock.recv(1024), 'bridge rejects duplicate content lengths')
        with socket.create_connection(('127.0.0.1', hook.port), timeout=4) as sock:
            sock.sendall(('POST ' + hook.path + ' HTTP/1.1\r\nHost: localhost\r\nContent-Length: 262145\r\n\r\n').encode())
            check(b' 413 ' in sock.recv(1024), 'bridge bounds request bodies before allocation')
        with socket.create_connection(('127.0.0.1', hook.port), timeout=4) as sock:
            sock.sendall(b'GET / HTTP/1.1\r\nHost: ')
            sock.settimeout(.05)
            started = time.monotonic()
            response = b''
            while time.monotonic() - started < 4:
                try:
                    sock.sendall(b'a')
                    response += sock.recv(1024)
                except socket.timeout:
                    pass
                except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                    break
                if response:
                    break
                time.sleep(.15)
            check(b' 408 ' in response and time.monotonic() - started < 4,
                  'header timeout is a total deadline even while bytes keep arriving')
        pids = data['processes']
        stalled = [socket.create_connection(('127.0.0.1', hook.port), timeout=4) for _ in range(6)]
        try:
            for sock in stalled:
                sock.sendall(b'POST / HTTP/1.1\r\nHost: ')
            stopped_at = time.monotonic()
            lib.Live_Stop()
            check(time.monotonic() - stopped_at < 3, 'Stop interrupts pending callback workers instead of waiting for their request deadlines')
        finally:
            for sock in stalled:
                sock.close()
        check(info()['state'] == 0 and not info()['processes'], 'Stop clears native service state and PIDs')
        check(all(process_gone(pid) for pid in pids), 'Stop terminates only its own SRS process')
        check(all(port_closed(p) for p in (port, api, rtmp, hook.port)), 'Stop releases public, API, ingest and callback listeners')
        check(lib.Live_Start(json.dumps(config, ensure_ascii=False)) == 1, 'same Unicode session can restart using literal UTF-8 paths')
        again = wait_ready()
        check(urlsplit(again['urls'][-1]).path == '/', 'restart keeps the deliberately empty public key instead of generating a password')
        again_conf = (session / 'srs.conf').read_text(encoding='utf-8-sig')
        again_api = int(re.search(r'http_api\s*\{\s*enabled on; listen 127\.0\.0\.1:(\d+)', again_conf)[1])
        again_secret = re.search(r'auth \{ enabled on; type bearer; token ([A-Fa-f0-9]+);', again_conf)[1]
        again_streams = json.loads(request(again_api, '/api/v1/streams/', headers={'Authorization': 'Bearer ' + again_secret})[1]).get('streams', [])
        again_token = next(stream['name'] for stream in again_streams if stream.get('app') == 'live')
        check(again_token != internal_token and again_secret != secret, 'restarting root publication still rotates private ingest and API secrets')
        lib.Live_Stop()
        missing = dict(config, root=str(base / 'missing component'), session=str(base / 'failure'))
        check(lib.Live_Start(json.dumps(missing)) == 0, 'missing native service component reports start failure')
        check(info()['state'] == -1 and not info()['processes'], 'failed startup leaves no child process or running state')
        lib.Live_Stop(); lib.Live_Stop()
        check(info()['state'] == 0, 'Stop remains idempotent after failed startup')
    finally:
        remaining = info().get('processes', [])
        lib.Live_Stop()
        for pid in remaining:
            assert process_gone(pid), 'test-owned child process failed to stop'
        # Windows can briefly retain the just-terminated executable's image
        # section even after its process object has signalled termination.
        time.sleep(.2)
print(f'PASS {checks} native SRS host security and lifecycle checks')
