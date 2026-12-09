'use strict';

// A disposable receiver for live_capture_pipeline_tests.py. The native host is
// real; replacing only its test HTML keeps unrelated viewer UI changes out of
// this capture/encoder/RTMP/SRS regression.
const assert = require('node:assert/strict');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const { chromium } = require(path.join(root,
  'lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core'));
const url = process.argv[2];
const width = Number(process.argv[3]);
const steps = Number(process.argv[4]);
const useCanvasViewer = process.argv[5] === 'canvas';
assert.match(url, /^http:\/\/127\.0\.0\.1:\d+\/CapturePipelineFixture\/$/);
assert.ok(width > 0 && Number.isInteger(steps) && steps >= 4);

async function connect(page) {
  await page.goto(url);
  if (useCanvasViewer) {
    await page.waitForFunction(expectedWidth => {
      const video = document.getElementById('video');
      const canvas = document.getElementById('desktopSurface');
      return document.body.dataset.state === 'playing' && video.readyState >= 2 &&
        video.videoWidth === expectedWidth && canvas instanceof HTMLCanvasElement &&
        canvas.width === video.videoWidth && canvas.height === video.videoHeight &&
        window.desktopCanvasViewer?.drawCount > 0;
    }, width, { timeout: 30000 });
    return;
  }
  await page.evaluate(async () => {
    const video = document.querySelector('video');
    const pc = new RTCPeerConnection({ iceServers: [] });
    window.fixturePC = pc;
    pc.addTransceiver('video', { direction: 'recvonly' });
    pc.ontrack = event => {
      video.srcObject = new MediaStream([event.track]);
      video.play().catch(() => {});
    };
    await pc.setLocalDescription(await pc.createOffer());
    if (pc.iceGatheringState !== 'complete') {
      await new Promise((resolve, reject) => {
        const timeout = setTimeout(() => reject(new Error('ICE gathering timed out')), 5000);
        pc.addEventListener('icegatheringstatechange', () => {
          if (pc.iceGatheringState === 'complete') {
            clearTimeout(timeout);
            resolve();
          }
        });
      });
    }
    const response = await fetch(location.pathname + 'whep?app=live&stream=CapturePipelineFixture', {
      method: 'POST', headers: { 'Content-Type': 'application/sdp' }, body: pc.localDescription.sdp,
    });
    if (response.status !== 201) throw new Error('WHEP returned ' + response.status);
    const lease = new URL(response.headers.get('Location'), location.href);
    if (lease.origin !== location.origin ||
        !/^\/CapturePipelineFixture\/session\/[a-f\d]{32}$/i.test(lease.pathname) ||
        lease.search || lease.hash) throw new Error('Invalid WHEP cleanup lease');
    window.fixtureClose = async () => {
      const result = await fetch(lease.href, { method: 'DELETE' });
      if (![200, 204].includes(result.status)) throw new Error('Lease cleanup failed');
      pc.close();
    };
    await pc.setRemoteDescription({ type: 'answer', sdp: await response.text() });
  });
  await page.waitForFunction(expectedWidth => {
    const video = document.querySelector('video');
    return video.readyState >= 2 && video.videoWidth === expectedWidth;
  }, width, { timeout: 30000 });
}

async function sample(page) {
  return page.evaluate(async canvasMode => {
    const video = document.querySelector('video');
    const surface = document.getElementById('desktopSurface');
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 16;
    const context = canvas.getContext('2d', { willReadFrequently: true });
    context.drawImage(canvasMode ? surface : video, 0, 0, 16, 16);
    const pixels = context.getImageData(0, 0, 16, 16).data;
    let mean = 0;
    for (let offset = 0; offset < pixels.length; offset += 4) mean += pixels[offset] / 256;
    const pc = canvasMode ? window.fixturePeers.at(-1) : window.fixturePC;
    const stats = [...(await pc.getStats()).values()].find(item =>
      item.type === 'inbound-rtp' && (item.kind === 'video' || item.mediaType === 'video'));
    return { time: video.currentTime, mean, frames: stats?.framesDecoded,
      bytes: stats?.bytesReceived, width: video.videoWidth, height: video.videoHeight,
      ...(canvasMode ? {drawCount:window.desktopCanvasViewer.drawCount,
        surfaceWidth:surface.width,surfaceHeight:surface.height,
        decoderHidden:getComputedStyle(video).display === 'none'} : {}) };
  }, useCanvasViewer);
}

async function release(page) {
  if (useCanvasViewer) {
    // Await actual reader disposal before navigation so the next viewer does
    // not race the two-client capacity limit. Pagehide must remain harmless.
    await page.evaluate(() => reader.close());
    await page.goto('about:blank');
  } else await page.evaluate(() => window.fixtureClose());
}

(async () => {
  const browser = await chromium.launch({ headless: true,
    executablePath: process.env.OWC_CHROME_EXE || 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
  try {
    const context = await browser.newContext();
    const contexts = useCanvasViewer ? [context, await browser.newContext()] : [context];
    if (useCanvasViewer) {
      const asset = await context.request.get(new URL('newviewer-canvas.js', url).href);
      assert.equal(asset.status(), 200);
      assert.match(asset.headers()['content-type'], /^application\/javascript/);
      assert.match(await asset.text(), /DesktopCanvasViewer/);
      for (const suffix of ['newviewer-canvas.js.bak', '../newviewer-canvas.js', '%2e%2e/newviewer-canvas.js']) {
        assert.notEqual((await context.request.get(url + suffix)).status(), 200, 'Only exact keyed assets may be served');
      }
      for (const viewerContext of contexts) {
        await viewerContext.addInitScript(() => {
          const NativePeer = RTCPeerConnection;
          window.fixturePeers = [];
          window.RTCPeerConnection = class extends NativePeer {
            constructor(...args) { super(...args); window.fixturePeers.push(this); }
          };
        });
      }
    } else await context.route(url, route => route.fulfill({ status: 200, contentType: 'text/html',
      body: '<!doctype html><video autoplay muted playsinline></video>' }));
    // Separate contexts keep two real viewer windows visible to the compositor;
    // a deliberately hidden tab is allowed to suspend Canvas rendering.
    const pages = useCanvasViewer ? await Promise.all(contexts.map(item => item.newPage())) :
      [await context.newPage(), await context.newPage()];
    await Promise.all(pages.map(connect));
    let previous = await Promise.all(pages.map(sample));
    const means = [[], []];
    console.log('PASS two real browser H264 receivers', JSON.stringify(previous));
    for (let step = 0; step < steps; step++) {
      await pages[0].waitForTimeout(5000);
      const current = await Promise.all(pages.map(sample));
      for (let index = 0; index < 2; index++) {
        assert.ok(current[index].time > previous[index].time + 1, 'Video clock stopped');
        assert.ok(current[index].frames > previous[index].frames, 'Decoded frame count stopped');
        assert.ok(current[index].bytes > previous[index].bytes, 'Received media stopped');
        if (useCanvasViewer) {
          assert.equal(current[index].surfaceWidth, current[index].width);
          assert.equal(current[index].surfaceHeight, current[index].height);
          assert.equal(current[index].decoderHidden, true, 'Native decoder must stay hidden');
          assert.ok(current[index].drawCount > previous[index].drawCount, 'Canvas rendering stopped');
        }
        means[index].push(current[index].mean);
      }
      console.log('PASS advancing at second', (step + 1) * 5, JSON.stringify(current));
      previous = current;
      if (step === Math.min(3, Math.floor(steps / 2) - 1)) {
        await release(pages[0]);
        await connect(pages[0]);
        previous[0] = await sample(pages[0]);
        console.log('PASS refreshed receiver obtains a current H264 keyframe');
      }
    }
    for (const values of means) assert.ok(Math.max(...values) - Math.min(...values) > 20,
      'Decoded pixels must change; advancing timestamps alone do not prove a moving picture');
    await Promise.all(pages.map(release));
    console.log('PASS moving '+(useCanvasViewer ? 'Canvas' : 'decoded')+' pixels, refresh, fan-out and explicit lease cleanup');
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
