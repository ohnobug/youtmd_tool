"use strict";
const assert = require("node:assert/strict");
const globalEvents = new EventTarget();
global.addEventListener = globalEvents.addEventListener.bind(globalEvents);
class Element extends EventTarget {
  constructor() { super(); this.hidden = false; this.value = ""; this.attributes = {}; this.classList = {toggle() {}}; }
  setAttribute(k, v) { this.attributes[k] = v; }
  set disabled(value) { this._disabled = Boolean(value); }
  get disabled() { return this._disabled; }
  querySelector() { return this.label; }
  focus() { this.focused = true; }
}
class Socket extends EventTarget {
  constructor(url) { super(); this.url = url; this.readyState = 1; this.bufferedAmount = 0; this.sent = []; }
  send(data) { this.sent.push(JSON.parse(data)); }
  close() { this.readyState = 3; }
}
const {DesktopRemoteControl} = require("../web/control.js");
const video = new Element(), button = new Element(), textButton = new Element();
button.label = new Element();
const remote = new DesktopRemoteControl({video, button, textButton, composer: new Element(), textInput: new Element(), status: new Element(), location: {href: "http://127.0.0.1/test/"}, WebSocketClass: Socket});
try {
  remote.applyStatus({allowed: false});
  assert.equal(button.disabled, true); assert.equal(button.attributes["aria-checked"], "false");
  remote.applyStatus({allowed: true, owned: false});
  assert.equal(button.disabled, false); assert.match(button.label.textContent, /关/);
  assert.equal(video.controls, false, "view-only mode must not show the native playback controls");
  button.dispatchEvent(new Event("click"));
  assert.deepEqual(remote.socket.sent.at(-1), {type: "claim"});
  assert.equal(button.attributes["aria-checked"], "false", "a request is not falsely presented as granted control");
  remote.applyStatus({allowed: true, owned: true});
  assert.equal(button.attributes["aria-checked"], "true"); assert.match(button.label.textContent, /开/);
  assert.equal(video.controls, false); assert.equal(textButton.hidden, false);
  button.dispatchEvent(new Event("click")); assert.deepEqual(remote.socket.sent.at(-1), {type: "release"});
  remote.applyStatus({allowed: true, busy: true, owned: false});
  assert.equal(button.disabled, true); assert.match(button.label.textContent, /其他设备/);
  remote.applyStatus({allowed: false, owned: true});
  assert.equal(remote.owned, false); assert.equal(video.controls, false); assert.equal(textButton.hidden, true);
  assert.equal(remote.composer.hidden, true);
  console.log("PASS remote switch: permission, claim, release, exclusive owner, immediate revocation and composer state");
} finally { remote.close(); }
