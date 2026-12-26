"""Stage 1: blockout. Correct proportions, every part already its own object."""
import math
import os
import sys
import bpy
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from zlib_geo import *   # noqa: E402,F403
from spec import *       # noqa: E402,F403

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "zonda_v01_blockout.blend")
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
S.unit_settings.system = "METRIC"

CAR = collection("ZONDA")
C = {n: collection(n, CAR) for n in ("Body", "Glass", "Aero", "Lights", "Wheels", "Mechanics", "Interior")}
TMP = collection("_tmp")
CLAY = material("BLK_Body", (.30, .31, .33), .38)
CLAY2 = material("BLK_Doors", (.24, .27, .33), .38)
AERO = material("BLK_Aero", (.10, .10, .11), .4)
DARK = material("BLK_Opening", (.006, .006, .007), .8)
GLASS = material("BLK_Glass", (.45, .55, .62), .02, trans=.92)
TYRE = material("BLK_Tyre", (.018, .018, .018), .8)
RIM = material("BLK_Rim", (.07, .07, .075), .35, .6)
YEL = material("BLK_Yellow", (.75, .45, .02), .5)
RED = material("BLK_Red", (.55, .015, .012), .4)
METAL = material("BLK_Metal", (.55, .55, .56), .3, 1)
SEAT = material("BLK_Interior", (.12, .05, .045), .7)
LAMP = material("BLK_Lamp", (.8, .82, .85), .1, .3)

# ================================================================= master surfaces
Gb, ub, vb = feature_surface(BODY)
Gc, uc, vc = feature_surface(CABIN)
VB, VC = vb[-1], vc[-1]                     # centre column index in the mirrored grid

body = grid_mesh("_body", Gb, TMP, CLAY)

for y, r, z, x0 in ((0, ARCH_F, RF, .685), (WHEELBASE, ARCH_R, RR, .637)):
    for s in (1, -1):
        circ = [(y + r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 128, endpoint=False)]
        boolean(body, prism("_arch", circ, *sorted((s * x0, s * 1.2)), "x", TMP), "DIFFERENCE")

foot = sym([(0,.02),(.33,.085),(.47,.22),(.535,.42),(.565,.60),(.63,.70),(.648,.97),(.645,1.4),(.628,1.65),
            (.575,1.95),(.48,2.25),(.375,2.55),(.245,2.9),(.085,3.25),(0,3.27)])
boolean(body, prism("_foot", foot, .5, 1.3, "z", TMP), "DIFFERENCE")

# ------------------------------------------------ cabin sub-surfaces along feature lines
c3 = uc[3]
iC, iD = vc[3], vc[4]
gs = 0  # screen shares its edge with the pillar surface
screen = grid_mesh("Windshield", Gc[:c3 + 1, VC - iC:VC + iC + 1], C["Glass"], GLASS, .005)
pill = [grid_mesh("_pil%d" % s, Gc[:c3 + 1, (VC + iC if s > 0 else 0):(None if s > 0 else VC - iC + 1)], TMP, CLAY) for s in (1, -1)]
top = grid_mesh("_top", Gc[c3:], TMP, CLAY)

# ================================================================= side-view shutlines
ring = [(.437 * math.cos(a), RF + .437 * math.sin(a)) for a in np.radians(np.linspace(-1.5, 30, 10))]
ring = [(y, z) for y, z in ring]
DOOR = ([(.607, .741), (.40, .560)] + ring[::-1] +
        [(.9, .328), (1.3, .346), (1.525, .369), (1.592, .592), (1.588, .735), (1.54, .845), (1.47, .960), (1.38, 1.017),
         (1.2, 1.034), (1.03, 1.030), (.925, 1.002), (.80, .930)])
WIN = [(.70, .738), (.76, .815), (.90, .945), (1.00, .988), (1.20, 1.001), (1.32, .987), (1.39, .930), (1.475, .808), (1.10, .772)]
WINr = round_poly(WIN, .06, 6)
SILL = CREASE + [(2.46, .40), (2.46, .02), (.30, .02), (.30, .314)]
BUMP = [(3.05, .478), (3.75, .540), (3.80, .54), (3.80, .02), (3.05, .02)]


def split(shell, poly, axis, lo, hi, name, coll, mat, gap=GAP):
    """Cut poly out of shell with a panel gap and return the cut-out as a new object."""
    part = duplicate(shell, name, coll)
    boolean(part, prism("_p", offset_poly(poly, -gap / 2), lo, hi, axis, TMP), "INTERSECT")
    boolean(shell, prism("_p", offset_poly(poly, gap / 2), lo, hi, axis, TMP), "DIFFERENCE")
    part.data.materials.clear()
    part.data.materials.append(mat)
    finish(part)
    return part


doors, sills, bumps, glass = {}, {}, {}, {}
for s, L in ((1, "L"), (-1, "R")):
    lo, hi = sorted((s * .40, s * 1.2))
    sills[L] = split(body, SILL, "x", *sorted((s * .5, s * 1.2)), "Sill_" + L, C["Body"], CLAY2)
    lower = split(body, DOOR, "x", *sorted((s * .5, s * 1.2)), "_dl", TMP, CLAY2)
    p = pill[0] if s > 0 else pill[1]
    upper1 = split(p, DOOR, "x", lo, hi, "_du1", TMP, CLAY2)
    upper2 = split(top, DOOR, "x", lo, hi, "_du2", TMP, CLAY2)
    up = join([upper1, upper2], "_du")
    g = duplicate(up, "SideGlass_" + L, C["Glass"])
    boolean(g, prism("_w", offset_poly(WINr, -.001), lo, hi, "x", TMP), "INTERSECT")
    boolean(up, prism("_w", offset_poly(WINr, .001), lo, hi, "x", TMP), "DIFFERENCE")
    g.data.materials.clear(); g.data.materials.append(GLASS); finish(g)
    glass[L] = g
    up.data.materials.clear(); up.data.materials.append(CLAY2)
    d = join([lower, up], "Door_" + L)
    TMP.objects.unlink(d); C["Body"].objects.link(d)
    doors[L] = d
    bumps[L] = split(body, BUMP, "x", *sorted((s * .5, s * 1.2)), "RearBumper_" + L, C["Body"], CLAY)

# roof keeps the forward part of the greenhouse, the tail goes with the engine cover
ROOFCUT = sym([(0, .6), (1.0, .6), (1.0, 1.50), (.66, 1.555), (.60, 1.60), (.55, 1.79), (.415, 1.94), (.36, 1.975), (.17, 2.00), (.10, 2.32), (0, 2.40)][::-1])
tail = duplicate(top, "_tail", TMP)
boolean(tail, prism("_p", offset_poly(ROOFCUT, GAP / 2), .3, 1.4, "z", TMP), "DIFFERENCE")
boolean(top, prism("_p", offset_poly(ROOFCUT, -GAP / 2), .3, 1.4, "z", TMP), "INTERSECT")
roof = join([top] + pill, "Roof")

# ---- plan-view shutlines
HOOD = sym([(0, -1.3), (.60, -1.3), (.602, -.80), (.595, -.60), (.592, -.40), (.594, -.2), (.603, 0), (.615, .2), (.64, .40), (.665, .55), (0, .55)])
REARLID = sym([(0, 1.0), (.70, 1.0), (.70, 1.63), (.685, 2.0), (.612, 2.4), (.590, 2.785), (.592, 3.1), (.603, 3.8), (0, 3.8)])
hood = split(body, HOOD, "z", .2, 1.2, "FrontHood", C["Body"], CLAY)
lid = split(body, REARLID, "z", .3, 1.2, "_lid", TMP, CLAY)
lid = join([lid, tail], "RearHood")
for n, y0, y1 in (("FrontFender", -1.3, 1.0), ("RearFender", 1.0, 4.0)):
    for s, L in ((1, "L"), (-1, "R")):
        x0, x1 = sorted((s * .3, s * 1.3))
        f = duplicate(body, "%s_%s" % (n, L), C["Body"])
        boolean(f, prism("_h", [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -.1, 1.3, "z", TMP), "INTERSECT")
        finish(f)
bpy.data.objects.remove(body)
for o in (roof, lid):
    TMP.objects.unlink(o); C["Body"].objects.link(o)

# hood outlets: open wedge between the spine and the pods
for s, L in ((1, "L"), (-1, "R")):
    v = [(.215, -.505), (.30, -.405), (.40, -.305), (.50, -.235), (.545, -.255), (.540, -.360), (.40, -.415), (.30, -.460)]
    v = v if s > 0 else mirror_x(v)
    boolean(hood, prism("_v", v, .35, .9, "z", TMP), "DIFFERENCE")
    prism("HoodDuct_" + L, offset_poly(v, .02), .38, .44, "z", C["Body"], DARK)

# ================================================================= roof scoop
def scoop_ring(y, w, zt, zb, sq=2.6, n=40):
    r = []
    for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
        c, s_ = math.cos(a), math.sin(a)
        x = w * math.copysign(abs(c) ** (2 / sq), c)
        z = (zt + zb) / 2 + (zt - zb) / 2 * math.copysign(abs(s_) ** (2 / sq), s_)
        r.append((x, y, z))
    return r


sc = curve([(.815, .162, 1.127, 1.074), (.95, .164, 1.136, 1.066), (1.17, .164, 1.141, 1.06), (1.45, .162, 1.116, 1.04),
            (1.85, .150, 1.036, .97), (2.237, .118, .955, .88), (2.40, .050, .885, .83)], 40)
scoop = skin("RoofScoop", [scoop_ring(*r) for r in sc], C["Body"], CLAY)
boolean(scoop, skin("_si", [scoop_ring(y, w - .008, zt - .006, zb + .006) for y, w, zt, zb in
                            ((.80, .162, 1.1262, 1.0745), (.95, .163, 1.135, 1.066), (1.05, .15, 1.13, 1.07))], TMP, DARK), "DIFFERENCE")
skin("RoofScoop_Throat", [scoop_ring(1.046, .15, 1.128, 1.072), scoop_ring(1.052, .15, 1.128, 1.072)], C["Body"], DARK)

# ================================================================= nose
ks = []
for y, z, w in ((-1.050, .384, .056), (-1.012, .30, .047), (-.955, .20, .034), (-.905, .118, .026)):
    ks.append([(-w, -.79, z), (-w, y + .02, z), (-w * .6, y + .004, z), (0, y, z), (w * .6, y + .004, z), (w, y + .02, z), (w, -.79, z)])
skin("NoseKeel", ks, C["Body"], RED)

SPLIT = [(0, NOSE_Y), (.20, -1.085), (.36, -1.030), (.56, -.950), (.70, -.890), (.80, -.825), (.885, -.725), (.935, -.59),
         (.955, -.40), (.955, -.365), (.62, -.365), (0, -.365)]
splitter = prism("FrontSplitter", sym(SPLIT), .100, .122, "z", C["Aero"], AERO)
inner = [(0, -.76), (.45, -.76), (.45, -.70), (0, -.70)]
prism("RadiatorIntake", [(-.47, .13), (.47, .13), (.455, .345), (-.455, .345)], -.70, -.66, "y", C["Body"], DARK)
for s, L in ((1, "L"), (-1, "R")):
    # brake duct frame: open trapezoid either side of the main intake
    o = [(.470, .122), (.500, .262), (.525, .275), (.705, .268), (.735, .250), (.822, .122)]
    i = offset_poly(o, -.016)
    o_, i_ = (o, i) if s > 0 else (mirror_x(o), [(-x, z) for x, z in i][::-1])
    fr = prism("FrontDuct_" + L, o_, -.90, -.62, "y", C["Aero"], AERO)
    boolean(fr, prism("_d", i_, -1.0, -.66, "y", TMP), "DIFFERENCE")
    # slant the mouth back so that it follows the nose in plan
    for v in fr.data.vertices:
        t = (abs(v.co.x) - .475) / .33
        if v.co.y < -.75:
            v.co.y = -.975 + .27 * t - (v.co.z - .122) * .10
    # canards
    cu = [(.50, -.925), (.50, -.968), (.66, -.932), (.80, -.888), (.905, -.825), (.965, -.735), (.990, -.60), (1.000, -.47), (.965, -.43),
          (.92, -.46), (.885, -.60), (.82, -.74), (.73, -.82), (.62, -.88)]
    cu = cu if s > 0 else mirror_x(cu)
    a = prism("CanardUpper_" + L, round_poly(cu, .03, 4), 0, .006, "z", C["Aero"], AERO)
    for v in a.data.vertices:
        v.co.z += .338 + max(0, v.co.y + .80) * .20 + max(0, abs(v.co.x) - .93) * .30
    cl = [(.855, -.70), (.93, -.655), (.988, -.55), (.992, -.43), (.94, -.40), (.915, -.48), (.885, -.58)]
    cl = cl if s > 0 else mirror_x(cl)
    b = prism("CanardLower_" + L, cl, 0, .006, "z", C["Aero"], AERO)
    for v in b.data.vertices:
        v.co.z += .205 + (v.co.y + .70) * .20 + max(0, abs(v.co.x) - .93) * .30

# ================================================================= rear fascia, exhaust, diffuser
w = np.linspace(0, 2 * math.pi, 72)
ell = [(.765 * math.cos(a), 3.665 - .10 * abs(math.cos(a)) ** 2.5, .512 + .088 * math.sin(a) + (.0 if math.sin(a) > 0 else 0)) for a in w[:-1]]
rings = []
for r, dy in ((1.0, 0), (1.0, .018), (.955, .018), (.955, 0)):
    rings.append([(x * (r if r == 1 else .972), y + dy, .512 + (z - .512) * (r if r == 1 else .80)) for x, y, z in ell])
rings.append(rings[0])
skin("RearEllipseFrame", rings, C["Body"], CLAY, cap=False)
prism("RearGrille", sym([(0, .30), (.90, .30), (.92, .45), (.90, .585), (0, .598)]), 3.52, 3.53, "y", C["Body"], DARK)
for s, L in ((1, "L"), (-1, "R")):
    wing_low = [(.30, .435), (.36, .30), (.88, .30), (.90, .43), (.72, .452)]
    wing_low = wing_low if s > 0 else mirror_x(wing_low)
    prism("RearLowerPanel_" + L, wing_low, 3.585, 3.60, "y", C["Body"], CLAY)
    for j, zc in ((1, .568), (2, .485)):
        revolve_x = tube("Exhaust_%s%d" % (L, j), [(s * .043, 3.47, zc), (s * .043, 3.725, zc)], .038, C["Mechanics"], METAL, 40)
        boolean(revolve_x, tube("_e", [(s * .043, 3.52, zc), (s * .043, 3.80, zc)], .0355, TMP, METAL, 40), "DIFFERENCE")

DIFF = [(3.10, .100), (3.40, .125), (3.62, .165), (3.742, .200), (3.755, .305), (3.735, .303), (3.62, .262), (3.40, .195), (3.10, .125)]
plate = [(3.05, .094), (3.40, .128), (3.60, .205), (3.735, .294), (3.735, .302), (3.60, .215), (3.40, .138), (3.05, .104)]
prism("DiffuserPlate", plate, -.93, .93, "x", C["Aero"], AERO)
SIDE = [(3.165, .098), (3.735, .098), (3.752, .11), (3.755, .305), (3.70, .30), (3.60, .272), (3.40, .19), (3.165, .115)]
for x in (.945, .773, .58, .326):
    for s, L in ((1, "L"), (-1, "R")):
        n = "DiffuserFence_%s_%03d" % (L, round(x * 1000))
        prism(n, SIDE, *sorted((s * x, s * (x + .008))), "x", C["Aero"], AERO)
prism("Underfloor", sym([(0, -.60), (.60, -.60), (.60, .30), (.92, .45), (.92, 2.35), (.62, 2.42), (.62, 3.10), (0, 3.10)]), .092, .102, "z", C["Aero"], AERO)

# ================================================================= rear wing
def wing_el(name, y0, chord, z, ang, half, thick, camber, coll=C["Aero"], mat=AERO, nose=False):
    sec = airfoil(chord, thick, camber)
    ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    sec = np.stack([y0 + sec[:, 0] * ca - sec[:, 1] * sa, z + sec[:, 0] * sa + sec[:, 1] * ca], 1)
    return prism(name, sec, -half, half, "x", coll, mat, angle=50)


wing_el("RearWing_Main", 3.372, .135, .972, 4, .985, .16, .05)
flap = wing_el("RearWing_Flap", 3.500, .250, .990, 9, .983, .10, .06)
set_origin(flap, (0, 3.515, .990))
EP = [(3.360, 1.032), (3.770, 1.034), (3.725, .985), (3.680, .935), (3.640, .880), (3.600, .815), (3.572, .740), (3.560, .655),
      (3.566, .580), (3.415, .565), (3.405, .700), (3.395, .850), (3.375, .950)]
STAY = [(3.395, .97), (3.50, .985), (3.49, .80), (3.50, .61), (3.36, .612), (3.385, .80)]
for s, L in ((1, "L"), (-1, "R")):
    e_ = prism("WingEndplate_" + L, round_poly(EP, .03, 5), *sorted((s * .986, s * .992)), "x", C["Aero"], AERO)
    for v in e_.data.vertices: v.co.y += TAIL_Y - 3.770 + .0125 if v.co.y > 3.70 else 0
    top_y = max(v.co.y for v in e_.data.vertices)
    for v in e_.data.vertices:      # trailing tip sets the official overall length
        if v.co.y > 3.70: v.co.y += TAIL_Y - top_y
    for v in e_.data.vertices:      # lower foot tucks in to meet the fender
        t = max(0, min(1, (.90 - v.co.z) / .30))
        v.co.x -= s * .050 * t * t
    prism("WingStay_" + L, round_poly(STAY, .02, 4), *sorted((s * .137, s * .147)), "x", C["Aero"], AERO)
    w_ = wing_el("DeckWinglet_" + L, 3.47, .15, .742, 8, .16, .10, .05)
    w_.data.transform(__import__("mathutils").Matrix.Translation((s * .315, 0, 0)))
    prism("DeckWingletPlate_" + L, round_poly([(3.455, .765), (3.64, .785), (3.635, .735), (3.46, .72)], .015), *sorted((s * .475, s * .480)), "x", C["Aero"], AERO)
FIN = [(2.20, .895), (2.34, .915), (2.55, .930), (2.75, .947), (3.0, .966), (3.25, .979), (3.262, .950), (3.40, .943), (3.40, .600), (2.90, .66), (2.55, .76), (2.25, .85)]
prism("CentralFin", FIN, -.006, .006, "x", C["Aero"], AERO)

# ================================================================= lights, mirrors, wiper, fender scoops
from mathutils.bvhtree import BVHTree      # noqa: E402
from mathutils import Vector               # noqa: E402


def drop(x, y, objs):
    """Highest z and normal of the given panels at (x, y)."""
    best = None
    for o in objs:
        me = o.data
        t = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
        h = t.ray_cast(Vector((x, y, 2)), Vector((0, 0, -1)))
        if h[0] and (best is None or h[0].z > best[0].z):
            best = h
    return best[0], best[1]


OB = bpy.data.objects
for s, L in ((1, "L"), (-1, "R")):
    fender = OB["FrontFender_" + L]
    ns = [drop(s * x, y, [fender])[1] for x, y in ((.79, -.53), (.70, -.60), (.75, -.50), (.70, -.52))]
    nm = sum(((q if q.z > 0 else -q) for q in ns), Vector()).normalized()
    for j, (x, y) in enumerate(((.775, -.530), (.692, -.575)), 1):
        # almond recess lying on the fender with a round lamp in its centre
        c, n = drop(s * x, y, [fender])
        n = nm
        t = Vector((-s * .10, 1, 0)); t = (t - n * n.dot(t)).normalized()
        b = n.cross(t)
        pts, ins = [], []
        for a in np.linspace(0, 2 * math.pi, 48, endpoint=False):
            q = c + t * (.100 * math.cos(a)) + b * (.036 * math.sin(a) * abs(math.sin(a)) ** .30 * (1 - .22 * math.cos(a)))
            pts.append(q + n * .03); ins.append(q - n * .040)
        cut = skin("_l", [[tuple(p) for p in pts], [tuple(p) for p in ins]], TMP, DARK)
        boolean(fender, cut, "DIFFERENCE")
        skin("HeadlightHousing_%s%d" % (L, j), [[tuple(p - n * .045) for p in pts], [tuple(p + n * .012) for p in ins]], C["Lights"], DARK)
        e = ellipsoid("Headlight_%s%d" % (L, j), (0, 0, 0), (.029, .029, .014), C["Lights"], LAMP)
        e.rotation_mode = "QUATERNION"
        e.rotation_quaternion = n.to_track_quat("Z", "Y")
        e.location = c - n * .006
    finish(fender)
    # tail lights: red bar with a downturned outer end
    TL = [(.625, .640), (.78, .646), (.86, .632), (.905, .592), (.915, .545), (.875, .545), (.855, .588), (.78, .605), (.625, .600)]
    TL = TL if s > 0 else mirror_x(TL)
    tl = prism("TailLight_" + L, TL, 3.50, 3.598, "y", C["Lights"], RED)
    # mirrors
    c, n = drop(s * .765, .115, [fender])
    tube("MirrorStalk_" + L, curve([tuple(c - Vector((0, 0, .01))), (s * .835, .135, .805), (s * .905, .165, .872)], 12), .009, C["Body"], AERO)
    m = ellipsoid("Mirror_" + L, (0, 0, 0), (.098, .058, .036), C["Body"], AERO)
    m.location = (s * .945, .170, .888)
    m.rotation_euler = (0, s * math.radians(8), 0)
    cap = revolve("MirrorBase_" + L, [(0, 0), (.036, 0), (.036, .014), (0, .014)], C["Body"], METAL, 40)
    cap.rotation_euler = (0, -math.pi / 2, 0); cap.location = c - Vector((0, 0, .004))
    # snorkel scoops on the rear fenders: arched mouth, tapering back
    rf = OB["RearFender_" + L]
    rg = []
    for y, wd, h in ((2.09, .046, .150), (2.17, .050, .150), (2.27, .046, .128), (2.38, .032, .085), (2.46, .010, .02)):
        c, _ = drop(s * .770, y, [rf])
        rg.append([(s * .770 + wd * px, y + (.0 if y > 2.1 else -(pz - .5) * -.03), c.z - .012 + h * pz) for px, pz in
                   [(-1, 0), (-1, .35), (-.86, .62), (-.6, .82), (-.3, .95), (0, 1), (.3, .95), (.6, .82), (.86, .62), (1, .35), (1, 0)]])
    sn = skin("FenderScoop_" + L, rg, C["Body"], CLAY)
    ig = [[(s * .770 + (x - s * .770) * .86, y - .01 + dy, z0 + (z - z0) * .93) for x, y, z in rg[0]] for dy, z0 in ((0, rg[0][0][2] + .012), (.07, rg[0][0][2] + .012))]
    boolean(sn, skin("_s", ig, TMP, DARK), "DIFFERENCE"); finish(sn)
    skin("FenderScoop_Throat_" + L, [[(x, y + .068, z) for x, y, z in ig[0]], [(x, y + .070, z) for x, y, z in ig[0]]], C["Body"], DARK)

# wiper, parked across the screen
def on_screen(x, y):
    p, _ = drop(x, y, [screen]); return p.x, p.y, p.z + .014
tube("WiperArm", [on_screen(.02, .03), on_screen(-.18, .12), on_screen(-.32, .20)], .006, C["Body"], AERO, 8)
tube("WiperBlade", [on_screen(-.06, .09), on_screen(-.26, .16), on_screen(-.46, .28)], .008, C["Body"], AERO, 8)

# ================================================================= wheels
def wheel(tag, y, s, T, x0, r_name):
    L = ("L" if s > 0 else "R")
    n = "%s%s" % (tag, L)
    R, W, rr = T["d"] / 2, T["w"], T["rim"] * .0254 / 2
    hub = OB.new("Hub_" + n, None); C["Wheels"].objects.link(hub)
    hub.empty_display_size = .15; hub.location = (s * x0, y, R)
    h = W / 2
    tp = [(rr - .004, -h + .012), (rr + .012, -h + .002), (rr + (R - rr) * .5, -h), (R - .022, -h + .008), (R - .006, -h + .022), (R, -h + .045),
          (R, h - .045), (R - .006, h - .022), (R - .022, h - .008), (rr + (R - rr) * .5, h), (rr + .012, h - .002), (rr - .004, h - .012)]
    parts = [revolve("Tyre_" + n, tp, C["Wheels"], TYRE)]
    ring_ = [(rr + .010, h - .0015), (rr + .018, h - .0005), (rr + .018, h + .0012), (rr + .010, h + .0008)]
    parts.append(revolve("TyreStripe_" + n, ring_, C["Wheels"], YEL))
    barrel = [(rr - .004, -h + .012), (rr + .008, -h + .004), (rr + .008, -h), (rr - .010, -h + .004), (rr - .020, 0), (rr - .012, h - .02), (rr + .008, h - .006), (rr + .008, h - .001), (rr - .004, h - .003)]
    rim = revolve("_rim", [(r, x) for r, x in barrel], TMP, RIM)
    face = h - .055 if tag == "F" else h - .095
    objs = [rim, revolve("_hub", [(0, face - .05), (.066, face - .05), (.072, face - .01), (.055, face + .012), (0, face + .012)], TMP, RIM, 48)]
    for k in range(7):              # seven twin spokes, counted on the wheel close-up
        for d in (-1, 1):
            a = 2 * math.pi * k / 7
            pr = [(d * .010, .055), (d * .034, rr - .010), (d * .050, rr - .010), (d * .024, .055)]
            o = prism("_sp", [(p * math.cos(a) - q * math.sin(a), p * math.sin(a) + q * math.cos(a)) for p, q in pr], face - .024, face, "x", TMP, RIM)
            for v in o.data.vertices:       # spokes rise towards the rim edge
                q = math.hypot(v.co.y, v.co.z)
                v.co.x += (q - .055) / (rr - .055) * (h - .012 - face) * .55
            objs.append(o)
    rim = join(objs, "Rim_" + n); TMP.objects.unlink(rim); C["Wheels"].objects.link(rim)
    parts.append(rim)
    parts.append(revolve("CentreNut_" + n, [(0, face + .01), (.036, face + .01), (.036, face + .030), (.026, face + .044), (0, face + .044)], C["Wheels"], METAL, 6))
    dx = face - .085
    disc = revolve("BrakeDisc_" + n, [(.075, dx - DISC_T / 2), (DISC_D / 2, dx - DISC_T / 2), (DISC_D / 2, dx + DISC_T / 2), (.075, dx + DISC_T / 2)], C["Wheels"], RIM)
    parts.append(disc)
    a0 = 0 if tag == "F" else math.pi      # both calipers face the car's centre, see the side photo
    arc = np.linspace(-.42, .42, 14) if tag == "F" else np.linspace(-.34, .34, 12)
    pr = [(.205 * math.cos(a), .205 * math.sin(a)) for a in arc] + [(.118 * math.cos(a), .118 * math.sin(a)) for a in arc[::-1]]
    pr = [(p * math.cos(a0) - q * math.sin(a0), p * math.sin(a0) + q * math.cos(a0)) for p, q in pr]
    cal = prism("Caliper_" + n, pr, dx - .065, dx + .055, "x", C["Wheels"], RED)
    boolean(cal, revolve("_c", [(.0, dx - .021), (.197, dx - .021), (.197, dx + .021), (0, dx + .021)], TMP, RED), "DIFFERENCE")
    parts.append(cal)
    for o in parts:
        if s < 0:
            for v in o.data.vertices: v.co.x = -v.co.x
            o.data.flip_normals()
        o.parent = hub
    return hub


for s in (1, -1):
    wheel("F", 0, s, TYRE_F, XF, "F")
    wheel("R", WHEELBASE, s, TYRE_R, XR, "R")

# ================================================================= wheel-well liners
for tag, y, r, z, x0 in (("F", 0, ARCH_F, RF, .690), ("R", WHEELBASE, ARCH_R, RR, .642)):
    for s, L in ((1, "L"), (-1, "R")):
        a = np.radians(np.linspace(-12, 192, 60))
        pr = [(y + r * math.cos(q), z + r * math.sin(q)) for q in a] + [(y + (r + .004) * math.cos(q), z + (r + .004) * math.sin(q)) for q in a[::-1]]
        prism("WheelWell_%s%s" % (tag, L), pr, *sorted((s * x0, s * .93)), "x", C["Body"], AERO)

# ================================================================= packaging volumes: interior and engine
IN = C["Interior"]
prism("Monocoque_Floor", sym([(0, -.10), (.44, -.10), (.60, .42), (.80, .60), (.80, 1.62), (0, 1.62)]), .104, .135, "z", IN, AERO)
prism("Firewall", sym([(0, .135), (.78, .135), (.80, .60), (.62, .70), (.40, .97), (.28, 1.02), (0, 1.03)]), 1.60, 1.62, "y", IN, AERO)
prism("CentreTunnel", [(-.11, .135), (.11, .135), (.09, .36), (-.09, .36)], .30, 1.60, "y", IN, AERO)
for s, L in ((1, "L"), (-1, "R")):
    prism("DoorSillInner_" + L, [(.62, .135), (.84, .135), (.84, .33), (.66, .33)] if s > 0 else mirror_x([(.62, .135), (.84, .135), (.84, .33), (.66, .33)]), .50, 1.60, "y", IN, AERO)
    sp = [(.78, .24), (.95, .20), (1.17, .20), (1.24, .26), (1.36, .52), (1.46, .78), (1.49, .87), (1.53, .87), (1.52, .76), (1.42, .45), (1.32, .17), (1.15, .145), (.78, .16)]
    seat = prism("Seat_" + L, round_poly(sp, .04, 4), *sorted((s * .14, s * .48)), "x", IN, SEAT)
dash = [(.24, .60), (.42, .672), (.60, .690), (.66, .655), (.64, .56), (.52, .48), (.30, .46)]
prism("Dashboard", round_poly(dash, .02), -.54, .54, "x", IN, AERO)
sw = revolve("SteeringWheel", [(.165 + .015 * math.cos(a), .015 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)], IN, SEAT, 64)
sw.rotation_euler = (0, 0, math.radians(90)); sw.rotation_euler = (math.radians(-22), 0, math.radians(90))
sw.location = (.37, .80, .600)
tube("SteeringColumn", [(.37, .79, .597), (.37, .56, .52)], .022, IN, AERO)
EN = C["Mechanics"]
prism("Engine_Block", [(-.17, .16), (.17, .16), (.20, .34), (.12, .44), (-.12, .44), (-.20, .34)], 1.72, 2.40, "y", EN, METAL)
for s, L in ((1, "L"), (-1, "R")):
    q = [(.06, .40), (.17, .34), (.30, .54), (.20, .60)]
    prism("Engine_Bank_" + L, q if s > 0 else mirror_x(q), 1.74, 2.38, "y", EN, METAL)
prism("Engine_Plenum", [(-.17, .60), (.17, .60), (.13, .66), (-.13, .66)], 1.78, 2.34, "y", EN, AERO)
prism("Gearbox", [(-.13, .17), (.13, .17), (.12, .40), (-.12, .40)], 2.40, 3.10, "y", EN, METAL)

# ================================================================= pivots and hierarchy
def empty(name, loc, parent=None, size=.2, coll=CAR):
    e = OB.new(name, None); coll.objects.link(e)
    e.empty_display_size = size; e.location = loc
    if parent: e.parent = parent; e.matrix_parent_inverse = parent.matrix_world.inverted()
    return e


for s, L in ((1, "L"), (-1, "R")):
    set_origin(OB["Door_" + L], (s * .86, .50, .50))
    set_origin(OB["SideGlass_" + L], (s * .86, .50, .50))
set_origin(OB["FrontHood"], (0, -.98, .33))
set_origin(OB["RearHood"], (0, 3.55, .56))
bpy.context.view_layer.update()
root = empty("ZONDA_ROOT", (0, 0, 0), size=.5)
for o in list(CAR.all_objects):
    if o is not root and o.parent is None:
        o.parent = root


def reparent(child, parent):
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = OB[parent]
    child.matrix_parent_inverse = OB[parent].matrix_world.inverted()
    child.matrix_world = mw


for L in "LR":
    reparent(OB["SideGlass_" + L], "Door_" + L)
    reparent(OB["HoodDuct_" + L], "FrontHood")
    for j in "12":
        reparent(OB["Headlight_%s%s" % (L, j)], "FrontFender_" + L)
        reparent(OB["HeadlightHousing_%s%s" % (L, j)], "FrontFender_" + L)
    for n in ("Mirror_", "MirrorStalk_", "MirrorBase_"):
        reparent(OB[n + L], "FrontFender_" + L)
    for n in ("FenderScoop_", "FenderScoop_Throat_", "TailLight_"):
        reparent(OB[n + L], "RearFender_" + L)
reparent(OB["RearWing_Flap"], "RearWing_Main")
reparent(OB["CentralFin"], "RearHood")
reparent(OB["RoofScoop"], "Roof"); reparent(OB["RoofScoop_Throat"], "RoofScoop")
reparent(OB["WiperBlade"], "WiperArm")

bpy.data.collections.remove(TMP) if not len(TMP.objects) else print("LEFT IN TMP", [o.name for o in TMP.objects])

# ================================================================= checks
bpy.context.view_layer.update()
lo, hi = np.full(3, 9.), np.full(3, -9.)
who = {}
for o in CAR.all_objects:
    if o.type != "MESH": continue
    P = np.array([o.matrix_world @ v.co for v in o.data.vertices])
    if not len(P): print("EMPTY MESH", o.name); continue
    for a in range(3):
        if P[:, a].min() < lo[a]: lo[a] = P[:, a].min(); who["min" + "xyz"[a]] = o.name
        if P[:, a].max() > hi[a]: hi[a] = P[:, a].max(); who["max" + "xyz"[a]] = o.name
print("BBOX", (hi - lo).round(4), "min", lo.round(4), "max", hi.round(4), who)
print("OBJECTS", sum(o.type == "MESH" for o in CAR.all_objects), "POLYS", sum(len(o.data.polygons) for o in CAR.all_objects if o.type == "MESH"))
trees = {}
def tree(n):
    if n not in trees:
        o = OB[n]
        trees[n] = BVHTree.FromPolygons([o.matrix_world @ v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons])
    return trees[n]
clash = []
for a in ("Seat_L", "Seat_R", "Dashboard", "SteeringWheel", "Engine_Plenum", "Tyre_FL", "Tyre_FR", "Tyre_RL", "Tyre_RR", "RearWing_Flap"):
    for b in ("Roof", "Door_L", "Door_R", "RearHood", "FrontHood", "Windshield", "SideGlass_L", "SideGlass_R", "FrontFender_L", "FrontFender_R",
              "RearFender_L", "RearFender_R", "Sill_L", "Sill_R", "WheelWell_FL", "WheelWell_RL", "RearWing_Main", "WingEndplate_L", "RearBumper_L", "RearBumper_R"):
        if tree(a).overlap(tree(b)): clash.append(a + " x " + b)
print("CLASHES", clash or "none")
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT), compress=True)
