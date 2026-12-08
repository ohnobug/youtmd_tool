"""Loopback-only public-key mapping; no capture, publisher, inputs or clipboard."""
import http.client
import http.server
import pathlib
import subprocess
import threading
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXE = ROOT / 'lib/agent-live-interface/bin/live_public_key_fixture.exe'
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

api = http.server.ThreadingHTTPServer(('127.0.0.1', 0), SRS)
thread = threading.Thread(target=api.serve_forever, daemon=True)
thread.start()
try:
    for key in ['a', 'Team.Key~_-', 'X' * 64]:
        p = subprocess.Popen([str(EXE), str(api.server_port), key], cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        try:
            line = p.stdout.readline().strip()
            assert line.startswith('READY '), line
            port = int(line.split()[1])
            check(request(port, 'GET', f'/{key}/')[0] == 200, 'custom public key serves the actual viewer')
            check(request(port, 'GET', f'/{key}/reader.js')[0] == 200, 'reader asset shares the public namespace')
            check(request(port, 'GET', f'/{key}/control.js')[0] == 200, 'remote-control asset remains available under the new key')
            check(request(port, 'GET', f'/{INTERNAL}/')[0] == 404, 'private ingest stream does not expose a viewer route')
            check(request(port, 'GET', '/api/v1/clients')[0] == 404, 'internal SRS API remains inaccessible')
            path = f'/{key}/whep?app=live&stream={urllib.parse.quote(key, safe="")}'
            check(request(port, 'POST', path.replace('stream=', 'stream=wrong'), b'v=0')[0] == 403, 'wrong public stream cannot proxy a WHEP offer')
            status, headers, body = request(port, 'POST', path, b'v=0\r\n')
            check(status == 201 and body.startswith(b'v=0'), 'a real public WHEP request receives the local API answer')
            location = headers.get('Location', '')
            check(location.startswith(f'/{key}/session/') and INTERNAL not in location and 'private' not in location, 'returned lease reveals only the public key and opaque local lease')
            query = urllib.parse.parse_qs(urllib.parse.urlsplit(events[-1][1]).query)
            check(query['stream'] == [INTERNAL] and events[-1][2] == 'Bearer fixture-api', 'proxy publishes only internal random stream and private authorization upstream')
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
