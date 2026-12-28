"""Bake vertex AO, sample the rig, dump welded submeshes. usage: export.py car.blend outdir"""
import bpy, sys, json, time, os
import numpy as np
from mathutils import Matrix
src,out=sys.argv[1:3]; os.makedirs(out,exist_ok=True); t0=time.time()
bpy.ops.wm.open_mainfile(filepath=src); S=bpy.context.scene; Z=bpy.data.collections["ZONDA"]; C=bpy.data.objects["CTRL_Car"]
print("Q open",round(time.time()-t0,1),flush=True)
def upd(): C.update_tag(); bpy.context.view_layer.update()
for o in Z.all_objects:
    pass
if C.animation_data: C.animation_data.action=None
CT=["door_left","door_right","front_clip","rear_clip","steer","wing_flap","wheel_roll"]
RG={"steer":(-15,15),"wing_flap":(-9,16),"wheel_roll":(0,.5)}; N=17
for k in C.keys():
    if isinstance(C[k],float): C[k]=0.
upd()
M=[o for o in Z.all_objects if o.type=="MESH"]
W=lambda: np.array([np.array(o.matrix_world) for o in M])
B=W(); Bi=np.linalg.inv(B); D={}
for c in CT:
    a,b=RG.get(c,(0,1)); q=[]
    for i in range(N): C[c]=float(a+(b-a)*i/(N-1)); upd(); q.append(W()@Bi)
    C[c]=0.; upd(); D[c]=np.array(q)                       # N, objects, 4, 4
assert np.abs(W()-B).max()<1e-6
key={}; grp=[]
for i in range(len(M)):
    k=tuple(np.round(D[c][:,i],4).tobytes() if np.abs(D[c][:,i]-np.eye(4)).max()>2e-5 else b"" for c in CT); grp.append(key.setdefault(k,len(key)))
G=[]
for k,g in key.items():
    i=grp.index(g); d={}
    for c,kk in zip(CT,k):
        if kk: d[c]=[[round(float(x),6) for x in list(Matrix(m.tolist()).to_translation())+list(Matrix(m.tolist()).to_quaternion())] for m in D[c][:,i]]
    G.append(d)
print("Q groups",len(G),[(sorted(d),sum(1 for x in grp if x==j)) for j,d in enumerate(G)],flush=True)
# --- ambient occlusion baked to vertices, glass does not occlude
def glassy(o): return any(s.material and s.material.name in("Glass_Screen","Lamp_Cover","EMIT_Headlight") for s in o.material_slots)
for o in S.objects: o.select_set(False)
for o in list(S.objects):
    if o.type=="MESH" and o not in M or glassy(o) if o.type=="MESH" else False: o.hide_render=True
S.render.engine="CYCLES"; S.cycles.samples=24; S.cycles.device="CPU"; S.world=bpy.data.worlds.new("ao"); S.world.light_settings.distance=.9
pl=bpy.data.meshes.new("fl"); fo=bpy.data.objects.new("fl",pl); S.collection.objects.link(fo); n=96; xs=np.linspace(-1.9,1.9,n+1); ys=np.linspace(-1.9,4.6,2*n+1)
pl.from_pydata([(x,y,-.001) for y in ys for x in xs],[],[(j*(n+1)+i,j*(n+1)+i+1,(j+1)*(n+1)+i+1,(j+1)*(n+1)+i) for j in range(2*n) for i in range(n)]); pl.materials.append(bpy.data.materials["Plastic_Black"])
T=[o for o in M if not o.hide_render]; V=[];F=[];cnt=[];n0=0
for o in T:                                               # one joined mesh: one scene build, one bake
    me=o.data; nv=len(me.vertices); c=np.empty(nv*3,"f"); me.vertices.foreach_get("co",c); m=np.array(o.matrix_world); V.append(c.reshape(-1,3)@m[:3,:3].T+m[:3,3])
    me.calc_loop_triangles(); t_=np.empty(len(me.loop_triangles)*3,"i"); me.loop_triangles.foreach_get("vertices",t_); t_=t_.reshape(-1,3)
    F.append((t_[:,::-1] if np.linalg.det(m[:3,:3])<0 else t_)+n0); cnt.append(nv); n0+=nv; o.hide_render=True
V=np.concatenate(V).astype("f"); F=np.concatenate(F).astype("i"); jm=bpy.data.meshes.new("join"); jm.vertices.add(len(V)); jm.vertices.foreach_set("co",V.ravel()); jm.loops.add(F.size); jm.loops.foreach_set("vertex_index",F.ravel())
jm.polygons.add(len(F)); jm.polygons.foreach_set("loop_start",np.arange(0,F.size,3)); jm.update(calc_edges=True); jm.materials.append(bpy.data.materials["Plastic_Black"]); jm.polygons.foreach_set("use_smooth",np.ones(len(F),bool)); jo=bpy.data.objects.new("join",jm); S.collection.objects.link(jo)
t=time.time()
for o in (jo,fo):
    a_=o.data.color_attributes.new("AO","FLOAT_COLOR","POINT"); o.data.color_attributes.active_color=a_
    for x in S.objects: x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.bake(type="AO",target="VERTEX_COLORS"); print("Q ao",o.name,round(time.time()-t,1),flush=True)
AO=np.empty(len(V)*4,"f"); jm.color_attributes["AO"].data.foreach_get("color",AO); AO=np.split(AO[::4],np.cumsum(cnt)[:-1]); AO={o.name:x for o,x in zip(T,AO)}
q=np.empty(len(pl.vertices)*4,"f"); pl.color_attributes["AO"].data.foreach_get("color",q); q[::4].reshape(2*n+1,n+1).tofile(out+"/floor.f32"); print("Q floor",n+1,2*n+1,q[::4].min(),q[::4].max())
# --- meshes
subs=[]; blob=open(out+"/raw.bin","wb"); pos=0; dg=bpy.context.evaluated_depsgraph_get()
def att(me,n,dim,cnt):
    a=me.attributes.get(n)
    if not a: return None
    q=np.empty(cnt*dim,"f"); a.data.foreach_get("vector" if dim>1 else "value",q); return q.reshape(cnt,dim)
for i,o in enumerate(M):
    me=o.data if not o.modifiers else o.evaluated_get(dg).data
    me.calc_loop_triangles(); nl,nv,nt=len(me.loops),len(me.vertices),len(me.loop_triangles)
    if not nt: continue
    g=lambda c,p,k,ty="f": (lambda a:(c.foreach_get(p,a),a.reshape(-1,k))[1])(np.empty(k*len(c),ty))
    co=g(me.vertices,"co",3); vi=g(me.loops,"vertex_index",1,"i")[:,0]; nr=g(me.corner_normals,"vector",3); tl=g(me.loop_triangles,"loops",3,"i"); tp=g(me.loop_triangles,"polygon_index",1,"i")[:,0]; tm=g(me.loop_triangles,"material_index",1,"i")[:,0]
    m=B[i]; co=co@m[:3,:3].T+m[:3,3]; nr=nr@np.linalg.inv(m[:3,:3]); nr/=np.maximum(np.linalg.norm(nr,axis=1,keepdims=True),1e-9)
    if np.linalg.det(m[:3,:3])<0: tl=tl[:,::-1]
    uv=att(me,"CarbonUV",2,nl); st=att(me,"Stripe",3,nv); pt=att(me,"Paint",1,len(me.polygons)); fr=att(me,"Frit",1,nv); lp=att(me,"Lamp",3,nv)
    ao=np.ones(nv,"f")
    if o.name in AO and len(AO[o.name])==nv: ao=AO[o.name]
    for mi in np.unique(tm):
        s=tm==mi; L=tl[s].ravel(); mat=o.material_slots[mi].material.name if o.material_slots else "none"; v=vi[L]
        ex=np.zeros(len(L),"f")
        if pt is not None: ex=np.repeat(pt[tp[s],0],3)
        elif fr is not None: ex=fr[v,0]
        a=np.zeros((len(L),13),"f"); a[:,:3]=co[v]; a[:,3:6]=nr[L]; a[:,6]=ao[v]; a[:,7]=ex
        if uv is not None: a[:,8:10]=uv[L]
        if st is not None: a[:,10:13]=np.clip(st[v],-.4,.4)
        elif lp is not None: a[:,10:13]=lp[v]
        k=np.concatenate([v[:,None].astype("i8"),np.round(a[:,3:6]*200).astype("i8"),np.round(a[:,7:10]*1e4).astype("i8")],1)
        k=np.ascontiguousarray(k).view([("",k.dtype)]*k.shape[1])[:,0]; _,fi,inv=np.unique(k,return_index=True,return_inverse=True)
        a=a[fi].astype("f"); ix=inv.reshape(-1).astype("u4"); blob.write(a.tobytes()); blob.write(ix.tobytes())
        subs.append(dict(o=o.name,g=grp[i],m=mat,v=len(a),i=len(ix),uv=uv is not None,st=st is not None or lp is not None,at=pos)); pos+=a.nbytes+ix.nbytes
blob.close(); json.dump(dict(groups=G,ctl={c:RG.get(c,(0,1)) for c in CT},N=N,subs=subs),open(out+"/raw.json","w"))
print("Q done",len(subs),"tris",sum(s["i"] for s in subs)//3,"verts",sum(s["v"] for s in subs),pos>>20,"MB",round(time.time()-t0,1))
