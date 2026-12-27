// ROUTE=route_hulls.js: every hull in the same empty space, its frame time, what its moving parts take, and its draws
module.exports=async({G,page,sl})=>{
 await G('AudioServer.set_bus_mute(0,true)\nStartPick.save(0,0)\nmain.start_run()\nmain.traffic.enabled = false\nawait w(6.0)\nmain.hud.port._exchange.show_sets(false)\nawait off()\nfreefly()\nmain.ship.position = Vector3(1800.0, 0.0, 1800.0)\nmain.lanes.process_mode = Node.PROCESS_MODE_DISABLED\nmain.lanes.hide()\nmain.gates.process_mode = Node.PROCESS_MODE_DISABLED\nawait w(1.0)\nreturn 1');
 const names=JSON.parse(await G('var o := []\nfor h in Data.HULLS:\n\to.append(h["name"])\nreturn JSON.stringify(o)'));const R={};
 for(let round=0;round<4;round++)for(const n of (round%2?[...names].reverse():names)){
  const info=await G(`main.run.kind = Data.hull_index("${n}")\nmain.refit_ship()\nmain.ship.position = Vector3(1800.0, 0.0, 1800.0)\nmain.ship.speed = 0.0\nmain.run.shield = main.run.shield_max()\nInput.action_press("turn_left")\nawait w(1.0)\nvar rig = main.ship.model.get_node_or_null("Rig")\nvar us := 0.0\nif rig != null:\n\tvar t := Time.get_ticks_usec()\n\tfor i in 100:\n\t\trig._process(0.016)\n\tus = (Time.get_ticks_usec() - t) / 100.0\nreturn "%d %d %d" % [us, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), rig._part.size() if rig != null else 0]`);
  await sl(.3);const m=await page.evaluate(()=>{__cbs.length=0}).then(()=>sl(1.8)).then(()=>page.evaluate(()=>{const l=[...__cbs].filter(x=>x>0.5).sort((a,b)=>a-b);return l[l.length>>1]}));
  (R[n]=R[n]||{ms:[],us:[]}).ms.push(m);const p=info.split(' ');if(p.length!==3)console.log('!!',n,info);R[n].us.push(+p[0]);R[n].draws=p[1];R[n].parts=p[2]}
 for(const n of names){const r=R[n],s=a=>[...a].sort((x,y)=>x-y);console.log('HULL',n.padEnd(12),'frame',s(r.ms).map(x=>x.toFixed(1)).join(' ').padEnd(24),'rig us',s(r.us)[1],'draws',r.draws,'nodes',r.parts)}
};
