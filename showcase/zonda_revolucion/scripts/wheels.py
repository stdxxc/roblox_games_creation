"""Stage 3 wheels: tyre, twin-spoke rim, lip stripe, centre nut, drilled vented disc, bell, caliper, pads.
Everything is built around the hub origin with x pointing out of the car (left wheel)."""


def tyre(n, T, lip):
    R, W, rr = T["d"] / 2, T["w"], T["rim"] * .0254 / 2
    h = W / 2
    m = rr + (R - rr) * .55
    half = [(rr - .0008, lip - .050), (rr - .0008, lip - .017), (rr + .0035, lip - .0085), (rr + .0165, lip - .0062), (rr + .0195, h - .0085), (rr + .026, h - .0042)]
    side = curve([(rr + .026, h - .0042, 0), (m, h, 0), (R - .030, h - .0050, 0), (R - .015, h - .0135, 0), (R - .0055, h - .0270, 0), (R - .0015, h - .046, 0), (R, h - .070, 0)], 26)[:, :2]
    half += [tuple(p) for p in side[1:]]
    # moulded rings on the sidewall
    half = [(r, x + (.0007 if abs(r - (rr + .0315)) < .0012 or abs(r - (R - .021)) < .0012 else 0)) for r, x in half]
    g = [W * .105, W * .285] if W > .3 else [W * .115, W * .275]      # four main grooves
    gw, gd = (.0052 if W > .3 else .0045), .0062
    tread = []
    for c in sorted(g, reverse=True):
        tread += [(R, c + gw + .0008), (R - .0008, c + gw), (R - gd, c + gw * .72), (R - gd, c - gw * .72), (R - .0008, c - gw), (R, c - gw - .0008)]
    right = half + tread
    prof = right + [(r, -x) for r, x in right[::-1]]
    ob2 = revolve("Tyre_" + n, prof, TMP, TYRE, 288, closed=True)
    # shoulder slots and centre sipes
    vs, fs = [], []
    N = 60 if W > .3 else 54
    def slot(a, x0, x1, skew, w, d):
        b = len(vs)
        for x, t in ((x0, 0), (x1, 1)):
            for q, dep in ((-1, d), (1, d), (1, -.004), (-1, -.004)):
                ang = a + (skew * t + q * w / 2) / R
                rad = R - dep - (.030 * max(0, (abs(x) - (h - .040)) / .040) ** 2.6 if abs(x) > h - .04 else 0)
                vs.append((x, rad * math.cos(ang), rad * math.sin(ang)))
        fs.extend([(b + 3, b + 2, b + 1, b), (b + 4, b + 5, b + 6, b + 7)] + [(b + i, b + (i + 1) % 4, b + 4 + (i + 1) % 4, b + 4 + i) for i in range(4)])
    for i in range(N):
        a = 2 * math.pi * i / N
        for q in (1, -1):
            o = 0 if q > 0 else math.pi / N
            slot(a + o, q * (g[1] + gw + .010), q * (h - .0075), .010, .0030, .0050)
            slot(a + o + math.pi / N, q * (g[0] + gw * .6), q * (g[1] - gw - .012), .012, .0022, .0045)
            if i % 2 == 0:
                slot(a + o * 2, q * (g[1] - gw - .016), q * (g[1] - gw * .6), -.004, .0022, .0045)
    cu = new_obj("_slots", vs, fs, TMP); recalc(cu)
    boolean(ob2, cu, "DIFFERENCE")
    finish(ob2, True, 32)
    return ob2


def rim(n, T, tag):
    W, rr = T["w"], T["rim"] * .0254 / 2
    h = W / 2
    lip = h - .010
    xe = lip - (.046 if tag == "F" else .112)          # where the spokes meet the barrel
    xh = lip - (.020 if tag == "F" else .062)          # front of the hub boss
    prof = [(rr + .0165, lip - .0045), (rr + .0050, lip - .0070), (rr - .0008, lip - .0150), (rr - .0010, lip - .055), (rr - .0110, lip - .068),
            (rr - .0110, -h + .078), (rr - .0010, -h + .062), (rr - .0008, -h + .026), (rr + .0050, -h + .018), (rr + .0150, -h + .0155), (rr + .0150, -h + .0115),
            (rr - .0040, -h + .0125), (rr - .0065, -h + .022), (rr - .0065, -h + .064), (rr - .0165, -h + .082), (rr - .0165, xe - .022),
            (rr - .0165, xe - .001), (rr - .0070, xe + .006), (rr - .0060, lip - .012), (rr + .0010, lip - .0030), (rr + .0050, lip), (rr + .0165, lip)]
    ob = revolve("Rim_" + n, prof, TMP, RIM, 192)
    r0, r1 = .058, rr - .0125
    sp = []
    for k in range(8):                                  # eight twin spokes
        a = 2 * math.pi * k / 8
        ca, sa = math.cos(a), math.sin(a)
        for d in (-1, 1):
            rings = []
            for t in np.linspace(0, 1, 22):
                r = r0 + (r1 - r0) * t
                off = d * (.0125 + .0070 * t ** 1.5 + .0040 * max(0, (t - .86) / .14) ** 2)
                w = .0060 + .0014 * abs(t - .45) + .0028 * max(0, (t - .84) / .16) ** 2 + .0030 * max(0, (.16 - t) / .16)
                xf = xh + .001 - (xh - xe + .004) * t ** 1.9
                dep = .030 - .010 * t
                sec = [(-w * .55, 0), (w * .55, 0), (w, -.0040), (w * .92, -dep * .75), (w * .55, -dep), (-w * .55, -dep), (-w * .92, -dep * .75), (-w, -.0040)]
                rings.append([(xf + x, r * ca - (off + q) * sa, r * sa + (off + q) * ca) for q, x in sec])
            sp.append(skin("_sp", rings, TMP, RIM))
    boss = revolve("_b", [(0, xh - .052), (.060, xh - .052), (.0715, xh - .040), (.0735, xh - .010), (.0700, xh + .0005), (.0600, xh + .0050), (.0520, xh + .0055), (.0490, xh + .0020), (.0480, xh - .0040), (0, xh - .0040)], TMP, RIM, 96, closed=False)
    for o in sp + [boss]:
        boolean(ob, o, "UNION")
    # tyre valve
    v = lathe("_v", (xe + .004, 0, 0), (xe + .036, 0, 0), [(0, .0048), (.012, .0048), (.012, .0036), (.026, .0036), (.0265, .0042), (.034, .0042)], TMP, METAL, 16)
    v.data.transform(Matrix.Translation((0, (rr - .0145) * math.cos(.39), (rr - .0145) * math.sin(.39))))
    v.name = "TyreValve_" + n
    panel_finish(ob, .0016, 34, 2, .0004)
    st = revolve("RimStripe_" + n, [(rr + .0168, lip - .0040), (rr + .0170, lip + .0006), (rr + .0060, lip + .0006), (rr + .0050, lip - .0004), (rr + .0050, lip - .0002), (rr + .0163, lip - .0002), (rr + .0162, lip - .0040)], TMP, YEL, 192)
    nut = revolve("_n", [(0, xh - .0038), (.0438, xh - .0038), (.0450, xh - .0026), (.0450, xh + .0062), (.0436, xh + .0078), (.0270, xh + .0078), (0, xh + .0078)], TMP, METAL, 72, closed=False)
    hx = prism("_x", [(.0245 / math.cos(math.pi / 6) * math.cos(a), .0245 / math.cos(math.pi / 6) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)], xh + .004, xh + .036, "x", TMP, METAL)
    boolean(hx, revolve("_c", [(0, xh), (.031, xh), (.031, xh + .029), (.0243, xh + .0365), (0, xh + .0365)], TMP, METAL, 72, closed=False), "INTERSECT")
    boolean(nut, hx, "UNION")
    bore = [lathe("_o", (xh - .001, .0355 * math.cos(a), .0355 * math.sin(a)), (xh + .02, .0355 * math.cos(a), .0355 * math.sin(a)), [(0, .0027), (.02, .0027)], TMP, DARK, 16) for a in np.linspace(.3, .3 + 2 * math.pi, 6, endpoint=False)]
    bore.append(lathe("_o", (xh + .022, 0, 0), (xh + .05, 0, 0), [(0, .010), (.02, .010)], TMP, DARK, 28))
    boolean(nut, join(bore, "_o"), "DIFFERENCE")
    panel_finish(nut, .0008, 34, 2, .0003)
    nut.name = "CentreNut_" + n
    return ob, st, nut, v, lip, xe, xh


def brakes(n, tag, xh, xb):
    """xb is the disc plane."""
    r1, r0, t, pl = DISC_D / 2, .114, DISC_T, .0095
    d = revolve("BrakeDisc_" + n, [(r0, xb + t / 2 - pl), (r0, xb + t / 2 - .001), (r0 + .001, xb + t / 2), (r1 - .001, xb + t / 2), (r1, xb + t / 2 - .001), (r1, xb + t / 2 - pl)], TMP, DISC, 192)
    d2 = revolve("_d", [(r0, xb - t / 2 + pl), (r0, xb - t / 2 + .001), (r0 + .001, xb - t / 2), (r1 - .001, xb - t / 2), (r1, xb - t / 2 + .001), (r1, xb - t / 2 + pl)], TMP, DISC, 192)
    va = []
    for k in range(48):                                 # curved cooling vanes
        a = 2 * math.pi * k / 48
        p = [((r0 + .003 + (r1 - r0 - .007) * q), a + .20 * q ** 1.3) for q in np.linspace(0, 1, 7)]
        L_ = [(r * math.cos(b) - w * math.sin(b), r * math.sin(b) + w * math.cos(b)) for r, b in p for w in (.0016,)]
        R_ = [(r * math.cos(b) + w * math.sin(b), r * math.sin(b) - w * math.cos(b)) for r, b in p for w in (.0016,)]
        va.append(prism("_v", L_ + R_[::-1], xb - t / 2 + pl - .002, xb + t / 2 - pl + .002, "x", TMP, DISC))
    boolean(d, d2, "UNION"); boolean(d, join(va, "_v"), "UNION")
    ho = []
    for k in range(24):                                 # cross drilling, slanted rows as on the close-up
        for j in range(5):
            r = r0 + .012 + j * .0135
            b = 2 * math.pi * (k + j * .36 + (.5 if j % 2 else 0) * .28) / 24
            ho.append(lathe("_o", (xb - t, r * math.cos(b), r * math.sin(b)), (xb + t, r * math.cos(b), r * math.sin(b)), [(0, .0027), (2 * t, .0027)], TMP, DISC, 10))
    boolean(d, join(ho, "_o"), "DIFFERENCE")
    finish(d, True, 32)
    # bell with bobbins
    ho = [(r0 - .009) * 1.0, xb + t / 2 - pl]
    bell = revolve("BrakeBell_" + n, [(r0 + .004, xb - .0035), (r0 + .004, xb + .0035), (r0 - .012, xb + .0040), (r0 - .016, xb + .010), (.074, xb + .026), (.030, xb + .026), (.030, xb + .020), (.072, xb + .020), (r0 - .020, xb + .004), (r0 - .014, xb - .0035)], TMP, AERO, 120)
    ho = [lathe("_o", (xb, .092 * math.cos(a), .092 * math.sin(a)), (xb + .05, .092 * math.cos(a), .092 * math.sin(a)), [(0, .0065), (.05, .0065)], TMP, AERO, 20) for a in np.linspace(0, 2 * math.pi, 12, endpoint=False)]
    boolean(bell, join(ho, "_o"), "DIFFERENCE")
    bb = [lathe("_o", (xb - .0060, (r0 - .003) * math.cos(a), (r0 - .003) * math.sin(a)), (xb + .0075, (r0 - .003) * math.cos(a), (r0 - .003) * math.sin(a)), [(0, .0055), (.001, .0065), (.0125, .0065), (.0135, .0055)], TMP, METAL, 18) for a in np.linspace(.13, .13 + 2 * math.pi, 12, endpoint=False)]
    finish(bell, True, 32)
    bob = join(bb, "BrakeBobbins_" + n)

    # monobloc caliper: front trails the axle, rear leads it
    six = tag == "F"
    a0 = 0 if six else math.pi
    A = .56 if six else .44
    ro, ri = .2085, .1240
    arc = lambda r, a, m: [(r * math.cos(b), r * math.sin(b)) for b in np.linspace(-a, a, m)]
    out = arc(ro, A * .93, 30) + [(.196 * math.cos(A * 1.04), .196 * math.sin(A * 1.04)), (.150 * math.cos(A * 1.10), .150 * math.sin(A * 1.10))] + arc(ri, A * .92, 20)[::-1] + \
        [(.150 * math.cos(A * 1.10), -.150 * math.sin(A * 1.10)), (.196 * math.cos(A * 1.04), -.196 * math.sin(A * 1.04))]
    rot = lambda P: [(p * math.cos(a0) - q * math.sin(a0), p * math.sin(a0) + q * math.cos(a0)) for p, q in P]
    hw = .056 if six else .050
    c = prism("Caliper_" + n, rot(round_poly(out, .006, 3)), xb - hw, xb + hw, "x", TMP, RED)
    # crowned outer faces
    boolean(c, revolve("_k", [(.06, xb - hw + .010), (.12, xb - hw + .004), (.165, xb - hw), (.198, xb - hw + .003), (.2090, xb - hw + .013), (.2100, xb), (.2090, xb + hw - .013), (.198, xb + hw - .003), (.165, xb + hw), (.12, xb + hw - .004), (.06, xb + hw - .010)], TMP, RED, 128), "INTERSECT")
    boolean(c, revolve("_k", [(.04, xb - .0190), (.1945, xb - .0190), (.1945, xb + .0190), (.04, xb + .0190)], TMP, RED, 128), "DIFFERENCE")
    # pad slot and bridge windows
    win = lambda b0, b1: [(r * math.cos(b), r * math.sin(b)) for r, bs in ((.140, np.linspace(b0, b1, 8)), (.23, np.linspace(b1, b0, 8))) for b in bs]
    boolean(c, prism("_k", rot(win(-A * .62, A * .62)), xb - .0315, xb + .0315, "x", TMP, RED), "DIFFERENCE")
    for b in ((-.02, .02),) if six else ():
        boolean(c, prism("_k", rot([(.1955, -.009), (.2065, -.009), (.2065, .009), (.1955, .009)]), xb - .033, xb + .033, "x", TMP, RED), "UNION")
    # shallow recesses over the pistons on the outer face
    np_ = 3 if six else 2
    for q in range(np_):
        b = (q - (np_ - 1) / 2) * A * (.62 if six else .74)
        y, z = rot([(.163 * math.cos(b), .163 * math.sin(b))])[0]
        pr = .0165 if six and q == 1 else .0180
        for sx in (1, -1):
            boolean(c, lathe("_k", (xb + sx * (hw - .0022), y, z), (xb + sx * (hw + .02), y, z), [(0, pr), (.02, pr + .002)], TMP, RED, 36), "DIFFERENCE")
    panel_finish(c, .0022, 34, 3, .0005)
    pd = []
    for sx in (1, -1):
        P = [(r * math.cos(b), r * math.sin(b)) for r, bs in ((.128, np.linspace(-A * .58, A * .58, 16)), (.199, np.linspace(A * .58, -A * .58, 16))) for b in bs]
        pd.append(prism("_p", rot(P), *sorted((xb + sx * .0174, xb + sx * .0305)), "x", TMP, DARK))
    pads = join(pd, "BrakePads_" + n)
    fx = []
    for b in (-A * .80, A * .80):                       # bridge bolts and bleed screws
        y, z = rot([(.204 * math.cos(b), .204 * math.sin(b))])[0]
        for sx in (1, -1):
            fx.append(lathe("_f", (xb + sx * .036, y, z), (xb + sx * .036, y * 1.045, z * 1.045), [(0, .0060), (.0085, .0060), (.0092, .0052)], TMP, METAL, 6))
    y, z = rot([(.206 * math.cos(A * .5), .206 * math.sin(A * .5))])[0]
    fx.append(lathe("_f", (xb - .040, y, z), (xb - .040, y * 1.08, z * 1.08), [(0, .0035), (.006, .0035), (.006, .0024), (.0155, .0024)], TMP, METAL, 12))
    fix = join(fx, "Fasteners_Caliper_" + n)
    return d, bell, bob, c, pads, fix


def build_wheels():
    out = {}
    for tag, T, X, y in (("F", TYRE_F, XF, 0), ("R", TYRE_R, XR, WHEELBASE)):
        n = tag + "L"
        W = T["w"] / 2
        ri, st, nut, va, lip, xe, xh = rim(n, T, tag)
        ty = tyre(n, T, lip)
        xb = xe - .077 if tag == "F" else xe - .062     # disc plane: caliper clears the spokes
        parts = {"spin": [ty, ri, st, nut, va], "fixed": []}
        d, bell, bob, c, pads, fix = brakes(n, tag, xh, xb)
        parts["spin"] += [d, bell, bob]
        parts["fixed"] += [c, pads, fix]
        out[tag] = (xe, xh, xb)
        for s, L in ((1, "L"), (-1, "R")):
            m = tag + L
            hub = OB["Hub_" + m]
            sp = OB.new("Spin_" + m, None); C["Wheels"].objects.link(sp)
            sp.empty_display_type = "CIRCLE"; sp.empty_display_size = .12
            sp.parent = hub
            for k, lst in parts.items():
                for o in lst:
                    if s > 0:
                        q = o; TMP.objects.unlink(o); C["Wheels"].objects.link(o)
                        q.name = o.name.split(".")[0]
                    else:
                        q = mirrored(o, o.name[:-2] + m, C["Wheels"])
                    q.data.name = q.name
                    q.parent = sp if k == "spin" else hub
    return out
