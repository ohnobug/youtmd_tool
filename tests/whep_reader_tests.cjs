"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../web/reader.js"), "utf8");
const token = "1234567890abcdef1234567890abcdef", lease = "a".repeat(32);
const endpoint = `http://192.168.1.20:8765/${token}/whep?app=live&stream=${token}`;
const resource = `/${token}/session/${lease}`;
const sdp = "v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\na=rtpmap:96 H264/90000\r\n";
const tick = () => new Promise(setImmediate);
function response(status = 201, location = resource, type = "application/sdp", body = sdp) {
  return { status, headers: new Headers({ ...(location ? { Location: location } : {}), "Content-Type": type }), text: async () => body };
}
function fixture(options = {}) {
  const timers = new Map(), calls = [], pcs = [], states = [], errors = [], tracks = [];
  let sequence = 0, now = 0;
  class Peer {
    constructor(config) { this.config = config; this.listeners = new Map(); this.iceGatheringState = "new"; this.connectionState = "new"; this.closed = false; this.transceivers = []; pcs.push(this); }
    addTransceiver(kind, config) { this.transceivers.push({ kind, ...config }); }
    async createOffer() { return { type: "offer", sdp }; }
    async setLocalDescription(offer) { this.localDescription = offer; this.iceGatheringState = options.gathering ? "gathering" : "complete"; }
    async setRemoteDescription(answer) { this.remoteDescription = answer; }
    addEventListener(type, fn) { if (!this.listeners.has(type)) this.listeners.set(type, new Set()); this.listeners.get(type).add(fn); }
    removeEventListener(type, fn) { this.listeners.get(type)?.delete(fn); }
    complete() { this.localDescription.sdp += "a=candidate:1 1 UDP 1 192.168.1.30 5000 typ host\r\n"; this.iceGatheringState = "complete"; for (const fn of this.listeners.get("icegatheringstatechange") || []) fn(); }
    transition(state) { this.connectionState = state; this.onconnectionstatechange?.(); }
    close() { this.closed = true; }
  }
  if (options.stats) Peer.prototype.getStats = function () { return options.stats(this); };
  const document = {visibilityState: options.hidden ? "hidden" : "visible"};
  let next = options.fetch || (async (_url, init) => response(init.method === "DELETE" ? 204 : 201));
  const context = {
    module: { exports: {} }, URL, URLSearchParams, AbortController, RTCPeerConnection: options.noPeer ? undefined : Peer,
    document, performance: {now: () => now},
    fetch: (url, init) => { calls.push({ url, init }); return next(url, init); },
    setTimeout: (fn, delay) => { const id = ++sequence; timers.set(id, { fn, delay }); return id; },
    clearTimeout: id => timers.delete(id)
  };
  vm.runInNewContext(source, context);
  const Reader = context.module.exports.DesktopWHEPReader;
  const create = (extra = {}) => new Reader({ url: options.endpoint || endpoint, onState: (...args) => states.push(args), onError: (...args) => errors.push(args), onTrack: e => tracks.push(e), ...extra });
  return { Reader, create, pcs, calls, states, errors, tracks, timers, document, advance: ms => now += ms, setFetch: fn => next = fn,
    fire: async delay => { const timer = [...timers].find(([, value]) => value.delay === delay); assert.ok(timer, `expected ${delay}ms timer`); timers.delete(timer[0]); now += delay; await timer[1].fn(); await tick(); } };
}

test("page URL maps the public access-key namespace into the WHEP contract", () => {
  const { Reader } = fixture();
  assert.equal(Reader.endpointFromPage(`http://192.168.1.20:8765/${token}/?ignored=1#x`), endpoint);
  assert.equal(Reader.endpointFromPage(`http://192.168.1.20:8765/${token}/index.html`), endpoint);
  for (const input of ["file:///tmp/index.html", "http://host/api/private/", "http://user:password@host/key/", `http://host/${token}/../private`]) assert.throws(() => Reader.endpointFromPage(input));
});

test("an empty public key maps root and index.html to a single-slash WHEP endpoint", () => {
  const {Reader} = fixture();
  for (const page of ["http://host:8123/", "http://host:8123/index.html?ignored=1#x"]) {
    assert.equal(Reader.endpointFromPage(page), "http://host:8123/whep?app=live&stream=");
  }
  for (const url of ["http://host:8123//whep?app=live&stream=", "http://host:8123/whep?app=live&stream=wrong", "http://host:8123/whep?app=live"]) {
    assert.throws(() => new Reader({url}));
  }
});

test("root publication posts SDP and cleans up only its root session lease", async () => {
  const url = "http://host:8123/whep?app=live&stream=", location = `/session/${lease}`;
  const f = fixture({endpoint: url, fetch: async (_url, init) => response(init.method === "DELETE" ? 204 : 201, location)});
  const reader = f.create(); await tick();
  assert.equal(f.calls[0].url, url); assert.equal(f.pcs[0].remoteDescription.sdp, sdp);
  await reader.close(); assert.equal(f.calls[1].url, `http://host:8123${location}`);
  assert.equal(f.calls[1].init.method, "DELETE"); assert.equal(f.timers.size, 0);
});

test("root publication rejects keyed, double-slash and private-origin session redirects", async () => {
  for (const location of [`/other/session/${lease}`, `/session//${lease}`, `http://127.0.0.1:1985/session/${lease}`, `/session/${lease}/extra`]) {
    const f = fixture({endpoint:"http://host:8123/whep?app=live&stream=", fetch: async () => response(201, location)});
    const reader = f.create(); await tick();assert.equal(f.states.at(-1)[0], "error");assert.equal(f.calls.length, 1);await reader.close();
  }
});

test("custom short, dot, tilde and maximum-size keys are encoded without changing the public stream", () => {
  const { Reader } = fixture();
  for (const key of ["a", "Team.Key~_-", "x".repeat(64)]) {
    const value = new URL(Reader.endpointFromPage(`http://host:8123/${key}/`));
    assert.equal(value.pathname, `/${key}/whep`);
    assert.equal(value.searchParams.get("stream"), key);
  }
  for (const key of ["x".repeat(65), "a%2Fb", "a%20b"]) assert.throws(() => Reader.endpointFromPage(`http://host/${key}/`));
});

test("custom-key lease cleanup uses an exact path match rather than interpolating regex punctuation", async () => {
  const key = "Team.Key~_-", location = `/${key}/session/${lease}`;
  const f = fixture({ fetch: async (_url, init) => response(init.method === "DELETE" ? 204 : 201, location) });
  const reader = new f.Reader({ url: `http://host/${key}/whep?app=live&stream=${encodeURIComponent(key)}` });
  await tick(); await reader.close();
  assert.equal(f.calls.filter(c => c.init.method === "DELETE")[0].url, `http://host${location}`);
  const bad = fixture({ fetch: async () => response(201, `/TeamXKey~_-/session/${lease}`) });
  const other = new bad.Reader({ url: `http://host/${key}/whep?app=live&stream=${encodeURIComponent(key)}` });
  await tick(); assert.equal(bad.calls.length, 1); await other.close();
});

test("waits for complete ICE then posts full SDP, video only and no vendor requests", async () => {
  const f = fixture({ gathering: true }), reader = f.create();
  await tick(); assert.equal(f.calls.length, 0);
  const pc = f.pcs[0]; pc.complete(); await tick();
  assert.deepEqual(JSON.parse(JSON.stringify(pc.config)), { iceServers: [] });
  assert.deepEqual(JSON.parse(JSON.stringify(pc.transceivers)), [{ kind: "video", direction: "recvonly" }]);
  assert.equal(f.calls.length, 1); assert.equal(f.calls[0].url, endpoint);
  assert.equal(f.calls[0].init.method, "POST"); assert.match(f.calls[0].init.body, /a=candidate:/);
  assert.equal(f.calls[0].init.headers["Content-Type"], "application/sdp");
  assert.equal(f.calls[0].init.credentials, "omit"); assert.equal(f.calls[0].init.redirect, "error");
  assert.equal(pc.remoteDescription.sdp, sdp); assert.equal(pc.listeners.get("icegatheringstatechange").size, 0);
  const event = { track: { kind: "video" } }; pc.ontrack(event); assert.equal(f.tracks[0], event);
  pc.transition("connected"); assert.equal(f.states.at(-1)[0], "connected");
  await reader.close(); assert.equal(f.timers.size, 0);
});

test("close releases the same-origin lease once and stops all peer callbacks", async () => {
  const f = fixture(), reader = f.create(); await tick();
  await reader.close(); await reader.close();
  const deletes = f.calls.filter(c => c.init.method === "DELETE");
  assert.equal(deletes.length, 1); assert.equal(deletes[0].url, new URL(resource, endpoint).href);
  assert.equal(deletes[0].init.keepalive, true); assert.equal(f.pcs[0].closed, true);
  assert.equal(f.pcs[0].ontrack, null); assert.equal(f.timers.size, 0);
});

test("cancel during ICE gathering aborts listeners without issuing an offer", async () => {
  const f = fixture({ gathering: true }), reader = f.create(); await tick();
  await reader.close(); await tick();
  assert.equal(f.calls.length, 0); assert.equal(f.timers.size, 0);
  assert.equal(f.pcs[0].listeners.get("icegatheringstatechange").size, 0);
});

test("late successful POST after close is still DELETEd instead of leaking viewer capacity", async () => {
  let deliver;
  const f = fixture({ fetch: async (_url, init) => init.method === "DELETE" ? response(204) : new Promise(resolve => deliver = resolve) });
  const reader = f.create(); await tick(); await reader.close(); deliver(response()); await tick();
  assert.equal(f.calls.filter(c => c.init.method === "DELETE").length, 1); assert.equal(f.timers.size, 0);
});

test("access refusals and viewer limits require manual retry without retry storms", async () => {
  for (const code of [400, 401, 403, 404, 410, 429]) {
    const f = fixture({ fetch: async () => response(code) }), reader = f.create(); await tick();
    assert.equal(f.states.at(-1)[0], "error", `HTTP ${code}`); assert.equal(f.errors.at(-1)[1], false);
    assert.equal(f.timers.size, 0); assert.equal(f.pcs[0].closed, true); await reader.close();
  }
});

test("transient service failure uses a bounded reconnect delay and manual retry replaces old attempt", async () => {
  const f = fixture({ fetch: async () => response(503) }), reader = f.create(); await tick();
  assert.equal(f.states.at(-1)[0], "retrying");
  f.setFetch(async (_url, init) => response(init.method === "DELETE" ? 204 : 201)); await f.fire(1000);
  assert.equal(f.pcs.length, 2); assert.ok(f.pcs[1].remoteDescription);
  reader.retry(); await tick(); assert.equal(f.pcs[1].closed, true); assert.equal(f.pcs.length, 3);
  await reader.close(); assert.equal(f.timers.size, 0);
});

test("brief disconnect recovers, failed connection deletes lease before reconnecting", async () => {
  const f = fixture(), reader = f.create(); await tick();const pc = f.pcs[0];
  pc.transition("connected"); pc.transition("disconnected");
  assert.equal(f.states.at(-1)[0], "reconnecting");pc.transition("connected");
  assert.ok(![...f.timers.values()].some(v => v.delay === 4000));
  pc.transition("failed"); await tick();
  assert.equal(f.calls.filter(c => c.init.method === "DELETE").length, 1);
  await f.fire(1000); assert.equal(f.pcs.length, 2); await reader.close();
});

test("never sends cleanup to a private-origin, sibling-token or malformed Location", async () => {
  for (const location of [null, "http://127.0.0.1:1985/rtc/v1/whip/?token=secret", `/other/session/${lease}`, `/${token}/session/${lease}?private=1`]) {
    const f = fixture({ fetch: async () => response(201, location) }), reader = f.create(); await tick();
    assert.equal(f.states.at(-1)[0], "error");assert.equal(f.calls.length, 1);
    assert.equal(f.timers.size, 0);await reader.close();
  }
});

test("malformed SDP releases the valid lease and does not display a false connected state", async () => {
  const f = fixture({ fetch: async (_url, init) => init.method === "DELETE" ? response(204) : response(201, resource, "text/html", "<h1>error</h1>") });
  const reader = f.create(); await tick();
  assert.equal(f.states.at(-1)[0], "error");assert.equal(f.calls.filter(c => c.init.method === "DELETE").length, 1);
  assert.ok(!f.states.some(s => s[0] === "connected"));await reader.close();
});

test("missing WebRTC support is a clear terminal error with no network request", async () => {
  const f = fixture({ noPeer: true }), reader = f.create(); await tick();
  assert.equal(f.states.at(-1)[0], "error");assert.equal(f.calls.length, 0);await reader.close();
});

function videoStats(frames, bytes = 100, id = "video", extra = []) {
  return new Map([{id, ssrc: 7, type: "inbound-rtp", kind: "video", framesDecoded: frames, bytesReceived: bytes}, ...extra].map(s => [s.id, s]));
}

test("connected transport with frozen decoded frames releases its lease and reconnects", async () => {
  let bytes = 100;
  const f = fixture({stats: async () => videoStats(1, bytes += 50, "video", [{id:"rtx",type:"inbound-rtp",kind:"video",packetsReceived:bytes}])});
  const reader = f.create(); await tick(); const pc = f.pcs[0]; pc.transition("connected");
  for (let n = 0; n < 7; n++) await f.fire(2000);
  assert.equal(pc.connectionState, "connected", "the transport never reported a failure");
  assert.equal(pc.closed, true);
  assert.equal(f.states.at(-1)[0], "retrying");
  assert.match(f.states.at(-1)[1], /画面停止更新/);
  assert.equal(f.calls.filter(c => c.init.method === "DELETE").length, 1);
  await f.fire(1000); assert.equal(f.pcs.length, 2);
  await reader.close(); assert.equal(f.timers.size, 0);
});

test("a connected peer without any inbound video cannot wait forever", async () => {
  const f = fixture({stats: async () => new Map()}), reader = f.create(); await tick();
  f.pcs[0].transition("connected");
  for (let n = 0; n < 6; n++) await f.fire(2000);
  assert.equal(f.states.at(-1)[0], "retrying");
  await reader.close(); assert.equal(f.timers.size, 0);
});

test("advancing decoded frames stay connected without comparing desktop pixels", async () => {
  let frames = 0;
  const f = fixture({stats: async () => videoStats(++frames)}), reader = f.create(); await tick();
  f.pcs[0].transition("connected"); f.pcs[0].transition("connected");
  assert.equal([...f.timers.values()].filter(t => t.delay === 2000).length, 1);
  for (let n = 0; n < 30; n++) await f.fire(2000);
  assert.equal(f.pcs.length, 1); assert.equal(f.errors.length, 0); assert.equal(reader.failures, 0);
  await reader.close(); assert.equal(f.timers.size, 0);
});

test("background tabs and explicit autoplay recovery do not cause false reconnects", async () => {
  let blocked = true;
  const f = fixture({stats: async () => videoStats(0)}), reader = f.create({isPlaybackBlocked: () => blocked}); await tick();
  f.pcs[0].transition("connected");
  for (let n = 0; n < 10; n++) await f.fire(2000);
  assert.equal(f.errors.length, 0);
  blocked = false; f.document.visibilityState = "hidden";
  for (let n = 0; n < 10; n++) await f.fire(2000);
  assert.equal(f.errors.length, 0);
  f.document.visibilityState = "visible";
  for (let n = 0; n < 5; n++) await f.fire(2000);
  assert.equal(f.errors.length, 0);
  await f.fire(2000); assert.equal(f.states.at(-1)[0], "retrying");
  await reader.close();
});

test("stats failure and unsupported counters never break an otherwise connected stream", async () => {
  let fail = true;
  const f = fixture({stats: async () => {if (fail) throw Error("stats unavailable");return new Map([["video", {id:"video",type:"inbound-rtp",kind:"video"}]]);}});
  const reader = f.create(); await tick(); f.pcs[0].transition("connected");
  for (let n = 0; n < 10; n++) await f.fire(2000);
  fail = false; for (let n = 0; n < 10; n++) await f.fire(2000);
  assert.equal(f.pcs.length, 1); assert.equal(f.errors.length, 0); await reader.close();
});

test("late stats after manual reconnect cannot affect the new peer or duplicate timers", async () => {
  let deliver;
  const f = fixture({stats: () => new Promise(resolve => deliver = resolve)}), reader = f.create(); await tick();
  f.pcs[0].transition("connected");
  const [id, timer] = [...f.timers].find(([, t]) => t.delay === 2000); f.timers.delete(id); f.advance(2000);
  const pending = timer.fn(); reader.retry(); await tick(); const next = f.pcs[1];
  deliver(videoStats(0)); await pending; await tick();
  assert.equal(next.closed, false); assert.equal(f.errors.length, 0);
  assert.equal([...f.timers.values()].filter(t => t.delay === 2000).length, 0);
  await reader.close(); assert.equal(f.timers.size, 0);
});

test("receiver changes and frame counter resets start a fresh progress baseline", async () => {
  let frames = 10, id = "first";
  const f = fixture({stats: async () => videoStats(frames, 100, id)}), reader = f.create(); await tick(); f.pcs[0].transition("connected");
  for (let n = 0; n < 5; n++) await f.fire(2000);
  frames = 0; id = "replacement"; await f.fire(2000);
  for (let n = 0; n < 4; n++) await f.fire(2000);
  assert.equal(f.errors.length, 0); frames = 1; await f.fire(2000);
  assert.equal(f.errors.length, 0); await reader.close();
});

test("an already-queued old poll cannot clear the replacement peer's watchdog handle", async () => {
  const f = fixture({stats: async () => videoStats(1)}), reader = f.create(); await tick();
  f.pcs[0].transition("connected");
  const oldPoll = [...f.timers.values()].find(t => t.delay === 2000).fn;
  reader.retry(); await tick(); f.pcs[1].transition("connected");
  await oldPoll(); await reader.close();
  assert.equal(f.timers.size, 0);
});
