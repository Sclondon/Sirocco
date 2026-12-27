// ROUTE=route_start.js: the start screens still for 8 s each: the side (or world) step, the ship step, a big ship, the collection
module.exports=async({G,span,tap,sl,shot})=>{
 await span('pick opens',async()=>{await tap('mid(main.hud.title._play)');await sl(3)});
 await span('side still',8);await shot('side');
 await span('next side','var p = main.hud.title.pick\np.pick_side(1)\nawait w(3.0)\nreturn Data.planet_name(p.planet())');
 await span('ship opens','var p = main.hud.title.pick\np.hull_id = 0\np._on_next()\nawait w(3.0)\nreturn p.page');
 await span('ship still',8);await shot('ship');
 await span('Barge','var p = main.hud.title.pick\np.hull_id = Data.hull_index("Barge")\np._show_hull()\nawait w(5.0)\nreturn p.hull()');
 await span('collection','var p = main.hud.title.pick\np.hull_id = p.COLLECTION\np._show_hull()\nawait w(5.0)\nreturn p.hull()');
 await span('back to the title','var p = main.hud.title.pick\np._set_page(0)\np._on_back()\nawait w(3.0)\nreturn p.visible');
};
