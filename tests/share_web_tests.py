"""Standalone Windows HTTP/Edge regression. Only synthetic files are shared."""
import base64, hashlib, http.client, json, os, re, socket, struct, subprocess, time, urllib.parse, uuid
from pathlib import Path
from PIL import Image, ImageDraw
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'lib/share-web-polish'; OUT.mkdir(exist_ok=True)
FIXTURE=OUT/('fixture-'+uuid.uuid4().hex); FIXTURE.mkdir()
HOST=Path(os.environ.get('SHARE_STATE_TEST_EXE',OUT/'bin/share_state_tests.exe'))
EDGE=Path(r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe')
checks=0; proc=None; browser=None

def check(value,label):
 global checks
 assert value,label
 checks+=1;print('PASS',label,flush=True)

def samples():
 colors=[('#b8d9ed','#f4bd98'),('#1c3650','#ed9e86'),('#c8e1ce','#7baf99'),('#ddd6ef','#988cc0'),('#9ed0d6','#397580'),('#efcc99','#cc916d')]
 names=['海岸日落.jpg','城市夜色.jpg','山间清晨.jpg','晨雾-图片 #1%.png','湖畔光影.jpg','周末旅行 😀.jpg']
 for i,(a,b) in enumerate(colors):
  im=Image.new('RGB',(640,440));d=ImageDraw.Draw(im)
  aa=tuple(bytes.fromhex(a[1:]));bb=tuple(bytes.fromhex(b[1:]))
  for y in range(440):
   c=tuple(round(aa[j]*(1-y/440)+bb[j]*y/440)for j in range(3));d.line((0,y,640,y),fill=c)
  d.ellipse((425,70,485,130),fill='#fff4d3');d.polygon([(0,315),(130,165+i*10),(260,305),(410,200),(640,320),(640,440),(0,440)],fill=tuple(max(0,x-55)for x in bb));d.polygon([(0,372),(195,290),(370,340),(510,260),(640,330),(640,440),(0,440)],fill=tuple(max(0,x-80)for x in bb))
  im.save(FIXTURE/names[i])
 for name in ['项目文档','设计素材','空文件夹','相册预览']:(FIXTURE/name).mkdir()
 for name in names:(FIXTURE/'相册预览'/name).write_bytes((FIXTURE/name).read_bytes())
 (FIXTURE/'项目文档'/'说明 & 笔记.txt').write_text('这是子目录文档。',encoding='utf8')
 for name,data in [('产品介绍.pdf',b'%PDF-1.4\n%synthetic\n'),('会议纪要.docx',b'synthetic-doc'),('预算报表.xlsx',b'synthetic-sheet'),('视频片段.mp4',b'synthetic-video'),('播客片段.mp3',b'synthetic-audio'),('项目归档.zip',b'PK\x03\x04synthetic'),("A&B '文件 😀.txt",bytes(range(256))),("伪装.svg",b'<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>'),('网页.html',b'<script>alert(1)</script>')]: (FIXTURE/name).write_bytes(data)
 return names

def request(method,path='',data=None,headers=None,absolute=False):
 c=http.client.HTTPConnection(url.hostname,url.port,timeout=12)
 try:
  c.request(method,path if absolute else url.path+path,data,headers or {})
  r=c.getresponse();return r.status,dict(r.getheaders()),r.read()
 finally:c.close()

class CDP:
 def __init__(self,wsurl):
  u=urllib.parse.urlsplit(wsurl);self.s=socket.create_connection((u.hostname,u.port),timeout=15);self.id=0;self.buffer=b''
  key=base64.b64encode(os.urandom(16)).decode();self.s.sendall((f'GET {u.path} HTTP/1.1\r\nHost: {u.hostname}:{u.port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nOrigin: http://localhost\r\n\r\n').encode())
  head=b''
  while b'\r\n\r\n'not in head:head+=self.s.recv(4096)
  h,self.buffer=head.split(b'\r\n\r\n',1);assert b'101'in h,h
 def read(self,n):
  while len(self.buffer)<n:self.buffer+=self.s.recv(max(4096,n-len(self.buffer)))
  r,self.buffer=self.buffer[:n],self.buffer[n:];return r
 def send(self,op,data):
  mask=os.urandom(4);n=len(data);header=bytes([0x80|op,0x80|(n if n<126 else 126 if n<65536 else 127)])
  if n>=126:header+=struct.pack('!H'if n<65536 else '!Q',n)
  self.s.sendall(header+mask+bytes(x^mask[i%4]for i,x in enumerate(data)))
 def recv(self):
  combined=b''
  while True:
   a,b=self.read(2);op=a&15;n=b&127
   if n==126:n=struct.unpack('!H',self.read(2))[0]
   elif n==127:n=struct.unpack('!Q',self.read(8))[0]
   mask=self.read(4)if b&128 else None;payload=self.read(n)
   if mask:payload=bytes(x^mask[i%4]for i,x in enumerate(payload))
   if op==9:self.send(10,payload);continue
   if op==8:raise RuntimeError('CDP socket closed')
   combined+=payload
   if a&128:return json.loads(combined)
 def call(self,method,params=None):
  self.id+=1;request_id=self.id;self.send(1,json.dumps({'id':request_id,'method':method,'params':params or {}}).encode())
  while True:
   reply=self.recv()
   if reply.get('id')==request_id:
    if'error'in reply:raise RuntimeError(reply['error'])
    return reply.get('result',{})
 def js(self,expr):
  r=self.call('Runtime.evaluate',{'expression':expr,'returnByValue':True,'awaitPromise':True})
  if'exceptionDetails'in r:raise RuntimeError(r['exceptionDetails'].get('text'))
  return r['result'].get('value')
 def shot(self,name):
  r=self.call('Page.captureScreenshot',{'format':'png','captureBeyondViewport':False});(OUT/name).write_bytes(base64.b64decode(r['data']))
 def close(self):self.s.close()

try:
 names=samples();proc=subprocess.Popen([str(HOST),'serve',str(FIXTURE)],cwd=ROOT,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,encoding='utf8');url=urllib.parse.urlsplit(proc.stdout.readline().strip());assert url.hostname=='127.0.0.1' and url.path=='/','fixture must expose a direct root URL'
 status,headers,page=request('GET');html=page.decode('utf8');check(status==200 and '<svg'in html and 'data-view-button'in html,'real page renders grouped icons and both view controls')
 check('loading="lazy"'in html and 'decoding="async"'in html and '<dialog'in html,'image thumbnails load lazily and have a real preview dialog')
 check('img-src \'self\''in headers['Content-Security-Policy'],'page CSP allows only same-origin thumbnail images')
 check(str(FIXTURE)not in html and str(FIXTURE).replace('\\','/')not in html,'page never discloses the absolute shared folder')
 check('A&amp;B &#39;文件 😀.txt'in html,'Unicode, emoji, ampersand and apostrophe names are escaped')
 csrf=re.search(r"setRequestHeader\('X-CSRF-Token','([a-f0-9]+)'",html)[1];auth={'X-CSRF-Token':csrf,'Origin':f'http://{url.netloc}'}
 for name,mime in [(names[0],'image/jpeg'),(names[3],'image/png')]:
  path=urllib.parse.quote(name);s,h,b=request('GET',path+'?preview=1');check(s==200 and h['Content-Type']==mime and h['Content-Disposition'].startswith('inline;')and b==(FIXTURE/name).read_bytes(),'actual '+mime+' preview streams original image bytes')
  s,h,b=request('GET',path);check(s==200 and h['Content-Type']=='application/octet-stream'and h['Content-Disposition'].startswith('attachment;')and b==(FIXTURE/name).read_bytes(),'normal image link still downloads the original attachment')
  s,h,b=request('HEAD',path+'?preview=1');check(s==200 and not b and int(h['Content-Length'])==(FIXTURE/name).stat().st_size,'HEAD image preview reports original length without body')
  s,h,b=request('GET',path+'?preview=1&other=1');check(s==200 and h['Content-Disposition'].startswith('attachment;'),'only exact preview=1 permits inline image mode')
 for name in ['伪装.svg','网页.html']:
  s,h,b=request('GET',urllib.parse.quote(name)+'?preview=1');check(s==403,'active '+Path(name).suffix+' content cannot be previewed inline')
  s,h,b=request('GET',urllib.parse.quote(name));check(s==200 and h['Content-Disposition'].startswith('attachment;'),'active '+Path(name).suffix+' content remains a forced download')
 check(request('GET','/%s/'%('0'*32),absolute=True)[0]==404,'a token-like nonexistent path is an ordinary missing directory')
 check(request('GET','?preview=1')[0]==403,'directories are never treated as inline image previews')
 check(request('GET','%2e%2e/outside.png?preview=1')[0]==403,'preview cannot traverse outside the chosen folder')
 check(request('GET',urllib.parse.quote('项目文档')+'/')[0]==200,'directory navigation preserves Unicode relative paths')
 check('aria-current="page">项目文档'in request('GET',urllib.parse.quote('项目文档')+'/')[2].decode('utf8'),'subdirectory breadcrumb identifies the current folder')
 check('这个文件夹还没有文件'in request('GET',urllib.parse.quote('空文件夹')+'/')[2].decode('utf8'),'empty folder has an explicit empty state')
 payload=b'raw-upload-\x00\xff';filename='HTTP上传 ✅.bin';s,h,b=request('PUT',urllib.parse.quote(filename),payload,auth);check(s==201 and(FIXTURE/filename).read_bytes()==payload,'native PUT upload saves exact binary bytes')
 check(request('GET',urllib.parse.quote(filename))[2]==payload,'uploaded binary is actually downloadable')
 check(request('PUT',urllib.parse.quote(filename),b'overwrite',auth)[0]==409 and(FIXTURE/filename).read_bytes()==payload,'same-name upload cannot overwrite the original')
 check(request('PUT','bad-csrf.txt',b'bad',{})[0]==403,'upload CSRF enforcement is unchanged')
 check(request('PUT','huge.bin',b'',{**auth,'Content-Length':'104857601'})[0]==413,'server still enforces the 100 MB upload limit')
 profile=OUT/('edge-'+uuid.uuid4().hex);browser=subprocess.Popen([str(EDGE),'--headless','--disable-gpu','--no-first-run','--remote-debugging-port=0','--remote-allow-origins=*','--user-data-dir='+str(profile),'about:blank'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 deadline=time.time()+20
 while not(profile/'DevToolsActivePort').exists()and time.time()<deadline:time.sleep(.1)
 port=int((profile/'DevToolsActivePort').read_text().splitlines()[0]);connection=http.client.HTTPConnection('127.0.0.1',port);connection.request('GET','/json/list');targets=json.loads(connection.getresponse().read());connection.close();cdp=CDP(next(t['webSocketDebuggerUrl']for t in targets if t['type']=='page'))
 cdp.call('Page.enable');cdp.call('Runtime.enable');cdp.call('Emulation.setDeviceMetricsOverride',{'width':1280,'height':1000,'deviceScaleFactor':1,'mobile':False});cdp.call('Page.navigate',{'url':url.geturl()})
 deadline=time.time()+15
 while time.time()<deadline:
  if cdp.js("document.readyState==='complete'&&!!document.querySelector('#file-list')"):break
  time.sleep(.1)
 cdp.js("new Promise(r=>setTimeout(r,700))")
 check(cdp.js("[...document.querySelectorAll('.thumbnail img')].filter(i=>i.complete&&i.naturalWidth>0).length")>=4,'actual browser decodes live JPEG and PNG thumbnails')
 check(cdp.js("!!document.querySelector('#upload-shortcut')&&!document.querySelector('#upload-shortcut').disabled"),'upload action is available above long file lists')
 cdp.shot('desktop-list.png');cdp.js("document.querySelector('[data-view-button=grid]').click()");cdp.js("new Promise(r=>setTimeout(r,300))");cdp.shot('desktop-grid.png')
 check(cdp.js("document.querySelector('#file-list').dataset.view==='grid'"),'grid view button changes the real file layout')
 cdp.js("document.querySelector('[data-preview]').click();new Promise(r=>setTimeout(r,350))");check(cdp.js("document.querySelector('#image-preview').open&&document.querySelector('#preview-image').naturalWidth===640"),'thumbnail opens a full original-size browser image dialog');cdp.shot('image-preview.png');cdp.call('Input.dispatchKeyEvent',{'type':'keyDown','key':'Escape','code':'Escape','windowsVirtualKeyCode':27});cdp.call('Input.dispatchKeyEvent',{'type':'keyUp','key':'Escape','code':'Escape','windowsVirtualKeyCode':27});check(cdp.js("!document.querySelector('#image-preview').open"),'Escape closes the image preview')
 cdp.js("const q=document.querySelector('#search');q.value='不存在的关键词';q.dispatchEvent(new Event('input'))");check(cdp.js("!document.querySelector('#no-results').hidden&&[...document.querySelectorAll('.file-row')].every(x=>x.hidden)"),'search has a real no-results state');cdp.js("document.querySelector('#search').value='';document.querySelector('#search').dispatchEvent(new Event('input'))")
 # Exercise the actual browser drag/drop handler and same-origin XHR, not just a synthetic button.
 check(cdp.js("const dt=new DataTransfer();dt.items.add(new File(['browser upload one'],'浏览器拖拽 1.txt'));dt.items.add(new File(['browser upload two'],'浏览器拖拽 😀 2.txt'));document.querySelector('#drop').dispatchEvent(new DragEvent('drop',{dataTransfer:dt,bubbles:true,cancelable:true}));document.querySelector('#choose-files').disabled&&document.querySelector('#upload-shortcut').disabled"),'upload actions are disabled while the real request is busy')
 deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.querySelector('#drop').getAttribute('aria-busy')==='false'&&!document.querySelector('#upload-summary').hidden"):break
  time.sleep(.1)
 check((FIXTURE/'浏览器拖拽 1.txt').read_text()=='browser upload one'and(FIXTURE/'浏览器拖拽 😀 2.txt').read_text()=='browser upload two','browser multi-file drop uploads both exact files via the native service')
 check(cdp.js("document.querySelector('#upload-summary').textContent==='完成 2 个'&&[...document.querySelectorAll('.file-row')].some(x=>x.dataset.name==='浏览器拖拽 😀 2.txt')"),'successful browser uploads automatically refresh the actual file list')
 cdp.js("document.querySelector('#drop').scrollIntoView({block:'center'});new Promise(r=>setTimeout(r,150))");cdp.shot('upload-success.png')
 cdp.call('Emulation.setDeviceMetricsOverride',{'width':390,'height':844,'deviceScaleFactor':1,'mobile':True});cdp.js("window.scrollTo(0,0);document.querySelector('[data-view-button=list]').click();new Promise(r=>setTimeout(r,150))");check(cdp.js('document.documentElement.scrollWidth<=window.innerWidth'),'mobile layout has no horizontal overflow');cdp.shot('mobile-list.png');cdp.js("document.querySelector('[data-view-button=grid]').click();new Promise(r=>setTimeout(r,150))");cdp.shot('mobile-grid.png')

 cdp.call('Emulation.setDeviceMetricsOverride',{'width':1280,'height':1000,'deviceScaleFactor':1,'mobile':False});cdp.call('Page.navigate',{'url':url.geturl()+urllib.parse.quote('相册预览')+'/'})
 deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.readyState==='complete'&&!!document.querySelector('.thumbnail img')"):break
  time.sleep(.1)
 cdp.js("new Promise(r=>setTimeout(r,350))");check(cdp.js("document.querySelector('#file-list').dataset.view==='grid'"),'image-heavy folders automatically open as a thumbnail gallery');cdp.shot('image-gallery.png');cdp.call('Emulation.setDeviceMetricsOverride',{'width':390,'height':844,'deviceScaleFactor':1,'mobile':True});cdp.js("window.scrollTo(0,0);new Promise(r=>setTimeout(r,150))");cdp.shot('mobile-gallery.png');cdp.call('Emulation.setDeviceMetricsOverride',{'width':1280,'height':1000,'deviceScaleFactor':1,'mobile':False})
 cdp.call('Page.navigate',{'url':url.geturl()+urllib.parse.quote('空文件夹')+'/'})
 deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.readyState==='complete'&&!!document.querySelector('#empty')&&!document.querySelector('#empty').hidden"):break
  time.sleep(.1)
 cdp.shot('empty-folder.png')
 cdp.call('Page.navigate',{'url':url.geturl()})
 deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.readyState==='complete'&&!!document.querySelector('#drop')"):break
  time.sleep(.1)
 cdp.js("const dd=new DataTransfer();dd.items.add(new File(['must not overwrite'],'浏览器拖拽 1.txt'));document.querySelector('#drop').dispatchEvent(new DragEvent('drop',{dataTransfer:dd,bubbles:true,cancelable:true}));")
 deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.querySelector('#drop').getAttribute('aria-busy')==='false'&&!document.querySelector('#upload-summary').hidden"):break
  time.sleep(.1)
 check(cdp.js("document.querySelector('.upload-item-state').textContent.includes('未被覆盖')&&!document.querySelector('#choose-files').disabled")and(FIXTURE/'浏览器拖拽 1.txt').read_text()=='browser upload one','browser conflict shows a useful error and restores controls without overwriting')
 proc.stdin.write('upload-off\n');proc.stdin.flush();newurl=urllib.parse.urlsplit(proc.stdout.readline().strip())
 cdp.js("const rd=new DataTransfer();rd.items.add(new File(['denied'],'权限已关闭.txt'));document.querySelector('#drop').dispatchEvent(new DragEvent('drop',{dataTransfer:rd,bubbles:true,cancelable:true}));")
 deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.querySelector('#drop').getAttribute('aria-busy')==='false'&&document.querySelector('#upload-shortcut').disabled&&document.querySelector('#chat-attach').disabled"):break
  time.sleep(.1)
 check(cdp.js("document.querySelector('#upload-shortcut').disabled&&document.querySelector('#chat-attach').disabled&&document.querySelector('.permission').textContent.includes('仅浏览')")and not(FIXTURE/'权限已关闭.txt').exists(),'live permission polling disables file actions and leaves downloads available')
 cdp.call('Page.navigate',{'url':newurl.geturl()});deadline=time.time()+12
 while time.time()<deadline:
  if cdp.js("document.readyState==='complete'&&!!document.querySelector('#file-list')&&!document.querySelector('#drop')"):break
  time.sleep(.1)
 check(cdp.js("!document.querySelector('#drop')&&!document.querySelector('#upload-shortcut')&&document.body.textContent.includes('仅允许浏览和下载')"),'read-only shares expose no misleading upload controls')
 cdp.shot('read-only.png')
 cdp.close();print('PASS',checks,'share page, preview and browser upload checks',flush=True)
finally:
 if browser is not None:
  browser.terminate()
  try:browser.wait(timeout=10)
  except subprocess.TimeoutExpired:browser.kill()
 if proc is not None:
  try:proc.communicate('quit\n',timeout=12)
  except subprocess.TimeoutExpired:proc.kill();proc.wait()
