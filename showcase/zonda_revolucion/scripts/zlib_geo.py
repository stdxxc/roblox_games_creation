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
    for o in obs:
        t = o.data.copy()
        t.transform(o.matrix_world)
        bm.from_mesh(t)
        bpy.data.meshes.remove(t)
    base = obs[0]
    bm.to_mesh(base.data)
    bm.free()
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
