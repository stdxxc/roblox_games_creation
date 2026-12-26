"""Headlight correction, measured against photos cm02, cm03, cm11, cm12: both lamps of a pair sit on one broad, nearly flat face of the
fender, each in a raised bezel with a bright reflector and a large ringed projector. Works on the finished model in place."""
import math
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def _smooth(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def _tree(obs):
    V, F = [], []
    for o in obs:
        n = len(V); V += world(o).tolist(); F += [tuple(j + n for j in f.vertices) for f in o.data.polygons]
    return BVHTree.FromPolygons(V, F)


def _tidy(ob, mat=None):
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES"); bm.to_mesh(ob.data); bm.free()
    recalc(ob); finish(ob, True, 40)
    if mat: ob.data.materials.clear(); ob.data.materials.append(mat)
    return ob


def _replace(name, ob):
    """Give the new mesh to the existing object, so parents, drivers and names stay as they are."""
    old = OB[name]; me = ob.data; M = ob.matrix_world.copy(); old.data = me; me.name = name; old.matrix_world = M; bpy.data.objects.remove(ob)
    return old


CH, RF_, BZ, DK, RING = NEW["Lamp_Chrome"], NEW["Lamp_Reflector"], NEW["Plastic_Black_Gloss"], NEW["Lamp_Dark"], NEW["Alu_Satin"]
from scipy.interpolate import PchipInterpolator
SHIFT = PchipInterpolator((.56, .60, .655, .752, .84, .92), (0, 0, .010, .026, .010, 0))
LCOL = bpy.data.collections["Lights"]
for s, L in ((1, "L"), (-1, "R")):
    parts = [OB[n + L] for n in ("FrontFender_",)] + [OB["HeadlightGlass_%s%s" % (L, j)] for j in "12"]
    t = _tree(parts)
    # crest line of the fender, smoothed along the car
    ys = np.linspace(-.90, -.12, 56); cr = []
    for y in ys:
        z = [t.ray_cast((s * x, y, 2), (0, 0, -1))[0] for x in np.linspace(.70, .79, 10)]; cr.append(max([q.z for q in z if q] or [np.nan]))
    cr = np.array(cr); ok = np.isfinite(cr) & (ys > -.80); C4 = np.polyfit(ys[ok], cr[ok], 4)
    beams = {j: OB["Beam_%s%s" % (L, j)].matrix_world.copy() for j in "12"}
    top_at = lambda P: np.array([(h.z if h else -9) for h in (t.ray_cast((q[0], q[1], 2), (0, 0, -1))[0] for q in P)])

    def warp(P, skin_only=True):
        """Photo cm11: lamp centres at x .664 and .779, both on one nearly flat face with a steep wall down to the hood seam."""
        P = np.array(P, float); top = top_at(P); near = _smooth(P[:, 2], top - .10, top - .02) if skin_only else np.ones(len(P))
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        A = _smooth(y, -.88, -.70) * (1 - _smooth(y, -.40, -.14))
        x1 = x + A * near * SHIFT(np.clip(x, .56, .92))
        B = _smooth(x1, .600, .632) * (1 - _smooth(x1, .825, .885))
        want = np.polyval(C4, np.clip(y, -.86, -.14)) - .9 * (x1 - .745) ** 2; d = np.where(top > -1, want - top, -1.)
        P[:, 0] = s * x1; P[:, 2] = z + A * B * near * .5 * (d + np.sqrt(d * d + .004 ** 2)); return P

    # outline of the openings exactly as stage 2 cut them, carried along by the same deformation
    ray = lambda x, y: t.ray_cast((s * x, y, 2), (0, 0, -1))
    nm = sum((ray(*q)[1] for q in ((.76, -.44), (.66, -.50), (.75, -.60), (.66, -.62), (.70, -.54))), Vector()).normalized()
    a_ = np.linspace(0, 2 * math.pi, 128, endpoint=False); outline, FR = {}, {}
    for j, (cx, cy) in enumerate(((.752, -.517), (.655, -.566)), 1):
        tt = Vector((s * .15, 1, 0)); tt = (tt - nm * nm.dot(tt)).normalized(); FR[str(j)] = (ray(cx, cy)[0], tt, nm.cross(tt))
    for j, (c_, tt, bb) in FR.items():
        q = []
        for e in a_:
            u = math.cos(e); w = math.copysign(abs(math.sin(e)) ** 1.25, math.sin(e)) * (1 - .10 * u); o_ = c_ + tt * (.128 * u) + bb * (.0365 * w)
            h = t.ray_cast(o_ + nm * .1, -nm)[0]; q.append(tuple(h or o_))
        q = np.array(q); d = (q - np.array(c_)) @ np.array(nm); d0 = d.copy()       # rays that slipped through the panel gap are pulled back
        for _ in range(4): d = np.where(np.abs(d - (m_ := np.median([np.roll(d, i) for i in range(-7, 8)], axis=0))) > .0008, m_, d)
        for _ in range(4): d = (np.roll(d, 1) + 2 * d + np.roll(d, -1)) / 4
        q = warp(q + np.outer(d - d0, np.array(nm)))
        outline[j] = q
    for o in parts + [OB["FrontArchFlare_" + L], OB["Fasteners_Clam_" + L]]:       # what is bolted to the fender moves with it
        P = warp(world(o)); M = np.array(o.matrix_world.inverted()); o.data.vertices.foreach_set("co", (P @ M[:3, :3].T + M[:3, 3]).astype(np.float32).ravel()); o.data.update()
        if o.name.startswith(("FrontFender", "FrontArch")): weighted_normals(o)
    skin_t = _tree(parts); fend = _tree(parts[:1])
    for j in "12":
        g = OB["HeadlightGlass_%s%s" % (L, j)]; P = world(g); c0 = Vector((P.max(0) + P.min(0)) / 2)
        c0 = skin_t.ray_cast(Vector((c0.x, c0.y, 2)), Vector((0, 0, -1)))[0]
        n = Vector((0, 0, 0))
        for f in g.data.polygons:
            q = g.matrix_world.to_3x3() @ f.normal
            if q.z > .3: n += q * f.area
        n.normalize(); a = Vector((s * .15, 1, 0)); a = (a - n * n.dot(a)).normalized(); b = n.cross(a)
        Q = outline[j] - np.array(c0); u, v = Q @ np.array(a), Q @ np.array(b); c0 = c0 + a * float((u.max() + u.min()) / 2) + b * float((v.max() + v.min()) / 2)
        Q = outline[j] - np.array(c0); PT = np.stack([Q @ np.array(a), Q @ np.array(b)], 1); hu, hv = np.abs(PT).max(0)
        T = np.roll(PT, -1, 0) - np.roll(PT, 1, 0); N2 = np.stack([T[:, 1], -T[:, 0]], 1); N2 /= np.maximum(np.hypot(*N2.T), 1e-9)[:, None]
        if (N2 * PT).sum() < 0: N2 = -N2
        # visible shape: slimmer than the cut-out and with sharper tips, the bezel bridges the difference
        PO, NO = PT, N2; s_ = np.sqrt(np.clip(1 - (PT[:, 0] / hu) ** 2, 0, 1)); PT = np.stack([PT[:, 0] * .985, PT[:, 1] * .93 * np.clip(s_, .12, 1) ** .42], 1)
        T = np.roll(PT, -1, 0) - np.roll(PT, 1, 0); N2 = np.stack([T[:, 1], -T[:, 0]], 1); N2 /= np.maximum(np.hypot(*N2.T), 1e-9)[:, None]; N2 *= np.sign((N2 * PT).sum()); hv = np.abs(PT[:, 1]).max()
        st = np.linspace(-1, 1, 61); up, lo = PT[:, 1] >= 0, PT[:, 1] <= 0
        half = lambda m, sg: np.interp(st, *(lambda q: (q[:, 0] / hu, q[:, 1] * sg))(PT[m][np.argsort(PT[m][:, 0])]))
        wp, wm = half(up, 1), half(lo, -1)
        rim = lambda g_: PT + N2 * g_                                    # outline grown by g_ along its own normal
        gv = world(g); e_ = max(min(np.linalg.norm(outline[j] - q, axis=1)) for q in gv[np.argsort(-np.abs((gv - np.array(c0)) @ np.array(a)))[:40]])
        print("   outline against the real opening at the tips: %.1f mm" % (e_ * 1000))

        def on(p, h, tree=skin_t):                                      # point of the lamp plane put on the body, h above it
            o_ = c0 + a * float(p[0]) + b * float(p[1]); q = tree.ray_cast(o_ + n * .08, -n, .16); return (q[0] if q[0] else o_) + n * h
        def ring(g_, h, pts=None):                                      # closed ring on the body with an even height along it
            pts = rim(g_) if pts is None else pts; d = np.array([(on(q, 0) - c0) @ n for q in pts])
            for _ in range(3): d = np.where(np.abs(d - (m_ := np.median([np.roll(d, i) for i in range(-6, 7)], axis=0))) > .0006, m_, d)
            for _ in range(6): d = (np.roll(d, 1) + 2 * d + np.roll(d, -1)) / 4
            return [tuple(c0 + a * float(q[0]) + b * float(q[1]) + n * float(e + h)) for q, e in zip(pts, d)]

        # raised bezel around the opening
        outer = PO + NO * .0058; q_ = np.convolve(np.r_[outer[-4:, 0], outer[:, 0], outer[:4, 0]], np.ones(9) / 9, "valid"), np.convolve(np.r_[outer[-4:, 1], outer[:, 1], outer[:4, 1]], np.ones(9) / 9, "valid"); outer = np.stack(q_, 1)
        sec = [(0, .0002, -.0050), (0, .0002, .0014), (0, .0012, .0030), (0, .0026, .0034), (.5, .0014, .0026), (.92, 0, .0009), (1, 0, -.0012), (.6, 0, -.0030)]
        rg = [ring(0, h, rim(g_) * (1 - k) + outer * k) for k, g_, h in sec]
        bz = _tidy(ZG.skin("HeadlightBezel_%s%s" % (L, j), rg + [rg[0]], LCOL, BZ, cap=False)); weld(bz); _tidy(bz, BZ)
        P0_ = OB["FrontFender_" + L]; bz.parent = P0_; bz.matrix_parent_inverse = P0_.matrix_world.inverted()
        # polished bowl under the cover
        base = [Vector(q) for q in ring(-.0004, 0)]; c1 = sum(base, Vector()) / len(base); rows = []
        for dn, k in ((-.0008, 1.0), (-.010, .975), (-.024, .92), (-.040, .80), (-.052, .56), (-.057, .0)): rows.append([tuple(c1 + (p - c1) * k + n * dn) for p in base])
        rows += [[tuple(Vector(q) - n * .002 + (Vector(q) - c1) * .01) for q in r] for r in rows[::-1]] + [rows[0]]
        bk = ZG.skin("_bk", rows, LCOL, RF_, cap=False); weld(bk); _replace("HeadlightBucket_%s%s" % (L, j), _tidy(bk, RF_))
        # cover: clean, slightly domed polycarbonate instead of the flat cut-out
        r0 = [Vector(q) for q in ring(-.0012, .0006)]; cc = sum(r0, Vector()) / len(r0); rows = []
        for off in (0, -.0018):
            rw = [[tuple(cc + (q - cc) * k + n * (.0055 * (1 - k * k) + off)) for q in r0] for k in (1, .985, .96, .9, .8, .68, .54, .38, .2, 0)]; rows += rw if off == 0 else rw[::-1]
        cv = ZG.skin("_cv", rows + [rows[0]], LCOL, NEW["Lamp_Cover"], cap=False); weld(cv); _replace("HeadlightGlass_%s%s" % (L, j), _tidy(cv, NEW["Lamp_Cover"]))
        # projector: large, sunk to the edge of the bowl, looking forward
        aim = (n * .80 + Vector((0, -1, 0)) * .42).normalized(); pc = c1 - a * .006 - n * .0275; k = min(1.13, (hv - .0055) / .0232)
        pr = [(0, -.018), (.0190, -.018), (.0220, -.006), (.0232, .0055), (.0222, .0078), (.0206, .0078), (.0194, .0050), (.0188, .000), (0, .000)]
        o = ZG.revolve("_pr", [(r * k, h * k) for r, h in pr], LCOL, RING, 64, closed=False); o.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); o.data.materials.append(DK)
        for f in o.data.polygons:
            if math.hypot(f.center.x, f.center.y) < .0192 * k and f.center.z > -.001: f.material_index = 1
        fr = ZG.frame_on(pc, aim, (0, 0, 1)); o.matrix_world = fr; bpy.context.view_layer.update(); lens = OB["Headlight_%s%s" % (L, j)]
        _replace("HeadlightProjector_%s%s" % (L, j), o); bpy.context.view_layer.update()
        ln = [(0, .0125), (.0052, .0121), (.0105, .0105), (.0148, .0076), (.0178, .0036), (.0186, .001), (0, .001)]; lm = lens.data.materials[0]
        o = ZG.revolve("_ln", [(r * k, h * k) for r, h in ln], LCOL, lm, 64, closed=False); o.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); o.matrix_world = fr; bpy.context.view_layer.update()
        _replace("Headlight_%s%s" % (L, j), o); bpy.context.view_layer.update()
        # chrome fairing behind the projector, running out into the upper tip
        rg = []
        for q in np.linspace(.185, .955, 22):
            w = float(min(np.interp(q, st, wp), np.interp(q, st, wm))) * .90 - .0008; w = max(w, .0010); w = min(w, .0262 * k); h = min(.020, w * .85)
            m_ = on((q * hu, 0), 0) - n * (.0048 + h * .5 + .010 * (1 - _smooth(np.array(q), .185, .36))); rg.append([tuple(m_ + b * (w * math.cos(e)) + n * (h * .5 * math.sin(e) * (1 if math.sin(e) > 0 else 1.6))) for e in np.linspace(0, 2 * math.pi, 28, endpoint=False)])
        fa = _tidy(ZG.skin("HeadlightFairing_%s%s" % (L, j), rg, LCOL, CH), CH); fa.parent = P0_; fa.matrix_parent_inverse = P0_.matrix_world.inverted()
        # light beam leaves from just outside the cover
        h = _tree([g]).ray_cast(pc, Vector((0, -1, 0))); M = beams[j]; M.translation = Vector((pc.x, (h[0].y if h[0] else pc.y - .05) - .012, pc.z)); OB["Beam_%s%s" % (L, j)].matrix_world = M
        print("lamp %s%s: half length %.0f mm, half width %.0f mm, normal %s, projector k %.2f" % (L, j, hu * 1000, hv * 1000, tuple(round(q, 2) for q in n), k))
bpy.context.view_layer.update()

from carbon_uv import carbon_uv  # noqa: E402
for L in "LR":                                       # the weave is laid out again on the changed skin, with the split angle that stretches it least
    o = OB["FrontFender_" + L]; put(o.data, "P0", "POINT", "FLOAT_VECTOR", "vector", world(o)); best = None
    for ang in (42, 36, 30, 25, 20):
        st_, _ = carbon_uv(o, angle=ang); big = [q for q in st_ if q[0] > .004]; sc = sum(float(q[0]) * (max(1 / float(q[2]), float(q[3])) - 1) for q in big) + .2 * max(max(1 / float(q[2]), float(q[3])) for q in big); print('   ', L, ang, round(sc, 3))
        if best is None or sc < best[0] - .004:
            uv = np.empty(len(o.data.loops) * 2, np.float32); o.data.uv_layers["CarbonUV"].data.foreach_get("uv", uv); best = (sc, ang, uv, [(round(float(q[0]), 3), round(float(q[2]), 2), round(float(q[3]), 2)) for q in big])
    o.data.uv_layers["CarbonUV"].data.foreach_set("uv", best[2]); print("fender", L, "UV: split angle", best[1], "stretch", best[3])
