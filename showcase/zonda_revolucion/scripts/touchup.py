"""Corrections found on the full-size test frames: caliper recesses, door seals, gaps between the flags."""
import math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from stripes import world
TMP = bpy.data.collections.new("_TMP"); bpy.context.scene.collection.children.link(TMP); bpy.context.view_layer.update()

exec(open(os.path.join(HERE, "canards.py")).read())

# ---------------------------------------------------------------- calipers: the crowned face is up to 4 mm lower than its crest, the old 2.2 mm pockets ran out of it
for n in ("FL", "FR", "RL", "RR"):
    ob = OB["Caliper_" + n]; W_ = world(ob); hub = OB["Hub_" + n].matrix_world.translation; xb = float(abs(W_[:, 0].max() + W_[:, 0].min()) / 2); six = n[0] == "F"; red = ob.data.materials[0]
    a0, A, hw, ro, ri = 0 if six else math.pi, .56 if six else .44, .056 if six else .050, .2085, .1240
    arc = lambda r, a, m: [(r * math.cos(b), r * math.sin(b)) for b in np.linspace(-a, a, m)]
    rot = lambda P: [(p * math.cos(a0) - q * math.sin(a0), p * math.sin(a0) + q * math.cos(a0)) for p, q in P]
    out = arc(ro, A * .93, 30) + [(.196 * math.cos(A * 1.04), .196 * math.sin(A * 1.04)), (.150 * math.cos(A * 1.10), .150 * math.sin(A * 1.10))] + arc(ri, A * .92, 20)[::-1] + \
        [(.150 * math.cos(A * 1.10), -.150 * math.sin(A * 1.10)), (.196 * math.cos(A * 1.04), -.196 * math.sin(A * 1.04))]
    c = prism("_cal", rot(round_poly(out, .006, 3)), xb - hw, xb + hw, "x", TMP, red)
    boolean(c, revolve("_k", [(.06, xb - hw + .010), (.12, xb - hw + .004), (.165, xb - hw), (.198, xb - hw + .003), (.2090, xb - hw + .013), (.2100, xb), (.2090, xb + hw - .013), (.198, xb + hw - .003), (.165, xb + hw), (.12, xb + hw - .004), (.06, xb + hw - .010)], TMP, red, 256), "INTERSECT")
    boolean(c, revolve("_k", [(.04, xb - .0190), (.1945, xb - .0190), (.1945, xb + .0190), (.04, xb + .0190)], TMP, red, 256), "DIFFERENCE")
    win = [(r * math.cos(b), r * math.sin(b)) for r, bs in ((.140, np.linspace(-A * .62, A * .62, 8)), (.23, np.linspace(A * .62, -A * .62, 8))) for b in bs]
    boolean(c, prism("_k", rot(win), xb - .0315, xb + .0315, "x", TMP, red), "DIFFERENCE")
    if six: boolean(c, prism("_k", rot([(.1955, -.009), (.2065, -.009), (.2065, .009), (.1955, .009)]), xb - .033, xb + .033, "x", TMP, red), "UNION")
    np_ = 3 if six else 2
    for q in range(np_):
        b = (q - (np_ - 1) / 2) * A * (.62 if six else .74); y, z = rot([(.163 * math.cos(b), .163 * math.sin(b))])[0]; pr = .0165 if six and q == 1 else .0180
        for sx in (1, -1): boolean(c, lathe("_k", (xb + sx * (hw - .0062), y, z), (xb + sx * (hw + .02), y, z), [(0, pr - .001), (.0262, pr + .0012)], TMP, red, 64), "DIFFERENCE")
    panel_finish(c, .0014, 34, 3, .0003)
    if n[1] == "R":
        co = np.array([v.co for v in c.data.vertices]); co[:, 0] *= -1; c.data.vertices.foreach_set("co", co.astype(np.float32).ravel()); c.data.flip_normals(); weighted_normals(c)
    M = np.array(ob.matrix_world.inverted()); P = np.array([v.co for v in c.data.vertices]) + np.array((0, hub.y, hub.z)); c.data.vertices.foreach_set("co", (P @ M[:3, :3].T + M[:3, 3]).astype(np.float32).ravel()); c.data.update()
    new = P; print("caliper", n, "bounds before", W_.min(0).round(3), W_.max(0).round(3), "after", new.min(0).round(3), new.max(0).round(3), "open edges", sum(1 for k in __import__("collections").Counter(tuple(sorted(e)) for f in c.data.polygons for e in f.edge_keys).values() if k != 2))
    ob.data = c.data; ob.data.name = ob.name; bpy.data.objects.remove(c)

# ---------------------------------------------------------------- rubber seal along the front edge of both door openings: closes the line of sight through the panel gap
RF_ = OB["Hub_FL"].matrix_world.translation.z; rubber = next(o.data.materials[0] for o in OB if o.name.startswith("WindshieldSeal"))
edge = [(.900, .3262), (.700, .3285), (.560, .3240), (.455, .3195)] + [(.437 * math.cos(a), RF_ + .437 * math.sin(a)) for a in np.radians(np.linspace(3, 29, 10))] + [(.40, .560), (.607, .741), (.80, .930), (.925, 1.002)]
edge = np.array([q for q in edge]); seg = np.r_[0, np.cumsum(np.hypot(*np.diff(edge, axis=0).T))]; t = np.linspace(0, seg[-1], 90); edge = np.stack([np.interp(t, seg, edge[:, i]) for i in (0, 1)], 1)
for s, L in ((1, "L"), (-1, "R")):
    V, F = [], []
    for k in ("Door_", "FrontFender_", "Sill_"):
        o = OB[k + L]; m = len(V); V += world(o).tolist(); F += [tuple(i + m for i in f.vertices) for f in o.data.polygons]
    o = OB["Roof"]; m = len(V); V += world(o).tolist(); F += [tuple(i + m for i in f.vertices) for f in o.data.polygons]; T_ = BVHTree.FromPolygons(V, F); xs = []
    for y, z in edge:
        h = [T_.ray_cast((s * 2, y + dy, z + dz), (-s, 0, 0))[0] for dy in (-.009, 0, .009) for dz in (-.009, 0, .009)]; h = [abs(q.x) for q in h if q and abs(q.x) > .3]; xs.append(np.median(h) if h else np.nan)
    xs = np.array(xs); ok = np.isfinite(xs); xs = np.interp(t, t[ok], xs[ok])
    for _ in range(12): xs[1:-1] = (xs[:-2] + 2 * xs[1:-1] + xs[2:]) / 4
    pts = [(s * (x - .0125), y, z) for x, (y, z) in zip(xs, edge)]; low = [q for q in pts if q[2] < .487]; top = [q for q in pts if q[2] > .598]      # open where the hinge arm swings through
    d = join([tube("DoorSeal_" + L, low, .0068, OB["FrontHood"].users_collection[0], rubber, 12), tube("_ds", top, .0068, OB["FrontHood"].users_collection[0], rubber, 12)], "DoorSeal_" + L)
    par = OB["Monocoque_" + "Tub"] if "Monocoque_Tub" in OB else OB["ZONDA_ROOT"]; d.parent = par; d.matrix_parent_inverse = par.matrix_world.inverted(); print("seal", L, "x", xs.min().round(3), xs.max().round(3), "parent", par.name)

# ---------------------------------------------------------------- splash plate between the wheel well and the front end of the sill
black = bpy.data.materials["Plastic_Black_Gloss"] if "Plastic_Black_Satin" not in bpy.data.materials else bpy.data.materials["Plastic_Black_Satin"]
for s, L in ((1, "L"), (-1, "R")):
    P = [(.640, .115), (.925, .115), (.940, .200), (.938, .3245), (.918, .331), (.900, .352), (.780, .385), (.640, .385)]; P = [(s * x, z) for x, z in P]
    d = prism("SplashPlate_" + L, P if s > 0 else P[::-1], .4530, .4555, "y", OB["FrontHood"].users_collection[0], black); d.parent = OB["Monocoque_Tub"]; d.matrix_parent_inverse = OB["Monocoque_Tub"].matrix_world.inverted()

# ---------------------------------------------------------------- flags: no bright slot between the ceiling flag and the wall flags
YC = 1.39


def flag_size(n, w, h, z):
    o = OB[n]; o.data.vertices.foreach_set("co", np.array([(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)], np.float32).ravel()); o.data.update(); o.location.z = z


flag_size("Flag_Top", 10.9, 13.2, 4.92)
for n in ("Flag_Front", "Flag_Rear"): flag_size(n, 10.8, 4.88, 2.49)
for L in "LR": flag_size("Flag_Side_" + L, 11.0, 4.88, 2.49)
bpy.data.collections.remove(TMP); bpy.context.view_layer.update()

# ---------------------------------------------------------------- dark chips on panel rims: corner normals lying almost in the plane of their face go back to the face normal
cnt = {}
for o in OB:
    if o.type != "MESH" or not o.data.has_custom_normals or not o.name.startswith(("FrontFender", "FrontArchFlare", "FrontCorner", "RearFender", "RearArch", "Door_", "FrontHood", "RearHood", "Roof", "Sill", "RearBumper")): continue
    me = o.data; n = len(me.loops); C_ = np.empty(n * 3, np.float32); me.corner_normals.foreach_get("vector", C_); C_ = C_.reshape(-1, 3)
    m = len(me.polygons); fn, ar, tot = np.empty(m * 3, np.float32), np.empty(m, np.float32), np.empty(m, np.int32); me.polygons.foreach_get("normal", fn); me.polygons.foreach_get("area", ar); me.polygons.foreach_get("loop_total", tot)
    f = np.repeat(np.arange(m), tot); fn = fn.reshape(-1, 3)[f]; k = ((C_ * fn).sum(1) < .35) & (ar[f] > 5e-7)
    if k.any(): C_[k] = fn[k]; me.normals_split_custom_set(C_.tolist()); cnt[o.name] = int(k.sum())
print("bent corner normals", cnt)
