/* WebRTC video decoding stays in the browser; only this canvas is interactive. */
(function (global) {
  "use strict";
  class DesktopCanvasViewer {
    constructor({video, canvas, onError}) {
      this.video = video; this.canvas = canvas; this.onError = onError;
      this.context = canvas.getContext("2d", {alpha: false, desynchronized: true});
      if (!this.context) throw new Error(global.DesktopViewerI18n?.t("当前浏览器无法绘制直播画面。") ?? "当前浏览器无法绘制直播画面。");
      this.frame = null; this.closed = false; this.failed = false; this.drawCount = 0; this.lastFrame = null; this.generation = 0;
      this.listeners = [];
      const listen = (target, name, callback) => {target.addEventListener(name, callback); this.listeners.push([target, name, callback]);};
      listen(video, "playing", () => this.start());
      for (const name of ["loadeddata", "resize"]) listen(video, name, () => this.paint(true));
      for (const name of ["pause", "ended"]) listen(video, name, () => this.stop());
      listen(video, "emptied", () => this.clear());
      listen(canvas, "contextmenu", event => event.preventDefault());
      listen(global.document, "visibilitychange", () => {if (global.document.hidden) this.stop(); else this.start();});
      this.clear();
    }
    paint(force = false) {
      const video = this.video, canvas = this.canvas;
      if (this.closed || global.document.hidden || video.readyState < 2 || !video.videoWidth || !video.videoHeight) return false;
      let quality;
      try {quality = video.getVideoPlaybackQuality?.();} catch {}
      const count = quality?.totalVideoFrames ?? video.webkitDecodedFrameCount;
      const frame = Number.isFinite(count) ? count : video.currentTime;
      if (!force && this.lastFrame === frame) return false;
      try {
        // The stream is already a physical-pixel image. Preserve its native
        // bitmap dimensions instead of multiplying it by devicePixelRatio.
        if (canvas.width !== video.videoWidth || canvas.height !== video.videoHeight) {
          canvas.width = video.videoWidth; canvas.height = video.videoHeight;
        }
        this.context.drawImage(video, 0, 0, canvas.width, canvas.height);
        this.lastFrame = frame; ++this.drawCount;
        return true;
      } catch (error) {this.failed = true; this.stop(); this.onError?.(error); return false;}
    }
    start() {
      if (this.closed || this.failed || global.document.hidden || this.video.paused || this.frame !== null) return;
      const generation = this.generation;
      this.paint(true);
      if (this.failed) return;
      const render = () => {
        if (this.closed || generation !== this.generation) return;
        this.frame = null;
        if (this.closed || global.document.hidden || this.video.paused) return;
        this.paint();
        if (!this.failed && !this.closed) this.frame = global.requestAnimationFrame(render);
      };
      this.frame = global.requestAnimationFrame(render);
    }
    stop() {
      ++this.generation;
      if (this.frame !== null) global.cancelAnimationFrame(this.frame);
      this.frame = null;
    }
    clear() {
      this.stop(); this.lastFrame = null; this.failed = false;
      if (this.closed) return;
      this.context.fillStyle = "#080c15";
      this.context.fillRect(0, 0, this.canvas.width, this.canvas.height);
    }
    close() {
      if (this.closed) return;
      this.stop(); this.closed = true;
      for (const [target, name, callback] of this.listeners) target.removeEventListener(name, callback);
      this.listeners.length = 0;
      this.canvas.width = this.canvas.height = 1;
      this.context = null;
    }
  }
  global.DesktopCanvasViewer = DesktopCanvasViewer;
  if (typeof module !== "undefined") module.exports = {DesktopCanvasViewer};
})(typeof window === "undefined" ? globalThis : window);
