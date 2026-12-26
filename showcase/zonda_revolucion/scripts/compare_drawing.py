"""Silhouette check against a drawing. usage: compare_drawing.py file.blend drawing.jpg outdir
The drawing itself is third-party and is not stored in this repository."""
import os, sys
import bpy
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_closing, binary_fill_holes, label
blend, ref, out = sys.argv[1:4]
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend))
MM = 2.785 / 470.0                       # m per drawing pixel, from the wheelbase
KZ = .951                                # drawing is stretched vertically, see README
im = Image.open(ref).convert("RGB")
A = np.asarray(im).astype(int)
K = 4                                    # raster upscale
VIEWS = {  # x px of origin, y px of ground/centre, crop box, axis (h, v), sign h
    "side": (207.5, 322.5, (8, 112, 862, 330), (1, 2), 1),
    "front": (1060.5, 323.5, (880, 112, 1240, 330), (0, 2), 1),
    "top": (207.5, 642.5, (8, 460, 862, 825), (1, 0), 1),
}
tris = []
for o in bpy.data.objects:
    if o.type != "MESH": continue
    M = np.array(o.matrix_world)
    P = np.array([v.co for v in o.data.vertices]) @ M[:3, :3].T + M[:3, 3]
    tris += [P[list(p.vertices)] for p in o.data.polygons]
rep = []
for n, (ox, oy, box, (h, v), sg) in VIEWS.items():
    kz = KZ if v == 2 else 1
    w, hh = (box[2] - box[0]) * K, (box[3] - box[1]) * K
    m = Image.new("1", (w, hh)); d = ImageDraw.Draw(m)
    for t in tris:
        d.polygon([((ox + sg * q[h] / MM - box[0]) * K, (oy - q[v] / MM / kz - box[1]) * K) for q in t], fill=1)
    M_ = np.asarray(m)
    c = im.crop(box).resize((w, hh), Image.LANCZOS)
    a = np.asarray(c).astype(int)
    body = (a.max(2) < 150)
    glass = (abs(a - 234).max(2) < 8)
    r = binary_closing(body, iterations=9)
    if n != "top": r |= binary_closing(glass, iterations=4)
    r = binary_fill_holes(r)
    lab, k = label(r); r = lab == (np.bincount(lab.ravel())[1:].argmax() + 1)
    iou = (r & M_).sum() / (r | M_).sum()
    rep.append("%s IoU %.3f" % (n, iou))
    e = lambda b: b & ~(np.roll(b, 2, 0) & np.roll(b, -2, 0) & np.roll(b, 2, 1) & np.roll(b, -2, 1))
    o_ = np.asarray(c).copy(); o_[e(M_)] = (255, 30, 30)
    Image.fromarray(o_).save(os.path.join(out, "overlay_%s.png" % n))
    if n == "side":
        cols = []
        for y in np.arange(-1.0, 3.75, .25):
            x = int((ox + y / MM - box[0]) * K)
            f = lambda b: (oy - (np.argmax(b[:, x]) / K + box[1])) * MM * kz if b[:, x].any() else float("nan")
            cols.append("%+.2f: %.3f/%.3f (%+d)" % (y, f(M_), f(r), round((f(M_) - f(r)) * 1000)))
        rep.append("top profile y: model/drawing (mm)\n  " + "\n  ".join(cols))
print("\n".join(rep))
