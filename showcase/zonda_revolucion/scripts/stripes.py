"""Stripe layout. For every painted panel a distance field (metres) is stored on the vertices; the shader cuts it into red, white and yellow.
Positions were measured on photos of the black car by casting the camera rays onto the model."""
import numpy as np
from mathutils.bvhtree import BVHTree


def world(ob):
    me = ob.data; v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v); M = np.array(ob.matrix_world)
    return v.reshape(-1, 3).astype(float) @ M[:3, :3].T + M[:3, 3]


def poly_normals(ob):
    n = np.empty(len(ob.data.polygons) * 3, np.float32); ob.data.polygons.foreach_get("normal", n)
    return n.reshape(-1, 3).astype(float) @ np.array(ob.matrix_world)[:3, :3].T


def put(me, name, dom, kind, key, a):
    if me.attributes.get(name): me.attributes.remove(me.attributes[name])
    at = me.attributes.new(name, kind, dom); at.data.foreach_set(key, np.asarray(a, np.float32).ravel())


def signed(P, line):
    """Signed distance from points to an open polyline in the plane, positive on its right-hand side."""
    L = np.array(line, float); best = np.full(len(P), 1e9); out = np.zeros(len(P)); n = len(L) - 1
    for i in range(n):
        a, d = L[i], L[i + 1] - L[i]; t = (P - a) @ d / (d @ d)
        t = np.clip(t, -1e9 if i == 0 else 0, 1e9 if i == n - 1 else 1)
        q = P - a - t[:, None] * d; e = np.hypot(*q.T); s = np.sign(d[1] * q[:, 0] - d[0] * q[:, 1])
        m = e < best - 1e-9; best[m] = e[m]; out[m] = (e * s)[m]
    return out


def side_top(y): return .353 + .069 * (y - .39) + .0085 * (y - .39) ** 2      # upper edge of the side stripe


# corner chevron, side view (y, z): upper edge from the canard forward to the elbow, front edge from the elbow down
TOP = [(-.405, .440), (-.440, .385), (-.480, .350), (-.525, .328), (-.580, .3135), (-.660, .3010), (-.748, .2870)]
LOW = [(-.748, .2870), (-.704, .216), (-.655, .145)]
RED_HALF = .0485                                                              # half width of the red centre band


def lamp_field(ob):
    """Run length along the outer edge of the tail lamp and distance from that edge."""
    P = world(ob); q = np.stack([np.abs(P[:, 0]), P[:, 2]], 1); c = np.array((.72, .45)); d = q - c; a = np.arctan2(d[:, 0], d[:, 1]); r = np.hypot(*d.T)
    e = np.linspace(a.min(), a.max(), 40); rr = np.array([r[np.abs(a - k) < .045].max() for k in e]); rr = np.convolve(np.r_[rr[0], rr, rr[-1]], (.25, .5, .25), "valid")
    C = c + np.stack([np.sin(e) * rr, np.cos(e) * rr], 1); s = np.r_[0, np.cumsum(np.hypot(*np.diff(C, axis=0).T))]
    F = np.zeros((len(P), 3))
    for i, k in enumerate(q):
        w = C[1:] - C[:-1]; t = np.clip(((k - C[:-1]) * w).sum(1) / (w * w).sum(1), 0, 1); g = np.hypot(*(C[:-1] + w * t[:, None] - k).T); j = g.argmin()
        F[i] = s[j] + t[j] * (s[j + 1] - s[j]), g[j], 0
    put(ob.data, "Lamp", "POINT", "FLOAT_VECTOR", "vector", F)


def paint_fields(OB):
    for ob in OB:
        if ob.name.startswith("TailLight_"): lamp_field(ob)
        cut = None; n = ob.name; mats = [m.name for m in ob.data.materials]
        if not any(m.startswith("Carbon_Stripe") for m in mats): continue
        P = world(ob); N = poly_normals(ob); x, y, z = P.T; far = np.full(len(P), 1.)
        if n.startswith(("Door_", "RearFender_")):
            d1, d2 = side_top(y) - z, far; s = 1 if n.endswith("L") else -1; on = N[:, 0] * s > .15
        elif n.startswith("FrontFender"):
            s = 1 if n.endswith("L") else -1; Q = np.stack([y, z], 1); T = np.array(TOP)
            for _ in range(4): T = np.vstack([T[:1], np.stack([T[:-1] * .75 + T[1:] * .25, T[:-1] * .25 + T[1:] * .75], 1).reshape(-1, 2), T[-1:]])      # round the corners
            d1, d2 = -signed(Q, T), -signed(Q, LOW); on = (N[:, 0] * s - .6 * N[:, 1]) > .15; cut = .405 - z
        elif n == "RoofScoop":
            tree = BVHTree.FromPolygons(P.tolist(), [tuple(p.vertices) for p in ob.data.polygons])
            d1, d2 = np.abs(x) - RED_HALF, (y - .812) - .035; on = N[:, 2] > .05
            for f in ob.data.polygons:                                       # not on the floor of the tunnel
                if on[f.index] and tree.ray_cast(P[list(f.vertices)].mean(0) + (0, 0, .001), (0, 0, 1))[0]: on[f.index] = False
        else:
            d1, d2 = np.abs(x) - RED_HALF, far
            if n == "FrontHood": cut = RED_HALF + .2 * (y + .985) - np.abs(x)       # white and yellow run out along the ridges just before the nose
            on = N[:, 2] > .05 if n != "RearRing" else (N[:, 2] > .05) | (N[:, 1] > .3)
        put(ob.data, "Stripe", "POINT", "FLOAT_VECTOR", "vector", np.stack([d1, d2, far if cut is None else cut], 1))
        put(ob.data, "Paint", "FACE", "FLOAT", "value", on.astype(float))
