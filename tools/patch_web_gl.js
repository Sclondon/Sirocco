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
	const ok = s.includes("table.__free") && s.includes("__grows") && s.includes("__lazyGL");
	console.log(ok ? "GL ids, heap step and programs on first draw patched: " + f : "NOT PATCHED: " + f + " (run patch_web_gl.js on it; the JS heap leaks without it, and the game heap grows in 20% steps)");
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

// Third patch, programs made when first drawn (2026-12-26, Sirocco: "it often freezes for seconds while things load").
// Godot's Compatibility renderer compiles every material's shader four or five ways the moment the material appears
// (colour, instanced, depth, depth instanced, each with every kind of light), then once more for the lights really
// there, and waits for each one: of ~145 programs in the first ten minutes about a third ever draw. On a phone that is
// most of a freeze. Here a program's compile and link wait for the first thing drawn with it: what Godot does in
// between (status questions, uniform names, texture units, block bindings) is answered or noted, and played back then.
// A program never drawn is never compiled. A program that fails to link is reported in the console.
// window.__glWarm (set by the game while it draws its warm-up, out of sight): a draw with a program not ready yet
// starts its compile in the browser's own time (KHR_parallel_shader_compile where there is one) and is skipped.
//
// Fourth, the known programs made while the game downloads. web_shaders.json beside this file lists the sources of every
// program a full play draws with (tools/rc_check/record_shaders.js records it; they hold nothing about the device). It is
// copied next to index.js, and the page compiles them on the game's own canvas during the download, in the browser's
// threads. When Godot later asks for a program with the same source it gets the one already made. A source that is not in
// the list (a shader changed since it was recorded) is made on first draw as above, so a stale list costs only a freeze:
// record it again when shaders change. Programs Godot lets go of are kept for the next time (a cloud layer's was made
// anew at every landing). window.__shaders has the counts.
const TOP = "globalThis.__shaders=(()=>{var S={T:[],B:new Map,pool:new Map,used:[],listed:0,hits:0,misses:0};" +
	"S.id=x=>{var y=S.B.get(x);if(y===undefined){y=S.T.length;S.T.push(x);S.B.set(x,y)}return y};" +
	// a source is kept as the numbers of its paragraphs: a shader's variants differ in a few lines out of 130 KB
	"S.keep=t=>t.split('\\n\\n').map(S.id);S.text=a=>a.map(i=>S.T[i]).join('\\n\\n');S.key=(v,f)=>v.join()+'|'+f.join();" +
	"S.begin=j=>{var c=document.getElementById('canvas');var gl=j&&c&&c.getContext('webgl2'," + "ATTRS" + ");if(!gl)return;" +
	"gl.getExtension('KHR_parallel_shader_compile');var m=j.bits.map(S.id),n=0;S.listed=j.progs.length;" +
	// (each pair in the order Godot attaches them: the fragment shader, then the vertex shader)
	"var step=()=>{for(var k=0;k<4&&n<j.progs.length;k++,n++){var q=j.progs[n].map(a=>a.map(i=>m[i])),key=S.key(q[0],q[1]);if(S.made&&S.made.has(key))continue;" +
	"var p=gl.createProgram();q.forEach((a,i)=>{var h=gl.createShader(i?35633:35632);gl.shaderSource(h,S.text(a));gl.compileShader(h);gl.attachShader(p,h);gl.deleteShader(h)});gl.linkProgram(p);S.pool.set(key,p)}" +
	"if(n<j.progs.length)setTimeout(step,15)};step()};" +
	"try{var u=document.currentScript&&document.currentScript.src;if(u)fetch(new URL('index.shaders.json',u)).then(r=>r.ok?r.json():null).then(S.begin).catch(()=>{})}catch(e){}return S})();\n";
const ATTRS = "{alpha:false,depth:true,stencil:false,antialias:false,premultipliedAlpha:true,preserveDrawingBuffer:true,powerPreference:'default',failIfMajorPerformanceCaveat:false,desynchronized:false}"; // (what Godot asks for: the first asker's stand)
const L = [
	["var _emscripten_glShaderSource=(shader,count,string,length)=>{var source=GL.getSource(shader,count,string,length);GLctx.shaderSource(GL.shaders[shader],source)}",
		"var __sh=globalThis.__shaders;var __lz={n:0,made:0,skipped:0,ms:0," +
		"kick:p=>{var z=p.__lazy;if(z.k)return;z.k=1;__lz.made++;for(var s of z.sh){if(s.__src){GLctx.shaderSource(s,__sh.text(s.__src));GLctx.compileShader(s);s.__src=null}GLctx.attachShader(p,s)}GLctx.linkProgram(p)}," +
		"ready:p=>{var e=__lz.ext;if(e===undefined)e=__lz.ext=GLctx.getExtension('KHR_parallel_shader_compile');return e?GLctx.getProgramParameter(p,37297):true}," +
		"mat:p=>{var z=p.__lazy,t=performance.now();__lz.kick(p);p.__lazy=null;if(globalThis.__glRecord&&p.__key)__sh.used.push(p.__key);" +
		"if(!GLctx.getProgramParameter(p,35714)&&z.pre){__sh.bad=(__sh.bad||0)+1;var q=GLctx.createProgram();for(var a of ['name','maxUniformLength','maxAttributeLength','maxUniformBlockNameLength','uniformIdCounter','uniformLocsById','uniformSizeAndIdsByName','__names'])q[a]=p[a];" +
		"GL.programs[p.name]=q;if(GLctx.currentProgram===p)GLctx.currentProgram=q;GLctx.deleteProgram(p);p=q;z.k=0;p.__lazy=z;__lz.kick(p);p.__lazy=null}" + // (one made ahead that failed: made here as usual)
		"if(!GLctx.getProgramParameter(p,35714))console.error('GL program failed: '+GLctx.getProgramInfoLog(p)+z.sh.map(s=>GLctx.getShaderInfoLog(s)).join(' '));" +
		"for(var s of z.sh)if(s.__del)GLctx.deleteShader(s);" +
		"for(var n in p.__names)p.uniformLocsById[p.__names[n]]=GLctx.getUniformLocation(p,n);" +
		"for(var b of z.ub){var i=GLctx.getUniformBlockIndex(p,b[0]);if(i!=4294967295&&b[1]>=0)GLctx.uniformBlockBinding(p,i,b[1])}" +
		"GLctx.useProgram(p);for(var u of z.u){var l=p.uniformLocsById[u[0]];if(l)GLctx.uniform1iv(l,u[1])}" +
		"if(GLctx.currentProgram!==p)GLctx.useProgram(GLctx.currentProgram||null);__lz.ms+=performance.now()-t;return p}," +
		// before a draw: true when it may go ahead
		"draw:()=>{var p=GLctx.currentProgram;if(p&&p.__lazy){if(globalThis.__glWarm){__lz.kick(p);if(!__lz.ready(p)){__lz.skipped++;return false}}__lz.mat(p)}return true}};globalThis.__lazyGL=__lz;" +
		"var _emscripten_glShaderSource=(shader,count,string,length)=>{GL.shaders[shader].__src=__sh.keep(GL.getSource(shader,count,string,length))}"],
	["GLctx.transformFeedbackVaryings(program,vars,bufferMode)", "program.__tf=1;GLctx.transformFeedbackVaryings(program,vars,bufferMode)"],
	["var _emscripten_glCompileShader=shader=>{GLctx.compileShader(GL.shaders[shader])}", "var _emscripten_glCompileShader=shader=>{}"],
	["var _emscripten_glGetShaderiv=(shader,pname,p)=>{if(!p){GL.recordError(1281);return}", "var _emscripten_glGetShaderiv=(shader,pname,p)=>{if(!p){GL.recordError(1281);return}if(GL.shaders[shader].__src){HEAP32[p>>2]=pname==35713?1:0;return}"],
	["var _emscripten_glDeleteShader=id=>{if(!id)return;var shader=GL.shaders[id];if(!shader){GL.recordError(1281);return}GLctx.deleteShader(shader);", "var _emscripten_glDeleteShader=id=>{if(!id)return;var shader=GL.shaders[id];if(!shader){GL.recordError(1281);return}if(shader.__src)shader.__del=1;else GLctx.deleteShader(shader);"],
	["var _emscripten_glDeleteProgram=id=>{if(!id)return;var program=GL.programs[id];if(!program){GL.recordError(1281);return}", "var _emscripten_glDeleteProgram=id=>{if(!id)return;var program=GL.programs[id];if(!program){GL.recordError(1281);return}if(program.__lazy){for(var s of program.__lazy.sh)if(s.__del)GLctx.deleteShader(s);var k1=program.__lazy.k;program.__lazy=null;if(!k1)program.__key=null}" +
		"if(program.__key&&!__sh.pool.has(program.__key)){__sh.pool.set(program.__key,program);GL.programs[id]=null;return}"],
	["var _emscripten_glAttachShader=(program,shader)=>{GLctx.attachShader(GL.programs[program],GL.shaders[shader])}", "var _emscripten_glAttachShader=(program,shader)=>{(GL.programs[program].__sh=GL.programs[program].__sh||[]).push(GL.shaders[shader])}"],
	["var _emscripten_glLinkProgram=program=>{program=GL.programs[program];GLctx.linkProgram(program);program.uniformLocsById=0;", "var _emscripten_glLinkProgram=program=>{var id=program;program=GL.programs[id];__lz.n++;var sh=program.__sh||[],key=null,k=0;program.__sh=null;" +
		"if(sh.length==2&&!program.__tf&&sh[0].__src&&sh[1].__src){key=__sh.key(sh[0].__src,sh[1].__src);(__sh.made=__sh.made||new Set).add(key);var e=__sh.pool.get(key);" +
		"if(e){__sh.pool.delete(key);__sh.hits++;e.name=program.name;e.maxUniformLength=e.maxAttributeLength=e.maxUniformBlockNameLength=0;e.uniformIdCounter=1;GLctx.deleteProgram(program);program=GL.programs[id]=e;k=1}else __sh.misses++}" +
		"program.__key=key;program.__lazy={sh:sh,u:[],ub:[],k:k,pre:k};program.__names={};program.uniformLocsById={};"],
	["program=GL.programs[program];if(pname==35716){var log=GLctx.getProgramInfoLog(program);", "program=GL.programs[program];if(program.__lazy){if(pname==35714||pname==35716){HEAP32[p>>2]=pname==35714?1:0;return}program=__lz.mat(program)}if(pname==35716){var log=GLctx.getProgramInfoLog(program);"],
	["name=UTF8ToString(name);if(program=GL.programs[program]){webglPrepareUniformLocationsBeforeFirstUse(program);", "name=UTF8ToString(name);if(program=GL.programs[program]){if(program.__names){var id=program.__names[name];if(id===undefined){id=program.__names[name]=program.uniformIdCounter++;if(!program.__lazy)program.uniformLocsById[id]=GLctx.getUniformLocation(program,name)}return program.__lazy||program.uniformLocsById[id]?id:-1}webglPrepareUniformLocationsBeforeFirstUse(program);"],
	["var webglGetUniformLocation=location=>webglGetProgramUniformLocation(GLctx.currentProgram,location)", "var webglGetUniformLocation=location=>{var p=GLctx.currentProgram;if(p&&p.__lazy)p=__lz.mat(p);return webglGetProgramUniformLocation(p,location)}"],
	["var _emscripten_glUniform1i=(location,v0)=>{", "var _emscripten_glUniform1i=(location,v0)=>{var p=GLctx.currentProgram;if(p&&p.__lazy){p.__lazy.u.push([location,[v0]]);return}"],
	["var _emscripten_glUniform1iv=(location,count,value)=>{", "var _emscripten_glUniform1iv=(location,count,value)=>{var p=GLctx.currentProgram;if(p&&p.__lazy){if(count)p.__lazy.u.push([location,Array.from(HEAP32.subarray(value>>2,(value>>2)+count))]);return}"],
	["var _emscripten_glUseProgram=program=>{program=GL.programs[program];GLctx.useProgram(program);", "var _emscripten_glUseProgram=program=>{program=GL.programs[program];if(!program||!program.__lazy)GLctx.useProgram(program);"],
	["var _emscripten_glGetUniformBlockIndex=(program,uniformBlockName)=>", "var _emscripten_glGetUniformBlockIndex=(program,uniformBlockName)=>GL.programs[program].__lazy?GL.programs[program].__lazy.ub.push([UTF8ToString(uniformBlockName),-1])-1:"],
	["var _emscripten_glUniformBlockBinding=(program,uniformBlockIndex,uniformBlockBinding)=>{program=GL.programs[program];", "var _emscripten_glUniformBlockBinding=(program,uniformBlockIndex,uniformBlockBinding)=>{program=GL.programs[program];if(program.__lazy){program.__lazy.ub[uniformBlockIndex][1]=uniformBlockBinding;return}"],
	["{GLctx.drawArrays(mode,first,count)}", "{if(__lz.draw())GLctx.drawArrays(mode,first,count)}"],
	["{GLctx.drawElements(mode,count,type,indices)}", "{if(__lz.draw())GLctx.drawElements(mode,count,type,indices)}"],
	["{GLctx.drawArraysInstanced(mode,first,count,primcount)}", "{if(__lz.draw())GLctx.drawArraysInstanced(mode,first,count,primcount)}"],
	["{GLctx.drawElementsInstanced(mode,count,type,indices,primcount)}", "{if(__lz.draw())GLctx.drawElementsInstanced(mode,count,type,indices,primcount)}"],
	["var _emscripten_glBeginTransformFeedback=x0=>GLctx.beginTransformFeedback(x0)", "var _emscripten_glBeginTransformFeedback=x0=>{var p=GLctx.currentProgram;if(p&&p.__lazy)__lz.mat(p);GLctx.beginTransformFeedback(x0)}"],
];
let z = fs.readFileSync(f, "utf8");
if (z.includes("__lazyGL")) {
	console.log("programs on first draw already patched:", f);
} else {
	for (const [a, b] of L) {
		if (z.split(a).length !== 2) {
			console.error("NOT PATCHED: Emscripten's GL code has changed in " + f + " (programs on first draw): " + a.slice(0, 90));
			process.exit(1);
		}
		z = z.replace(a, () => b);
	}
	fs.writeFileSync(f, TOP.replace("ATTRS", () => ATTRS) + z);
	console.log("patched programs on first draw:", f);
}
const list = require("path").join(__dirname, "web_shaders.json");
if (fs.existsSync(list)) {
	fs.copyFileSync(list, f.replace(/\.js$/, ".shaders.json"));
	console.log("known programs beside it:", JSON.parse(fs.readFileSync(list, "utf8")).progs.length);
} else {
	console.log("no web_shaders.json: programs are made on first draw only");
}
