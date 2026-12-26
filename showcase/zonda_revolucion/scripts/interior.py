"""Stage 4 cabin, laid out after photos of the Zonda R cockpit and close-ups of the Revolucion wheel and centre panel."""
from scipy.interpolate import PchipInterpolator
IN, AP = C["Interior"], []
SIDES = ((1, "L"), (-1, "R"))
tick("tub")


def keep(ob, name=None):
    """Move a finished part from the scratch collection into the interior."""
    if name: ob.name = ob.data.name = name
    if ob.users_collection[0] is TMP:
        TMP.objects.unlink(ob); IN.objects.link(ob)
    return ob


def turn(M, xy, z, prof, mat, seg=32, name="_t", coll=None):
    """Turned part standing on a local plane: profile = (height, radius)."""
    a, b = M @ Vector((xy[0], xy[1], z)), M @ Vector((xy[0], xy[1], z + 1))
    return lathe(name, a, b, prof, coll or TMP, mat, seg)


def flat(name, poly, z0, z1, M, mat, holes=(), bevel=.001, seg=2, coll=None):
    """Extruded plate in a local frame."""
    o = prism(name, poly, z0, z1, "z", coll or IN, mat)
    for h in holes: boolean(o, prism("_h", h, z0 - .05, z1 + .05, "z", TMP), "DIFFERENCE")
    if bevel: panel_finish(o, bevel, 40, seg)
    o.data.transform(M)
    return o


def screw(M, xy, z=0, r=.0045):
    return turn(M, xy, z, [(-.001, r), (.0010, r), (.0024, r * .62), (.0024, r * .40), (.0012, r * .38)], CHROME, 16)


def button(M, xy, mat, z=0, r=.0085):
    a = turn(M, xy, z, [(-.001, r * 1.42), (.0022, r * 1.42), (.0034, r * 1.25), (.0034, r * 1.04), (.0010, r * 1.02)], TRIM, 28)
    b = turn(M, xy, z, [(0, r * .98), (.0060, r * .98), (.0085, r * .84), (.0098, r * .50)], mat, 28)
    return a, b


def toggle(M, xy, z=0, tilt=.35, s=1.0):
    a = turn(M, xy, z, [(-.001, .0078 * s), (.0024, .0078 * s), (.0030, .0062 * s), (.0062, .0056 * s), (.0070, .0044 * s)], TRIM, 20)
    p = M @ Vector((xy[0], xy[1], z + .004)); q = M @ Vector((xy[0], xy[1] + math.sin(tilt), z + .004 + math.cos(tilt)))
    b = lathe("_l", p, q, [(0, .0019 * s), (.012 * s, .0023 * s), (.0200 * s, .0032 * s), (.0225 * s, .0032 * s), (.0240 * s, .0022 * s)], TMP, CHROME, 16)
    return a, b


def knob(M, xy, z=0, r=.013):
    q = [(r * (1 + .10 * math.cos(6 * a)) * math.cos(a), r * (1 + .10 * math.cos(6 * a)) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 60, endpoint=False)]
    k = prism("_k", [(xy[0] + x, xy[1] + y) for x, y in q], z + .002, z + .016, "z", TMP, MACH)
    panel_finish(k, .0012, 40, 2); k.data.transform(M)
    return k, turn(M, xy, z, [(0, r * .75), (.003, r * .75)], TRIM, 24), turn(M, xy, z + .0155, [(0, r * .36), (.0014, r * .32)], CHROME, 16)


def gauge(M, xy, z, r, nums, a0, a1, tag, val):
    """Round instrument: turned bezel, black dial, ticks, figures, needle."""
    out = {}
    out["bez"] = turn(M, xy, z, [(-.012, r * 1.02), (.010, r * 1.20), (.016, r * 1.16), (.0175, r * 1.06), (.0165, r * 1.0), (.006, r * .985)], MACH, 64)
    d = [turn(M, xy, z, [(.002, r * 1.01), (.0062, r * 1.01)], TRIM, 64)]
    k = []
    N = (len(nums) - 1) * 5
    for i in range(N + 1):
        a = a0 + (a1 - a0) * i / N
        l, w = (.80, .0011) if i % 5 == 0 else (.87, .0006)
        c, s = math.cos(a), math.sin(a)
        p = [(r * l, -w), (r * .95, -w), (r * .95, w), (r * l, w)]
        o = prism("_k", [(xy[0] + x * c - y * s, xy[1] + x * s + y * c) for x, y in p], z + .0061, z + .0066, "z", TMP, WHITE)
        o.data.transform(M); k.append(o)
    for i, t in enumerate(nums):
        a = a0 + (a1 - a0) * i / (len(nums) - 1)
        k.append(text(str(t), r * .26, M @ Matrix.Translation((xy[0] + r * .64 * math.cos(a), xy[1] + r * .64 * math.sin(a), z + .0064)), TMP, WHITE))
    a = a0 + (a1 - a0) * val
    c, s = math.cos(a), math.sin(a)
    nd = prism("_n", [(xy[0] + x * c - y * s, xy[1] + x * s + y * c) for x, y in ((-r * .18, -.0014), (r * .78, -.0005), (r * .78, .0005), (-r * .18, .0014))], z + .0078, z + .0086, "z", TMP, RED)
    nd.data.transform(M)
    out["dial"], out["ink"] = d, k
    out["needle"] = [nd, turn(M, xy, z, [(.006, r * .09), (.0100, r * .09), (.0108, r * .06)], TRIM, 20)]
    return out


# ----------------------------------------------------------------- monocoque front rebuilt with a real footwell
R = [(-.124, .322, .40, .026), (.05, .322, .40, .026), (.216, .334, .40, .026), (.250, .500, .40, .030), (.330, .560, .36, .036), (.430, .700, .300, .060), (.500, .835, .286, .160),
     (.600, .840, .286, .182), (.800, .842, .286, .185), (1.05, .842, .288, .185), (1.40, .846, .300, .185), (1.62, .852, .305, .185)]
Pr = PchipInterpolator([r[0] for r in R], np.array(R)[:, 1:])


def tub(y, w, sill, t):
    a = [(0, .1035), (w * .97, .1035), (w, .125), (w, sill), (w - t * .12, sill + .010), (w - t * .66, sill + .010), (w - t * .82, sill - .010), (w - t * .97, .152), (w - t * 1.12, .134), (0, .134)]
    return [(x, y, z) for x, z in a] + [(-x, y, z) for x, z in a[::-1] if x > 0]


ys = np.unique(np.concatenate([np.linspace(-.124, .20, 8), np.linspace(.20, .62, 36), np.linspace(.62, 1.62, 26)]))
panel_finish(skin("Monocoque_Tub", [tub(y, *Pr(y)) for y in ys], IN, AERO, angle=40), .003, 40, 2)
OB.remove(OB["Monocoque_FrontBulkhead"])
bh = panel_finish(prism("Monocoque_FrontBulkhead", sym([(0, .134), (.312, .134), (.316, .40), (.322, .575), (0, .580)]), -.126, -.112, "y", IN, AERO), .002)
boolean(bh, prism("_h", disc_poly((.2065, .3435), .021, 28), -.2, 0, "y", TMP), "DIFFERENCE")
for s, L in SIDES:                                        # footwell walls from the tub up to the dash
    yy = np.unique(np.concatenate([np.linspace(-.124, .20, 6), np.linspace(.20, .416, 18)]))
    A = [[(s * (Pr(y)[0] - .003 - k), y, z) for z in np.linspace(float(Pr(y)[1]) + .006, .585, 6)] for y in yy for k in (0,)]
    B = [[(s * (Pr(y)[0] - .012), y - (.010 if .214 < y < .30 else 0) * 0, z) for z in np.linspace(float(Pr(y)[1]) + .006, .585, 6)] for y in yy]
    solid("Footwell_Wall_" + L, A, B, IN, AERO)
prism("Footwell_Cover", sym([(0, -.125), (.318, -.125), (.318, .19), (0, .19)]), .577, .583, "z", IN, AERO)

# ----------------------------------------------------------------- floor, tunnel, sills
tick("floor")
panel_finish(prism("Floor_Panel", sym([(0, -.100), (.285, -.100), (.292, .215), (.455, .255), (.500, .330), (.610, .430), (.640, .520), (.640, 1.585), (0, 1.585)]), .1345, .1385, "z", IN, AERO), .0012)
OB.remove(OB["CentreTunnel"])
tn = skin("CentreTunnel", [[(x * k, y, .1385 + (z - .1385) * h) for x, z in round_poly([(-.104, .1386), (.104, .1386), (.092, .255), (-.092, .255)], .022, 5)] for y, k, h in ((.215, .90, .82), (.235, .97, .95), (.30, 1, 1), (1.585, 1, 1))], IN, AERO)
bx = [(.360, .240), (.735, .240), (.735, .262), (.668, .352), (.400, .366), (.360, .346)]
cb = prism("ConsoleBox", round_poly(bx, .012, 4), -.084, .084, "x", IN, AERO)
panel_finish(cb, .004, 40, 3)
# sloped control plate at the back of the box
c0, c1 = V3((0, .7345, .264)), V3((0, .6685, .3515))
Mb = basis((c0 + c1) / 2, (-1, 0, 0), c1 - c0)
flat("ConsoleBox_Plate", round_poly([(-.066, -.043), (.066, -.043), (.066, .043), (-.066, .043)], .014, 5), 0, .003, Mb, MACH)
rg, cp = [], []
for x, m in ((-.028, BTN_G), (.028, BTN_B)):
    rg.append(turn(Mb, (x, .004), .003, [(-.001, .0215), (.006, .0215), (.0085, .0190), (.0085, .0145), (.003, .0140)], m, 40))
    cp.append(turn(Mb, (x, .004), .003, [(0, .0138), (.0055, .0138), (.0068, .0125), (.0060, .0050)], TRIM, 32))
    for q in (-.0, ): cp.append(text("II" if m is BTN_G else "I", .009, Mb @ Matrix.Translation((x, .004, .0098)), TMP, WHITE))
keep(join(rg, "ConsoleBox_ButtonRings")); keep(join(cp, "ConsoleBox_Buttons"))
keep(join([screw(Mb, (x, y), .003, .004) for x in (-.057, .057) for y in (-.034, .034)], "Fasteners_ConsoleBox"))
Mk = basis((0, .54, .3592), (-1, 0, 0), (0, -1, .052))    # master cut-off switch on top
flat("CutOff_Plate", round_poly([(-.050, -.052), (.050, -.052), (.050, .052), (-.050, .052)], .008, 4), 0, .003, Mk, TRIM)
turn(Mk, (0, .004), .003, [(0, .0345), (.0012, .0345)], RED, 48, "CutOff_Disc", IN)
turn(Mk, (0, .004), .0042, [(0, .0285), (.0006, .0285)], WHITE, 48, "CutOff_Ring", IN)
key = prism("CutOff_Key", round_poly([(-.024, -.006), (.024, -.006), (.024, .014), (-.024, .014)], .006, 4), .0046, .017, "z", IN, RED)
panel_finish(key, .002, 40, 2); key.data.transform(Mk)
# heel plate with grip strips, passenger foot rest
Mh = basis((.370, .520, .1385), (-1, 0, 0), (0, -1, 0))
flat("HeelPlate", round_poly([(-.135, -.115), (.135, -.115), (.135, .090), (-.135, .090)], .018, 5), 0, .002, Mh, MACH, bevel=.0006)
keep(join([flat("_g", round_poly([(-.105, y - .013), (.105, y - .013), (.105, y + .013), (-.105, y + .013)], .005, 4), .002, .0034, Mh, TRIM, bevel=0, coll=TMP) for y in (-.065, -.015, .035)], "HeelPlate_Grip"))
Mf = basis((-.360, .372, .240), (-1, 0, 0), (0, -.55, .835))
fp = flat("FootRest_R", round_poly([(-.120, -.110), (.120, -.110), (.120, .105), (-.120, .105)], .020, 5), -.004, 0, Mf, AERO)
keep(join([flat("_g", round_poly([(-.095, y - .010), (.095, y - .010), (.095, y + .010), (-.095, y + .010)], .004, 4), 0, .0016, Mf, TRIM, bevel=0, coll=TMP) for y in (-.07, -.025, .02, .065)], "FootRest_Grip"))
# sill badges
for s, L in SIDES:
    z = float(Pr(.98)[1]) + .0102
    Ms = basis((s * .783, .98, z), (0, s, 0), (-s, 0, 0))
    e = [(.205 * math.copysign(abs(math.cos(a)) ** .80, math.cos(a)), .030 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 72, endpoint=False)]
    flat("SillBadge_" + L, e, 0, .0020, Ms, MACH, bevel=.0005)
    flat("SillBadge_Field_" + L, offset_poly(e, -.0032), .0018, .0024, Ms, TRIM, bevel=0)
    keep(text("PAGANI", .046, Ms @ Matrix.Translation((0, 0, .0028)) @ Matrix.Diagonal((1.55, 1, 1, 1)), TMP, MACH), "SillBadge_Text_" + L)

# ----------------------------------------------------------------- dash body follows the base of the windscreen
tick("dash")
ws, sc_ = bvh(OB["Windshield"]), None
boolean(OB["Monocoque_Scuttle"], prism("_c", [(-.505, -.2), (.505, -.2), (.505, .44), (-.505, .44)], .4, .8, "z", TMP), "INTERSECT"); finish(OB["Monocoque_Scuttle"], True, 40)
rf = [bvh(OB[n]) for n in ("Roof", "FrontHood", "Door_L", "Door_R", "Windshield")]


def wz(x, y):
    h = ws.ray_cast(Vector((x, y, .40)), Vector((0, 0, 1)))[0]
    return h.z if h else None


def base_y(x):
    for y in np.arange(-.10, .62, .004):
        if wz(x, y): return y
    return .56


XS = np.linspace(-.605, .605, 45)
yb = {round(x, 4): max(base_y(abs(x)), base_y(abs(x) - .004)) for x in XS}
rings = []
for x in XS:
    k = abs(x)
    y0 = min(yb[round(x, 4)] + .020, .455)
    hz = lambda y: (lambda h: h.z if h else 9)(rf[1].ray_cast(Vector((x, y, .50)), Vector((0, 0, 1)))[0])
    lim = lambda y, z: min(z, (wz(k * math.copysign(1, x), y) or 9) - .014, hz(y) - .012, hz(y - .012) - .012)
    drop = .028 * max(0, (k - .40) / .205) ** 1.6
    rz = .690 - drop
    ym, yt, yu, yv = max(.40, y0 + .008), max(.425, y0 + .012), max(.455, y0 + .014), max(.445, y0 + .008)      # keeps the outline from folding where the dash gets short
    q = [(y0, lim(y0 + .002, .665 - drop)), (y0 + (ym - y0) * .33, lim(y0 + (ym - y0) * .33, .678 - drop)), (y0 + (ym - y0) * .67, lim(y0 + (ym - y0) * .67, .688 - drop)), (yt, lim(yt, rz)),
         (.475, lim(.475, rz - .004)), (.500, rz - .018), (.506, rz - .040), (.500, .632 - drop * .6), (.482, .600), (yu, .585), (yv, .5795), (y0 + (yv - y0) * .5, .5795), (y0, .5795)]
    q[0] = (y0, max(q[0][1], .600))
    rings.append([(x, y, z) for y, z in q])
db = skin("Dashboard", rings, IN, AERO, angle=40)
for s in (1, -1):                                         # demister slots in the top
    for x in (.10, .30): boolean(db, prism("_s", [(p[0] + s * x, p[1] + .235 + .20 * x) for p in racetrack(.14, .011)], .672, .75, "z", TMP, TRIM), "DIFFERENCE")
panel_finish(db, .0025, 40, 2)


def honey(M, xy, z, r, th, mat):
    d = prism("_h", disc_poly(xy, r, 48), z, z + th, "z", TMP, mat)
    p = .0090
    hs = []
    for i in range(-9, 10):
        for j in range(-9, 10):
            x, y = p * (i + .5 * (j % 2)), p * .866 * j
            if math.hypot(x, y) < r - .0055:
                hs.append(prism("_c", [(xy[0] + x + .0040 * math.sin(a), xy[1] + y + .0040 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)], z - .01, z + th + .01, "z", TMP, mat))
    boolean(d, join(hs, "_c"), "DIFFERENCE"); finish(d, True, 30)
    d.data.transform(M)
    return d


def vent(M, r, name, mesh):
    keep(turn(M, (0, 0), 0, [(-.050, r * .90), (-.030, r * .98), (.004, r * 1.06), (.012, r * 1.12), (.020, r * 1.14), (.0225, r * 1.10), (.0225, r * 1.02), (.012, r * .92), (-.040, r * .86)], MACH, 72), "Vent_Ring_" + name)
    turn(M, (0, 0), -.036, [(0, r * .885), (.002, r * .885)], DARK, 48, "Vent_Back_" + name, IN)
    if mesh:
        keep(honey(M, (0, 0), .004, r * .925, .003, TRIM), "Vent_Mesh_" + name)
    else:
        v = []
        for k in range(4):
            c, s = math.cos(math.pi / 4 + k * math.pi / 2), math.sin(math.pi / 4 + k * math.pi / 2)
            o = prism("_v", [(a * c - b * s, a * s + b * c) for a, b in ((.004, -.0012), (r * .92, -.0012), (r * .92, .0012), (.004, .0012))], -.010, .006, "z", TMP, TRIM)
            o.data.transform(M); v.append(o)
        v.append(turn(M, (0, 0), -.012, [(0, .0075), (.018, .0075), (.024, .0040)], MACH, 24))
        keep(join(v, "Vent_Vanes_" + name))


for s, L in SIDES:
    vent(basis((s * .5160, .514, .648), (-1, 0, 0), (s * .05, -.16, 1)) @ Matrix.Rotation(s * -.10, 4, "Y"), .0320, "Outer_" + L, True)
    vent(basis((s * .0540, .478, .712), (-1, 0, 0), (0, -.20, 1)), .0400, "Centre_" + L, False)
    for x in (0,):                                        # snorkel ducts feeding the centre vents
        tube("Vent_Duct_" + L, curve([(s * .054, .440, .704), (s * .054, .395, .692), (s * .056, .345, .668)], 14), [.0350] * 8 + [.0345, .034, .033, .032, .031, .030], IN, AERO, 32)

# ----------------------------------------------------------------- instruments
tick("instruments")
MD = basis((.355, .520, .700), (-1, 0, 0), (0, -.27, 1))
fr_ = round_poly([(-.092, -.066), (.092, -.066), (.104, -.050), (.100, .040), (.078, .070), (-.078, .070), (-.100, .040), (-.104, -.050)], .010, 5)
sw_ = round_poly([(-.072, -.048), (.072, -.048), (.072, .040), (-.072, .040)], .004, 3)
ds = prism("Display_Housing", fr_, -.042, .008, "z", IN, MACH)
boolean(ds, prism("_h", sw_, -.004, .05, "z", TMP), "DIFFERENCE")
panel_finish(ds, .0024, 40, 3); ds.data.transform(MD)
flat("Display_Screen", offset_poly(sw_, -.0004), -.0036, -.0006, MD, SCREEN, bevel=0)
ui = []
Mu = MD @ Matrix.Translation((0, 0, -.0003))
for i in range(24):                                       # shift bar, gear, figures: switched on in the rig stage
    x = -.066 + i * .00552
    ui.append(prism("_u", [(x, .0275 + .0000 * i), (x + .0042, .0275), (x + .0042, .0320 + .0001 * i), (x, .0320 + .0001 * i)], 0, .0003, "z", TMP, UI)); ui[-1].data.transform(Mu)
for b, sz, x, y in (("N", .036, 0, .002), ("0", .017, -.046, .006), ("km/h", .0060, -.046, -.007), ("86", .0125, .046, .010), ("WATER C", .0045, .046, .001), ("92", .0125, .046, -.014), ("OIL C", .0045, .046, -.023),
                    ("0:00.000", .0105, 0, -.035), ("LAP 1", .0060, -.050, -.025), ("5.2 bar", .0060, .050, -.036)):
    ui.append(text(b, sz, Mu @ Matrix.Translation((x, y, .0002)), TMP, UI, .0001))
keep(join(ui, "Display_UI"))
fx = [screw(MD, (x, y), .008, .0038) for x, y in ((-.092, -.054), (.092, -.054), (-.080, .060), (.080, .060))]
bt = [o for sx_ in (-1, 1) for y in (-.036, -.020, -.004, .012) for o in button(MD, (sx_ * .086, y), TRIM, .008, .0036)]
keep(join(bt, "Display_Keys"))
led = [turn(MD, (x, .056), .008, [(-.001, .0032), (.0012, .0032), (.0022, .0022)], m, 16) for x, m in zip(np.linspace(-.045, .045, 9), [BTN_G] * 3 + [YEL] * 3 + [RED] * 3)]
keep(join(led, "Display_ShiftLights"))
flat("Display_Bracket", round_poly([(-.024, -.098), (.024, -.098), (.034, -.045), (-.034, -.045)], .006, 3), -.034, -.028, MD, MACH)
dial, ink, ndl, btn = [], [], [], []
for s, x, z, n in ((1, .430, .596, "L"), (-1, .252, .596, "R")):   # eye-shaped pods left and right of the display
    M = basis((x, .520, z), (-1, 0, 0), (0, -.20, 1))
    e = [(.075 * math.copysign(abs(math.cos(a)) ** .90, math.cos(a)), .0350 * math.sin(a) * (1 - .10 * math.cos(a) * -s)) for a in np.linspace(0, 2 * math.pi, 72, endpoint=False)]
    pod = prism("GaugePod_" + n, e, -.020, .004, "z", IN, MACH); panel_finish(pod, .002, 40, 3); pod.data.transform(M)
    g = gauge(M, (s * .015, 0), .004, .0245, (0, 40, 80, 120, 160) if s > 0 else (0, 2, 4, 6, 8, 10), math.radians(225), math.radians(-45), n, .04)
    keep(g["bez"], "Gauge_Bezel_" + n); dial += g["dial"]; ink += g["ink"]; ndl += g["needle"]
    btn += button(M, (-s * .036, 0), BTN_G, .004, .0085)
    fx += [screw(M, (sx_ * .061, 0), .004, .0036) for sx_ in (-1, 1)]
keep(join(dial, "Gauge_Dials")); keep(join(ink, "Gauge_Figures")); keep(join(ndl, "Gauge_Needles")); keep(join(btn, "GaugePod_Buttons"))

# breast plate in the middle
MC = basis((0, .5900, .5000), (-1, 0, 0), (0, -.36, .933))
out = round_poly([(-.128, .118), (.128, .118), (.130, .040), (.112, -.090), (.088, -.128), (-.088, -.128), (-.112, -.090), (-.130, .040)], .022, 6)
hs_ = prism("Console_Housing", offset_poly(out, .007), -.034, -.004, "z", IN, AERO); panel_finish(hs_, .004, 40, 3); hs_.data.transform(MC)
panel_finish(prism("Console_Bridge", [(.440, .592), (.515, .592), (.552, .600), (.556, .586), (.520, .572), (.440, .572)], -.100, .100, "x", IN, AERO), .003, 40, 2)
flat("Console_Lip", offset_poly(out, .0035), -.0045, -.0020, MC, RED, bevel=.0006)
flat("Console_Plate", out, -.0022, .0022, MC, MACH, bevel=.0010)
up_ = round_poly([(-.112, .108), (.112, .108), (.112, .052), (.060, .040), (-.060, .040), (-.112, .052)], .012, 5)
flat("Console_UpperPlate", up_, .0022, .0044, MC, MACH, bevel=.0008)
tg, bt, kn, lb = [], [], [], []
for x, y in ((.082, .068), (-.082, .068), (-.044, .062), (.044, .062)): tg += toggle(MC, (x, y), .0044, .38 if x > 0 else -.38)
for i in range(5): tg += toggle(MC, (-.072 + .036 * i, -.106), .0022, .38 if i % 2 else -.38, .9)
for x, y in ((.052, -.066), (.084, -.044)): tg += toggle(MC, (x, y), .0022, -.38)
bt += button(MC, (0, .084), RED, .0044, .0150)
bt += button(MC, (0, .012), BTN_G, .0022, .0110)
kn += knob(MC, (.078, .004), .0022); kn += knob(MC, (-.078, .004), .0022); kn += knob(MC, (-.050, -.052), .0022, .011)
for b, x, y, sz in (("POWER", .082, .092, .0070), ("FIRE", -.082, .092, .0070), ("PUMP 1", -.044, .084, .0050), ("PUMP 2", .044, .084, .0050), ("START", 0, .031, .0072), ("ENGINE MAPS", .078, .025, .0055), ("ABS MAPS", -.078, .025, .0055),
                    ("POWER BOOST", -.050, -.034, .0052), ("WIPER SPEED", .050, -.083, .0046), ("INTERIOR AIR", .078, -.026, .0046), ("LIGHTS", -.072, -.091, .0046), ("RAIN", -.036, -.091, .0046), ("FAN", 0, -.091, .0046)):
    lb.append(text(b, sz, MC @ Matrix.Translation((x, y, .0046 if y > .05 else .0024)), TMP, TRIM, .0002))
keep(join(tg, "Console_Toggles")); keep(join(bt, "Console_Buttons")); keep(join(kn, "Console_Knobs")); keep(join(lb, "Console_Labels"))
fx += [screw(MC, (x, y), .0044, .0040) for x, y in ((-.103, .100), (.103, .100), (-.103, .058), (.103, .058))] + [screw(MC, (x, y), .0022, .0040) for x, y in ((-.112, -.020), (.112, -.020), (-.080, -.119), (.080, -.119))]
keep(join(fx, "Fasteners_Dash"))

# ----------------------------------------------------------------- steering: column, wheel and everything that turns with it
tick("steering")
for n in ("SteeringWheel", "SteeringColumn"): OB.remove(OB[n])
W0 = V3((.350, .800, .605)); ax = V3((0, .927, .375)); ax /= np.linalg.norm(ax)
MW = basis(W0, (-1, 0, 0), (0, -.375, .927))
I4 = Matrix.Identity(4)
spin = []


def wh(ob, name):
    """Wheel parts are modelled in the wheel plane, their object matrix carries the tilt."""
    keep(ob, name); ob.matrix_world = MW; spin.append(ob); return ob


path = []
for a in np.linspace(0, 2 * math.pi, 220, endpoint=False):
    x, y = .1700 * math.cos(a), .1640 * math.sin(a)
    path.append((x, y))
fl_ = [p for p in path if p[1] > -.112]
lo = min(range(len(path)), key=lambda i: abs(path[i][1] + .112) + (path[i][0] < 0))
rp = curve([(p[0], p[1], 0) for p in fl_[-1:]] + [(p[0], p[1], 0) for p in fl_], 10) if False else None
from mathutils.geometry import interpolate_bezier as ib_
seq = [p for p in path if p[1] > -.095]
seq = sorted(seq, key=lambda p: (math.atan2(p[1], p[0]) - math.radians(-90)) % (2 * math.pi))
a, b = Vector(seq[-1]), Vector(seq[0])                    # left end, right end of the round part
hl = lambda p, sx_: [Vector((p.x, p.y, 0)), Vector((p.x * .82, p.y - .036, 0)), Vector((p.x * .62, -.131, 0)), Vector((sx_ * .040, -.133, 0))]
seq = [(p[0], p[1], 0) for p in seq] + [tuple(q) for q in ib_(*hl(a, -1), 16)[1:]] + [(x, -.1332, 0) for x in np.linspace(-.03, .03, 7)] + [tuple(q) for q in ib_(*hl(b, 1), 16)[::-1][:-1]]
seq = np.array(seq)
L_ = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([seq, seq[:1]]), axis=0), axis=1))])
sq = np.stack([np.interp(np.linspace(0, L_[-1], 240, endpoint=False), L_, np.append(seq[:, i], seq[0, i])) for i in range(3)], 1)
ang = np.arctan2(sq[:, 1], sq[:, 0])
th = np.exp(-((np.abs(np.abs(ang) - 0) - .38) / .16) ** 2) + np.exp(-((np.pi - np.abs(ang) - .38) / .16) ** 2)      # thumb rests
wh(loop_tube("_r", sq, .0150 + .0022 * th, .0172 + .0012 * th, TMP, ALC, 24), "SteeringWheel")
st = []
for k in range(240):                                      # contrast stitching on the inside of the grips
    if abs(math.sin(ang[k])) < .80 and k % 1 == 0:
        p, d = sq[k], sq[(k + 1) % 240] - sq[k]
        n = np.array([-d[1], d[0], 0]); n /= np.linalg.norm(n)
        c = p + n * (.0151 + .0022 * th[k])
        st.append(tube("_s", [c + d * -.35 + V3((0, 0, .0026)), c + d * .35 + V3((0, 0, -.0026))], .00045, TMP, RED, 6))
wh(join(st, "_s"), "SteeringWheel_Stitching")
# three-arm carbon body
arm_ = lambda s: [(s * .050, .030), (s * .100, .027), (s * .146, .021), (s * .1555, .010), (s * .1555, -.012), (s * .146, -.021), (s * .098, -.028), (s * .056, -.040)]
body = [(-.030, -.066), (-.017, -.100), (-.021, -.1245), (.021, -.1245), (.017, -.100), (.030, -.066)] + arm_(1)[::-1] + [(.040, .052), (.0, .064), (-.040, .052)] + arm_(-1)
sp = prism("_b", round_poly(body, .012, 5), -.010, .006, "z", TMP, AERO)
hub = turn(I4, (0, 0), 0, [(-.018, .050), (-.010, .066), (.010, .0665), (.020, .0615), (.0235, .0555), (.0225, .0515), (.012, .0505)], AERO, 72)
boolean(sp, hub, "UNION"); panel_finish(sp, .0022, 40, 3)
wh(sp, "SteeringWheel_Body")
# rev counter: 0-3 squeezed together, 4-10 spread out, white crescent on the outside, as on the Revolucion close-up
r_, zd = .0490, .012
TA = dict(zip(range(11), (306, 295, 284, 272, 257, 227, 198, 169, 141, 114, 87)))
dl_ = turn(I4, (0, 0), zd, [(.002, r_ * 1.01), (.0062, r_ * 1.01)], TRIM, 72)
ink = []
for k in range(0, 101, 2):
    v = k / 10; a = math.radians(np.interp(v, list(TA), list(TA.values()))); big = k % 10 == 0
    if v < 4 and k % 10 not in (0, 5) and k % 4: continue
    c, s_ = math.cos(a), math.sin(a)
    q = [(r_ * (.80 if big else .87), -.0006 if big else -.0003), (r_ * .95, -.0006 if big else -.0003), (r_ * .95, .0006 if big else .0003), (r_ * (.80 if big else .87), .0006 if big else .0003)]
    if v < 4: q = [(x * .93, y * .8) for x, y in q]
    ink.append(prism("_k", [(x * c - y * s_, x * s_ + y * c) for x, y in q], zd + .0061, zd + .0065, "z", TMP, WHITE))
for n, a in TA.items():
    a = math.radians(a); big = n >= 4; q = r_ * (.63 if big else .60)
    ink.append(text(str(n), r_ * (.26 if big else .13), Matrix.Translation((q * math.cos(a), q * math.sin(a), zd + .0063)), TMP, WHITE))
ink.append(text("kRPM", r_ * .11, Matrix.Translation((-.004, -.0215, zd + .0063)), TMP, WHITE))
for a0, a1 in ((250, 318), (38, 92)):
    A_ = np.radians(np.linspace(a0, a1, 40)); w = .075 * np.sin(np.linspace(0, math.pi, 40)) ** .7 + .004
    ink.append(prism("_c", [(r_ * .985 * math.cos(a), r_ * .985 * math.sin(a)) for a in A_] + [(r_ * (.985 - k) * math.cos(a), r_ * (.985 - k) * math.sin(a)) for a, k in zip(A_[::-1], w[::-1])], zd + .0061, zd + .0064, "z", TMP, WHITE))
a = math.radians(306); c, s_ = math.cos(a), math.sin(a)
nd = prism("_n", [(x * c - y * s_, x * s_ + y * c) for x, y in ((-r_ * .18, -.0014), (r_ * .74, -.0005), (r_ * .74, .0005), (-r_ * .18, .0014))], zd + .0074, zd + .0082, "z", TMP, WHITE)
wh(dl_, "Tacho_Dial"); wh(join(ink, "_i"), "Tacho_Figures"); wh(join([nd, turn(I4, (0, 0), zd, [(.006, r_ * .09), (.0100, r_ * .09), (.0108, r_ * .06)], TRIM, 20)], "_n"), "Tacho_Needle")
tear = curve([(.064, .019, 0), (.040, .0215, 0), (.012, .0185, 0), (-.012, .009, 0), (-.0205, 0, 0), (-.012, -.009, 0), (.012, -.0185, 0), (.040, -.0215, 0), (.064, -.019, 0)], 40)[:, :2]
tc = prism("_c", tear, .0245, .0300, "z", TMP, MACH); panel_finish(tc, .0018, 40, 3); wh(tc, "Tacho_Cover")
bt, sc = [], []
for x, m in ((-.112, WHITE), (-.084, BTN_G), (.086, BTN_B), (.112, RED)): bt += button(I4, (x, -.001 + .004 * (abs(x) > .1)), m, .006, .0080)
wh(join(bt, "_b"), "SteeringWheel_Buttons")
sc = [turn(I4, (x, y), z, [(-.001, .0068), (.0030, .0062), (.0052, .0036)], CHROME, 24) for x, y, z in ((-.142, 0, .006), (.142, 0, .006), (0, -.1165, .006))] + [screw(I4, (.056, y), .0300, .0040) for y in (-.0115, .0115)]
wh(join(sc, "_f"), "Fasteners_SteeringWheel")
kb = knob(I4, (0, -.086), .006, .0125)
wh(join(list(kb), "_k"), "SteeringWheel_Knob")
wh(join([text(b, .0068, Matrix.Translation((x, y, .0063)), TMP, WHITE, .0002) for b, x, y in (("FLASH", .086, .0165), ("DRS", .114, .0185), ("PIT", -.112, .0185), ("RADIO", -.084, .0165))], "_x"), "SteeringWheel_Labels")
pd = []
for s in (1, -1):                                         # shift paddles, tall carbon blades behind the arms
    P = [(s * .030, -.012), (s * .088, -.016), (s * .118, .006), (s * .136, .060), (s * .133, .098), (s * .120, .104), (s * .108, .078), (s * .084, .034), (s * .030, .020)]
    o = prism("_p", round_poly(P if s > 0 else P[::-1], .010, 5), -.0290, -.0245, "z", TMP, AERO); panel_finish(o, .0014, 40, 2); pd.append(o)
wh(join(pd, "_p"), "SteeringWheel_Paddles")
wh(turn(I4, (0, 0), 0, [(-.074, .0230), (-.070, .0300), (-.058, .0300), (-.056, .0255), (-.044, .0255), (-.042, .0330), (-.030, .0330), (-.028, .0280), (-.012, .0280)], GOLDA, 56), "SteeringWheel_QuickRelease")
col = lambda t: W0 - ax * t
lathe("SteeringColumn", col(.072), col(1), [(0, .0210), (.004, .0225), (.080, .0225), (.082, .0195), (.300, .0195), (.302, .0230), (.325, .0230), (.328, .0170), (.365, .0110)], IN, MACH, 40)
J = [tuple(col(.440)), (.262, .262, .424), (.2065, -.120, .3445), (.205, -.1310, .3433)]
sh = [rod("_s", J[0], J[1], .0085, TMP, METAL, 20), rod("_s", J[1], J[3], .0085, TMP, METAL, 20)]
for p, d0, d1 in ((J[0], -ax, V3(J[1]) - V3(J[0])), (J[1], V3(J[1]) - V3(J[0]), V3(J[2]) - V3(J[1]))):
    for d in (d0, -V3(d1)): d = V3(d) / np.linalg.norm(d); sh.append(lathe("_j", V3(p) - d * .030, p, [(0, .0110), (.012, .0135), (.030, .0125), (.034, .0090)], TMP, METAL, 20))
keep(join(sh, "SteeringShaft"))
lathe("SteeringShaft_Grommet", (.2065, -.1125, .3450), (.2065, 1, .3450), [(0, .026), (.004, .026), (.007, .018), (.016, .015)], IN, TRIM, 32)
for s in (-1, 1):                                         # column hanger under the cross tube
    pass
c = col(.230)
br = prism("SteeringColumn_Bracket", round_poly([(.480, .533), (.528, .533), (.610, c[2] - .012), (.560, c[2] - .034), (.482, .470)], .008, 4), .318, .382, "x", IN, MACH)
boolean(br, prism("_h", [(.44, .44), (.70, .44), (.70, .510), (.44, .510)], .326, .374, "x", TMP), "DIFFERENCE")
boolean(br, lathe("_h", (.30, .505, .533), (.45, .505, .533), [(0, .0208), (.15, .0208)], TMP, MACH, 40), "DIFFERENCE")
boolean(br, lathe("_h", col(.05), col(1), [(0, .0232), (.5, .0232)], TMP, MACH, 40), "DIFFERENCE")
panel_finish(br, .0014, 40, 2)
coil("SteeringCord", [tuple(MW @ Vector((.012, -.060, -.020))), (.352, .800, .500), (.335, .815, .400), (.250, .790, .330), (.150, .700, .335), (.082, .600, .335)], .0070, .0022, .0056, IN, TRIM)

# ----------------------------------------------------------------- pedals
tick("pedals")
def pedal(name, x, pad, parts):
    piv = V3((x, .268, .172)); top = V3((x, .345, .350))
    a = pipe_(name + "_Arm", [tuple(piv), (x, .262, .230), (x, .290, .300), (x, .338, .346)], .0075)
    lathe(name + "_Pivot", piv - V3((.026, 0, 0)), piv + V3((.026, 0, 0)), [(0, .010), (.001, .0115), (.051, .0115), (.052, .010)], IN, MACH, 28)
    sp_ = spring(name + "_Spring", piv + V3((.014, 0, 0)), piv + V3((.040, 0, 0)), .0145, .0018, 5, IN, CHROME, 8)
    return piv, top


pipe_ = lambda n, p, r: tube(n, curve(p, 24), r, IN, MACH, 16)
M = basis((.425, .3465, .352), (-1, 0, 0), (0, -.42, .907))
piv, _ = pedal("Pedal_Brake", .425, "disc", None)
hol = [disc_poly((.026 * math.cos(a), .026 * math.sin(a)), .0055, 20) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)]
flat("Pedal_Brake_Pad", disc_poly((0, 0), .040, 56), 0, .007, M, MACH, hol, .0012)
turn(M, (0, 0), .007, [(0, .0085), (.0015, .0080), (.0025, .0050)], CHROME, 24, "Pedal_Brake_Bolt", IN)
M2 = basis((.280, .3440, .328), (-1, 0, 0), (0, -.42, .907))
pedal("Pedal_Throttle", .280, "loop", None)
lp = [(x, y + .004) for x, y in ((p[1], p[0]) for p in racetrack(.118, .044, 12))]
flat("Pedal_Throttle_Pad", lp, 0, .008, M2, MACH, [[(x * .52, (y - .004) * .80 + .004) for x, y in lp]], .0016)
for x in (.280, .425):
    plate("Pedal_Mount_%d" % round(x * 1000), round_poly([(-.030, -.034), (.030, -.034), (.020, .012), (-.020, .012)], .008, 4), .005, basis((x + .034, .268, .172), (0, 1, 0), (0, 0, 1)), IN, MACH)
    plate("Pedal_MountB_%d" % round(x * 1000), round_poly([(-.030, -.034), (.030, -.034), (.020, .012), (-.020, .012)], .008, 4), .005, basis((x - .031, .268, .172), (0, 1, 0), (0, 0, 1)), IN, MACH)
flat("Pedal_Box", round_poly([(.245, .222), (.500, .262), (.500, .318), (.245, .318)], .010, 4), .1385, .1430, I4, MACH)

# ----------------------------------------------------------------- roll cage
tick("cage")
rc = .0200
def cage(n, p, r=rc, k=60):
    return tube(n, curve(p, k) if len(p) > 2 else p, r, IN, MACH, 28)


for s, L in SIDES:
    q = lambda *p: [(s * a, b, c) for a, b, c in p]
    cage("Cage_FrontLeg_" + L, q((.452, 1.545, .892), (.456, 1.40, .920), (.458, 1.20, .940), (.460, .98, .938), (.476, .815, .892), (.489, .700, .812), (.506, .622, .712), (.553, .550, .600), (.624, .509, .440), (.668, .505, .306)), k=90)
    cage("Cage_Strut_" + L, q((.480, .505, .530), (.655, .505, .335)), .0165)
    turn(basis((s * .668, .505, float(Pr(.505)[1]) + .0095), (1, 0, 0), (0, 1, 0)), (0, 0), 0, [(0, .044), (.005, .044), (.007, .040)], MACH, 40, "Cage_Foot_F" + L, IN)
    turn(basis((s * .690, 1.545, float(Pr(1.545)[1]) + .0095), (1, 0, 0), (0, 1, 0)), (0, 0), 0, [(0, .044), (.005, .044), (.007, .040)], MACH, 40, "Cage_Foot_R" + L, IN)
cage("Cage_CrossTube_Dash", [(-.590, .505, .533), (.590, .505, .533)])
HP = [(.690, .312), (.662, .470), (.622, .620), (.576, .738), (.518, .832), (.440, .900), (.330, .948), (.170, .977)]
cage("Cage_MainHoop", [(x, 1.545, z) for x, z in HP] + [(0, 1.545, .981)] + [(-x, 1.545, z) for x, z in HP[::-1]], k=140)
cage("Cage_HarnessBar", [(-.628, 1.545, .590), (.628, 1.545, .590)])
fx = [turn(basis((s * (x + .030 * math.cos(a)), y + .030 * math.sin(a), float(Pr(y)[1]) + .016), (1, 0, 0), (0, 1, 0)), (0, 0), 0, [(0, .0048), (.004, .0048), (.005, .0040)], CHROME, 6) for s, _ in SIDES for x, y in ((.668, .505), (.690, 1.545)) for a in (.8, 2.35, 3.95, 5.5)]
keep(join(fx, "Fasteners_Cage"))

# ----------------------------------------------------------------- bucket seats
tick("seats")
for n in ("Seat_L", "Seat_R"): OB.remove(OB[n])
SX = .345
DZ = -.055                                               # the bucket sits almost on the floor
SP = np.array([(.840, .222, .184, .045), (.838, .266, .184, .046), (.872, .306, .186, .052), (.985, .292, .188, .070), (1.095, .274, .187, .098), (1.185, .284, .185, .122), (1.262, .345, .184, .118),
               (1.318, .450, .186, .092), (1.355, .560, .192, .092), (1.385, .660, .198, .124), (1.410, .745, .182, .132), (1.434, .825, .138, .100), (1.456, .895, .116, .094), (1.463, .920, .108, .070)])
SP[:, 1] += DZ
sl = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(SP[:, :2], axis=0), axis=1))]); SL = sl[-1]
from scipy.interpolate import Akima1DInterpolator as Ak
cy = Ak(sl, SP[:, :2], axis=0, method="makima"); cw = PchipInterpolator(sl, SP[:, 2:])
arc = lambda y=None, z=None, lo=0, hi=SL: (lambda t: t[np.argmin(abs(cy(t)[:, 0] - y) if y is not None else abs(cy(t)[:, 1] - z - DZ))])(np.linspace(lo, hi, 2000))


def SF(t, a, n):
    """Seat space to world: t along the spine, a across, n towards the driver."""
    t_ = float(np.clip(t, 0, SL)); c, d = cy(t_), cy(t_, 1); d = d / np.linalg.norm(d); c = c + d * (t - t_)
    return np.array([SX + a, c[0] - d[1] * n, c[1] + d[0] * n])


def tang(t):
    d = cy(float(np.clip(t, 0, SL)), 1); d = d / np.linalg.norm(d); return np.array([0, d[0], d[1]])


def side(t, m=26):
    w, h = cw(t)
    return curve([(.58 * w, 0, 0), (.84 * w, .001, 0), (w - .007, .22 * h, 0), (w, .52 * h, 0), (w + .004, .80 * h, 0), (w + .012, .955 * h, 0), (w + .028, h, 0), (w + .043, h - .008, 0), (w + .0495, h - .024, 0)], m)[:, :2]


def off2(P, d):
    T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    return P + np.stack([T[:, 1], -T[:, 0]], 1) * d


TS = np.linspace(0, SL, 110)
grid = lambda f, s=1: [[SF(t, s * a, n) for a, n in f(t)] for t in TS]
lt = [solid("_l", grid(lambda t: side(t), s), grid(lambda t: off2(side(t), .0075), s), TMP, LEATHER, 50) for s in (1, -1)]
half = lambda t, d: off2(side(t), d)[:21]
full = lambda d: (lambda t: np.vstack([half(t, d)[::-1] * [-1, 1], [[a, -d] for a in np.linspace(-.5, .5, 7) * cw(t)[0]], half(t, d)]))
shell = solid("Seat_L", grid(full(.0085)), grid(full(.0125)), IN, AERO, 50)


def pad(name, t0, t1, thick, k=.70, grooves=()):
    T_, Q = np.linspace(t0, t1, 46), np.linspace(-1, 1, 31)
    f = lambda t, q: (thick(t) * (1 - abs(q) ** 7) * (1 - abs(2 * (t - t0) / (t1 - t0) - 1) ** 14) - sum(.0045 * math.exp(-((t - g_) / .0045) ** 2) for g_ in grooves) * (1 - q * q) + .0008)
    up = [[SF(t, q * k * cw(t)[0], f(t, q)) for q in Q] for t in T_]
    dn = [[SF(t, q * k * cw(t)[0] * .985, .0002 - .0006) for q in Q] for t in T_]
    return solid(name, up, dn, TMP, ALC, 50)


t_hip, t_sh, t_hd = arc(y=1.200, hi=arc(z=.36, lo=.3)), arc(z=.700, lo=.4), arc(z=.905, lo=.4)
t_mid = arc(y=1.055, lo=.12, hi=.5)
pads = [pad("Seat_ThighPad", .012, t_mid - .003, lambda t: .040), pad("Seat_BasePad", t_mid + .003, t_hip - .003, lambda t: .022), pad("Seat_BackPad", t_hip + .003, t_sh - .003, lambda t: .024 + .010 * math.exp(-((t - t_hip - .14) / .07) ** 2), .70, (arc(z=.42, lo=.4), arc(z=.52, lo=.4), arc(z=.62, lo=.4))),
        pad("Seat_HeadPad", t_sh + .003, t_hd, lambda t: .022, .66)]
# harness openings with metal eyelets
t_lap, t_slot, t_cr, t_bk = t_hip + .020, arc(z=.775, lo=.4), arc(y=1.030, lo=.12, hi=.5), arc(y=1.130, lo=.12, hi=.5)
eyes = []
ss = SF(t_slot, 0, 0); tv = tang(t_slot); nv = np.cross([1.0, 0, 0], tv)
for s in (1, -1):
    c = SF(t_lap, 0, .070); tv2 = tang(t_lap)
    Mx = basis((SX + s * (cw(t_lap)[0] - .002), c[1], c[2]), tv2, np.cross([s, 0, 0], tv2))
    slot = lambda n=0, grow=0: [(x, y) for x, y in racetrack(.078 + grow, .032 + grow, 12)]
    for o in lt + [shell]:
        k = prism("_k", slot(), -.045, .045, "z", TMP); k.data.transform(Mx)
        if o is shell or (o is lt[0]) == (s > 0): boolean(o, k, "DIFFERENCE")
        else: OB.remove(k)
    e = loop_tube("_e", [(x, y, 0) for x, y in racetrack(.080, .034, 16)], .0050, .0090, TMP, MACH, 14); e.data.transform(Mx @ Matrix.Translation((0, 0, .001))); eyes.append(e)
    Ms = basis(ss + V3((s * .070, 0, 0)), (1, 0, 0), tv)
    for o in [shell, pads[3]]:
        k = prism("_k", racetrack(.064, .028, 12), -.05, .06, "z", TMP); k.data.transform(Ms); boolean(o, k, "DIFFERENCE")
    e = loop_tube("_e", [(x, y, 0) for x, y in racetrack(.066, .030, 16)], .0045, .0060, TMP, MACH, 14); e.data.transform(Ms @ Matrix.Translation((0, 0, .0235))); eyes.append(e)
Mr = basis(SF(t_cr, 0, 0), (1, 0, 0), tang(t_cr))
for o in (shell, pads[0]):
    k = prism("_k", racetrack(.062, .022, 12), -.05, .08, "z", TMP); k.data.transform(Mr); boolean(o, k, "DIFFERENCE")
finish(shell, True, 45)
seat = [shell, keep(join(lt, "_l"), "Seat_Leather_L"), keep(join(eyes, "_e"), "Seat_Eyelets_L")]
for p in pads: finish(p, True, 45); seat.append(keep(p, p.name + "_L"))
# piping between leather and suede
pp = [tube("_p", [SF(t, s * .705 * cw(t)[0], .0014) for t in np.linspace(.012, t_hd, 120)], .0014, TMP, RED, 8) for s in (1, -1)]
seat.append(keep(join(pp, "_p"), "Seat_Piping_L"))
# side brackets and rails
bk, bo = [], []
for s in (1, -1):
    for y0, zt in ((.955, .205), (1.200, .196)):
        t = arc(y=y0, lo=.12, hi=arc(z=.42, lo=.4)); xo = SX + s * (cw(t)[0] + .0125)
        q = [(-.040, .152), (.044, .152), (.026, zt), (.013, zt + .018), (-.013, zt + .018), (-.026, zt)]
        hol = [disc_poly((0, .170 + i * .020), .0058, 18) for i in range(2)]
        p = prism("_b", round_poly(q, .007, 4), -.0022, .0022, "z", TMP, MACH)
        for h in hol: boolean(p, prism("_h", h, -.02, .02, "z", TMP), "DIFFERENCE")
        panel_finish(p, .0009, 40, 2); p.data.transform(basis((xo + s * .002, y0, 0), (0, 1, 0), (0, 0, 1))); bk.append(p)
        f_ = prism("_b", round_poly([(-.040, -.014), (.044, -.014), (.044, .014), (-.044, .014)], .004, 3), .1465, .1520, "z", TMP, MACH); f_.data.transform(basis((xo + s * -.009, y0, 0), (0, 1, 0), (-1, 0, 0))); bk.append(f_)
        for zb in (zt + .004,): bo.append(lathe("_o", (xo + s * -.004, y0, zb), (xo + s, y0, zb), [(0, .0075), (.0095, .0075), (.0125, .0050)], TMP, CHROME, 6))
    r_ = prism("_r", round_poly([(-.011, .1385), (.011, .1385), (.011, .1465), (-.011, .1465)], .002, 2), .900, 1.300, "y", TMP, MACH); r_.data.transform(Matrix.Translation((SX + s * .1875, 0, 0))); bk.append(r_)
seat += [keep(join(bk, "_b"), "Seat_Brackets_L"), keep(join(bo, "_o"), "Fasteners_Seat_L")]

# ----------------------------------------------------------------- six-point harness
tick("belts")
wb, mt, lbl = [], [], []
buck = SF(t_bk, 0, .036)
Mq = basis(buck, (-1, 0, 0), tang(t_bk))
X1 = (1, 0, 0)
for s in (1, -1):
    bar = V3((SX + s * .070, 1.545, .590))
    o_ = SF(t_slot, s * .070, -.030); i_ = SF(t_slot, s * .070, .030)
    dn = [SF(t, s * (.070 + (.026 - .070) * k), nn) for t, k, nn in ((t_slot - .028, .02, .0310), (arc(z=.66, lo=.4), .14, .0300), (arc(z=.55, lo=.4), .32, .0320), (arc(z=.45, lo=.4), .50, .0400), (arc(z=.36, lo=.4), .66, .0420), (t_hip + .02, .84, .0360), (t_bk + .055, .95, .0320), (t_bk + .022, 1, .0350))]
    wb.append(ribbon("_w", [bar + V3((0, -.012, -.0225)), bar + V3((0, .0215, -.008)), bar + V3((0, .012, .0215)), (bar + o_) / 2 + V3((0, -.002, .012)), o_, i_] + dn, .046, X1, TMP, BELT, n=150))
    t = arc(z=.57, lo=.4); Mz = basis(SF(t, s * (.070 - .044 * .30), .0335), X1, tang(t))
    fr = prism("_a", round_poly([(-.029, -.020), (.029, -.020), (.029, .020), (-.029, .020)], .005, 4), -.0035, .0035, "z", TMP, MACH)
    boolean(fr, prism("_h", racetrack(.048, .010, 6), -.02, .02, "z", TMP), "DIFFERENCE"); panel_finish(fr, .0009, 40, 2)
    fr.data.transform(Mz); mt.append(fr)
    mt.append(lathe("_a", Mz @ Vector((-.027, .004, .004)), Mz @ Vector((.027, .004, .004)), [(0, .0042), (.054, .0042)], TMP, CHROME, 16))
    side_ = tang(t_lap)
    w_ = cw(t_lap)[0]
    P_ = [V3((SX + s * (w_ + .024), SF(t_lap, 0, .070)[1] + .020, .168)), V3((SX + s * (w_ + .022), *SF(t_lap, 0, .062)[1:])), V3((SX + s * (w_ - .004), *SF(t_lap, 0, .072)[1:])), SF(t_lap - .010, s * (w_ - .040), .056), SF(t_lap - .035, s * .105, .044), SF(t_bk + .010, s * .060, .0345), SF(t_bk, s * .024, .0350)]
    wb.append(ribbon("_w", P_, .046, [side_ if i < 44 else tang(t_bk) * 1.0 for i in range(80)], TMP, BELT, n=80))
    a_ = SF(t_lap - .036, s * .104, .0465)
    Mz = basis(a_, V3(P_[4]) - V3(P_[5]), tang(t_bk))
    fr = prism("_a", round_poly([(-.016, -.030), (.016, -.030), (.016, .030), (-.016, .030)], .005, 4), -.0035, .0035, "z", TMP, MACH); panel_finish(fr, .0009, 40, 2); fr.data.transform(Mz); mt.append(fr)
    mt.append(turn(basis((SX + s * (w_ + .024), SF(t_lap, 0, .070)[1] + .020, .160), (0, 1, 0), (0, 0, 1)), (0, 0), -.004, [(0, .013), (.008, .013)], CHROME, 24))
wb.append(ribbon("_w", [SF(t_cr, 0, -.050), SF(t_cr, 0, .010), SF(t_cr + .004, 0, .0445), SF(t_cr + .030, 0, .0420), SF(t_bk - .045, 0, .0330), SF(t_bk - .018, 0, .0345)], .046, X1, TMP, BELT, n=50))
seat += [keep(join(wb, "_w"), "Harness_Webbing_L"), keep(join(mt, "_m"), "Harness_Adjusters_L")]
bb = [turn(Mq, (0, 0), 0, [(-.008, .030), (-.006, .034), (.006, .034), (.009, .031)], TRIM, 48), turn(Mq, (0, 0), .009, [(-.001, .024), (.006, .024), (.0085, .020), (.0085, .010), (.006, .009)], TRIM, 40)]
tn_ = []
for a in (math.radians(65), math.radians(115), 0, math.pi, -math.pi / 2):
    o = prism("_t", round_poly([(.022, -.013), (.050, -.019), (.050, .019), (.022, .013)], .003, 3), -.0022, .0022, "z", TMP, CHROME); o.data.transform(Mq @ Matrix.Rotation(a, 4, "Z")); tn_.append(o)
hd_ = prism("_h", round_poly([(-.024, -.005), (.024, -.005), (.024, .005), (-.024, .005)], .003, 3), .016, .023, "z", TMP, RED); panel_finish(hd_, .0012, 40, 2); hd_.data.transform(Mq); bb.append(hd_)
seat += [keep(join(bb, "_b"), "Harness_Buckle_L"), keep(join(tn_, "_t"), "Harness_Tongues_L")]
for o in list(seat): seat.append(mirrored(o, o.name[:-1] + "R", IN))

# ----------------------------------------------------------------- fire extinguisher in front of the passenger seat
M = basis((-.150, .690, .206), (0, 1, 0), (0, 0, 1))
M = basis((-.170, .690, .206), (0, -1, 0), (0, 0, 1))
if (np.array(M)[:3, 2] @ V3((-1, 0, 0))) < 0: M = basis((-.170, .690, .206), (0, 1, 0), (0, 0, 1))
turn(M, (0, 0), 0, [(0, .018), (.004, .030), (.018, .047), (.036, .0535), (.300, .0535), (.316, .048), (.326, .030), (.328, .012)], CHROME, 64, "Extinguisher_Bottle", IN)
turn(M, (0, 0), .072, [(0, .0541), (.110, .0541)], TRIM, 64, "Extinguisher_Label", IN)
keep(join([turn(M, (0, 0), 0, [(-.034, .010), (-.030, .013), (-.012, .013), (-.010, .017), (.001, .017)], GOLDA, 24), turn(basis((-.158, .690, .206), (1, 0, 0), (0, 1, 0)), (0, 0), 0, [(0, .007), (.030, .007), (.031, .010), (.040, .010)], GOLDA, 20)], "_v"), "Extinguisher_Valve")
keep(join([flat("_c", [(p[0], p[1]) for p in disc_poly((0, 0), .0565, 56)], z, z + .018, M, MACH, bevel=.001, coll=TMP) for z in (.040, .245)] +
          [prism("_c", round_poly([(.638, .1385), (.742, .1385), (.728, .162), (.652, .162)], .004, 3), -.170 - z - .018, -.170 - z, "x", TMP, MACH) for z in (.040, .245)], "_c"), "Extinguisher_Clamps")

# ----------------------------------------------------------------- door cards
tick("doors")
for s, L in SIDES:
    dt = bvh(OB["Door_" + L])
    hit = lambda y, z: (lambda h: s * h.x if h else None)(dt.ray_cast(Vector((s * .60, y, z)), Vector((s, 0, 0)))[0])
    ZS = np.linspace(.340, .688, 44)
    rows, outer = [], []
    YY = np.arange(.38, 1.60, .003)
    ends = []
    for z in ZS:
        ok = [y for y in YY if (hit(y, z) or 0) > .665]
        ends.append((min(ok) + .020, max(ok) - .020))
    ends = np.array(ends); k5 = np.ones(7) / 7
    ends = np.stack([np.convolve(np.pad(ends[:, i], 3, "edge"), k5, "valid") for i in range(2)], 1)
    ends[:, 0] = np.maximum(ends[:, 0], .555)
    xin = PchipInterpolator([.34, .40, .50, .60, .66, .70, .72], [.800, .796, .782, .762, .740, .713, .700])
    for (y0, y1), z in zip(ends, ZS):
        r = []
        for q in np.linspace(0, 1, 84):
            y = y0 + (y1 - y0) * q
            x = float(xin(z))
            e = ((y - 1.03) / .355) ** 2 + ((z - .535) / .082) ** 2          # long oval recess with the pull bar
            x += .026 * (1 / (1 + math.exp((e - 1) * 7)))
            e2 = ((y - 1.03) / .270) ** 2 + ((z - .522) / .040) ** 2         # bulge inside it
            x -= .013 * math.exp(-e2 * 1.4)
            x += .006 * math.exp(-((z - .432) / .006) ** 2) * (1 if abs(y - 1.05) < .42 else max(0, 1 - (abs(y - 1.05) - .42) / .05))      # lower crease
            h = hit(y, z)
            r.append((min(x, (h or 9) - .006), y, z))
        rows.append(r)
    G = np.array(rows)
    # border turned back to the outer skin
    def ret(P_, k):
        return np.array([((lambda h: p[0] + (max(p[0] + .002, h - .010) - p[0]) * k if h else p[0] + .03 * k)(hit(p[1], p[2])), p[1], p[2]) for p in P_])
    Gb = G.copy(); Gb = np.concatenate([[ret(G[0], 1)], [ret(G[0], .5)], G, [ret(G[-1], .5)], [ret(G[-1], 1)]])
    col0 = np.array([ret([r[0]], 1)[0] for r in Gb]); col1 = np.array([ret([r[-1]], 1)[0] for r in Gb])
    Gb = np.concatenate([col0[:, None], Gb, col1[:, None]], 1)
    B2 = Gb.copy(); N_ = grid_normals(Gb); N_ *= np.sign(N_[len(N_) // 2, 40, 0])
    B2 = Gb + N_ * .0030
    f = lambda A: A * [s, 1, 1]
    dc = solid("DoorCard_" + L, f(Gb), f(B2), IN, AERO, 45)
    xw = lambda y, z: s * (float(xin(z)))
    p0, p1 = (xw(0, .548) + s * .002, .870, .548), (xw(0, .545) + s * .002, 1.190, .545)
    tube("DoorPull_" + L, np.linspace(p0, p1, 16), .0100, IN, LEATHER, 20)
    al = []
    for p, d in ((p0, -1), (p1, 1)):
        al.append(lathe("_e", V3(p) - V3((0, d * .004, 0)), V3(p) + V3((0, d, 0)), [(0, .0106), (.020, .0106), (.026, .0088)], TMP, MACH, 28))
        al.append(rod("_e", V3(p) + V3((0, d * .012, 0)), V3(p) + V3((s * .034, d * .012, 0)), .0058, TMP, MACH, 20))
    keep(join(al, "DoorPull_Ends_" + L))
    y0 = .870
    st_ = ribbon("DoorStrap_" + L, [(xw(0, .648) - s * .0015, y0 - .080, .648), (xw(0, .648) - s * .003, y0 - .062, .648), (xw(0, .648) - s * .024, y0 - .030, .645), (xw(0, .648) - s * .030, y0, .644), (xw(0, .648) - s * .024, y0 + .030, .645), (xw(0, .648) - s * .003, y0 + .062, .648), (xw(0, .648) - s * .0015, y0 + .080, .648)], .024, (-.3 * s, 0, 1), IN, LEATHER, .0055, 50)
    fs_ = [lathe("_b", (xw(0, .648) + s * .002, y0 + d, .648), (xw(0, .648) - s, y0 + d, .648 + .28), [(0, .0080), (.0085, .0080), (.0105, .0052)], TMP, CHROME, 20) for d in (-.070, .070)]
    keep(join(fs_, "Fasteners_Door_" + L))
    AP.append(["Door_" + L, ["DoorCard_" + L, "DoorPull_" + L, "DoorPull_Ends_" + L, "DoorStrap_" + L, "Fasteners_Door_" + L], (s * .86, .50, .50)])

# ----------------------------------------------------------------- rear bulkhead follows the inside of the panels with a small gap
OB.remove(OB["Monocoque_RearBulkhead"])
pn = [bvh(OB[n]) for n in ("Roof", "RoofScoop", "RearHood", "RearFender_L", "FuelFiller_L", "RoofInletWell_L")]
def reach(o, d, far):
    r = [far]
    for y in (1.597, 1.607, 1.617):
        for t in pn:
            h = t.ray_cast(Vector((o[0], y, o[1])), Vector(d))
            if h[0]: r.append(h[3])
    return min(r)
side_ = [(min(.690 + max(0, z - .30) * .10, .30 + reach((.30, z), (1, 0, 0), 9) - .008), z) for z in np.linspace(.134, .59, 11)]
topz = [(x, .60 + reach((x, .60), (0, 0, 1), .5) - .008) for x in np.linspace(.70, 0, 71)]
topz = [(x, min(q[1] for q in topz[max(0, i - 1):i + 2])) for i, (x, _) in enumerate(topz)]      # never higher than a neighbour, so no spikes in panel gaps
panel_finish(prism("Monocoque_RearBulkhead", sym([(0, .134)] + side_ + topz), 1.600, 1.614, "y", IN, AERO), .0015, 40, 2)

# jamb panels close the cabin off from the wheel arches in front of and behind the doors
jb = [bvh(OB[n]) for n in ("Door_L", "FrontFender_L", "RearFender_L", "Sill_L", "RearHood", "FrontHood", "DoorCard_L", "FenderLouvres_L")] + ([bvh(OB["SideIntake_L"])] if "SideIntake_L" in OB else [])
for n, y0, y1, xi, ztop in (("Front", .412, .418, float(Pr(.415)[0]) - .012, .583), ("Rear", 1.602, 1.612, None, .655)):
    r = []
    zlo = float(Pr(y0)[1]) + .0095
    for z in np.linspace(zlo, ztop, 24):
        x0 = .72
        d = [h[3] for y in (y0 - .006, (y0 + y1) / 2, y1 + .006) for dz in (-.006, 0, .006) for t in jb for h in [t.ray_cast(Vector((x0, y, z + dz)), Vector((1, 0, 0)))] if h[0]]
        r.append((x0 + min(d + [.20]) - .008, z))
    r = [(min(q[0] for q in r[max(0, i - 1):i + 2]), z) for i, (_, z) in enumerate(r)]
    for s, L in SIDES:
        a = [(s * x, z) for x, z in r]
        xb = [(s * (xi if xi else .7265), ztop), (s * (xi if xi else .7265), zlo)]
        if xi:                                            # the front one also rises to the underside of the wing beside the dash
            up = []
            for x in np.linspace(r[-1][0], .545, 36):
                h = [h[3] for y in (y0 - .006, y0, y1, y1 + .006) for t in jb for h in [t.ray_cast(Vector((x, y, .575)), Vector((0, 0, 1)))] if h[0]]
                up.append((x, .575 + min(h + [.11]) - .009))
            up = [(x, max(.590, min(q[1] for q in up[max(0, i - 1):i + 2]))) for i, (x, _) in enumerate(up)]
            xb = [(s * x, z) for x, z in up] + [(s * .545, .588)] + [(s * xi, .588), (s * xi, zlo)]
        prism("Monocoque_Jamb%s_%s" % (n, L), a + xb, y0, y1, "y", IN, AERO)

# ----------------------------------------------------------------- headliner
rt = [bvh(OB[n]) for n in ("Roof", "RoofScoop", "RoofScoopPedestal")]
def rz(x, y):
    v = [h.z for h in (t.ray_cast(Vector((x, y, .70)), Vector((0, 0, 1)))[0] for t in rt) if h]
    return min(v) if v else 1.04
YL = np.linspace(.945, 1.592, 30)
def xe(y):
    for x in np.arange(.30, .60, .004):
        if any(OB_t.ray_cast(Vector((x, y, .80)), Vector((0, 0, 1)))[0] for OB_t in dl) and not rt[0].ray_cast(Vector((x, y, .80)), Vector((0, 0, 1)))[0]: return x
    return .50
dl = [bvh(OB[n]) for n in ("Door_L", "SideGlass_L", "SideGlassSeal_L")]
Z = np.array([[min(rz(x * k, y) for x in (min(xe(y), .49) - .022,)) for k in np.linspace(-1, 1, 41)] for y in YL])
from scipy.ndimage import minimum_filter, gaussian_filter
Zs = np.minimum(gaussian_filter(minimum_filter(Z, 5), 1.6), Z) - .009
G = np.array([[((min(xe(y), .49) - .022) * k, y, Zs[i, j]) for j, k in enumerate(np.linspace(-1, 1, 41))] for i, y in enumerate(YL)])
solid("Headliner", G, G + [0, 0, .003], IN, ALC, 50)

# ----------------------------------------------------------------- hierarchy
tick("hierarchy")
bpy.context.view_layer.update()


def under(name, parent):
    c, p = OB[name], OB[parent]
    mw = c.matrix_world.copy(); c.parent = p; c.matrix_parent_inverse = p.matrix_world.inverted(); c.matrix_world = mw


for par, ch, piv in AP:
    for n in ch: set_origin(OB[n], piv); bpy.context.view_layer.update(); under(n, par)
for o in spin[1:]: under(o.name, "SteeringWheel")
under("SteeringWheel", "SteeringColumn")
for n, piv in (("Pedal_Brake_Arm", (.425, .268, .172)), ("Pedal_Throttle_Arm", (.280, .268, .172))):
    set_origin(OB[n], piv); bpy.context.view_layer.update()
    for q in ("_Pad", "_Bolt"):
        if n[:-4] + q in OB: under(n[:-4] + q, n)
for s, L in SIDES:
    for o in [o for o in IN.objects if o.name.startswith(("Seat", "Harness", "Fasteners_Seat")) and o.name.endswith("_" + L)]:
        set_origin(o, (s * SX, 1.10, .1385))
    bpy.context.view_layer.update()
    for o in [o for o in IN.objects if o.name.startswith(("Seat_", "Harness", "Fasteners_Seat")) and o.name.endswith("_" + L) and o.name != "Seat_" + L]: under(o.name, "Seat_" + L)
e = OB.new("Interior_Dash", None); IN.objects.link(e); e.empty_display_size = .1; e.location = (0, .50, .62)
e2 = OB.new("Interior_Cage", None); IN.objects.link(e2); e2.empty_display_size = .1; e2.location = (0, 1.0, .30)
bpy.context.view_layer.update()
for o in list(IN.objects):
    if o.parent or o in (e, e2): continue
    if o.name.startswith(("Dash", "Vent", "Display", "Gauge", "Console_", "Fasteners_Dash")): under(o.name, "Interior_Dash")
    elif o.name.startswith(("Cage", "Fasteners_Cage")): under(o.name, "Interior_Cage")
for o in list(IN.objects):
    if o.parent is None: under(o.name, "ZONDA_ROOT")
