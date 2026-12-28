"""Geometry helpers for the Zonda Revolucion build (Blender bpy + numpy + scipy).

Axes: metres, Z up, ground z=0, car faces -Y, front axle at y=0, rear axle at y=2.785.
Car's left side is +X.
"""
import math
import bpy
import bmesh
import numpy as np
from scipy.interpolate import Akima1DInterpolator, PchipInterpolator
from scipy.ndimage import gaussian_filter1d

MATS = {}


def material(name, color, rough=0.45, metal=0.0, trans=0.0, coat=0.0, emit=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Transmission Weight"].default_value = trans
    b.inputs["Coat Weight"].default_value = coat
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = (*color, 1)
    MATS[name] = m
    return m


def collection(name, parent=None):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(c)
    return c


def new_obj(name, verts, faces, coll, mat=None, smooth=True, angle=35):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in verts], [], faces)
    me.validate()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if mat:
        me.materials.append(mat)
    finish(ob, smooth, angle)
    return ob


def finish(ob, smooth=True, angle=35):
    me = ob.data
    if smooth:
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(angle))
    else:
        me.shade_flat()


def recalc(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


# ---------------------------------------------------------------- surfaces
def _interp(t, P, tt, kind):
    f = PchipInterpolator(t, P, axis=0) if kind == "pchip" else Akima1DInterpolator(t, P, axis=0, method="makima")
    return f(tt)


def feature_surface(stations, seg_u=0.02, seg_v=6, smooth_u=1.6, smooth_v=0.0):
    """Skin a surface through a cage of feature points.

    stations: S x K x 3 cage for the x>=0 half, line 0 lying on the centre plane.
    Returns (grid [U, 2V-1, 3] over both halves, u index of every station,
    v index of every line counted from the centre).
    """
    P = np.array(stations, float)
    S, K, _ = P.shape
    d = np.linalg.norm(np.diff(P, axis=0), axis=2).mean(axis=1)
    t = np.concatenate([[0], np.cumsum(d)])
    tt, ui = [], [0]
    for i in range(S - 1):
        n = max(3, int(round(d[i] / seg_u)))
        tt += list(np.linspace(t[i], t[i + 1], n, endpoint=False))
        ui.append(len(tt))
    tt.append(t[-1])
    Q = _interp(t, P, np.array(tt), "makima")                 # U x K x 3
    if smooth_u:
        R = gaussian_filter1d(Q, smooth_u, axis=0, mode="nearest")
        w = np.minimum(np.arange(len(tt)), np.arange(len(tt))[::-1]) / (3 * smooth_u)
        w = np.clip(w, 0, 1)[:, None, None]
        Q = Q * (1 - w) + R * w
    # mirror so the section is tangent-continuous across the centre plane
    M = Q[:, 1:][:, ::-1] * np.array([-1, 1, 1])
    F = np.concatenate([M, Q], axis=1)                        # U x (2K-1) x 3
    out = []
    for row in F:
        s = np.linalg.norm(np.diff(row, axis=0), axis=1)
        s = np.concatenate([[0], np.cumsum(np.maximum(s, 1e-4) ** 0.6)])
        ss = []
        for i in range(len(s) - 1):
            ss += list(np.linspace(s[i], s[i + 1], seg_v, endpoint=False))
        ss.append(s[-1])
        out.append(_interp(s, row, np.array(ss), "makima"))
    G = np.array(out)
    if smooth_v:
        G = gaussian_filter1d(G, smooth_v, axis=1, mode="nearest")
    return G, ui, [i * seg_v for i in range(K)]


def grid_mesh(name, G, coll, mat, thickness=0.006, flip=False):
    """Turn a grid into a closed thick panel; G is the outer skin, thickness goes inwards."""
    U, V, _ = G.shape
    du = np.gradient(G, axis=0)
    dv = np.gradient(G, axis=1)
    N = np.cross(dv, du)
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
    if flip:
        N = -N
    inner = G - N * thickness
    vs = np.concatenate([G.reshape(-1, 3), inner.reshape(-1, 3)])
    o = U * V
    idx = lambda u, v: u * V + v
    fs = []
    for u in range(U - 1):
        for v in range(V - 1):
            a, b, c, d = idx(u, v), idx(u, v + 1), idx(u + 1, v + 1), idx(u + 1, v)
            fs.append((a, b, c, d))
            fs.append((a + o, d + o, c + o, b + o))
    rim = [idx(0, v) for v in range(V)] + [idx(u, V - 1) for u in range(1, U)] + \
          [idx(U - 1, v) for v in range(V - 2, -1, -1)] + [idx(u, 0) for u in range(U - 2, 0, -1)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        fs.append((a, a + o, b + o, b))
    ob = new_obj(name, vs, fs, coll, mat)
    recalc(ob)
    finish(ob)
    return ob


# ---------------------------------------------------------------- booleans
def boolean(ob, cutter, op, keep_cutter=False):
    before = len(ob.data.polygons)
    for solver in ("MANIFOLD", "EXACT"):
        m = ob.modifiers.new("b", "BOOLEAN")
        m.object, m.operation, m.solver = cutter, op, solver
        dg = bpy.context.evaluated_depsgraph_get()
        dg.update()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.remove(m)
        if len(me.polygons) or solver == "EXACT":
            break
    old = ob.data
    ob.data = me
    me.name = ob.name
    if old.users == 0:
        bpy.data.meshes.remove(old)
    if not keep_cutter:
        bpy.data.objects.remove(cutter)
    if before and not len(ob.data.polygons):
        print("WARNING empty boolean", ob.name, op)
    return ob


def duplicate(ob, name, coll=None):
    o = ob.copy()
    o.data = ob.data.copy()
    o.name = o.data.name = name
    (coll or ob.users_collection[0]).objects.link(o)
    return o


def join(obs, name):
    """Merge meshes into the first object without operators."""
    bm = bmesh.new()
    mats = []                                             # keep every material of the merged parts
    for o in obs:
        t = o.data.copy()
        t.transform(o.matrix_world)
        slot = []
        for m in o.data.materials:
            if m not in mats: mats.append(m)
            slot.append(mats.index(m))
        if slot and slot != [0]:
            t.materials.clear()
            for m in mats: t.materials.append(m)
            src = [f.material_index for f in o.data.polygons]
            t.polygons.foreach_set("material_index", [slot[min(i, len(slot) - 1)] for i in src])
        bm.from_mesh(t)
        bpy.data.meshes.remove(t)
    base = obs[0]
    bm.to_mesh(base.data)
    bm.free()
    if len(mats) > 1:
        idx = [f.material_index for f in base.data.polygons]
        base.data.materials.clear()
        for m in mats: base.data.materials.append(m)
        base.data.polygons.foreach_set("material_index", idx)
    for o in obs[1:]:
        bpy.data.objects.remove(o)
    base.name = base.data.name = name
    finish(base)
    return base


# ---------------------------------------------------------------- polygons
def offset_poly(poly, d):
    """Offset a simple polygon, d>0 grows it."""
    P = np.array(poly, float)
    area = 0.5 * np.sum(P[:, 0] * np.roll(P[:, 1], -1) - np.roll(P[:, 0], -1) * P[:, 1])
    if area < 0:
        P = P[::-1]
    e = np.roll(P, -1, 0) - P
    n = np.stack([e[:, 1], -e[:, 0]], 1)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    n0 = np.roll(n, 1, 0)
    k = 1 + np.sum(n * n0, 1, keepdims=True)
    return P + (n + n0) / np.maximum(k, 0.35) * d


def round_poly(poly, r=0.02, n=4):
    """Round polygon corners with quadratic curves."""
    P = np.array(poly, float)
    out = []
    for i in range(len(P)):
        a, b, c = P[i - 1], P[i], P[(i + 1) % len(P)]
        la, lc = np.linalg.norm(a - b), np.linalg.norm(c - b)
        ra = min(r, la * 0.45)
        rc = min(r, lc * 0.45)
        p, q = b + (a - b) / la * ra, b + (c - b) / lc * rc
        for t in np.linspace(0, 1, n):
            out.append((1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q)
    return np.array(out)


def prism(name, poly, lo, hi, axis, coll, mat=None, smooth=True, angle=30):
    """Extrude a 2D polygon. axis 'x': poly is (y,z); 'y': (x,z); 'z': (x,y)."""
    P = np.array(poly, float)
    n = len(P)
    mk = {"x": lambda p, h: (h, p[0], p[1]), "y": lambda p, h: (p[0], h, p[1]), "z": lambda p, h: (p[0], p[1], h)}[axis]
    vs = [mk(p, lo) for p in P] + [mk(p, hi) for p in P]
    fs = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    fs += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    ob = new_obj(name, vs, fs, coll, mat, False)
    recalc(ob)
    finish(ob, smooth, angle)
    return ob


def mirror_x(poly):
    return [(-p[0], p[1]) for p in poly][::-1]


def sym(poly):
    """Close a half outline (x>=0, first and last near x=0) into a symmetric polygon."""
    P = [tuple(p) for p in poly]
    return P + [(-x, y) for x, y in P[::-1] if x > 1e-6]


# ---------------------------------------------------------------- solids
def revolve(name, prof, coll, mat, seg=96, closed=True, angle=30):
    """Revolve a (radius, x) profile around the X axis."""
    n = len(prof)
    vs, fs = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        vs += [(x, r * math.cos(a), r * math.sin(a)) for r, x in prof]
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(n if closed else n - 1):
            l = (k + 1) % n
            fs.append((i * n + k, i * n + l, j * n + l, j * n + k))
    ob = new_obj(name, vs, fs, coll, mat)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    finish(ob, True, angle)
    return ob


def skin(name, rings, coll, mat, cap=True, closed=True, angle=35):
    """Loft closed rings of equal point count."""
    n = len(rings[0])
    vs = [p for r in rings for p in r]
    fs = []
    for i in range(len(rings) - 1):
        for k in range(n if closed else n - 1):
            l = (k + 1) % n
            fs.append((i * n + k, i * n + l, (i + 1) * n + l, (i + 1) * n + k))
    if cap:
        fs.append(tuple(range(n)))
        fs.append(tuple(range(len(vs) - n, len(vs))))
    ob = new_obj(name, vs, fs, coll, mat)
    recalc(ob)
    finish(ob, True, angle)
    return ob


def tube(name, path, r, coll, mat, seg=16, ry=None):
    """Round or oval tube along a polyline, r may be a list."""
    P = np.array(path, float)
    rs = np.broadcast_to(np.array(r, float), (len(P),))
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    up = np.array([0, 0, 1.0]) if abs(T[0][2]) < 0.9 else np.array([0, 1.0, 0])
    rings = []
    for p, t, rad in zip(P, T, rs):
        a = np.cross(t, up)
        a /= np.linalg.norm(a)
        b = np.cross(a, t)
        up = b
        k = (ry / rs[0]) if ry else 1
        rings.append([p + rad * (math.cos(w) * a + k * math.sin(w) * b) for w in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    return skin(name, rings, coll, mat)


def curve(points, n=24):
    P = np.array(points, float)
    t = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    if len(P) == 2:
        return P
    return Akima1DInterpolator(t, P, axis=0, method="makima")(np.linspace(0, t[-1], n))


def ellipsoid(name, c, r, coll, mat, seg=32):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=1)
    for v in bm.verts:
        v.co = (c[0] + v.co.x * r[0], c[1] + v.co.y * r[1], c[2] + v.co.z * r[2])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    me.materials.append(mat)
    finish(ob)
    return ob


def airfoil(chord, thick, camber, n=22):
    """Inverted section, returns (y, z) from leading edge y=0 to trailing edge y=chord."""
    x = 0.5 * (1 - np.cos(np.linspace(0, math.pi, n)))
    t = 5 * thick * (0.2969 * np.sqrt(x) - 0.126 * x - 0.3516 * x ** 2 + 0.2843 * x ** 3 - 0.1015 * x ** 4) + 0.002
    c = -4 * camber * x * (1 - x)
    up = np.stack([x, c + t], 1)
    lo = np.stack([x, c - t], 1)[::-1]
    return np.concatenate([up, lo[1:-1] if False else lo]) * chord


def set_origin(ob, p):
    """Move the pivot without moving the geometry."""
    from mathutils import Matrix, Vector
    d = Vector(p) - ob.location
    ob.data.transform(Matrix.Translation(-d))
    ob.location = Vector(p)


def mirror_obj(ob, name, coll=None):
    from mathutils import Matrix
    o = duplicate(ob, name, coll)
    o.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    o.data.flip_normals()
    o.location.x = -ob.location.x
    return o


# =============================================================== stage 2 additions
def _pieces(n, creases):
    c = [0] + sorted(k for k in creases if 0 < k < n - 1) + [n - 1]
    return list(zip(c[:-1], c[1:]))


def _smooth_pinned(Q, sigma):
    """Gaussian smoothing along axis 0 that keeps both ends in place."""
    n = len(Q)
    if n < 5 or not sigma:
        return Q
    a = np.linspace(0, 1, n).reshape((-1,) + (1,) * (Q.ndim - 1))
    base = Q[:1] * (1 - a) + Q[-1:] * a
    D = Q - base
    # odd reflection about both ends keeps D = 0 there and the slope continuous
    m = min(n - 1, int(4 * sigma) + 1)
    E = np.concatenate([-D[m:0:-1], D, -D[-2:-m - 2:-1]])
    return base + gaussian_filter1d(E, sigma, axis=0, mode="nearest")[m:m + n]


def crease_surface(stations, res_u=.012, res_v=.012, crease_u=(), crease_v=(), sig_u=.030, sig_v=.008, mirror=True, min_v=3):
    """feature_surface with sharp stations / lines and an even grid.

    Returns grid (U x V x 3), station indices, line indices (from the centre when mirrored).
    """
    P = np.array(stations, float)
    S, K, _ = P.shape
    d = np.linalg.norm(np.diff(P, axis=0), axis=2).mean(axis=1)
    rows, ui = [], [0]
    for a, b in _pieces(S, crease_u):
        t = np.concatenate([[0], np.cumsum(d[a:b])])
        tt = []
        for i in range(b - a):
            n = max(2, int(round(d[a + i] / res_u)))
            tt += list(np.linspace(t[i], t[i + 1], n, endpoint=False))
            ui.append(ui[-1] + n)
        tt.append(t[-1])
        Q = _interp(t, P[a:b + 1], np.array(tt), "makima") if b - a > 1 else \
            P[a] + (P[b] - P[a]) * (np.array(tt) / t[-1])[:, None, None]
        Q = _smooth_pinned(Q, sig_u / res_u)
        rows.append(Q if b == S - 1 else Q[:-1])
    Q = np.concatenate(rows)
    if mirror:
        F = np.concatenate([Q[:, 1:][:, ::-1] * np.array([-1, 1, 1]), Q], axis=1)
        c = K - 1
        cv = [c + k for k in crease_v] + [c - k for k in crease_v]
    else:
        F, c, cv = Q, 0, list(crease_v)
    L = F.shape[1]
    dv = np.linalg.norm(np.diff(F, axis=1), axis=2)
    nseg = np.maximum(min_v, np.round(np.percentile(dv, 80, axis=0) / res_v)).astype(int)
    off = np.concatenate([[0], np.cumsum(nseg)])
    G = np.zeros((len(F), off[-1] + 1, 3))
    for r, row in enumerate(F):
        for a, b in _pieces(L, cv):
            s = np.concatenate([[0], np.cumsum(np.maximum(np.linalg.norm(np.diff(row[a:b + 1], axis=0), axis=1), 1e-4) ** .6)])
            ss = np.concatenate([np.linspace(s[i], s[i + 1], nseg[a + i], endpoint=False) for i in range(b - a)] + [[s[-1]]])
            q = _interp(s, row[a:b + 1], ss, "makima") if b - a > 1 else row[a] + (row[b] - row[a]) * (ss / s[-1])[:, None]
            G[r, off[a]:off[b] + 1] = _smooth_pinned(q, sig_v / res_v)
    return G, ui, [int(off[c + k]) for k in range(L - c)]


def grid_normals(G):
    N = np.cross(np.gradient(G, axis=1), np.gradient(G, axis=0))
    return N / np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)


def offset_grid(G, d):
    return G + grid_normals(G) * d


def panel_finish(ob, bevel=.0012, angle=38, seg=2, merge=.0006):
    """Clean the boolean result, round every hard edge and shade it."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lim = math.radians(angle)
    if bevel:
        # collapse slivers left by the cutter along hard edges, they would fold in the bevel
        for _ in range(3):
            hard = {e for e in bm.edges if e.is_manifold and e.calc_face_angle(0) > lim}
            short = [e for e in hard if e.calc_length() < bevel * 1.6]
            if not short:
                break
            used, pick = set(), []
            for e in short:
                if e.verts[0] in used or e.verts[1] in used:
                    continue
                used.update(e.verts)
                pick.append(e)
            bmesh.ops.collapse(bm, edges=pick)
        hard = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0) > lim]
        bmesh.ops.bevel(bm, geom=hard, offset=bevel, offset_type="OFFSET", segments=seg, profile=.6,
                        affect="EDGES", clamp_overlap=False, miter_outer="ARC", miter_inner="SHARP")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.00012)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    heal(bm)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.shade_smooth()
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    ob.data.update()
    weighted_normals(ob)
    return ob


def heal(bm):
    """Close the last pin holes: drop folded slivers, weld, fill small loops."""
    for tol in (0, .0003, .0006, .0010, .0016):
        bad = [e for e in bm.edges if not e.is_manifold]
        if not bad:
            break
        for e in bad:
            if e.is_valid and len(e.link_faces) > 2:
                for f in sorted(e.link_faces, key=lambda f: f.calc_area())[:len(e.link_faces) - 2]:
                    bm.faces.remove(f)
        bmesh.ops.delete(bm, geom=[e for e in bm.edges if e.is_wire], context="EDGES")
        rim = {v for e in bm.edges if e.is_boundary for v in e.verts}
        if tol and rim:
            bmesh.ops.remove_doubles(bm, verts=list(rim), dist=tol)
            bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
        rim = [e for e in bm.edges if e.is_boundary]
        if rim:
            bmesh.ops.holes_fill(bm, edges=rim, sides=24)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    rim = [e for e in bm.edges if e.is_boundary and e.calc_length() < .004]
    if rim:
        bmesh.ops.collapse(bm, edges=rim)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    rim = {e for e in bm.edges if e.is_boundary}      # collinear slits that holes_fill refuses
    while rim:
        e = rim.pop()
        loop = [e.verts[0], e.verts[1]]
        while True:
            n = next((x for x in loop[-1].link_edges if x in rim), None)
            if n is None:
                break
            rim.discard(n)
            v = n.other_vert(loop[-1])
            if v is loop[0]:
                break
            loop.append(v)
        area = sum(((loop[i].co - loop[0].co).cross(loop[i + 1].co - loop[0].co) for i in range(1, len(loop) - 1)), loop[0].co * 0).length / 2
        if 3 <= len(loop) <= 12 and area < 2e-5 and bm.faces.get(loop) is None:
            bm.faces.new(loop)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def weld(ob, dist=1e-5, angle=45):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    seen, dup = {}, []                # walls where a closed loop meets itself: drop both copies
    for f in bm.faces:
        seen.setdefault(frozenset(f.verts), []).append(f)
    for v in seen.values():
        if len(v) > 1:
            dup += v
    bmesh.ops.delete(bm, geom=dup, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    finish(ob, True, angle)
    return ob


def slab(name, G, up, dz, coll):
    """Closed solid under a grid: top moved out by up, bottom dropped by dz."""
    U, V = G.shape[:2]
    T, D = G + np.array([0, 0, up]), G - np.array([0, 0, dz])
    vs = [tuple(p) for p in T.reshape(-1, 3)] + [tuple(p) for p in D.reshape(-1, 3)]
    n = U * V
    i = lambda u, v: u * V + v
    fs = []
    for u in range(U - 1):
        for v in range(V - 1):
            q = (i(u, v), i(u + 1, v), i(u + 1, v + 1), i(u, v + 1))
            fs += [q, tuple(n + k for k in q[::-1])]
    edge = [i(u, 0) for u in range(U)] + [i(U - 1, v) for v in range(1, V)] + [i(u, V - 1) for u in range(U - 2, -1, -1)] + [i(0, v) for v in range(V - 2, 0, -1)]
    for a, b in zip(edge, edge[1:] + edge[:1]):
        fs.append((a, b, n + b, n + a))
    ob = new_obj(name, vs, fs, coll, None)
    recalc(ob)
    return ob


def weighted_normals(ob):
    """Face-area weighted custom normals: big faces keep their shape, bevels blend between them."""
    m = ob.modifiers.new("wn", "WEIGHTED_NORMAL")
    m.keep_sharp = True
    m.weight = 50
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.remove(m)
    old = ob.data
    ob.data = me
    me.name = ob.name
    if not old.users:
        bpy.data.meshes.remove(old)


def bvh(ob):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons([ob.matrix_world @ v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])


def blade(name, inner, outer, t, coll, mat, n=28, tip=.25, m=7):
    """Curved aero blade between a root curve and an outer curve, lens-shaped in section."""
    A, B = curve(inner, n), curve(outer, n)
    top, bot = [], []
    for k in range(m):
        w = k / (m - 1)
        h = t * (1 - (1 - tip) * w)
        P = A + (B - A) * w
        top.append(P + [0, 0, h / 2])
        bot.append(P - [0, 0, h / 2])
    rings = [[tuple(top[k][i]) for k in range(m)] + [tuple(bot[k][i]) for k in range(m - 1, -1, -1)] for i in range(n)]
    return skin(name, rings, coll, mat)


def frame_on(c, n, up=(0, 1, 0)):
    """4x4 matrix with Z along n at c."""
    from mathutils import Matrix, Vector
    n = Vector(n).normalized()
    y = Vector(up) - n * n.dot(Vector(up))
    y.normalize()
    x = y.cross(n)
    return Matrix.Translation(Vector(c)) @ Matrix((x, y, n)).transposed().to_4x4()


def bolts(name, places, coll, mat, r=.006, h=.0025):
    """All screws of one panel as a single object: domed head with a hex socket."""
    vs, fs = [], []
    prof = [(1.0, 0), (1.0, .45), (.86, .85), (.55, 1.0)]
    k = 18
    for c, n in places:
        M = frame_on(c, n, (0, 1, 0) if abs(n[1]) < .9 else (0, 0, 1))
        b = len(vs)
        from mathutils import Vector
        for rr, hh in prof + [(.45, 1.0), (.45, .2)]:
            for i in range(k):
                a = 2 * math.pi * i / k
                q = 1 if rr > .5 else math.cos(math.pi / 6) / math.cos((a % (math.pi / 3)) - math.pi / 6)
                vs.append(tuple(M @ Vector((r * rr * q * math.cos(a), r * rr * q * math.sin(a), h * hh))))
        for j in range(len(prof) + 1):
            for i in range(k):
                fs.append((b + j * k + i, b + j * k + (i + 1) % k, b + (j + 1) * k + (i + 1) % k, b + (j + 1) * k + i))
        fs.append(tuple(b + (len(prof) + 1) * k + i for i in range(k)))
        fs.append(tuple(b + i for i in range(k - 1, -1, -1)))
    return new_obj(name, vs, fs, coll, mat, angle=40)


# =============================================================== stage 3 additions
def V3(p):
    return np.array(p, float)


def basis(o, u, v):
    """4x4 matrix: local x along u, local y close to v, local z = u x v, origin o."""
    from mathutils import Matrix, Vector
    u = Vector(u).normalized()
    w = u.cross(Vector(v)).normalized()
    y = w.cross(u)
    return Matrix.Translation(Vector(o)) @ Matrix((u, y, w)).transposed().to_4x4()


def plate(name, poly, th, M, coll, mat, holes=(), bevel=.0012):
    """Flat machined plate: polygon in local xy, centred thickness along local z, optional holes."""
    from mathutils import Matrix
    ob = prism(name, poly, -th / 2, th / 2, "z", coll, mat)
    for h in holes:
        boolean(ob, prism("_h", h, -th, th, "z", coll), "DIFFERENCE")
    if bevel:
        panel_finish(ob, bevel, 40, 2)
    ob.data.transform(M)
    return ob


def disc_poly(c, r, n=32):
    return [(c[0] + r * math.cos(a), c[1] + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]


def lathe(name, a, b, prof, coll, mat, seg=40, angle=35):
    """Turned part from point a towards b, profile = (distance, radius) along the axis, closed at both ends."""
    from mathutils import Matrix, Vector
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    up = (0, 0, 1) if abs(d.z) < .9 else (0, 1, 0)
    ob = revolve(name, [(0, prof[0][0])] + [(r, t) for t, r in prof] + [(0, prof[-1][0])], coll, mat, seg, closed=False, angle=angle)
    ob.data.transform(frame_on(a, d, up) @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
    recalc(ob)
    return ob


def rod(name, a, b, r, coll, mat, seg=28, c=.0015):
    L = float(np.linalg.norm(V3(b) - V3(a)))
    return lathe(name, a, b, [(0, r - c), (c, r), (L - c, r), (L, r - c)], coll, mat, seg)


def link(name, a, b, r, coll, mat, eye=.013, axis=(0, 1, 0)):
    """Adjustable link: hex-ended rod with spherical bearings at both ends. Eyes are centred on a and b."""
    a, b = V3(a), V3(b)
    d = (b - a) / np.linalg.norm(b - a)
    L = float(np.linalg.norm(b - a))
    e = eye
    o = [lathe("_l", a, b, [(e * .8, r * .55), (e * 2.0, r * .55), (e * 2.0, r * .95), (e * 2.7, r * .95), (e * 2.7, r * .75), (e * 3.6, r), (L - e * 3.6, r),
                            (L - e * 2.7, r * .75), (L - e * 2.7, r * .95), (L - e * 2.0, r * .95), (L - e * 2.0, r * .55), (L - e * .8, r * .55)], coll, mat, 24)]
    ax = V3(axis) / np.linalg.norm(axis)
    for p in (a, b):
        t = e * .55
        o.append(lathe("_l", p - ax * t, p + ax * t, [(0, e * .93), (t * .25, e), (t * 1.75, e), (t * 2, e * .93)], coll, mat, 28))
        o.append(lathe("_l", p - ax * t * 1.9, p + ax * t * 1.9, [(0, e * .52), (t * 3.8, e * .52)], coll, mat, 24))
        o.append(lathe("_l", p - ax * t * 2.5, p + ax * t * 2.5, [(0, e * .50), (t * .6, e * .62), (t * .6, e * .70), (t * 4.4, e * .70), (t * 4.4, e * .62), (t * 5, e * .50)], coll, mat, 6))
    return join(o, name)


def spring(name, a, b, R, r, turns, coll, mat, seg=12):
    """Coil spring with closed ground ends."""
    a, b = V3(a), V3(b)
    d = b - a
    L = np.linalg.norm(d)
    d = d / L
    u = np.cross(d, [0, 0, 1.0] if abs(d[2]) < .9 else [0, 1.0, 0])
    u /= np.linalg.norm(u)
    w = np.cross(d, u)
    n = int(turns * 36)
    t = np.linspace(0, 1, n)
    k = .75 / turns
    s = np.where(t < k, t * .25, np.where(t > 1 - k, 1 - (1 - t) * .25, k * .25 + (t - k) * (1 - .5 * k) / (1 - 2 * k)))
    P = [a + d * (r + (L - 2 * r) * si) + R * (math.cos(2 * math.pi * turns * ti) * u + math.sin(2 * math.pi * turns * ti) * w) for ti, si in zip(t, s)]
    rad = np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / 10 + .55) * r
    return tube(name, P, rad, coll, mat, seg)


def bellows(name, path, r, coll, mat, pitch=.007, amp=.0035, seg=28):
    """Corrugated hose along a curve."""
    P = curve(path, 400)
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    n = max(8, int(L[-1] / pitch * 6))
    s = np.linspace(0, L[-1], n)
    Q = np.stack([np.interp(s, L, P[:, i]) for i in range(3)], 1)
    return tube(name, Q, r + amp * np.cos(2 * math.pi * s / pitch), coll, mat, seg)


def mirrored(ob, name, coll=None):
    """Independent copy mirrored about x = 0 (mesh data only, identity transform expected)."""
    o = duplicate(ob, name, coll or ob.users_collection[0])
    for v in o.data.vertices:
        v.co.x = -v.co.x
    o.data.flip_normals()
    if o.data.has_custom_normals:
        weighted_normals(o)
    o.location = (-ob.location.x, ob.location.y, ob.location.z)
    return o


# =============================================================== stage 4 additions
def solid(name, A, B, coll, mat, angle=35):
    """Closed body between two grids of equal shape."""
    A, B = np.array(A, float), np.array(B, float)
    U, V = A.shape[:2]
    n = U * V
    i = lambda u, v: u * V + v
    fs = []
    for u in range(U - 1):
        for v in range(V - 1):
            q = (i(u, v), i(u + 1, v), i(u + 1, v + 1), i(u, v + 1))
            fs += [q, tuple(n + k for k in q[::-1])]
    e = [i(u, 0) for u in range(U)] + [i(U - 1, v) for v in range(1, V)] + [i(u, V - 1) for u in range(U - 2, -1, -1)] + [i(0, v) for v in range(V - 2, 0, -1)]
    fs += [(a, b, n + b, n + a) for a, b in zip(e, e[1:] + e[:1])]
    ob = new_obj(name, np.concatenate([A.reshape(-1, 3), B.reshape(-1, 3)]), fs, coll, mat)
    recalc(ob)
    finish(ob, True, angle)
    return ob


def loop_tube(name, path, ra, rb, coll, mat, seg=20, up=(0, 0, 1)):
    """Closed ring along a closed path; ra lies in the plane of the ring, rb along up. Radii may be lists."""
    P = np.array(path, float)
    n = len(P)
    T = np.roll(P, -1, 0) - np.roll(P, 1, 0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    up = np.array(up, float)
    ra, rb = np.broadcast_to(ra, n), np.broadcast_to(rb, n)
    vs, fs = [], []
    for k in range(n):
        a = np.cross(T[k], up)
        a /= np.linalg.norm(a)
        vs += [P[k] + a * ra[k] * math.cos(w) + up * rb[k] * math.sin(w) for w in np.linspace(0, 2 * math.pi, seg, endpoint=False)]
    for k in range(n):
        for j in range(seg):
            fs.append((k * seg + j, k * seg + (j + 1) % seg, ((k + 1) % n) * seg + (j + 1) % seg, ((k + 1) % n) * seg + j))
    ob = new_obj(name, vs, fs, coll, mat)
    recalc(ob)
    finish(ob, True, 60)
    return ob


def racetrack(L, W, n=10):
    """Slot outline L long (x) and W wide, centred."""
    r = W / 2
    a = np.linspace(-math.pi / 2, math.pi / 2, n)
    return [(L / 2 - r + r * math.cos(t), r * math.sin(t)) for t in a] + [(-L / 2 + r - r * math.cos(t), -r * math.sin(t)) for t in a]


def ribbon(name, path, width, side, coll, mat, th=.0022, n=60):
    """Flat webbing along a path; side is the width direction, made square to the path."""
    P = curve(path, n)
    if len(P) == 2: P = np.linspace(P[0], P[1], 8)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    side = np.array(side, float)
    side = np.broadcast_to(side, P.shape)
    rings = []
    for p, t, s in zip(P, T, side):
        s = s - t * np.dot(s, t)
        s = s / np.linalg.norm(s)
        m = np.cross(t, s)
        w, h = width / 2, th / 2
        rings.append([p + s * a + m * b for a, b in ((-w, 0), (-w + h, h), (w - h, h), (w, 0), (w - h, -h), (-w + h, -h))])
    return skin(name, rings, coll, mat, angle=50)


def coil(name, path, R, r, pitch, coll, mat, seg=8):
    """Curly cord along a path."""
    P = curve(path, 200)
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    n = int(L[-1] / pitch * 18)
    s = np.linspace(0, L[-1], n)
    Q = np.stack([np.interp(s, L, P[:, i]) for i in range(3)], 1)
    T = np.gradient(Q, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    u = np.cross(T, [1.0, 0, 0])
    u /= np.linalg.norm(u, axis=1, keepdims=True)
    v = np.cross(T, u)
    a = 2 * math.pi * s / pitch
    return tube(name, Q + R * (np.cos(a)[:, None] * u + np.sin(a)[:, None] * v), r, coll, mat, seg)


def text(body, size, M, coll, mat, th=.0004, align="CENTER"):
    """Raised lettering as a mesh in the local xy plane of M."""
    cu = bpy.data.curves.new("_txt", "FONT")
    cu.body, cu.size, cu.extrude, cu.resolution_u = body, size, th, 3
    cu.align_x, cu.align_y = align, "CENTER"
    t = bpy.data.objects.new("_txt", cu)
    coll.objects.link(t)
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    me = bpy.data.meshes.new_from_object(t.evaluated_get(dg))
    bpy.data.objects.remove(t)
    bpy.data.curves.remove(cu)
    me.materials.clear()
    me.materials.append(mat)
    bm = bmesh.new()
    bm.from_mesh(me)
    for d in (1e-6, 3e-6, 1e-5, 3e-5):                    # weld front, sides and back; coarser only if a sliver is left
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=d)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=d)
        if all(e.is_manifold for e in bm.edges): break
    bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len(e.link_faces) > 2])      # strokes that only touch along a line
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.transform(M)
    ob = bpy.data.objects.new("_t", me)
    coll.objects.link(ob)
    finish(ob, True, 30)
    return ob
