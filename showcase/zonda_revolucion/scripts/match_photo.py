"""Recover the camera of a photo from the wheels (plus optional anchors) and draw the model's part outlines on it.
usage: match_photo.py file.blend photos.json outdir"""
import json, os, sys
import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from scipy.optimize import least_squares
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from spec import *      # noqa
blend, cfg, out = sys.argv[1:4]
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend))
OBS = []
for i, o in enumerate(o for o in bpy.data.objects if o.type == "MESH"):
    M = np.array(o.matrix_world)
    P = np.array([v.co for v in o.data.vertices]) @ M[:3, :3].T + M[:3, 3]
    OBS.append((o.name, P, [tuple(p.vertices) for p in o.data.polygons]))


def rot(r):
    a = np.linalg.norm(r)
    k = r / max(a, 1e-12)
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K


def look(loc, tgt):
    f = np.subtract(tgt, loc); f = f / np.linalg.norm(f)
    r = np.cross(f, (0, 0, 1)); r /= np.linalg.norm(r)
    return np.stack([r, -np.cross(r, f), f])          # image x, image y (down), depth


for name, c in json.load(open(cfg)).items():
    s, W, H = c["side"], *c["size"]
    a = np.linspace(0, 2 * np.pi, 180)
    circ = lambda y, R, r, x: np.stack([np.full_like(a, s * x), y + r * np.cos(a), R + r * np.sin(a)], 1)
    rf, rr = 19 * .0127 + .014, 20 * .0127 + .014
    cf, cr = circ(0, RF, rf, XF + TYRE_F["w"] / 2), circ(WHEELBASE, RR, rr, XR + TYRE_R["w"] / 2)
    hub = np.array([[s * (XF + .113), 0, RF]])
    R0 = look(c["cam0"], (0, 1.2, .5))

    def proj(p, X):
        q = (X - p[3:6]) @ (rot(p[:3]) @ R0).T
        f = p[6] * W
        return np.stack([W / 2 + f * q[:, 0] / q[:, 2], H / 2 + f * q[:, 1] / q[:, 2]], 1), q[:, 2]

    ext = lambda u: np.array([u[:, 0].min(), u[:, 0].max(), u[:, 1].min(), u[:, 1].max()])

    def res(p):
        return np.concatenate([ext(proj(p, cf)[0]) - c["front"], ext(proj(p, cr)[0]) - c["rear"], (proj(p, hub)[0] - c["hub"])[0],
                               *[(proj(p, np.array([X], float))[0] - uv)[0] for X, uv in c.get("anchors", [])], [(p[6] - c["f0"]) * 2]])
    # circles alone allow a mirrored solution (camera below the hubs), so several starts are tried
    # and only cameras above "zmin" are accepted
    sols = []
    for f in (.7, 1, 1.6):
        for z in (c["cam0"][2], c["cam0"][2] * 2):
            for k in (1, 1.6):
                x0 = [0, 0, 0, c["cam0"][0] * k, c["cam0"][1] * k, z * k, c["f0"] * f]
                R0 = look(x0[3:6], (0, 1.2, .5))
                r = least_squares(res, x0, x_scale=[.1, .1, .1, 1, 1, .3, .3])
                if r.x[5] > c.get("zmin", .6): sols.append((r.cost, r.x, R0))
    sols.sort(key=lambda q: q[0])
    print(name, "candidates", [(round(q[0], 1), q[1][3:].round(2).tolist()) for q in sols[:4]])
    _, p, R0 = sols[0]
    print(name, "wheel fit rms %.1f px" % np.sqrt(np.mean(res(p)[:-1] ** 2)), "camera", p[3:6].round(2), "35mm-eq focal %.0f" % (p[6] * 36))
    # id buffer by painter's algorithm, outlines where the visible part changes
    fs = []
    for i, (n, P, F) in enumerate(OBS):
        u, z = proj(p, P)
        fs += [(z[list(f)].mean(), i, [tuple(u[k]) for k in f]) for f in F]
    fs.sort(key=lambda t: -t[0])
    idb = Image.new("I", (W, H), 0); d = ImageDraw.Draw(idb)
    for z, i, poly in fs: d.polygon(poly, fill=i + 1)
    I = np.asarray(idb)
    E = (I != np.roll(I, 1, 0)) | (I != np.roll(I, 1, 1))
    im = np.asarray(ImageEnhance.Brightness(Image.open(c["photo"]).convert("RGB")).enhance(c.get("gain", 1.5))).copy()
    im[E] = (0, 255, 90)
    Image.fromarray(im).save(os.path.join(out, "match_%s.png" % name))
    # "probe": image point -> 3D point on a given plane, used to read coordinates off the photo
    Rw = rot(p[:3]) @ R0
    for lab, (ax, val, uvs) in c.get("probe", {}).items():
        r = []
        for u, v in uvs:
            d = np.array([(u - W / 2) / (p[6] * W), (v - H / 2) / (p[6] * W), 1.0]) @ Rw
            i = "xyz".index(ax)
            r.append(tuple((p[3:6] + d * (val - p[3 + i]) / d[i]).round(3).tolist()))
        print("  %-14s" % lab, r)
