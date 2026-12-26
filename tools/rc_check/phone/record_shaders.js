// node record_shaders.js <perf json with .shaders> <out web_shaders.json>
const fs=require('fs');const [a,out]=process.argv.slice(2);const j=JSON.parse(fs.readFileSync(a)).shaders;
const keys=[...new Set(j.used)];const map=new Map,bits=[];const id=i=>{if(!map.has(i)){map.set(i,bits.length);bits.push(j.T[i])}return map.get(i)};
const progs=keys.map(k=>k.split('|').map(p=>p.split(',').map(x=>id(+x))));fs.writeFileSync(out,JSON.stringify({bits,progs}));console.log('programs',progs.length,'of',j.used.length,'KB',Math.round(fs.statSync(out).size/1024),'gz',Math.round(require('zlib').gzipSync(fs.readFileSync(out)).length/1024));
