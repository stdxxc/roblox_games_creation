"""A short drive on a race track, added to the open file as its own scene ZONDA_DRIVE (frames 701-904, 24 fps, 8.5 s).
The film in the first scene (frames 1-600) is not changed: every value of the car is held at what it was up to frame 600.
Running it again rebuilds the drive scene. Needs only the file with the rigged car, no other scripts."""
import math, time
import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector
T_ = time.time(); OB = bpy.data.objects; FILM = next(s for s in bpy.data.scenes if s.name != "ZONDA_DRIVE")
F0, F1, FPS, HOLD, WB = 701, 904, 24, 600, 2.785
SHOTS = [("D1_Front", 701, 760), ("D2_Wheel", 761, 804), ("D3_Pass", 805, 850), ("D4_Chase", 851, 904)]
rnd = np.random.default_rng(7); ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))

# ---------------------------------------------------------------- start clean, keep the user's scene as it is
old = bpy.data.scenes.get("ZONDA_DRIVE")
if old:
    for w in bpy.context.window_manager.windows:
        if w.scene == old: w.scene = FILM
    bpy.data.scenes.remove(old)
for c in [c for c in bpy.data.collections if c.name.startswith("DRIVE")]:
    for o in list(c.objects): bpy.data.objects.remove(o)
    bpy.data.collections.remove(c)
for lib in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras, bpy.data.worlds, bpy.data.actions):
    for x in [x for x in lib if x.name.startswith("DRV_")]: lib.remove(x)
SC = bpy.data.scenes.new("ZONDA_DRIVE"); SC.collection.children.link(bpy.data.collections["ZONDA"])
coll = lambda n, p: (lambda c: (p.children.link(c), c)[1])(bpy.data.collections.new(n))
TOP = coll("DRIVE_TRACK", SC.collection); C_ROAD, C_GRASS, C_TREES = [coll("DRIVE_" + n, TOP) for n in ("Road", "Grass", "Trees")]; C_CAM = coll("DRIVE_CAMERAS", SC.collection)


def fcurves(idb): return [f for l in idb.animation_data.action.layers for s in l.strips for b in s.channelbags for f in b.fcurves]


def bake(idb, path, fr, val, rest=None):
    """One key per frame, straight lines in between, so the car and the cameras stay in step inside the blur of a frame."""
    if idb.animation_data and idb.animation_data.action:
        for f in fcurves(idb):
            if f.data_path == path:
                for i in range(len(f.keyframe_points) - 1, -1, -1):
                    if f.keyframe_points[i].co.x >= HOLD + .5: f.keyframe_points.remove(f.keyframe_points[i], fast=True)
                f.update()
    prop = path.startswith('["'); val = np.asarray(val, float); vec = val.ndim > 1
    put = lambda v: idb.__setitem__(path[2:-2], float(v)) if prop else setattr(idb, path, tuple(v) if vec else float(v))
    had = {f.array_index: f.evaluate(HOLD) for f in fcurves(idb) if f.data_path == path} if idb.animation_data and idb.animation_data.action else {}
    if rest is not None:
        put([had.get(i, r) for i, r in enumerate(rest)] if vec else had.get(0, rest)); idb.keyframe_insert(path, frame=HOLD)
    put(val[0]); idb.keyframe_insert(path, frame=int(fr[0]))
    for f in fcurves(idb):
        if f.data_path != path: continue
        y = val[:, f.array_index] if vec else val; n = len(f.keyframe_points); f.keyframe_points.add(len(fr) - 1); k0 = n
        for i in range(1, len(fr)): f.keyframe_points[k0 + i - 1].co = (float(fr[i]), float(y[i]))
        f.update()
        for k in f.keyframe_points:
            if k.co.x > HOLD + .5: k.interpolation = "LINEAR"
            elif abs(k.co.x - HOLD) < .01: k.interpolation = "CONSTANT"


# ---------------------------------------------------------------- the line: straight, left bend, right bend. Distance s is measured at the rear axle
S = np.arange(-240, 560.1, 1.0)
kap = np.interp(S, [-240, 128, 160, 214, 246, 282, 340, 372, 560], [0, 0, 1 / 135, 1 / 135, 0, -1 / 170, -1 / 170, 0, 0])
kap = np.convolve(np.pad(kap, 12, mode="edge"), np.hanning(27)[1:-1] / np.hanning(27).sum(), "valid"); yaw = np.concatenate([[0], np.cumsum((kap[1:] + kap[:-1]) / 2)])
fx, fy = np.sin(yaw), -np.cos(yaw); px = np.concatenate([[0], np.cumsum((fx[1:] + fx[:-1]) / 2)]); py = np.concatenate([[0], np.cumsum((fy[1:] + fy[:-1]) / 2)])
i0 = int(np.argmin(abs(S))); yaw -= yaw[i0]; px -= px[i0]; py -= py[i0] - WB
at = lambda s: (np.interp(s, S, px), np.interp(s, S, py), np.interp(s, S, yaw), np.interp(s, S, kap))


def side(s, d, z=0.):
    """Point d metres to the left of the line."""
    x, y, a, _ = at(s); return np.stack([x + d * np.cos(a), y + d * np.sin(a), np.zeros_like(x) + z], -1)


FR = np.arange(F0 - 3, F1 + 4); v = 33 + 9 * ss(846, 904, FR); dist = np.concatenate([[0], np.cumsum((v[1:] + v[:-1]) / 2 / FPS)]) - 3 * 33 / FPS

# ---------------------------------------------------------------- the car: path, lean, vibration; the wheels stay on the ground
x, y, a, k = at(dist); ROOT, CTRL = OB["ZONDA_ROOT"], OB["CTRL_Car"]
g_lat = v ** 2 * k / 9.81; g_lon = np.gradient(v) * FPS / 9.81; t = FR / FPS
wob = lambda *q: sum(A * np.sin(2 * math.pi * f * t + p) for A, f, p in q)
roll = np.radians(.38) * g_lat + np.radians(.035) * wob((1, 2.3, .4), (.7, 4.1, 2)); pitch = np.radians(.16) * -g_lon + np.radians(.045) * wob((1, 3.1, 1), (.6, 5.3, 0)); heave = .0011 * wob((1, 3.7, 0), (.7, 6.1, 1.3))
c = Vector((0, 1.45, .10)); loc, rot, hub = [], [], {n: [] for n in ("Steer_FL", "Steer_FR", "Hub_RL", "Hub_RR")}; prev = None
RESTM = {n: Matrix(np.array(ROOT.matrix_world.inverted() @ OB[n].matrix_world)) for n in hub}
axle = {n: (Vector((.80 if n[-1] == "L" else -.80, 0 if n[0] == "S" else WB, .34))) for n in hub}
for i in range(len(FR)):
    G = Matrix.Translation((x[i], y[i], 0)) @ Matrix.Rotation(a[i], 4, "Z") @ Matrix.Translation((0, -WB, 0))
    B = Matrix.Translation(c + Vector((0, 0, heave[i]))) @ Euler((pitch[i], -roll[i] * -1, 0)).to_matrix().to_4x4() @ Matrix.Translation(-c)
    W = G @ B; loc.append(W.translation[:]); e = W.to_euler("XYZ", Euler(prev)) if prev else W.to_euler("XYZ"); prev = e[:]; rot.append(e[:])
    Bi = B.inverted()
    for n in hub: hub[n].append((0, 0, (Bi @ axle[n]).z - axle[n].z))                                      # cancels the lean at each wheel
bake(ROOT, "location", FR, loc, (0, 0, 0)); bake(ROOT, "rotation_euler", FR, rot, (0, 0, 0))
for n, q in hub.items(): bake(OB[n], "delta_location", FR, q, (0, 0, 0))
steer = np.degrees(np.arctan(WB * k)) + .12 * wob((1, 1.7, 0), (.5, 3.1, 1))
for p, q in (("steer", steer), ("wheel_roll", dist + 20), ("headlights", np.ones(len(FR))), ("taillights", np.ones(len(FR))), ("display", np.ones(len(FR))),
             ("door_left", 0 * t), ("door_right", 0 * t), ("front_clip", 0 * t), ("rear_clip", 0 * t), ("wing_flap", 0 * t), ("brake_lights", 0 * t)): bake(CTRL, '["%s"]' % p, FR, q, CTRL[p])
SPIN = [o for o in bpy.data.collections["ZONDA"].all_objects if o.type == "MESH" and any(p.name.startswith("Spin_") for p in iter(lambda q=[o]: (q.__setitem__(0, q[0].parent), q[0])[1], None))]
for o in SPIN: o.cycles.use_motion_blur, o.cycles.motion_steps = True, 4                                  # 1.4 m of road per frame turns a wheel by 240 degrees


# ---------------------------------------------------------------- shaders
class Mat:
    def __init__(s, name, rough=.8, spec=.3):
        s.m = bpy.data.materials.new("DRV_" + name); s.m.use_nodes = True; s.N, s.K = s.m.node_tree.nodes, s.m.node_tree.links; s.b = s.N["Principled BSDF"]; s.b.inputs["Roughness"].default_value = rough; s.b.inputs["Specular IOR Level"].default_value = spec
        s.geo = s.N.new("ShaderNodeNewGeometry").outputs["Position"]; uv = s.N.new("ShaderNodeSeparateXYZ"); s.K.new(s.N.new("ShaderNodeUVMap").outputs[0], uv.inputs[0]); s.d, s.s = uv.outputs[0], uv.outputs[1]

    def put(s, q, v):
        if isinstance(v, bpy.types.NodeSocket): s.K.new(v, q)
        else: q.default_value = v

    def math(s, op, a, b=0., c=0.):
        n = s.N.new("ShaderNodeMath"); n.operation = op
        for q, v in zip(n.inputs, (a, b, c)): s.put(q, v)
        return n.outputs[0]

    def noise(s, scale, detail=3, vec=None, stretch=None, rough=.55):
        n = s.N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value, n.inputs["Detail"].default_value, n.inputs["Roughness"].default_value = scale, detail, rough; src = vec or s.geo
        if stretch: m = s.N.new("ShaderNodeVectorMath"); m.operation = "MULTIPLY"; s.K.new(src, m.inputs[0]); m.inputs[1].default_value = stretch; src = m.outputs[0]
        s.K.new(src, n.inputs["Vector"]); return n.outputs[0]

    def step(s, v, lo, hi, a=0., b=1.):
        n = s.N.new("ShaderNodeMapRange"); n.interpolation_type = "SMOOTHSTEP"
        for i, q in enumerate((v, lo, hi, a, b)): s.put(n.inputs[i], q)
        return n.outputs[0]

    def mix(s, f, a, b):
        n = s.N.new("ShaderNodeMix"); n.data_type = "RGBA"; s.put(n.inputs[0], f)
        for q, v in zip((n.inputs[6], n.inputs[7]), (a, b)): s.put(q, v if isinstance(v, bpy.types.NodeSocket) else (*v, 1))
        return n.outputs[2]

    def color(s, v): s.put(s.b.inputs["Base Color"], v if isinstance(v, bpy.types.NodeSocket) else (*v, 1)); return s

    def bump(s, h, dist, strength=1.):
        n = s.N.new("ShaderNodeBump"); n.inputs["Distance"].default_value, n.inputs["Strength"].default_value = dist, strength; s.K.new(h, n.inputs["Height"]); s.K.new(n.outputs[0], s.b.inputs["Normal"]); return s

    def uvvec(s): return next(n for n in s.N if n.type == "UVMAP").outputs[0]


M = Mat("Asphalt", .72, .35); uv = M.uvvec(); grain = M.noise(210, 2); big = M.noise(.35, 4); patch = M.noise(1, 4, uv, (1.6, .09, 1)); ad = M.math("ABSOLUTE", M.d)
base = M.mix(M.step(big, .3, .7), (.052, .052, .054), (.078, .077, .076)); base = M.mix(M.step(grain, .52, .68, 0, .55), base, (.17, .168, .16))
lane = M.math("ABSOLUTE", M.math("SUBTRACT", ad, .80)); rub = M.math("MULTIPLY", M.step(lane, .10, .55, 1, 0), M.step(patch, .30, .72, .15, .85)); base = M.mix(rub, base, (.020, .020, .021))
line = M.math("MULTIPLY", M.step(ad, 5.62, 5.64), M.step(ad, 5.78, 5.80, 1, 0)); worn = M.step(M.noise(9, 4), .30, .46, .35, 1); base = M.mix(M.math("MULTIPLY", line, worn), base, (.72, .72, .70))
M.color(base); M.bump(grain, .0035, .55); M.K.new(M.math("SUBTRACT", .78, M.math("MULTIPLY", rub, .22)), M.b.inputs["Roughness"]); ASPH = M.m
M = Mat("Kerb", .5, .4); red = M.math("GREATER_THAN", M.math("FRACT", M.math("MULTIPLY", M.s, .5)), .5); dirt = M.step(M.noise(3.2, 5), .42, .75, 0, .6); M.color(M.mix(dirt, M.mix(red, (.74, .73, .71), (.52, .022, .018)), (.10, .095, .09))); M.bump(M.noise(60, 2), .002, .4); KERB = M.m
M = Mat("Grass", .95, .1); q = M.mix(M.step(M.noise(.22, 5), .35, .65), (.052, .082, .018), (.115, .125, .038)); q = M.mix(M.step(M.noise(14, 4), .4, .7, 0, .6), q, (.030, .048, .012)); e_ = M.step(M.math("ABSOLUTE", M.d), 6.9, 7.7, .75, 0)
M.color(M.mix(e_, q, (.13, .10, .062))); M.bump(M.noise(34, 4), .05, .8); GRASS = M.m
M = Mat("Hills", .95, .05); q = M.mix(M.step(M.noise(.045, 6), .38, .62), (.030, .052, .016), (.085, .095, .032)); q = M.mix(M.step(M.noise(.30, 5), .42, .62, 0, .8), q, (.018, .032, .011)); M.color(q); M.bump(M.noise(.35, 6), 2.2, .9)
cd = M.N.new("ShaderNodeCameraData"); em = M.N.new("ShaderNodeEmission"); em.inputs[0].default_value = (.52, .62, .74, 1); em.inputs[1].default_value = .75; mx = M.N.new("ShaderNodeMixShader"); M.K.new(M.step(cd.outputs["View Distance"], 60, 900, 0, .62), mx.inputs[0]); M.K.new(M.b.outputs[0], mx.inputs[1]); M.K.new(em.outputs[0], mx.inputs[2]); M.K.new(mx.outputs[0], next(n for n in M.N if n.type == "OUTPUT_MATERIAL").inputs[0]); HILL = M.m
M = Mat("Rail", .42, .5); M.b.inputs["Metallic"].default_value = 1; M.color(M.mix(M.step(M.noise(2.5, 4), .35, .7), (.60, .61, .62), (.40, .40, .40))); RAIL = M.m
M = Mat("Post", .6, .4); M.color((.20, .20, .20)); POST = M.m
M = Mat("Bark", .95, .1); M.color((.075, .055, .038)); BARK = M.m


def leafy(name, c1, c2):
    M = Mat(name, .6, .25); oi = M.N.new("ShaderNodeObjectInfo").outputs["Random"]; q = M.mix(M.step(M.noise(1.1, 3), .3, .7), c1, c2); q = M.mix(M.math("MULTIPLY", oi, .5), q, tuple(v * .55 for v in c1)); M.color(q)
    tr = M.N.new("ShaderNodeBsdfTranslucent"); M.K.new(q, tr.inputs[0]); mx = M.N.new("ShaderNodeMixShader"); mx.inputs[0].default_value = .45; M.K.new(M.b.outputs[0], mx.inputs[1]); M.K.new(tr.outputs[0], mx.inputs[2]); M.K.new(mx.outputs[0], next(n for n in M.N if n.type == "OUTPUT_MATERIAL").inputs[0]); return M.m


BLADE, LEAF, NEEDLE = leafy("Blades", (.085, .135, .026), (.19, .19, .065)), leafy("Leaves", (.085, .145, .026), (.155, .180, .040)), leafy("Needles", (.022, .050, .018), (.040, .070, .024))


# ---------------------------------------------------------------- geometry
def mesh(name, V, F, mats, cl=None, uv=None, fm=None, smooth=False):
    F = np.asarray(F, np.int32); n, m = F.shape; me = bpy.data.meshes.new("DRV_" + name); me.vertices.add(len(V)); me.vertices.foreach_set("co", np.asarray(V, np.float32).ravel()); me.loops.add(n * m); me.loops.foreach_set("vertex_index", F.ravel())
    me.polygons.add(n); me.polygons.foreach_set("loop_start", np.arange(0, n * m, m, dtype=np.int32))
    for q in mats: me.materials.append(q)
    if fm is not None: me.polygons.foreach_set("material_index", np.asarray(fm, np.int32))
    if uv is not None: me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.asarray(uv, np.float32)[F.ravel()].ravel())
    me.polygons.foreach_set("use_smooth", np.full(n, smooth)); me.update(calc_edges=True); me.validate()
    if cl is None: return me
    o = bpy.data.objects.new("Drive_" + name, me); cl.objects.link(o); return o


def ribbon(name, prof, s, mats, cl, fm=None, close=False, smooth=False):
    """Sweeps a (left offset, height) profile along the line; UV = offset and distance in metres."""
    P = np.array(prof, float); m, n = len(P), len(s); V = np.stack([side(s, d, z) for d, z in P], 1).reshape(-1, 3); uv = np.stack([np.tile(P[:, 0], n), np.repeat(s, m)], 1); w = m if close else m - 1
    i, j = np.meshgrid(np.arange(n - 1), np.arange(w), indexing="ij"); i, j = i.ravel(), j.ravel(); j2 = (j + 1) % m; F = np.stack([i * m + j, (i + 1) * m + j, (i + 1) * m + j2, i * m + j2], 1)
    return mesh(name, V, F, mats, cl, uv, None if fm is None else np.array(fm)[j], smooth)


ribbon("Ground", [(-46, -.05), (-20, -.03), (-7.2, -.012), (-6, 0), (0, .0), (6, 0), (7.2, -.012), (20, -.03), (46, -.05)], S, [GRASS, ASPH], C_ROAD, [0, 0, 0, 1, 1, 0, 0, 0])
sk = S[(S >= 104) & (S <= 392)]
for q, L in ((1, "L"), (-1, "R")):
    pr = [(q * d, z) for d, z in ((5.98, -.02), (6.02, .012), (6.30, .030), (6.90, .042), (6.98, .036), (7.02, -.03))]; ribbon("Kerb_" + L, pr if q < 0 else pr[::-1], np.arange(104, 392.1, .5), [KERB], C_ROAD)
    w = [(.00, .74), (.055, .71), (.055, .66), (.0, .615), (.0, .575), (.055, .53), (.055, .48), (.00, .45), (-.006, .45), (.049, .48), (.049, .53), (-.006, .575), (-.006, .615), (.049, .66), (.049, .71), (-.006, .74)]
    ribbon("Rail_" + L, [(q * (15 - d), z) for d, z in w][:: q], S, [RAIL], C_ROAD, close=True, smooth=False)
    s = np.arange(S[0] + 1, S[-1], 3.); V, F = [], []
    b = np.array([(x_, y_, z_) for z_ in (-.1, .72) for x_, y_ in ((-.05, -.04), (.05, -.04), (.05, .04), (-.05, .04))]); f = np.array([(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)])
    P = side(s, q * 15.09); A = at(s)[2]
    for i in range(len(s)): r = np.array([[math.cos(A[i]), -math.sin(A[i]), 0], [math.sin(A[i]), math.cos(A[i]), 0], [0, 0, 1]]); F.append(f + 8 * i); V.append(b @ r.T + P[i])
    mesh("Posts_" + L, np.concatenate(V), np.concatenate(F), [POST], C_ROAD)

# far country: flat by the track, hills behind it
n = 170; X, Y = np.meshgrid(np.linspace(-900, 900, n) + float(np.interp(150, S, px)), np.linspace(-900, 900, n) + float(np.interp(150, S, py))); L_ = np.stack([px, py], 1)[::4]
dm = np.sqrt(((np.stack([X.ravel(), Y.ravel()], 1)[:, None] - L_[None]) ** 2).sum(-1)).min(1).reshape(n, n)
hz = sum(A * np.sin(X * f1_ + p1) * np.cos(Y * f2_ + p2) for A, f1_, p1, f2_, p2 in ((1, .0061, .4, .0052, 1), (.55, .013, 2, .0117, .3), (.28, .029, 1, .026, 2), (.12, .061, 0, .055, 1)))
Z = -.35 + ss(55, 420, dm) * (34 + 24 * hz); i, j = np.meshgrid(np.arange(n - 1), np.arange(n - 1), indexing="ij"); i, j = i.ravel(), j.ravel()
mesh("Hills", np.stack([X, Y, Z], -1).reshape(-1, 3), np.stack([i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j], 1), [HILL], C_ROAD, smooth=True)


def cards(P, size, up=.0):
    """Small randomly turned leaves around the points P."""
    m = len(P); u = rnd.normal(size=(m, 3)); u /= np.linalg.norm(u, axis=1)[:, None]; w = np.cross(u, rnd.normal(size=(m, 3))); w /= np.linalg.norm(w, axis=1)[:, None]; h = size * rnd.uniform(.6, 1.2, (m, 1)); u[:, 2] -= up
    return np.stack([P - u * h, P + w * h * .45, P + u * h, P - w * h * .45], 1).reshape(-1, 3)


def tube(p, q, r0, r1, m=7):
    a_ = np.arange(m) * 2 * math.pi / m; d = (q - p) / np.linalg.norm(q - p); e1 = np.cross(d, (0.3, 1, .1)); e1 /= np.linalg.norm(e1); e2 = np.cross(d, e1); R = np.outer(np.cos(a_), e1) + np.outer(np.sin(a_), e2)
    return np.concatenate([p + R * r0, q + R * r1]), np.array([(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)])


def tree(name, conifer):
    H = rnd.uniform(9, 12) * (1.15 if conifer else 1); V, F, n0 = [], [], 0
    def add(v_, f_):
        nonlocal n0
        V.append(v_); F.append(f_ + n0); n0 += len(v_)
    if conifer:
        add(*tube(np.zeros(3), np.array((0, 0, H)), .17, .02)); m = 4200; h = 1 - np.sqrt(rnd.uniform(0, 1, m)); lay = np.round(h * 17) / 17; an = rnd.uniform(0, 2 * math.pi, m); R = (1 - lay) * H * .20 * rnd.uniform(.25, 1, m) * (1 + .18 * np.sin(an * 5 + lay * 40))
        P = np.stack([R * np.cos(an), R * np.sin(an), .9 + lay * (H - .9) - R * .38 + rnd.normal(0, .05, m)], 1); L = cards(P, .20, .35); mt = NEEDLE
    else:
        add(*tube(np.zeros(3), np.array((.1, 0, H * .42)), .20, .13)); C = [np.array((0, 0, H * .72, H * .24))]
        for _ in range(11): a1, r1 = rnd.uniform(0, 6.28), rnd.uniform(.12, .27) * H; C.append(np.array((r1 * math.cos(a1), r1 * math.sin(a1), H * rnd.uniform(.46, .84), H * rnd.uniform(.10, .16))))
        for q in C[1:]: add(*tube(np.array((.1, 0, H * .40)), q[:3], .09, .02, 5))
        C = np.array(C); idx = rnd.choice(len(C), 4600, p=C[:, 3] ** 2 / (C[:, 3] ** 2).sum()); u = rnd.normal(size=(4600, 3)); u /= np.linalg.norm(u, axis=1)[:, None]; P = C[idx, :3] + u * C[idx, 3:4] * rnd.uniform(.72, 1.05, (4600, 1)) * (1, 1, .82); L = cards(P, .24); mt = LEAF
    nt = sum(map(len, F)); add(L, np.arange(len(L)).reshape(-1, 4)); F_ = np.concatenate(F); return mesh(name, np.concatenate(V), F_, [BARK, mt], fm=np.r_[np.zeros(nt), np.ones(len(F_) - nt)])


TREES = [tree("Tree_%d" % i, i > 2) for i in range(5)]


def plant(me, pos, scale, name, cl):
    o = bpy.data.objects.new(name, me); o.location = pos; o.rotation_euler = (0, 0, rnd.uniform(0, 6.28)); o.scale = (scale,) * 3; cl.objects.link(o); return o


nt = 0
for q in (1, -1):
    for i in range(330):
        s = rnd.uniform(S[0], S[-1]); far = rnd.uniform() < .55; d = (rnd.uniform(24, 34) if not far else rnd.uniform(34, 95)) + (15 if q > 0 else 0); p = side(np.array(s), q * d); dd = np.sqrt(((L_ - p[:2]) ** 2).sum(1)).min()
        if dd < 21: continue
        z = -.45 + float(ss(55, 420, dd)) * 34; plant(TREES[rnd.choice(5, p=[.24, .24, .22, .15, .15])], (p[0], p[1], z), rnd.uniform(.75, 1.3), "Drive_Tree_%03d" % nt, C_TREES); nt += 1

# grass blades beside the road, 2 x 2 m tufts of real blades
def turf(name):
    m = 1500; b = np.stack([rnd.uniform(-1.05, 1.05, m), rnd.uniform(-1.05, 1.05, m), np.zeros(m)], 1); h = rnd.uniform(.035, .11, (m, 1)) * (1 + .5 * np.sin(b[:, :1] * 4) * np.cos(b[:, 1:2] * 5)); an = rnd.uniform(0, 6.28, m); w = np.stack([np.cos(an), np.sin(an), 0 * an], 1) * .0028; l = np.stack([-np.sin(an), np.cos(an), 0 * an], 1) * h * rnd.uniform(.1, .8, (m, 1)); up = np.array((0, 0, 1.))
    V = np.stack([b - w, b + w, b + w * .7 + l * .4 + up * h * .6, b - w * .7 + l * .4 + up * h * .6, b + w * .15 + l + up * h, b - w * .15 + l + up * h], 1).reshape(-1, 3); i = np.arange(m)[:, None] * 6; F = np.concatenate([i + (0, 1, 2, 3), i + (3, 2, 4, 5)]); return mesh(name, V, F, [BLADE])


TURF = [turf("Turf_%d" % i) for i in range(4)]; CAM3 = side(np.array(177.), 12.6, .62); ng = 0
for q in (1, -1):
    for s in np.arange(-30, 400, 2.):
        for d in np.arange(8.1, 14.6, 2.):
            p = side(np.array(s), q * d, -.02); near = np.hypot(*(p[:2] - CAM3[:2]))
            if d > 10.5 and near > 45: continue
            if near < .9: continue
            o = plant(TURF[ng % 4], p, 1., "Drive_Turf_%04d" % ng, C_GRASS); o.rotation_euler[2] = float(at(s)[2]) + math.pi / 2 * int(rnd.integers(4)); ng += 1
C_GRASS.hide_viewport = True                                                                                # only for the render: keeps playback in the window smooth

# ---------------------------------------------------------------- light: low afternoon sun from the front left, clear sky with thin clouds
AZ, EL = math.radians(-38), math.radians(33); sd = Vector((math.cos(AZ) * math.cos(EL), math.sin(AZ) * math.cos(EL), math.sin(EL))); l = bpy.data.lights.new("DRV_Sun", "SUN"); l.energy, l.angle, l.color = 6.5, math.radians(.8), (1, .90, .76)
o = bpy.data.objects.new("Drive_Sun", l); TOP.objects.link(o); o.rotation_euler = sd.to_track_quat("Z", "Y").to_euler(); o.location = (0, 0, 30)
W = bpy.data.worlds.new("DRV_Sky"); SC.world = W; W.use_nodes = True; N, K = W.node_tree.nodes, W.node_tree.links; bg = N["Background"]; sky = N.new("ShaderNodeTexSky"); sky.sky_type = "MULTIPLE_SCATTERING" if "MULTIPLE_SCATTERING" in sky.bl_rna.properties["sky_type"].enum_items else sky.sky_type
sky.sun_disc = False; sky.sun_elevation = EL; sky.sun_rotation = math.pi / 2 - AZ; tc = N.new("ShaderNodeTexCoord"); sx = N.new("ShaderNodeSeparateXYZ"); K.new(tc.outputs["Generated"], sx.inputs[0])


def mt(op, a_, b_):
    m = N.new("ShaderNodeMath"); m.operation = op
    for q, v_ in zip(m.inputs, (a_, b_)): K.new(v_, q) if isinstance(v_, bpy.types.NodeSocket) else setattr(q, "default_value", v_)
    return m.outputs[0]


zz = mt("ADD", mt("MAXIMUM", sx.outputs[2], 0.), .12); cb = N.new("ShaderNodeCombineXYZ"); K.new(mt("DIVIDE", sx.outputs[0], zz), cb.inputs[0]); K.new(mt("DIVIDE", sx.outputs[1], zz), cb.inputs[1]); ns = N.new("ShaderNodeTexNoise"); ns.inputs["Scale"].default_value, ns.inputs["Detail"].default_value, ns.inputs["Roughness"].default_value, ns.inputs["Distortion"].default_value = .85, 9, .58, .4; K.new(cb.outputs[0], ns.inputs["Vector"])
mr = N.new("ShaderNodeMapRange"); mr.interpolation_type = "SMOOTHSTEP"; mr.inputs[1].default_value, mr.inputs[2].default_value, mr.inputs[4].default_value = .50, .74, .75; K.new(ns.outputs[0], mr.inputs[0]); fade = N.new("ShaderNodeMapRange"); fade.inputs[1].default_value, fade.inputs[2].default_value = .02, .16; K.new(sx.outputs[2], fade.inputs[0])
mx = N.new("ShaderNodeMix"); mx.data_type = "RGBA"; K.new(mt("MULTIPLY", mr.outputs[0], fade.outputs[0]), mx.inputs[0]); K.new(sky.outputs[0], mx.inputs[6]); mx.inputs[7].default_value = (8.2, 7.9, 7.5, 1); K.new(mx.outputs[2], bg.inputs[0]); bg.inputs[1].default_value = .125

# ---------------------------------------------------------------- cameras, one key per frame
car = lambda i: Matrix.Translation((x[i], y[i], 0)) @ Matrix.Rotation(a[i], 4, "Z") @ Matrix.Translation((0, -WB, 0)); idx = {int(f): i for i, f in enumerate(FR)}; TRK = {}


def camera(name, f0, f1, lens, stop, pos, aim, foc, shake):
    fr = np.arange(f0 - 2, f1 + 3); L, Q = [], []; q0 = None
    for f in fr:
        u = float(ss(0, 1, (f - f0) / (f1 - f0)) * .7 + .3 * np.clip((f - f0) / (f1 - f0), -.05, 1.05)); i = idx[int(f)]; p, m = pos(u, i), aim(u, i); T = f / FPS
        p = p + Vector([shake * (math.sin(T * 9.1 + j * 2) + .6 * math.sin(T * 17.3 + j)) for j in range(3)]); q = (m - p).to_track_quat("-Z", "Y")
        if q0 and q.dot(q0) < 0: q.negate()
        q0 = q; L.append(p[:]); Q.append(q[:])
    cd = bpy.data.cameras.new("DRV_" + name); cd.lens, cd.sensor_width, cd.clip_start, cd.clip_end = lens, 36, .03, 3000; o = bpy.data.objects.new("CAM_" + name, cd); C_CAM.objects.link(o); o.rotation_mode = "QUATERNION"; bake(o, "location", fr, L); bake(o, "rotation_quaternion", fr, Q)
    e = bpy.data.objects.new("FOCUS_" + name, None); e.empty_display_size = .1; C_CAM.objects.link(e); e.parent = ROOT; e.location = foc; cd.dof.use_dof, cd.dof.focus_object, cd.dof.aperture_fstop, cd.dof.aperture_blades = True, e, stop, 9
    mk = SC.timeline_markers.new(name, frame=f0); mk.camera = o; TRK[name] = o; return o


lerp = lambda p, q: (lambda u, i: car(i) @ (Vector(p) * (1 - u) + Vector(q) * u))
c1 = camera("D1_Front", 701, 760, 38, 5.6, lerp((3.05, -4.55, .52), (1.75, -5.35, .62)), lerp((.10, .55, .50), (.0, .75, .50)), (.5, -.7, .5), .0035)
camera("D2_Wheel", 761, 804, 35, 4.0, lerp((3.25, 2.10, .62), (2.75, -.95, .40)), lerp((.70, 1.00, .46), (.62, .28, .42)), (.95, .1, .36), .0030)
camera("D3_Pass", 805, 850, 62, 5.6, lambda u, i: Vector(CAM3), lambda u, i: car(i) @ Vector((0, 1.1 - 1.2 * (u - .5), .55)), (.7, .8, .5), .0025)
camera("D4_Chase", 851, 904, 35, 5.6, lerp((2.75, 7.2, 1.55), (.90, 11.0, 2.55)), lerp((.05, 1.6, .55), (0, -.5, .60)), (.3, 3.5, .7), .0045)
SC.camera = c1

# ---------------------------------------------------------------- scene settings
SC.frame_start, SC.frame_end = F0, F1; R = SC.render; R.engine = "CYCLES"; R.resolution_x, R.resolution_y, R.resolution_percentage, R.fps = 1920, 1080, 100, FPS; R.use_motion_blur, R.motion_blur_shutter, R.use_persistent_data = True, .5, True; R.filepath = "//drive/frames/"
C = SC.cycles; C.samples, C.use_adaptive_sampling, C.adaptive_threshold, C.use_denoising, C.denoiser = 128, True, .02, True, "OPENIMAGEDENOISE"; C.max_bounces, C.diffuse_bounces, C.glossy_bounces, C.transmission_bounces, C.transparent_max_bounces, C.sample_clamp_indirect = 8, 3, 4, 8, 12, 6; C.caustics_reflective = C.caustics_refractive = False; C.use_animated_seed = True; C.device = "GPU"
SC.view_settings.view_transform = "AgX"; SC.view_settings.look = "AgX - Medium High Contrast"; SC.view_settings.exposure = .45; SC.view_settings.keyframe_insert("exposure", frame=F0); SC.view_settings.exposure = -.15; SC.view_settings.keyframe_insert("exposure", frame=851)      # the last shot looks towards the sun
for f in fcurves(SC):
    for k_ in f.keyframe_points: k_.interpolation = "CONSTANT"
SC.animation_data.action.name = "DRV_Exposure"
SC.unit_settings.system = FILM.unit_settings.system; SC.frame_set(F0)
print("drive scene ready: trees %d, turf %d, distance %.0f m, speed %.0f-%.0f km/h, steering %.2f..%.2f deg, lean %.2f deg, side force %.2f g, %.1f s" % (nt, ng, np.interp(F1, FR, dist), v.min() * 3.6, v.max() * 3.6, steer.min(), steer.max(), np.degrees(abs(roll).max()), abs(g_lat).max(), time.time() - T_))
