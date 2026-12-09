"""HTTP integration against the real Pascal service; Python is test-only."""
import concurrent.futures
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import threading
import time
import urllib.parse
import uuid

root = Path(__file__).resolve().parents[1]
default_probe = root / 'lib' / 'test-bin' / 'share_state_tests.exe'
if not default_probe.exists():
    default_probe = root / 'bin' / 'share_state_tests.exe'
probe_path = Path(os.environ.get('SHARE_STATE_TEST_EXE', default_probe))
folder = root / 'lib' / 'tests' / ('share-http-' + uuid.uuid4().hex)
folder.mkdir(parents=True)
probe = None
u = None

def launch():
    global probe, u
    probe = subprocess.Popen([str(probe_path), 'serve', str(folder)],
                             cwd=root, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             text=True, encoding='utf-8')
    line = probe.stdout.readline().strip()
    assert line.startswith('http://127.0.0.1:'), line
    u = urllib.parse.urlsplit(line)

def command(value):
    global u
    probe.stdin.write(value + '\n')
    probe.stdin.flush()
    response = probe.stdout.readline().strip()
    if response.startswith('http://'):
        u = urllib.parse.urlsplit(response)
    return response

def stop():
    global probe
    if probe is not None:
        probe.communicate('quit\n', timeout=12)
        assert probe.returncode == 0
        probe = None

def req(method, path='', data=None, headers=None):
    c = http.client.HTTPConnection(u.hostname, u.port, timeout=10)
    try:
        c.request(method, u.path + path, data, headers or {})
        r = c.getresponse()
        return r.status, r.read()
    finally:
        c.close()

def auth():
    status, page = req('GET')
    assert status == 200 and b'ondrop' in page and '拖到这里'.encode() in page
    csrf = re.search(rb"setRequestHeader\('X-CSRF-Token','([a-f0-9]+)'", page)[1].decode()
    return {'X-CSRF-Token': csrf, 'Origin': f'http://{u.netloc}'}

def partial_upload(headers, name):
    before = set(folder.glob('.upload-*.part'))
    s = socket.create_connection((u.hostname, u.port), timeout=4)
    head = (f'PUT {u.path}{name} HTTP/1.1\r\nHost: {u.netloc}\r\n'
            f'Origin: http://{u.netloc}\r\nX-CSRF-Token: {headers["X-CSRF-Token"]}\r\n'
            'Content-Length: 1000000\r\n\r\n')
    s.sendall(head.encode() + b'partially received data')
    deadline = time.monotonic() + 3
    while time.monotonic() < deadline:
        if set(folder.glob('.upload-*.part')) - before:
            return s
        time.sleep(.02)
    s.close()
    raise AssertionError('Upload never created a staging file')

try:
    launch()
    headers = auth()
    data = bytes(range(256)) * 300
    filename = '接收测试-' + hashlib.sha256(data).hexdigest()[:8] + '.txt'
    path = urllib.parse.quote(filename)
    assert req('PUT', path, data, headers)[0] == 201
    assert (folder / filename).read_bytes() == data
    assert req('GET', path) == (200, data)
    assert req('HEAD', path) == (200, b'')
    assert filename.encode() in req('GET')[1]
    assert req('PUT', path, b'overwritten', headers)[0] == 409
    assert req('PUT', 'denied.txt', b'no csrf')[0] == 403
    assert req('PUT', 'denied.txt', b'bad origin', {**headers, 'Origin': 'http://evil.invalid'})[0] == 403
    for attack in ['../outside.txt', '%2e%2e/outside.txt', 'folder%5cfile', 'file%3Astream', '%00', 'bad%ZZ']:
        assert req('GET', attack)[0] in (400, 403), attack
    assert req('PUT', 'invalid-length.txt', b'', {**headers, 'Content-Length': '-1'})[0] == 400
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        assert all(s == 200 and b'ondrop' in body for s, body in pool.map(lambda _: req('GET'), range(5)))
    print('PASS native upload/download: Unicode, binary, HEAD, listing, CSRF, limits, concurrency', flush=True)

    s = partial_upload(headers, 'aborted.txt')
    s.close()
    deadline = time.monotonic() + 3
    while list(folder.glob('.upload-*.part')) and time.monotonic() < deadline:
        time.sleep(.02)
    assert not list(folder.glob('.upload-*.part'))
    assert not (folder / 'aborted.txt').exists()
    print('PASS interrupted upload deletes its partial file', flush=True)

    # Start the capacity case without a just-completed response worker still
    # occupying one slot; all eight slow peers must actually be accepted.
    command('restart')
    peers = []
    jobs = []
    def drip(s):
        until = time.monotonic() + 4.5
        try:
            while time.monotonic() < until:
                s.sendall(b'x')
                time.sleep(.2)
        except OSError:
            pass
    try:
        for _ in range(8):
            s = socket.create_connection((u.hostname, u.port), timeout=3)
            s.sendall(b'G')
            peers.append(s)
            t = threading.Thread(target=drip, args=(s,))
            t.start()
            jobs.append(t)
        time.sleep(.1)
        status, _ = req('GET')
        assert status == 503, f'Expected a full eight-client listener, received {status}'
        for t in jobs:
            t.join(5)
        assert req('GET')[0] == 200
    finally:
        for s in peers:
            s.close()
        for t in jobs:
            t.join(2)
    print('PASS slow headers expire despite continuous bytes; overload returns 503 and recovers', flush=True)

    headers = auth()
    switching = partial_upload(headers, 'switch-canceled.txt')
    original_url = u.geturl()
    download_data = bytes(range(256)) * 32768
    (folder / 'large-download.bin').write_bytes(download_data)
    downloading = http.client.HTTPConnection(u.hostname, u.port, timeout=10)
    downloading.request('GET', u.path + 'large-download.bin')
    download_response = downloading.getresponse()
    prefix = download_response.read(1024)
    switched_at = time.monotonic()
    command('upload-off')
    assert time.monotonic() - switched_at < 2, 'Live upload blocked settings switch'
    assert u.geturl() == original_url, 'Upload permission changed the sharing address'
    rejected = http.client.HTTPResponse(switching)
    rejected.begin()
    assert rejected.status == 403, 'In-progress upload was not revoked'
    rejected.read()
    switching.close()
    deadline = time.monotonic() + 2
    while list(folder.glob('.upload-*.part')) and time.monotonic() < deadline:
        time.sleep(.02)
    assert not list(folder.glob('.upload-*.part'))
    assert not (folder / 'switch-canceled.txt').exists()
    assert download_response.status == 200 and prefix + download_response.read() == download_data
    downloading.close()
    assert req('GET', path) == (200, data), 'Existing download URL stopped working'
    assert b'id="drop"' not in req('GET')[1]
    assert req('PUT', 'disabled.txt', b'denied', headers)[0] == 403
    command('upload-on')
    assert u.geturl() == original_url
    # Reuse the pre-toggle CSRF token to prove neither token nor session rotated.
    assert req('PUT', 'reenabled.txt', b'accepted', headers)[0] == 201
    epoch = partial_upload(headers, 'old-permit-must-not-resume.txt')
    command('upload-off')
    command('upload-on')
    assert u.geturl() == original_url
    try:
        epoch.sendall(b'x' * (1000000 - len(b'partially received data')))
        epoch.shutdown(socket.SHUT_WR)
    except OSError:
        pass
    rejected = http.client.HTTPResponse(epoch)
    rejected.begin()
    assert rejected.status == 403, 'An old upload permit revived after off/on'
    rejected.read()
    epoch.close()
    assert not (folder / 'old-permit-must-not-resume.txt').exists()
    assert req('PUT', 'fresh-permit.txt', b'new request accepted', headers)[0] == 201
    command('configure-upload-off')
    assert u.geturl() == original_url and req('PUT', 'after-save.txt', b'no', headers)[0] == 403
    command('upload-on')
    assert u.geturl() == original_url
    command('restart')
    headers = auth()
    assert req('GET', 'reenabled.txt') == (200, b'accepted')
    print('PASS live permission revokes partial and old-epoch PUTs; URL/CSRF/downloads stay valid; new uploads recover', flush=True)

    outside = folder.parent / (folder.name + '-outside')
    outside.mkdir()
    (outside / 'private.txt').write_text('outside root', encoding='utf-8')
    junction = folder / 'junction'
    link = subprocess.run(['cmd', '/c', 'mklink', '/J', str(junction), str(outside)],
                          capture_output=True, text=True)
    assert link.returncode == 0, link.stderr
    try:
        assert req('GET', 'junction/private.txt')[0] == 403
        old_url = u.geturl()
        assert command('root-link').startswith('REJECTED ')
        assert u.geturl() == old_url and req('GET')[0] == 200
    finally:
        junction.rmdir()  # Removes only this test junction, never its target.
    assert (outside / 'private.txt').read_text(encoding='utf-8') == 'outside root'
    print('PASS reparse root/child rejected without interrupting the active share', flush=True)

    ordinary = folder / ('.upload-' + 'a' * 32 + '.part')
    ordinary.write_bytes(b'not owned by this service')
    s = partial_upload(headers, 'crash.txt')
    owned = set(folder.glob('.upload-*.part')) - {ordinary}
    assert len(owned) == 1
    probe.kill()  # The isolated test process, simulating an application crash.
    probe.wait(timeout=5)
    probe = None
    s.close()
    assert all(p.exists() for p in owned)
    launch()
    assert not any(p.exists() for p in owned)
    assert ordinary.read_bytes() == b'not owned by this service'
    config = json.loads((folder / 'state/OffWorkCountdown/config.json').read_text(encoding='utf-8'))
    journal = config['share-uploads']
    assert journal['files'] == []
    assert config['share']['upload'] is True
    assert not (folder / 'state/OffWorkCountdown/share-uploads.json').exists()
    assert req('GET', path) == (200, data)
    print('PASS crash recovery deletes journal-owned partial only; unrelated same-pattern file survives', flush=True)
finally:
    stop()
