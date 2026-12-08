/* Actual FPC HTTP metadata + independent headless browsers; no live desktop. */
'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),readline=require('node:readline'),http=require('node:http'),{spawn}=require('node:child_process');
const root=path.resolve(__dirname,'..'),out=path.join(root,'lib/share-desktop-link');
const {chromium}=require(path.join(root,'lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core'));
let service,browser,viewer,url,checks=0,mode='native',metadataRequests=0,viewerRequests=0;
const lines=[],waiters=[],errors=[],endpoints=[];
function check(value,label){assert.ok(value,label);checks++;console.log('PASS',label)}
function nextLine(){if(lines.length)return Promise.resolve(lines.shift());return new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error('private server response timeout')),15000);waiters.push(value=>{clearTimeout(timer);resolve(value)})})}
async function command(text){service.stdin.write(text+'\n');assert.equal(await nextLine(),url)}
async function refresh(page){await page.evaluate(()=>window.dispatchEvent(new Event('focus')))}
async function ready(page,wanted){
 // Wait for this refresh's real response even if the button already had the
 // expected state, so every malformed/unsafe variant is actually exercised.
 await page.waitForTimeout(40);
 const response=page.waitForResponse(value=>new URL(value.url()).search==='?services=1',{timeout:6500});
 await refresh(page);await (await response).body();await page.waitForTimeout(35);
 await page.waitForFunction(enabled=>document.querySelector('#desktop-share').disabled!==enabled,wanted,{timeout:6500});
}
async function openViewer(page,expected){
 const popupPromise=page.context().waitForEvent('page');await page.locator('#desktop-share').click();const popup=await popupPromise;
 await popup.waitForURL(expected);await popup.waitForLoadState('domcontentloaded');
 check(popup.url()===expected,'explicit viewer click opens the exact current host-provided address');
 check(await popup.evaluate(()=>window.opener===null),'viewer tab has no opener authority over the file/chat page');await popup.close();
}
(async()=>{
 fs.mkdirSync(out,{recursive:true});const fixture=path.join(out,'fixture-'+crypto.randomUUID());fs.mkdirSync(path.join(fixture,'资料 & emoji😀'),{recursive:true});fs.writeFileSync(path.join(fixture,'download.txt'),'synthetic download');
 try{
  viewer=http.createServer((request,response)=>{viewerRequests++;response.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});response.end('<!doctype html><title>Synthetic desktop target</title><p>Isolated viewing endpoint</p>')});
  await new Promise(resolve=>viewer.listen(0,'127.0.0.1',resolve));const liveURL=`http://127.0.0.1:${viewer.address().port}/public-live_key.42~/`,secondURL=`http://127.0.0.1:${viewer.address().port}/second-live/`;
  service=spawn(process.env.SHARE_STATE_TEST_EXE||path.join(out,'bin/share_state_tests.exe'),['serve',fixture],{cwd:root,stdio:['pipe','pipe','pipe']});service.stderr.on('data',data=>process.stderr.write(data));
  readline.createInterface({input:service.stdout}).on('line',line=>{const next=waiters.shift();if(next)next(line.trim());else lines.push(line.trim())});url=await nextLine();assert.equal(new URL(url).hostname,'127.0.0.1');
  browser=await chromium.launch({headless:true,executablePath:process.env.OWC_TEST_BROWSER||'C:/Program Files/Google/Chrome/Application/chrome.exe'});
  const context=await browser.newContext({viewport:{width:1366,height:900}}),page=await context.newPage();page.on('pageerror',error=>errors.push(error.message));
  await context.route(value=>value.search==='?services=1',async route=>{
   metadataRequests++;endpoints.push(route.request().url());
   if(mode==='native')return route.continue();
   if(mode==='503'||mode==='403')return route.fulfill({status:Number(mode),body:'synthetic unavailable'});
   if(mode==='invalid-json')return route.fulfill({status:200,contentType:'application/json',body:'<invalid>'});
   if(mode==='html')return route.fulfill({status:200,contentType:'text/html',body:'<p>not metadata</p>'});
   const data=mode==='preview'?{desktopAvailable:false,desktopURL:liveURL}:mode==='malformed'?{desktopAvailable:'true',desktopURL:liveURL}:{desktopAvailable:true,desktopURL:mode};
   return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify(data)});
  });
  await page.goto(url);await ready(page,false);
  check(await page.locator('#desktop-share').isDisabled(),'a stopped publisher is a visibly disabled native browser button');
  check((await page.locator('#desktop-share-state').textContent())==='未开播','idle availability is communicated without exposing a preview as a running stream');
  check(viewerRequests===0,'loading the share page never opens or requests a viewing target automatically');
  check(endpoints.every(value=>new URL(value).pathname==='/'&&new URL(value).search==='?services=1'),'metadata uses only the authenticated current-directory GET route');
  mode='preview';await ready(page,false);check(await page.locator('#desktop-share').isDisabled(),'a valid pre-generated URL with desktopAvailable=false cannot enable watching');mode='native';
  await command('desktop-link='+liveURL);await ready(page,true);
  check((await page.locator('#desktop-share-state').textContent())==='直播中','actual host readiness enables the clearly named desktop sharing entry');await openViewer(page,liveURL);
  await command('chat-off');await command('upload-off');await page.waitForFunction(()=>document.querySelector('#sharing-layout').dataset.chatEnabled==='false');await ready(page,true);
  check(await page.locator('#chat-panel').isHidden()&&await page.locator('#desktop-share').isEnabled(),'desktop watching remains independent of disabled chat and uploads');
  const download=await context.request.get(new URL('download.txt',url).href);check(download.ok()&&await download.text()==='synthetic download','adding a desktop entry preserves actual file downloads');
  await page.locator('#qr-open').click();await page.waitForFunction(()=>document.querySelector('#qr-image').naturalWidth>0&&!document.querySelector('#qr-image').hidden);check(await page.locator('#qr-address').textContent()===url,'file-sharing QR still describes the current file page rather than the desktop viewer');await page.locator('#qr-close').click();
  await command('desktop-off');await ready(page,false);check(await page.locator('#desktop-share').isDisabled(),'stopping the real host immediately disables watching on the next status refresh');
  const beforePages=context.pages().length;await page.locator('#desktop-share').evaluate(button=>button.click());check(context.pages().length===beforePages,'disabled entry cannot open the previous stream URL');
  await command('desktop-link='+secondURL);await ready(page,true);await openViewer(page,secondURL);
  await page.locator('a.folder-row').filter({hasText:'资料 & emoji😀'}).click();await ready(page,true);
  check(endpoints.some(value=>decodeURIComponent(new URL(value).pathname)==='/资料 & emoji😀/'),'Unicode nested directories poll their own authenticated status route');
  await openViewer(page,secondURL);
  for(const width of[320,390,768,1366]){
   await page.setViewportSize({width,height:800});const geometry=await page.locator('#desktop-share').evaluate(button=>{const r=button.getBoundingClientRect();return{left:r.left,right:r.right,height:r.height,overflow:document.documentElement.scrollWidth>innerWidth}});
   check(geometry.left>=0&&geometry.right<=width&&!geometry.overflow&&geometry.height>=(width<=760?44:40),'desktop entry fits the '+width+'px layout with a complete touch target');
   await page.screenshot({path:path.join(out,'share-desktop-'+width+'.png')});
  }
  for(const bad of['javascript:alert(1)','data:text/html,bad','https://127.0.0.1/stream/','http://user:secret@127.0.0.1/stream/','http://example.com/stream/','http://127.0.0.1/stream/?x=1','http://127.0.0.1/stream/#bad','/stream/','http://0.0.0.0/stream/','http://127.0.0.1/a/b/']){
   mode=bad;await ready(page,false);check(await page.locator('#desktop-share').isDisabled(),'untrusted or non-viewing URL cannot become a clickable target');
  }
  for(const bad of['malformed','invalid-json','html']){mode=bad;await ready(page,false);check(await page.locator('#desktop-share').isDisabled(),'malformed metadata fails closed: '+bad)}
  mode='native';await ready(page,true);mode='503';await ready(page,false);const beforeRetry=metadataRequests;await page.waitForTimeout(350);check(metadataRequests-beforeRetry<=1,'temporary metadata errors do not create a tight retry loop');mode='native';await page.evaluate(()=>window.dispatchEvent(new Event('online')));await ready(page,true);
  mode='403';await ready(page,false);const deniedCount=metadataRequests;await refresh(page);await page.evaluate(()=>window.dispatchEvent(new Event('online')));await page.waitForTimeout(400);check(metadataRequests===deniedCount,'denied metadata does not blindly retry on focus or online events');
  mode='native';await page.reload();await ready(page,true);
  await page.evaluate(()=>{window.syntheticHidden=true;Object.defineProperty(document,'hidden',{configurable:true,get:()=>window.syntheticHidden});document.dispatchEvent(new Event('visibilitychange'))});
  const hiddenCount=metadataRequests;await page.waitForTimeout(450);check(await page.locator('#desktop-share').isDisabled()&&metadataRequests===hiddenCount,'hidden pages pause polling and discard their previously enabled viewing target');
  await command('desktop-link='+liveURL);await page.evaluate(()=>{window.syntheticHidden=false;document.dispatchEvent(new Event('visibilitychange'))});await ready(page,true);await openViewer(page,liveURL);
  await page.evaluate(()=>window.dispatchEvent(new Event('offline')));check(await page.locator('#desktop-share').isDisabled(),'offline transition immediately clears the live navigation target');await page.evaluate(()=>window.dispatchEvent(new Event('online')));await ready(page,true);
  await page.evaluate(()=>window.dispatchEvent(new PageTransitionEvent('pagehide')));check(await page.locator('#desktop-share').isDisabled(),'pagehide removes a cached navigation target');await page.evaluate(()=>window.dispatchEvent(new PageTransitionEvent('pageshow',{persisted:true})));await ready(page,true);
  check(await page.locator('#desktop-share').isEnabled(),'back-forward cache restoration revalidates the real running session');
  assert.deepEqual(errors,[]);console.log('PASS',checks,'native desktop entry, lifecycle, safety and responsive browser checks');
 }finally{
  if(browser)await browser.close();
  if(service){service.stdin.end('quit\n');await new Promise((resolve,reject)=>{if(service.exitCode!==null)return service.exitCode===0?resolve():reject(Error('fixture exit '+service.exitCode));const timer=setTimeout(()=>{service.kill();reject(Error('private fixture shutdown timeout'))},15000);service.once('exit',code=>{clearTimeout(timer);code===0?resolve():reject(Error('fixture exit '+code))})})}
  if(viewer)await new Promise(resolve=>viewer.close(resolve));
 }
})().catch(error=>{console.error(error);process.exitCode=1});
