'use strict';
// Raw loopback sockets: no browser, real OS input, clipboard or desktop capture.
// The fixture injects TFixtureSink, which only logs fake input records to stdout.
const assert = require('node:assert/strict');
const net = require('node:net');
const crypto = require('node:crypto');
const path = require('node:path');
const readline = require('node:readline');
const { spawn } = require('node:child_process');
const root = path.resolve(__dirname, '..');
const executable = process.env.OWC_TEST_REMOTE_FIXTURE ||
  path.join(root, 'lib/ws-keepalive/bin/remote_server_fixture.exe');
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const clients = [];
let checks = 0;
function check(value, label) { assert.ok(value, label); ++checks; }
async function until(predicate, message, timeout = 4500) {
  const deadline = Date.now() + timeout;
  while (!predicate()) {
    assert.ok(Date.now() < deadline, message);
    await sleep(25);
  }
}

class RawClient {
  constructor(url, { autoPong = true, origin, pathname } = {}) {
    this.url = new URL(url);
    this.origin = origin || this.url.origin;
    this.pathname = pathname || this.url.pathname + 'control';
    this.autoPong = autoPong;
    this.pending = Buffer.alloc(0);
    this.status = null;
    this.lastStatus = null;
    this.closed = false;
    this.pings = [];
    this.pongs = [];
    this.errors = [];
    this.applicationFrames = 0;
  }

  async connect() {
    return new Promise((resolve, reject) => {
      let finished = false;
      const socket = this.socket = net.connect(Number(this.url.port), this.url.hostname);
      const timer = setTimeout(() => { socket.destroy(); reject(new Error('Handshake timed out')); }, 4000);
      socket.on('error', error => {
        if (!finished) { clearTimeout(timer); reject(error); }
        else if (!this.closed && error.code !== 'ECONNRESET') this.errors.push(error.message);
      });
      socket.on('close', () => { this.closed = true; });
      socket.on('connect', () => socket.write(`GET ${this.pathname} HTTP/1.1\r\nHost: ${this.url.host}\r\nOrigin: ${this.origin}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: ${crypto.randomBytes(16).toString('base64')}\r\n\r\n`));
      socket.on('data', data => {
        this.pending = Buffer.concat([this.pending, data]);
        if (this.status === null) {
          const end = this.pending.indexOf('\r\n\r\n');
          if (end < 0) return;
          this.status = Number(this.pending.toString('ascii', 0, end).split(' ')[1]);
          this.pending = this.pending.subarray(end + 4);
          finished = true;
          clearTimeout(timer);
          resolve(this);
          if (this.status !== 101) return;
        }
        while (this.pending.length >= 2) {
          let length = this.pending[1] & 127, offset = 2;
          assert.equal(this.pending[1] & 128, 0, 'Server frames must not be masked');
          assert.equal(this.pending[0] & 0xf0, 0x80, 'No extensions or fragmented server controls');
          if (length === 126) {
            if (this.pending.length < 4) return;
            length = this.pending.readUInt16BE(2);
            offset = 4;
          }
          assert.notEqual(length, 127, 'Unexpected huge server frame');
          if (this.pending.length < offset + length) return;
          const opcode = this.pending[0] & 15;
          const payload = Buffer.from(this.pending.subarray(offset, offset + length));
          this.pending = this.pending.subarray(offset + length);
          if (opcode === 1) {
            const value = JSON.parse(payload.toString('utf8'));
            if (value.type === 'status') this.lastStatus = value;
          } else if (opcode === 9) {
            assert.ok(payload.length <= 125);
            this.pings.push(payload);
            if (this.autoPong) this.frame(10, payload);
          } else if (opcode === 10) this.pongs.push(payload);
          else if (opcode === 8) socket.end();
        }
      });
    });
  }

  frame(opcode, payload, masked = true) {
    if (this.closed) return;
    payload = Buffer.from(payload);
    const header = Buffer.alloc(payload.length < 126 ? 2 : 4);
    header[0] = 0x80 | opcode;
    header[1] = (masked ? 128 : 0) | (payload.length < 126 ? payload.length : 126);
    if (payload.length >= 126) header.writeUInt16BE(payload.length, 2);
    if (!masked) return this.socket.write(Buffer.concat([header, payload]));
    const mask = crypto.randomBytes(4), data = Buffer.from(payload);
    for (let index = 0; index < data.length; index++) data[index] ^= mask[index % 4];
    this.socket.write(Buffer.concat([header, mask, data]));
  }

  send(value) { ++this.applicationFrames; this.frame(1, Buffer.from(JSON.stringify(value))); }
  async claim() {
    this.send({ type: 'claim' });
    await until(() => this.lastStatus?.owned, 'Owner claim was not acknowledged');
  }
  close() { this.closed = true; this.socket?.destroy(); }
}

(async () => {
  const child = spawn(executable, [], { cwd: root, windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
  const events = [], fixtureErrors = [];
  let resolveReady, rejectReady;
  const ready = new Promise((resolve, reject) => { resolveReady = resolve; rejectReady = reject; });
  readline.createInterface({ input: child.stdout }).on('line', line => {
    if (line.startsWith('READY ')) resolveReady(line.slice(6));
    else if (line.startsWith('EVENT ')) events.push(JSON.parse(line.slice(6)));
    else if (line.startsWith('ERROR ')) rejectReady(new Error(line));
  });
  child.on('error', rejectReady);
  child.stderr.on('data', data => fixtureErrors.push(data.toString()));
  async function connect(url, options) {
    const client = new RawClient(url, options);
    clients.push(client);
    await client.connect();
    return client;
  }
  function command(value) { child.stdin.write(value + '\n'); }
  try {
    const url = await Promise.race([ready, sleep(6000).then(() => { throw new Error('Fixture startup timeout'); })]);
    check((await connect(url, { origin: 'http://forged.invalid' })).status === 403, 'Forged Origin denied');
    check((await connect(url, { pathname: '/wrong-access-key/control' })).status !== 101, 'Wrong access key cannot upgrade');

    const owner = await connect(url);
    check(owner.status === 101, 'Valid authenticated upgrade');
    await owner.claim();
    const observer = await connect(url);
    observer.send({ type: 'claim' });
    await until(() => observer.lastStatus?.busy, 'Second client did not observe the existing owner');
    check(!observer.lastStatus.owned, 'Second client cannot steal an active lease');
    owner.send({ type: 'key', code: 'ControlLeft', down: true });
    await until(() => events.some(event => event.kind === 3 && event.value === 162 && event.down), 'Fake modifier was not recorded');
    const frameCount = owner.applicationFrames;
    await sleep(10500);
    check(!owner.closed && owner.lastStatus?.owned, 'Pong-only owner must survive beyond the 8-second lease');
    check(owner.pings.length >= 4, 'Server initiated bounded periodic Ping frames');
    check(owner.applicationFrames === frameCount, 'No JSON heartbeat or input kept this lease alive');
    check(observer.lastStatus.busy && !observer.lastStatus.owned, 'Observer Pongs cannot claim ownership');
    check(new Set(owner.pings.map(value => value.toString('hex'))).size >= 3, 'Acknowledged nonces rotate');
    console.log('PASS protocol Pong-only ownership beyond 8 seconds, no JavaScript heartbeat');

    command('disable');
    await until(() => owner.lastStatus && !owner.lastStatus.allowed, 'Host revocation was not published');
    check(!owner.lastStatus.owned, 'Host revocation immediately drops ownership despite Pongs');
    await until(() => events.some(event => event.kind === 3 && event.value === 162 && !event.down), 'Host revocation did not release fake held input');
    command('enable');
    await until(() => owner.lastStatus?.allowed, 'Host permission restore was not published');
    await sleep(2200);
    check(!owner.lastStatus.owned && !owner.lastStatus.busy, 'Re-enable plus Pongs must not auto-claim');
    await owner.claim();
    owner.send({ type: 'release' });
    await until(() => !owner.lastStatus.owned, 'Explicit release was not acknowledged');
    await sleep(2200);
    check(!owner.lastStatus.owned && !owner.lastStatus.busy, 'Pongs cannot resurrect an explicitly released lease');
    owner.close();

    const legacy = await connect(url, { autoPong: false });
    await legacy.claim();
    const heartbeat = setInterval(() => legacy.send({ type: 'heartbeat' }), 900);
    try {
      await sleep(9500);
      check(!legacy.closed && legacy.lastStatus?.owned, 'Existing JSON heartbeat remains compatible without Pongs');
    } finally { clearInterval(heartbeat); }
    legacy.close();
    await until(() => observer.lastStatus && !observer.lastStatus.busy, 'Disconnected legacy client kept its lease');

    const unresponsive = await connect(url);
    await unresponsive.claim();
    await until(() => unresponsive.pings.length > 0, 'No challenge for replay test');
    await sleep(200);
    unresponsive.send({ type: 'key', code: 'KeyA', down: true });
    const replay = Buffer.from(unresponsive.pings.at(-1));
    unresponsive.autoPong = false;
    const rejectedPongs = setInterval(() => {
      unresponsive.frame(10, replay); // consumed challenge; never refresh again.
      unresponsive.frame(10, Buffer.from('unsolicited-or-mismatched'));
    }, 400);
    const lostAt = Date.now();
    try {
      await until(() => unresponsive.closed, 'Unanswered current challenge must expire despite replay/mismatch Pongs', 10500);
    } finally { clearInterval(rejectedPongs); }
    check(Date.now() - lostAt >= 6500, 'No premature lease expiry');
    check(Date.now() - lostAt < 10500, 'Missing Pong is bounded by the original timeout');
    await until(() => observer.lastStatus && !observer.lastStatus.busy, 'Lost-Pong owner was not released');
    await until(() => events.some(event => event.kind === 3 && event.value === 65 && !event.down), 'Timeout did not release fake held input');
    check(true, 'Replay and unsolicited Pong traffic cannot indefinitely renew ownership');
    await observer.claim();
    check(observer.lastStatus.owned, 'Another client may claim only after the old lease expires');
    observer.send({ type: 'release' });
    await until(() => !observer.lastStatus.owned, 'Observer release not acknowledged');

    const clientPing = await connect(url);
    const binary = Buffer.from([0, 0x80, 0xff, 0x41]);
    clientPing.frame(9, binary);
    await until(() => clientPing.pongs.length > 0, 'Client Ping was not answered');
    check(clientPing.pongs[0].equals(binary), 'Client Ping echo preserves exact binary payload');
    await clientPing.claim();
    clientPing.frame(10, Buffer.from('invalid-mask'), false);
    await until(() => clientPing.closed, 'Unmasked client Pong must still be rejected');
    await until(() => observer.lastStatus && !observer.lastStatus.busy, 'Malformed frame did not release ownership');
    check(true, 'Mask validation and disconnect release remain effective');

    const stopped = await connect(url);
    await stopped.claim();
    command('stop');
    await until(() => stopped.lastStatus && !stopped.lastStatus.allowed, 'Host stop was not published');
    check(!stopped.lastStatus.owned && !stopped.lastStatus.busy, 'Host stop releases ownership despite valid Pongs');
    check(clients.every(client => client.errors.length === 0), 'No unexpected socket errors');
    check(fixtureErrors.length === 0, 'No fixture errors');
    console.log(`PASS ${checks} native WS keepalive/auth/ownership/expiry/revocation checks`);
  } finally {
    for (const client of clients) client.close();
    if (child.exitCode === null) {
      command('quit');
      await Promise.race([new Promise(resolve => child.once('exit', resolve)), sleep(4000)]);
      if (child.exitCode === null) { child.kill(); await new Promise(resolve => child.once('exit', resolve)); }
    }
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
