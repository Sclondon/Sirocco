// times WebGL calls per frame; frames whose callback runs over 50 ms are kept with what they spent
(function(){
 const R=window.__rec;R.slow=[];R.progs=[];R.gpu=[];let F={},big=[];window.__tag='';
 const add=(k,ms,b)=>{const e=F[k]||(F[k]=[0,0,0]);e[0]+=ms;e[1]++;e[2]+=b||0};
 const P=WebGL2RenderingContext.prototype;
 const wrap=(n,k,bytes)=>{const o=P[n];if(!o)return;P[n]=function(...a){const t=performance.now();const r=o.apply(this,a);const d=performance.now()-t;add(k,d,bytes?bytes(a):0);if(d>8)big.push([n,Math.round(d)]);return r}};
 const src=new WeakMap(),att=new WeakMap();
 const ss=P.shaderSource;P.shaderSource=function(s,t){src.set(s,t);return ss.call(this,s,t)};
 const as=P.attachShader;P.attachShader=function(p,s){const l=att.get(p)||[];l.push(s);att.set(p,l);return as.call(this,p,s)};
 const lp=P.linkProgram;P.linkProgram=function(p){const t=performance.now();const l=(att.get(p)||[]).map(s=>src.get(s)||'');const all=l.join('\n');
  const u=[...new Set((all.match(/\bm_[a-zA-Z]\w*/g)||[]))].slice(0,8).join(',');const def=[...new Set((all.match(/^#define (\w+)$/gm)||[]))].map(x=>x.slice(8)).join(' ');
  R.progs.push([Math.round(t),window.__tag,all.length,u,def.slice(0,300)]);F.nprog=[0,(F.nprog?F.nprog[1]:0)+1,0];const r=lp.call(this,p);add('link',performance.now()-t);return r};
 wrap('compileShader','compile');wrap('getProgramParameter','linkwait');wrap('getShaderParameter','compwait');wrap('getProgramInfoLog','linkwait');wrap('getShaderInfoLog','compwait');wrap('getUniformLocation','uloc');wrap('getUniformBlockIndex','uloc');
 const tb=a=>{const d=a[a.length-1];return d&&d.byteLength||(a.length>=10?0:0)};
 const tb2=a=>{for(const x of a)if(x&&x.byteLength!==undefined&&typeof x!=='number'){const w=a.length>=9?(a[0]&&a[4]*a[5]*4):0;return w||0}return 0};
 wrap('texImage2D','tex',a=>a[3]*a[4]*4);wrap('texSubImage2D','tex',a=>a[4]*a[5]*4);wrap('texImage3D','tex');wrap('texSubImage3D','tex');wrap('compressedTexImage2D','tex');wrap('texStorage2D','tex');wrap('generateMipmap','mip');
 wrap('bufferData','buf');wrap('bufferSubData','buf');wrap('readPixels','read');wrap('getBufferSubData','read');wrap('clientWaitSync','sync');wrap('finish','sync');wrap('checkFramebufferStatus','fbo');wrap('getError','err');
 for(const n of ['drawElements','drawArrays','drawElementsInstanced','drawArraysInstanced'])wrap(n,'draw');
 // GPU time of each frame (this machine's GPU: only for comparing), and by framebuffer when __passes is on
 let gl=null,ext=null,q=null;const pend=[];const gc=HTMLCanvasElement.prototype.getContext;
 HTMLCanvasElement.prototype.getContext=function(t,o){const c=gc.call(this,t,o);if(t==='webgl2'&&c&&!gl&&this.id==='canvas'){gl=c;ext=c.getExtension('EXT_disjoint_timer_query_webgl2');R.gpuName=(e=>e&&c.getParameter(e.UNMASKED_RENDERER_WEBGL))(c.getExtension('WEBGL_debug_renderer_info'));R.ext=!!ext}return c};
 let key='',sizes=new Map();const bf=P.bindFramebuffer;
 const endq=()=>{if(q){gl.endQuery(ext.TIME_ELAPSED_EXT);pend.push([q,R.frames,key]);q=null}};const beg=(k)=>{if(!ext||q||pend.length>3000)return;key=k;q=gl.createQuery();gl.beginQuery(ext.TIME_ELAPSED_EXT,q)};
 let vp='';const v0=P.viewport;P.viewport=function(x,y,w,h){v0.call(this,x,y,w,h);if(window.__passes&&inF&&q&&(w+'x'+h)!==vp){vp=w+'x'+h;endq();beg(vp)}};
 let inF=false;window.__pass={};
 const raf=window.requestAnimationFrame.bind(window);
 window.requestAnimationFrame=f=>raf(t=>{F={};big=[];const h0=R.wasm?R.wasm.buffer.byteLength:0;const a=performance.now();inF=true;vp='';beg('frame');
  f(t);endq();inF=false;const d=performance.now()-a;
  if(d>100&&R.slow.length<4000){const o={t:Math.round(a),ms:Math.round(d),tag:window.__tag};let g=0;for(const k in F){if(k!=='nprog')g+=F[k][0];if(F[k][0]>2||k==='nprog')o[k]=k==='nprog'?F[k][1]:[Math.round(F[k][0]),F[k][1],+(F[k][2]/1048576).toFixed(1)]}o.gl=Math.round(g);o.big=big.slice(0,8);const h1=R.wasm?R.wasm.buffer.byteLength:0;if(h1!==h0)o.grew=(h1-h0)/1048576;o.ev=(window.__ev||[]).splice(0);R.slow.push(o)}else if(window.__ev)window.__ev.length=0;
  if(gl&&ext)while(pend.length&&gl.getQueryParameter(pend[0][0],gl.QUERY_RESULT_AVAILABLE)){const [x,fr,k]=pend.shift();const ns=gl.getQueryParameter(x,gl.QUERY_RESULT);gl.deleteQuery(x);const e=ns/1e6;const l=R.gpu[R.gpu.length-1];if(l&&l[0]===fr)l[1]+=e;else R.gpu.push([fr,e]);if(window.__passes){const m=__pass[k]||(__pass[k]=[0,0]);m[0]+=e;m[1]++}if(R.gpu.length>4000)R.gpu.shift()}
 });
})();
