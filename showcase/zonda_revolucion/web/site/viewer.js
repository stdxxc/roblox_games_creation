import * as THREE from 'three';
import {OrbitControls} from 'https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/controls/OrbitControls.js';

const $ = id => document.getElementById(id), canvas = $('c'), still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const say = t => { $('load').hidden = false; $('load').firstElementChild.textContent = t; };

// ---------- load, with real progress
async function get(url, total, on) {
  const r = await fetch(url); if (!r.ok) throw Error(url + ' ' + r.status);
  if (!r.body || !total) return r.arrayBuffer();
  const rd = r.body.getReader(), out = new Uint8Array(total); let n = 0;
  for (;;) { const {done, value} = await rd.read(); if (done) break; out.set(value, n); n += value.length; on(n / total); }
  return out.buffer;
}

// ---------- materials: [colour (linear), metalness, roughness, clearcoat, clearcoat roughness]
const MAT = {
  Rim_BlackSatin: [[.014, .014, .015], 0, .42, .35, .28], Rim_YellowRing: [[.95, .56, .008], 0, .42, .3, .15], Caliper_Red: [[.56, .01, .008], 0, .45, .8, .1],
  Tyre_Rubber: [[.02, .02, .021], 0, .8], Plastic_Black: [[.016, .016, .017], 0, .42], Plastic_Black_Gloss: [[.01, .01, .011], 0, .16], PowderCoat_Black: [[.012, .012, .013], 0, .45, .5, .2],
  Plastic_White: [[.78, .78, .76], 0, .38], Plastic_Red: [[.6, .012, .01], 0, .28, .4, .03], Button_Blue: [[.01, .1, .55], 0, .18, .8, .03], Button_Green: [[.01, .3, .11], 0, .18, .8, .03],
  Reflector_Amber: [[.8, .32, .008], 0, .24, 1, .02], Lettering_White: [[.86, .86, .85], 0, .35], Void_Black: [[.004, .004, .004], 0, .85], Hose_Grey: [[.36, .36, .35], 0, .68],
  Paint_Red_Gloss: [[.68, .008, .007], 0, .4, 1, .03], Paint_White_Gloss: [[.84, .84, .82], 0, .4, 1, .03], Paint_Yellow_Gloss: [[.93, .43, .004], 0, .4, 1, .03], Paint_ChassisWhite: [[.74, .74, .72], 0, .4, .3, .03],
  Shock_YellowAnodised: [[.9, .47, .015], .75, .32], Alu_Machined: [[.72, .73, .745], 1, .3], Alu_Satin: [[.62, .625, .635], 1, .36], Tube_Chromoly: [[.52, .525, .535], 1, .32], Steel_Polished: [[.8, .8, .81], 1, .1],
  Steel_Bolt: [[.6, .595, .59], 1, .28], Alloy_Cast: [[.27, .26, .25], 1, .52], Titanium_Bronze: [[.3, .17, .105], 1, .36], Titanium_Burnt: [[.4, .3, .26], 1, .25], Anodised_Blue: [[.015, .1, .52], 1, .3],
  Anodised_Gold: [[.78, .44, .1], 1, .3], Anodised_Red: [[.6, .018, .016], 1, .3], Anodised_Black: [[.03, .03, .033], 1, .38], CamCover_Gold: [[.66, .42, .14], 1, .4], Mirror_Silver: [[.93, .94, .95], 1, .02],
  Ceramic_Coating: [[.7, .66, .58], 0, .62], Disc_CarbonCeramic: [[.24, .22, .205], .55, .36], BrakePad: [[.1, .095, .09], 0, .85], Rubber_Seal: [[.011, .011, .012], 0, .58],
  Alcantara_Black: [[.017, .017, .018], 0, .95], Leather_Red: [[.47, .02, .013], 0, .48, .12, .35], Webbing_Black: [[.03, .03, .033], 0, .62], Radiator_Fins: [[.1, .1, .105], .9, .5],
  Lamp_Chrome: [[.66, .67, .69], 1, .08], Lamp_Reflector: [[.17, .172, .18], 1, .18], Lamp_Dark: [[.012, .01, .008], 0, .12, 1, .03],
  EMIT_DisplayPanel: [[.004, .004, .005], 0, .12, 1, .03], EMIT_DisplayUI: [[.55, .6, .65], 0, .4], EMIT_LedButtonGreen: [[.01, .3, .1], 0, .25], EMIT_LedYellow: [[.6, .36, .01], 0, .4], EMIT_LedRed: [[.5, .01, .008], 0, .4],
  EMIT_TailLight: [[.45, .012, .009], 0, .22, 1, .015], EMIT_Headlight: [[.92, .94, .95], 0, .06, 1, .02],
  Carbon_Gloss: [[.056, .056, .059], 1, .36, 1, .012], Carbon_Interior: [[.045, .045, .048], 1, .4, .9, .1], Carbon_Satin: [[.04, .04, .042], 1, .45, .45, .32],
  Carbon_Stripe_Centre: [[.056, .056, .059], 1, .36, 1, .012], Carbon_Stripe_Side: [[.056, .056, .059], 1, .36, 1, .012], Carbon_Stripe_Corner: [[.056, .056, .059], 1, .36, 1, .012],
};
// painted bands, metres on the stored distance field: start, end of red, end of white, end of yellow
const BAND = {Carbon_Stripe_Centre: [-9, 0, .009, .026], Carbon_Stripe_Side: [0, .015, .024, .045], Carbon_Stripe_Corner: [0, .0092, .0148, .0285]};
const LIFT = {value: 0};                                                // opens up the baked shade when the panels that cast it are open, or inside the cabin
const f = x => { const s = String(x); return /[.e]/.test(s) ? s : s + '.'; };

function material(name, D) {
  if (name === 'Glass_Screen' || name === 'Lamp_Cover') {
    const m = new THREE.MeshPhysicalMaterial({color: name === 'Glass_Screen' ? 0x0a0d0d : 0x223, roughness: .02, metalness: 0, transparent: true, opacity: name === 'Glass_Screen' ? .3 : .1, depthWrite: false, side: THREE.FrontSide});
    if (name === 'Glass_Screen') m.onBeforeCompile = s => {              // black ceramic band along the top edge of the windscreen
      s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nattribute float aEx;varying float vEx;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvEx=aEx;');
      s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying float vEx;').replace('#include <color_fragment>', 'if(vEx>0.){diffuseColor=vec4(.006,.006,.007,1.);}');
    };
    return m;
  }
  const [c, me, ro, cc = 0, cr = .03] = MAT[name] || [[.5, .5, .5], 0, .5], m = new THREE.MeshPhysicalMaterial({metalness: me, roughness: ro, clearcoat: cc, clearcoatRoughness: cr, side: THREE.DoubleSide});
  m.color.setRGB(...c); m.name = name;
  const carbon = name.startsWith('Carbon'), band = BAND[name], tail = name === 'EMIT_TailLight';
  let body = '';
  if (carbon) body += `{                                                  // 2x2 twill, 2 mm tows, mirrored about the centre line
    const float T=.002; vec2 q=vUv2; float side=q.x<0.?-1.:1.; float a=abs(q.x)/T,b=q.y/T;
    vec2 w=vec2(length(vec2(dFdx(q.x),dFdy(q.x))),length(vec2(dFdx(q.y),dFdy(q.y))))/T; float fade=1.-smoothstep(.22,.8,max(w.x,w.y));
    float ia=floor(a),ib=floor(b),fa=a-ia,fb=b-ib,mm=mod(ia-ib,4.),warp=mm<1.5?1.:0.,weft=1.-warp;
    float ac=fa*warp+fb*weft, al=((1.-mm)+fb)*warp+((mm-2.)+fa)*weft, c1=(ac-.5)*.42, c2=(al-1.)*.13;
    float na=(c1*warp+c2*weft)*side, nb=c2*warp+c1*weft;
    vec3 p0=dFdx(-vViewPosition),p1=dFdy(-vViewPosition); vec2 s0=dFdx(q),s1=dFdy(q); vec3 N=normal,c0=cross(p1,N),cc1=cross(N,p0);
    vec3 tt=c0*s0.x+cc1*s1.x, bb=c0*s0.y+cc1*s1.y; float d=max(dot(tt,tt),dot(bb,bb)); float k=d==0.?0.:inversesqrt(d);
    normal=normalize(N+(tt*na+bb*nb)*k*fade);
    float edge=mix(1.,.45,smoothstep(.36,.5,abs(ac-.5)))*mix(1.,.62,smoothstep(.8,1.,abs(al-1.)));
    float tow=fract(sin(dot(vec2(ia*warp+ib*weft,warp*7.+side),vec2(12.9898,78.233)))*43758.5453)*.3+.85;
    diffuseColor.rgb*=mix(.76,edge*tow*(warp>.5?1.12:.88),fade);
  }`;
  if (band) body += `{
    vec3 s=vSt*${f(D.stm)}; float h=max(.03-abs(s.x-s.y),0.)/.03, d=min(s.x,s.y)${name.endsWith('Centre') ? '-h*h*h*.005' : ''};
    float w=max(fwidth(d),1e-5); #define EDGE(x) clamp((d-(x))/w+.5,0.,1.)
    float on=step(.5,vEx)*(1.-EDGE(${f(band[3])}))*step(0.,s.z)*${band[0] < 0 ? '1.' : 'EDGE(0.)'};
    vec3 pc=mix(mix(vec3(.68,.008,.007),vec3(.84,.84,.82),EDGE(${f(band[1])})),vec3(.93,.43,.004),EDGE(${f(band[2])}));
    diffuseColor.rgb=mix(diffuseColor.rgb,pc,on); metalnessFactor*=1.-on; roughnessFactor=mix(roughnessFactor,.5,on); normal=normalize(mix(normal,nonPerturbedNormal,on));
  }`.replace(/(.*)#define EDGE\(x\)(.*)\n/, (_, a, b) => a + '\n#define EDGE(x)' + b + '\n');
  if (tail) body += `{                                                    // one row of round LED modules along the lamp
    vec3 s=vSt*${f(D.stm)}; float a=fract(s.x/.03)*.03-.015,c=s.y-.0185,r=length(vec2(a,c)); float dome=sqrt(max(0.,1.-r*r/(.0118*.0118)));
    diffuseColor.rgb=mix(vec3(.16,.003,.003),vec3(.62,.014,.01),dome); vDome=dome;
  }`;
  m.onBeforeCompile = s => {
    const u = carbon ? 'varying vec2 vUv2;' : '', t = band || tail ? 'varying vec3 vSt;' : '';
    s.uniforms.uLift = LIFT;
    s.vertexShader = s.vertexShader.replace('#include <common>', `#include <common>\nattribute float aAO,aEx;${carbon ? 'attribute vec2 aUv;' : ''}${t && 'attribute vec3 aSt;'}varying float vAO,vEx;${u}${t}`)
      .replace('#include <begin_vertex>', `#include <begin_vertex>\nvAO=aAO;vEx=aEx;${carbon ? 'vUv2=aUv;' : ''}${t && 'vSt=aSt;'}`);
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>\nuniform float uLift;varying float vAO,vEx;${u}${t}${tail ? 'float vDome=0.;' : ''}`)
      .replace('#include <clearcoat_normal_fragment_begin>', body + '\n#include <clearcoat_normal_fragment_begin>')
      .replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>' + (tail ? '\ntotalEmissiveRadiance*=.15+vDome*1.3;' : ''))
      .replace('#include <aomap_fragment>', `{
        float ao=clamp(vAO,0.,1.); ao=mix(ao,.3+.7*ao,uLift); reflectedLight.indirectDiffuse*=ao;
        float nv=saturate(dot(geometryNormal,geometryViewDir)); float so=clamp(pow(nv+ao,exp2(-16.*material.roughness-1.))-1.+ao,0.,1.); so=mix(so,1.,.35)*smoothstep(0.,.45,ao); reflectedLight.indirectSpecular*=so;
        #ifdef USE_CLEARCOAT
          clearcoatSpecularIndirect*=so;
        #endif
      }`);
  };
  m.customProgramCacheKey = () => name;
  return m;
}

// ---------- the studio that the car reflects: a dark room with soft boxes
function studio(R) {
  const s = new THREE.Scene(), box = (w, h, x, y, z, k, c = 0xffffff) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({side: THREE.DoubleSide})); m.material.color.set(c).multiplyScalar(k); m.position.set(x, y, z); m.lookAt(0, .5, 0); s.add(m); };
  const dome = new THREE.Mesh(new THREE.SphereGeometry(30, 32, 16), new THREE.ShaderMaterial({side: THREE.BackSide, vertexShader: 'varying vec3 p;void main(){p=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
    fragmentShader: 'varying vec3 p;void main(){float y=normalize(p).y;vec3 c=y<0.?mix(vec3(.05),vec3(.03),-y):mix(vec3(.10),vec3(.025),smoothstep(0.,.6,y));gl_FragColor=vec4(c,1.);}'}));
  s.add(dome);
  box(2.6, 13, 0, 11, 0, 5.5); box(16, 1.8, -13, 6, 0, 6); box(16, 1.8, 13, 6, 0, 6); box(9, 1.2, 0, 6, 15, 4); box(9, 1.2, 0, 6, -15, 4);
  const g = new THREE.PMREMGenerator(R), t = g.fromScene(s, .012, .1, 60).texture; g.dispose(); return t;
}

try {
  const R = new THREE.WebGLRenderer({canvas, antialias: true, alpha: false});
  R.setPixelRatio(Math.min(devicePixelRatio, 2)); R.toneMapping = THREE.AgXToneMapping; R.toneMappingExposure = 1.25;
  const D = await (await fetch('car.json')).json();
  const bin = new Uint8Array(await get('car.bin', D.bytes, p => { $('load').querySelector('b').style.width = p * 100 + '%'; }));
  let MeshoptDecoder; try { ({MeshoptDecoder} = await import('./meshopt.js')); await MeshoptDecoder.ready; } catch { ({MeshoptDecoder} = await import('./meshopt-ref.js')); }   // plain JS decoder where WebAssembly is blocked
  say('Собираю детали');
  const scene = new THREE.Scene(), car = new THREE.Group(); scene.environment = studio(R); scene.background = new THREE.Color('#b3101a');
  car.rotation.x = -Math.PI / 2; car.position.z = 1.39; scene.add(car);                              // Blender axes: Z up, nose to -Y; origin between the axles

  const dec = ([o, l], n, st, mode = 'ATTRIBUTES') => { const u = new Uint8Array(n * st); MeshoptDecoder.decodeGltfBuffer(u, n, st, bin.subarray(o, o + l), mode); return u.buffer; };
  const mats = {}, groups = D.groups.map(() => { const g = new THREE.Group(); g.matrixAutoUpdate = false; car.add(g); return g; });
  let tick = performance.now();
  for (const m of D.meshes) {
    const g = new THREE.BufferGeometry(), P = new THREE.InterleavedBuffer(new Int16Array(dec(m.P, m.n, 8)), 4), N = new THREE.InterleavedBuffer(new Int16Array(dec(m.N, m.n, 8)), 4), IA = THREE.InterleavedBufferAttribute;
    g.setAttribute('position', new IA(P, 3, 0, true)); g.setAttribute('aEx', new IA(P, 1, 3, true)); g.setAttribute('normal', new IA(N, 3, 0, true)); g.setAttribute('aAO', new IA(N, 1, 3, true));
    const uv = m.uv ? 2 : 0, w = uv + m.st * 4;
    if (w) {
      const q = new Int16Array(dec(m.X, m.n, w * 2)), X = new THREE.InterleavedBuffer(q, w); if (m.st) g.setAttribute('aSt', new IA(X, 3, uv, true));
      if (uv) { const F = new Float32Array(m.n * 2); for (let i = 0; i < m.n; i++) { F[i * 2] = q[i * w] * m.uv / 32767; F[i * 2 + 1] = q[i * w + 1] * m.uv / 32767; } g.setAttribute('aUv', new THREE.BufferAttribute(F, 2)); }   // weave coordinates, metres
    }
    g.setIndex(new THREE.BufferAttribute(new Uint32Array(dec(m.I, m.i, 4, 'TRIANGLES')), 1));
    g.boundingSphere = new THREE.Sphere(new THREE.Vector3(), 1.75); g.boundingBox = new THREE.Box3(new THREE.Vector3(-1, -1, -1), new THREE.Vector3(1, 1, 1));
    const o = new THREE.Mesh(g, mats[m.m] ||= material(m.m, D)); o.position.fromArray(m.c); o.scale.setScalar(m.s); if (o.material.transparent) o.renderOrder = 2; groups[m.g].add(o);
    if (performance.now() - tick > 40) { await new Promise(r => setTimeout(r)); tick = performance.now(); }
  }

  // ---------- floor: baked contact shadow
  const F = bin.subarray(D.floor[0], D.floor[0] + D.floor[1]), fw = 97, fh = F.length / fw, px = new Uint8Array(fw * fh * 4);
  for (let y = 0; y < fh; y++) for (let x = 0; x < fw; x++) { const e = Math.min(1, x / 14, (fw - 1 - x) / 14, y / 14, (fh - 1 - y) / 14), k = y * fw + x; px[k * 4 + 3] = (255 - F[k]) * Math.max(0, e) * .96; }
  const tx = new THREE.DataTexture(px, fw, fh); tx.magFilter = tx.minFilter = THREE.LinearFilter; tx.needsUpdate = true;
  const fl = new THREE.Mesh(new THREE.PlaneGeometry(3.8, 6.5), new THREE.MeshBasicMaterial({map: tx, transparent: true, depthWrite: false, toneMapped: false})); fl.position.set(0, 1.35, -.002); fl.renderOrder = -1; car.add(fl);

  // ---------- camera
  const cam = new THREE.PerspectiveCamera(32, 1, .03, 80), oc = new OrbitControls(cam, canvas); oc.enableDamping = !still; oc.dampingFactor = .07; oc.minDistance = .25; oc.maxDistance = 16; oc.maxPolarAngle = 1.62; oc.zoomSpeed = .8; oc.autoRotateSpeed = .7; oc.autoRotate = !still;
  const V = {                                                                                          // target, direction, distance (0 = fit), field of view
    Общий: [[0, .5, 0], [-.72, .24, .9], 0, 32], Спереди: [[0, .5, 0], [0, .12, 1], 0, 28], Сбоку: [[0, .5, 0], [1, .07, 0], 0, 28], Сзади: [[0, .5, 0], [.55, .26, -1], 0, 32], Сверху: [[0, .3, 0], [0, 1, .001], 0, 32],
    Салон: [[.1, .62, .95], [-.12, .3, -.9], .9, 70], Мотор: [[0, .42, -.85], [.9, .85, .5], 2.7, 36], Колесо: [[.85, .36, 1.39], [1, .12, .45], 1.7, 32],
  };
  let fly = null, view = 'Общий';
  function goal(n) {                                                                                   // nearest distance at which the car, with whatever is open, fits the frame
    const [t, d, k, fov] = V[n], D0 = new THREE.Vector3(...d).normalize(), T = new THREE.Vector3(...t); if (k) return {T, r: k, D: D0, fov};
    const o = to.front_clip, e = to.rear_clip, w = to.door_left || to.door_right, x = w ? 1.55 : 1.04, y = o || e ? 2.05 : 1.14, z1 = 2.52 + .35 * o, z0 = -2.37 - .75 * e; T.set(0, y / 2, (z0 + z1) / 2);
    const X = new THREE.Vector3().crossVectors(new THREE.Vector3(0, 1, 0), D0).normalize(), Y = new THREE.Vector3().crossVectors(D0, X), h = Math.tan(fov * Math.PI / 360), p = new THREE.Vector3(); let r = 0;
    for (let i = 0; i < 8; i++) { p.set(i & 1 ? x : -x, i & 2 ? y : 0, i & 4 ? z1 : z0).sub(T); r = Math.max(r, Math.abs(p.dot(X)) / (h * cam.aspect * .93) + p.dot(D0), Math.abs(p.dot(Y)) / (h * .9) + p.dot(D0)); }
    return {T, r: Math.min(r, 16), D: D0, fov};
  }
  function go(n, now) {
    view = n; const g = goal(n); marks(); if (n === 'Мотор') set('rear_clip', 1);
    const s = new THREE.Spherical().setFromVector3(g.D.clone().multiplyScalar(g.r)), a = new THREE.Spherical().setFromVector3(cam.position.clone().sub(oc.target));
    if (now || still) { oc.target.copy(g.T); cam.position.setFromSpherical(s).add(g.T); cam.fov = g.fov; cam.updateProjectionMatrix(); oc.update(); dirty(); return; }
    let dt = s.theta - a.theta; dt -= Math.round(dt / (2 * Math.PI)) * 2 * Math.PI;
    fly = {t: 0, a, s, dt, T0: oc.target.clone(), T1: g.T, f0: cam.fov, f1: g.fov}; oc.enabled = false; dirty();
  }

  // ---------- moving parts: poses sampled from the Blender rig
  const st = {door_left: 0, door_right: 0, front_clip: 0, rear_clip: 0, steer: 0, wing_flap: 0, wheel_roll: 0}, to = {...st}; let spin = false, dirtyT = 2;
  const dirty = () => { dirtyT = 2; }, A = new THREE.Matrix4(), Bm = new THREE.Matrix4(), q0 = new THREE.Quaternion(), q1 = new THREE.Quaternion(), p0 = new THREE.Vector3(), p1 = new THREE.Vector3(), one = new THREE.Vector3(1, 1, 1);
  const quat = (q, k) => q.set(k[4], k[5], k[6], k[3]);
  function pose(k, x, M) { const y = Math.max(0, Math.min(1, x)) * (k.length - 1), i = Math.min(k.length - 2, Math.floor(y)), t = y - i; p0.fromArray(k[i]).lerp(p1.fromArray(k[i + 1]), t); quat(q0, k[i]).slerp(quat(q1, k[i + 1]), t); return M.compose(p0, q0, one); }
  const roll = D.groups.map(g => {                                                                     // wheel turn per metre and the hub centre, from the first samples
    if (!g.wheel_roll) return null; const [a, b] = [g.wheel_roll[0], g.wheel_roll[4]], q = quat(new THREE.Quaternion(), b), an = 2 * Math.acos(Math.min(1, Math.abs(q.w))), ax = new THREE.Vector3(q.x, q.y, q.z).normalize().multiplyScalar(Math.sign(q.w) || 1);
    const tr = new THREE.Vector3().fromArray(b), per = tr.clone().sub(ax.clone().multiplyScalar(tr.dot(ax))), c = per.clone().multiplyScalar(.5).add(ax.clone().cross(per).multiplyScalar(.5 / Math.tan(an / 2)));
    return {ax, c, w: an / (4 * .5 / (D.N - 1))};
  });
  function rig() {
    D.groups.forEach((g, i) => {
      const M = groups[i].matrix.identity();
      for (const c of ['door_left', 'door_right', 'front_clip', 'rear_clip', 'steer', 'wing_flap']) if (g[c]) { const [a, b] = D.ctl[c]; M.multiply(pose(g[c], (st[c] - a) / (b - a), A)); }
      if (roll[i]) { const r = roll[i]; q0.setFromAxisAngle(r.ax, r.w * st.wheel_roll); p0.copy(r.c).applyQuaternion(q0); M.multiply(A.compose(p1.copy(r.c).sub(p0), q0, one)); }
      groups[i].matrixWorldNeedsUpdate = true;
    });
    car.updateMatrixWorld(true);
  }

  // ---------- lights
  const lamp = {head: 0, tail: 0}, lt = {head: 0, tail: 0};
  mats.EMIT_Headlight.emissive.setRGB(1, .95, .86); mats.EMIT_TailLight.emissive.setRGB(1, .02, .012); mats.EMIT_DisplayUI.emissive.setRGB(.7, .85, 1);
  const glowTex = (() => { const c = document.createElement('canvas'); c.width = c.height = 128; const x = c.getContext('2d'), g = x.createRadialGradient(64, 64, 0, 64, 64, 64); g.addColorStop(0, 'rgba(255,250,235,1)'); g.addColorStop(.12, 'rgba(255,245,225,.55)'); g.addColorStop(.4, 'rgba(255,240,215,.13)'); g.addColorStop(1, 'rgba(255,240,215,0)'); x.fillStyle = g; x.fillRect(0, 0, 128, 128); return new THREE.CanvasTexture(c); })();
  const glows = (D.lamps).map(p => { const s = new THREE.Sprite(new THREE.SpriteMaterial({map: glowTex, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, opacity: 0})); s.position.fromArray(p); s.scale.setScalar(.42); s.renderOrder = 5; const hg = D.groups.findIndex(g => g.front_clip && Object.keys(g).length === 1); groups[hg].add(s); return s; });

  // ---------- controls
  const B = [['Левая дверь', 'door_left'], ['Правая дверь', 'door_right'], ['Передний капот', 'front_clip'], ['Задний капот', 'rear_clip'], ['Фары', 'head'], ['Габариты', 'tail'], ['Крутить колёса', 'spin']];
  $('parts').replaceChildren(...B.map(([t, k]) => { const b = document.createElement('button'); b.type = 'button'; b.id = 'b-' + k; b.textContent = t; b.onclick = () => { if (k === 'spin') { spin = !spin; dirty(); marks(); } else { set(k, val(k) ? 0 : 1); if (view && V[view][2] === 0) go(view); } }; return b; }));
  $('views').replaceChildren(...Object.keys(V).map((n, i) => { const b = document.createElement('button'); b.type = 'button'; b.id = 'v-' + i; b.dataset.v = n; b.textContent = n; b.onclick = () => { oc.autoRotate = false; go(n); }; return b; }));
  function val(k) { return k in lt ? lt[k] : k === 'spin' ? +spin : to[k]; }
  function set(k, v) { if (k in lt) lt[k] = v; else to[k] = v; marks(); dirty(); }
  function marks() { for (const [, k] of B) $('b-' + k)?.setAttribute('aria-pressed', !!val(k)); for (const b of $('views').children) b.setAttribute('aria-pressed', b.dataset.v === view); }
  for (const [id, k] of [['steer', 'steer'], ['flap', 'wing_flap']]) { const e = $(id), up = () => { to[k] = +e.value; $(id + '-o').textContent = e.value.replace('.', ',').replace('-', '−') + '°'; dirty(); }; e.addEventListener('input', up); up(); }
  canvas.addEventListener('pointerdown', () => { oc.autoRotate = false; if (V[view]?.[2] === 0) view = ''; marks(); });
  canvas.addEventListener('wheel', () => { oc.autoRotate = false; }, {passive: true});
  canvas.addEventListener('keydown', e => {
    const s = new THREE.Spherical().setFromVector3(cam.position.clone().sub(oc.target)), k = {ArrowLeft: [-.12, 0, 1], ArrowRight: [.12, 0, 1], ArrowUp: [0, -.08, 1], ArrowDown: [0, .08, 1], '+': [0, 0, .9], '=': [0, 0, .9], '-': [0, 0, 1.11]}[e.key]; if (!k) return;
    e.preventDefault(); oc.autoRotate = false; s.theta += k[0]; s.phi = Math.max(.02, Math.min(oc.maxPolarAngle, s.phi + k[1])); s.radius = Math.max(oc.minDistance, Math.min(oc.maxDistance, s.radius * k[2])); cam.position.setFromSpherical(s).add(oc.target); dirty(); });
  oc.addEventListener('change', dirty);

  function size() { const w = canvas.parentElement.clientWidth, h = canvas.parentElement.clientHeight; if (!w || !h) return; R.setSize(w, h, false); cam.aspect = w / h; cam.updateProjectionMatrix(); if (view) go(view, true); dirty(); }
  const watch = new ResizeObserver(size); watch.observe(canvas.parentElement);

  let last = 0;
  function frame(now) {
    const dt = Math.min(.05, (now - last) / 1000 || 0); last = now; let mv = false;
    for (const k in st) if (k !== 'wheel_roll') { const e = to[k] - st[k]; if (Math.abs(e) > 1e-4) { const v = /door|clip/.test(k) ? Math.sign(e) * Math.min(Math.abs(e), dt * Math.min(.75, .12 + 2.2 * Math.min(Math.abs(e), 1 - Math.abs(e) + .02))) : e * Math.min(1, dt * 12); st[k] += still ? e : v; mv = true; } }
    if (spin) { st.wheel_roll = (st.wheel_roll + dt * 4) % 1e4; mv = true; }
    for (const k in lt) { const e = lt[k] - lamp[k]; if (Math.abs(e) > .002) { lamp[k] += e * Math.min(1, dt * 10); dirtyT = 2; } else lamp[k] = lt[k]; }
    if (mv) { rig(); dirtyT = 2; }
    const li = Math.max(view === 'Салон' ? 1 : 0, st.front_clip, st.rear_clip, .8 * st.door_left, .8 * st.door_right); if (Math.abs(li - LIFT.value) > .003) { LIFT.value += (li - LIFT.value) * (still ? 1 : Math.min(1, dt * 4)); dirtyT = 2; }
    if (fly) { fly.t = Math.min(1, fly.t + dt / 1.5); const e = fly.t * fly.t * (3 - 2 * fly.t), s = new THREE.Spherical(THREE.MathUtils.lerp(fly.a.radius, fly.s.radius, e), THREE.MathUtils.lerp(fly.a.phi, fly.s.phi, e), fly.a.theta + fly.dt * e); oc.target.lerpVectors(fly.T0, fly.T1, e); cam.position.setFromSpherical(s).add(oc.target); cam.fov = THREE.MathUtils.lerp(fly.f0, fly.f1, e); cam.updateProjectionMatrix(); cam.lookAt(oc.target); if (fly.t === 1) { fly = null; oc.enabled = true; } dirtyT = 2; }
    else oc.update(dt);
    if (dirtyT > 0) { dirtyT--; mats.EMIT_Headlight.emissiveIntensity = lamp.head * 14; mats.EMIT_TailLight.emissiveIntensity = lamp.tail * 1.5; mats.EMIT_DisplayUI.emissiveIntensity = .5 + lamp.head; for (const g of glows) g.material.opacity = lamp.head * .9; R.render(scene, cam); }
    requestAnimationFrame(frame);
  }
  rig(); size(); go('Общий', true); marks(); $('load').hidden = true; requestAnimationFrame(frame);
  window.viewer = {go, set, st, to, cam, oc, R, scene, rig, dirty};
} catch (e) {
  console.error(e); say(/WebGL/i.test(e.message) ? 'Браузер не дал включить 3D-графику. Откройте страницу в другом браузере или включите аппаратное ускорение.' : 'Модель не загрузилась. Обновите страницу.');
}
