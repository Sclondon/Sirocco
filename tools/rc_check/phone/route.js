module.exports=async({G,span,tap,sl,shot,parts,page})=>{const P=parts==='all'?null:parts.split(',');const on=x=>!P||P.includes(x);
 const FF='freefly()\nmain.ship.position = Vector3(1800.0, 0.0, 1800.0)\n';
 await span('pick opens',async()=>{await tap('mid(main.hud.title._play)');await sl(3)});await shot('pick');
 await span('start run, port 1','StartPick.save(StartPick.starts(0)[0], 0)\nmain.start_run()\nawait w(8.0)\nreturn Data.planet_name(main.docked_at)');await shot('port');
 await span('port still',5);
 await span('shipyard','main.hud.port.show_tab(1)\nawait w(3.0)\nreturn 1');await span('ships','main.hud.port.show_tab(2)\nawait w(3.0)\nreturn 1');await span('back to trade','main.hud.port.show_tab(0)\nawait w(2.0)\nreturn 1');
 await span('launch','await off()\nreturn main.state');await shot('up');
 await span('orbit',5);
 await span('chart opens','freefly()\nmain.open_map()\nawait w(4.0)\nreturn main.state');await shot('chart');
 await span('chart still',4);
 await span('chart zoom','main.hud.map.zoom(maxi(main.active_system,0))\nawait w(3.0)\nreturn 1');
 await span('chart zoomed still',4);await shot('chartz');
 if(await G('return main.hud.map.has_method("_sel_planet") and "planet_page" in main.hud')==='true'){
  await span('lore opens',`var m = main.hud.map\nfor h in m._hits:\n\tif String(h[2]["kind"]) == "planet":\n\t\tm._tap(h[0])\n\t\tbreak\nawait w(4.0)\nreturn is_instance_valid(main.hud.planet_page)`);await shot('lore');
  await span('lore still',5);
  await span('lore switch','var p = main.hud.planet_page\nif p.worlds.size() > 1:\n\tp.go_to(p.worlds[1] if p.worlds[0] == p.planet else p.worlds[0])\nawait w(4.0)\nreturn p.worlds.size()');
  await span('lore closes','main.hud.planet_page.close()\nawait w(1.0)\nreturn 1');}
 await span('chart closes','main.close_map()\nawait w(3.0)\nmain.close_map()\nawait w(1.0)\nreturn main.state');
 await span('far jump settle',FF+'await w(4.0)\nreturn 1');
 await span('still in space',5);await shot('space');
 await span('cruise','Input.action_press("throttle_up")\nawait w(8.0)\nreturn main.ship.speed');
 await span('cruise turning','Input.action_press("turn_left")\nawait w(5.0)\nInput.action_release("turn_left")\nreturn main.ship.speed');
 await span('fold','main.run.fuel = 8.0\nmain.fold.toggle()\nawait w(7.0)\nreturn [main.fold.mode, main.ship.speed]');await shot('fold');
 await span('fold ends','main.fold.stop()\nInput.action_release("throttle_up")\nawait w(3.0)\nreturn main.ship.speed');
 await span('pirates come','main.run.day = 5.0\nvar s = main.ship\nvar p: Vector3 = s.position + s.forward() * 420.0\np.y = 0.0\nmain.traffic._add_group(p, 3, [p] as Array[Vector3], true)\nvar g: Dictionary = main.traffic.groups.pop_back()\nfor q in g["ships"]:\n\tq.position = s.position + s.forward() * 120.0 + s.right() * randf_range(-40.0, 40.0)\n\tq.position.y = 0.0\nawait w(1.5)\nmain.meet_pirates(g["ships"])\nreturn 1');
 await span('first box','await w(4.0)\nreturn main.state');await shot('box');
 await span('box still',3);
 await span('fight begins','main._talk().choose(1, true)\nfor i in 30:\n\tmain.run.shield = main.run.shield_max()\n\tawait w(0.1)\nreturn [main.state, main.pirates.size()]');
 await span('fight','Input.action_press("fire")\nfor i in 80:\n\tmain.run.shield = main.run.shield_max()\n\tfor p in main.pirates:\n\t\tp.hp = 1000.0\n\tawait w(0.1)\nInput.action_release("fire")\nreturn [main.state, main.pirates.size()]');await shot('fight');
 await span('fight ends','for p in main.pirates:\n\tp.hp = 0.0\nawait w(3.0)\nif main.state == main.S.POPUP:\n\tmain._talk().choose(9, true)\nreturn main.state');
 for(const n of ['Earth','Zahra']){await span('land '+n,`freefly()\nvar r := await land(pid("${n}"))\nawait w(1.5)\nreturn r`);await span('lift off '+n,'await off()\nreturn main.state');}
 await span('station fly-by','var best = null\nfor o in main.lanes.outposts:\n\tif o.has("wheel"):\n\t\tbest = o\n\t\tbreak\nif best == null:\n\treturn "none"\nfreefly()\nmain.ship.position = best["pos"] + Vector3(60.0, 0.0, 60.0)\nmain.ship.position.y = 0.0\nmain.ship.speed = 0.0\nawait w(6.0)\nreturn Data.planet_name(best.get("port", 0))');await shot('station');
 await span('busy lane','freefly()\nvar best := Vector3.ZERO\nvar bn := -1\nfor g in main.lanes.groups:\n\tvar k := 0\n\tfor h in main.lanes.groups:\n\t\tif (h["p"] as Vector3).distance_to(g["p"]) < 220.0:\n\t\t\tk += (h["members"] as Array).size()\n\tif k > bn:\n\t\tbn = k\n\t\tbest = g["p"]\nmain.ship.position = Vector3(best.x + 10.0, 0.0, best.z + 20.0)\nmain.ship.speed = 0.0\nawait w(4.0)\nreturn [bn, main.lanes.counts()]');
 await span('busy lane 2','for i in 8:\n\tif main.state == main.S.POPUP:\n\t\tmain._talk().choose(9, true)\n\tawait w(0.5)\nreturn main.state');await shot('lane');
};
