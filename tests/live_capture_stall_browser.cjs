'use strict';
// Deliberately interrupt only encoded-media delivery. The host, WebRTC transport
// and actual viewer/control HTTP remain live. No remote-input methods are used.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const { chromium } = require(path.join(root,
  'lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core'));
const [url, pauseFile, mode, baselineReader] = process.argv.slice(2);
assert.match(url, /^http:\/\/127\.0\.0\.1:\d+\/CapturePipelineFixture\/$/);
assert.ok(['baseline', 'current'].includes(mode));
assert.ok(path.resolve(pauseFile).startsWith(path.join(root, 'lib/live-capture-pipeline') + path.sep));

function encodedTime() {
  try {
    const buffer = fs.readFileSync(pauseFile + '.encoded');
    return buffer.length === 8 ? buffer.readBigInt64LE() : 0n;
  } catch { return 0n; }
}

async function sample(page) {
  return page.evaluate(async () => {
    const pc = window.fixturePeers.at(-1);
    const inbound = [...(await pc.getStats()).values()].find(item =>
      item.type === 'inbound-rtp' && (item.kind === 'video' || item.mediaType === 'video'));
    const video = document.getElementById('video');
    const surface = document.getElementById('desktopSurface');
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 16;
    const context = canvas.getContext('2d', { willReadFrequently: true });
    if (video.readyState >= 2) context.drawImage(surface || video, 0, 0, 16, 16);
    const data = context.getImageData(0, 0, 16, 16).data;
    let mean = 0;
    for (let index = 0; index < data.length; index += 4) mean += data[index] / 256;
    return { peers: window.fixturePeers.length, connected: pc.connectionState,
      frames: inbound?.framesDecoded || 0, mean, state: document.body.dataset.state,
      status: document.getElementById('status').textContent,
      ...(surface ? {drawCount:window.desktopCanvasViewer.drawCount,
        surfaceWidth:surface.width,surfaceHeight:surface.height,
        decoderHidden:getComputedStyle(video).display === 'none'} : {}) };
  });
}

(async () => {
  const browser = await chromium.launch({ headless: true,
    executablePath: process.env.OWC_CHROME_EXE || 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
  try {
    const page = await browser.newPage();
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.addInitScript(() => {
      const NativePeer = RTCPeerConnection;
      window.fixturePeers = [];
      window.RTCPeerConnection = class extends NativePeer {
        constructor(...args) { super(...args); window.fixturePeers.push(this); }
      };
      window.fixtureStates = [];
      addEventListener('DOMContentLoaded', () => new MutationObserver(() => {
        window.fixtureStates.push(document.body.dataset.state);
      }).observe(document.body, { attributes: true, attributeFilter: ['data-state'] }));
    });
    if (mode === 'baseline') {
      const oldSource = fs.readFileSync(baselineReader, 'utf8');
      await page.route(new URL('reader.js', url).href,
        route => route.fulfill({ status: 200, contentType: 'application/javascript', body: oldSource }));
    }
    await page.goto(url);
    await page.waitForFunction(() => document.body.dataset.state === 'playing' &&
      document.getElementById('video').videoWidth === 1920, null, { timeout: 30000 });
    await page.waitForTimeout(2500);
    const started = await sample(page);
    assert.equal(started.connected, 'connected');
    if ('drawCount' in started) {
      assert.ok(started.drawCount > 0);
      assert.equal(started.surfaceWidth, 1920);
      assert.equal(started.surfaceHeight, 1032);
      assert.equal(started.decoderHidden, true);
    }
    fs.writeFileSync(pauseFile, 'pause only access-unit transmission');
    await page.waitForTimeout(3500);
    const stalled = await sample(page);
    const heartbeat = encodedTime();
    assert.ok(heartbeat > 0n, 'Encoded output must still be active while transmission is paused');
    assert.equal(stalled.connected, 'connected');
    console.log('PASS induced media gap while transport remains connected', JSON.stringify(stalled));

    if (mode === 'baseline') {
      await page.waitForTimeout(14000);
      const unchanged = await sample(page);
      assert.equal(unchanged.connected, 'connected');
      assert.equal(unchanged.frames, stalled.frames, 'The old reader must still show stale media');
      assert.equal(unchanged.mean, stalled.mean, 'The old picture must be unchanged');
      assert.equal(unchanged.peers, started.peers, 'Old reader unexpectedly reconnected');
      assert.ok(encodedTime() > heartbeat, 'Encoding stopped; this would not isolate delivery');
      assert.equal((await page.request.get(url)).status(), 200, 'Viewer HTTP must remain available');
      console.log('PASS RED evidence: old reader remains frozen on a connected transport after 17 seconds');
    } else {
      await page.waitForFunction(() => window.fixtureStates.includes('retrying'), null, { timeout: 18000 });
      assert.ok(encodedTime() > heartbeat, 'Encoding must continue through watchdog detection');
      assert.equal((await page.request.get(url)).status(), 200);
      console.log('PASS watchdog detected a stalled picture with the host still available');
    }
    fs.unlinkSync(pauseFile);
    await page.waitForFunction(previous => {
      const pc = window.fixturePeers.at(-1), video = document.getElementById('video');
      return pc.connectionState === 'connected' && document.body.dataset.state === 'playing' &&
        video.readyState >= 2 && (previous === 'baseline' || window.fixturePeers.length >= 2);
    }, mode, { timeout: 30000 });
    let recovered = await sample(page);
    const deadline = Date.now() + 15000;
    const means = [];
    do {
      await page.waitForTimeout(1000);
      recovered = await sample(page);
      means.push(recovered.mean);
    } while ((means.length < 3 || Math.max(...means) - Math.min(...means) < 20) && Date.now() < deadline);
    assert.ok(Math.max(...means) - Math.min(...means) > 20, 'Actual decoded moving pixels did not recover');
    assert.ok(recovered.frames > 5);
    if (mode === 'current') assert.ok(recovered.peers >= 2, 'A new receiver must be negotiated');
    if ('drawCount' in recovered) {
      assert.ok(recovered.drawCount > stalled.drawCount + 5, 'Canvas did not resume its render cycle');
      assert.equal(recovered.surfaceWidth, 1920);
      assert.equal(recovered.surfaceHeight, 1032);
      assert.equal(recovered.decoderHidden, true);
    }
    assert.deepEqual(errors, []);
    console.log('PASS resumed moving pixels in actual viewer', JSON.stringify({ mode, ...recovered, means }));
    await page.goto('about:blank'); // actual pagehide must release its WHEP lease.
  } finally {
    if (fs.existsSync(pauseFile)) fs.unlinkSync(pauseFile);
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
