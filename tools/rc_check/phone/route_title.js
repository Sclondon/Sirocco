// ROUTE=route_title.js: the title for 20 s, then over one world of each kind (pr: programs made that were not in the list)
module.exports=async({G,span,shot})=>{
 await span('title 20 s',20);await shot('title');
 if(await G('return "ships" in main.title_view')!=='true')return;
 for(const n of ['Saturn','Earth','Solferine','Nefta','Kesh','Dakhla','Vesper','Lumen','Uranus'])
  await span(n,`var t = main.title_view\nt.world = pid("${n}")\nt.set_home(t.world)\nt.ships.begin()\nawait w(5.0)\nreturn Data.planet_name(t.home)`);
 await shot('last');
};
