// Every Godot web export: run this on the exported index.js before it ships.
//   node patch_web_gl.js <export dir>/index.js
//   node patch_web_gl.js <export dir>/index.js --check   (changes nothing; exits 1 if not patched: for release checks)
// (Each game keeps a copy in its tools/; this is the master. Found in Sirocco, 2026-12-23.)
//
// The leak: Emscripten's WebGL layer (Godot 4.8's web templates: Emscripten 6.0.12) numbers every GL object from ONE
// counter shared by all its tables (buffers, vertex arrays, textures, programs, shaders, fences, framebuffers...),
// and pads a table with nulls up to that number whenever it adds to it. Godot's GL Compatibility renderer makes and
// frees GL objects every frame (a buffer and a vertex array for every polygon a canvas item draws, a fence a frame),
// so the counter climbs by thousands a second and every table grows with it, in the page's JavaScript heap, never
// returned. Sirocco: ~15 MB a minute (a 7 min run 53 -> 147 MB); about 2 GB in an hour of play has been reported
// (Emscripten issue #21921), which on a phone ends in the tab being killed.
// The fix: getNewId reuses a freed slot of the same table (GL, like any driver, may hand out a deleted object's name
// again), so each table stays as long as what is alive in it. Sirocco after: 43 -> 45 MB, the game draws the same.
// The counter itself still counts (glGetProgramiv checks ids against it).
// Second patch, the heap step (2026-12-23, Sirocco: the page's game memory jumped 221 -> 265 MB when its use
// crossed 221). Emscripten grows the wasm heap by 20% of its size each time it runs out (MEMORY_GROWTH_GEOMETRIC_STEP
// 0.2, at most 96 MB over the request: '_emscripten_resize_heap'), and a heap never shrinks, so at ~250 MB a phone
// pays up to ~45 MB it may never use. The settings reference says a bigger step means fewer resize hiccups (it puts
// one at about 20 ms), a smaller one less memory and more hiccups. Here a step is at most GROW_MB over what was
// asked for, and each grow is timed into window.__grows ([ms, new MB] per grow) so a release check can see them.
// Safe to run twice. Exits 1 if Emscripten's code has changed, so an engine update gets looked at, not skipped.
const fs = require("fs");
const f = process.argv[2] || "build/index.js";
let s = fs.readFileSync(f, "utf8");
if (process.argv.includes("--check")) {
	const ok = s.includes("table.__free") && s.includes("__grows");
	console.log(ok ? "GL ids and heap step patched: " + f : "NOT PATCHED: " + f + " (run patch_web_gl.js on it; the JS heap leaks without it, and the game heap grows in 20% steps)");
	process.exit(ok ? 0 : 1);
}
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
// the heap step
const GROW_MB = 8;
const hOld = "overGrownHeapSize=Math.min(overGrownHeapSize,requestedSize+100663296);";
const hNew = "overGrownHeapSize=Math.min(overGrownHeapSize,requestedSize+" + GROW_MB * 1048576 + ");";
const gOld = "var replacement=growMemory(newSize);";
const gNew = "var __t0=performance.now();var replacement=growMemory(newSize);(globalThis.__grows=globalThis.__grows||[]).push([+(performance.now()-__t0).toFixed(1),Math.round(newSize/1048576)]);";
let h = fs.readFileSync(f, "utf8");
if (h.includes("__grows")) {
	console.log("heap step already patched:", f);
} else if (!h.includes(hOld) || !h.includes(gOld)) {
	console.error("NOT PATCHED: Emscripten's _emscripten_resize_heap has changed in " + f + "; check its growth rule");
	process.exit(1);
} else {
	fs.writeFileSync(f, h.replace(hOld, hNew).replace(gOld, gNew));
	console.log("patched heap step (+" + GROW_MB + " MB):", f);
}
