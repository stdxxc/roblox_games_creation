"""Stage 3 mechanics. Laid out after the factory photos of the Revolucion without its tail; the front axle is a
plain double wishbone layout because no reference shows it."""
tick("suspension")
M_, FAST = C["Mechanics"], []
SIDES = ((1, "L"), (-1, "R"))
Z = np.array([0, 0, 1.0])


def sx(p, s):
    return (p[0] * s, p[1], p[2])


def both(fn):
    for s, L in SIDES:
        fn(s, L)


def bolt(p, n, r=.0065, h=.006, both_ends=0):
    """Hex bolt head with washer, collected into one fastener object."""
    p, n = V3(p), V3(n) / np.linalg.norm(n)
    for q, d in ((p, n),) + (((p - n * both_ends, -n),) if both_ends else ()):
        FAST.append(lathe("_b", q - d * .001, q + d, [(0, r * 1.45), (.0022, r * 1.45)], TMP, CHROME, 24))
        FAST.append(lathe("_b", q + d * .001, q + d, [(0, r), (h * .85, r), (h, r * .85)], TMP, METAL, 6))


def flush(name, coll=None):
    if FAST:
        o = join(FAST, name); TMP.objects.unlink(o); (coll or M_).objects.link(o); FAST.clear()
        return o


def pipe(name, pts, r, mat, coll=None, n=70, seg=24, wall=0):
    P = curve(pts, n)
    if not wall:
        return tube(name, P, r, coll or M_, mat, seg)
    o = tube(name, P, r, TMP, mat, seg)
    d = V3(P[0]) - V3(P[1]); e = V3(P[-1]) - V3(P[-2])
    Q = np.vstack([P[0] + d * .01 / np.linalg.norm(d), P, P[-1] + e * .01 / np.linalg.norm(e)])
    boolean(o, tube("_i", Q, np.array(r) - wall if np.isscalar(r) else np.concatenate([[r[0]], r, [r[-1]]]) - wall, TMP, mat, seg), "DIFFERENCE")
    TMP.objects.unlink(o); (coll or M_).objects.link(o); finish(o, True, 40)
    return o


def arm(name, pf, pr, po, th, mat, w=.030):
    """Machined wishbone: inner pivots pf / pr, outer joint po, window in the middle, pockets on both faces."""
    pf, pr, po = V3(pf), V3(pr), V3(po)
    mid = (pf + pr) / 2
    M = basis(mid, po - mid, pr - pf)
    inv = np.array(M.inverted())
    loc = lambda p: (inv @ np.append(p, 1))[:2]
    a, b, o = loc(pf), loc(pr), loc(po)
    def off(p, q, d):
        t = (q - p) / np.linalg.norm(q - p); return np.array([-t[1], t[0]]) * d
    hw = w / 2
    n1, n2 = off(a, o, hw), off(b, o, hw)
    out = [tuple(a - n1 * 1.0 + (0, 0)), tuple(o - n1 * .62), tuple(o + (hw * .95, 0)), tuple(o + n2 * .62), tuple(b + n2), tuple(b + (-hw * .5, 0)), tuple(b - n2)]
    # window apex
    d1, d2 = (o - a) / np.linalg.norm(o - a), (o - b) / np.linalg.norm(o - b)
    A1, B1 = a + n1, b - n2
    k = np.linalg.solve(np.array([d1, -d2]).T, B1 - A1)[0]
    apex = A1 + d1 * k
    out += [tuple(apex - np.array([hw * .4, 0])), tuple(a + n1), tuple(a + (-hw * .5, 0))]
    ob = prism(name, round_poly(out, .007, 4), -th / 2, th / 2, "z", M_, mat)
    pk = []
    for p, n_, d in ((a, n1, d1), (b, n2, d2)):          # lightening pockets
        L = np.linalg.norm(o - p)
        c0, c1 = p + d * L * .20, p + d * L * .64
        nn = n_ / hw * hw * .50
        for z in (th / 2, -th / 2):
            pk.append(prism("_p", round_poly([tuple(c0 - nn), tuple(c1 - nn * .75), tuple(c1 + nn * .75), tuple(c0 + nn)], .006, 4), z - th * .30, z + th * .30, "z", TMP, mat))
    for q in pk: boolean(ob, q, "DIFFERENCE")
    panel_finish(ob, .0018, 40, 2)
    ob.data.transform(M)
    ax = (pr - pf) / np.linalg.norm(pr - pf)
    bs = [ob]
    for p in (pf, pr):
        bs.append(lathe("_e", p - ax * th * .95, p + ax * th * .95, [(0, th * .80), (.0015, th * .88), (th * 1.9 - .0015, th * .88), (th * 1.9, th * .80)], TMP, mat, 32))
    nz = np.array(M)[:3, 2]
    bs.append(lathe("_e", po - nz * th * .85, po + nz * th * .85, [(0, .0155), (.002, .0170), (th * 1.7 - .002, .0170), (th * 1.7, .0155)], TMP, METAL, 32))
    bs.append(lathe("_e", po - nz * th * 1.25, po + nz * th * 1.25, [(0, .0085), (th * 2.5, .0085)], TMP, METAL, 6))
    return join(bs, name)


def coilover(name, a, b, coll, R=.0390, body=.0245, turns=6.0, clear=.029):
    """a = damper body end (yellow reservoir block), b = rod end with the spring seat. Returns the parts."""
    a, b = V3(a), V3(b)
    L = np.linalg.norm(b - a); d = (b - a) / L
    at = lambda t: a + d * t
    side = np.cross(d, [0, 1.0, 0]); side /= np.linalg.norm(side)
    ey = []
    for p in (a, b):
        ax = V3((0, 1, 0)) - d * d[1]; ax /= np.linalg.norm(ax)
        ey.append(lathe("_e", p - ax * .0095, p + ax * .0095, [(0, .0135), (.001, .0145), (.018, .0145), (.019, .0135)], TMP, CHROME, 32))
        ey.append(lathe("_e", p - ax * .0135, p + ax * .0135, [(0, .0082), (.027, .0082)], TMP, METAL, 20))
    ey.append(rod("_e", at(.010), at(clear + .012), .0085, TMP, CHROME))
    ey.append(rod("_e", at(L - clear - .010), at(L - .010), .0085, TMP, CHROME))
    e = join(ey, name + "_Eyes"); TMP.objects.unlink(e); coll.objects.link(e)
    t0, t1, s0 = clear, clear + L * .20, clear + L * .20
    bd = lathe(name + "_Body", at(t0), b, [(0, body * .90), (.004, body * 1.12), (L * .07, body * 1.12), (L * .085, body * 1.0), (L * .12, body * 1.0), (L * .135, body * 1.14), (L * .20, body * 1.14), (L * .205, body * .95)], coll, OHL, 48)
    bl = lathe("_r", at(t0 + L * .10) , at(t0 + L * .10) + np.cross(d, side) * -1, [(0, .012), (.030, .012), (.033, .010), (.037, .0085), (.038, .007)], TMP, OHL, 28)
    boolean(bd, bl, "UNION"); panel_finish(bd, .0010, 40, 2)
    th = [(0, body * .90)]
    n = int(L * .42 / .0022)
    for i in range(n): th += [(.0022 * (i + .5), body * (.90 if i % 2 else .865))]
    lathe(name + "_Thread", at(s0), b, th + [(.0022 * n, body * .86)], coll, METAL, 40)
    lathe(name + "_Rod", at(s0 + L * .40), b, [(0, .0065), (L * .5 - clear - .02, .0065)], coll, CHROME, 24)
    lathe(name + "_BumpStop", at(L * .72), b, [(0, .0125), (.004, .015), (L * .06, .013), (L * .075, .016), (L * .12, .0135)], coll, BRONZE, 28)
    # preload rings: three yellow, one polished with pin holes
    q0 = s0 + L * .045
    pr = []
    for i in range(3): pr += [(.0055 * i, R * .98), (.0055 * i + .0008, R * 1.02), (.0055 * i + .0042, R * 1.02), (.0055 * i + .0048, R * .98)]
    lathe(name + "_PreloadRings", at(q0 + .008), b, pr, coll, OHL, 48)
    lathe(name + "_LockRing", at(q0), b, [(0, R * .90), (.001, R * .97), (.0065, R * .97), (.0074, R * .90)], coll, CHROME, 48)
    top = L - clear - .016
    seat = lathe(name + "_SpringSeat", at(top), b, [(0, R * 1.00), (.0015, R * 1.07), (.0075, R * 1.07), (.0095, R * .80), (.0140, R * .55)], coll, CHROME, 48)
    ho = [lathe("_o", at(top - .002) + R * .84 * (math.cos(q) * side + math.sin(q) * np.cross(d, side)), at(top + .03) + R * .84 * (math.cos(q) * side + math.sin(q) * np.cross(d, side)), [(0, .0032), (.03, .0032)], TMP, METAL, 12) for q in np.linspace(0, 2 * math.pi, 9)[:-1]]
    boolean(seat, join(ho, "_o"), "DIFFERENCE"); finish(seat, True, 35)
    spring(name + "_Spring", at(q0 + .0255), at(top), R - .0045, .0045, turns, coll, COIL)
    for s_ in ("_Body", "_Thread", "_Rod", "_BumpStop", "_PreloadRings", "_LockRing", "_SpringSeat", "_Spring"):
        OB[name + s_].parent = e


def upright(name, s, x0, x1, c, ears, r, bore, mat):
    """Machined hub carrier: ring plus arms to every joint. ears = list of (y, z, radius) in the wheel plane."""
    cy, cz = c
    ob = prism(name, disc_poly((cy, cz), r, 64), x0, x1, "x", M_, mat)
    for y, z, er in ears:
        v = np.array([y - cy, z - cz]); L = np.linalg.norm(v); t = v / L; n = np.array([-t[1], t[0]])
        p0, p1 = np.array([cy, cz]), np.array([y, z])
        q = [p0 + n * r * .82, p1 + n * er, p1 + t * er * .9 + n * er * .5, p1 + t * er * .9 - n * er * .5, p1 - n * er, p0 - n * r * .82]
        boolean(ob, prism("_u", round_poly([tuple(k) for k in q], er * .4, 4), x0 + .003, x1 - .003, "x", TMP, mat), "UNION")
        if L > r * 1.5:                                   # lightening slot
            a, b = p0 + t * r * 1.08, p1 - t * er * 1.5
            w = er * .42
            if np.linalg.norm(b - a) > .02:
                boolean(ob, prism("_u", round_poly([tuple(k) for k in (a + n * w * 1.3, b + n * w, b - n * w, a - n * w * 1.3)], w * .6, 4), x0 - .01, x0 + (x1 - x0) * .55, "x", TMP, mat), "DIFFERENCE")
    boolean(ob, prism("_u", disc_poly((cy, cz), bore, 48), x0 - .02, x1 + .02, "x", TMP, mat), "DIFFERENCE")
    panel_finish(ob, .0022, 40, 2)
    return ob


# ----------------------------------------------------------------- rear axle
Y2 = WHEELBASE
xbR = XR + WX["R"][2]
xbF = XF + WX["F"][2]
UB, LB, TO = (.695, 2.775, .517), (.712, 2.782, .183), (.700, 2.945, .425)
UI, LI, TI = ((.465, 2.665, .478), (.465, 2.915, .478)), ((.300, 2.520, .192), (.300, 2.985, .192)), (.505, 2.965, .455)


def rear_corner(s, L):
    n = "R" + L
    xo, xi = xbR - DISC_T / 2 - .016, xbR - DISC_T / 2 - .046
    up = upright("Upright_" + n, 1, xi, xo, (Y2, RR), [(UB[1], UB[2], .024), (LB[1], LB[2], .026), (TO[1], TO[2], .020), (Y2 - .118, RR + .040, .024), (Y2 - .118, RR - .052, .024)], .070, .044, MACH)
    hb = lathe("HubBearing_" + n, (xi - .012, Y2, RR), (xo + .06, Y2, RR), [(0, .040), (.002, .0435), (.056, .0435), (.056, .062), (.0645, .062), (.0645, .030)], M_, METAL, 56)
    for o in (up, hb):
        if s < 0:
            for v in o.data.vertices: v.co.x = -v.co.x
            o.data.flip_normals(); weighted_normals(o) if o.data.has_custom_normals else None
    arm("WishboneUpper_" + n, sx(UI[0], s), sx(UI[1], s), sx(UB, s), .020, MACH, .036)
    arm("WishboneLower_" + n, sx(LI[0], s), sx(LI[1], s), sx(LB, s), .022, MACH, .040)
    link("ToeLink_" + n, sx(TI, s), sx(TO, s), .0125, M_, WHITE, .0135, (0, .25, 1))
    # rocker plates bolted on the front leg of the upper wishbone, they push the shock directly
    pf, po = V3(sx(UI[0], s)), V3(sx(UB, s))
    M = basis(pf, po - pf, (0, 0, 1))
    P = [(.128, .016), (.225, .014), (.236, .024), (.020, .124), (-.012, .128), (-.034, .110), (-.043, .085), (-.046, .050), (-.038, .034), (-.020, .031), (.020, .031), (.034, .018), (.042, -.006), (.112, -.006)]
    for k, dz in ((1, .0235), (2, -.0235)):
        plate("RockerPlate_%s%d" % (n, k), round_poly(P, .007, 5), .005, M @ Matrix.Translation((0, .004, dz)), M_, AERO)
    w = np.array(M)[:3, 2]
    for u, v in ((.055, .045), (.150, .026), (.205, .022), (.080, .003)):
        c = V3(M @ Vector((u, v + .004, .026)))
        bolt(c, w, .0055, .005, .052)
        lathe("_s", c - w * .049, c - w * .003, [(0, .0070), (.046, .0070)], TMP, METAL, 20) if False else None
    eye = V3(M @ Vector((-.016, .112, 0)))
    bolt(eye + w * .026, w, .0075, .007, .052)
    base = V3((s * .122, 2.590, .508))
    coilover("Shock_" + n, base, eye, M_)
    # roll bar drop link and bar
    lo = V3(M @ Vector((-.032, .046, 0)))
    bolt(lo + w * .026, w, .0055, .005, .052)
    low = V3((s * .392, 2.640, .385))
    link("RollBarLink_" + n, lo, low, .0070, M_, MACH, .0100, w)
    plate("RollBarLever_" + n, round_poly([(-.012, -.012), (.125, -.010), (.135, 0), (.125, .010), (-.012, .012)], .008, 4), .009, basis((s * .392, 2.640 + .013, .385), (0, -1, .10), (0, 0, 1)), M_, MACH)
    # half shaft, plunging joint, carbon-shrouded outer joint
    a, b = V3((s * .150, Y2, RR)), V3((s * (xi - .012), Y2, RR))
    LL = np.linalg.norm(b - a)
    lathe("DriveShaft_" + L, a, b, [(.05, .0165), (.058, .0185), (LL - .10, .0185), (LL - .09, .0165), (LL - .02, .0165)], M_, BRONZE, 36)
    j = lathe("DriveJointInner_" + L, a - V3((s * .030, 0, 0)), b, [(0, .046), (.003, .0490), (.030, .0490), (.030, .0555), (.0325, .0580), (.084, .0580), (.0865, .0555), (.0865, .046), (.092, .040), (.106, .026), (.118, .0200)], M_, METAL, 72)
    sl = [prism("_s", [(Y2 + r_ * math.cos(q) + dq * -math.sin(q), RR + r_ * math.sin(q) + dq * math.cos(q)) for r_, dq in ((.0535, -.0025), (.0535, .0025), (.07, .0025), (.07, -.0025))], *sorted((s * .160, s * .1985)), "x", TMP, METAL) for q in np.linspace(0, 2 * math.pi, 19)[:-1]]
    boolean(j, join(sl, "_s"), "DIFFERENCE"); finish(j, True, 32)
    lathe("DriveJointOuter_" + L, b, a, [(-.004, .036), (0, .054), (.010, .066), (.030, .0705), (.050, .0680), (.066, .056), (.074, .044), (.078, .033), (.082, .0325), (.094, .029), (.094, .020)], M_, AERO, 64)
    # brake cooling hose
    bellows("BrakeHose_" + n, [(s * .545, 2.380, .300), (s * .575, 2.460, .305), (s * .612, 2.560, .330), (s * (xi - .038), 2.622, .350), (s * (xi - .014), 2.648, .352)], .030, M_, AERO)


both(rear_corner)
flush("Fasteners_Suspension_R")
rollbar = rod("RollBar_R", (-.396, 2.522, .398), (.396, 2.522, .398), .0105, M_, MACH)

# ----------------------------------------------------------------- front axle (layout by analogy, not visible on references)
UBf, LBf, TOf = (.742, .012, .466), (.757, -.006, .170), (.750, -.150, .318)
UIf, LIf, TIf = ((.440, -.150, .448), (.440, .165, .448)), ((.360, -.170, .160), (.360, .185, .160)), (.345, -.200, .305)


def front_corner(s, L):
    n = "F" + L
    xo, xi = xbF - DISC_T / 2 - .016, xbF - DISC_T / 2 - .044
    up = upright("Upright_" + n, 1, xi, xo, (0, RF), [(UBf[1], UBf[2], .022), (LBf[1], LBf[2], .024), (TOf[1], TOf[2], .018), (.118, RF + .062, .022), (.118, RF - .062, .022)], .062, .036, MACH)
    hb = lathe("HubBearing_" + n, (xi - .010, 0, RF), (xo + .06, 0, RF), [(0, .030), (.002, .0355), (.054, .0355), (.054, .056), (.0605, .056), (.0605, .030)], M_, METAL, 56)
    for o in (up, hb):
        if s < 0:
            for v in o.data.vertices: v.co.x = -v.co.x
            o.data.flip_normals(); weighted_normals(o) if o.data.has_custom_normals else None
    arm("WishboneUpper_" + n, sx(UIf[0], s), sx(UIf[1], s), sx(UBf, s), .018, MACH, .032)
    arm("WishboneLower_" + n, sx(LIf[0], s), sx(LIf[1], s), sx(LBf, s), .020, MACH, .036)
    link("TieRod_" + L, sx(TIf, s), sx(TOf, s), .0095, M_, MACH, .0115, (0, .2, 1))
    # pull rod and low rocker
    R0 = V3((s * .405, -.205, .185))
    M = basis(R0, (s, 0, 0), (0, 0, 1))
    P = round_poly([(-.030, -.012), (0, -.020), (.030, -.010), (.066, .030), (.060, .046), (.046, .046), (.006, .018), (-.022, .060), (-.040, .058), (-.042, .042)], .008, 4)
    for k, dy in ((1, .016), (2, -.016)):
        plate("RockerPlate_%s%d" % (n, k), P, .0045, M @ Matrix.Translation((0, 0, dy)), M_, AERO)
    rod("RockerPivot_" + n, R0 - V3((0, .030, 0)), R0 + V3((0, .030, 0)), .0095, M_, METAL)
    link("PullRod_" + L, R0 + V3((s * .055, 0, .036)), (s * .700, -.020, .436), .0085, M_, MACH, .0110, (0, 1, 0))
    coilover("Shock_" + n, (s * .098, -.205, .235), R0 + V3((s * -.032, 0, .050)), M_, .0310, .0185, 5.6)


both(front_corner)
rod("SteeringRack", (-.325, -.200, .305), (.325, -.200, .305), .0190, M_, MACH)
lathe("SteeringRackPinion", (.205, -.200, .305), (.205, -.110, .355), [(-.03, .022), (-.028, .026), (.030, .026), (.034, .018), (.046, .018), (.048, .009), (.074, .009)], M_, CAST, 32)
fb = prism("FrontSubframe", round_poly([(-.36, .125), (.36, .125), (.380, .145), (.380, .180), (.330, .215), (.330, .430), (.410, .436), (.410, .470), (.300, .475), (.255, .400), (-.255, .400), (-.300, .475), (-.410, .470), (-.410, .436), (-.330, .430), (-.330, .215), (-.380, .180), (-.380, .145)], .012, 3), -.136, -.128, "y", M_, MACH)
boolean(fb, prism("_w", round_poly([(-.235, .200), (.235, .200), (.225, .360), (-.225, .360)], .02, 4), -.2, 0, "y", TMP), "DIFFERENCE")
panel_finish(fb, .0015, 40, 2)
for s, L in SIDES:
    for z, x in ((.448, .440), (.160, .360)):
        rod("FrontPivot_%s%s" % ("U" if z > .3 else "L", L), (s * x, -.180, z), (s * x, .205, z), .0085, M_, METAL)

# ----------------------------------------------------------------- monocoque front, narrowed so that the wishbones fit
IN = C["Interior"]


def tub(y, w, sill):
    a = [(0, .1035), (w * .97, .1035), (w, .125), (w, sill), (w - .02, sill + .012), (w - .135, sill + .012), (w - .160, sill - .010), (w - .185, .150), (w - .205, .134), (0, .134)]
    return [(x, y, z) for x, z in a] + [(-x, y, z) for x, z in a[::-1] if x > 0]


Rm = [(-.124, .322, .40), (.05, .330, .40), (.215, .332, .385), (.340, .560, .300), (.43, .700, .286), (.50, .835, .286), (.80, .842, .286), (1.05, .842, .288), (1.40, .846, .300), (1.62, .852, .305)]
P = Akima1DInterpolator([r[0] for r in Rm], np.array(Rm)[:, 1:], method="makima") if "Akima1DInterpolator" in globals() else None
if P is None:
    from scipy.interpolate import PchipInterpolator
    P = PchipInterpolator([r[0] for r in Rm], np.array(Rm)[:, 1:])
panel_finish(skin("Monocoque_Tub", [tub(y, *P(y)) for y in np.linspace(-.124, 1.62, 70)], IN, AERO, angle=40), .003, 40, 2)
panel_finish(prism("Monocoque_FrontBulkhead", sym([(0, .134), (.318, .134), (.322, .40), (.330, .52), (.30, .585), (0, .600)]), -.126, -.112, "y", IN, AERO), .002)

# ----------------------------------------------------------------- V12
tick("engine")
CR = np.array([0, .250])                                  # crankshaft (x, z)
a30, b30 = np.array([.5, math.sqrt(3) / 2]), np.array([math.sqrt(3) / 2, -.5])
bk = lambda s, u, v: (s * (CR[0] + a30[0] * u + b30[0] * v), CR[1] + a30[1] * u + b30[1] * v)     # u along the bank, v outwards
Y0, Y1 = 1.690, 2.345
CYL = [1.752 + i * .1015 for i in range(6)]
half = [(0, .113), (.120, .113), (.138, .128), (.150, .200), (.158, .250)] + [bk(1, .10, .088)[:2], bk(1, .215, .088)[:2], bk(1, .215, -.080)[:2]] + [(0, .425)]
bl = prism("Engine_Block", sym(half), Y0 + .012, Y1 - .012, "y", M_, CAST)
for s in (1, -1):                                         # ribs and freeze plugs on the crankcase
    for y in CYL:
        boolean(bl, prism("_r", [(.146 * s, .135), (.156 * s, .135), (.168 * s, .250), (.156 * s, .262)], y - .046, y - .040, "y", TMP, CAST), "UNION")
panel_finish(bl, .0025, 38, 2)
sump = prism("Engine_Sump", round_poly([(-.128, .1025), (.128, .1025), (.136, .1125), (-.136, .1125)], .003, 2), Y0 + .02, Y1 - .02, "y", M_, MACH)
fr = prism("Engine_RearPlate", sym([(0, .118), (.130, .118), (.172, .200), (.178, .300)] + [bk(1, .205, .098), bk(1, .225, .02), bk(1, .215, -.07)] + [(0, .432)]), Y1 - .014, Y1 + .008, "y", M_, CAST)
panel_finish(fr, .002, 38, 2)


def bank(s, L):
    f = lambda pts: [bk(s, u, v) for u, v in pts]
    hd = prism("Engine_Head_" + L, f([(.216, -.082), (.216, .090), (.300, .094), (.332, .080), (.332, -.078), (.262, -.090)]), Y0 + .010, Y1 - .010, "y", M_, CAST)
    for y in CYL:                                         # exhaust port bosses
        boolean(hd, lathe("_e", (bk(s, .262, .080)[0], y, bk(s, .262, .080)[1]), (bk(s, .262, .2)[0], y, bk(s, .262, .2)[1]), [(0, .026), (.020, .026)], TMP, CAST, 28), "UNION")
    panel_finish(hd, .002, 38, 2)
    # gold cam cover: broad flange, two cam humps
    cv = prism("Engine_CamCover_" + L, f([(.334, -.086), (.334, .088), (.342, .090), (.360, .084), (.384, .066), (.392, .044), (.388, .020), (.386, -.018), (.392, -.042), (.384, -.064), (.360, -.082), (.342, -.088)]), Y0 + .002, Y1 - .002, "y", M_, GOLD)
    for y in CYL + [CYL[-1] + .0455, CYL[0] - .046]:
        for v in (.079, -.077):
            c0, c1 = bk(s, .333, v), bk(s, .373, v)
            boolean(cv, lathe("_e", (c0[0], y - .008 if y > 2.29 else y, c0[1]), (c1[0], y - .008 if y > 2.29 else y, c1[1]), [(.004, .0085), (.030, .0085)], TMP, GOLD, 20), "UNION")
    panel_finish(cv, .0030, 34, 3)
    # carbon spark plug cover, louvred towards the front
    M = basis((bk(s, .394, 0)[0], (Y0 + Y1) / 2, bk(s, .394, 0)[1]), (0, 1, 0), (s * b30[0], 0, b30[1]))
    out = round_poly([(-.292, -.040), (-.262, -.060), (.262, -.060), (.296, -.030), (.296, .030), (.262, .060), (-.262, .060), (-.292, .040)], .016, 5)
    sg = 1 if np.array(M)[:3, 2] @ V3((s * a30[0], 0, a30[1])) > 0 else -1
    cc = prism("Engine_PlugCover_" + L, out, *sorted((-.006 * sg, .012 * sg)), "z", TMP, AERO)
    for i in range(7):
        v = -.036 + i * .012
        boolean(cc, prism("_l", round_poly([(-.262, v - .0022), (.050 - abs(i - 3) * .012, v - .0022), (.050 - abs(i - 3) * .012, v + .0022), (-.262, v + .0022)], .002, 3), *sorted((.0065 * sg, .03 * sg)), "z", TMP, AERO), "DIFFERENCE")
    panel_finish(cc, .0009, 40, 2)
    cc.data.transform(M); TMP.objects.unlink(cc); M_.objects.link(cc)
    nrm = V3((s * a30[0], 0, a30[1]))
    for u, v in ((-.272, .030), (-.272, -.030), (.276, .024), (.276, -.024), (0, .054), (0, -.054)):
        p = V3(M @ Vector((u, v, .012 * sg)))
        bolt(p, nrm, .0038, .0032)
    # coil pack behind the bank: black block with six plug connectors
    cM = basis((bk(s, .300, 0)[0], Y1 + .050, bk(s, .300, 0)[1]), (s * b30[0], 0, b30[1]), (0, 1, 0))
    up = 1 if np.array(cM)[:3, 2] @ nrm > 0 else -1
    pk = prism("Engine_CoilPack_" + L, round_poly([(-.075, -.034), (.075, -.034), (.075, .034), (-.075, .034)], .006, 3), *((.0, .038) if up > 0 else (-.038, 0)), "z", TMP, DARK)
    for i in range(3):
        for j in (-1, 1):
            c = Vector((-.048 + i * .048, j * .016, .036 * up))
            boolean(pk, lathe("_t", c, c + Vector((0, 0, up)), [(0, .0125), (.012, .0125), (.014, .0105), (.034, .0095), (.036, .0110), (.044, .0110), (.046, .0085)], TMP, DARK, 20), "UNION")
    panel_finish(pk, .0010, 40, 2)
    pk.data.transform(cM); TMP.objects.unlink(pk); M_.objects.link(pk)
    lead = []
    for i in range(3):                                    # plug leads run under the cover
        a = V3(cM @ Vector((-.048 + i * .048, -.016 , .082 * up)))
        e = V3(M @ Vector((.285, (-.020 + i * .020), 0.000)))
        lead.append(tube("_w", curve([a, a + nrm * .010 + V3((0, -.012, 0)), (a + e) / 2 + nrm * .016, e], 18), .0042, TMP, SEAL, 10))
    q = join(lead, "Engine_PlugLeads_" + L); TMP.objects.unlink(q); M_.objects.link(q)
    # coil bracket
    c = bk(s, .300, 0)
    prism("Engine_CoilBracket_" + L, [bk(s, .292, -.070), bk(s, .299, -.070), bk(s, .299, .070), bk(s, .292, .070)], Y1 + .004, Y1 + .084, "y", M_, MACH)


both(bank)

# intake: runners, carbon plenum, bolted flange, airbox up to the roof scoop, throttle regulator with blue fittings
for s, L in SIDES:
    ru = []
    for y in CYL:
        a, b = bk(s, .285, -.070), (s * .050, .575)
        ru.append(tube("_r", curve([(a[0], y, a[1]), (a[0] - s * .020, y, a[1] + .012), (s * .054, y, .530), (b[0], y, b[1])], 14), .0205, TMP, CAST, 22))
        ru.append(lathe("_r", (a[0] - s * .006, y, a[1] + .004), (a[0] - s * .030, y, a[1] + .018), [(0, .026), (.006, .026), (.007, .0245)], TMP, METAL, 22))
    q = join(ru, "Engine_IntakeRunners_" + L); TMP.objects.unlink(q); M_.objects.link(q)


def psec(y, k, dz=0):
    P = [(0, .548), (.062, .548), (.080, .585), (.094, .634), (.150, .682), (.172, .700), (.170, .718), (.150, .738), (.100, .746), (0, .748)]
    return [(x * k, y, .64 + (z - .64) * k + dz) for x, z in P] + [(-x * k, y, .64 + (z - .64) * k + dz) for x, z in P[-2:0:-1]]


pl = skin("Intake_Plenum", [psec(y, k) for y, k in ((1.700, .90), (1.704, .955), (1.716, .990), (1.74, 1), (2.27, 1), (2.300, .985), (2.322, .93), (2.332, .84), (2.336, .70))], M_, AERO, angle=60)
fl = prism("Intake_Flange", round_poly([(-.178, 1.690), (.178, 1.690), (.178, 2.000), (-.178, 2.000)], .012, 4), .752, .764, "z", M_, AERO)
panel_finish(fl, .0015)
skin("Intake_Neck", [[(x * k, 1.845 + (y - 1.845) * k, z) for x, y in round_poly([(-.158, 1.705), (.158, 1.705), (.158, 1.985), (-.158, 1.985)], .03, 5)] for k, z in ((1, .735), (.985, .7525))], M_, AERO)
bx = []
for z, x, y0, y1 in ((.764, .162, 1.703, 1.985), (.782, .158, 1.706, 1.975), (.815, .142, 1.712, 1.935), (.860, .126, 1.716, 1.890), (.905, .117, 1.716, 1.860), (.950, .113, 1.712, 1.842), (.985, .112, 1.706, 1.836)):
    bx.append([(p[0], p[1], z - (.030 * (p[1] - y0) / (y1 - y0) if z > .9 else 0)) for p in round_poly([(-x, y0), (x, y0), (x * .82, y1), (0, y1 + .012), (-x * .82, y1)], .022, 5)])
ab = skin("Intake_Airbox", bx, M_, AERO, angle=50)
for x in (-.168, -.084, 0, .084, .168):
    for y in (1.698, 1.992):
        bolt((x, y, .764), (0, 0, 1), .0036, .0032)
for y in (1.77, 1.845, 1.92):
    for x in (-.171, .171): bolt((x, y, .764), (0, 0, 1), .0036, .0032)
flush("Fasteners_Engine")
rg = prism("Intake_Regulator", round_poly([(-.024, .560), (.024, .560), (.024, .640), (-.024, .640)], .005, 3), 2.334, 2.372, "y", M_, DARK)
panel_finish(rg, .0015)
lathe("Intake_RegulatorBody", (0, 2.356, .562), (0, 2.356, .400), [(0, .017), (.012, .017), (.013, .0135), (.040, .0135), (.042, .011), (.052, .011)], M_, METAL, 28)
ft, hs = [], []
for p, d, q in (((0, 2.353, .640), (0, 0, 1), [(0, 2.353, .690), (-.030, 2.358, .712), (-.078, 2.372, .704), (-.090, 2.390, .650), (-.060, 2.408, .585), (-.036, 2.420, .490)]),
                ((.024, 2.353, .604), (1, 0, 0), [(.046, 2.353, .606), (.062, 2.355, .592), (.062, 2.360, .555), (.040, 2.372, .470)]),
                ((-.024, 2.353, .604), (-1, 0, 0), [(-.046, 2.353, .606), (-.060, 2.355, .592), (-.058, 2.360, .555), (-.036, 2.368, .470)])):
    p, d = V3(p), V3(d)
    ft.append(lathe("_f", p, p + d, [(0, .0105), (.006, .0105), (.0065, .0085), (.012, .0085)], TMP, BLUE, 6))
    e = V3(q[0]); g = V3(q[1])
    ft.append(tube("_f", curve([p + d * .010, e, (e + g) / 2 + (e - p) * .10, g], 14), .0085, TMP, BLUE, 18))
    hs.append(tube("_h", curve([(e + g) / 2 + (e - p) * .08] + [V3(k) for k in q[1:]], 30), .0135, TMP, HOSE, 18))
for l_, n_ in ((ft, "Intake_Fittings"), (hs, "Intake_FuelHoses")):
    q = join(l_, n_); TMP.objects.unlink(q); M_.objects.link(q)

# ----------------------------------------------------------------- exhaust: 3 + 3 primaries, two collectors a side, four tips
tick("exhaust")


ZL, ZU = .4765, .5425                                                # lower tips sit just above the lip of the rear ring


def exhaust(s, L):
    prim, flg = [], []
    LANE = [(.392, .268), (.392, .312), (.392, .356), (.334, .246), (.334, .290), (.334, .334)]
    EA, EB = V3((.378, 2.425, .300)), V3((.302, 2.425, .262))
    tri = [(.0215, -.012), (-.0215, -.012), (0, .025)]
    for i, y in enumerate(CYL):
        x0, z0 = bk(1, .262, .096)
        x1, z1 = bk(1, .262, .128)
        lx, lz = LANE[i]
        E = EA if i < 3 else EB
        o = {0: (.0, -.0250), 1: (.0215, .0125), 2: (-.0215, .0125)}[i % 3]
        e = E + V3((o[0], 0, o[1]))
        ye = min(y + .075, 2.33)
        pts = [(x0, y, z0), (x1, y, z1), ((x1 + lx) / 2 + .022, y + .012, (z1 + lz) / 2 + (.020 if i < 3 else .030)), (lx, ye, lz)]
        if 2.36 - ye > .10: pts.append((lx, (ye + 2.36) / 2, lz))
        pts += [((lx + e[0]) / 2, 2.375, (lz + e[2]) / 2), tuple(e)]
        prim.append(tube("_p", curve([sx(p, s) for p in pts], 60), .0190, TMP, CERAM, 22))
        d = V3((s * b30[0], 0, b30[1])); c = V3((s * bk(1, .262, .1)[0], y, bk(1, .262, .1)[1]))
        flg.append(plate("_g", round_poly([(-.040, -.013), (0, -.027), (.040, -.013), (.040, .013), (0, .027), (-.040, .013)], .010, 4), .007, basis(c + d * .0035, (0, 1, 0), (s * a30[0], 0, a30[1])), TMP, METAL, bevel=0))
    q = join(prim, "Exhaust_Primaries_" + L); TMP.objects.unlink(q); M_.objects.link(q)
    q = join(flg, "Exhaust_Flanges_" + L); TMP.objects.unlink(q); M_.objects.link(q)
    RUN = {"1": [tuple(EA + V3((0, .070, -.012))), (.366, 2.56, .262), (.354, 2.70, .252), (.356, 2.88, .256), (.388, 3.02, .285), (.395, 3.13, .328), (.340, 3.250, .385), (.215, 3.350, .445), (.100, 3.428, .505), (.0372, 3.500, ZU)],
           "2": [tuple(EB + V3((0, .070, -.012))), (.288, 2.56, .252), (.276, 2.70, .250), (.280, 2.88, .250), (.315, 3.02, .264), (.325, 3.12, .292), (.270, 3.235, .328), (.165, 3.345, .382), (.078, 3.430, .440), (.0372, 3.500, ZL)]}
    for k, E in (("1", EA), ("2", EB)):
        # collector: three-lobed cone closing to a round pipe
        rings = []
        for t in np.linspace(0, 1, 12):
            c = E + (V3(RUN[k][0]) - E) * t
            m = 1 - t
            ring_ = []
            for q in np.linspace(0, 2 * math.pi, 48, endpoint=False):
                rr = max(max((o[0] * math.cos(q) + o[1] * math.sin(q)) + math.sqrt(max(0, .0202 ** 2 - (o[0] * math.sin(q) - o[1] * math.cos(q)) ** 2)) if abs(o[0] * math.sin(q) - o[1] * math.cos(q)) < .0202 else 0 for o in ((0, -.0250), (.0215, .0125), (-.0215, .0125))), .024)
                r_ = rr * m + .0288 * t
                ring_.append((s * (c[0] + r_ * math.cos(q)), c[1], c[2] + r_ * math.sin(q)))
            rings.append(ring_)
        skin("Exhaust_Collector_%s%s" % (L, k), rings, M_, CERAM, angle=60)
        pipe("Exhaust_Pipe_%s%s" % (L, k), [sx(p, s) for p in RUN[k]], .0285, CERAM, n=110, seg=32)
        c = V3(sx(RUN[k][-1], s))
        t = lathe("Exhaust_%s%s" % (L, k), c - V3((0, .006, 0)), c + V3((0, .5, 0)), [(0, .0310), (.214, .0310), (.228, .0312), (.237, .0319), (.2405, .0322), (.2430, .0318), (.2430, .0304), (.236, .0299), (.222, .0296), (.05, .0296), (.05, .001)], M_, TITAN, 72)
        # lambda sensor
        a = V3(sx(RUN[k][1], s)); u = V3((s * .25, -.15, 1)); u /= np.linalg.norm(u)
        lathe("Exhaust_Lambda_%s%s" % (L, k), a + u * .026, a + u, [(0, .0095), (.008, .0095), (.0085, .0110), (.016, .0110), (.0165, .0080), (.045, .0075), (.047, .0050), (.060, .0045)], M_, BRONZE, 6 if False else 24)


both(exhaust)
# hanger plate round the upper tips
hg = prism("Exhaust_Hanger", round_poly([(-.085, .530), (-.085, .575), (-.050, .594), (-.018, .590), (0, .580), (.018, .590), (.050, .594), (.085, .575), (.085, .530), (.066, .5065), (-.066, .5065)], .012, 5), 3.497, 3.501, "y", M_, BRONZE)
for x in (-.0372, .0372): boolean(hg, prism("_h", disc_poly((x, ZU), .0318, 48), 3.4, 3.6, "y", TMP), "DIFFERENCE")
boolean(hg, prism("_h", disc_poly((0, .506), .013, 32), 3.4, 3.6, "y", TMP), "DIFFERENCE")
panel_finish(hg, .0008)
for x, z in ((-.0372, ZL), (.0372, ZL), (-.0372, ZU), (.0372, ZU)):
    boolean(OB["RearGrille"], prism("_h", disc_poly((x, z), .0385, 40), 3.45, 3.60, "y", TMP), "DIFFERENCE")
for x in (-.045, .045): bolt((x, 3.501, .584), (0, 1, 0), .0040, .0035)

# ----------------------------------------------------------------- gearbox
tick("gearbox and frame")
gs = []
for y, w, z0, z1, k in ((2.353, .176, .120, .430, .06), (2.420, .168, .125, .436, .05), (2.500, .135, .130, .452, .035), (2.560, .118, .135, .474, .030), (2.660, .116, .140, .478, .030), (2.730, .108, .145, .462, .028),
                        (2.850, .102, .150, .448, .026), (2.930, .094, .165, .425, .024), (3.020, .086, .185, .408, .022), (3.100, .080, .200, .392, .020)):
    gs.append([(x, y, z) for x, z in round_poly([(-w, z0 + .02), (-w * .8, z0), (w * .8, z0), (w, z0 + .02), (w, z1 - .05), (w * .62, z1), (-w * .62, z1), (-w, z1 - .05)], k * .7, 4)])
gb = skin("Gearbox", gs, M_, CAST, angle=50)
for s in (1, -1):
    boolean(gb, lathe("_g", (s * .040, 2.590, .430), (s * .122, 2.590, .508), [(0, .070), (.035, .058), (.060, .042), (.076, .030), (.086, .025)], TMP, CAST, 48), "UNION")     # shock towers
    boolean(gb, prism("_g", [(s * .150 - .020, .50), (s * .150 + .020, .50), (s * .150 + .020, .62), (s * .150 - .020, .62)], 2.5795, 2.6005, "y", TMP, CAST), "DIFFERENCE") if False else None
    boolean(gb, lathe("_g", (s * .070, Y2, RR), (s * .5, Y2, RR), [(0, .088), (.030, .080), (.050, .070), (.052, .0)], TMP, CAST, 56), "UNION")                                        # differential housings
    for y in (3.050,):
        for z in (.232, .350):
            boolean(gb, lathe("_g", (s * .060, y, z), (s * .5, y, z), [(0, .034), (.026, .030), (.034, .028)], TMP, CAST, 32), "UNION")
    for y in (2.470, 2.700, 2.890):
        boolean(gb, prism("_g", [(s * .09, .17), (s * .126, .19), (s * .126, .34), (s * .09, .40)] if s > 0 else [(s * .09, .17), (s * .09, .40), (s * .126, .34), (s * .126, .19)], y - .004, y + .004, "y", TMP, CAST), "UNION")
# selector cover with six studs
cvp = [(-.052, 2.690), (.052, 2.690), (.058, 2.720), (.030, 2.752), (.030, 2.820), (.058, 2.852), (.050, 2.880), (-.050, 2.880), (-.058, 2.852), (-.030, 2.820), (-.030, 2.752), (-.058, 2.720)]
boolean(gb, prism("_g", round_poly(cvp, .010, 4), .42, .486, "z", TMP, CAST), "UNION")
boolean(gb, lathe("_g", (0, 2.785, .470), (0, 2.785, .52), [(0, .0225), (.024, .0205), (.026, .018)], TMP, CAST, 32), "UNION")
boolean(gb, prism("_g", round_poly([(-.049, 2.657), (.049, 2.657), (.012, 2.577), (-.012, 2.577)], .010, 4), .43, .492, "z", TMP, CAST), "UNION")
panel_finish(gb, .0028, 38, 2, .0008)
gt = bvh(gb)
for x, y in ((-.044, 2.708), (.044, 2.708), (-.044, 2.866), (.044, 2.866), (-.020, 2.862), (.020, 2.862)):
    bolt((x, y, .486), (0, 0, 1), .0065, .008)
for q in np.linspace(.35, math.pi - .35, 9):              # bell housing flange
    bolt((.166 * math.cos(q) * .98, 2.372, .285 + .150 * math.sin(q)), (0, 1, 0), .0050, .005)
flush("Fasteners_Gearbox")
bh = prism("Gearbox_Flange", sym([(0, .118), (.130, .118), (.176, .160), (.184, .250), (.182, .380), (.150, .444), (0, .448)]), 2.352, 2.366, "y", M_, CAST)
panel_finish(bh, .002)
for s in (1, -1):                                         # filler caps
    lathe("Gearbox_Cap_%s" % ("L" if s > 0 else "R"), (s * .034, 2.965, .410), (s * .034, 2.965, .6), [(0, .015), (.010, .015), (.011, .0185), (.022, .0185), (.026, .0150), (.030, .0120)], M_, CHROME, 8)
for s, L in SIDES:                                        # clevis that takes the damper eye
    for k, dy in ((1, .0165), (2, -.0165)):
        plate("ShockClevis_%s%d" % (L, k), round_poly([(-.026, -.034), (.022, -.034), (.018, .012), (0, .020), (-.018, .012)], .009, 4), .006, basis((s * .122, 2.590 + dy, .508), (1, 0, 0), (0, 0, 1)), M_, CAST)
    bolt((s * .122, 2.6105, .508), (0, 1, 0), .0075, .007, .041)
pt = prism("Gearbox_Badge", round_poly([(-.042, 2.652), (.042, 2.652), (.008, 2.584), (-.008, 2.584)], .008, 4), .4915, .4965, "z", M_, WHITE)
panel_finish(pt, .0006)

# ----------------------------------------------------------------- frame: tubes from the tub, nodes, white plates, rear cradle
NODE = .478


def frame(s, L):
    # longitudinal node beam carrying the wishbone pivots
    nb = rod("Frame_NodeTube_" + L, (s * .448, 2.560, NODE - .046), (s * .448, 2.985, NODE - .046), .0190, M_, MACH)
    for k, y in enumerate((2.636, 2.708, 2.872, 2.944), 1):
        plate("Frame_PivotLug_%s%d" % (L, k), round_poly([(-.030, -.055), (.014, -.055), (.023, -.012), (.018, .012), (0, .019), (-.018, .012)], .007, 4), .006, basis((s * .465, y, NODE), (s, 0, 0), (0, 0, 1)), M_, MACH)
    for y in (2.672, 2.908): bolt((s * .465, y + .039, NODE), (0, 1, 0), .0078, .007, .078)
    # main tube to the tub, polished strut to the roof
    rod("Frame_MainTube_" + L, (s * .612, 1.618, .560), (s * .455, 2.575, NODE - .040), .0215, M_, MACH, 36)
    lathe("Frame_RoofStrut_" + L, (s * .402, 1.618, .905), (s * .446, 2.560, .487), [(0, .0100), (.030, .0100), (.045, .0150), (.985, .0150), (1.000, .0100), (1.028, .0100)], M_, CHROME, 32)
    plate("Frame_StrutLug_" + L, round_poly([(-.016, -.050), (.016, -.050), (.014, .012), (-.014, .012)], .007, 4), .012, basis((s * .446, 2.560, .483), (0, 1, 0), (0, 0, 1)), M_, MACH)
    plate("Frame_RoofFoot_" + L, round_poly([(-.030, -.026), (.030, -.026), (.030, .026), (-.030, .026)], .010, 4), .010, basis((s * .402, 1.619, .905), (1, 0, 0), (0, 0, 1)), M_, MACH)
    plate("Frame_MainFoot_" + L, round_poly([(-.036, -.036), (.036, -.036), (.036, .036), (-.036, .036)], .012, 4), .010, basis((s * .612, 1.619, .560), (1, 0, 0), (0, 0, 1)), M_, MACH)
    # lower rail and diagonals
    rod("Frame_LowerRail_" + L, (s * .520, 1.626, .143), (s * .300, 2.500, .143), .0150, M_, MACH)
    rod("Frame_LowerRailRear_" + L, (s * .300, 2.500, .143), (s * .300, 3.060, .143), .0150, M_, MACH)
    rod("Frame_Diagonal_" + L, (s * .425, 2.000, .146), (s * .449, 2.580, NODE - .050), .0125, M_, MACH)
    rod("Frame_Post_" + L, (s * .300, 3.045, .146), (s * .070, 3.052, .262), .0110, M_, MACH)
    for y in (2.482, 2.558, 2.947, 3.022):
        plate("Frame_LowerLug_%s%d" % (L, round(y * 1000)), round_poly([(-.020, -.046), (.018, -.046), (.020, .006), (0, .017), (-.018, .006)], .006, 4), .006, basis((s * .300, y, .192), (s, 0, 0), (0, 0, 1)), M_, MACH)
    # white tie plates: node to gearbox, broad at the gearbox
    a, b = V3((s * .468, 2.970, NODE - .006)), V3((s * .078, 3.040, .428))
    L_ = np.linalg.norm(b - a)
    p = plate("Frame_TiePlate_" + L, round_poly([(-.012, -.020), (L_ * .5, -.034), (L_ + .012, -.040), (L_ + .012, .052), (L_ - .020, .062), (-.012, .020)], .006, 4), .007, basis(a, b - a, (0, 1, 0)), M_, WHITE)
    bolt(a + V3((0, 0, .005)), (0, 0, 1), .0055, .005)
    # machined truss below the plate
    a, b = V3((s * .440, 2.985, .425)), V3((s * .100, 3.052, .330))
    L_ = np.linalg.norm(b - a)
    out = [(-.014, -.016), (L_ * .55, -.060), (L_, -.030), (L_ + .012, -.010), (L_ + .012, .022), (L_, .034), (-.014, .016)]
    h1 = [(.045, -.010), (L_ * .50, -.040), (L_ * .52, -.006), (.050, .004)]
    h2 = [(L_ * .60, -.040), (L_ * .93, -.018), (L_ * .93, .004), (L_ * .60, -.004)]
    plate("Frame_Truss_" + L, round_poly(out, .008, 4), .016, basis(a, b - a, (0, 0, 1)), M_, MACH, [round_poly(h1, .005, 3), round_poly(h2, .005, 3)], .0016)
    # stay to the diffuser
    link("DiffuserStay_" + L, (s * .470, 2.996, .425), (s * .600, 3.530, .200), .0085, M_, MACH, .0100, (1, 0, 0))
    # rear cradle side plate, bracket block, V legs
    cr_ = [(3.045, .372), (3.045, .328), (3.120, .322), (3.250, .425), (3.335, .518), (3.462, .522), (3.462, .550), (3.300, .550), (3.120, .400)]
    c = prism("Cradle_Side_" + L, round_poly(cr_, .008, 4), *sorted((s * .146, s * .160)), "x", M_, WHITE)
    for h in ([(3.128, .345), (3.180, .387), (3.172, .425), (3.128, .388)], [(3.200, .404), (3.246, .441), (3.306, .508), (3.303, .528), (3.200, .448)]):
        boolean(c, prism("_h", round_poly(h, .008, 4), *sorted((s * .10, s * .20)), "x", TMP), "DIFFERENCE")
    panel_finish(c, .0016)
    for z in (.350,):
        lathe("Cradle_Mount_" + L, (s * .088, 3.050, z), (s * .160, 3.050, z), [(0, .024), (.018, .021), (.040, .015), (.058, .013)], M_, MACH, 32)
        bolt((s * .160, 3.050, z), (s, 0, 0), .0085, .008)
    bkt = prism("Cradle_Bracket_" + L, round_poly([(s * .125, 3.385), (s * .215, 3.385), (s * .215, 3.478), (s * .125, 3.478)], .008, 4), .548, .564, "z", M_, WHITE)
    for p_, r_ in (((s * .196, 3.460), .010), ((s * .168, 3.462), .007), ((s * .196, 3.405), .007)):
        boolean(bkt, prism("_h", disc_poly(p_, r_, 24), .5, .6, "z", TMP), "DIFFERENCE")
    panel_finish(bkt, .0014)
    lathe("Cradle_Pin_" + L, (s * .170, 3.420, .564), (s * .170, 3.420, .7), [(0, .017), (.003, .017), (.005, .012), (.014, .010), (.017, .0075)], M_, CHROME, 32)
    leg = basis((s * .168, 3.470, .550), V3((s * .052, 3.560, .235)) - V3((s * .168, 3.470, .550)), (0, 1, 0))
    LL = float(np.linalg.norm(V3((s * .052, 3.560, .235)) - V3((s * .168, 3.470, .550))))
    plate("Cradle_Leg_" + L, round_poly([(-.004, -.014), (LL, -.012), (LL + .004, .012), (-.004, .016)], .004, 3), .012, leg, M_, WHITE)


both(frame)
rod("Cradle_Rod_1", (-.130, 3.396, .556), (.130, 3.396, .556), .0080, M_, WHITE)
rod("Cradle_Rod_2", (-.130, 3.432, .556), (.130, 3.432, .556), .0080, M_, WHITE)
panel_finish(prism("Cradle_Foot", round_poly([(-.066, .226), (.066, .226), (.058, .250), (-.058, .250)], .006, 3), 3.545, 3.576, "y", M_, WHITE), .0014)
rod("Frame_CrossTube_F", (-.300, 2.500, .143), (.300, 2.500, .143), .0130, M_, MACH)
rod("Frame_CrossTube_R", (-.300, 3.053, .143), (.300, 3.053, .143), .0130, M_, MACH)

# ----------------------------------------------------------------- ancillaries at the bulkhead
def can(name, x, y, z0, z1, r, mat, cap=True):
    h = z1 - z0
    p = [(0, r * .92), (.004, r), (h * .46, r), (h * .465, r * 1.05), (h * .50, r * 1.05), (h * .505, r), (h * .90, r), (h * .96, r * .80), (h, r * .45)]
    if cap: p += [(h + .001, r * .48), (h + .016, r * .48), (h + .019, r * .40)]
    return lathe(name, (x, y, z0), (x, y, z0 + 1), p, M_, mat, 56)


can("OilTank", -.480, 1.722, .150, .640, .066, CHROME)
can("CoolantTank_1", .455, 1.690, .330, .600, .036, CHROME)
can("CoolantTank_2", .505, 1.772, .300, .520, .033, CHROME)
can("BrakeReservoir", .640, 1.830, .300, .455, .042, HOSE)
pipe("OilHose_1", [(-.480, 1.722, .655), (-.470, 1.722, .700), (-.420, 1.700, .720), (-.370, 1.680, .690), (-.340, 1.640, .640), (-.335, 1.612, .620)], .0100, BLUE)
pipe("OilHose_2", [(-.430, 1.750, .200), (-.360, 1.760, .175), (-.260, 1.760, .170), (-.150, 1.770, .165)], .0130, HOSE)
pipe("CoolantHose_1", [(.455, 1.690, .340), (.440, 1.700, .260), (.330, 1.720, .200), (.150, 1.735, .190)], .0130, HOSE)
pipe("CoolantHose_2", [(.505, 1.772, .310), (.470, 1.780, .240), (.440, 1.780, .200), (.420, 1.700, .190), (.420, 1.630, .190)], .0100, HOSE)
flush("Fasteners_Frame")

# wiring loom, gearbox oil line, radiator behind the nose grille
def lay(q, r):
    """Drop a cable path onto the gearbox casting."""
    o = []
    for x, y in curve([(a, b, 0) for a, b in q], 26)[:, :2]:
        h = gt.ray_cast(Vector((x, y, .60)), Vector((0, 0, -1)))[0]
        if h: o.append((x, y, h.z + r + .001))
    return o


lm = [tube("_w", curve(q, 60), r, TMP, SEAL, 12) for q, r in (
    ([(-.030, 2.366, .505), (-.050, 2.385, .480)] + lay([(-.066, 2.430), (-.070, 2.520), (-.066, 2.640), (-.070, 2.720), (-.066, 2.860), (-.058, 2.930), (-.012, 3.010), (-.010, 3.085)], .0050), .0050),
    (lay([(-.064, 2.426), (-.090, 2.440), (-.118, 2.450)], .0040) + [(-.158, 2.462, .400), (-.150, 2.475, .340)], .0040),
    ([(.030, 2.366, .505), (.046, 2.385, .480)] + lay([(.064, 2.426), (.090, 2.440), (.118, 2.450)], .0045) + [(.158, 2.462, .400), (.150, 2.475, .340)], .0045),
    ([(-.300, 1.612, .660), (-.285, 1.650, .665), (-.255, 1.690, .640), (-.250, 1.900, .630), (-.246, 2.250, .628), (-.215, 2.380, .610), (-.180, 2.440, .560)], .0055),
    ([(.300, 1.612, .660), (.285, 1.650, .665), (.255, 1.690, .640), (.250, 1.900, .630), (.246, 2.250, .628), (.215, 2.380, .610), (.180, 2.440, .560)], .0055))]
q = join(lm, "Engine_WiringLoom"); TMP.objects.unlink(q); M_.objects.link(q)
RW, RZ0, RZ1 = .448, .132, .346
cr = prism("Radiator_Core", [(-RW + .04, RZ0 + .01), (RW - .04, RZ0 + .01), (RW - .04, RZ1 - .01), (-RW + .04, RZ1 - .01)], -.652, -.618, "y", M_, DARK)
rt = [prism("_t", [(-RW + .042, z - .0012), (RW - .042, z - .0012), (RW - .042, z + .0012), (-RW + .042, z + .0012)], -.656, -.652, "y", TMP, MACH) for z in np.arange(RZ0 + .018, RZ1 - .014, .0095)]
q = join(rt, "Radiator_Tubes"); TMP.objects.unlink(q); M_.objects.link(q)
for s, L in SIDES:
    t = prism("Radiator_Tank_" + L, round_poly([(s * (RW - .042), RZ0), (s * RW, RZ0), (s * RW, RZ1), (s * (RW - .042), RZ1)], .008, 4), -.660, -.612, "y", M_, MACH)
    panel_finish(t, .003)

for L in "LR":                                            # raise the vent box so that a steered tyre clears it
    for v in OB["FenderVentWell_" + L].data.vertices: v.co.z += .014

# ----------------------------------------------------------------- hierarchy
tick("hierarchy")
root = OB["ZONDA_ROOT"]
bpy.context.view_layer.update()


def under(name, parent):
    c, p = OB[name], OB[parent]
    mw = c.matrix_world.copy(); c.parent = p; c.matrix_parent_inverse = p.matrix_world.inverted(); c.matrix_world = mw


for n in ("Engine", "Suspension_F", "Suspension_R", "RearFrame", "ExhaustSystem"):
    e = OB.new(n, None); M_.objects.link(e); e.empty_display_size = .12
    e.location = {"Engine": (0, 2.02, .25), "Suspension_F": (0, 0, RF), "Suspension_R": (0, Y2, RR), "RearFrame": (0, 2.98, .30), "ExhaustSystem": (0, 3.49, .50)}[n]
bpy.context.view_layer.update()
for t in "FR":
    for L in "LR":
        for n in ("Upright_", "HubBearing_"): under(n + t + L, "Hub_" + t + L)
        for k in "12": under("RockerPlate_%s%s%s" % (t, L, k), "WishboneUpper_" + t + L if t == "R" else "Suspension_F")
for o in list(M_.objects):
    if o.parent or o.name in ("Engine", "Suspension_F", "Suspension_R", "RearFrame", "ExhaustSystem"): continue
    k = o.name
    g = "ExhaustSystem" if k.startswith("Exhaust") else "Engine" if k.startswith(("Engine", "Radiator", "Intake", "Gearbox", "OilT", "OilH", "Coolant", "Brake", "Fasteners_Engine", "Fasteners_Gear", "ShockClevis")) and not k.startswith("BrakeHose") else \
        "RearFrame" if k.startswith(("Frame", "Cradle", "DiffuserStay", "Fasteners_Frame")) else \
        "Suspension_F" if k.startswith(("Front", "Steering", "TieRod", "PullRod")) or "_F" in k else "Suspension_R"
    under(k, g)
for n in ("Engine", "Suspension_F", "Suspension_R", "RearFrame", "ExhaustSystem"): under(n, root.name)
for o in C["Interior"].objects:
    if o.parent is None: under(o.name, root.name)
