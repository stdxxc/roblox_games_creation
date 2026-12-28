"""Front corner after the photos: nothing wider than the tyres, upper canard with an end plate, two small blades under it."""
from carbon_uv import carbon_uv
CW = .938                                                                     # outer limit of the canards (tyre: .966)
step = lambda q: (lambda t: t * t * (3 - 2 * t))(np.clip(q, 0, 1))


def tuck(P):
    """Sweep the corner in front of the wheel inwards so the chevron faces forward as on the photos; side view unchanged."""
    a = np.abs(P[:, 0]); d = .046 * step((-.445 - P[:, 1]) / .235) * step((.560 - P[:, 2]) / .20) * step((a - .70) / .14)
    Q = P.copy(); Q[:, 0] -= np.sign(P[:, 0]) * d; return Q


for n in ("FrontFender_", "FrontDuct_", "FrontDuctBack_"):
    for L in "LR":
        o = OB[n + L]; M = np.array(o.matrix_world); I = np.linalg.inv(M); W_ = np.array([o.matrix_world @ v.co for v in o.data.vertices]); Q = tuck(W_)
        o.data.vertices.foreach_set("co", (Q @ I[:3, :3].T + I[:3, 3]).astype(np.float32).ravel()); o.data.update(); weighted_normals(o); print("tuck", o.name, "max shift %.3f" % np.abs(Q - W_).max())


from scipy.ndimage import gaussian_filter, map_coordinates
F1 = np.array((.21, .45)) / math.hypot(.21, .45); F2 = np.array((F1[1], -F1[0])); FC = np.array((.83, -.60))
crease = lambda z: np.interp(z, (.35, .38, .41, .44, .47), (.740, .765, .782, .803, .815))
for s, L in ((1, "L"), (-1, "R")):                                            # pucker behind the crease just above the canard: moved along the outward direction only
    o = OB["FrontFender_" + L]; t_ = bvh(o); W_ = world(o); st = .0025; qs, zs = np.arange(-.26, .10, st), np.arange(.30, .52, st); H = np.full((len(qs), len(zs)), np.nan)
    for i, q in enumerate(qs):
        b_ = FC + F1 * q + F2 * .3
        for j, z in enumerate(zs):
            h = t_.ray_cast(Vector((s * b_[0], b_[1], z)), Vector((-s * F2[0], -F2[1], 0)))
            if h[0]: H[i, j] = (h[0].x * s - FC[0]) * F2[0] + (h[0].y - FC[1]) * F2[1]
    ZZ = np.tile(zs, (len(qs), 1)); XX = FC[0] + F1[0] * qs[:, None] + F2[0] * np.nan_to_num(H); ok = np.isfinite(H) & (XX > crease(ZZ) + .003); H0 = np.nan_to_num(H)
    G_ = gaussian_filter(H0 * ok, (6, 9)) / np.maximum(gaussian_filter(ok.astype(float), (6, 9)), 1e-3)
    wt = step((XX - crease(ZZ) - .003) / .012) * step((crease(ZZ) + .080 - XX) / .035) * step((ZZ - .315) / .02) * step((.480 - ZZ) / .04) * ok; DD = gaussian_filter((G_ - H0) * wt, 1)
    a = np.stack([W_[:, 0] * s, W_[:, 1]], 1) - FC; q, h, z = a @ F1, a @ F2, W_[:, 2]; at = lambda A_: map_coordinates(A_, [(q - qs[0]) / st, (z - zs[0]) / st], order=1, mode="constant"); m = (np.abs(h - at(H0)) < .009) & (q > qs[0]) & (q < qs[-1]) & (z > zs[0]) & (z < zs[-1])
    d = at(DD) * m; W_[:, 0] += s * d * F2[0]; W_[:, 1] += d * F2[1]; I = np.linalg.inv(np.array(o.matrix_world)); o.data.vertices.foreach_set("co", (W_ @ I[:3, :3].T + I[:3, 3]).astype(np.float32).ravel()); o.data.update(); weighted_normals(o); print("pucker", L, int((np.abs(d) > 1e-4).sum()), "max move %.4f" % np.abs(d).max())


def put_in(ob, name, ref):
    """Swap the mesh of an existing part, or add a new one beside `ref` on the same hinge."""
    carbon_uv(ob)
    I = np.array(ref.matrix_world.inverted()); q = np.array([v.co for v in ob.data.vertices]); ob.data.vertices.foreach_set("co", (q @ I[:3, :3].T + I[:3, 3]).astype(np.float32).ravel()); ob.data.update()
    if name in OB:
        OB[name].data = ob.data; OB[name].data.name = name; bpy.data.objects.remove(ob); return
    ob.name = name; ob.data.name = name; ob.parent = ref.parent; ob.matrix_parent_inverse = ref.matrix_parent_inverse.copy(); ob.matrix_basis = ref.matrix_basis.copy()


# ---------------------------------------------------------------- lower corner: one fair panel between the duct opening and the arch, its upper edge under the canard
ROOT = np.array(curve([(-.96, .336, 0), (-.80, .343, 0), (-.68, .352, 0), (-.60, .366, 0), (-.525, .390, 0), (-.455, .425, 0), (-.40, .455, 0)], 90))[:, :2]
EDGE = np.array(curve([(.119, .806, 0), (.150, .799, 0), (.200, .784, 0), (.250, .758, 0), (.285, .728, 0), (.312, .690, 0), (.332, .640, 0), (.345, .600, 0)], 80))[:, :2]
C0 = np.array((.83, -.60)); E1 = np.array((.21, .45)) / math.hypot(.21, .45); E2 = np.array((E1[1], -E1[0]))
basis_ = lambda q, z: np.stack([(q / .25) ** i * ((z - .23) / .11) ** j for i in range(5) for j in range(3)], -1)
for s, L in ((1, "L"), (-1, "R")):
    o = OB["FrontFender_" + L]; t_ = bvh(o); D = []
    for z in np.arange(.128, .400, .008):
        for y in np.arange(-.64, -.425, .010):
            h = t_.ray_cast(Vector((s * 1.3, y, z)), Vector((-s, 0, 0)))
            if h[0] and h[1].x * s > .5: D.append((h[0].x * s, h[0].y, z))
        for x in np.arange(.64, .84, .008):
            h = t_.ray_cast(Vector((s * x, -1.5, z)), Vector((0, 1, 0)))
            if h[0] and h[1].x * s > .45 and h[0].y < -.6 and z < .355: D.append((h[0].x * s, h[0].y, z))
    D = np.array(D); q = (D[:, :2] - C0) @ E1; hh = (D[:, :2] - C0) @ E2; w = np.ones(len(D))
    for _ in range(12):                                                      # robust fit: folds of the old edge get no weight
        A_ = basis_(q, D[:, 2]); k = np.linalg.lstsq(A_ * w[:, None], hh * w, rcond=None)[0]; e = hh - A_ @ k; w = 1 / (1 + (e / .002) ** 2)
    fit = lambda q, z: basis_(q, z) @ k
    print("corner", L, "samples", len(D), "deviation median %.4f, 90%% %.4f" % (np.median(np.abs(e)), np.quantile(np.abs(e), .9)))
    OFF = .0028; qq = np.linspace(-.40, .24, 400); G = []
    for v in np.linspace(0, 1, 34):
        z = np.full(400, .119)
        for _ in range(3): xy = C0 + qq[:, None] * E1 + (fit(qq, z) + OFF)[:, None] * E2; z = .119 + v * (np.interp(xy[:, 1], ROOT[:, 0], ROOT[:, 1]) - .0012 - .119)
        on = (xy[:, 0] >= np.interp(z, EDGE[:, 0], EDGE[:, 1])) & (xy[:, 1] <= -.4262); a, b = qq[np.flatnonzero(on)[[0, -1]]]; c = np.linspace(a, b, 70)
        z = np.interp(c, qq, z); xy = C0 + c[:, None] * E1 + (fit(c, z) + OFF)[:, None] * E2; row = [(s * x, y, zz) for (x, y), zz in zip(xy, z)]; f0 = row[0]
        G.append([(f0[0] + s * .010, f0[1] + .022, f0[2]), (f0[0] + s * .0035, f0[1] + .010, f0[2]), (f0[0] + s * .0004, f0[1] + .0030, f0[2])] + row)
    G = np.array(G); c = grid_mesh("_fc", G if s > 0 else G[:, ::-1], o.users_collection[0], o.data.materials[0], .0020); weighted_normals(c)
    # the old skin steps back behind the panel
    M = np.array(o.matrix_world); I = np.linalg.inv(M); W_ = world(o); a = np.stack([np.abs(W_[:, 0]), W_[:, 1]], 1) - C0; q, h = a @ E1, a @ E2; z = W_[:, 2]
    m = (z < np.interp(W_[:, 1], ROOT[:, 0], ROOT[:, 1]) - .004) & (W_[:, 1] < -.428) & (np.abs(W_[:, 0]) > np.interp(z, EDGE[:, 0], EDGE[:, 1]) - .035); lim = fit(np.clip(q, -.40, .24), np.clip(z, .119, .45)) - .0030; m &= h > lim
    W_[m, 0] += s * (lim - h)[m] * E2[0]; W_[m, 1] += (lim - h)[m] * E2[1]; o.data.vertices.foreach_set("co", (W_ @ I[:3, :3].T + I[:3, 3]).astype(np.float32).ravel()); o.data.update(); weighted_normals(o); print("old skin moved", int(m.sum()))
    put_in(c, "FrontCorner_" + L, o)
bpy.context.view_layer.update()

for s, L in ((1, "L"), (-1, "R")):
    up = OB["CanardUpper_" + L]; lo = OB["CanardLower_" + L]; ff, fc = bvh(OB["FrontFender_" + L]), bvh(OB["FrontCorner_" + L]); mat = up.data.materials[0]; co = up.users_collection[0]

    def root(y, z, dx=.004):
        h = [t.ray_cast(Vector((s * 1.3, y, z)), Vector((-s, 0, 0)))[0] for t in (ff, fc)]; return (s * max(abs(k.x) for k in h if k) - s * dx, y, z)

    def out(y, z, x): return (s * x, y, z)
    # upper: strip along the lip, then a blade climbing to the arch
    i_ = [(s * .500, -.925, .341), (s * .62, -.872, .341), (s * .715, -.800, .343)] + [root(y, z) for y, z in ((-.68, .352), (-.60, .366), (-.525, .390), (-.455, .425))]
    o_ = [out(-.972, .336, .505), out(-.930, .335, .68), out(-.868, .337, .800), out(-.780, .344, .878), out(-.670, .362, .922), out(-.560, .395, .936), out(-.462, .440, CW)]
    b = blade("_up", i_, o_, .0065, co, mat, 48, .4); hard(b, .0010, 60) if "hard" in globals() else panel_finish(b, .0010, 60); put_in(b, "CanardUpper_" + L, up)
    # end plate: leaf hanging from the outer edge, blunt in front, pointed at the top rear
    E_ = curve(o_, 200); k = np.flatnonzero((E_[:, 1] > -.800)); E_ = E_[k]; t = np.linspace(0, 1, len(E_)); idx = np.linspace(0, len(E_) - 1, 44).round().astype(int); E_, t = E_[idx], t[idx]
    hang = .040 * np.minimum(1, np.sqrt(t / .16)) * (1 - t ** 2.4) + .0015; rise = .0055 * np.minimum(1, np.sqrt(t / .06)) + .001
    T_ = np.gradient(E_[:, :2], axis=0); T_ /= np.hypot(*T_.T)[:, None]; N_ = np.stack([-T_[:, 1], T_[:, 0]], 1); N_ *= np.sign(N_[:, :1]) * s
    rings = [[(e[0] + n_[0] * a, e[1] + n_[1] * a, e[2] + z) for a, z in ((-.0010, r), (.0022, r), (.0022, -h), (-.0010, -h))] for e, n_, h, r in zip(E_, N_, hang, rise)]
    b = skin("_pl", rings, co, mat, angle=50); panel_finish(b, .0007, 50); put_in(b, "CanardPlate_" + L, up)
    # two small blades: start as a point behind the chevron, widen towards the arch
    for name, r_, w_ in (("CanardMid_", [(-.655, .246), (-.585, .259), (-.505, .287), (-.430, .332)], [(.243, .004), (.254, .040), (.283, .934), (.340, CW)]),
                         ("CanardLower_", [(-.635, .178), (-.565, .189), (-.495, .210), (-.430, .245)], [(.175, .004), (.184, .040), (.206, .934), (.252, CW)])):
        i_ = [root(y, z) for y, z in r_]; o_ = [(p[0] + s * (.004 + w) if w < .5 else s * w, p[1] - (.006 if w < .5 else .012), z) for p, (z, w) in zip(i_, w_)]
        b = blade("_bl", i_, o_, .0055, co, mat, 36, .4); panel_finish(b, .0010, 60); put_in(b, name + L, lo)
bpy.context.view_layer.update()
for n in ("CanardUpper_L", "CanardPlate_L", "CanardMid_L", "CanardLower_L", "CanardUpper_R", "CanardPlate_R", "CanardMid_R", "CanardLower_R"):
    W_ = world(OB[n]); print("canard", n, W_.min(0).round(3), W_.max(0).round(3))

# ---------------------------------------------------------------- chevron: measured again on the photos, all of it below the upper canard
from stripes import signed, poly_normals, put
TOP = [(-.405, .420), (-.455, .387), (-.525, .354), (-.600, .331), (-.670, .315), (-.730, .305)]; LOW = [(-.730, .305), (-.686, .215), (-.650, .140)]
for s, L in ((1, "L"), (-1, "R")):
    f = OB["FrontFender_" + L]; put(f.data, "Stripe", "POINT", "FLOAT_VECTOR", "vector", np.full((len(f.data.vertices), 3), -1.))
    o = OB["FrontCorner_" + L]; W_ = world(o); y, z = W_[:, 1], W_[:, 2]; Q = np.stack([y, z], 1); N_ = poly_normals(o); T = np.array(TOP)
    for _ in range(4): T = np.vstack([T[:1], np.stack([T[:-1] * .75 + T[1:] * .25, T[:-1] * .25 + T[1:] * .75], 1).reshape(-1, 2), T[-1:]])
    d1, d2 = -signed(Q, T), -signed(Q, LOW); above = z > np.interp(y, ROOT[:, 0], ROOT[:, 1]) + .004; above |= y < -.760; d1[above] = -1
    put(o.data, "Stripe", "POINT", "FLOAT_VECTOR", "vector", np.stack([d1, d2, np.where(above, -1., 1.)], 1)); put(o.data, "Paint", "FACE", "FLOAT", "value", ((N_[:, 0] * s - .6 * N_[:, 1]) > .15).astype(float))
