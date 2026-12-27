// node record_shaders.js <perf json with .shaders> <web_shaders.json> [--add]   (--add: keeps what the list holds already)
const fs=require('fs');const [a,out,add]=process.argv.slice(2);const j=JSON.parse(fs.readFileSync(a)).shaders;
const map=new Map,bits=[],progs=[],seen=new Set;const id=t=>{if(!map.has(t)){map.set(t,bits.length);bits.push(t)}return map.get(t)};
const put=pair=>{const p=pair.map(s=>s.map(id)),k=JSON.stringify(p);if(!seen.has(k)){seen.add(k);progs.push(p)}};
if(add==='--add'&&fs.existsSync(out)){const o=JSON.parse(fs.readFileSync(out));o.progs.forEach(q=>put(q.map(s=>s.map(i=>o.bits[i]))))}
const had=progs.length;new Set(j.used).forEach(k=>put(k.split('|').map(p=>p.split(',').map(i=>j.T[+i]))));
fs.writeFileSync(out,JSON.stringify({bits,progs}));console.log('programs',progs.length,'(new',progs.length-had+')');
