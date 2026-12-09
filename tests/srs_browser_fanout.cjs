/* Actual SRS media test: two Chrome pages, capacity, lease release/rejoin and
   moving pixels. Only native_webrtc_smoke.py supplies a verified synthetic URL. */
"use strict";
const assert = require("node:assert/strict"), fs = require("node:fs"), path = require("node:path");
const root = path.resolve(__dirname, "..");
const { chromium } = require(process.env.OWC_TEST_PLAYWRIGHT || path.join(root, "lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core"));
const width = Math.ceil(Number(process.env.OWC_TEST_WIDTH || 320) / 2) * 2;
const height = Math.ceil(Number(process.env.OWC_TEST_HEIGHT || 180) / 2) * 2;
async function movingPixels(page) {
  const pixels = await page.evaluate(async () => {
    const video = document.getElementById("video"), canvas = document.createElement("canvas");
    canvas.width = video.videoWidth;canvas.height = video.videoHeight;
    const context = canvas.getContext("2d", { willReadFrequently: true }), means = [];
    for (let i = 0; i < 8; i++) {
      context.drawImage(video, 0, 0);const data = context.getImageData(4, 4, 16, 16).data;
      let total = 0;for (let p = 0; p < data.length; p += 4) total += (data[p] + data[p + 1] + data[p + 2]) / 3;
      means.push(total / 256);await new Promise(resolve => setTimeout(resolve, 160));
    }
    return { width: video.videoWidth, height: video.videoHeight, means, time: video.currentTime };
  });
  assert.equal(pixels.width, width);assert.equal(pixels.height, height);
  assert.ok(Math.max(...pixels.means) - Math.min(...pixels.means) > 2, JSON.stringify(pixels));
  return pixels;
}
async function playing(page) {
  await page.waitForFunction(() => document.body.dataset.state === "playing", null, { timeout: 25000 });
}
(async () => {
  const url = process.argv[2];assert.match(url || "", /^http:\/\/127\.0\.0\.1:\d+\/(?:[A-Za-z0-9._~-]{1,64}\/)?$/);
  const browser = await chromium.launch({ headless: true, executablePath: process.env.OWC_TEST_BROWSER || "C:/Program Files/Google/Chrome/Application/chrome.exe" });
  const errors = [];
  try {
    const context = await browser.newContext({ viewport: { width: 960, height: 640 } });
    const first = await context.newPage(), second = await context.newPage(), third = await context.newPage();
    for (const page of [first, second, third]) page.on("pageerror", error => errors.push(error.message));
    await Promise.all([first.goto(url), second.goto(url)]);await Promise.all([playing(first), playing(second)]);
    const initial = await Promise.all([movingPixels(first), movingPixels(second)]);
    console.log("PHASE two-viewers-ready");
    console.log("PASS two actual Chrome WHEP receivers decoded changing H264 frames", JSON.stringify(initial));
    console.log("PHASE hold-two-start");
    const started = Date.now(), duration = Number(process.env.OWC_TEST_KEEPALIVE_LOOPS || 200) * 100;
    while (Date.now() - started < duration) {
      await first.waitForTimeout(500);
      for (const page of [first, second]) assert.equal(await page.locator("body").getAttribute("data-state"), "playing");
    }
    const final = await Promise.all([movingPixels(first), movingPixels(second)]);
    console.log("PHASE hold-two-finish");
    assert.ok(final[0].time > initial[0].time && final[1].time > initial[1].time);
    console.log("PASS both real browser media clocks and pixels kept advancing for", duration, "ms");
    fs.mkdirSync(path.join(root, "lib/srs-host"), { recursive: true });
    await first.screenshot({ path: path.join(root, "lib/srs-host/browser-viewer-playing.png") });
    await first.bringToFront();
    if (await first.locator("#dockPanel").isHidden()) await first.locator("#dockToggle").click();
    await first.locator("#fullscreen").click();await first.waitForFunction(() => document.fullscreenElement === document.documentElement);await first.keyboard.press("Escape");
    let rejectedPosts = 0;third.on("request", request => { if (request.method() === "POST" && new URL(request.url()).pathname.endsWith("/whep")) ++rejectedPosts; });
    const refusal = third.waitForResponse(response => response.request().method() === "POST" && new URL(response.url()).pathname.endsWith("/whep"));
    await third.goto(url);await third.waitForFunction(() => document.body.dataset.state === "error");
    assert.ok([401,403,429].includes((await refusal).status()));
    assert.ok((await third.locator("#status").textContent()).trim().length > 0);
    await third.waitForTimeout(1100);assert.equal(rejectedPosts, 1);
    console.log("PASS third real browser is rejected at capacity with no automatic retry storm");
    await first.goto("about:blank");
    console.log("PHASE one-viewer-left");
    await third.waitForTimeout(700);
    if (await third.locator("#dockPanel").isHidden()) await third.locator("#dockToggle").click();
    await third.locator("#retry").click();await playing(third);const replacement = await movingPixels(third);
    console.log("PHASE replacement-ready");
    console.log("PASS pagehide released a lease; manual retry received moving H264 in the replacement browser", JSON.stringify(replacement));
    assert.deepEqual(errors, []);
    await Promise.all([second.goto("about:blank"), third.goto("about:blank")]);
    console.log("PHASE all-viewers-closed");
    console.log("PASS real browser fullscreen, script execution and lease cleanup");
  } finally { await browser.close(); }
})().catch(error => { console.error(error);process.exitCode = 1; });
