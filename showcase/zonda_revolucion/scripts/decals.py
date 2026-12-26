"""Lettering of the black car: PAGANI ovals, tyre marking, Zonda Revolucion script, badge. All are thin real meshes laid on the surface.
Letter shapes were drawn from photos, as no font of this kind is available."""
import math
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
import zlib_geo as ZG

PAG = dict(P=(1.35, [[(0, 0), (0, 1), (1.15, 1), (1.35, .85), (1.35, .55), (1.15, .40), (0, .40)]]),
           A=(1.45, [[(0, 0), (.50, .93), (.62, 1), (.83, 1), (.95, .93), (1.45, 0)], [(.17, .30), (1.28, .30)]]),
           G=(1.40, [[(1.40, .78), (1.40, .85), (1.22, 1), (.18, 1), (0, .85), (0, .15), (.18, 0), (1.22, 0), (1.40, .15), (1.40, .48), (.75, .48)]]),
           N=(1.30, [[(0, 0), (0, 1), (.12, 1), (1.18, 0), (1.30, 0), (1.30, 1)]]), I=(0., [[(0, 0), (0, 1)]]))
# script: x-height 1, baseline 0; the last flag asks for a smooth curve through the points
SCRIPT = [([(-.55, 2.05), (.10, 2.55), (.75, 2.62), (1.95, 2.58), (1.55, 2.05), (.55, .55), (-.60, -.95), (.05, -.30), (.75, 0), (1.6, .02)], 0),
          ([(-.35, 1.55), (.15, 1.85), (.95, 1.90)], 1),
          ([(2.20, 1.0), (1.72, .80), (1.55, .42), (1.75, .08), (2.10, .05), (2.45, .35), (2.52, .75), (2.20, 1.0)], 1), ([(2.10, .03), (2.75, .02)], 0),
          ([(2.75, .02), (2.98, 1.0)], 0), ([(2.90, .60), (3.22, .95), (3.62, .98), (3.72, .72), (3.55, .02)], 1), ([(3.55, .02), (4.4, .02)], 0),
          ([(5.05, .95), (4.62, .85), (4.38, .45), (4.50, .08), (4.82, .08), (5.10, .55)], 1), ([(5.50, 2.45), (5.22, 1.05), (5.02, .02), (5.55, .02)], 0),
          ([(6.30, .95), (5.85, .88), (5.55, .48), (5.66, .08), (5.98, .08), (6.28, .55)], 1), ([(6.38, 1.0), (6.18, .02), (7.0, .02)], 0)]
RSTEM = [([(7.05, -.85), (7.95, 2.75)], 0), ([(7.25, 2.35), (7.85, 2.88), (8.75, 2.92), (9.05, 2.45), (8.72, 1.80), (7.85, 1.30)], 1), ([(7.95, 1.35), (8.45, .40), (9.15, -.55)], 1)]
TAIL = [([(8.75, .95), (9.32, 1.10), (9.38, 1.36), (9.10, 1.42), (8.88, 1.10), (8.95, .85), (9.35, .92)], 1), ([(9.55, 1.42), (9.72, .92), (10.12, 1.45)], 0),
        ([(10.55, 1.44), (10.25, 1.20), (10.32, .92), (10.62, .98), (10.75, 1.28), (10.55, 1.44)], 1), ([(11.12, 2.15), (10.88, .95)], 0),
        ([(11.30, 1.42), (11.20, 1.02), (11.42, .92), (11.68, 1.18)], 1), ([(11.75, 1.44), (11.62, .94)], 0), ([(12.38, 1.32), (12.12, 1.44), (11.90, 1.15), (12.05, .92), (12.32, 1.0)], 1),
        ([(12.62, 1.40), (12.52, .94)], 0), ([(12.72, 1.72), (12.78, 1.86)], 0), ([(13.18, 1.44), (12.88, 1.20), (12.95, .92), (13.25, .98), (13.38, 1.28), (13.18, 1.44)], 1), ([(13.12, 1.72), (13.35, 2.0)], 0),
        ([(13.65, 1.42), (13.55, .94)], 0), ([(13.62, 1.20), (13.90, 1.44), (14.08, 1.30), (13.98, .94)], 1), ([(8.75, .48), (10.5, .62), (14.7, .66)], 1)]


def smooth(p, n=7):
    p = np.array(p, float); q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); o = []
    if np.allclose(p[0], p[-1]): q[0], q[-1] = p[-2], p[1]
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        for t in np.linspace(0, 1, n, endpoint=False): o.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(o + [p[-1]])


def resample(p, ds):
    o = [p[0]]
    for a, b in zip(p[:-1], p[1:]):
        n = max(1, int(math.ceil(np.hypot(*(b - a)) / ds))); o += [a + (b - a) * k / n for k in range(1, n + 1)]
    return np.array(o)


def ribbon(paths, w, th, ds):
    """Flat strokes with mitred corners -> closed shells (verts, faces) in local x, y, z."""
    V, F = [], []
    for p in paths:
        p = np.array(p, float); p = p[np.r_[True, np.hypot(*np.diff(p, axis=0).T) > 1e-7]]; loop = np.allclose(p[0], p[-1]); p = resample(p, ds)
        if loop: p = p[:-1]
        n = len(p); d = (np.roll(p, -1, 0) - p) if loop else np.vstack([np.diff(p, axis=0), p[-1] - p[-2]]); d /= np.hypot(*d.T)[:, None]
        e = np.roll(d, 1, 0) if loop else np.vstack([d[:1], d[:-1]])
        N0, N1 = np.stack([-e[:, 1], e[:, 0]], 1), np.stack([-d[:, 1], d[:, 0]], 1); m = N0 + N1; m /= np.maximum(np.hypot(*m.T), 1e-6)[:, None]
        m *= np.minimum(1 / np.maximum((m * N1).sum(1), .3), 1.9)[:, None] * w / 2
        b = len(V); V += [(*q, z) for z in (0, th) for q in np.vstack([p - m, p + m])]
        A, B, C, D = b, b + n, b + 2 * n, b + 3 * n                # low right, low left, high right, high left
        for i in range(n if loop else n - 1):
            j = (i + 1) % n
            F += [(C + i, C + j, D + j, D + i), (A + j, A + i, B + i, B + j), (A + i, A + j, C + j, C + i), (B + j, B + i, D + i, D + j)]
        if not loop: F += [(A, C, D, B), (A + n - 1, B + n - 1, D + n - 1, C + n - 1)]
    return np.array(V), F


def lay(name, V, F, fn, coll, mat, parent):
    """fn maps local (x, y, z above surface) to world. Pieces that miss the surface are an error, not silently dropped."""
    W = [fn(*v) for v in V]; assert all(w is not None for w in W), name
    me = bpy.data.meshes.new(name); me.from_pydata(W, [], F); me.materials.append(mat); me.validate(); ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    P = OB[parent]; ob.parent = P; ob.matrix_parent_inverse = P.matrix_world.inverted(); return ob


def bvh_of(*names):
    V, F, n = [], [], 0
    for k in names:
        p = world(OB[k]); V += p.tolist(); F += [tuple(j + n for j in f.vertices) for f in OB[k].data.polygons]; n += len(p)
    return BVHTree.FromPolygons(V, F)


def drop(tree, O, X, Y, D, reach=.2, sink=.0001):
    """Project along D onto the surface; z becomes height along the surface normal."""
    O, X, Y, D = (Vector(q) for q in (O, X, Y, D)); D.normalize()

    def fn(x, y, z):
        h = tree.ray_cast(O + X * x + Y * y - D * reach, D, 2 * reach)
        if h[0] is None: return None
        n = h[1] if h[1].dot(D) < 0 else -h[1]
        return h[0] + n * (z - sink)
    return fn


def plane(M, z0): return lambda x, y, z: M @ Vector((x, y, z0 + z - .00003))


def word(txt, h, gap, table=PAG):
    out, x = [], 0.
    for c in txt:
        w, st = table[c]; out += [[(x + a, b) for a, b in s] for s in st]; x += w + gap
    x -= gap
    return [[((a - x / 2) * h, (b - .5) * h) for a, b in s] for s in out], x * h


def oval(L, H, n=72):
    """Pointed oval of the logo: two arcs meeting at sharp ends."""
    R = (L * L / 4 + H * H / 4) / H; t = math.asin(L / 2 / R); a = [(R * math.sin(q), R * math.cos(q) - R + H / 2) for q in np.linspace(-t, t, n // 2 + 1)]
    return a + [(x, -y) for x, y in a[::-1]][1:]


def pagani(name, L, H, h, w, fn, coll, mat, parent, gap=.55, th=.0003, ds=.006):
    st, tw = word("PAGANI", h, gap); assert tw < L * .78, (name, tw, L)
    V, F = ribbon(st + [oval(L, H)], w, th, ds); return lay(name, V, F, fn, coll, mat, parent)


def script(paths, s, x0, y0): return [np.array(smooth(p) if c else p, float) * s + (x0, y0) for p, c in paths]


COL = {n: bpy.data.collections[n] for n in ("Body", "Glass", "Aero", "Wheels", "Interior", "Mechanics")}
LW, STEEL, DARKP, REDP = NEW["Lettering_White"], NEW["Steel_Polished"], NEW["Plastic_Black"], NEW["Paint_Red_Gloss"]
# --- windshield and wing
t = bvh_of("Windshield"); pagani("Lettering_Windshield", .720, .070, .031, .0040, drop(t, (0, .765, 1.05), (1, 0, 0), (0, .90, 0), (0, .35, -1)), COL["Glass"], LW, "Windshield", 1.40)
t = bvh_of("RearWing_Main"); pagani("Lettering_Wing", .930, .080, .041, .0050, drop(t, (0, 3.435, 1.0), (1, 0, 0), (0, 1, 0), (0, 0, -1)), COL["Aero"], LW, "RearWing_Main", 1.45)
# --- caps
for s, L in ((1, "L"), (-1, "R")):
    o = OB["FuelFillerCap_" + L]; pagani("Lettering_Fuel_" + L, .046, .0085, .0037, .00042, plane(o.matrix_world, max(v.co.z for v in o.data.vertices)), COL["Body"], STEEL, o.name, .5, .00012, .002)
    o = OB["MirrorCap_" + L]; pagani("Lettering_Mirror_" + L, .044, .0082, .0036, .00042, plane(o.matrix_world, .0045), COL["Body"], DARKP, o.name, .5, .00012, .002)
# --- nose badge
o = OB["Badge"]; M = o.matrix_world; t = bvh_of("Badge"); up = M.to_3x3() @ Vector((0, 0, 1)); ax, ay = M.to_3x3() @ Vector((1, 0, 0)), M.to_3x3() @ Vector((0, 1, 0))
fb = drop(t, M.translation + up * .01, ax, ay, -up, .02, .00005)
st, tw = word("PAGANI", .0088, .32); V, F = ribbon(st, .0014, .0007, .002); lay("Badge_Letters", V, F, fb, COL["Body"], NEW["Steel_Polished"], "Badge")
for i, (m_, pts) in enumerate((("Button_Blue", [(-.012, .0100), (.004, .0172)]), ("Paint_White_Gloss", [(-.004, .0088), (.0135, .0163)]))):
    V, F = ribbon([pts], .0036, .0004, .002); lay("Badge_Flag%d" % (i + 1), V, F, fb, COL["Body"], NEW[m_], "Badge")
# --- tacho cover and plug covers: Zonda Revolucion
def zonda(tag, fn, s, x0, y0, coll, parent, body, w, th, ds):
    for n, st, k, mt, z in (("Zonda", SCRIPT, 1., body, 0.), ("R_Edge", RSTEM, 2.9, body, 0.), ("R", RSTEM, 1.8, REDP, .5), ("evolucion", TAIL, .85, body, 0.)):
        V, F = ribbon(script(st, s, x0, y0), w * k, th * (1.6 if n == "R" else 1.), ds); lay("Script_%s_%s" % (tag, n), V, F, fn, coll, mt, parent)
o = OB["Tacho_Cover"]; zonda("Tacho", plane(o.matrix_world, max(v.co.z for v in o.data.vertices)), .0040, -.0105, -.0035, COL["Interior"], "Tacho_Cover", DARKP, .00042, .00010, .0012)
for s, L in ((1, "L"), (-1, "R")):                    # raised script on the plain half of the plug covers, read from outside the car
    t = bvh_of("Engine_PlugCover_" + L); p = world(OB["Engine_PlugCover_" + L]); c = (p.max(0) + p.min(0)) / 2; h = t.ray_cast(Vector((c[0], 2.18, 1.)), Vector((0, 0, -1))); n = h[1]; X_ = Vector((0, s, 0)); Y_ = n.cross(X_).normalized()
    zonda("Plug_" + L, drop(t, h[0] + n * .03, X_, Y_, -n, .06), .0105, -.079, -.010, COL["Mechanics"], "Engine_PlugCover_" + L, STEEL, .0017, .0012, .003)
# --- tyres
def tyre(txt, fnt, h, ang, tn, i):
    f = bpy.data.fonts.load(fnt, check_existing=True); cu = bpy.data.curves.new("_t", "FONT"); cu.body, cu.font, cu.size, cu.extrude, cu.resolution_u = txt, f, 1., .5, 4; cu.align_x = "CENTER"
    q = bpy.data.objects.new("_t", cu); bpy.context.scene.collection.objects.link(q); dg = bpy.context.evaluated_depsgraph_get(); dg.update(); me = bpy.data.meshes.new_from_object(q.evaluated_get(dg))
    bpy.data.objects.remove(q); bpy.data.curves.remove(cu)
    bm = bmesh.new(); bm.from_mesh(me); bpy.data.meshes.remove(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    y0, y1 = min(v.co.y for v in bm.verts), max(v.co.y for v in bm.verts); x0, x1 = min(v.co.x for v in bm.verts), max(v.co.x for v in bm.verts)
    for a, lo, hi in ((0, x0, x1), (1, y0, y1)):                          # slice so the letters can follow the round sidewall
        for c in np.arange(lo + .12, hi, .12):
            k = [0, 0, 0]; k[a] = c; nn = [0, 0, 0]; nn[a] = 1; bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=k, plane_no=nn, dist=1e-6)
    bm.verts.ensure_lookup_table(); bm.verts.index_update()
    k = h / (y1 - y0); V = [((v.co.x - (x0 + x1) / 2) * k * 1.12, (v.co.y - y0) * k, (v.co.z + .5) * .0005) for v in bm.verts]; F = [tuple(v.index for v in f.verts) for f in bm.faces]; bm.free()
    T = OB["Tyre_" + tn]; c = T.matrix_world.translation; s = 1 if tn[1] == "L" else -1; r0 = R_IN[tn]; tr = TREE[tn]

    def fn(x, y, z):
        r = r0 + y; q = math.radians(ang) + s * x / (r0 + h / 2)                                 # angle from straight up, towards the rear; reads from outside
        P = Vector((c.x + s * .3, c.y + r * math.sin(q), c.z + r * math.cos(q))); hh = tr.ray_cast(P, Vector((-s, 0, 0)))
        return None if hh[0] is None else hh[0] + Vector((s, 0, 0)) * (z - .00012)
    lay("Tyre_Marking_%s_%d" % (tn, i), V, F, fn, COL["Wheels"], LW, "Tyre_" + tn)


FNT = "/usr/share/fonts/opentype/inter/InterDisplay-BlackItalic.otf"
TREE = {q: bvh_of("Tyre_" + q) for q in ("FL", "FR", "RL", "RR")}; R_IN = {}
for q in TREE:
    s = 1 if q[1] == "L" else -1; c = OB["Tyre_" + q].matrix_world.translation; p = world(OB["Tyre_" + q]); r = np.hypot(p[:, 1] - c.y, p[:, 2] - c.z); side = (p[:, 0] - c.x) * s
    prof = [(a, side[np.abs(r - a) < .004].max()) for a in np.arange(.262, r.max() - .004, .002) if (np.abs(r - a) < .004).any()]; best = max(b for _, b in prof)
    flat = [a for a, b in prof if b > best - .0075]; R_IN[q] = (min(flat) + max(flat)) / 2 - .0105
    print("tyre", q, "flat sidewall r %.3f..%.3f" % (min(flat), max(flat)))
    for i, (tx, h, a) in enumerate((("P ZERO", .021, 25), ("P ZERO", .021, 205), ("PIRELLI", .017, -52), ("PIRELLI", .017, 128))): tyre(tx, FNT, h, a * s if False else a, q, i + 1)
