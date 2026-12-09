/* Same-origin, host-authorized remote input. No client identity persists. */
(function (global) {
  "use strict";
  const t = (source, values = {}) => global.DesktopViewerI18n?.t(source, values) ?? source.replace(/\{(\w+)\}/g, (match, key) => values[key] === undefined ? match : String(values[key]));
  function videoPoint(video, event, clamp = false) {
    const r = video.getBoundingClientRect(), w = video.videoWidth || video.width, h = video.videoHeight || video.height;
    if (!w || !h || !r.width || !r.height) return null;
    const scale = Math.min(r.width / w, r.height / h), cw = w * scale, ch = h * scale;
    const x = (event.clientX - r.left - (r.width - cw) / 2) / cw;
    const y = (event.clientY - r.top - (r.height - ch) / 2) / ch;
    if (!clamp && (x < 0 || x > 1 || y < 0 || y > 1)) return null;
    return {x: Math.max(0, Math.min(1, x)), y: Math.max(0, Math.min(1, y))};
  }
  class DesktopRemoteControl {
    constructor({video, button, textButton, composer, textInput, status, fileButton, fileInput, filePanel, fileProgress, fileCancel, shareLink, shareHint, ball, onOverlay, location = global.location, WebSocketClass = global.WebSocket}) {
      Object.assign(this, {video, button, textButton, composer, textInput, status, fileButton, fileInput, filePanel, fileProgress, fileCancel, shareLink, shareHint, ball, onOverlay, location, WebSocketClass});
      this.owned = false; this.pressed = new Set(); this.move = null;
      this.allowed = false; this.pasteAllowed = false;
      button.addEventListener("click", () => {
        if (this.owned) {this.send({type: "release"}); this.applyStatus({allowed: this.allowed, pasteAllowed: this.pasteAllowed});}
        else this.send({type: "claim"});
      });
      textButton.addEventListener("click", () => {composer.hidden = !composer.hidden; if (!composer.hidden) {this.onOverlay?.(); textInput.focus();}});
      composer.addEventListener("submit", event => {event.preventDefault(); if (this.owned && textInput.value) {this.send({type: "text", text: textInput.value.slice(0, 512)}); textInput.value = ""; video.focus();}});
      this.files = fileButton ? new global.DesktopRemoteFiles({send: value => this.send(value), canSend: () => this.owned && this.pasteAllowed,
        onBusy: busy => {fileCancel.textContent = t(busy ? "取消" : "关闭"); this.updateFileButton();},
        onProgress: value => {
          filePanel.hidden = false;
          const caption = value.phase === "done" ? t("已保存到 {target}：{name}", value) : t("{name} · {percent}% → {target}", {...value, percent: value.size ? Math.floor(value.received * 100 / value.size) : 0});
          if (fileProgress.textContent !== caption) fileProgress.textContent = caption;
        }}) : null;
      if (this.files) {
        fileButton.addEventListener("click", () => {if (!this.owned || !this.pasteAllowed || this.files.active) return; this.onOverlay?.(); this.choosingFiles = true; this.releaseKeys(); fileInput.click();});
        fileInput.addEventListener("change", () => {this.choosingFiles = false; const selected = Array.from(fileInput.files); fileInput.value = ""; this.uploadFiles(selected);});
        fileInput.addEventListener("cancel", () => {this.choosingFiles = false;});
        fileCancel.addEventListener("click", () => {if (this.files.active) this.files.cancel(); else filePanel.hidden = true;});
      }
      video.addEventListener("paste", event => {
        if (!this.owned) return;
        const selected = Array.from(event.clipboardData?.files || []);
        if (selected.length) {event.preventDefault(); this.releaseKeys(); this.uploadFiles(selected); return;}
        const text = event.clipboardData?.getData("text/plain");
        if (text) {event.preventDefault(); this.releaseKeys(); this.onOverlay?.(); composer.hidden = false; textInput.value = text.slice(0, 512); textInput.focus();}
      });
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
      video.addEventListener("pointercancel", () => this.suspend());
      video.addEventListener("contextmenu", event => {if (this.owned) event.preventDefault();});
      video.addEventListener("wheel", event => {
        if (!this.owned || !event.deltaY) return; event.preventDefault(); this.flushMove();
        const unit = event.deltaMode === 1 ? 40 : event.deltaMode === 2 ? 800 : 1;
        this.send({type: "wheel", delta: Math.max(-1200, Math.min(1200, -Math.sign(event.deltaY) * Math.max(120, Math.round(Math.abs(event.deltaY * unit) / 100) * 120)))});
      }, {passive: false});
      video.addEventListener("keydown", event => {
        if (!this.owned || event.isComposing || event.key === "Process" || event.key === "Dead") return;
        if ((event.ctrlKey || event.metaKey) && event.code === "KeyV") {this.releaseKeys(); return;}
        event.preventDefault(); this.flushMove();
        if (Array.from(event.key).length === 1 && !event.ctrlKey && !event.altKey && !event.metaKey) this.send({type: "text", text: event.key});
        else {this.pressed.add(event.code); this.send({type: "key", code: event.code, down: true});}
      });
      global.addEventListener("keyup", event => {
        if (this.owned && this.pressed.delete(event.code)) {event.preventDefault(); this.send({type: "key", code: event.code, down: false});}
      });
      global.addEventListener("blur", () => this.suspend());
      global.addEventListener("focus", () => {this.choosingFiles = false;});
      global.document?.addEventListener("visibilitychange", () => {if (global.document.hidden) this.suspend();});
      this.ticker = global.setInterval(() => this.flushMove(), 33);
      this.heartbeat = global.setInterval(() => this.send({type: "heartbeat"}), 2000);
      this.connect();
    }
    connect() {
      const url = new URL("control", this.location.href); url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
      this.button.disabled = true; this.button.title = t("正在连接控制服务");
      const ws = this.socket = new this.WebSocketClass(url.href);
      ws.addEventListener("message", event => {
        if (ws !== this.socket) return;
        let value; try {value = JSON.parse(event.data);} catch {return;}
        if (!value || typeof value !== "object" || Array.isArray(value)) return;
        if (value.type === "file_result") this.files?.receive(value);
        else if (value.type === "status") this.applyStatus(value);
        else if (value.type === "error") {this.applyStatus({allowed: false}); this.status.textContent = t("无法操作，请重新连接控制");}
      });
      const lost = () => {if (ws === this.socket) {this.applyStatus({allowed: false, shareAvailable: false}); this.button.title = t("控制连接已断开，刷新页面可重连"); this.status.textContent = t("控制连接已断开");}};
      ws.addEventListener("close", lost); ws.addEventListener("error", lost);
    }
    applyStatus(value) {
      const wasOwned = this.owned; this.owned = Boolean(value.owned && value.allowed);
      this.allowed = Boolean(value.allowed); this.pasteAllowed = Boolean(value.pasteAllowed);
      this.button.disabled = !value.allowed || (value.busy && !this.owned);
      const label = this.button.querySelector?.(".control-label") || this.button;
      label.textContent = t(this.owned ? "控制桌面：开" : value.busy ? "其他设备控制中" : "控制桌面：关");
      this.button.title = t(value.allowed ? "控制当前直播区域" : "请在本机直播设置中启用“允许网页控制”");
      this.button.setAttribute("aria-checked", String(this.owned));
      this.ball?.setAttribute("data-active", String(this.owned));
      this.video.controls = false; this.video.classList.toggle("remote-active", this.owned);
      this.textButton.hidden = !this.owned;
      this.updateFileButton();
      if (!this.owned || !this.pasteAllowed) this.files?.cancel("revoked");
      if (this.shareLink && Object.prototype.hasOwnProperty.call(value, "shareAvailable")) {
        let destination;
        try {const u = new URL(value.shareURL); if (value.shareAvailable && ["http:", "https:"].includes(u.protocol) && !u.username && !u.password && !u.hash) destination = u.href;} catch {}
        this.shareLink.setAttribute("aria-disabled", String(!destination)); this.shareLink.tabIndex = destination ? 0 : -1;
        if (destination) this.shareLink.href = destination; else this.shareLink.removeAttribute("href");
        this.shareLink.title = t(destination ? "打开 IM 文件传输" : "请让对方在软件中开启“IM 文件共享”");
        if (this.shareHint) {this.shareHint.hidden = Boolean(destination);this.shareHint.textContent = t("请让对方在软件中开启“IM 文件共享”");}
      }
      this.status.textContent = t(this.owned ? "正在控制 · 点击画面操作" : value.allowed ? "可申请控制" : "仅观看");
      if (!this.owned) {this.move = null; this.pressed.clear(); this.composer.hidden = true;}
      else if (!wasOwned) {this.onOverlay?.(); this.video.focus({preventScroll: true});}
    }
    send(value) {
      if (this.socket?.readyState !== 1 || this.socket.bufferedAmount > 32768) return false;
      this.socket.send(JSON.stringify(value)); return true;
    }
    flushMove() {if (this.owned && this.move) {this.send(this.move); this.move = null;}}
    releaseKeys() {for (const code of this.pressed) this.send({type: "key", code, down: false}); this.pressed.clear();}
    suspend() {this.move = null;this.pressed.clear();if(this.owned)this.send({type:"suspend"});}
    updateFileButton() {if (!this.fileButton) return; this.fileButton.hidden = !this.owned; this.fileButton.disabled = !this.pasteAllowed || Boolean(this.files?.active); this.fileButton.title = t(this.pasteAllowed ? "选择文件或在画面上粘贴文件" : "请先在电脑端开启“允许粘贴文件”");}
    async uploadFiles(selected) {
      if (!selected.length || !this.files) return;
      try {this.onOverlay?.(); this.composer.hidden = true; await this.files.upload(selected);}
      catch (error) {
        const messages = {denied: "请开启网页反控，并在电脑端允许粘贴文件", revoked: "粘贴权限或反控已关闭，传输已停止", cancelled: "已取消传输", connection: "连接中断，文件未确认传输完成", timeout: "传输超时，请重新选择文件", busy: "请等待当前文件传输结束", too_many: "一次最多选择 16 个文件", invalid_size: "单个文件不能超过 100 MiB", invalid_name: "文件名不受支持，请重命名后再试", target_unavailable: "请先在远程电脑打开目标文件夹或点击桌面", target_changed: "远程目标目录已改变，请重新粘贴", exists: "目标中已存在同名文件，请重命名后再试"};
        this.filePanel.hidden = false; this.fileProgress.textContent = t(messages[error.code] || "文件传输失败，请重试");
      }
    }
    reset() {if (this.owned) {this.move = null; this.send({type: "reset"}); this.pressed.clear(); this.applyStatus({allowed: this.allowed, pasteAllowed: this.pasteAllowed});}}
    close() {this.send({type: "release"}); this.socket?.close(); this.socket = null; global.clearInterval(this.ticker); global.clearInterval(this.heartbeat); this.applyStatus({allowed: false});}
  }
  global.DesktopRemoteControl = DesktopRemoteControl;
  if (typeof module !== "undefined") module.exports = {DesktopRemoteControl, videoPoint};
})(typeof window === "undefined" ? globalThis : window);
