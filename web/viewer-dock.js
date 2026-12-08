(function (global) {
  "use strict";
  const t = source => global.DesktopViewerI18n?.t(source) ?? source;
  class DesktopViewerDock {
    constructor(root) {
      this.root = root; this.button = root.querySelector("#dockToggle"); this.panel = root.querySelector("#dockPanel");
      this.button.addEventListener("click", () => {if (this.ignoreClick) {this.ignoreClick = false; return;} this.toggle();});
      this.button.addEventListener("pointerdown", e => {
        if (e.button !== 0) return;
        const r = this.button.getBoundingClientRect();
        this.drag = {id: e.pointerId, x: e.clientX, y: e.clientY, left: r.left, top: r.top, moved: false};
        this.button.setPointerCapture(e.pointerId);
      });
      this.button.addEventListener("pointermove", e => {
        const d = this.drag; if (!d || d.id !== e.pointerId) return;
        if (Math.hypot(e.clientX - d.x, e.clientY - d.y) < 5 && !d.moved) return;
        d.moved = true; this.place(d.left + e.clientX - d.x, d.top + e.clientY - d.y);
      });
      const finish = e => {if (this.drag?.id !== e.pointerId) return; this.ignoreClick = this.drag.moved; this.drag = null; if (this.button.hasPointerCapture(e.pointerId)) this.button.releasePointerCapture(e.pointerId);};
      this.button.addEventListener("pointerup", finish); this.button.addEventListener("pointercancel", finish);
      global.addEventListener("resize", () => {const r = this.button.getBoundingClientRect(); this.place(r.left, r.top);});
      global.document.addEventListener("pointerdown", e => {if (!root.contains(e.target)) this.toggle(false);});
      root.addEventListener("keydown", e => {if (e.key === "Escape" && !this.panel.hidden) {e.preventDefault(); e.stopPropagation(); this.toggle(false); this.button.focus();}});
    }
    place(x, y) {
      const r = this.button.getBoundingClientRect();
      this.root.style.right = "auto"; this.root.style.bottom = "auto";
      this.root.style.left = Math.max(8, Math.min(x, global.innerWidth - r.width - 8)) + "px";
      this.root.style.top = Math.max(8, Math.min(y, global.innerHeight - r.height - 8)) + "px";
      this.layoutPanel();
    }
    layoutPanel() {
      if (this.panel.hidden) return;
      const b = this.button.getBoundingClientRect(), p = this.panel.getBoundingClientRect();
      this.panel.style.left = Math.max(12, Math.min(b.right - p.width, global.innerWidth - p.width - 12)) + "px";
      const y = b.top - p.height - 10 >= 12 ? b.top - p.height - 10 : b.bottom + 10;
      this.panel.style.top = Math.max(12, Math.min(y, global.innerHeight - p.height - 12)) + "px";
    }
    toggle(open = this.panel.hidden) {
      this.panel.hidden = !open; this.button.setAttribute("aria-expanded", String(open));
      this.button.setAttribute("aria-label", t(open ? "收起直播工具" : "打开直播工具")); this.layoutPanel();
    }
  }
  global.DesktopViewerDock = DesktopViewerDock;
})(typeof window === "undefined" ? globalThis : window);
