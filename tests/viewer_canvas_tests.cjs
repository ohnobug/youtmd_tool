"use strict";
const {test} = require("node:test"), assert = require("node:assert/strict"), fs = require("node:fs"), vm = require("node:vm"), path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../web/newviewer-canvas.js"), "utf8");
function fixture({noContext=false, quality=true}={}) {
  const frames=new Map(), errors=[], draws=[];let next=0, counter=1, fill=0, refuse=false;
  const document=new EventTarget();document.hidden=false;
  const video=new EventTarget();Object.assign(video,{readyState:2,videoWidth:320,videoHeight:180,paused:false,currentTime:0});
  if(quality)video.getVideoPlaybackQuality=()=>({totalVideoFrames:counter});
  const canvas=new EventTarget();Object.assign(canvas,{width:16,height:16});
  canvas.getContext=()=>noContext?null:{drawImage(...args){if(refuse)throw Error("draw failed");draws.push(args);},fillRect(){++fill;}};
  const global={document,requestAnimationFrame(fn){const id=next++;frames.set(id,fn);return id;},cancelAnimationFrame(id){frames.delete(id);}};
  vm.runInNewContext(source,{window:global});
  const create=()=>new global.DesktopCanvasViewer({video,canvas,onError:e=>errors.push(e)});
  const event=(target,type)=>target.dispatchEvent(new Event(type,{cancelable:true}));
  const tick=()=>{const item=frames.entries().next().value;assert.ok(item,"an animation frame must be scheduled");frames.delete(item[0]);item[1]();};
  return{create,canvas,video,document,frames,draws,errors,event,tick,advance:()=>++counter,setRefuse:value=>refuse=value,get fill(){return fill;}};
}
test("draws native stream dimensions and skips duplicate decoded frames",()=>{
  const f=fixture(),r=f.create();f.event(f.video,"playing");
  assert.equal(r.drawCount,1);assert.equal(f.canvas.width,320);assert.equal(f.canvas.height,180);
  assert.equal(f.frames.size,1);f.event(f.video,"playing");assert.equal(f.frames.size,1,"RAF id zero is still an active loop");
  f.tick();assert.equal(r.drawCount,1);f.advance();f.tick();assert.equal(r.drawCount,2);
  assert.equal(f.draws[1][0],f.video);assert.equal(f.draws[1][3],320);assert.equal(f.draws[1][4],180);
  f.video.videoWidth=640;f.video.videoHeight=360;f.event(f.video,"resize");
  assert.equal(f.canvas.width,640);assert.equal(f.canvas.height,360);r.close();assert.equal(f.frames.size,0);
});
test("pauses while hidden or paused and resumes without duplicate loops",()=>{
  const f=fixture(),r=f.create();f.event(f.video,"playing");
  f.video.paused=true;f.event(f.video,"pause");assert.equal(f.frames.size,0);
  f.document.hidden=true;f.video.paused=false;f.event(f.video,"playing");assert.equal(f.frames.size,0);
  f.document.hidden=false;f.event(f.document,"visibilitychange");assert.equal(f.frames.size,1);
  f.document.hidden=true;f.event(f.document,"visibilitychange");assert.equal(f.frames.size,0);
  r.close();f.document.hidden=false;f.event(f.document,"visibilitychange");assert.equal(f.frames.size,0);
});
test("clears old frames on reconnect and cancels queued callbacks on close",()=>{
  const f=fixture(),r=f.create();f.event(f.video,"playing");const queued=[...f.frames.values()][0];
  r.clear();assert.equal(f.frames.size,0);f.event(f.video,"playing");const count=r.drawCount;
  queued();assert.equal(r.drawCount,count);assert.equal(f.frames.size,1);
  r.close();r.close();assert.equal(f.frames.size,0);assert.equal(f.canvas.width,1);assert.equal(f.canvas.height,1);
  f.event(f.video,"loadeddata");f.event(f.video,"playing");assert.equal(r.drawCount,count);
});
test("blocks the canvas context menu even before remote control is granted",()=>{
  const f=fixture(),r=f.create(),e=new Event("contextmenu",{cancelable:true});
  assert.equal(f.canvas.dispatchEvent(e),false);assert.equal(e.defaultPrevented,true);
  r.close();assert.equal(f.canvas.dispatchEvent(new Event("contextmenu",{cancelable:true})),true);
});
test("falls back to media time without decoded-frame counters",()=>{
  const f=fixture({quality:false}),r=f.create();f.event(f.video,"playing");
  f.tick();assert.equal(r.drawCount,1);f.video.currentTime=1;f.tick();assert.equal(r.drawCount,2);r.close();
});
test("render errors stop rather than spinning and an explicit clear permits retry",()=>{
  const f=fixture(),r=f.create();f.event(f.video,"playing");f.setRefuse(true);f.advance();f.tick();
  assert.equal(f.errors.length,1);assert.equal(f.frames.size,0);f.event(f.video,"playing");assert.equal(f.frames.size,0);
  f.setRefuse(false);r.clear();f.event(f.video,"playing");assert.equal(f.frames.size,1);r.close();
});
test("a missing 2D context reports a clear setup error",()=>{
  const f=fixture({noContext:true});assert.throws(f.create,/无法绘制/);assert.equal(f.frames.size,0);
});
