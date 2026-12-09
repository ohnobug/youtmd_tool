/* OffWorkCountdown browser WHEP receiver. Copyright ohnobug. MIT License. */
"use strict";

class DesktopWHEPError extends Error {
  constructor(message, retryable = true) {
    super(globalThis.DesktopViewerI18n?.t(message) ?? message);
    this.retryable = retryable;
  }
}

class DesktopWHEPReader {
  static endpointFromPage(pageURL) {
    const page = new URL(pageURL);
    const match = page.pathname.match(/^(?:\/([A-Za-z0-9._~-]{1,64}))?\/(?:index\.html)?$/);
    if (!match || !/^https?:$/.test(page.protocol) || page.username || page.password) {
      throw new DesktopWHEPError("观看地址无效，请重新复制直播地址。", false);
    }
    const key = match[1] || "";
    page.pathname = `${key ? `/${key}` : ""}/whep`;
    page.search = new URLSearchParams({ app: "live", stream: key }).toString();
    page.hash = "";
    return page.href;
  }

  constructor(conf) {
    this.conf = conf;
    this.url = new URL(conf.url);
    const match = this.url.pathname.match(/^(?:\/([A-Za-z0-9._~-]{1,64}))?\/whep$/);
    const token = match?.[1] || "";
    if (!match || !/^https?:$/.test(this.url.protocol) || this.url.username || this.url.password ||
        this.url.searchParams.get("app") !== "live" || this.url.searchParams.get("stream") !== token) {
      throw new DesktopWHEPError("观看地址无效，请重新复制直播地址。", false);
    }
    this.publicPath = token ? `/${token}/` : "/";
    this.closed = false;
    this.generation = 0;
    this.failures = 0;
    this.pc = null;
    this.controller = null;
    this.sessionURL = null;
    this.retryTimer = null;
    this.connectTimer = null;
    this.disconnectTimer = null;
    this.exchangeTimer = null;
    this.start();
  }

  state(name, detail = "") {
    this.conf.onState?.(name, detail);
  }

  sessionLocation(value) {
    if (!value) throw new DesktopWHEPError("直播服务未返回观看会话，请重新连接。", false);
    const resource = new URL(value, this.url);
    const prefix = `${this.publicPath}session/`;
    const lease = resource.pathname.startsWith(prefix) ? resource.pathname.slice(prefix.length) : "";
    if (resource.origin !== this.url.origin || resource.username || resource.password ||
        resource.search || resource.hash ||
        !/^[a-f0-9]{32}$/i.test(lease)) {
      throw new DesktopWHEPError("直播服务返回的观看地址无效。", false);
    }
    return resource.href;
  }

  waitForICE(pc, signal) {
    if (pc.iceGatheringState === "complete") return Promise.resolve();
    return new Promise((resolve, reject) => {
      let timer;
      const finish = (error) => {
        clearTimeout(timer);
        pc.removeEventListener("icegatheringstatechange", changed);
        signal.removeEventListener("abort", aborted);
        error ? reject(error) : resolve();
      };
      const changed = () => { if (pc.iceGatheringState === "complete") finish(); };
      const aborted = () => finish(new DesktopWHEPError("连接已取消。"));
      timer = setTimeout(() => finish(new DesktopWHEPError("网络连接准备超时。")), 8000);
      pc.addEventListener("icegatheringstatechange", changed);
      signal.addEventListener("abort", aborted, { once: true });
      if (signal.aborted) aborted(); else changed();
    });
  }

  async start() {
    if (this.closed) return;
    const generation = ++this.generation;
    const current = () => !this.closed && this.generation === generation;
    this.state("connecting");
    try {
      if (typeof RTCPeerConnection === "undefined") {
        throw new DesktopWHEPError("当前浏览器不支持直播播放。", false);
      }
      const controller = new AbortController();
      this.controller = controller;
      const pc = new RTCPeerConnection({ iceServers: [] });
      this.pc = pc;
      // Video only, with no microphone permission or external STUN service.
      pc.addTransceiver("video", { direction: "recvonly" });
      pc.ontrack = (event) => { if (current()) this.conf.onTrack?.(event); };
      pc.onconnectionstatechange = () => {
        if (!current()) return;
        if (pc.connectionState === "connected") {
          clearTimeout(this.connectTimer);
          clearTimeout(this.disconnectTimer);
          this.failures = 0;
          this.state("connected");
        } else if (pc.connectionState === "failed") {
          this.fail(new DesktopWHEPError("连接中断。"), generation);
        } else if (pc.connectionState === "disconnected") {
          clearTimeout(this.disconnectTimer);
          this.state("reconnecting");
          this.disconnectTimer = setTimeout(() => this.fail(new DesktopWHEPError("连接中断。"), generation), 4000);
        }
      };
      this.exchangeTimer = setTimeout(() => controller.abort(), 18000);
      await pc.setLocalDescription(await pc.createOffer());
      await this.waitForICE(pc, controller.signal);
      if (!current()) return;
      // One complete SDP offer; no trickle-ICE PATCH or vendor JSON API.
      const response = await fetch(this.url.href, {
        method: "POST", headers: { "Content-Type": "application/sdp", Accept: "application/sdp" },
        body: pc.localDescription.sdp, signal: controller.signal,
        credentials: "omit", cache: "no-store", redirect: "error"
      });
      if (response.status !== 201) {
        const messages = {
          400: "当前浏览器无法协商直播画面。", 401: "暂时无法加入，可能已达观看人数上限。",
          403: "暂时无法加入，可能已达观看人数上限。", 404: "直播已结束或观看地址已失效。",
          410: "直播已结束。", 429: "观看人数已满，请稍后重试。"
        };
        throw new DesktopWHEPError(messages[response.status] || "直播服务暂时无法连接。", !messages[response.status]);
      }
      const session = this.sessionLocation(response.headers.get("Location"));
      if (!current()) { this.deleteSession(session); return; }
      this.sessionURL = session;
      const type = response.headers.get("Content-Type") || "";
      const answer = await response.text();
      if (!current()) return;
      if (!/^application\/sdp(?:;|$)/i.test(type) || !/^v=0\r?\n/.test(answer) || !answer.includes("m=video")) {
        throw new DesktopWHEPError("直播服务返回了无法播放的画面信息。", false);
      }
      await pc.setRemoteDescription({ type: "answer", sdp: answer });
      clearTimeout(this.exchangeTimer);
      if (!current()) return;
      if (pc.connectionState !== "connected") {
        this.connectTimer = setTimeout(() => this.fail(new DesktopWHEPError("画面连接超时，请检查网络。"), generation), 15000);
      }
    } catch (error) {
      if (current()) this.fail(error, generation);
    }
  }

  fail(error, generation) {
    if (this.closed || generation !== this.generation) return;
    ++this.generation;
    this.dispose();
    const retryable = error.retryable !== false;
    const message = error instanceof DesktopWHEPError ? error.message : "网络连接失败，请检查网络后重试。";
    this.conf.onError?.(message, retryable);
    if (!retryable) { this.state("error", message); return; }
    const delay = Math.min(1000 * 2 ** this.failures++, 10000);
    this.state("retrying", message);
    this.retryTimer = setTimeout(() => { this.retryTimer = null; this.start(); }, delay);
  }

  deleteSession(url) {
    // A same-origin keepalive DELETE releases capacity during pagehide too.
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3000);
    return fetch(url, { method: "DELETE", keepalive: true, credentials: "omit", redirect: "error", signal: controller.signal })
      .catch(() => {}).finally(() => clearTimeout(timer));
  }

  dispose() {
    clearTimeout(this.retryTimer);
    clearTimeout(this.connectTimer);
    clearTimeout(this.disconnectTimer);
    clearTimeout(this.exchangeTimer);
    this.retryTimer = this.connectTimer = this.disconnectTimer = this.exchangeTimer = null;
    this.controller?.abort();
    this.controller = null;
    if (this.pc) {
      this.pc.ontrack = this.pc.onconnectionstatechange = null;
      this.pc.close();
      this.pc = null;
    }
    const session = this.sessionURL;
    this.sessionURL = null;
    return session ? this.deleteSession(session) : Promise.resolve();
  }

  retry() {
    if (this.closed) return;
    ++this.generation;
    this.failures = 0;
    this.dispose();
    this.start();
  }

  close() {
    if (this.closed) return Promise.resolve();
    this.closed = true;
    ++this.generation;
    const done = this.dispose();
    this.state("closed");
    return done;
  }
}

if (typeof module !== "undefined" && module.exports) module.exports = { DesktopWHEPReader };
else globalThis.DesktopWHEPReader = DesktopWHEPReader;
