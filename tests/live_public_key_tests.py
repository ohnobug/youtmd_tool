"""Loopback-only public-key mapping; no capture, publisher, inputs or clipboard."""
import http.client
import http.server
import pathlib
import os
import socket
import struct
import subprocess
import threading
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXE = pathlib.Path(os.environ.get('OWC_LIVE_KEY_FIXTURE', ROOT / 'lib/agent-live-interface/bin/live_public_key_fixture.exe'))
INTERNAL = '0123456789abcdef0123456789abcdef'
events = []
checks = 0

def check(value, message):
    global checks
    assert value, message
    checks += 1
    print('PASS', message)

class SRS(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', '0')))
        events.append((self.command, self.path, self.headers.get('Authorization'), body))
        self.send_response(201)
        self.send_header('Location', f'/rtc/v1/whip/?action=delete&app=live&stream={INTERNAL}&session=private&token=private')
        self.send_header('Content-Type', 'application/sdp')
        data = b'v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n'
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def do_DELETE(self):
        events.append((self.command, self.path, self.headers.get('Authorization'), b''))
        self.send_response(204)
        self.send_header('Content-Length', '0')
        self.end_headers()

def request(port, method, path, body=None):
    c = http.client.HTTPConnection('127.0.0.1', port, timeout=5)
    try:
        c.request(method, path, body, {'Content-Type': 'application/sdp'})
        r = c.getresponse()
        return r.status, dict(r.getheaders()), r.read()
    finally: c.close()


def check_websocket(port, prefix):
    with socket.create_connection(('127.0.0.1', port), timeout=5) as sock:
        sock.sendall((f'GET {prefix}control HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n'
                      f'Origin: http://127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n'
                      'Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: MDEyMzQ1Njc4OWFiY2RlZg==\r\n\r\n').encode())
        with sock.makefile('rb') as stream:
            status = stream.readline()
            check(b' 101 ' in status, 'actual control WebSocket upgrades at the exact public-key path')
            while stream.readline() != b'\r\n': pass
            def status_frame():
                head = stream.read(2)
                assert head[0] & 15 == 1
                length = head[1] & 127
                if length == 126: length = struct.unpack('!H', stream.read(2))[0]
                return __import__('json').loads(stream.read(length))
            state = status_frame()
            check(not state['allowed'] and not state['owned'] and not state['pasteAllowed'], 'empty-key viewing does not enable remote control, ownership or file pasting')
            payload = b'{"type":"claim"}'
            mask = b'1234'
            sock.sendall(bytes([0x81, 0x80 | len(payload)]) + mask + bytes(v ^ mask[i % 4] for i, v in enumerate(payload)))
            state = status_frame()
            check(not state['owned'] and not state['allowed'], 'a viewer cannot claim control while the host permission remains disabled')

api = http.server.ThreadingHTTPServer(('127.0.0.1', 0), SRS)
thread = threading.Thread(target=api.serve_forever, daemon=True)
thread.start()
try:
    for key in ['', 'a', 'Team.Key~_-', 'X' * 64]:
        p = subprocess.Popen([str(EXE), str(api.server_port), key], cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        try:
            line = p.stdout.readline().strip()
            assert line.startswith('READY '), line
            port = int(line.split()[1])
            prefix = f'/{key}/' if key else '/'
            for name in ['', 'index.html', 'reader.js', 'control.js', 'remote-files.js', 'viewer-dock.js', 'viewer-i18n.js']:
                status, _, body = request(port, 'GET', prefix + name)
                check(status == 200 and INTERNAL.encode() not in body and b'fixture-publisher' not in body and b'fixture-api' not in body, 'viewer and each real asset use the correct public namespace without internal credentials')
            check_websocket(port, prefix)
            check(request(port, 'GET', f'/{INTERNAL}/')[0] == 404, 'private ingest stream does not expose a viewer route')
            check(request(port, 'GET', '/api/v1/clients')[0] == 404, 'internal SRS API remains inaccessible')
            check(request(port, 'GET', '/wrong-key/control')[0] == 404, 'a sibling-key control route cannot upgrade to the current session')
            check(request(port, 'GET', '/' if key else '/wrong-key/')[0] == 404, 'keyed and root viewer namespaces remain isolated')
            path = prefix + 'whep?' + urllib.parse.urlencode({'app': 'live', 'stream': key})
            check(request(port, 'POST', path.replace('stream=', 'stream=wrong'), b'v=0')[0] == 403, 'wrong public stream cannot proxy a WHEP offer')
            if not key:
                for query in ['app=live', 'app=live&stream', 'app=live&stream=%00', 'app=live&stream=%ZZ', 'app=live&stream=%2F', 'app=live&stream=&stream=']:
                    check(request(port, 'POST', '/whep?' + query, b'v=0')[0] == 403, 'root WHEP rejects missing, malformed or duplicate public-stream values')
                check(request(port, 'POST', '//whep?app=live&stream=', b'v=0')[0] == 404, 'root WHEP does not accept a double-slash alias')
            status, headers, body = request(port, 'POST', path, b'v=0\r\n')
            check(status == 201 and body.startswith(b'v=0'), 'a real public WHEP request receives the local API answer')
            location = headers.get('Location', '')
            check(location.startswith(prefix + 'session/') and '//' not in location and INTERNAL not in location and 'private' not in location, 'returned lease reveals only the public namespace and opaque local lease')
            query = urllib.parse.parse_qs(urllib.parse.urlsplit(events[-1][1]).query)
            check(query['stream'] == [INTERNAL] and events[-1][2] == 'Bearer fixture-api', 'proxy publishes only internal random stream and private authorization upstream')
            check(request(port, 'DELETE', '/wrong-key/session/' + location.rsplit('/', 1)[1])[0] == 404, 'a sibling public key cannot delete another namespace lease')
            check(request(port, 'DELETE', location)[0] == 204 and events[-1][0] == 'DELETE', 'public-key lease deletion reaches the corresponding private SRS session')
            check(request(port, 'DELETE', location)[0] == 404, 'a released lease cannot be used again')
        finally:
            p.communicate('quit\n', timeout=5)
            check(p.returncode == 0, 'isolated native listener shuts down cleanly')
finally:
    api.shutdown()
    api.server_close()
    thread.join()
print(f'PASS {checks} native HTTP public-key and private-stream mapping checks')
