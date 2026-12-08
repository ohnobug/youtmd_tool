"use strict";
const assert = require("node:assert/strict"), {DesktopRemoteFiles} = require("../web/remote-files.js");
function fixture({reply, timeout = 100} = {}) {
  const messages = [], progress = [], state = {allowed: true};
  let received = 0, file;
  const sender = new DesktopRemoteFiles({timeout, canSend: () => state.allowed, onProgress: v => progress.push(v), send: value => {
    messages.push(value);
    queueMicrotask(() => {
      if (reply) {reply(value, sender); return;}
      let result = {type: "file_result", id: value.id, seq: value.seq, received};
      if (value.type === "file_begin") {file = value; received = 0; Object.assign(result, {status: "ready", received, chunkBytes: 4096, maxBytes: 104857600, target: {kind: "explorer", displayName: "D:\\test"}});}
      else if (value.type === "file_chunk") {received += Buffer.from(value.data, "base64").length; Object.assign(result, {status: "ack", received});}
      else if (value.type === "file_end") Object.assign(result, {status: "done", name: file.name, size: received});
      else Object.assign(result, {status: "aborted"});
      sender.receive(result);
    }); return true;
  }});
  return {sender, messages, progress, state};
}
(async () => {
  const content = Buffer.from(Array.from({length: 8209}, (_, i) => i % 256)), a = fixture();
  const result = await a.sender.upload([new File([content], "报告📝.bin")]);
  assert.equal(result[0].name, "报告📝.bin"); assert.equal(result[0].size, content.length);
  assert.match(a.messages[0].id, /^[a-f0-9]{32}$/); assert.equal(a.messages[0].seq, 0);
  const chunks = a.messages.filter(m => m.type === "file_chunk");
  assert.deepEqual(chunks.map(m => m.offset), [0, 4096, 8192]);
  assert.deepEqual(chunks.map(m => Buffer.from(m.data, "base64").length), [4096, 4096, 17]);
  assert.deepEqual(Buffer.concat(chunks.map(m => Buffer.from(m.data, "base64"))), content);
  assert.deepEqual(a.messages.map(m => m.seq), [0, 1, 2, 3, 4]);
  assert.equal(a.progress.at(-1).phase, "done"); assert.equal(a.sender.active, false);
  const zero = fixture(); await zero.sender.upload([new File([], "empty.txt")]);
  assert.deepEqual(zero.messages.map(m => m.type), ["file_begin", "file_end"]);
  const denied = fixture(); denied.state.allowed = false;
  await assert.rejects(denied.sender.upload([new File(["x"], "x.txt")]), {code: "denied"}); assert.equal(denied.messages.length, 0);
  const tooBig = fixture(); await assert.rejects(tooBig.sender.upload([{name: "large", size: 104857601}]), {code: "invalid_size"}); assert.equal(tooBig.messages.length, 0);
  await assert.rejects(tooBig.sender.upload(Array.from({length: 17}, () => new File([], "a"))), {code: "too_many"});
  const changed = fixture({reply(v, sender) {sender.receive({type: "file_result", id: v.id, seq: v.seq, status: "error", code: "target_changed", received: 0});}});
  await assert.rejects(changed.sender.upload([new File(["x"], "x")]), {code: "target_changed"});
  assert.equal(changed.messages.filter(v => v.type === "file_begin").length, 1, "failed transfers are never automatically retried");
  const noAck = fixture({reply() {}, timeout: 15}); await assert.rejects(noAck.sender.upload([new File(["x"], "x")]), {code: "timeout"});
  const revoke = fixture({reply(v, sender) {sender.receive({type: "file_result", id: v.id, seq: -1, status: "error", code: "revoked", received: 0});}});
  await assert.rejects(revoke.sender.upload([new File(["x"], "x")]), {code: "revoked"});
  const malformed = fixture({reply(v, sender) {sender.receive({type: "file_result", id: v.id, seq: v.seq, status: "ack", received: 999});}});
  await assert.rejects(malformed.sender.upload([new File(["x"], "x")]), {code: "protocol"});
  const cancel = fixture({reply() {}, timeout: 1000}), pending = cancel.sender.upload([new File(["x"], "x")]);
  await assert.rejects(cancel.sender.upload([new File([], "other")]), {code: "busy"});
  cancel.sender.cancel(); await assert.rejects(pending, {code: "cancelled"});
  assert.equal(cancel.messages.at(-1).type, "file_abort"); assert.equal(cancel.sender.pending, null);
  console.log("PASS file sender: exact Unicode/binary chunks, strict ACK sequence, empty file, limits, denial, revocation, timeout, cancellation and no auto-retry");
})().catch(error => {console.error(error); process.exitCode = 1;});
