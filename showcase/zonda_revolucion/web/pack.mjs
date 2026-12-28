import fs from 'fs'; import {MeshoptSimplifier as Q} from 'meshoptimizer/meshopt_simplifier.module.js'; import {MeshoptEncoder as E} from 'meshoptimizer/meshopt_encoder.module.js';
await Q.ready; await E.ready; Q.useExperimentalFeatures=true;
const R=JSON.parse(fs.readFileSync('raw/raw.json')), B=fs.readFileSync('raw/raw.bin'), ab=B.buffer.slice(B.byteOffset,B.byteOffset+B.length);
const EPS=+process.argv[2]||.0002, NA=13, tri=new Map(), M=new Map(); let t0=0,t1=0,uvm=0,stm=0;
for(const s of R.subs){
  const a=new Float32Array(ab,s.at,s.v*NA), ix=new Uint32Array(ab,s.at+s.v*NA*4,s.i); t0+=s.i/3;
  const pos=new Float32Array(s.v*3), at=new Float32Array(s.v*10);
  for(let i=0;i<s.v;i++){for(let k=0;k<3;k++)pos[i*3+k]=a[i*NA+k];for(let k=0;k<10;k++)at[i*10+k]=a[i*NA+3+k]}
  if(s.uv){                                                            // the twill repeats every 8 mm: move every connected piece near zero in UV, keep the sign of u
    const f=new Uint32Array(s.v).map((_,i)=>i),find=i=>{while(f[i]!==i)i=f[i]=f[f[i]];return i};for(let i=0;i<s.i;i+=3){f[find(ix[i+1])]=find(ix[i]);f[find(ix[i+2])]=find(ix[i])}
    const box=new Map(),r=.008;for(let i=0;i<s.v;i++){const p=find(i),b=box.get(p)||box.set(p,[1e9,-1e9,1e9,-1e9]).get(p),u=a[i*NA+8],v=a[i*NA+9];b[0]=Math.min(b[0],u);b[1]=Math.max(b[1],u);b[2]=Math.min(b[2],v);b[3]=Math.max(b[3],v)}
    for(let i=0;i<s.v;i++){const b=box.get(find(i)),d=[b[0]>=0?Math.floor(b[0]/r)*r:b[1]<=0?Math.ceil(b[1]/r)*r:0,Math.round((b[2]+b[3])/2/r)*r];for(let k=0;k<2;k++)at[i*10+5+k]=a[i*NA+8+k]=a[i*NA+8+k]-d[k]}}
  for(let r=0;r<3;r++){                                               // edge rows that touch the next panel bake black: lift them to their neighbours
    const sum=new Float32Array(s.v),c=new Float32Array(s.v);for(let i=0;i<s.i;i+=3)for(let k=0;k<3;k++){const p=ix[i+k],q=ix[i+(k+1)%3];sum[p]+=at[q*10+3];c[p]++;sum[q]+=at[p*10+3];c[q]++}
    for(let i=0;i<s.v;i++)if(c[i]){const v=Math.max(at[i*10+3],sum[i]/c[i]);at[i*10+3]=v;a[i*NA+6]=v}}
  const eps=/Tyre|Rim|Exhaust|Engine/.test(s.o)?EPS*1.6:/^Carbon_(Gloss|Stripe)/.test(s.m)?EPS*.12:EPS, uw=s.uv?.25:0, sw=s.st?1:0;
  const nw=/^Carbon_(Gloss|Stripe)/.test(s.m)?+process.argv[3]||.02:.003;
  const [o]=Q.simplifyWithAttributes(ix,pos,3,at,10,[nw,nw,nw,.004,.01,uw,uw,sw,sw,sw],null,0,eps,['LockBorder','ErrorAbsolute']);
  t1+=o.length/3; tri.set(s.m,(tri.get(s.m)||0)+o.length/3); if(!o.length)continue;
  const k=s.g+'|'+s.m; if(!M.has(k))M.set(k,{g:s.g,m:s.m,uv:false,st:false,parts:[]}); const m=M.get(k); m.uv||=s.uv; m.st||=s.st; m.parts.push({a,o});
}
for(const m of M.values()){                                            // merge, drop unused vertices
  const v=[],id=[];let n=0;
  for(const {a,o} of m.parts){const mp=new Map();for(const i of o){let j=mp.get(i);if(j===undefined){j=n++;mp.set(i,j);v.push(a.subarray(i*NA,i*NA+NA))}id.push(j)}}
  m.v=v;m.ix=new Uint32Array(id); const lo=[1e9,1e9,1e9],hi=[-1e9,-1e9,-1e9];
  for(const p of v){for(let k=0;k<3;k++){lo[k]=Math.min(lo[k],p[k]);hi[k]=Math.max(hi[k],p[k])} if(m.uv)m.us=Math.max(m.us||0,Math.abs(p[8]),Math.abs(p[9])); if(m.st)stm=Math.max(stm,Math.abs(p[10]),Math.abs(p[11]),Math.abs(p[12]))}
  m.c=lo.map((x,k)=>(x+hi[k])/2); m.s=Math.max(...lo.map((x,k)=>(hi[k]-x)/2),1e-4);
}
const out=[];let off=0;const put=b=>{const r=[off,b.length];out.push(Buffer.from(b));off+=b.length;const p=(4-off%4)%4;if(p){out.push(Buffer.alloc(p));off+=p}return r};
const q=x=>Math.round(Math.max(-1,Math.min(1,x))*32767), q10=x=>Math.max(-32767,Math.min(32767,Math.round(x*1023)*32)), J=[];
for(const m of M.values()){
  const n=m.v.length,[re,un]=E.reorderMesh(m.ix,true,true); if(un!==n)throw Error('verts '+un+' '+n);
  const w=(m.uv?2:0)+(m.st?4:0),P=new Int16Array(n*4),N=new Int16Array(n*4),X=new Int16Array(n*w);
  m.v.forEach((p,i)=>{const j=re[i];for(let k=0;k<3;k++){P[j*4+k]=q((p[k]-m.c[k])/m.s);N[j*4+k]=q10(p[3+k])}P[j*4+3]=q(p[7]);N[j*4+3]=Math.round(p[6]*255)*128;
    let f=j*w;if(m.uv){X[f++]=q(p[8]/m.us);X[f++]=q(p[9]/m.us)}if(m.st)for(let k=0;k<3;k++)X[f++]=q(p[10+k]/stm)});
  const u=x=>new Uint8Array(x.buffer);
  J.push({g:m.g,m:m.m,n,i:m.ix.length,uv:m.uv?+m.us.toFixed(6):0,st:+m.st,c:m.c.map(x=>+x.toFixed(6)),s:+m.s.toFixed(7),P:put(E.encodeVertexBuffer(u(P),n,8)),N:put(E.encodeVertexBuffer(u(N),n,8)),X:w?put(E.encodeVertexBuffer(u(X),n,w*2)):0,I:put(E.encodeIndexBuffer(u(m.ix),m.ix.length,4))});
}
const lamps=R.subs.filter(s=>s.m=='EMIT_Headlight').map(s=>{const a=new Float32Array(ab,s.at,s.v*NA),c=[0,0,0];for(let i=0;i<s.v;i++)for(let k=0;k<3;k++)c[k]+=a[i*NA+k]/s.v;return c.map(x=>+x.toFixed(4))});
const f=new Float32Array(new Uint8Array(fs.readFileSync('raw/floor.f32')).buffer), F=put(Uint8Array.from(f.map((_,i)=>{let a=0,n=0;for(let y=-1;y<2;y++)for(let x=-1;x<2;x++){const v=f[i+y*97+x];if(v!==undefined){a+=v;n++}}return a/n}),x=>Math.round(Math.min(1,Math.max(0,x))*255)));
fs.writeFileSync('site/car.bin',Buffer.concat(out)); fs.writeFileSync('site/car.json',JSON.stringify({N:R.N,ctl:R.ctl,stm,bytes:off,floor:F,lamps,groups:R.groups,meshes:J}));
console.log('Q tris',t0|0,'->',t1|0,'verts',J.reduce((a,m)=>a+m.n,0),'meshes',J.length,'bin MB',(off/1048576).toFixed(2),'json KB',fs.statSync('site/car.json').size>>10,'stm',stm);
console.log([...tri].sort((a,b)=>b[1]-a[1]).slice(0,8).map(x=>x.join(' ')).join(', '));
const bb=n=>{let lo=[9,9,9],hi=[-9,-9,-9];for(const s of R.subs)if(s.o.startsWith(n)){const a=new Float32Array(ab,s.at,s.v*NA);for(let i=0;i<s.v;i++)for(let k=0;k<3;k++){lo[k]=Math.min(lo[k],a[i*NA+k]);hi[k]=Math.max(hi[k],a[i*NA+k])}}return n+' '+lo.map((x,k)=>x.toFixed(2)+'..'+hi[k].toFixed(2)).join(' ')};
for(const n of ['','SteeringWheel_Body','Seat_','Engine_','RoofScoop','Dashboard'])console.log(bb(n));
