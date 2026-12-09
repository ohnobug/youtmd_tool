"use strict";
const assert=require("node:assert/strict"),path=require("node:path"),{spawn}=require("node:child_process"),readline=require("node:readline");
const root=path.resolve(__dirname,".."),{chromium}=require(path.join(root,"lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core"));
(async()=>{
 const child=spawn(process.env.OWC_TEST_REMOTE_FIXTURE||path.join(root,"lib/test-bin/remote_server_fixture.exe"),[],{cwd:root,windowsHide:true,stdio:["pipe","pipe","pipe"]});
 const events=[],errors=[];let readyResolve,readyReject;const ready=new Promise((r,j)=>{readyResolve=r;readyReject=j;});
 readline.createInterface({input:child.stdout}).on("line",line=>{if(line.startsWith("READY "))readyResolve(line.slice(6));else if(line.startsWith("EVENT "))events.push(JSON.parse(line.slice(6)));else if(line.startsWith("ERROR "))readyReject(Error(line));});
 child.on("error",readyReject);child.stderr.on("data",v=>errors.push(v.toString()));
 const timer=setTimeout(()=>readyReject(Error("fixture timeout")),10000);let browser;
 try{
  const url=await ready;clearTimeout(timer);
  for(const asset of ["","reader.js","control.js"]){const r=await fetch(url+asset,{signal:AbortSignal.timeout(5000)});const body=await r.text();assert.equal(r.status,200,asset);console.log("ASSET",asset||"viewer",body.length);}
  browser=await chromium.launch({headless:true,executablePath:"C:/Program Files/Google/Chrome/Application/chrome.exe"});
  const page=await browser.newPage({locale: "zh-CN", viewport:{width:1100,height:760}});const pageErrors=[];page.on("pageerror",e=>{pageErrors.push(e.message);console.log("PAGEERROR",e.message);});
  page.on("websocket",ws=>{console.log("WS",ws.url());ws.on("framereceived",event=>console.log("WSFRAME",String(event.payload).slice(0,150)));ws.on("socketerror",error=>console.log("WSERROR",error));ws.on("close",()=>console.log("WSCLOSE"));});
  page.on("console",m=>{if(m.type()==="error")console.log("CONSOLE",m.text());});await page.goto(url);
  await page.evaluate(async()=>{reader.close();const c=document.createElement("canvas");c.width=1000;c.height=600;c.getContext("2d").fillRect(0,0,1000,600);video.srcObject=c.captureStream(10);await video.play();});
  await page.waitForFunction(()=>!document.getElementById("control").disabled);if(await page.locator("#dockPanel").isHidden())await page.click("#dockToggle");await page.click("#control");await page.waitForFunction(()=>document.getElementById("control").getAttribute("aria-checked")==="true");
  const second=await page.evaluate(()=>new Promise((resolve,reject)=>{const ws=new WebSocket(new URL("control",location.href));let sent=false;ws.onmessage=e=>{const s=JSON.parse(e.data);if(!sent){sent=true;ws.send(JSON.stringify({type:"claim"}));}else{ws.close();resolve(s);}};ws.onerror=()=>reject(Error("second connection"));}));
  assert.equal(second.busy,true);assert.equal(second.owned,false);
  const r=await page.locator("#desktopSurface").boundingBox();await page.mouse.click(r.x+r.width/2,r.y+r.height/2);await page.keyboard.type("Hi");await page.keyboard.press("Control+a");await page.mouse.wheel(0,120);
  if(await page.locator("#dockPanel").isHidden())await page.click("#dockToggle");await page.click("#textEntry");await page.fill("#remoteText","中文输入");await page.locator("#remoteComposer button").click();
  await page.waitForTimeout(200);
  assert.ok(events.some(e=>e.kind===0&&Math.abs(e.x+500)<=2&&Math.abs(e.y-600)<=2),"center maps to the stream on a monitor with negative x");
  assert.ok(events.some(e=>e.kind===1&&e.down)&&events.some(e=>e.kind===1&&!e.down),"mouse press/release");
  assert.ok(events.some(e=>e.kind===2&&e.value<0),"wheel direction");
  assert.ok(events.some(e=>e.kind===3&&e.value===162&&e.down)&&events.some(e=>e.kind===3&&e.value===162&&!e.down),"keyboard modifier lifecycle");
  assert.ok(events.some(e=>e.kind===4&&e.text==="中文输入"),"browser text composer preserves Chinese: "+JSON.stringify(events.filter(e=>e.kind===4)));
  await page.click("#desktopSurface");await page.keyboard.down("Control");
  await page.evaluate(()=>window.dispatchEvent(new Event("blur")));
  await page.waitForTimeout(1200);
  assert.equal(await page.evaluate(()=>remote.owned),true,"temporary blur must preserve native ownership");
  assert.ok(events.some(e=>e.kind===3&&e.value===162&&!e.down),"blur releases held modifiers without revoking control");
  await page.keyboard.up("Control");
  await page.evaluate(()=>clearInterval(remote.heartbeat));
  await page.waitForTimeout(9500);
  assert.equal(await page.evaluate(()=>remote.owned),true,"automatic browser Pongs preserve control when JavaScript heartbeat is throttled");
  await page.click("#desktopSurface");await page.keyboard.down("Control");child.stdin.write("disable\n");
  await page.waitForFunction(()=>document.getElementById("control").disabled);assert.ok(events.some(e=>e.kind===3&&e.value===162&&!e.down),"host revocation releases modifiers");
  child.stdin.write("enable\n");await page.waitForFunction(()=>!document.getElementById("control").disabled);if(await page.locator("#dockPanel").isHidden())await page.click("#dockToggle");await page.click("#control");await page.waitForFunction(()=>document.getElementById("control").getAttribute("aria-checked")==="true");
  child.stdin.write("stop\n");await page.waitForFunction(()=>document.getElementById("control").disabled);
  const bad=await page.request.get(url.replace("0123456789abcdef0123456789abcdef","ffffffffffffffffffffffffffffffff"));assert.equal(bad.status(),404);
  assert.deepEqual(pageErrors,[]);assert.deepEqual(errors,[]);await page.screenshot({path:path.join(root,"lib/remote-control/browser.png")});
  console.log("PASS browser/native WebSocket control: mouse, keyboard, Unicode, exclusive ownership, host revocation, stop and route isolation");
 }finally{clearTimeout(timer);if(browser)await browser.close();child.stdin.write("quit\n");await new Promise(resolve=>{child.once("exit",resolve);setTimeout(()=>{child.kill();resolve();},3000).unref();});}
})().catch(e=>{console.error(e);process.exitCode=1;});
