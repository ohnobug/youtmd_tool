"use strict";
const assert = require("node:assert/strict");
const globalEvents = new EventTarget();
global.addEventListener = globalEvents.addEventListener.bind(globalEvents);
global.document=new EventTarget();global.document.hidden=false;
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
  remote.pressed.add("ControlLeft");remote.move={type:"move",x:.5,y:.5};
  globalEvents.dispatchEvent(new Event("blur"));
  assert.deepEqual(remote.socket.sent.at(-1),{type:"suspend"});
  assert.equal(remote.owned,true);assert.equal(remote.pressed.size,0);assert.equal(remote.move,null);
  global.document.hidden=true;global.document.dispatchEvent(new Event("visibilitychange"));
  assert.deepEqual(remote.socket.sent.at(-1),{type:"suspend"});assert.equal(remote.owned,true);
  video.dispatchEvent(new Event("pointercancel"));assert.equal(remote.owned,true);
  assert.ok(!remote.socket.sent.some(v=>v.type==="reset"),"ordinary focus or pointer loss never relinquishes ownership");
  global.document.hidden=false;
  button.dispatchEvent(new Event("click")); assert.deepEqual(remote.socket.sent.at(-1), {type: "release"});
  remote.applyStatus({allowed: true, busy: true, owned: false});
  assert.equal(button.disabled, true); assert.match(button.label.textContent, /其他设备/);
  remote.applyStatus({allowed: false, owned: true});
  assert.equal(remote.owned, false); assert.equal(video.controls, false); assert.equal(textButton.hidden, true);
  assert.equal(remote.composer.hidden, true);
  console.log("PASS remote switch: permission, claim, release, exclusive owner, immediate revocation and composer state");
} finally { remote.close(); }
