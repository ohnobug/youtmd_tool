/* Private native loopback service + real Chrome. All data stays under lib/. */
'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),readline=require('node:readline'),{spawn}=require('node:child_process');
const root=path.resolve(__dirname,'..'),base=path.join(root,'lib/share-large-upload'),fixture=path.join(base,crypto.randomUUID()),files=path.join(fixture,'files');
const {chromium}=require(path.join(root,'lib/rea-runtime/node_modules/rea-agents/node_modules/playwright-core'));
const executable=process.env.SHARE_STATE_TEST_EXE||path.join(base,'bin/share_state_tests.exe');
let server,browser,checks=0;
function check(ok,text){assert.ok(ok,text);checks++;console.log('PASS',text)}
async function digest(file){const hash=crypto.createHash('sha256');for await(const chunk of fs.createReadStream(file))hash.update(chunk);return hash.digest('hex')}
(async()=>{
 fs.mkdirSync(files,{recursive:true});const source=path.join(fixture,'source.bin'),size=101*1024*1024;
 const fd=fs.openSync(source,'w');fs.ftruncateSync(fd,size);fs.writeSync(fd,Buffer.from('large-upload-end'),0,16,size-16);fs.closeSync(fd);
 const expected=await digest(source),small=path.join(fixture,'small.bin');fs.writeFileSync(small,crypto.randomBytes(1024*1024));
 try{
  server=spawn(executable,['serve',files],{cwd:root,stdio:['pipe','pipe','pipe']});server.stderr.on('data',chunk=>process.stderr.write(chunk));
  const url=await new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error('fixture start timeout')),15000);readline.createInterface({input:server.stdout}).once('line',line=>{clearTimeout(timer);resolve(line.trim())});server.once('exit',code=>reject(Error('fixture exit '+code)))});
  assert.equal(new URL(url).hostname,'127.0.0.1');
  browser=await chromium.launch({headless:true,executablePath:process.env.OWC_TEST_BROWSER||'C:/Program Files/Google/Chrome/Application/chrome.exe'});
  const context=await browser.newContext({viewport:{width:1366,height:900}}),page=await context.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.goto(url);await page.waitForFunction(()=>document.querySelector('#chat-panel')?.dataset.state==='connected');
  check(!/100\s*MB/.test(await page.locator('.upload-note').textContent()),'upload panel has no obsolete 100 MB restriction');
  for(const chat of [false,true]){
   const name=chat?'large-chat.bin':'large-file.bin',selector=chat?'#chat-file-picker':'#file-picker';
   const input=path.join(fixture,name);fs.copyFileSync(source,input);await page.locator(selector).setInputFiles(input);
   if(chat)await page.waitForFunction(n=>[...document.querySelectorAll('.attachment-name')].some(e=>e.textContent===n),name,{timeout:30000});
   else await page.waitForFunction(()=>document.querySelector('.upload-item.success'),null,{timeout:30000});
   check(fs.statSync(path.join(files,name)).size===size&&await digest(path.join(files,name))===expected,(chat?'chat':'file')+' accepts 101 MiB and preserves every byte');
  }
  const cdp=await context.newCDPSession(page);await cdp.send('Network.enable');await cdp.send('Network.emulateNetworkConditions',{offline:false,latency:0,downloadThroughput:-1,uploadThroughput:256*1024});
  for(const chat of [false,true]){
   const name=chat?'progress-chat.bin':'progress-file.bin',input=path.join(fixture,name);fs.copyFileSync(small,input);
   await page.locator(chat?'#chat-file-picker':'#file-picker').setInputFiles(input);
   const row=page.locator(chat?'.chat-transfer':'.upload-item').filter({hasText:name});await row.waitFor();
   await page.waitForFunction(n=>[...document.querySelectorAll('.upload-item,.chat-transfer')].some(e=>e.textContent.includes(n)&&e.querySelector('progress')?.value>0&&e.querySelector('progress')?.value<100),name);
   check(await row.locator('progress').isVisible()&&/\d+%.*\//.test(await row.textContent()),(chat?'chat':'file')+' shows live percentage and transferred/total bytes');
   await page.screenshot({path:path.join(base,chat?'chat-progress.png':'file-progress.png')});
   await page.waitForFunction(n=>[...document.querySelectorAll('.attachment-name,.upload-item.success')].some(e=>e.textContent.includes(n)),name,{timeout:30000});
   check(await digest(path.join(files,name))===await digest(small),'completed progress corresponds to an intact received file');
  }
  assert.deepEqual(errors,[]);console.log('PASS',checks,'large-upload and real progress checks');
 }finally{
  if(browser)await browser.close();if(server&&server.exitCode===null){server.stdin.end('quit\n');await new Promise((resolve,reject)=>{const timer=setTimeout(()=>{server.kill();reject(Error('fixture stop timeout'))},12000);server.once('exit',code=>{clearTimeout(timer);code===0?resolve():reject(Error('fixture exit '+code))})})}
  for(const folder of [fixture,path.join(fixture,'profile')])if(fs.existsSync(folder)&&folder.startsWith(base+path.sep))fs.rmSync(folder,{recursive:true,force:true});
 }
})().catch(error=>{console.error(error);process.exitCode=1});
