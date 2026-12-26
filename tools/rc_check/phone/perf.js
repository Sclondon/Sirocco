// node perf.js <build name> <out file, no extension> <cpu slowdown> [parts] [w] [h]   (srv.js running; ROUTE=<route file>, PORT, DSF)
// Plays a route in headless Chrome and prints a line a step: fps, the frame's own time (middle / 95% / worst, ms), GPU ms,
// draws, triangles, shader programs made, GPU and heap MB, every frame over 100 ms, what the step returned.
const {chromium}=require('C:/Projects/scareathon/trailer/node_modules/playwright-core');const fs=require('fs');
const [b,out,thr='4',parts='all',W='390',H='638']=process.argv.slice(2);const PORT=process.env.PORT||8791;
const LIB=`
func pid(n: String) -> int:
	for i in Data.PLANETS.size():
		if Data.planet_name(i) == n:
			return i
	return 0
func land(p: int) -> String:
	var c := Data.planet_pos(p)
	var out: Vector3 = c - Data.system_pos(Data.planet_system(p))
	out.y = 0.0
	main.ship.position = c + out.normalized() * (Data.planet_radius(p) + 20.0)
	main.ship.speed = 0.0
	var t0 := Time.get_ticks_msec()
	while not (main.ship.sphere and main.orbit_ease() >= 1.0) and Time.get_ticks_msec() - t0 < 20000:
		if main.state == main.S.POPUP:
			main._talk().choose(9, true)
		await f()
	main.near_planet = p
	main.dock_near()
	while main.state != main.S.PORT and Time.get_ticks_msec() - t0 < 40000:
		await f()
	return "state %d at %d" % [main.state, main.docked_at]
func off() -> void:
	main.hud.port.launch()
	var t0 := Time.get_ticks_msec()
	while main.state != main.S.FLY and Time.get_ticks_msec() - t0 < 20000:
		await f()
	await w(3.5)
func freefly() -> void:
	main._exit_sphere()
	main._ride = -1
	main.orbit_body = -1
	main.ship.sphere = false
func css(c: CanvasItem, p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * p) / 2.0
func mid(c: Control) -> Vector2:
	return css(c, c.size * 0.5)
`;
(async()=>{
 const ctx=await chromium.launchPersistentContext(`${require("os").tmpdir()}/sirocco_perf_${Date.now()}`,{executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,viewport:{width:+W,height:+H},deviceScaleFactor:+(process.env.DSF||2),hasTouch:true,isMobile:true,args:['--use-angle=d3d11','--enable-gpu','--ignore-gpu-blocklist','--mute-audio','--enable-precise-memory-info']});
 const page=ctx.pages()[0]||await ctx.newPage();const cdp=await ctx.newCDPSession(page);const errs=[];await page.addInitScript(()=>{window.__glRecord=1});page.on('pageerror',e=>errs.push('PAGE '+e));page.on('crash',()=>errs.push('CRASH'));
 const sl=s=>new Promise(r=>setTimeout(r,s*1000));let id=0;const spans=[];
 const G=async(body,to=90000)=>{id++;const code=LIB+'func go() -> Variant:\n'+body.split('\n').map(l=>'\t'+l).join('\n');
  return page.evaluate(([c,i,t])=>new Promise(res=>{(window.__q=window.__q||[]).push(c);const t0=performance.now();const h=setInterval(()=>{const r=window.__r&&window.__r[i];if(r!==undefined){clearInterval(h);res(r)}else if(performance.now()-t0>t){clearInterval(h);res('TIMEOUT')}},30)}),[code,id,to])};
 const at=async e=>{const r=await G('return '+e);const m=String(r).match(/(-?[\d.]+), (-?[\d.]+)/);return m&&[+m[1],+m[2]]};
 const tap=async e=>{const p=await at(e);if(!p){errs.push('noplace '+e);return}await page.touchscreen.tap(p[0],p[1])};
 const span=async(n,fn)=>{const a=await page.evaluate(n=>{window.__tag=n;const R=__rec;__cbs.length=0;return{f:R.frames,d:R.draws,t:R.tris,s:R.slow.length,at:performance.now(),p:R.progs.length}},n);
  let q;try{q=typeof fn==='string'?await G(fn):typeof fn==='number'?await sl(fn):await fn()}catch(e){q='EXC '+e}
  const r=await page.evaluate(a=>{const R=__rec,nf=R.frames-a.f;const c=[...__cbs].sort((x,y)=>x-y);const pc=(l,k)=>+(l[Math.floor(l.length*k)]||0).toFixed(1);const g=R.gpu.filter(x=>x[0]>=a.f).map(x=>x[1]).sort((x,y)=>x-y);const T=performance.now()-a.at;
   return{fps:+(nf/T*1000).toFixed(1),frames:nf,cb50:pc(c,.5),cb95:pc(c,.95),cbmax:pc(c,.99999),gpu50:pc(g,.5),gpu95:pc(g,.95),draws:Math.round((R.draws-a.d)/nf),ktris:Math.round((R.tris-a.t)/nf/1000),slow:R.slow.slice(a.s),progs:R.progs.length-a.p,mem:__mem()}},a);
  r.n=n;r.q=q;spans.push(r);console.log(`${n.padEnd(22)} fps ${r.fps} cb ${r.cb50}/${r.cb95}/${r.cbmax} gpu ${r.gpu50}/${r.gpu95} dr ${r.draws} kt ${r.ktris} pr ${r.progs} mem ${r.mem.gpuMB}/${r.mem.wasmMB} | >100: ${r.slow.filter(x=>x.ms>100).map(x=>x.ms+'(gl'+x.gl+(x.nprog?' p'+x.nprog:'')+')').join(' ')} | ${String(q??'').slice(0,60)}`);return q};
 const shot=n=>page.screenshot({path:`${out}_${n}.png`}).catch(()=>{});
 try{
  if(+thr>1)await cdp.send('Emulation.setCPUThrottlingRate',{rate:+thr});
  const t0=Date.now();await page.goto(`http://127.0.0.1:${PORT}/${b}/index.html`);
  await page.waitForFunction(()=>window.__rec&&__rec.firstBusy>0,null,{timeout:120000});
  const load=await page.evaluate(()=>({busy:__rec.firstBusy,slow:__rec.slow,progs:__rec.progs.length,gpu:__rec.gpuName,ext:__rec.ext}));console.log('LOAD',Date.now()-t0,JSON.stringify(load).slice(0,900));
  await span('title',6);
  await G('AudioServer.set_bus_mute(0,true)\nmain.traffic.enabled = false\nreturn 1');
  require('./'+(process.env.ROUTE||'route.js'))&&await require('./'+(process.env.ROUTE||'route.js'))({G,span,tap,at,sl,shot,page,cdp,parts,errs,LIB});
 }catch(e){console.log('EXC',e)}finally{
  const ex=await page.evaluate(()=>({log:__rec.log,progs:__rec.progs,shaders:window.__shaders&&{T:__shaders.T,used:__shaders.used,listed:__shaders.listed,hits:__shaders.hits,misses:__shaders.misses},lz:window.__lazyGL&&{n:__lazyGL.n,made:__lazyGL.made,ms:__lazyGL.ms}})).catch(()=>({}));fs.writeFileSync(`${out}.json`,JSON.stringify({spans,errs,...ex}));console.log('shaders',JSON.stringify(ex.shaders&&{l:ex.shaders.listed,h:ex.shaders.hits,m:ex.shaders.misses,u:ex.shaders.used.length}),JSON.stringify(ex.lz));console.log('errs',JSON.stringify(errs).slice(0,600),'log',JSON.stringify(ex.log||[]).slice(0,900));await ctx.close();}
})();
