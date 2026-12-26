// node srv.js <port> <folder of builds>: serves each build in it (/<build>/index.html) with the two hooks put in as it is
// served; stops by itself after 3 h
const http=require('http'),fs=require('fs'),path=require('path');const ROOT=path.resolve(process.argv[3]||'.');const T={'.html':'text/html','.js':'text/javascript','.wasm':'application/wasm','.png':'image/png'};
http.createServer((q,r)=>{const u=new URL(q.url,'http://x');const f=/^\/(hook|gltime)\.js$/.test(u.pathname)?path.join(__dirname,u.pathname):path.join(ROOT,decodeURIComponent(u.pathname));if(!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.writeHead(404);return r.end()}
let b=fs.readFileSync(f);if(f.endsWith('index.html')){b=b.toString().replace('<head>','<head><script src="/hook.js"></script><script src="/gltime.js"></script>')}
r.writeHead(200,{'Content-Type':T[path.extname(f)]||'application/octet-stream','Cache-Control':'no-store'});r.end(b)}).listen(+process.argv[2]||8791,'127.0.0.1',()=>console.log('up'));setTimeout(()=>process.exit(),3*3600e3);
