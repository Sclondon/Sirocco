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
// Safe to run twice. Exits 1 if Emscripten's code has changed, so an engine update gets looked at, not skipped.
const fs = require("fs");
const f = process.argv[2] || "build/index.js";
let s = fs.readFileSync(f, "utf8");
if (process.argv.includes("--check")) {
	const ok = s.includes("table.__free");
	console.log(ok ? "GL ids patched: " + f : "NOT PATCHED: " + f + " (run patch_web_gl.js on it; the JS heap leaks without it)");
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
