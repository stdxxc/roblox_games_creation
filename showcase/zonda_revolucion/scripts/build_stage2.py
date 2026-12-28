"""Stage 2: body. Rebuilds every body, glass, aero and light part on top of the stage 1 file."""
import math
import os
import sys
import bpy
import numpy as np
from mathutils import Matrix, Vector
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from zlib_geo import *   # noqa: E402,F403
from spec import *       # noqa: E402,F403
from zlib_geo import _smooth_pinned   # noqa: E402
from spec2 import *      # noqa: E402,F403

import time
T0 = time.time()


def tick(n):
    print('%6.1fs  %s' % (time.time() - T0, n), flush=True)


SRC = os.path.join(HERE, "..", "zonda_v01_blockout.blend")
OUT = os.path.join(HERE, "..", "zonda_v02_body.blend")
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(SRC))
OB = bpy.data.objects
CAR = bpy.data.collections["ZONDA"]
C = {n: bpy.data.collections[n] for n in ("Body", "Glass", "Aero", "Lights", "Wheels", "Mechanics", "Interior")}
TMP = collection("_tmp")
keep_wells = {n for n in OB.keys() if n.startswith("WheelWell")}
for n in ("Body", "Glass", "Aero", "Lights"):
    for o in list(C[n].objects):
        if o.name not in keep_wells:
            OB.remove(o)
for o in list(OB):
    if o.name.split("_")[0] in ("Exhaust", "Monocoque", "DoorSillInner", "Firewall", "CentreTunnel"):
        OB.remove(o)
bpy.data.orphans_purge(do_recursive=True)
for m in bpy.data.materials:
    MATS[m.name] = m
CLAY = material("BLK_Body", (.30, .31, .33), .38)
CLAY2 = material("BLK_Doors", (.24, .27, .33), .38)
AERO = material("BLK_Aero", (.10, .10, .11), .4)
DARK = material("BLK_Opening", (.006, .006, .007), .8)
GLASS = material("BLK_Glass", (.45, .55, .62), .02, trans=.92)
RED = material("BLK_Red", (.55, .015, .012), .4)
METAL = material("BLK_Metal", (.55, .55, .56), .3, 1)
SEAL = material("BLK_Seal", (.012, .012, .012), .55)
CLEAR = material("BLK_Clear", (.92, .94, .95), .01, trans=1.0)
AMBER = material("BLK_Amber", (.80, .33, .01), .25)
TRIM = material("BLK_Trim", (.75, .75, .74), .35)
SKIN = .0045
SIDES = ((1, "L"), (-1, "R"))
B, W = C["Body"], .0

Gb, ub, vb = crease_surface(BODY2, crease_u=(1,), crease_v=(1, 2))
Gc, uc, vc = crease_surface(CABIN)
VB, VC = vb[0], vc[0]
k = np.clip((Gc[:, :, 1] - (Gc[-1, VC, 1] - .28)) / .28, 0, 1)
Gc[:, :, 2] -= .020 * k ** 2                      # let the tail of the roof sink into the deck
# crisp crest along the centre of the front hood, dying out before the badge
for i in range(len(Gb)):
    y = Gb[i, VB, 1]
    h = .011 * min(1, max(0, (-.10 - y) / .45)) * (1 if y > -1.02 else .8)
    x1 = Gb[i, vb[1], 0] * .92
    Gb[i, :, 2] += h * np.clip(1 - np.abs(Gb[i, :, 0]) / x1, 0, 1)
NB, NC = grid_normals(Gb), grid_normals(Gc)


def flip(poly, s):
    return poly if s > 0 else mirror_x(poly)


def srt(s, a, b):
    return sorted((s * a, s * b))


def patch(name, G, y0, y1, off, t, coll, mat, side=0, xmin=None):
    """Shell cut from a master grid between two y values, moved outwards by off."""
    N = grid_normals(G)
    m = G[:, :, 1]
    r = [i for i in range(len(G)) if m[i].max() > y0 and m[i].min() < y1]
    g = (G + N * off)[r[0]:r[-1] + 1]
    c = G.shape[1] // 2
    if side > 0:
        g = g[:, c:]
    elif side < 0:
        g = g[:, :c + 1]
    return grid_mesh(name, g, coll, mat, t)


def cut(ob, poly, lo, hi, axis, op="DIFFERENCE"):
    return boolean(ob, prism("_c", poly, lo, hi, axis, TMP), op)


def split(shell, poly, axis, lo, hi, name, mat, gap=GAP):
    part = duplicate(shell, name, TMP)
    cut(part, offset_poly(poly, -gap / 2), lo, hi, axis, "INTERSECT")
    cut(shell, offset_poly(poly, gap / 2), lo, hi, axis)
    part.data.materials.clear()
    part.data.materials.append(mat)
    return part


def move(ob, coll):
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    coll.objects.link(ob)
    return ob


def union(a, b, name):
    boolean(a, b, "UNION")
    a.name = a.data.name = name
    return a


def hard(ob, r=.0012, angle=38, seg=2):
    return panel_finish(ob, r, angle, seg)


def surf(ob, o, d):
    """First hit of a ray on an object: point and the normal facing the ray origin."""
    tree = ob if not hasattr(ob, "data") else bvh(ob)
    h = tree.ray_cast(Vector(o), Vector(d))
    if h[0] is None:
        raise RuntimeError("no hit on %s from %s" % (ob, o))
    n = h[1] if h[1].dot(Vector(d)) < 0 else -h[1]
    return h[0], n


# ================================================================= master shells and panel cuts
tick('master shells and panel cuts')
body = grid_mesh("_body", Gb, TMP, CLAY, SKIN)
cab = grid_mesh("_cab", Gc, TMP, CLAY, SKIN)
for y, r, z, x0 in ((0, ARCH_F, RF, .685), (WHEELBASE, ARCH_R, RR, .637)):
    for s, L in SIDES:
        cut(body, [(y + r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 192, endpoint=False)], *srt(s, x0, 1.2), "x")
FOOT = sym([(0, .02), (.33, .085), (.47, .22), (.535, .42), (.565, .60), (.63, .70), (.648, .97), (.645, 1.4), (.628, 1.65),
            (.575, 1.95), (.48, 2.25), (.375, 2.55), (.245, 2.9), (.085, 3.25), (0, 3.27)])
cut(body, FOOT, .5, 1.3, "z")

# windscreen outline in plan, straight from the cage: glass edge line C and the header
c3, iC = uc[3], vc[3]
edge = [tuple(p) for p in Gc[:c3 + 1:3, iC, :2]]
head = [tuple(p) for p in Gc[c3, VC:iC + 1:3, :2]]
SCREEN = sym([(0, -.30), (.62, -.30), (.62, edge[0][1] - .02)] + edge + head[::-1][1:])
glass = patch("Windshield", Gc, -.2, 1.0, -.0008, .0048, C["Glass"], GLASS)
cut(glass, offset_poly(SCREEN, -.0018), .5, 1.3, "z", "INTERSECT")
hard(glass, .0008)
seal = patch("WindshieldSeal", Gc, -.2, 1.0, .0006, .0022, C["Glass"], SEAL)
cut(seal, offset_poly(SCREEN, -.0004), .5, 1.3, "z", "INTERSECT")
inner = np.array(offset_poly(SCREEN, -.015))
inner[:, 1] = np.where(inner[:, 1] < -.2, inner[:, 1], inner[:, 1])
low = patch("_low", Gc, -.2, 1.0, .004, .012, TMP, SEAL)
cut(low, inner, .5, 1.3, "z", "INTERSECT")
boolean(seal, low, "DIFFERENCE")
finish(seal)
cut(cab, SCREEN, .5, 1.3, "z")

ring = [(.437 * math.cos(a), RF + .437 * math.sin(a)) for a in np.radians(np.linspace(-1.2, 29, 16))]
DOOR = ([(.607, .741), (.40, .560)] + ring[::-1] +
        [(.9, .326), (1.3, .344), (1.525, .3672), (1.592, .592), (1.588, .735), (1.54, .845), (1.47, .960), (1.38, 1.017),
         (1.2, 1.034), (1.03, 1.030), (.925, 1.002), (.80, .930)])
DOORr = round_poly(DOOR, .016, 4)
WIN = round_poly([(.70, .738), (.76, .815), (.90, .945), (1.00, .988), (1.20, 1.001), (1.32, .987), (1.39, .930), (1.475, .808), (1.10, .772)], .065, 9)
SILLP = CREASE + [(2.47, .448), (2.47, .02), (.30, .02), (.30, .314)]
BUMP = [(3.05, .478), (3.75, .540), (3.80, .54), (3.80, .02), (3.05, .02)]
fuel = .860

doors = {}
for s, L in SIDES:
    cut(body, offset_poly(SILLP, GAP / 2), *srt(s, .5, 1.2), "x")
    lo = split(body, DOORr, "x", *srt(s, .5, 1.2), "_dl", CLAY2)
    up = split(cab, DOORr, "x", *srt(s, .40, 1.2), "_du", CLAY2)
    g = patch("SideGlass_" + L, Gc, .5, 1.6, -.0012, .0038, C["Glass"], GLASS, s)
    cut(g, offset_poly(WIN, -.0018), *srt(s, .35, 1.2), "x", "INTERSECT")
    hard(g, .0006)
    sg = patch("SideGlassSeal_" + L, Gc, .5, 1.6, .0005, .002, C["Glass"], SEAL, s)
    cut(sg, offset_poly(WIN, -.0003), *srt(s, .35, 1.2), "x", "INTERSECT")
    cut(sg, offset_poly(WIN, -.011), *srt(s, .35, 1.2), "x")
    SL = round_poly([(1.03, .838), (1.345, .858), (1.325, .958), (1.055, .950)], .012, 4)
    sl = patch("SideWindowSlider_" + L, Gc, .5, 1.6, .0030, .0040, C["Glass"], TRIM, s)
    cut(sl, SL, *srt(s, .35, 1.2), "x", "INTERSECT")
    cut(sl, offset_poly(SL, -.007), *srt(s, .35, 1.2), "x")
    hard(sl, .0006)
    cut(up, WIN, *srt(s, .35, 1.2), "x")
    doors[L] = move(union(lo, up, "Door_" + L), B)
    b_ = split(body, BUMP, "x", *srt(s, .5, 1.2), "RearBumper_" + L, CLAY)
    move(b_, B)

ROOFCUT = sym([(0, .4), (1.0, .4), (1.0, 1.50), (.66, 1.555), (.60, 1.60), (.55, 1.79), (.415, 1.94), (.36, 1.975), (.17, 2.00), (.10, 2.32), (0, 2.40)][::-1])
tail = duplicate(cab, "_tail", TMP)
cut(tail, offset_poly(ROOFCUT, GAP / 2), .3, 1.4, "z")
cut(cab, offset_poly(ROOFCUT, -GAP / 2), .3, 1.4, "z", "INTERSECT")
roof = cab
roof.name = roof.data.name = "Roof"
move(roof, B)

# hood / fender seam runs exactly in the valley line D of the cage
iD = vb[4]
iy = lambda y: int(np.argmin(abs(Gb[:, iD, 1] - y)))
val = [tuple(p) for p in Gb[2:iy(.42):4, iD, :2]]
HOOD = sym([(0, -1.4), (.60, -1.4)] + val + [(.665, .55), (0, .55)])
val2 = [tuple(p + [.006, 0]) for p in Gb[iy(2.30):-1:4, iD, :2]]
LID = sym([(0, 1.0), (.70, 1.0), (.70, 1.63), (.685, 2.0)] + val2 + [(.592, 3.9), (0, 3.9)])
i0, i1 = iy(.35), iy(2.45)
under = lambda s, n: slab(n, Gb[i0:i1 + 1, vb[3]:vb[8] + 1] if s > 0 else Gb[i0:i1 + 1, 2 * VB - vb[8]:2 * VB - vb[3] + 1], .0036, .16, TMP)
for s in (1, -1):
    boolean(tail, cut(cut(under(s, "_u"), LID, .3, 1.3, "z"), FOOT, .3, 1.3, "z"), "DIFFERENCE")
    boolean(roof, cut(under(s, "_u"), FOOT, .3, 1.3, "z"), "DIFFERENCE")
hood = move(split(body, HOOD, "z", .2, 1.2, "FrontHood", CLAY), B)
lid = split(body, LID, "z", .3, 1.2, "_lid", CLAY)
lid = move(union(lid, tail, "RearHood"), B)
F = {}
for n, y0, y1 in (("FrontFender", -1.4, 1.0), ("RearFender", 1.0, 4.0)):
    for s, L in SIDES:
        f = duplicate(body, "%s_%s" % (n, L), B)
        x0, x1 = srt(s, .3, 1.3)
        cut(f, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -.1, 1.3, "z", "INTERSECT")
        F[n[0] + L] = f
OB.remove(body)

# ================================================================= sills with the air channel, skirts
tick('sills with the air channel, skirts')
S2, us, vs_ = crease_surface(SILL2, crease_u=SILL_CREASE_U, crease_v=SILL_CREASE_V, mirror=False, res_u=.010, res_v=.008, sig_u=.022, sig_v=.004)
for s, L in SIDES:
    G = S2 * np.array([s, 1, 1])
    sill = grid_mesh("Sill_" + L, G if s > 0 else G[:, ::-1], B, CLAY2, SKIN)
    cut(sill, [(.4405, 0), (3, 0), (3, .6), (.4405, .6)], *srt(s, .5, 1.3), "x", "INTERSECT")
    cut(sill, [(WHEELBASE + ARCH_R * math.cos(a), RR + ARCH_R * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 192, endpoint=False)], *srt(s, .5, 1.3), "x")
    cut(sill, round_poly([(2.178, .165), (2.200, .165), (2.214, .405), (2.192, .403)], .006, 3), *srt(s, .5, 1.3), "x")
    hard(sill, .0012, 30)
    prism("SillSlotBack_" + L, [(2.15, .12), (2.24, .12), (2.24, .42), (2.15, .42)], *srt(s, .935, .938), "x", B, DARK)
    # skirt: flat blade with a raised outer lip
    ys = np.linspace(.50, 2.20, 60)
    sec = [(.870, .098), (.955, .098), (.966, .101), (.970, .110), (.968, .122), (.963, .122), (.960, .112), (.952, .106), (.870, .106)]
    rg = []
    for y in ys:
        k = min(1, (y - .50) / .10, (2.20 - y) / .10)
        gr = max(0, (y - 1.6)) * .035
        rg.append([(s * (.870 + (x - .870) * (.55 + .45 * math.sqrt(max(0, k))) + gr * (x > .9)), y, z) for x, z in sec])
    hard(skin("SideSkirt_" + L, rg, C["Aero"], AERO), .0010, 50)
    for j, (y0, y1, x1) in enumerate(((.462, .590, .9635), (2.150, 2.305, .9985)), 1):
        bl = prism("SkirtBlock_%s%d" % (L, j), round_poly([(y0, .100), (y1, .100), (y1 - .004, .172), (y0 + .004, .178)], .008, 4), *srt(s, .90, x1), "x", C["Aero"], AERO)
        hard(bl, .003, 40, 3)

# ================================================================= hood outlets
tick('hood outlets')
foot = [q for q in Gb[:, vb[2]][::6] if -.452 < q[1] < -.055]      # follow the foot of the spine step exactly
VENT = [(q[0] + .006, q[1]) for q in foot] + [(.530, -.052), (.556, -.110), (.570, -.220), (.566, -.350)]
VENTr = round_poly(VENT, .012, 4)
for s, L in SIDES:
    v = flip([tuple(p) for p in VENTr], s)
    cut(hood, v, .35, .95, "z")
hard(hood, .0014, 34)
for s, L in SIDES:
    # duct: walls hang from the opening, the floor starts at the front edge and dives rearwards
    P = np.array(flip([tuple(p) for p in offset_poly(VENTr, .0035)], s))
    full = grid_mesh("_h", Gb[:iy(.6)], TMP, DARK, .001)
    fullb = bvh(full)
    rg = []
    for q, dz in ((1.0, .0035), (.985, .012), (.965, 1.0)):
        c = P.mean(0)
        r = []
        for x, y in P:
            z0 = surf(fullb, (x, y, 2), (0, 0, -1))[0].z
            depth = .012 + .115 * min(1, max(0, (-.045 - y) / .36)) ** 1.15
            sh = .055 * max(0, (-.20 - y) / .26) if dz > .5 else 0      # the floor runs on forward under the lip
            r.append((c[0] + (x - c[0]) * q, c[1] + (y - c[1]) * q - sh, z0 - (dz if dz < .5 else depth)))
        rg.append(r)
    OB.remove(full)
    duct = skin("HoodDuct_" + L, rg, B, AERO, cap=False)
    bm = bmesh.new(); bm.from_mesh(duct.data)
    bmesh.ops.contextual_create(bm, geom=[e for e in bm.edges if e.is_boundary and all(min((v.co - Vector(p)).length for p in rg[2]) < 1e-4 for v in e.verts)])
    bmesh.ops.solidify(bm, geom=bm.faces, thickness=.002)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(duct.data); bm.free(); finish(duct, True, 40)

# carbon tongue with the oval badge
TG = sym([(0, -.392), (.018, -.375), (.037, -.330), (.052, -.265), (.058, -.200), (.057, -.150), (.045, -.128), (0, -.122)])
tg = patch("BadgeTongue", Gb, -.45, -.05, .0040, .0040, B, AERO)
cut(tg, round_poly(TG, .006, 3), .4, 1.0, "z", "INTERSECT")
hard(tg, .0012)
p, n = surf(tg, (0, -.215, 2), (0, 0, -1))
bd = revolve("Badge", [(0, -.001), (.0385, -.001), (.0400, .0008), (.0385, .0028), (.0350, .0034), (.0340, .0024), (0, .0030)], B, METAL, 64, closed=False)
bd.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y"))
bd.data.transform(Matrix.Diagonal((1.0, .62, 1, 1)))
bd.matrix_world = frame_on(p, n)

# ================================================================= front fenders: flares, louvres, headlights
tick('front fenders: flares, louvres, headlights')
for s, L in SIDES:
    f = F["FL" if s > 0 else "FR"]
    # louvre oval
    oc, oa, ob_ = np.array((s * .785, .163)), .236, .096
    oval = lambda k: [(oc[0] + ob_ * k(1) * math.cos(a) * (1 - .22 * math.sin(a)), oc[1] + oa * k(0) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 72, endpoint=False)]
    base = patch("_base", Gb, -.75, .55, 0, .001, TMP, DARK, s)
    baseb = bvh(base)
    cut(f, oval(lambda i: 1), .55, .95, "z")
    rim = patch("FenderVentRim_" + L, Gb, -.3, .6, .0035, .0060, B, CLAY, s)
    cut(rim, oval(lambda i: 1.045 if i == 0 else 1.10), .55, .95, "z", "INTERSECT")
    cut(rim, oval(lambda i: .985 if i == 0 else .96), .55, .95, "z")
    hard(rim, .0018, 40, 3)
    vs, fs = [], []
    for y in np.arange(-.060, .372, .0465):
        t = (y + .012 - oc[1]) / oa
        hw = ob_ * .97 * math.sqrt(max(.02, 1 - t * t))
        g = []
        for yy, dz in ((y, .001), (y + .058, .030)):
            row = []
            t2 = min(.985, abs((yy - oc[1]) / oa))
            h2 = min(hw * 1.15, ob_ * .99 * math.sqrt(1 - t2 * t2))
            for q in np.linspace(-1, 1, 9):
                x = oc[0] + q * h2 * (1 - .22 * (yy - oc[1]) / oa * 1)
                z = surf(baseb, (x, yy, 2), (0, 0, -1))[0].z
                row.append((x, yy, z - dz - .010 * (1 - q * q) * 0))
            g.append(row)
        g = np.array(g if s > 0 else [r[::-1] for r in g])
        o = grid_mesh("_sl", np.stack([g[0] + (g[1] - g[0]) * k for k in np.linspace(0, 1, 6)]), TMP, AERO, .0022)
        fs.append(o)
    lv = move(join(fs, "FenderLouvres_" + L), B)
    fl = patch("FenderVentWell_" + L, Gb, -.3, .6, -.050, .002, B, DARK, s)
    cut(fl, oval(lambda i: 1.0), .4, .95, "z", "INTERSECT")

    # headlights: two almond openings, bucket, projector, clear cover
    ns = [surf(baseb, (s * x, y, 2), (0, 0, -1))[1] for x, y in ((.76, -.44), (.66, -.50), (.75, -.60), (.66, -.62), (.70, -.54))]
    nm = sum(ns, Vector()).normalized()
    clearc, bezels = [], []
    for j, (x, y) in enumerate(((.752, -.517), (.655, -.566)), 1):
        c0, _ = surf(baseb, (s * x, y, 2), (0, 0, -1))
        t = Vector((s * .15, 1, 0)); t = (t - nm * nm.dot(t)).normalized()
        b = nm.cross(t)

        def alm(g, dn, k=1.0, n=72):
            out = []
            for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
                u = math.cos(a)
                w = math.copysign(abs(math.sin(a)) ** 1.25, math.sin(a)) * (1 - .10 * u)
                out.append(tuple(c0 + t * ((.128 * k + g) * u) + b * ((.0365 * k + g) * w) + nm * dn))
            return out
        boolean(f, skin("_a", [alm(0, .06), alm(0, -.06)], TMP, DARK), "DIFFERENCE")
        cv = patch("HeadlightGlass_%s%d" % (L, j), Gb, -.9, -.2, .0010, .0022, C["Lights"], CLEAR, s)
        boolean(cv, skin("_a", [alm(-.0016, .06), alm(-.0016, -.06)], TMP, DARK), "INTERSECT")
        hard(cv, .0005)
        # bucket follows the opening, 3 mm below the cover, and narrows downwards
        rim_pts = []
        for q in alm(-.0008, 0):
            v = Vector(q)
            h = baseb.ray_cast(v + nm * .1, -nm)
            rim_pts.append(h[0] if h[0] else v)
        c1 = sum(rim_pts, Vector()) / len(rim_pts)
        rows = []
        for dn, k in ((.0005, 1.0), (-.006, .985), (-.020, .93), (-.040, .84), (-.052, .60), (-.056, .0)):
            rows.append([tuple(c1 + (p - c1) * k + nm * dn) for p in rim_pts])
        rows += [[tuple(Vector(q) - nm * .002 + (Vector(q) - c1) * .01) for q in r] for r in rows[::-1]] + [rows[0]]
        bk = skin("HeadlightBucket_%s%d" % (L, j), rows, C["Lights"], AERO, cap=False)
        weld(bk)
        # projector: barrel, bezel ring and domed lens aimed forward and slightly up
        aim = (Vector((0, -1, 0)) * .50 + nm * .87).normalized()
        pc = c0 - t * .012 - nm * .0265
        pr = [(0, -.018), (.0190, -.018), (.0220, -.006), (.0232, .005), (.0214, .0075), (.0196, .005), (.0188, .000), (0, .000)]
        o = revolve("HeadlightProjector_%s%d" % (L, j), pr, C["Lights"], METAL, 48, closed=False)
        o.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); o.matrix_world = frame_on(pc, aim, (0, 0, 1))
        ln = [(0, .0120), (.0052, .0116), (.0105, .0100), (.0148, .0070), (.0178, .0030), (.0184, .001), (0, .001)]
        o = revolve("Headlight_%s%d" % (L, j), ln, C["Lights"], CLEAR, 48, closed=False)
        o.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); o.matrix_world = frame_on(pc, aim, (0, 0, 1))
    OB.remove(base)
    hard(f, .0012)

    # bolted wheel-arch band
    fl = patch("FrontArchFlare_" + L, Gb, -.62, .52, .0068, .0062, B, CLAY, s)
    circ = lambda r, n=192: [(r * math.cos(a), RF + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
    band = [((.424 - .034 * max(0, math.sin(a)) ** 3) * math.cos(a), RF + (.424 - .034 * max(0, math.sin(a)) ** 3) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 192, endpoint=False)]
    cut(fl, band, *srt(s, .70, 1.2), "x", "INTERSECT")
    cut(fl, circ(ARCH_F - .002), *srt(s, .5, 1.2), "x")
    cut(fl, [(-1, .108), (1, .108), (1, 1.2), (-1, 1.2)], *srt(s, .5, 1.2), "x", "INTERSECT")
    hard(fl, .0020, 40, 3)
    pl = []
    for a in np.radians(np.arange(-14, 200, 21.0)):
        r = .408 - .030 * max(0, math.sin(a)) ** 3
        h = bvh(fl).ray_cast(Vector((s * 1.2, r * math.cos(a), RF + r * math.sin(a))), Vector((-s, 0, 0)))
        if h[0] and RF + r * math.sin(a) > .13:
            pl.append((h[0], h[1] if h[1].x * s > 0 else -h[1]))
    bolts("Fasteners_FrontArch_" + L, pl, B, METAL, .0048, .0022)

# ================================================================= rear fenders, scoops, tail lights
tick('rear fenders, scoops, tail lights')
row = Gb[-1, VB:]                                # rear edge of the body skin, x > 0
RZ, RA, RH = .5095, .785, .0905
ring_pt = lambda t: np.array([RA * math.copysign(abs(math.cos(t)) ** .92, math.cos(t)), RZ + RH * math.copysign(abs(math.sin(t)) ** 1.12, math.sin(t))])
ring_y = lambda x: 3.690 - .118 * min(1.12, abs(x / RA)) ** 2.4
ZBOT = .299
ol = [np.array((x, y, z)) for x, y, z in row if z > ZBOT]
ol = [q - np.array([.0062 * min(1, max(0, (q[0] - .55) / .2)), .009, .0062]) for q in ol] + [np.array((x, 3.566, ZBOT)) for x in np.linspace(ol[-1][0] - .006, 0, 24)]


def outline(x, z):
    """Point where the ray from the ring centre through (x, z) leaves the tail outline."""
    d = np.array([x, z - RZ]); d /= np.linalg.norm(d)
    best = None
    for a, b in zip(ol[:-1], ol[1:]):
        A, E = np.array([a[0], a[2] - RZ]), np.array([b[0] - a[0], b[2] - a[2]])
        den = d[0] * E[1] - d[1] * E[0]
        if abs(den) < 1e-12: continue
        t = (A[0] * E[1] - A[1] * E[0]) / den
        u = (A[0] * d[1] - A[1] * d[0]) / den
        if -1e-6 <= u <= 1 + 1e-6 and t > 0 and (best is None or t > best[0]): best = (t, a + (b - a) * u)
    return best[1]


g = []
dense = np.array([ring_pt(a) for a in np.linspace(math.pi / 2, 2.5 * math.pi, 4001)])
arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(dense, axis=0), axis=1))])
for a in np.linspace(0, arc[-1], 241):           # even spacing, seam at the top centre
    p = np.array([np.interp(a, arc, dense[:, 0]), np.interp(a, arc, dense[:, 1])])
    k = np.array([p[0] * 1.0, RZ + (p[1] - RZ)])
    q = outline(max(abs(p[0]), 1e-4), p[1]) * np.array([math.copysign(1, p[0]), 1, 1])
    r0 = np.array([p[0] * .99, ring_y(p[0]) - .030, RZ + (p[1] - RZ) * .99])
    if np.hypot(q[0], q[2] - RZ) < np.hypot(r0[0], r0[2] - RZ) + .004:
        q = np.array([r0[0] * 1.006, min(q[1], r0[1]), RZ + (r0[2] - RZ) * 1.04])
    g.append([r0 + (q - r0) * np.array([t, t ** 1.0, t]) - np.array([0, .016 * math.sin(math.pi * t) * min(1, np.linalg.norm(q - r0) / .12), 0]) for t in np.linspace(0, 1, 16)])
fascia = grid_mesh("RearFascia", np.array(g)[::-1], B, CLAY, .004)
weld(fascia)
PK = [(.275, .384), (.335, .312), (.846, .312), (.866, .462), (.75, .440), (.60, .404), (.44, .387)]
PKr = round_poly(PK, .014, 5)
for s, L in SIDES:
    cut(fascia, flip([tuple(p) for p in offset_poly(PKr, -.0015)], s), 3.3, 3.9, "y")
cut(fascia, round_poly([(-.258, .305), (.258, .305), (.212, .380), (-.212, .380)], .012, 4), 3.3, 3.9, "y")
hard(fascia, .0015, 40)
fasb = bvh(fascia)


def tail_y(x, z, dflt):
    h = fasb.ray_cast(Vector((x, 4.2, z)), Vector((0, -1, 0)))[0]
    return h.y if h is not None else dflt


E0, E1 = vb[5], vb[12]
yend = lambda x: float(np.interp(abs(x), row[:, 0][:E1 - VB], row[:, 1][:E1 - VB]))
for s, L in SIDES:
    f = F["RL" if s > 0 else "RR"]
    side = [(3.533, .75), (3.549, .545), (3.80, .545), (3.80, .75)]
    top_ = split(f, side, "x", *srt(s, .612, 1.2), "_tl", RED, .002)
    pts = [(x, z) for x, y, z in row[E0 - VB - 6:] if z > .5465 and x > .614]
    pts = [p for i, p in enumerate(pts) if i % 2 == 0 or i == len(pts) - 1]
    def band(d0, d1):
        P = np.array(pts)
        T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
        N = np.stack([T[:, 1], -T[:, 0]], 1)      # pointing into the car
        if N[len(N) // 2, 1] > 0: N = -N
        return P + N * d0, P + N * d1
    def lens(name, d0, d1, dy, mat, a=0, b=None):
        A, B_ = band(d0, d1)
        A, B_ = A[a:b], B_[a:b]
        poly = [tuple(p) for p in A] + [tuple(p) for p in B_[::-1]]
        o = prism(name, flip(poly, s), 0, 1, "y", C["Lights"], mat)
        for v in o.data.vertices:
            ye = max(tail_y(v.co.x, v.co.z, 0), yend(v.co.x) - .010)
            v.co.y = ye + dy - (0 if v.co.y > .5 else .024)
        recalc(o)
        return hard(o, .0015, 40, 3)
    red = lens("_red", .0052, .036, .0065, RED)
    move(top_, C["Lights"]); hard(top_, .0010)
    tl = join([top_, red], "TailLight_" + L)
    m = len(pts)
    lens("TailLightAmber_" + L, .0375, .104, .0045, AMBER, 1, int(m * .80))
    c, n = surf(f, (s * .780, 2.25, 2), (0, 0, -1))
    # snorkel: pointed arch at the mouth, fading into the fender
    prof = curve([(-1, -.10, 0), (-1, .12, 0), (-.93, .36, 0), (-.76, .62, 0), (-.46, .85, 0), (-.17, .97, 0), (0, 1, 0), (.17, .97, 0), (.46, .85, 0), (.76, .62, 0), (.93, .36, 0), (1, .12, 0), (1, -.10, 0)], 41)[:, :2]
    lens_ = curve([(2.090, .047, .147), (2.13, .049, .150), (2.20, .049, .143), (2.28, .044, .120), (2.36, .034, .086), (2.43, .021, .050), (2.49, .006, .012)], 26)
    fb = bvh(f)
    rg = []
    for y, wd, h in lens_:
        z0 = fb.ray_cast(Vector((s * .775, y, 2)), Vector((0, 0, -1)))[0].z - .006
        rg.append([(s * .775 + wd * px, y + (.030 * pz if y < 2.10 else .030 * pz * max(0, 1 - (y - 2.09) / .12)), z0 + h * pz) for px, pz in prof])
    sn = skin("FenderScoop_" + L, rg, B, CLAY)
    c0 = np.array(rg[0]).mean(0)
    sh = lambda k, dy: [(c0[0] + (x - c0[0]) * k, y + dy, c0[2] + (z - c0[2]) * k) for x, y, z in rg[0]]
    boolean(sn, skin("_s", [sh(.90, -.02), sh(.90, .0), sh(.84, .11)], TMP, DARK), "DIFFERENCE")
    hard(sn, .0010, 45)
    skin("FenderScoopThroat_" + L, [sh(.835, .106), sh(.835, .108)], B, DARK)
    a, b = sh(1.012, -.0015), sh(.90, -.0015)
    skin("FenderScoopRing_" + L, [a, sh(1.012, .0025), sh(.90, .0025), b, a], B, TRIM, cap=False)
    weld(OB["FenderScoopRing_" + L])
    # door handle pocket straddles the shutline
    dl = doors[L]
    pz = Vector((s * .966, 1.602, .640))
    for o in (dl, f):
        boolean(o, ellipsoid("_h", pz, (.024, .017, .050), TMP, DARK), "DIFFERENCE")
    pk = ellipsoid("DoorHandlePocket_" + L, pz, (.0255, .0185, .0515), B, DARK)
    x0, x1 = srt(s, .90, .9595)
    cut(pk, [(x0, 1.5), (x1, 1.5), (x1, 1.7), (x0, 1.7)], .5, .8, "z", "INTERSECT")
    prism("DoorHandle_" + L, round_poly([(1.593, .612), (1.601, .612), (1.601, .668), (1.593, .668)], .003, 3), *srt(s, .938, .958), "x", B, METAL)
    hard(f, .0012); hard(dl, .0012); hard(OB["RearBumper_" + L], .0012)
    # small lip round the rear arch
    fl = patch("RearArchLip_" + L, Gb, 2.2, 3.3, .0015, .0040, B, CLAY, s)
    circ = lambda r, n=192: [(WHEELBASE + r * math.cos(a), RR + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
    cut(fl, circ(ARCH_R + .016), *srt(s, .80, 1.2), "x", "INTERSECT")
    cut(fl, circ(ARCH_R - .0015), *srt(s, .5, 1.2), "x")
    cut(fl, [(2, .455), (3.5, .485), (3.5, 1.2), (2, 1.2)], *srt(s, .5, 1.2), "x", "INTERSECT")
    hard(fl, .0014, 40, 2)
    # corner post closing the shell at the back and the flick on the bumper side
    P = [(x, z) for x, y, z in row[vb[11] - VB:]]
    pp = [(x - .0052, z) for x, z in P] + [(x - .042, z) for x, z in P[::-1]]
    cp = prism("RearCornerPost_" + L, flip(pp, s), 0, 1, "y", B, AERO)
    for v in cp.data.vertices:
        v.co.y = 3.566 - (.05 if v.co.y < .5 else 0)
    recalc(cp); hard(cp, .0015)
    bb = bvh(OB["RearBumper_" + L])
    rg = []
    for y, z1, z0, w in ((3.195, .268, .255, .001), (3.26, .279, .225, .008), (3.36, .291, .196, .018), (3.47, .303, .176, .027), (3.562, .312, .166, .034)):
        X = []
        for z in (z1, z0):
            q = bb.ray_cast(Vector((s * 1.3, y, z)), Vector((-s, 0, 0)))[0]
            X.append(abs(q.x) if q else X[-1] if X else .95)
        o1, o0 = min(1.0062, X[0] + w), min(1.0062, X[1] + w * .75)
        t = .0045
        rg.append([(s * x, y, z) for x, z in ((X[0] - .004, z1), (o1, z1), (o0, z0), (o0 - t, z0), (o1 - t, z1 - t), (X[0] - .004, z1 - t))])
    hard(skin("RearFlick_" + L, rg, C["Aero"], AERO), .0010, 40)

# ================================================================= roof: scoop, inlets, fuel fillers
tick('roof: scoop, inlets, fuel fillers')
for s, L in SIDES:
    tri = round_poly(flip([(.215, 1.635), (.338, 1.635), (.300, 1.80), (.279, 1.868), (.258, 1.80)], s), .010, 4)
    cut(roof, tri, .8, 1.2, "z")
    d = patch("RoofInletWell_" + L, Gc, 1.5, 2.0, -.020, .002, B, DARK)
    cut(d, offset_poly(tri, .004), .7, 1.2, "z", "INTERSECT")
hard(roof, .0012)
hard(lid, .0012)
for s, L in SIDES:
    p, n = surf(roof, (s * 1.0, 1.674, fuel), (-s, 0, 0))
    o = revolve("FuelFiller_" + L, [(.024, -.012), (.024, .0010), (.0275, .0030), (.040, .0030), (.0455, .0018), (.0465, -.002), (.0465, -.012)], B, METAL, 72)
    o.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); M = frame_on(p, n, (0, 0, 1)); o.matrix_world = M
    q = revolve("FuelFillerCap_" + L, [(0, -.010), (.0242, -.010), (.0242, -.007), (0, -.006)], B, SEAL, 48, closed=False)
    q.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); q.matrix_world = M
    bolts("Fasteners_Fuel_" + L, [(M @ Vector((.034 * math.cos(a), .034 * math.sin(a), .0028)), n) for a in np.linspace(0, 2 * math.pi, 7, endpoint=False)], B, METAL, .0036, .0012)


def scoop_ring(y, w, zt, zb, e, n=64):
    r = []
    for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
        c, s_ = math.cos(a), math.sin(a)
        r.append((w * math.copysign(abs(c) ** (2 / e), c), y, (zt + zb) / 2 + (zt - zb) / 2 * math.copysign(abs(s_) ** (2 / e), s_)))
    return r


sc = curve([(.815, .166, 1.1265, 1.0735, 1.75), (.90, .167, 1.134, 1.066, 1.9), (1.17, .165, 1.1405, 1.055, 2.4), (1.45, .162, 1.116, 1.035, 2.7),
            (1.85, .150, 1.036, .965, 2.7), (2.237, .118, .955, .88, 2.5), (2.34, .085, .920, .85, 2.3), (2.41, .030, .885, .835, 2)], 90)
scoop = skin("RoofScoop", [scoop_ring(*r) for r in sc], B, CLAY)
boolean(scoop, skin("_si", [scoop_ring(y, w, zt, zb, e) for y, w, zt, zb, e in
        ((.80, .1595, 1.1215, 1.0785, 1.75), (.815, .1595, 1.1215, 1.0785, 1.75), (.90, .157, 1.126, 1.076, 1.9), (1.10, .140, 1.128, 1.078, 2.3))], TMP, DARK), "DIFFERENCE")
hard(scoop, .0010, 50)
skin("RoofScoopThroat", [scoop_ring(1.092, .1395, 1.127, 1.079, 2.3), scoop_ring(1.095, .1395, 1.127, 1.079, 2.3)], B, DARK)
a, b = lambda y: scoop_ring(y, .1668, 1.1272, 1.0728, 1.75), lambda y: scoop_ring(y, .1592, 1.1212, 1.0788, 1.75)
skin("RoofScoopRing", [a(.8125), a(.8165), b(.8165), b(.8125), a(.8125)], B, TRIM, cap=False)
weld(OB["RoofScoopRing"])
hard(prism("RoofScoopPedestal", round_poly([(-.125, 1.045), (.125, 1.045), (.118, 1.085), (-.118, 1.085)], .01, 3), .862, 1.10, "y", B, SEAL), .002)

# ================================================================= nose: beak, ducts, grille, splitter, canards
tick('nose: beak, ducts, grille, splitter, canards')
ks = []
for y, z, w in curve([(-1.0555, .3800, .0515), (-1.048, .352, .050), (-1.018, .290, .0455), (-.965, .195, .037), (-.920, .1175, .030)], 16):
    ks.append([(-w * .8, -.79, z), (-w, y + .058, z), (-w * .94, y + .046, z), (-w * .50, y + .0215, z), (-w * .06, y + .0012, z), (0, y, z), (w * .06, y + .0012, z), (w * .50, y + .0215, z), (w * .94, y + .046, z), (w, y + .058, z), (w * .8, -.79, z)])
keel = skin("NoseKeel", ks, B, RED)
hard(keel, .0012, 34, 2)

SPLIT = [(0, NOSE_Y), (.20, -1.085), (.36, -1.030), (.56, -.950), (.70, -.890), (.80, -.825), (.885, -.725), (.935, -.59),
         (.955, -.42), (.955, -.350), (.62, -.350), (0, -.350)]
smooth_edge = [tuple(p) for p in curve([(x, y, 0) for x, y in SPLIT[:9]], 40)[:, :2]]
sp = prism("FrontSplitter", sym(smooth_edge + SPLIT[9:]), .098, .117, "z", C["Aero"], AERO)
hard(sp, .0055, 60, 4)


def mesh_grille(name, poly, y, pitch, wire, coll, mat, axis_slant=0):
    """Diamond mesh clipped to a polygon in the rear/front view."""
    P = np.array(poly)
    x0, z0 = P.min(0) - pitch; x1, z1 = P.max(0) + pitch
    vs, fs = [], []
    def bar(a, b):
        a, b = np.array(a), np.array(b)
        d = (b - a) / np.linalg.norm(b - a); n = np.array([-d[1], d[0]]) * wire / 2
        k = len(vs)
        for yy in (y, y + wire):
            vs.extend([(p[0], yy, p[1]) for p in (a - n, a + n, b + n, b - n)])
        fs.extend([(k, k + 1, k + 2, k + 3), (k + 7, k + 6, k + 5, k + 4), (k, k + 4, k + 5, k + 1), (k + 2, k + 6, k + 7, k + 3), (k + 1, k + 5, k + 6, k + 2), (k, k + 3, k + 7, k + 4)])
    H = z1 - z0
    def clip(a, b):
        ts = [0.0, 1.0]
        d = b - a
        for i in range(len(P)):
            p, q = P[i], P[(i + 1) % len(P)]
            e = q - p
            den = d[0] * e[1] - d[1] * e[0]
            if abs(den) < 1e-12: continue
            t = ((p[0] - a[0]) * e[1] - (p[1] - a[1]) * e[0]) / den
            u = ((p[0] - a[0]) * d[1] - (p[1] - a[1]) * d[0]) / den
            if 0 <= u <= 1 and 0 < t < 1: ts.append(t)
        ts.sort()
        for t0, t1 in zip(ts[:-1], ts[1:]):
            m = a + d * (t0 + t1) / 2
            ins = False
            for i in range(len(P)):
                p, q = P[i], P[i - 1]
                if (p[1] > m[1]) != (q[1] > m[1]) and m[0] < (q[0] - p[0]) * (m[1] - p[1]) / (q[1] - p[1]) + p[0]: ins = not ins
            if ins and t1 - t0 > 1e-4: bar(a + d * t0, a + d * t1)
    for g in np.arange(x0 - H, x1 + H, pitch):
        clip(np.array([g, z0]), np.array([g + H * .6, z1])); clip(np.array([g, z0]), np.array([g - H * .6, z1]))
    return new_obj(name, vs, fs, coll, mat, False)


GR = [(-.455, .125), (.455, .125), (.442, .352), (-.442, .352)]
mesh_grille("FrontGrille", GR, -.702, .013, .0022, B, AERO)
prism("FrontGrilleBack", GR, -.66, -.65, "y", B, DARK)
nosepan = [(-.62, .355), (.62, .355), (.60, .372), (-.60, .372)]
hard(prism("NoseUnderpan", [(-.60, -.90), (0, -1.00), (.60, -.90), (.60, -.66), (-.60, -.66)], .3525, .3565, "z", B, AERO), .001)
for s, L in SIDES:
    ol = [(.468, .117), (.490, .245), (.520, .274), (.700, .270), (.738, .252), (.830, .117)]
    o_ = round_poly(ol, .022, 6)
    i_ = offset_poly(o_, -.0125)
    fr = prism("FrontDuct_" + L, flip([tuple(p) for p in o_], s), 0, 1, "y", C["Aero"], AERO)
    boolean(fr, prism("_d", flip([tuple(p) for p in i_], s), -.2, .90, "y", TMP), "DIFFERENCE")
    for v in fr.data.vertices:
        t = (abs(v.co.x) - .468) / .362
        front = -.980 + .235 * max(0, t) ** 1.25 - (v.co.z - .117) * .10
        v.co.y = front if v.co.y < .02 else (-.70 if v.co.y > .95 else -.715)
    recalc(fr); hard(fr, .0040, 45, 3)
    prism("FrontDuctBack_" + L, flip([tuple(p) for p in offset_poly(o_, -.013)], s), -.722, -.716, "y", B, DARK)
    # canards: root on the bodywork, tips inside the 2014 mm width
    ff = bvh(F["FL" if s > 0 else "FR"])
    def root(y, z, dx=.004):
        h = ff.ray_cast(Vector((s * 1.3, y, z)), Vector((-s, 0, 0)))[0]
        return (h.x - s * dx, y, z)
    ry = [(-.66, .352), (-.58, .362), (-.50, .378), (-.435, .398)]
    inn = [(s * .500, -.925, .341), (s * .62, -.872, .341), (s * .73, -.800, .343)] + [root(y, z) for y, z in ry]
    out = [(s * .505, -.972, .336), (s * .68, -.935, .335), (s * .850, -.868, .337), (s * .950, -.760, .345), (s * .986, -.640, .362), (s * .997, -.530, .392), (s * .985, -.425, .432)]
    hard(blade("CanardUpper_" + L, inn, out, .0065, C["Aero"], AERO, 40, .4), .0010, 60)
    inn = [root(y, z) for y, z in ((-.655, .205), (-.58, .212), (-.50, .228), (-.425, .252))]
    out = [(s * .905, -.665, .200), (s * .972, -.590, .205), (s * .996, -.500, .226), (s * .990, -.405, .268)]
    hard(blade("CanardLower_" + L, inn, out, .0055, C["Aero"], AERO, 32, .4), .0010, 60)
hk = [(.290 + r * math.cos(a), -1.052 + r * math.sin(a)) for r in (.030,) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
hk_ = prism("TowHook_Front", hk, .1175, .1235, "z", B, RED)
cut(hk_, [(.290 + .019 * math.cos(a), -1.054 + .019 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)], .1, .14, "z")
hard(hk_, .0015)

# ================================================================= tail: ring, pockets, exhaust, diffuser
tick('tail: ring, pockets, exhaust, diffuser')
rings = []
for a in np.linspace(0, 2 * math.pi, 160, endpoint=False):
    c, s_ = math.cos(a), math.sin(a)
    e = ring_pt
    p = e(a)
    q = e(a + .02) - e(a - .02)
    n = np.array([q[1], -q[0]]) / max(np.linalg.norm(q), 1e-9)          # outward
    y0 = ring_y(p[0])
    thick = .020 + .006 * abs(s_)
    rings.append([(p[0] + n[0] * r * thick, y0 + dy, p[1] + n[1] * r * thick) for dy, r in ((-.085, -.05), (-.010, 0), (.004, -.12), (.010, -.42), (.006, -.80), (-.006, -1), (-.085, -.85))])
rings.append(rings[0])
rr_ = skin("RearRing", rings, B, CLAY, cap=False)
bm = bmesh.new(); bm.from_mesh(rr_.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(rr_.data); bm.free(); finish(rr_, True, 45)
el = [tuple(ring_pt(a) * np.array([.985, 1])) for a in np.linspace(0, 2 * math.pi, 96, endpoint=False)]
mesh_grille("RearGrille", el, 3.532, .016, .0024, B, AERO)
prism("RearGrilleBack", [(p[0] * 1.02, RZ + (p[1] - RZ) * 1.1) for p in el], 3.470, 3.475, "y", B, DARK)
prism("RearOpeningBack", [(-.585, .118), (.585, .118), (.585, .42), (-.585, .42)], 3.30, 3.305, "y", B, DARK)
for s, L in SIDES:
    pk = PKr
    p1 = [tuple(p) for p in pk]; p2 = [tuple(p) for p in offset_poly(pk, -.006)]
    fr = prism("RearPocketFrame_" + L, flip(p1, s), 3.500, 3.578, "y", B, CLAY)
    boolean(fr, prism("_d", flip(p2, s), 3.4, 3.7, "y", TMP), "DIFFERENCE")
    hard(fr, .0016, 45, 2)
    prism("RearPocketPanel_" + L, flip([tuple(p) for p in offset_poly(pk, -.004)], s), 3.505, 3.510, "y", B, AERO)
    for j, zc in ((1, .5395), (2, .4655)):
        prf = [(.0320, 0), (.0332, .0), (.0342, -.004), (.0342, -.26), (.0312, -.26), (.0312, -.004)]
        ex = revolve("Exhaust_%s%d" % (L, j), [(r, x) for r, x in prf], C["Mechanics"], METAL, 72)
        ex.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
        ex.location = (s * .0372, 3.735, zc)
        ib = revolve("ExhaustBore_%s%d" % (L, j), [(0, -.20), (.0311, -.20), (.0311, -.205), (0, -.205)], C["Mechanics"], DARK, 40)
        ib.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z")); ib.location = ex.location
hk = [(3.585 + .030 * math.cos(a), .345 + .030 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
h2 = prism("TowHook_Rear", hk, -.004, .004, "x", B, RED)
cut(h2, [(3.588 + .019 * math.cos(a), .345 + .019 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)], -.1, .1, "x")
hard(h2, .0015)

top_ = curve([(3.04, .103, 0), (3.20, .110, 0), (3.40, .143, 0), (3.58, .205, 0), (3.70, .270, 0), (3.742, .302, 0)], 40)[:, :2]
N = np.gradient(top_, axis=0); N = np.stack([-N[:, 1], N[:, 0]], 1); N /= np.linalg.norm(N, axis=1, keepdims=True)
dp = prism("DiffuserPlate", [tuple(p) for p in top_] + [tuple(p) for p in (top_ - N * .008)[::-1]], -.945, .945, "x", C["Aero"], AERO)
hard(dp, .0025, 40, 3)
for x in (.945, .773, .58, .326):
    for s, L in SIDES:
        k = x > .9
        z0 = .098
        prof = [(3.20 if k else 3.30, z0), (3.728, z0), (3.750, z0 + .018), (3.7545, .300)]
        lid_ = [(p[0], p[1] + (.004 if k else -.004)) for p in top_[::-1] if (3.20 if k else 3.30) < p[0] < 3.738]
        P = prof + lid_ + [(3.20 if k else 3.30, z0 + .006)]
        o = prism("DiffuserFence_%s_%03d" % (L, round(x * 1000)), P, *srt(s, x, x + (.007 if k else .005)), "x", C["Aero"], AERO)
        hard(o, .0015, 40)
hard(prism("Underfloor", sym([(0, -.60), (.60, -.60), (.60, .30), (.66, .45), (.90, .47), (.90, 2.36), (.62, 2.40), (.62, 3.10), (0, 3.10)]), .092, .101, "z", C["Aero"], AERO), .002)

for s, L in SIDES:                               # closing walls in front of and behind the wheels
    prism("FrontInnerPanel_" + L, flip([(.44, .12), (.875, .12), (.875, .50), (.60, .50), (.60, .40), (.44, .40)], s), -.402, -.398, "y", B, DARK)
    prism("RearInnerPanel_" + L, [(s * .56, .13), (s * .945, .13), (s * .945, .56), (s * .56, .56)], 3.205, 3.209, "y", B, DARK)

# ================================================================= rear wing assembly
tick('rear wing assembly')
def wing_el(name, y0, chord, z, ang, half, thick, camber, x0=None):
    sec = airfoil(chord, thick, camber, 40)
    ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    sec = np.stack([y0 + sec[:, 0] * ca - sec[:, 1] * sa, z + sec[:, 0] * sa + sec[:, 1] * ca], 1)
    return prism(name, sec, -half if x0 is None else x0, half, "x", C["Aero"], AERO, angle=60)


wing_el("RearWing_Main", 3.372, .135, .972, 4, .985, .16, .05)
flap = wing_el("RearWing_Flap", 3.500, .250, .990, 9, .9835, .10, .06)
set_origin(flap, (0, 3.515, .990))
zs = np.linspace(1.034, .572, 44)
yF = np.interp(zs, [.565, .70, .85, .95, 1.034][:], [3.415, 3.405, 3.395, 3.375, 3.362])
yR = curve([(1.034, 3.761, 0), (.985, 3.718, 0), (.935, 3.676, 0), (.88, 3.638, 0), (.815, 3.602, 0), (.74, 3.574, 0), (.655, 3.560, 0), (.565, 3.566, 0)], 200)
yR = np.interp(zs, yR[::-1, 0], yR[::-1, 1])
STY = curve([(.612, .058, .0065), (.70, .050, .006), (.82, .047, .006), (.976, .058, .006)], 24)
lidb = bvh(lid)
for s, L in SIDES:
    rf, bp_ = bvh(F["RL" if s > 0 else "RR"]), bvh(OB["RearBumper_" + L])
    tlb = bvh(OB["TailLight_" + L])
    g = np.zeros((len(zs), 26, 3))
    for i, z in enumerate(zs):
        t = max(0, min(1, (.92 - z) / .33))
        for j, q in enumerate(np.linspace(0, 1, 26)):
            y = yF[i] + (yR[i] - yF[i]) * q
            x = .9905 - .050 * t * t
            for tr in (rf, bp_, tlb):
                h = tr.ray_cast(Vector((s * 1.3, y, z)), Vector((-s, 0, 0)))
                if h[0] is not None: x = max(x, abs(h[0].x) + .0062)
            g[i, j] = (s * x, y, z)
    for j in range(26): g[:, j, 0] = _smooth_pinned(g[:, j, 0], 2)
    e = grid_mesh("WingEndplate_" + L, g if s > 0 else g[:, ::-1], C["Aero"], AERO, .0055)
    hard(e, .0018, 45, 3)
    pl = []
    for y, z in ((3.435, .600), (3.480, .592), (3.530, .590), (3.42, 1.012), (3.52, 1.010), (3.62, 1.012), (3.70, 1.018)):
        h = bvh(e).ray_cast(Vector((s * 1.3, y, z)), Vector((-s, 0, 0)))
        if h[0]: pl.append((h[0], h[1] if h[1].x * s > 0 else -h[1]))
    bolts("Fasteners_Endplate_" + L, pl, C["Aero"], METAL, .0055, .0024)
    # stays: lens section, swept, on a bolted foot
    x0 = s * .142
    rg = []
    for z, hc, ht in STY:
        yc = 3.435 + .010 * math.sin((z - .612) * 8.6)
        rg.append([(x0 + ht * math.copysign(abs(math.sin(a)) ** 1.0, math.sin(a)), yc + hc * math.cos(a), z) for a in np.linspace(0, 2 * math.pi, 32, endpoint=False)])
    skin("WingStay_" + L, rg, C["Aero"], AERO)
    zf = lidb.ray_cast(Vector((x0, 3.435, .9)), Vector((0, 0, -1)))[0].z
    ft = prism("WingStayFoot_" + L, [(x0 + .024 * math.sin(a), 3.435 + .080 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 48, endpoint=False)], zf - .002, zf + .006, "z", C["Aero"], AERO)
    hard(ft, .002)
    bolts("Fasteners_Stay_" + L, [(Vector((x0, y, zf + .0055)), Vector((0, 0, 1))) for y in (3.364, 3.506)], C["Aero"], METAL, .0055, .0022)
    hard(prism("DeckWingletPlate_" + L, round_poly([(3.460, .768), (3.640, .786), (3.634, .738), (3.463, .720)], .016, 6), *srt(s, .4705, .4755), "x", C["Aero"], AERO), .0018, 40, 3)
wing_el("DeckWinglet", 3.475, .145, .742, 8, .470, .10, .05)
FIN = [(2.18, .895), (2.34, .915), (2.55, .930), (2.75, .947), (3.0, .966), (3.25, .979), (3.262, .950), (3.40, .943), (3.40, .600), (2.90, .66), (2.55, .76), (2.25, .85)]
hard(prism("CentralFin", round_poly(FIN, .02, 5), -.0055, .0055, "x", C["Aero"], AERO), .004, 50, 4)

# ================================================================= mirrors, wiper, screen clips
tick('mirrors, wiper, screen clips')
for s, L in SIDES:
    f = F["FL" if s > 0 else "FR"]
    zb = surf(OB["FenderVentRim_" + L], (s * .880, .163, 2), (0, 0, -1))[0].z
    c = Vector((s * .772, .092, zb + .018))
    bs = revolve("MirrorBase_" + L, [(0, -.070), (.034, -.070), (.036, -.004), (.034, 0), (0, 0)], B, AERO, 56, closed=False)
    bs.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); bs.location = c
    cp = revolve("MirrorCap_" + L, [(0, -.001), (.030, -.001), (.031, .0015), (.0295, .004), (0, .0045)], B, METAL, 56, closed=False)
    cp.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); cp.location = c
    bolts("Fasteners_Mirror_" + L, [(c + Vector((.0225 * math.cos(a), .0225 * math.sin(a), .0040)), Vector((0, 0, 1))) for a in np.linspace(.3, 6.58, 7)[:-1]], B, METAL, .0032, .0010)
    path = curve([tuple(c + Vector((s * .012, .018, -.012))), (s * .820, .128, .790), (s * .868, .150, .842), (s * .905, .163, .872)], 20)
    tube("MirrorStalk_" + L, path, list(np.linspace(.0125, .0085, 20)), B, AERO, 20, ry=.0085)
    # housing: egg shape cut flat at the back, glass set 3 mm into the rim
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=32, radius=1)
    for v in bm.verts:
        x, y, z = v.co
        v.co = (x * .096 * (1 - .10 * z), y * (.105 if y < 0 else .060), z * .044 * (1 - .18 * x * s))
    me = bpy.data.meshes.new("Mirror_" + L); bm.to_mesh(me); bm.free()
    m = OB.new("Mirror_" + L, me); B.objects.link(m); me.materials.append(AERO)
    cut(m, [(-1, -1), (1, -1), (1, .022), (-1, .022)], -1, 1, "z", "INTERSECT")
    eg = lambda k: [(k * .0885 * math.cos(a), k * .0405 * math.sin(a) * (1 - .18 * s * math.cos(a))) for a in np.linspace(0, 2 * math.pi, 64, endpoint=False)]
    cut(m, eg(.955), .016, .1, "y")
    hard(m, .0014, 45, 3)
    gl = prism("MirrorGlass_" + L, eg(.945), .0165, .0185, "y", C["Glass"], METAL)
    M = Matrix.Translation(Vector((s * .944, .178, .888))) @ Matrix.Rotation(math.radians(-8 * s), 4, "Z") @ Matrix.Rotation(math.radians(6 * s), 4, "Y")
    m.matrix_world = M; gl.matrix_world = M

gb = bvh(glass)
def scr(x, y, h):
    q, n = gb.ray_cast(Vector((x, y, 2)), Vector((0, 0, -1)))[:2]
    n = n if n.z > 0 else -n
    return q + n * h
bl = [scr(x, y, .0065) for x, y in curve([(-.035, -.020, 0), (-.25, .055, 0), (-.47, .195, 0)], 20)[:, :2]]
rub = tube("WiperRubber", [tuple(p - Vector((0, 0, .003))) for p in bl], .0032, B, SEAL, 8)
fr = tube("WiperBlade", [tuple(p + Vector((0, 0, .006))) for p in bl], .0060, B, AERO, 12, ry=.0085)
mid = bl[10] + Vector((0, 0, .018))
pv = Vector((.012, -.098, .690))
tube("WiperArm", curve([tuple(pv + Vector((0, 0, .010))), tuple((pv * 2 + mid) / 3 + Vector((0, 0, .022))), tuple(mid)], 14), list(np.linspace(.0095, .0055, 14)), B, AERO, 12, ry=.006)
pvt = revolve("WiperPivot", [(0, -.040), (.014, -.040), (.0145, .014), (.012, .017), (0, .017)], B, AERO, 32, closed=False)
pvt.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); pvt.location = pv
cl = []
for x_, y_ in [Gc[int(c3 * t), iC, :2] for t in (.12, .50, .86)] + [Gc[c3, vc[1], :2]]:
    for s in (1, -1):
        p0 = np.array((s * x_, y_))
        q = gb.ray_cast(Vector((p0[0] * .972, p0[1] - .004, 2)), Vector((0, 0, -1)))
        if q[0] is None: continue
        n = q[1] if q[1].z > 0 else -q[1]
        cl.append((q[0], n))
o = []
for p, n in cl:
    b_ = prism("_cl", round_poly([(-.010, -.008), (.010, -.008), (.010, .008), (-.010, .008)], .003, 3), -.001, .006, "z", TMP, SEAL)
    b_.data.transform(frame_on(p, n)); hard(b_, .0012); o.append(b_)
move(join(o, "WindshieldClips"), C["Glass"])

# quarter-turn fasteners shown on the drawing next to the door cuts
for s, L in SIDES:
    q = []
    for o, x, y in ((F["RL" if s > 0 else "RR"], .775, 1.690), (F["FL" if s > 0 else "FR"], .800, .452)):
        h = bvh(o).ray_cast(Vector((s * x, y, 2)), Vector((0, 0, -1)))
        if h[0]: q.append((h[0], h[1] if h[1].z > 0 else -h[1]))
    bolts("Fasteners_Clam_" + L, q, B, METAL, .011, .0022)

# ================================================================= monocoque
tick('monocoque')
IN = C["Interior"]
def tub(y, w, sill):
    a = [(0, .1035), (w * .97, .1035), (w, .125), (w, sill), (w - .02, sill + .012), (w - .135, sill + .012), (w - .160, sill - .010), (w - .185, .150), (w - .205, .134), (0, .134)]
    return [(x, y, z) for x, z in a] + [(-x, y, z) for x, z in a[::-1] if x > 0]
R = [(-.13, .56, .24), (.10, .60, .27), (.36, .635, .285), (.43, .70, .285), (.50, .835, .286), (.80, .842, .286), (1.05, .842, .288), (1.40, .846, .300), (1.62, .852, .305)]
hard(skin("Monocoque_Tub", [tub(*r) for r in curve(R, 60)], IN, AERO, angle=40), .003, 40, 2)
cr = Gc[int(np.argmin(abs(Gc[:, VC, 1] - 1.612))), VC:]
top = [(x * .985, z - .012) for x, y, z in cr[:vc[5]:3]]
hard(prism("Monocoque_RearBulkhead", sym([(0, .134), (.66, .134), (.70, .30), (.70, .62)] + top[::-1][:-1] + [(0, top[0][1])]), 1.600, 1.614, "y", IN, AERO), .002)
hard(prism("Monocoque_FrontBulkhead", sym([(0, .134), (.38, .134), (.42, .24), (.42, .50), (.36, .575), (0, .600)]), -.128, -.114, "y", IN, AERO), .002)
sc_ = [Vector(p) for p in Gc[0, :, :]][::4]
rg = []
for p in sc_:
    rg.append([(p.x, p.y - .006, p.z - .008), (p.x * .985, p.y + .020, p.z - .011), (p.x * .97, p.y + .050, p.z - .060), (p.x * .97, p.y + .045, p.z - .063), (p.x * .985, p.y + .014, p.z - .015), (p.x, p.y - .006, p.z - .012)])
skin("Monocoque_Scuttle", rg, IN, AERO)
prism("CentreTunnel", round_poly([(-.11, .134), (.11, .134), (.085, .36), (-.085, .36)], .02, 4), .30, 1.60, "y", IN, AERO)

# ================================================================= pivots, hierarchy
tick('pivots, hierarchy')
for L, s in (("L", 1), ("R", -1)):
    piv = (s * .86, .50, .50)
    for n in ("Door_", "SideGlass_", "SideGlassSeal_", "SideWindowSlider_"):
        set_origin(OB[n + L], piv)
set_origin(hood, (0, -1.00, .34)); set_origin(lid, (0, 3.55, .56))
bpy.context.view_layer.update()
root = OB["ZONDA_ROOT"]


def reparent(child, parent):
    c, p = OB[child], OB[parent]
    bpy.context.view_layer.update()
    mw = c.matrix_world.copy()
    c.parent = p
    c.matrix_parent_inverse = p.matrix_world.inverted()
    c.matrix_world = mw


PAR = {"FrontHood": ["HoodDuct_L", "HoodDuct_R", "BadgeTongue"], "BadgeTongue": ["Badge"], "Roof": ["RoofScoop", "RoofScoopRing", "RoofScoopThroat", "RoofScoopPedestal"],
       "RoofScoop": [], "WiperArm": ["WiperBlade", "WiperRubber"], "RearWing_Main": ["RearWing_Flap"], "RearHood": ["CentralFin"], "Windshield": ["WindshieldSeal", "WindshieldClips"]}
for L in "LR":
    PAR["Door_" + L] = ["SideGlass_" + L, "DoorHandle_" + L]
    PAR["SideGlass_" + L] = ["SideGlassSeal_" + L, "SideWindowSlider_" + L]
    PAR["Roof"] += [n + L for n in ("RoofInletWell_", "FuelFiller_")]
    PAR["FuelFiller_" + L] = ["FuelFillerCap_" + L, "Fasteners_Fuel_" + L]
    PAR["FrontFender_" + L] = [n + L for n in ("FenderVentRim_", "FenderLouvres_", "FenderVentWell_", "FrontArchFlare_", "MirrorBase_", "Fasteners_Clam_")] + \
        ["%s_%s%s" % (n, L, j) for j in "12" for n in ("HeadlightBucket", "HeadlightGlass", "HeadlightProjector")]
    PAR["FrontArchFlare_" + L] = ["Fasteners_FrontArch_" + L]
    for j in "12": PAR["HeadlightProjector_%s%s" % (L, j)] = ["Headlight_%s%s" % (L, j)]
    PAR["MirrorBase_" + L] = ["MirrorCap_" + L, "Fasteners_Mirror_" + L, "MirrorStalk_" + L]
    PAR["MirrorStalk_" + L] = ["Mirror_" + L]; PAR["Mirror_" + L] = ["MirrorGlass_" + L]
    PAR["RearFender_" + L] = [n + L for n in ("FenderScoop_", "TailLight_", "TailLightAmber_", "RearArchLip_", "DoorHandlePocket_")]
    PAR["FenderScoop_" + L] = ["FenderScoopRing_" + L, "FenderScoopThroat_" + L]
    PAR["WingEndplate_" + L] = ["Fasteners_Endplate_" + L]
    PAR["WingStay_" + L] = ["WingStayFoot_" + L, "Fasteners_Stay_" + L]
    PAR["Sill_" + L] = ["SillSlotBack_" + L, "SideSkirt_" + L, "SkirtBlock_%s1" % L, "SkirtBlock_%s2" % L]
    PAR["RearBumper_" + L] = ["RearFlick_" + L, "RearCornerPost_" + L, "RearInnerPanel_" + L]
for p, cs in PAR.items():
    for c in cs: reparent(c, p)
for o in CAR.all_objects:
    if o is not root and o.parent is None: reparent(o.name, root.name)
if len(TMP.objects): print("LEFT IN TMP", [o.name for o in TMP.objects])
bpy.data.collections.remove(TMP)
for o in CAR.all_objects:                        # last holes: poles of lathed parts, slivers after bevels
    if o.type != "MESH": continue
    bm = bmesh.new(); bm.from_mesh(o.data)
    k = sum(not e.is_manifold for e in bm.edges)
    if k:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
        heal(bm); bm.to_mesh(o.data); o.data.update()
    bm.free()
bpy.data.orphans_purge(do_recursive=True)

exec(open(os.path.join(HERE, "checks.py")).read())
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT), compress=True)
