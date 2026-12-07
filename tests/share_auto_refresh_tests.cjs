/* Two independent browser sessions against a native, private loopback share. */
"use strict";
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),readline=require('node:readline'),{spawn}=require('node:child_process');
const root=path.resolve(__dirname,'..'),out=path.join(root,'lib/share-auto-refresh');
const {chromium}=require(path.join(root,'lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core'));
let server,browser,url,checks=0;const lines=[],waiters=[],errors=[];
function check(value,label){assert.ok(value,label);checks++;console.log('PASS',label)}
function nextLine(){if(lines.length)return Promise.resolve(lines.shift());return new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error('private server response timeout')),12000);waiters.push(value=>{clearTimeout(timer);resolve(value)})})}
async function command(value){server.stdin.write(value+'\n');assert.equal(await nextLine(),url)}
async function file(page,name,timeout=9000){await page.waitForFunction(value=>[...document.querySelectorAll('#file-list .file-row')].some(row=>row.dataset.name===value),name,{timeout})}
async function upload(page,name){await page.locator('#file-picker').setInputFiles({name,mimeType:'text/plain',buffer:Buffer.from('synthetic transfer '+name)});await page.waitForFunction(()=>!document.querySelector('#upload-summary').hidden&&document.querySelector('#upload-summary').textContent==='完成 1 个')}
(async()=>{
 fs.mkdirSync(out,{recursive:true});const fixture=path.join(out,'fixture-'+crypto.randomUUID());fs.mkdirSync(fixture,{recursive:true});fs.mkdirSync(path.join(fixture,'子目录'));
 for(let i=0;i<40;i++)fs.writeFileSync(path.join(fixture,`示例-${String(i).padStart(2,'0')}.txt`),'synthetic original');
 try{
  server=spawn(process.env.SHARE_STATE_TEST_EXE||path.join(out,'bin/share_state_tests.exe'),['serve',fixture],{cwd:root,stdio:['pipe','pipe','pipe']});server.stderr.on('data',data=>process.stderr.write(data));
  readline.createInterface({input:server.stdout}).on('line',line=>{const waiter=waiters.shift();if(waiter)waiter(line.trim());else lines.push(line.trim())});url=await nextLine();assert.equal(new URL(url).hostname,'127.0.0.1');await command('chat-off');
  browser=await chromium.launch({headless:true,executablePath:process.env.OWC_TEST_BROWSER||'C:/Program Files/Google/Chrome/Application/chrome.exe'});
  const sender=await browser.newContext({viewport:{width:1366,height:900}}),receiver=await browser.newContext({viewport:{width:1366,height:900}});
  const a=await sender.newPage(),b=await receiver.newPage();for(const page of[a,b])page.on('pageerror',error=>errors.push(error.message));
  await a.goto(url);await b.goto(url);await b.locator('#search').fill('自动同步');await b.locator('[data-view-button=grid]').click();
  const documentToken=await b.evaluate(()=>window.refreshDocumentToken=Math.random());
  const firstName='自动同步 A&B #1% 😀.txt';await upload(a,firstName);await b.bringToFront();await file(b,firstName);
  check(await b.evaluate(token=>window.refreshDocumentToken===token,documentToken),'another browser receives an upload without a document navigation');
  check(await b.locator('#search').inputValue()==='自动同步'&&await b.locator('#file-list').getAttribute('data-view')==='grid','automatic updates preserve the receiver search and view mode');
  check(await b.locator('#chat-panel').isHidden(),'directory updates work while source chat is disabled');
  await b.evaluate(()=>window.firstStableFile=document.querySelector('#file-list .file-row'));await b.waitForTimeout(5400);
  check(await b.evaluate(()=>window.firstStableFile===document.querySelector('#file-list .file-row')),'unchanged directories keep their existing DOM and thumbnails');
  await command('chat-on');await b.waitForFunction(()=>document.querySelector('#sharing-layout').dataset.chatEnabled==='true');
  await b.locator('#search').fill('');await b.locator('[data-view-button=list]').click();await b.locator('#chat-input').fill('收到文件前保留的聊天草稿');
  await b.locator('#file-scroll').evaluate(element=>element.scrollTop=600);const scrollBefore=await b.locator('#file-scroll').evaluate(element=>element.scrollTop);
  const secondName='自动同步-第二份.txt';await upload(a,secondName);await file(b,secondName);
  check(await b.locator('#chat-input').inputValue()==='收到文件前保留的聊天草稿','incoming file changes preserve the chat draft');
  check(Math.abs(await b.locator('#file-scroll').evaluate(element=>element.scrollTop)-scrollBefore)<2,'incoming file changes preserve file-list scroll position');
  const nested=await receiver.newPage();nested.on('pageerror',error=>errors.push(error.message));await nested.goto(new URL(encodeURIComponent('子目录')+'/',url).href);
  fs.writeFileSync(path.join(fixture,'子目录','子目录自动同步.txt'),'synthetic nested file');await file(nested,'子目录自动同步.txt');
  check(await nested.locator('.breadcrumbs').textContent().then(value=>value.includes('子目录')),'a nested page updates its own current directory');
  check(await b.locator('#file-list').evaluate(element=>![...element.querySelectorAll('.file-row')].some(row=>row.dataset.name==='子目录自动同步.txt')),'root and nested directory updates do not mix their files');
  await b.evaluate(()=>{window.syntheticHidden=true;Object.defineProperty(document,'hidden',{configurable:true,get:()=>window.syntheticHidden});document.dispatchEvent(new Event('visibilitychange'))});
  const hiddenName='自动同步-返回页面.txt';await upload(a,hiddenName);await b.waitForTimeout(3000);
  check(await b.locator('#file-list').evaluate((element,name)=>![...element.querySelectorAll('.file-row')].some(row=>row.dataset.name===name),hiddenName),'hidden pages pause their automatic directory updates');
  await b.evaluate(()=>{window.syntheticHidden=false;document.dispatchEvent(new Event('visibilitychange'))});await file(b,hiddenName,5000);
  check(await b.locator('#chat-input').inputValue()==='收到文件前保留的聊天草稿','returning to the page immediately catches up without losing the draft');
  let fail=true,failures=0;await b.route(value=>value.href===url,async route=>{if(route.request().method()==='GET'&&route.request().resourceType()==='fetch'&&fail){failures++;await route.fulfill({status:503,body:'synthetic outage'})}else await route.continue()});
  await b.evaluate(()=>window.dispatchEvent(new Event('focus')));await b.waitForTimeout(3000);check(failures>=1&&failures<=3,'temporary directory failures use bounded retry rather than a request loop');
  fail=false;fs.writeFileSync(path.join(fixture,'自动同步-网络恢复.txt'),'synthetic recovery');await b.evaluate(()=>window.dispatchEvent(new Event('online')));await file(b,'自动同步-网络恢复.txt',5000);
  check(await b.evaluate(token=>window.refreshDocumentToken===token,documentToken),'network recovery resumes updates in the same document');
  assert.deepEqual(errors,[]);console.log('PASS',checks,'native multi-browser automatic directory refresh checks');
 }finally{
  if(browser)await browser.close();
  if(server){server.stdin.end('quit\n');await new Promise((resolve,reject)=>{if(server.exitCode!==null)return server.exitCode===0?resolve():reject(Error('fixture exit '+server.exitCode));const timer=setTimeout(()=>{server.kill();reject(Error('private fixture shutdown timeout'))},12000);server.once('exit',code=>{clearTimeout(timer);code===0?resolve():reject(Error('fixture exit '+code))})})}
 }
})().catch(error=>{console.error(error);process.exitCode=1});
