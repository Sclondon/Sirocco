// Run after every web export: node tools/patch_web_gl.js build/index.js
//
// Emscripten's WebGL layer (Godot 4.8's web template, Emscripten 6.0.12) numbers every GL object from ONE counter
// shared by all its tables (buffers, vertex arrays, textures, programs, fences...), and pads each table with nulls up
// to that number when it adds to it. The game makes and frees ~15 buffers and ~11 vertex arrays a frame (every
// polygon a canvas item draws) and a fence a frame, so the counter runs into the millions and every table grows with
// it: the page's JavaScript heap rose ~15 MB a minute and never came back (Emscripten issue #21921).
// This swaps getNewId for one that reuses a freed slot of the same table (GL, like any driver, may hand out a
// deleted object's name again), so the tables stay as long as what is alive. Measured (bot run, 7 min): JS heap
// 53 -> 147 MB before, 43 -> 45 MB after; the game draws the same.
// Safe to run twice; fails loudly if Emscripten's code changes, so the next engine update gets looked at.
const fs = require("fs");
const f = process.argv[2] || "build/index.js";
let s = fs.readFileSync(f, "utf8");
const old = "getNewId:table=>{var ret=GL.counter++;for(var i=table.length;i<ret;i++){table[i]=null}return ret}";
const neu = "getNewId:table=>{GL.counter++;var n=table.length;if(n<1){table[0]=null;n=1}var c=table.__free|0;" +
	"for(var k=0;k<48&&n>1;k++){if(c<1||c>=n)c=1;if(table[c]===null){table.__free=c+1;return c}c++}" +
	"table.__free=c;table[n]=null;return n}";
if (s.includes("table.__free")) {
	console.log("already patched:", f);
} else if (!s.includes(old)) {
	console.error("NOT PATCHED: Emscripten's getNewId has changed in " + f + "; check whether it still pads every table to one counter");
	process.exit(1);
} else {
	fs.writeFileSync(f, s.replace(old, neu));
	console.log("patched GL ids:", f);
}
