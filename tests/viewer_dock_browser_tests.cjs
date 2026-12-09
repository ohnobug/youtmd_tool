"use strict";
const assert = require("node:assert/strict"), http = require("node:http"), fs = require("node:fs/promises"), path = require("node:path");
const root = path.resolve(__dirname, ".."), {chromium} = require(path.join(root, "lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core"));
(async () => {
  const allowed = new Set(["viewer.html", "reader.js", "newviewer-canvas.js", "control.js", "remote-files.js", "viewer-dock.js", "viewer-i18n.js"]);
  const server = http.createServer(async (req, res) => {
    const name = path.posix.basename(new URL(req.url, "http://localhost").pathname) || "viewer.html";
    if (!allowed.has(name)) {res.writeHead(404).end(); return;}
    try {res.writeHead(200, {"Content-Type": name.endsWith(".js") ? "application/javascript" : "text/html; charset=utf-8"}); res.end(await fs.readFile(path.join(root, "web", name)));} catch {res.writeHead(500).end();}
  });
  await new Promise(r => server.listen(0, "127.0.0.1", r));
  const output = path.join(root, "lib/viewer-dock"); await fs.mkdir(output, {recursive: true});
  let browser, checks = 0;
  const check = (condition, detail) => {assert.ok(condition, detail); checks++;};
  try {
    browser = await chromium.launch({headless: true, executablePath: "C:/Program Files/Google/Chrome/Application/chrome.exe"});
    const page = await browser.newPage({locale: "zh-CN"}); const errors = []; page.on("pageerror", e => errors.push(e.message));
    await page.addInitScript(() => {
      window.testMessages = [];
      class FakeSocket extends EventTarget {
        constructor() {super(); this.readyState = 1; this.bufferedAmount = 0; this.owned = false; this.allowed = true; this.pasteAllowed = true; window.testSocket = this; queueMicrotask(() => this.status());}
        status() {this.dispatchEvent(new MessageEvent("message", {data: JSON.stringify({type: "status", allowed: this.allowed, owned: this.owned, busy: this.owned, pasteAllowed: this.pasteAllowed, shareAvailable: Boolean(this.shareAvailable), shareURL: this.shareURL || ""})}));}
        send(raw) {
          const v = JSON.parse(raw); window.testMessages.push(v);
          if (v.type === "claim") {this.owned = this.allowed; queueMicrotask(() => this.status());}
          if (v.type === "release" || v.type === "reset") {this.owned = false; queueMicrotask(() => this.status());}
          if (!v.type.startsWith("file_")) return;
          let result = {type: "file_result", id: v.id, seq: v.seq, received: this.received || 0};
          if (!this.owned || !this.pasteAllowed) Object.assign(result, {status: "error", code: "denied"});
          else if (v.type === "file_begin") {this.name = v.name; this.received = 0; Object.assign(result, {status: "ready", received: 0, chunkBytes: 4096, maxBytes: 104857600, target: {kind: "explorer", displayName: "D:\\浏览器测试"}});}
          else if (v.type === "file_chunk") {this.received += atob(v.data).length; Object.assign(result, {status: "ack", received: this.received});}
          else if (v.type === "file_end") Object.assign(result, {status: "done", name: this.name, size: this.received});
          else result.status = "aborted";
          queueMicrotask(() => this.dispatchEvent(new MessageEvent("message", {data: JSON.stringify(result)})));
        }
        close() {this.readyState = 3;}
      }
      window.WebSocket = FakeSocket;
    });
    await page.goto(`http://127.0.0.1:${server.address().port}/`);
    await page.evaluate(async () => {reader?.close(); const c = document.createElement("canvas"); c.width = 1000; c.height = 600; const ctx = c.getContext("2d"); ctx.fillStyle = "#263758"; ctx.fillRect(0, 0, 1000, 600); ctx.fillStyle = "#91b5ff"; ctx.font = "32px system-ui"; ctx.fillText("YOUTMD · Desktop", 64, 90); video.srcObject = c.captureStream(5); await video.play();});
    await page.waitForFunction(() => !document.getElementById("control").disabled);
    await page.waitForFunction(()=>canvasViewer.drawCount>0 && surface.width===1000 && surface.height===600);
    check(await page.locator("video").isHidden(), "decoder video never occupies or receives input on the watch surface");
    const decodedPixel=await page.evaluate(()=>Array.from(surface.getContext("2d").getImageData(500,300,1,1).data));
    check(Math.abs(decodedPixel[0]-38)<=3&&Math.abs(decodedPixel[1]-55)<=3&&Math.abs(decodedPixel[2]-88)<=3&&decodedPixel[3]===255, "visible canvas contains the source color after video conversion: "+decodedPixel);
    check(await page.evaluate(()=>!surface.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}))), "canvas right click is blocked before remote control is granted");
    check(await page.locator("video").evaluate(v => !v.controls && !v.hasAttribute("controls")), "view-only playback never exposes native video controls");
    check(await page.locator("#startViewing").isHidden(), "normal autoplay adds no playback button over the live desktop");
    await page.evaluate(() => video.pause());
    await page.waitForFunction(() => !document.getElementById("startViewing").hidden);
    await page.click("#startViewing");
    await page.waitForFunction(() => !video.paused && document.getElementById("startViewing").hidden);
    check(await page.locator("video").evaluate(v => !v.controls), "explicit playback recovery keeps the native controls hidden");
    for (const [width, height] of [[320, 640], [390, 844], [844, 390], [1366, 768]]) {
      await page.setViewportSize({width, height});
      const bounds = await page.locator("main").boundingBox(); check(bounds.width === width && bounds.height === height, "watch surface fills the viewport");
      const media = await page.locator("#desktopSurface").boundingBox();
      check(Math.abs(media.height-height)<=1 && Math.abs(media.width/media.height-1000/600)<.01, "ordinary view fits the viewport height and preserves the source width ratio");
      check(await page.locator("main").evaluate(main => main.scrollHeight <= main.clientHeight + 1), "height fitting never introduces vertical scrolling");
      if(media.width>width) check(await page.locator("main").evaluate(main => main.scrollWidth>main.clientWidth), "a narrow ordinary viewport can scroll across the full-height desktop");
      if (await page.locator("#dockPanel").isVisible()) await page.click("#dockToggle");
      check(await page.locator("#dockPanel").isHidden(), "tools are collapsed by default");
      await page.click("#dockToggle");
      const panel = await page.locator("#dockPanel").boundingBox();
      check(panel.x >= 0 && panel.y >= 0 && panel.x + panel.width <= width && panel.y + panel.height <= height, "panel stays inside mobile and desktop viewport");
      check(await page.locator("#control").getAttribute("role") === "switch", "remote permission has switch semantics");
      check(await page.locator("#shareEntry").getAttribute("aria-disabled") === "true", "stopped IM service stays visibly disabled");
      check(await page.locator("#shareHint").isVisible() && (await page.locator("#shareHint").textContent()).includes("请让对方"), "disabled IM entry visibly explains that the host must enable sharing");
      await page.screenshot({path: path.join(output, `viewer-${width}.png`)});
      await page.click("#dockToggle");
      for (const [x, y] of [[1, 1], [width - 1, 1], [1, height - 1], [width - 1, height - 1]]) {
        const ball = await page.locator("#dockToggle").boundingBox(); await page.mouse.move(ball.x + 26, ball.y + 26); await page.mouse.down(); await page.mouse.move(x, y, {steps: 4}); await page.mouse.up();
        const b = await page.locator("#dockToggle").boundingBox(); check(b.x >= 0 && b.y >= 0 && b.x + b.width <= width && b.y + b.height <= height, "dragged ball clamps to every edge");
        check(await page.locator("#dockPanel").isHidden(), "drag release never opens tools accidentally");
      }
    }
    await page.setViewportSize({width: 390, height: 844}); await page.click("#dockToggle"); await page.click("#control");
    await page.waitForFunction(() => remote.owned);
    check(await page.evaluate(()=>remote.video===surface && !surface.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}))), "remote input targets the canvas and suppresses the local context menu");
    check(await page.locator("video").evaluate(v => !v.controls), "granting remote control never exposes native video controls");
    check(await page.locator("#dockToggle").getAttribute("data-active") === "true", "floating ball reflects granted control");
    await page.setInputFiles("#remoteFiles", {name: "中文报告.bin", mimeType: "application/octet-stream", buffer: Buffer.alloc(8209, 31)});
    await page.waitForFunction(() => document.getElementById("fileProgress").textContent.includes("已保存到"));
    check((await page.locator("#fileProgress").textContent()).includes("中文报告.bin"), "file picker uses the real chunk sender and reports the confirmed target");
    await page.evaluate(() => {const transfer = new DataTransfer(); transfer.items.add(new File(["clipboard-fixture"], "粘贴.txt", {type: "text/plain"})); surface.dispatchEvent(new ClipboardEvent("paste", {clipboardData: transfer, bubbles: true, cancelable: true}));});
    await page.waitForFunction(() => document.getElementById("fileProgress").textContent.includes("粘贴.txt") && document.getElementById("fileProgress").textContent.includes("已保存到"));
    check(await page.evaluate(() => testMessages.filter(v => v.type === "file_begin").length) === 2, "synthetic file clipboard and picker each begin exactly one transfer");
    await page.evaluate(() => {testSocket.shareAvailable = true; testSocket.shareURL = "http://127.0.0.1:8080/share/"; testSocket.status();});
    await page.waitForFunction(() => document.getElementById("shareEntry").getAttribute("aria-disabled") === "false");
    check(await page.locator("#shareEntry").getAttribute("href") === "http://127.0.0.1:8080/share/", "running IM service gets the exact authorized link");
    check(await page.locator("#shareHint").evaluate(el=>el.hidden), "enabling IM sharing removes the obsolete host-enable hint");
    await page.evaluate(() => {testSocket.pasteAllowed = false; testSocket.status();});
    await page.waitForFunction(() => document.getElementById("fileEntry").disabled);
    check(await page.locator("#fileEntry").isDisabled(), "host paste permission is distinct from ordinary remote control");
    await page.evaluate(() => {testSocket.allowed = false; testSocket.shareAvailable = false; testSocket.status();});
    await page.waitForFunction(() => !remote.owned);
    check(await page.locator("video").evaluate(v => !v.controls), "revoking control also keeps native video controls hidden");
    check(await page.locator("#shareEntry").getAttribute("href") === null, "stopped services remove stale navigation links");
    check(await page.locator("#shareHint").evaluate(el=>!el.hidden), "stopping IM sharing restores the host-enable hint");
    check(await page.locator("#control").getAttribute("aria-checked") === "false", "revocation turns the switch off");
    if (await page.locator("#dockPanel").isHidden()) await page.click("#dockToggle");
    await page.click("#fullscreen"); await page.waitForFunction(() => Boolean(document.fullscreenElement));
    const fullView=await page.evaluate(()=>({width:innerWidth,height:innerHeight,box:surface.getBoundingClientRect().toJSON(),fit:getComputedStyle(surface).objectFit,overflow:getComputedStyle(document.querySelector("main")).overflowX}));
    check(Math.abs(fullView.box.width-fullView.width)<=1 && Math.abs(fullView.box.height-fullView.height)<=1 && fullView.fit==="contain" && fullView.overflow==="hidden", "fullscreen fits the entire source proportionally into both screen dimensions");
    await page.waitForFunction(() => document.getElementById("fullscreen").textContent === DesktopViewerI18n.t("退出全屏"));
    check((await page.locator("#fullscreen").textContent()) === "退出全屏", "a user click enters true browser fullscreen");
    await page.click("#fullscreen"); await page.waitForFunction(() => !document.fullscreenElement);
    await page.waitForFunction(()=>Math.abs(surface.getBoundingClientRect().height-innerHeight)<=1 && surface.getBoundingClientRect().width>innerWidth);
    check(await page.locator("main").evaluate(main=>getComputedStyle(main).overflowX==="auto"), "leaving fullscreen restores the full-height horizontally scrollable ordinary view");
    await page.waitForFunction(() => document.getElementById("fullscreen").textContent === DesktopViewerI18n.t("进入全屏"));
    check((await page.locator("#fullscreen").textContent()) === "进入全屏", "the same floating action leaves true fullscreen");
    for (const language of ["zh-CN", "zh-TW", "en", "ru", "es", "ja", "ar"]) {
      await page.goto(`http://127.0.0.1:${server.address().port}/?lang=${language}`);
      await page.waitForFunction(code => window.DesktopViewerI18n?.locale === code && !document.getElementById("control").disabled, language);
      check(await page.locator("html").getAttribute("dir") === (language === "ar" ? "rtl" : "ltr"), "locale keeps the correct reading direction");
      check(await page.title() === await page.evaluate(() => DesktopViewerI18n.t("桌面直播")), "viewer title follows its selected locale");
      await page.click("#dockToggle");
      check(await page.locator("#shareHint").textContent() === await page.evaluate(()=>DesktopViewerI18n.t("请让对方在软件中开启“IM 文件共享”")), "IM enable instruction follows the selected locale");
      await page.evaluate(() => {testSocket.allowed = false; testSocket.status();});
      await page.waitForFunction(() => document.getElementById("control").disabled);
      check(await page.locator("#control").getAttribute("title") === await page.evaluate(() => DesktopViewerI18n.t("请在本机直播设置中启用“允许网页控制”")), "permission error hint follows the selected locale");
      const panel = await page.locator("#dockPanel").boundingBox();
      check(panel.x >= 0 && panel.x + panel.width <= 390 && panel.y >= 0 && panel.y + panel.height <= 844, "translated floating panel remains inside a narrow viewport");
      if (language === "en" || language === "ar") await page.screenshot({path: path.join(output, `viewer-${language}-tools.png`)});
      await page.evaluate(() => remote.uploadFiles([new File(["test"], "保持文件名.txt")]));
      check(await page.locator("#fileProgress").textContent() === await page.evaluate(() => DesktopViewerI18n.t("请开启网页反控，并在电脑端允许粘贴文件")), "file denial is translated without changing the file data");
      check(await page.locator("#dockPanel").isHidden() && await page.locator("#fileProgress").isVisible(), "tools collapse so the translated error remains unobscured");
      if (language === "en" || language === "ar") await page.screenshot({path: path.join(output, `viewer-${language}.png`)});
    }
    check(errors.length === 0, "all viewer scripts run without page exceptions: " + errors.join(", "));
    check(await page.evaluate(()=>{const instance=canvasViewer;window.dispatchEvent(new PageTransitionEvent("pagehide"));return instance.closed&&instance.frame===null&&surface.width===1&&surface.height===1;}), "leaving the viewer cancels drawing and releases the canvas bitmap");
    console.log(`PASS ${checks} floating viewer/mobile/permission/file UI checks; synthetic media, clipboard events and server only`);
  } finally {if (browser) await browser.close(); await new Promise(r => server.close(r));}
})().catch(error => {console.error(error); process.exitCode = 1;});
