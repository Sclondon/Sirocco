// a long flight past every house: what is held as more designs are seen, then docked sideways
module.exports=async({G,span,page,sl})=>{
 await G('AudioServer.set_bus_mute(0,true)\nStartPick.save(0, 0)\nmain.start_run()\nmain.traffic.enabled = false\nawait w(6.0)\nmain.hud.port._exchange.show_sets(false)\nawait off()\nreturn 1');
 const names=JSON.parse(await G('var o := []\nfor s in Data.SYSTEMS.size():\n\to.append(Data.system_name(s))\nreturn JSON.stringify(o)'));
 const see='var o := {}\nfor g in main.lanes.groups:\n\tfor m in g["members"]:\n\t\tif m["node"] != null:\n\t\t\to[m["model"]] = true\nreturn "near " + ", ".join(o.keys()).replace("house:", "") + " | read %d pool %d" % [main.lanes._held.size(), main.lanes._pool.size()]';
 for(let round=0;round<2;round++)for(let s=0;s<names.length;s++)await span(`${round+1} ${names[s]}`,`freefly()\nif main.state == main.S.POPUP:\n\tmain._talk().choose(9, true)\n\tawait w(0.5)\nvar at := Vector3.INF\nvar bd := INF\nfor g in main.lanes.groups:\n\tvar d: float = (g["p"] as Vector3).distance_to(Data.system_pos(${s}))\n\tif String((g["members"][0] as Dictionary)["model"]).begins_with("house:") and d < bd and d < 1500.0:\n\t\tbd = d\n\t\tat = g["p"]\nif at == Vector3.INF:\n\tat = Data.system_pos(${s}) + Vector3(500.0, 0.0, 0.0)\nmain.ship.position = Vector3(at.x + 15.0, 0.0, at.z + 25.0)\nmain.ship.speed = 0.0\nmain.run.shield = main.run.shield_max()\nawait w(3.5)\n`+see);
 await span('home','await land(main.run.home)\nawait w(3.0)\nreturn main.state');console.log('TEX',JSON.stringify(await page.evaluate(()=>__texReport(18))));
 await page.setViewportSize({width:844,height:390});await sl(3);await span('docked sideways','main.hud.port.show_tab(1)\nawait w(2.0)\nmain.hud.port.show_tab(2)\nawait w(2.0)\nmain.hud.port.show_tab(0)\nawait w(2.0)\nreturn 1');
 await span('up sideways','await off()\nreturn main.state');
};
