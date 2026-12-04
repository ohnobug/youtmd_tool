/* Real Chrome + native Free Pascal loopback server; only synthetic files/messages.
   Network failure cases deliberately intercept this fixture's own requests. */
"use strict";
const assert=require("node:assert/strict"),fs=require("node:fs"),path=require("node:path"),crypto=require("node:crypto"),readline=require("node:readline"),{spawn}=require("node:child_process");
const root=path.resolve(__dirname,".."),out=path.join(root,"lib/im-chat-web");
const {chromium}=require(path.join(root,"lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core"));
const executable=process.env.SHARE_STATE_TEST_EXE||path.join(out,"bin/share_state_tests.exe");
let server,browser,baseURL,csrf,checks=0;const errors=[],requests=[],lines=[],waiters=[];
const storageKey="ohnobug:im-file-share:nickname:v1";
function check(value,label){assert.ok(value,label);checks++;console.log("PASS",label)}
function nextLine(){if(lines.length)return Promise.resolve(lines.shift());return new Promise((resolve,reject)=>{const timeout=setTimeout(()=>reject(Error("native fixture response timeout")),15000);waiters.push(line=>{clearTimeout(timeout);resolve(line)})})}
async function command(value){server.stdin.write(value+"\n");const url=new URL(await nextLine());assert.equal(url.hostname,"127.0.0.1");baseURL=url.href;return baseURL}
async function authenticate(){const response=await fetch(baseURL);assert.equal(response.status,200);const html=await response.text();csrf=/setRequestHeader\('X-CSRF-Token','([a-f0-9]+)'/.exec(html)?.[1];assert.ok(csrf);return html}
async function history(){const response=await fetch(new URL("?im=chat",baseURL));assert.equal(response.status,200);return response.json()}
async function post(name,text){const response=await fetch(new URL("?im=chat",baseURL),{method:"POST",headers:{Origin:new URL(baseURL).origin,"X-CSRF-Token":csrf,"Content-Type":"application/json; charset=utf-8"},body:JSON.stringify({name,text})});assert.equal(response.status,201);return response.json()}
async function ready(page){await page.waitForFunction(()=>document.querySelector("#chat-panel")?.dataset.state==="connected");}
async function contains(page,text){await page.waitForFunction(value=>[...document.querySelectorAll(".message-text")].some(item=>item.textContent===value),text);}
async function visit(context,url=baseURL){const page=await context.newPage();page.on("pageerror",error=>errors.push(error.message));page.on("request",request=>{if(new URL(request.url()).searchParams.get("im")==="chat")requests.push({page,method:request.method(),url:request.url()})});await page.goto(url);await ready(page);return page}
async function send(page,text){await page.locator("#chat-input").fill(text);await page.locator("#chat-send").click();await page.waitForFunction(()=>!document.querySelector("#chat-input").value)}
(async()=>{
 fs.mkdirSync(out,{recursive:true});const fixture=path.join(out,"fixture-"+crypto.randomUUID());fs.mkdirSync(fixture,{recursive:true});fs.mkdirSync(path.join(fixture,"合成目录"));fs.writeFileSync(path.join(fixture,"合成目录","说明.txt"),"synthetic nested document");fs.writeFileSync(path.join(fixture,"下载示例.txt"),"synthetic download");
 fs.writeFileSync(path.join(fixture,"蓝色像素.png"),Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=","base64"));
 try{
  server=spawn(executable,["serve",fixture],{cwd:root,stdio:["pipe","pipe","pipe"]});let stderr="";server.stderr.on("data",chunk=>stderr+=chunk);server.on("error",error=>{console.error(error);process.exitCode=1});
  readline.createInterface({input:server.stdout}).on("line",line=>{const waiter=waiters.shift();if(waiter)waiter(line.trim());else lines.push(line.trim())});
  baseURL=new URL(await nextLine()).href;assert.equal(new URL(baseURL).hostname,"127.0.0.1");assert.equal(new URL(baseURL).pathname,"/","production sharing uses a direct root address");await authenticate();
  browser=await chromium.launch({headless:true,executablePath:process.env.OWC_TEST_BROWSER||"C:/Program Files/Google/Chrome/Application/chrome.exe"});
  const firstContext=await browser.newContext({viewport:{width:1360,height:1000}}),secondContext=await browser.newContext({viewport:{width:1280,height:900}});
  const a=await visit(firstContext),b=await visit(secondContext);
  const generated=await a.locator("#nickname-label").textContent();check(/^访客 \d{8}$/.test(generated)&&await a.locator("#nickname-form").isHidden(),"first open uses an automatic numbered identity without requiring a nickname");
  check(await a.locator("#chat-panel").isVisible()&&await a.locator("#files-panel").isVisible(),"desktop displays the real files and chat side by side");
  check(await a.evaluate(()=>document.title.startsWith("IM文件共享")&&document.documentElement.scrollWidth<=innerWidth),"IM product name and desktop width remain correct");
  const preference=await a.evaluate(key=>JSON.parse(localStorage.getItem(key)),storageKey);check(preference.version===1&&preference.nickname===generated,"only the versioned nickname preference is initially stored");
  const sibling=await visit(firstContext);check(await sibling.locator("#nickname-label").textContent()===generated,"a second tab on the same origin reuses the saved nickname");
  await a.locator("#chat-name").click();await a.locator("#nickname-input").fill("小伙伴 😀");await a.locator("#nickname-form button[type=submit]").click();await sibling.waitForFunction(()=>document.querySelector("#nickname-label").textContent==="小伙伴 😀");
  check(await a.locator("#nickname-label").textContent()==="小伙伴 😀","nickname editor saves and synchronizes the preference across tabs");
  await sibling.close();
  await a.goto(baseURL+encodeURIComponent("合成目录")+"/");await ready(a);check(await a.locator("#nickname-label").textContent()==="小伙伴 😀","nickname survives full navigation and reload");
  check((await a.locator(".file-name b").allTextContents()).includes("说明.txt"),"Unicode nested directory browsing is retained");
  const plain="<img src=x onerror=\"window.chatInjected=true\">\n你好，局域网 😀";
  await send(a,plain);await contains(b,plain);
  check(await b.locator(".chat-messages img,.chat-messages script").count()===0&&!await b.evaluate(()=>window.chatInjected),"another actual browser receives multiline Unicode and renders HTML payload only as text");
  check(requests.every(request=>new URL(request.url).pathname===new URL(baseURL).pathname),"chat requests always use the service root while browsing a nested directory");
  const beforeIME=requests.filter(request=>request.method==="POST").length;
  await b.locator("#chat-input").fill("输入法确认");await b.locator("#chat-input").evaluate(element=>element.dispatchEvent(new KeyboardEvent("keydown",{key:"Enter",keyCode:229,isComposing:true,bubbles:true,cancelable:true})));
  check(requests.filter(request=>request.method==="POST").length===beforeIME&&await b.locator("#chat-input").inputValue()==="输入法确认","IME confirmation Enter does not prematurely send a message");
  await b.locator("#chat-input").press("Shift+Enter");await b.keyboard.insertText("下一行");await b.locator("#chat-input").press("Enter");await contains(a,"输入法确认\n下一行");check(true,"Shift+Enter inserts a newline and Enter submits the actual chat message");
  await b.locator("#chat-input").fill("😀".repeat(1000));check(await b.locator("#chat-count").count()===0&&await b.locator("#chat-send").isEnabled(),"emoji limits count Unicode codepoints without displaying a distracting character counter");
  await b.locator("#chat-send").click();await contains(a,"😀".repeat(1000));
  await b.evaluate(()=>{const input=document.querySelector("#chat-input");input.value="😀".repeat(1001);input.dispatchEvent(new Event("input"))});check(await b.locator("#chat-send").isDisabled()&&await b.locator("#chat-input").getAttribute("aria-invalid")==="true"&&(await b.locator("#chat-error").textContent()).includes("最多1000"),"over-limit messages show a friendly error before any HTTP submission");await b.locator("#chat-input").fill("");
  await a.locator("#chat-name").click();await a.evaluate(()=>document.querySelector("#nickname-input").value="😀".repeat(25));await a.locator("#nickname-form button[type=submit]").click();check(await a.locator("#nickname-error").isVisible(),"nickname editor enforces the 24-codepoint limit");await a.locator("#nickname-cancel").click();
  await command("upload-off");await b.reload();await ready(b);check(await b.locator("#drop").count()===0&&await b.locator("#upload-shortcut").count()===0,"download-only mode retains the original file permission controls");await send(b,"文件只读时也能聊天");await contains(a,"文件只读时也能聊天");check(true,"chat continues through the real upload permission change");
  await a.goto(baseURL);await ready(a);
  await a.setViewportSize({width:390,height:844});check(await a.locator("#chat-panel").isHidden(),"small screen initially keeps the file pane usable");await a.locator("[data-pane-button=chat]").click();check(await a.locator("#chat-panel").isVisible()&&await a.locator("#files-panel").isHidden()&&await a.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),"mobile switch exposes a full-width chat without horizontal clipping");await a.setViewportSize({width:1360,height:1000});
  let failPoll=true,pollFailures=0;
  await b.route(url=>url.searchParams.get("im")==="chat",async route=>{if(failPoll&&route.request().method()==="GET"){pollFailures++;await route.fulfill({status:503,body:"synthetic transient outage"})}else await route.continue()});
  await b.waitForFunction(()=>document.querySelector("#chat-panel").dataset.state==="retrying");await b.waitForTimeout(2400);check(pollFailures>=2&&pollFailures<=4,"temporary connection failures retry with bounded backoff");failPoll=false;await b.locator("#chat-retry").click();await ready(b);check(true,"manual retry reconnects the actual shared conversation");
  let failPost=true,postFailures=0;
  await a.route(url=>url.searchParams.get("im")==="chat",async route=>{if(failPost&&route.request().method()==="POST"){postFailures++;await route.fulfill({status:503,body:"synthetic busy response"})}else await route.continue()});
  await a.locator("#chat-input").fill("发送失败后保留的内容");await a.locator("#chat-send").click();await a.waitForFunction(()=>!document.querySelector("#chat-error").hidden);await a.waitForTimeout(1300);check(postFailures===1&&await a.locator("#chat-input").inputValue()==="发送失败后保留的内容","failed send keeps the draft and never automatically replays it");failPost=false;await a.locator("#chat-send").click();await contains(b,"发送失败后保留的内容");
  failPoll=true;await b.waitForFunction(()=>document.querySelector("#chat-panel").dataset.state==="retrying");await b.locator("#chat-input").fill("重启后仍保留的草稿");
  const oldSession=(await history()).session,directURL=baseURL;await command("restart");check(baseURL===directURL&&new URL(baseURL).pathname==='/'&&(await history()).session!==oldSession,"native direct-root restart keeps IP and port while rotating the in-memory conversation");
  await b.locator("#chat-send").click();await b.waitForFunction(()=>!document.querySelector("#chat-reload").hidden);check(await b.locator("#chat-input").inputValue()==="重启后仍保留的草稿"&&await b.locator("#chat-send").isDisabled(),"real stale-CSRF refusal preserves the draft and offers explicit page refresh");
  await a.waitForFunction(()=>!document.querySelector("#chat-reload").hidden&&document.querySelectorAll(".chat-message").length===0);check(true,"GET detects a new session, clears old messages and requires fresh send credentials");
  failPoll=false;await b.locator("#chat-reload").click();await ready(b);await authenticate();await send(b,"刷新后重新发送");check((await history()).messages.some(message=>message.text==="刷新后重新发送"),"explicit refresh obtains the new CSRF and restores real sending");
  await a.reload();await ready(a);await post("访客 21938475","文件已经放在左边的共享文件夹，直接下载就好。");await post("小伙伴 😀","收到了，谢谢！我也可以在这里发文件给你。");await contains(a,"收到了，谢谢！我也可以在这里发文件给你。");
  await a.screenshot({path:path.join(out,"chat-desktop.png"),fullPage:true});await a.setViewportSize({width:390,height:844});await a.locator("[data-pane-button=chat]").click();await a.screenshot({path:path.join(out,"chat-mobile.png"),fullPage:true});await a.setViewportSize({width:1360,height:1000});
  for(let i=0;i<205;i++)await post("合成测试",`history-${i}`);
  await a.reload();await ready(a);const expected=(await history()).messages;await a.waitForFunction(()=>document.querySelectorAll(".chat-message").length===200);check(JSON.stringify(await a.locator(".chat-message").evaluateAll(items=>items.map(item=>Number(item.dataset.messageId))))===JSON.stringify(expected.map(message=>message.id)),"page refresh loads exactly the native session's last 200 messages in order");
  await a.locator("#chat-messages").evaluate(element=>element.scrollTop=0);await post("合成测试","读旧消息时的新内容");await a.waitForFunction(()=>!document.querySelector("#chat-unread").hidden);check(await a.locator("#chat-messages").evaluate(element=>element.scrollTop<40),"new messages do not pull a reader away from older content");await a.locator("#chat-unread").click();check(await a.locator("#chat-unread").isHidden()&&await a.locator("#chat-messages").evaluate(element=>element.scrollHeight-element.scrollTop-element.clientHeight<5),"new-message control jumps to the latest content");
  const blocked=await browser.newContext({viewport:{width:1200,height:850}});await blocked.addInitScript(()=>Object.defineProperty(window,"localStorage",{get(){throw new DOMException("synthetic blocked storage","SecurityError")}}));const c=await visit(blocked);check(/^访客 \d{8}$/.test(await c.locator("#nickname-label").textContent()),"blocked localStorage falls back to an in-memory automatic nickname without crashing");await send(c,"禁用存储也能发送");check((await history()).messages.some(message=>message.text==="禁用存储也能发送"),"blocked storage does not prevent actual HTTP chat");await blocked.close();
  const saved=await a.evaluate(()=>Object.fromEntries(Object.entries(localStorage)));check(Object.keys(saved).length===1&&Object.keys(saved)[0]===storageKey&&Object.keys(JSON.parse(saved[storageKey])).sort().join(",")==="nickname,version","browser persistence contains no access token, CSRF, session or message content");
  await a.evaluate(key=>localStorage.setItem(key,"{broken"),storageKey);await a.reload();await ready(a);check(/^访客 \d{8}$/.test(await a.locator("#nickname-label").textContent()),"malformed stored preferences are replaced safely by a valid generated identity");
  assert.deepEqual(errors,[]);console.log("PASS",checks,"real Chrome/native IM chat checks");
 }finally{
  if(browser)await browser.close();
  if(server){
   server.stdin.end("quit\n");
   await new Promise((resolve,reject)=>{
    if(server.exitCode!==null)return resolve();
    const timeout=setTimeout(()=>{server.kill();reject(Error("native fixture did not stop"))},12000);
    server.once("exit",code=>{clearTimeout(timeout);code===0?resolve():reject(Error("native fixture exit "+code))});
   });
  }
 }
})().catch(error=>{console.error(error);process.exitCode=1});
