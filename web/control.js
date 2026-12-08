/* Same-origin, host-authorized remote input. No client identity persists. */
(function (global) {
  "use strict";
  function videoPoint(video, event, clamp = false) {
    const r = video.getBoundingClientRect(), w = video.videoWidth, h = video.videoHeight;
    if (!w || !h || !r.width || !r.height) return null;
    const scale = Math.min(r.width / w, r.height / h), cw = w * scale, ch = h * scale;
    const x = (event.clientX - r.left - (r.width - cw) / 2) / cw;
    const y = (event.clientY - r.top - (r.height - ch) / 2) / ch;
    if (!clamp && (x < 0 || x > 1 || y < 0 || y > 1)) return null;
    return {x: Math.max(0, Math.min(1, x)), y: Math.max(0, Math.min(1, y))};
  }
  class DesktopRemoteControl {
    constructor({video, button, textButton, composer, textInput, status, location = global.location, WebSocketClass = global.WebSocket}) {
      Object.assign(this, {video, button, textButton, composer, textInput, status, location, WebSocketClass});
      this.owned = false; this.pressed = new Set(); this.move = null;
      button.addEventListener("click", () => this.send({type: this.owned ? "release" : "claim"}));
      textButton.addEventListener("click", () => {composer.hidden = !composer.hidden; if (!composer.hidden) textInput.focus();});
      composer.addEventListener("submit", event => {event.preventDefault(); if (this.owned && textInput.value) {this.send({type: "text", text: textInput.value.slice(0, 512)}); textInput.value = ""; video.focus();}});
      video.tabIndex = 0;
      video.addEventListener("pointerdown", event => {
        if (!this.owned || event.button > 2) return;
        const p = videoPoint(video, event); if (!p) return;
        event.preventDefault(); video.focus({preventScroll: true}); video.setPointerCapture?.(event.pointerId);
        this.flushMove(); this.send({type: "button", ...p, button: event.button, down: true});
      });
      video.addEventListener("pointermove", event => {
        if (!this.owned) return; const p = videoPoint(video, event, video.hasPointerCapture?.(event.pointerId));
        if (p) this.move = {type: "move", ...p};
      });
      video.addEventListener("pointerup", event => {
        if (!this.owned || event.button > 2) return; const p = videoPoint(video, event, true); if (!p) return;
        event.preventDefault(); this.flushMove(); this.send({type: "button", ...p, button: event.button, down: false});
        if (video.hasPointerCapture?.(event.pointerId)) video.releasePointerCapture(event.pointerId);
      });
      video.addEventListener("pointercancel", () => this.reset());
      video.addEventListener("contextmenu", event => {if (this.owned) event.preventDefault();});
      video.addEventListener("wheel", event => {
        if (!this.owned || !event.deltaY) return; event.preventDefault(); this.flushMove();
        const unit = event.deltaMode === 1 ? 40 : event.deltaMode === 2 ? 800 : 1;
        this.send({type: "wheel", delta: Math.max(-1200, Math.min(1200, -Math.sign(event.deltaY) * Math.max(120, Math.round(Math.abs(event.deltaY * unit) / 100) * 120)))});
      }, {passive: false});
      video.addEventListener("keydown", event => {
        if (!this.owned || event.isComposing || event.key === "Process" || event.key === "Dead") return;
        event.preventDefault(); this.flushMove();
        if (Array.from(event.key).length === 1 && !event.ctrlKey && !event.altKey && !event.metaKey) this.send({type: "text", text: event.key});
        else {this.pressed.add(event.code); this.send({type: "key", code: event.code, down: true});}
      });
      global.addEventListener("keyup", event => {
        if (this.owned && this.pressed.delete(event.code)) {event.preventDefault(); this.send({type: "key", code: event.code, down: false});}
      });
      global.addEventListener("blur", () => this.reset());
      global.document?.addEventListener("visibilitychange", () => {if (global.document.hidden) this.reset();});
      this.ticker = global.setInterval(() => this.flushMove(), 33);
      this.heartbeat = global.setInterval(() => this.send({type: "heartbeat"}), 2000);
      this.connect();
    }
    connect() {
      const url = new URL("control", this.location.href); url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
      this.button.disabled = true; this.button.title = "正在连接控制服务";
      const ws = this.socket = new this.WebSocketClass(url.href);
      ws.addEventListener("message", event => {
        if (ws !== this.socket) return;
        let value; try {value = JSON.parse(event.data);} catch {return;}
        if (value.type === "status") this.applyStatus(value);
        else if (value.type === "error") {this.applyStatus({allowed: false}); this.status.textContent = "无法操作，请重新连接控制";}
      });
      const lost = () => {if (ws === this.socket) {this.applyStatus({allowed: false}); this.button.title = "控制连接已断开，刷新页面可重连"; this.status.textContent = "控制连接已断开";}};
      ws.addEventListener("close", lost); ws.addEventListener("error", lost);
    }
    applyStatus(value) {
      const wasOwned = this.owned; this.owned = Boolean(value.owned && value.allowed);
      this.button.disabled = !value.allowed || (value.busy && !this.owned);
      const label = this.button.querySelector?.(".control-label") || this.button;
      label.textContent = this.owned ? "网页反控：开" : value.busy ? "其他设备控制中" : "网页反控：关";
      this.button.title = value.allowed ? "控制当前直播区域" : "请在本机直播设置中启用“允许网页控制”";
      this.button.setAttribute("aria-checked", String(this.owned));
      this.video.controls = !this.owned; this.video.classList.toggle("remote-active", this.owned);
      this.textButton.hidden = !this.owned;
      this.status.textContent = this.owned ? "正在控制 · 点击画面操作" : value.allowed ? "可申请控制" : "仅观看";
      if (!this.owned) {this.move = null; this.pressed.clear(); this.composer.hidden = true;}
      else if (!wasOwned) this.video.focus({preventScroll: true});
    }
    send(value) {
      if (this.socket?.readyState !== 1 || this.socket.bufferedAmount > 32768) return false;
      this.socket.send(JSON.stringify(value)); return true;
    }
    flushMove() {if (this.owned && this.move) {this.send(this.move); this.move = null;}}
    reset() {if (this.owned) {this.move = null; this.send({type: "reset"}); this.pressed.clear();}}
    close() {this.send({type: "release"}); this.socket?.close(); this.socket = null; global.clearInterval(this.ticker); global.clearInterval(this.heartbeat); this.applyStatus({allowed: false});}
  }
  global.DesktopRemoteControl = DesktopRemoteControl;
  if (typeof module !== "undefined") module.exports = {DesktopRemoteControl, videoPoint};
})(typeof window === "undefined" ? globalThis : window);
