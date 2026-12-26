"""Moves every control of CTRL_Car through its range and lists parts that hit each other.
usage: rig_check.py file.blend [doors,front,rear,steer,roll,flap,combo_doors_rear,combo_doors_front,combo_steer,anim]   (Ctrl values are set through the drivers)
Pairs that already touch in the closed pose are joints and are not reported."""
import os, sys, time
import bpy
import numpy as np
from mathutils.bvhtree import BVHTree
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(sys.argv[1]))
OB, CT = bpy.data.objects, bpy.data.objects["CTRL_Car"]
D = lambda a, b, n: [round(float(x), 4) for x in np.linspace(a, b, n)]
fine = lambda A: sorted({round(float(a) / A, 5) for a in list(np.arange(.5, 16.1, .5)) + list(np.arange(18, A, 4)) + [A]})
T = {
    "doors": [dict(door_left=v, door_right=v) for v in fine(62)],
    "front": [dict(front_clip=v) for v in fine(50)],
    "rear": [dict(rear_clip=v) for v in fine(45)],
    "steer": [dict(steer=v) for v in D(-15, 15, 13) if v],
    "roll": [dict(wheel_roll=v) for v in D(.02, .30, 15)],
    "flap": [dict(wing_flap=v) for v in (-9, -6, -3, 3, 6, 10, 13, 16)],
    "combo_doors_rear": [dict(door_left=d, door_right=d, rear_clip=r) for d in (.02, .06, .12, .25, .5, 1) for r in (.03, .1, .2, .33, .6, 1)],
    "combo_doors_front": [dict(door_left=d, door_right=d, front_clip=r) for d in (.02, .06, .12, .25, .5, 1) for r in (.03, .1, .2, .33, .6, 1)],
    "combo_steer": [dict(steer=s, front_clip=r) for s in (-5, -3, 3, 5) for r in (.02, .05, .1, .2, .4, 1)] + [dict(steer=s, wheel_roll=r) for s in (-15, 15) for r in (.04, .08, .12, .16)],
}
if len(sys.argv) > 2 and "anim" in sys.argv[2]:                 # the poses of the film itself, read from the keys, then the action is taken off
    AC = {f.data_path[2:-2]: f for l in CT.animation_data.action.layers for q in l.strips for b in q.channelbags for f in b.fcurves}
    FR = [f for f in range(1, 601) if f % 3 == 0 and any(abs(c.evaluate(f) - c.evaluate(f - 3)) > 1e-4 for k, c in AC.items() if k in ("door_left", "rear_clip"))]
    T["anim"] = [{k: AC[k].evaluate(f) for k in ("door_left", "rear_clip")} for f in FR]; CT.animation_data.action = None
modes = [m for m in sys.argv[2].split(",") if m in T] if len(sys.argv) > 2 else list(T)
PR = [k for k in CT.keys() if k in {p for m in T.values() for d in m for p in d}]


def pose(**kw):
    for p in PR: CT[p] = float(kw.get(p, 0))
    CT.update_tag(); bpy.context.view_layer.update()
    return bpy.context.evaluated_depsgraph_get()


dg = pose()
MO = [o.name for o in bpy.data.collections["ZONDA"].all_objects if o.type == "MESH"]
REST = {n: np.array(OB[n].evaluated_get(dg).matrix_world) for n in MO}
soft = [n for n in MO if OB[n].modifiers and any(m.type == "HOOK" for m in OB[n].modifiers)]
V, F = {}, {}
for n in MO:
    me = OB[n].data; me.calc_loop_triangles()
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", t)
    V[n] = co.reshape(-1, 3).astype(float); F[n] = t.reshape(-1, 3)


def tree(names, M, lo=None, hi=None, dg=None):
    vs, fs, own, k = [], [], [], 0
    for n in names:
        v = V[n]
        if n in soft and dg:
            me = OB[n].evaluated_get(dg).data; co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); v = co.reshape(-1, 3).astype(float)
        w = v @ M[n][:3, :3].T + M[n][:3, 3]; f = F[n]
        if lo is not None:
            c = w[f]; f = f[((c.max(1) > lo) & (c.min(1) < hi)).all(1)]
        if not len(f): continue
        vs.append(w); fs.append(f + k); own += [n] * len(f); k += len(w)
    if not vs: return None, [], None, None
    W = np.concatenate(vs); fs = np.concatenate(fs)
    return BVHTree.FromPolygons(W.tolist(), fs.tolist()), own, W[fs].min((0, 1)), W[fs].max((0, 1))


for mode in modes:
    t0, bad, worst = time.time(), {}, {}
    poses = []
    for p in T[mode]:
        dg = pose(**p); poses.append((p, {n: np.array(OB[n].evaluated_get(dg).matrix_world) for n in MO}))
    mv = sorted({n for _, M in poses for n in MO if np.abs(M[n] - REST[n]).max() > 1e-5} | (set(soft) if "steer" in mode else set()))
    st = [n for n in MO if n not in mv]
    P = np.concatenate([V[n] @ M[n][:3, :3].T + M[n][:3, 3] for n in mv for _, M in poses[::max(1, len(poses) // 6)] + poses[-1:]])
    lo, hi = P.min(0) - .05, P.max(0) + .05
    TS, OS, _, _ = tree(st, REST, lo, hi)
    def hits(M, dg):
        g = {}
        for n in mv:
            d = M[n] @ np.linalg.inv(REST[n]); g.setdefault("soft" if n in soft else tuple((d * 2e3).round().ravel()), []).append(n)
        G = [tree(ns, M, dg=dg) for ns in g.values()]; out = {}
        for i, (a, oa, al, ah) in enumerate(G):
            for b, ob, bl, bh in [(TS, OS, lo, hi)] + G[i + 1:]:
                if b is None or a is None or (al > bh).any() or (bl > ah).any(): continue
                for x, y in a.overlap(b):
                    k = tuple(sorted((oa[x], ob[y]))); out[k] = out.get(k, 0) + 1
        return out
    base = {}
    dg = pose()
    a, oa, _, _ = tree(mv, REST, dg=dg)                     # joints: everything that touches when closed
    for t_, o_ in ((TS, OS), (a, oa)):
        if t_ is None: continue
        for x, y in a.overlap(t_):
            if oa[x] != o_[y]: base[tuple(sorted((oa[x], o_[y])))] = 1
    for p, M in poses:
        dg = pose(**p) if soft and "steer" in p else None
        for k, c in hits(M, dg).items():
            if k not in base: bad.setdefault(k, []).append((list(p.values())[0] if len(set(p)) == 1 else tuple(p.values()), c))
    print("RIG %-18s %2d poses, %3d moving parts: %s  (%.0f s)" % (mode, len(poses), len(mv), "clear" if not bad else "%d PAIRS HIT" % len(bad), time.time() - t0), flush=True)
    for k, v in sorted(bad.items(), key=lambda x: -max(c for _, c in x[1]))[:25]: print("    HIT %-26s %-26s %s" % (*k, v[:6]), flush=True)
if len(sys.argv) < 3 or "links" in sys.argv:                  # the linkage itself: rod length, steering wheel, brakes, half shafts
    def g(n, **kw):
        d = pose(**kw); return np.array(OB[n].evaluated_get(d).matrix_world)
    def ang(n, ax, **kw):                                  # turn of an object about a world axis against the closed pose
        R = g(n, **kw)[:3, :3] @ np.linalg.inv(g(n)[:3, :3]); i, j = {"x": (1, 2), "z": (0, 1)}[ax]
        return float(np.degrees(np.arctan2(R[j, i], R[i, i])))
    ln = lambda L, s: np.linalg.norm(g("Steer_TieRodEnd_" + L, steer=s)[:3, 3] - g("Steer_TieRod_" + L, steer=s)[:3, 3]) * 1000
    for s in (-15, -8, 8, 15):
        print("LINK steer %+3d: wheels L %.1f R %.1f deg, tie rods change length by %.3f / %.3f mm" % (s, ang("Rim_FL", "z", steer=s), ang("Rim_FR", "z", steer=s), ln("L", s) - ln("L", 0), ln("R", s) - ln("R", 0)))
    for t in ("FL", "FR", "RL", "RR"):
        print("LINK roll 0.30 m, %s: rim %.1f deg, disc %.1f deg, caliper %.1f deg" % (t, ang("Rim_" + t, "x", wheel_roll=.3), ang("BrakeDisc_" + t, "x", wheel_roll=.3), ang("Caliper_" + t, "x", wheel_roll=.3)))
    R = g("SteeringWheel", steer=15)[:3, :3] @ np.linalg.inv(g("SteeringWheel")[:3, :3])
    print("LINK steering wheel at full lock: %.1f deg" % np.degrees(np.arccos((np.trace(R) - 1) / 2)))
