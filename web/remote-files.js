(function (global) {
  "use strict";
  const MAX_BYTES = 100 * 1024 * 1024, CHUNK_BYTES = 4096;
  class RemoteFileError extends Error { constructor(code) {super(code); this.code = code;} }
  class DesktopRemoteFiles {
    constructor({send, canSend, onProgress = () => {}, onBusy = () => {}, timeout = 15000, crypto = global.crypto}) {
      Object.assign(this, {send, canSend, onProgress, onBusy, timeout, crypto}); this.active = false; this.pending = null;
    }
    receive(value) {
      if (value.type !== "file_result" || value.id !== this.id) return false;
      if (value.seq === -1 && value.status === "error") {this.rejectPending(new RemoteFileError(value.code || "revoked")); this.cancelled = true; return true;}
      const p = this.pending; if (!p || value.seq !== p.seq) return false;
      this.pending = null; clearTimeout(p.timer);
      if (value.status === "error") p.reject(new RemoteFileError(value.code || "io_error")); else p.resolve(value);
      return true;
    }
    rejectPending(error) {
      const p = this.pending; if (!p) return;
      this.pending = null; clearTimeout(p.timer); p.reject(error);
    }
    request(value) {
      if (this.cancelled) return Promise.reject(new RemoteFileError("cancelled"));
      if (!this.canSend()) return Promise.reject(new RemoteFileError("denied"));
      this.seq = value.seq;
      return new Promise((resolve, reject) => {
        const p = {seq: value.seq, resolve, reject};
        p.timer = setTimeout(() => {if (this.pending === p) {this.pending = null; reject(new RemoteFileError("timeout"));}}, this.timeout);
        this.pending = p;
        try {if (!this.send(value)) this.rejectPending(new RemoteFileError("connection"));}
        catch {this.rejectPending(new RemoteFileError("connection"));}
      });
    }
    cancel(code = "cancelled") {
      if (!this.active) return;
      this.cancelled = true;
      if (this.id) {try {this.send({type: "file_abort", id: this.id, seq: this.seq + 1});} catch {}}
      this.rejectPending(new RemoteFileError(code));
    }
    async upload(files) {
      if (this.active) throw new RemoteFileError("busy");
      const list = Array.from(files || []);
      if (!list.length) return [];
      if (list.length > 16) throw new RemoteFileError("too_many");
      if (!this.canSend()) throw new RemoteFileError("denied");
      for (const file of list) if (!Number.isSafeInteger(file.size) || file.size < 0 || file.size > MAX_BYTES || typeof file.name !== "string") throw new RemoteFileError("invalid_size");
      this.active = true; this.cancelled = false; this.onBusy(true);
      const completed = [];
      try {
        for (let index = 0; index < list.length; index++) {
          const file = list[index], random = new Uint8Array(16); this.crypto.getRandomValues(random);
          this.id = Array.from(random, b => b.toString(16).padStart(2, "0")).join(""); this.seq = 0;
          const ready = await this.request({type: "file_begin", id: this.id, seq: 0, name: file.name, size: file.size});
          if (ready.status !== "ready" || ready.received !== 0 || ready.chunkBytes !== CHUNK_BYTES || !Number.isSafeInteger(ready.maxBytes) || ready.maxBytes < file.size) throw new RemoteFileError("protocol");
          const target = typeof ready.target?.displayName === "string" ? ready.target.displayName : "";
          let offset = 0;
          this.onProgress({phase: "sending", name: file.name, received: 0, size: file.size, target, index, count: list.length});
          while (offset < file.size) {
            const bytes = new Uint8Array(await file.slice(offset, offset + CHUNK_BYTES).arrayBuffer());
            const data = global.btoa(String.fromCharCode(...bytes));
            const ack = await this.request({type: "file_chunk", id: this.id, seq: this.seq + 1, offset, data});
            if (ack.status !== "ack" || ack.received !== offset + bytes.length) throw new RemoteFileError("protocol");
            offset = ack.received;
            this.onProgress({phase: "sending", name: file.name, received: offset, size: file.size, target, index, count: list.length});
          }
          const done = await this.request({type: "file_end", id: this.id, seq: this.seq + 1});
          if (done.status !== "done" || done.received !== file.size || done.size !== file.size) throw new RemoteFileError("protocol");
          completed.push(done); this.onProgress({phase: "done", name: done.name || file.name, received: file.size, size: file.size, target, index, count: list.length});
          this.id = null;
        }
        return completed;
      } catch (error) {
        this.cancel(error.code || "connection"); throw error;
      } finally {
        this.rejectPending(new RemoteFileError("cancelled")); this.active = false; this.id = null; this.onBusy(false);
      }
    }
  }
  global.DesktopRemoteFiles = DesktopRemoteFiles;
  if (typeof module !== "undefined") module.exports = {DesktopRemoteFiles, RemoteFileError};
})(typeof window === "undefined" ? globalThis : window);
