"use strict";
const test=require("node:test"),assert=require("node:assert/strict");
const {videoPoint}=require("../web/control.js");
const canvas=rect=>({width:1000,height:600,getBoundingClientRect:()=>rect});
test("canvas input uses native frame coordinates when fitted to viewport height",()=>{
  const c=canvas({left:43,top:0,width:1280,height:768});
  assert.deepEqual(videoPoint(c,{clientX:683,clientY:384}),{x:.5,y:.5});
  assert.deepEqual(videoPoint(c,{clientX:43,clientY:0}),{x:0,y:0});
});
test("horizontal viewport scrolling preserves the displayed canvas coordinates",()=>{
  const c=canvas({left:-200,top:0,width:1000,height:600});
  assert.deepEqual(videoPoint(c,{clientX:100,clientY:300}),{x:.3,y:.5});
});
test("fullscreen letterboxing rejects empty margins and clamps captured drags",()=>{
  const c=canvas({left:0,top:0,width:400,height:800});
  assert.deepEqual(videoPoint(c,{clientX:200,clientY:400}),{x:.5,y:.5});
  assert.equal(videoPoint(c,{clientX:200,clientY:30}),null);
  assert.deepEqual(videoPoint(c,{clientX:500,clientY:900},true),{x:1,y:1});
});
test("a missing or zero-sized surface cannot produce invalid input coordinates",()=>{
  assert.equal(videoPoint({width:0,height:0,getBoundingClientRect:()=>({width:0,height:0})},{clientX:0,clientY:0}),null);
});
