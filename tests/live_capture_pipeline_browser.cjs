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
assert.match(url, /^http:\/\/127\.0\.0\.1:\d+\/CapturePipelineFixture\/$/);
assert.ok(width > 0 && Number.isInteger(steps) && steps >= 4);

async function connect(page) {
  await page.goto(url);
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
  return page.evaluate(async () => {
    const video = document.querySelector('video');
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 16;
    const context = canvas.getContext('2d', { willReadFrequently: true });
    context.drawImage(video, 0, 0, 16, 16);
    const pixels = context.getImageData(0, 0, 16, 16).data;
    let mean = 0;
    for (let offset = 0; offset < pixels.length; offset += 4) mean += pixels[offset] / 256;
    const stats = [...(await window.fixturePC.getStats()).values()].find(item =>
      item.type === 'inbound-rtp' && (item.kind === 'video' || item.mediaType === 'video'));
    return { time: video.currentTime, mean, frames: stats?.framesDecoded,
      bytes: stats?.bytesReceived, width: video.videoWidth, height: video.videoHeight };
  });
}

(async () => {
  const browser = await chromium.launch({ headless: true,
    executablePath: process.env.OWC_CHROME_EXE || 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
  try {
    const context = await browser.newContext();
    await context.route(url, route => route.fulfill({ status: 200, contentType: 'text/html',
      body: '<!doctype html><video autoplay muted playsinline></video>' }));
    const pages = [await context.newPage(), await context.newPage()];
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
        means[index].push(current[index].mean);
      }
      console.log('PASS advancing at second', (step + 1) * 5, JSON.stringify(current));
      previous = current;
      if (step === Math.min(3, Math.floor(steps / 2) - 1)) {
        await pages[0].evaluate(() => window.fixtureClose());
        await connect(pages[0]);
        previous[0] = await sample(pages[0]);
        console.log('PASS refreshed receiver obtains a current H264 keyframe');
      }
    }
    for (const values of means) assert.ok(Math.max(...values) - Math.min(...values) > 20,
      'Decoded pixels must change; advancing timestamps alone do not prove a moving picture');
    await Promise.all(pages.map(page => page.evaluate(() => window.fixtureClose())));
    console.log('PASS moving decoded pixels, refresh, fan-out and explicit lease cleanup');
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
