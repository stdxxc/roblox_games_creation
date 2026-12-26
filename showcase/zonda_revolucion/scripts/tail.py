"""Tail reworked after the straight rear photo and the photos without bodywork: open centre, honeycomb corner pockets,
85 mm exhaust tips, horizontal tow ring between the cradle legs, yellow-ringed connector on the right."""
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator, RegularGridInterpolator
tick("tail")
SIDES = ((1, "L"), (-1, "R"))
B, M_ = C["Body"], C["Mechanics"]
RZ, RA, RH = .5095, .785, .0905
ring_pt = lambda t: np.array([RA * math.copysign(abs(math.cos(t)) ** .92, math.cos(t)), RZ + RH * math.copysign(abs(math.sin(t)) ** 1.12, math.sin(t))])
ring_y = lambda x: 3.690 - .118 * min(1.12, abs(x / RA)) ** 2.4


def put(ob, coll, name=None):
    if name: ob.name = ob.data.name = name
    if ob.users_collection[0] is not coll:
        ob.users_collection[0].objects.unlink(ob); coll.objects.link(ob)
    return ob


def inside(p, P):
    k = False
    for a, b in zip(P, list(P[1:]) + [P[0]]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]: k = not k
    return k


CLAY = OB["RearFascia"].data.materials[0]
XI = .292                                                  # inner end of the lower lip
P_ = np.array([OB["RearFascia"].matrix_world @ v.co for v in OB["RearFascia"].data.vertices])
_l, _n = LinearNDInterpolator(P_[:, [0, 2]], P_[:, 1]), NearestNDInterpolator(P_[:, [0, 2]], P_[:, 1])
_G = [np.linspace(.20, .95, 151), np.linspace(.28, .60, 65)]
_X, _Z = np.meshgrid(*_G, indexing="ij"); _Y = _l(_X, _Z); _Y = np.where(np.isnan(_Y), _n(_X, _Z), _Y)
_R = RegularGridInterpolator(_G, _Y, bounds_error=False, fill_value=None)
fy = lambda x, z: float(_R((abs(x), z)))
for n in ("RearRing", "RearGrille", "TowHook_Rear", "Exhaust_Hanger", "RearPocketFrame_L", "RearPocketFrame_R", "RearPocketPanel_L", "RearPocketPanel_R"): OB.remove(OB[n])
# lip of the eye: closed over the top, open in the middle below
a0 = next(a for a in np.linspace(math.pi / 2, 0, 4000) if abs(ring_pt(-a)[0]) >= XI)
rings = []
for a in np.linspace(-a0, math.pi + a0, 190):
    p, q = ring_pt(a), ring_pt(a + .02) - ring_pt(a - .02)
    n = np.array([q[1], -q[0]]) / max(np.linalg.norm(q), 1e-9)
    y0, th = ring_y(p[0]), .0120 + .0025 * max(0, -math.sin(a)) 
    rings.append([(p[0] + n[0] * r * th, y0 + dy, p[1] + n[1] * r * th) for dy, r in ((-.085, -.05), (-.010, 0), (.004, -.12), (.010, -.42), (.006, -.80), (-.006, -1), (-.085, -.85))])
panel_finish(skin("RearRing", rings, B, CLAY, angle=45), .0012, 60, 2)
low = np.array([ring_pt(-a) for a in np.linspace(a0, .22, 60)])
pocket = [(XI - .004, float(ring_pt(-a0)[1]) - .002)] + [(x, z - .002) for x, z in low] + [(.842, .492), (.868, .470), (.850, .312), (.352, .312)]
pocket = round_poly([pocket[0]] + pocket[2:], .012, 5)
cen = [(-.36, .280), (.36, .280), (.30, .46), (-.30, .46)]
fa = OB["RearFascia"]
boolean(fa, prism("_c", cen, 3.3, 3.9, "y", TMP), "DIFFERENCE")
for s, L in SIDES:
    pk = [(s * x, z) for x, z in (pocket if s > 0 else pocket[::-1])]
    boolean(fa, prism("_c", pk, 3.3, 3.9, "y", TMP), "DIFFERENCE")
    path = np.array([(s * x, 0, z) for x, z in offset_poly(pocket, -.004)])
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([path, path[:1]]), axis=0), axis=1))])
    path = np.stack([np.interp(np.linspace(0, d[-1], 260, endpoint=False), d, np.append(path[:, i], path[0, i])) for i in range(3)], 1)
    ztop = lambda x: float(np.interp(abs(x), low[:, 0], low[:, 1]))
    def py(x, z):                                          # surface of the pocket: meets the lip at the top, the fascia at the bottom
        t = min(1, max(0, (z - .312) / max(.02, ztop(x) - .312)))
        return fy(x, .315) * (1 - t) + (ring_y(x) - .006) * t
    yy = np.array([py(x, z) for x, _, z in path]); yy = np.convolve(np.pad(yy, 6, "wrap"), np.ones(13) / 13, "valid")
    path[:, 1] = yy - .014
    loop_tube("RearPocketFrame_" + L, path, .0068, .0150, B, CLAY, 16, (0, 1, 0))
    inn = offset_poly(pocket, -.006)
    ms = prism("RearPocketMesh_" + L, [(s * x, z) for x, z in (inn if s > 0 else inn[::-1])], 0, .003, "y", B, AERO)
    ins, cells = offset_poly(pocket, -.0165), []
    ax, az, rx, rz = .0186, .0136, .0083, .0078
    for i in range(16, 50):
        for j in range(20, 40):
            x, z = ax * (i + .5 * (j % 2)), az * j
            if inside((x, z), ins): cells.append(prism("_h", [(s * x + rx * math.sin(t), z + rz * math.cos(t)) for t in np.linspace(0, 2 * math.pi, 6, endpoint=False)], -.02, .02, "y", TMP))
    boolean(ms, join(cells, "_h"), "DIFFERENCE")
    for v in ms.data.vertices: v.co.y += py(v.co.x, v.co.z) - .026
    finish(ms, False, 30)
finish(fa, True, 40)

tick("exhaust tips")
XT, ZL, ZU, RT = .0445, .4505, .5395, .0425
EA, EB = V3((.378, 2.425, .300)), V3((.302, 2.425, .262))
RUN = {"1": [tuple(EA + V3((0, .070, -.012))), (.366, 2.56, .262), (.354, 2.70, .252), (.356, 2.88, .256), (.388, 3.02, .285), (.395, 3.13, .328), (.340, 3.250, .385), (.215, 3.350, .445), (.104, 3.428, .507), (XT, 3.500, ZU)],
       "2": [tuple(EB + V3((0, .070, -.012))), (.288, 2.56, .252), (.276, 2.70, .250), (.280, 2.88, .250), (.315, 3.02, .264), (.325, 3.12, .292), (.270, 3.235, .328), (.165, 3.345, .376), (.082, 3.430, .428), (XT, 3.500, ZL)]}
for s, L in SIDES:
    for k in "12":
        for n in ("Exhaust_Pipe_", "Exhaust_"):
            o = OB[n + L + k]; m = o.data.materials[0]; OB.remove(o)
            if n == "Exhaust_Pipe_": put(tube("_p", curve([(s * x, y, z) for x, y, z in RUN[k]], 110), .0285, TMP, m, 32), M_, n + L + k); continue
            c = V3((s * RUN[k][-1][0],) + RUN[k][-1][1:])
            lathe(n + L + k, c - V3((0, .006, 0)), c + V3((0, .5, 0)), [(0, .0305), (.012, .0310), (.052, RT - .0008), (.225, RT - .0008), (.236, RT - .0003), (.2405, RT), (.2430, RT - .0004), (.2430, RT - .0020), (.236, RT - .0026), (.060, RT - .0028), (.050, .0290), (.016, .0290), (.016, .001)], M_, m, 80)
ds = []
for x in (-XT, XT):
    for z in (ZL, ZU): ds.append(lathe("_d", (x, 3.520, z), (x, 4, z), [(0, .0284), (.003, .0284)], TMP, DARK, 40))
put(join(ds, "_d"), M_, "Exhaust_BoreDark")
# V legs: flat aluminium plates facing the rear, bolted pads half way down
fx = []
for s, L in SIDES:
    m = OB["Cradle_Leg_" + L].data.materials[0]; OB.remove(OB["Cradle_Leg_" + L])
    a, b = V3((s * .050, 3.566, .236)), V3((s * .160, 3.462, .554))
    M = basis((a + b) / 2, np.cross(b - a, (0, 1, 0)) * s, b - a); h = np.linalg.norm(b - a) / 2
    plate("Cradle_Leg_" + L, round_poly([(-.0155, -h), (.0155, -h), (.0155, h), (-.0155, h)], .004, 3), .009, M, M_, m)
    n = V3(M.to_3x3() @ Vector((0, 0, 1))); n = n * np.sign(n[1])
    for t in (.36, .45):
        c = a + (b - a) * t + n * .0045
        fx += [lathe("_b", c - n * .001, c + n, [(0, .0075), (.0025, .0075)], TMP, CHROME, 20), lathe("_b", c, c + n, [(0, .0050), (.0055, .0050), (.0065, .0042)], TMP, METAL, 6)]
put(join(fx, "_b"), M_, "Fasteners_CradleLegs")
hg = prism("Exhaust_Hanger", disc_poly((XT, ZU), .0505, 48), 3.566, 3.580, "y", M_, OB["Gearbox"].data.materials[0])
for x, z in ((-XT, ZU), (-XT, ZL), (XT, ZL)): boolean(hg, prism("_u", disc_poly((x, z), .0505, 48), 3.566, 3.580, "y", TMP), "UNION")
boolean(hg, prism("_u", round_poly([(-.124, .372), (-.092, .372), (-.060, .408), (.060, .408), (.092, .372), (.124, .372), (.128, .398), (.082, .470), (-.082, .470), (-.128, .398)], .008, 4), 3.566, 3.580, "y", TMP), "UNION")
for x in (-XT, XT):
    for z in (ZL, ZU): boolean(hg, lathe("_h", (x, 3.5, z), (x, 3.7, z), [(0, RT - .0004), (.2, RT - .0004)], TMP, AERO, 72), "DIFFERENCE")
panel_finish(hg, .0012, 40, 2)

# tow ring, lying flat between the legs, on a cross plate
tr = prism("TowHook_Rear", disc_poly((0, 3.612), .043, 56), .3560, .3650, "z", M_, RED)
boolean(tr, prism("_u", round_poly([(-.022, 3.530), (.022, 3.530), (.028, 3.60), (-.028, 3.60)], .004, 3), .3560, .3650, "z", TMP), "UNION")
boolean(tr, prism("_h", disc_poly((0, 3.616), .0285, 48), .3, .4, "z", TMP), "DIFFERENCE")
panel_finish(tr, .0022, 40, 3)
tp = prism("TowHook_Plate", round_poly([(-.082, 3.520), (.082, 3.520), (.078, 3.552), (-.078, 3.552)], .004, 3), .3480, .3556, "z", M_, OB["Gearbox"].data.materials[0])
panel_finish(tp, .001, 40, 2)
b_ = []
for x in (-.013, .013):
    b_ += [lathe("_b", (x, 3.541, .3648), (x, 3.541, .4), [(0, .0080), (.002, .0080)], TMP, CHROME, 20), lathe("_b", (x, 3.541, .3660), (x, 3.541, .4), [(0, .0056), (.0052, .0056), (.006, .0048)], TMP, METAL, 6)]
put(join(b_, "_b"), M_, "Fasteners_TowHook")
# quick connector with a yellow ring and its hose, right of the legs
a, b = V3((-.172, 3.612, .322)), V3((-.176, 3.705, .334))
lathe("ServiceConnector", a, b, [(0, .0150), (.004, .0190), (.030, .0190), (.032, .0235), (.050, .0235), (.052, .0205), (.076, .0205), (.080, .0225), (.092, .0225), (.092, .0105), (.060, .0100), (.060, .001)], M_, TRIM, 40)
lathe("ServiceConnector_Ring", a, b, [(.0550, .0212), (.0550, .0262), (.0570, .0275), (.0690, .0275), (.0710, .0262), (.0710, .0212)], M_, YEL, 40, 60)
put(tube("_h", curve([tuple(a), (-.171, 3.570, .322), (-.196, 3.500, .372), (-.206, 3.455, .455), (-.198, 3.432, .515), (-.188, 3.428, .5495)], 50), .0100, TMP, TRIM, 20), M_, "ServiceConnector_Hose")
# foot that carries the connector on the diffuser
dz = bvh(OB["DiffuserPlate"])
h = dz.ray_cast(Vector((-.173, 3.628, .60)), Vector((0, 0, -1)))[0].z
ft = prism("ServiceConnector_Foot", round_poly([(-.198, h - .001), (-.148, h - .001), (-.150, .336), (-.196, .336)], .005, 3), 3.622, 3.628, "y", M_, OB["Gearbox"].data.materials[0])
boolean(ft, lathe("_h", a - (b - a), b, [(0, .0192), (.17, .0192)], TMP, AERO, 40), "DIFFERENCE")
panel_finish(ft, .0008, 40, 2)

bpy.context.view_layer.update()


def under(name, parent):
    c, p = OB[name], OB[parent]
    mw = c.matrix_world.copy(); c.parent = p; c.matrix_parent_inverse = p.matrix_world.inverted(); c.matrix_world = mw


for o in list(CAR.all_objects):
    if o.parent or o.name == "ZONDA_ROOT": continue
    under(o.name, "ExhaustSystem" if o.name.startswith("Exhaust") else "RearFrame" if o.name.startswith(("Cradle", "Fasteners_Cradle", "TowHook", "Fasteners_Tow", "Service")) else "ZONDA_ROOT")

# ----------------------------------------------------------------- body corrections that let the panels move
tick("clearances")
under("DoorHandle_L", "DoorHandlePocket_L"); under("DoorHandle_R", "DoorHandlePocket_R")      # the release sits in the wing, not on the door
for L in "LR": under("WheelWell_R" + L, "RearFender_" + L)
rh = OB["RearHood"]                                        # two stray corner pieces by the screen pillars belong to the front wings
for s, L in SIDES:
    bm = bmesh.new(); bm.from_mesh(rh.data)
    pick = [v for v in bm.verts if v.co.y + rh.location.y < 1.0 and s * v.co.x > 0]
    keepf = [f for f in bm.faces if all(v in set(pick) for v in f.verts)]
    vs, ix = [rh.matrix_world @ v.co for v in pick], {v: i for i, v in enumerate(pick)}
    fs = [[ix[v] for v in f.verts] for f in keepf]
    bmesh.ops.delete(bm, geom=pick, context="VERTS"); bm.to_mesh(rh.data); bm.free()
    o = new_obj("ScreenPillarCorner_" + L, [tuple(v) for v in vs], fs, B, CLAY); finish(o, True, 40); under(o.name, "FrontFender_" + L)
SP_ = np.array([OB["RoofScoop"].matrix_world @ v.co for v in OB["RoofScoop"].data.vertices])
yy = np.arange(1.50, 2.411, .035)
hw = np.array([SP_[abs(SP_[:, 1] - y) < .03][:, 0].max() for y in yy]) + .0035
fo = [(x, y) for x, y in zip(hw, yy)] + [(.040, 2.4285), (0, 2.4325)]
fo = fo + [(-x, y) for x, y in fo[::-1] if x > 0]
boolean(rh, prism("_c", fo, .80, 1.12, "z", TMP), "DIFFERENCE"); finish(rh, True, 40)
boolean(OB["CentralFin"], prism("_c", [(1.5, .5), (2.434, .5), (2.434, 1.2), (1.5, 1.2)], -.05, .05, "x", TMP), "DIFFERENCE")
for L in "LR":                                             # the liner ends at the wheel centre, otherwise it could not lift off the tyre
    w = OB["WheelWell_R" + L]
    boolean(w, prism("_c", [(2.2, .20), (3.4, .20), (3.4, .392), (2.2, .392)], -1.1, 1.1, "x", TMP), "DIFFERENCE"); finish(w, True, 40)
for L in "LR":                                             # shut line between door and rear wing opened by 1.5 mm for the swing
    t, o = bvh(OB["Door_" + L]), OB["RearFender_" + L]
    for v in o.data.vertices:
        p = o.matrix_world @ v.co
        if p.y < 1.64 and (h := t.find_nearest(p, .020))[0]: v.co.y += (.0070 if .655 < p.z < .73 else .0032 if .63 < p.z else .0015) * min(1, max(0, (.020 - h[3]) / .010))
    boolean(OB["DoorHandlePocket_" + L], prism("_c", [(1.55, .55), (1.5955, .55), (1.5955, .72), (1.55, .72)], -1.1, 1.1, "x", TMP), "DIFFERENCE")

# front clip: bonnet and wings are one piece on the car, so the bonnet must end at the glass and clear the wiper
fh = OB["FrontHood"]
W_ = np.array([OB["WindshieldSeal"].matrix_world @ v.co for v in OB["WindshieldSeal"].data.vertices])
from scipy.spatial import ConvexHull
q = W_[:, :2]; hull = q[ConvexHull(q).vertices]
o_ = offset_poly([tuple(p) for p in hull], .0035)
if abs(np.array(o_)[:, 0]).max() < abs(hull[:, 0]).max(): o_ = offset_poly([tuple(p) for p in hull], -.0035)
boolean(fh, prism("_c", o_, .40, 1.2, "z", TMP), "DIFFERENCE")
boolean(fh, prism("_c", round_poly([(-.016, -.125), (.040, -.125), (.040, -.02), (-.016, -.02)], .008, 4), .60, .80, "z", TMP), "DIFFERENCE")
R_ = np.array([OB["Roof"].matrix_world @ v.co for v in OB["Roof"].data.vertices])
for s, L in SIDES:                                         # both used to run on underneath the screen pillar
    q = R_[(s * R_[:, 0] > .5) & (R_[:, 2] < .83) & (R_[:, 1] < .66)][:, :2]
    hl = q[ConvexHull(q).vertices]; c_ = hl.mean(0)
    pl = [tuple(p + (p - c_) / np.linalg.norm(p - c_) * .0032) for p in hl]
    for o in (fh, OB["FrontFender_" + L]):
        boolean(o, prism("_c", pl, .55, .95, "z", TMP), "DIFFERENCE"); finish(o, True, 40)
bm = bmesh.new(); bm.from_mesh(fh.data)                    # drop crumbs cut loose under the glass
seen, big = set(), []
for v in bm.verts:
    if v in seen: continue
    st, isl = [v], []
    seen.add(v)
    while st:
        a = st.pop(); isl.append(a)
        for e in a.link_edges:
            b = e.other_vert(a)
            if b not in seen: seen.add(b); st.append(b)
    big.append(isl)
big.sort(key=len, reverse=True)
print("bonnet pieces", [(len(i), [round(c, 2) for c in i[0].co]) for i in big][:8])
for i in big[1:]: bmesh.ops.delete(bm, geom=i, context="VERTS")
bm.to_mesh(fh.data); bm.free(); finish(fh, True, 40)
for L in "LR":
    w = OB["WheelWell_F" + L]
    boolean(w, prism("_c", [(-.6, .20), (.6, .20), (.6, .355), (-.6, .355)], -1.1, 1.1, "x", TMP), "DIFFERENCE"); finish(w, True, 40)
    under(w.name, "FrontFender_" + L)

# the panel behind the front wheel stays on the car, only the part above the shut line lifts with the clip
ZS = .345
box_ = lambda lo, hi: prism("_c", [(.02, lo), (.80, lo), (.80, hi), (.02, hi)], -1.2, 1.2, "x", TMP)
for s, L in SIDES:
    for n, m in (("FrontFender_", "FrontFenderLower_"), ("FrontArchFlare_", "FrontArchFlareLower_")):
        o = OB[n + L]; d = duplicate(o, m + L, B)
        d.parent = None; d.matrix_world = o.matrix_world.copy(); bpy.context.view_layer.update()
        boolean(o, box_(-.5, ZS + .0017), "DIFFERENCE"); boolean(d, box_(-.5, ZS - .0017), "INTERSECT")
        finish(o, True, 40); finish(d, True, 40)
        under(d.name, "ZONDA_ROOT" if n == "FrontFender_" else "FrontFenderLower_" + L)
    print("lower panel", [len(OB[n + L].data.polygons) for n in ("FrontFender_", "FrontFenderLower_", "FrontArchFlare_", "FrontArchFlareLower_")])


def split_islands(name, new, test, parent):
    """Move loose parts of a joined object that satisfy test(centre) into a new object under another parent."""
    o = OB[name]; bm = bmesh.new(); bm.from_mesh(o.data); done, take = set(), []
    for v in bm.verts:
        if v in done: continue
        st, isl = [v], []; done.add(v)
        while st:
            a = st.pop(); isl.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in done: done.add(b); st.append(b)
        c = sum((o.matrix_world @ q.co for q in isl), Vector()) / len(isl)
        if test(c): take += isl
    if take:
        k = set(take); d = duplicate(o, new, o.users_collection[0]); d.parent = None; d.matrix_world = o.matrix_world.copy()
        idx = {q.index for q in take}
        b2 = bmesh.new(); b2.from_mesh(d.data); b2.verts.ensure_lookup_table()
        bmesh.ops.delete(b2, geom=[q for q in b2.verts if q.index not in idx], context="VERTS"); b2.to_mesh(d.data); b2.free()
        bmesh.ops.delete(bm, geom=take, context="VERTS"); bm.to_mesh(o.data)
        bpy.context.view_layer.update(); under(new, parent)
    bm.free()


for L in "LR":
    split_islands("Fasteners_FrontArch_" + L, "Fasteners_FrontArchLower_" + L, lambda c: c.y > 0 and c.z < ZS, "FrontArchFlareLower_" + L)
    split_islands("Fasteners_Clam_" + L, "Fasteners_ClamRear_" + L, lambda c: c.y > 1.0, "RearFender_" + L)
    under("FrontInnerPanel_" + L, "FrontFender_" + L)
for o in list(CAR.all_objects):                            # last pin holes left by booleans and bevels
    if o.type != "MESH": continue
    bm = bmesh.new(); bm.from_mesh(o.data)
    if any(not e.is_manifold for e in bm.edges):
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
        heal(bm); bm.to_mesh(o.data); o.data.update()
    bm.free()
