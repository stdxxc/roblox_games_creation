"""Запуск: python render.py ... или blender -b --factory-startup -P render.py -- ...
render.py nights|closet|chase ПАПКА [--at 0.5,3,9.7] [--from N --to N] [--samples 8] [--scale 1.0] [--gpu] [--budget 540]"""
import argparse, json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shots import *
from bpy_extras.object_utils import world_to_camera_view as w2c

ap = argparse.ArgumentParser()
ap.add_argument("name"); ap.add_argument("out"); ap.add_argument("--at"); ap.add_argument("--from", dest="a", type=int, default=0)
ap.add_argument("--to", dest="b", type=int); ap.add_argument("--samples", type=int, default=8); ap.add_argument("--scale", type=float, default=1)
ap.add_argument("--gpu", action="store_true"); ap.add_argument("--budget", type=float, default=1e9)  # через столько секунд остановиться
A = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else None)
T0 = time.time()
A.out = os.path.abspath(A.out)  # иначе Blender на Windows пишет относительный путь в корень диска C
os.makedirs(A.out, exist_ok=True)
reset()
S = SHORTS[A.name]()
W, H = (int(v * A.scale) // 2 * 2 for v in S.size)
S.cam = setup(W, H, A.samples, S.fov)
S.build()
print("DEVICE", use_gpu() if A.gpu else "CPU", bpy.app.version_string, W, H, flush=True)
sc = bpy.context.scene
R = sc.render


def shot(path, samples, crop=None):
    sc.cycles.samples = samples
    R.use_border = R.use_crop_to_border = crop is not None
    if crop:
        R.border_min_x, R.border_max_x, R.border_min_y, R.border_max_y = crop
    R.filepath = path
    sc.update_tag(); bpy.context.view_layer.update()
    bpy.ops.render.render(write_still=True)


def bbox():
    q = [w2c(sc, S.cam, o.matrix_world @ Vector(c)) for obs in S.g.limbs.values() for o in obs for c in o.bound_box]
    if any(p.z < .3 for p in q):
        return 0, 1, 0, 1
    m = .06
    x0, x1, y0, y1 = (min(p.x for p in q) - m, max(p.x for p in q) + m, min(p.y for p in q) - m, max(p.y for p in q) + m)
    x0, x1, y0, y1 = (min(1, max(0, v)) for v in (x0, x1, y0, y1))
    if A.name == "closet":
        x0, x1 = max(x0, .2), min(x1, .8)  # остальное закрыто створками
    snap = lambda v, n: round(v * n) / n
    return (snap(x0, W), snap(x1, W), snap(y0, H), snap(y1, H)) if x1 - x0 > .02 and y1 - y0 > .02 else None


n = int(S.dur * FPS)
frames = [int(float(v) * FPS) for v in A.at.split(",")] if A.at else range(A.a, A.b or n)
if S.plate:
    for nm, t in ({"main": 0} if A.name == "nights" else {"lit": 0, "dark": 9.5}).items():
        p = f"{A.out}/plate_{nm}.exr"
        if not os.path.exists(p):
            for o in getattr(S, "candles", []):
                o.data["e0"] = o.data.energy
            S.frame(t, 0); S.g.pose((0, -200, 0), 0, gaze=0); shot(p, 24 if A.at else 64)
for i in frames:
    t = i / FPS
    meta = f"{A.out}/{i:04d}.json"
    if os.path.exists(meta):
        continue
    if time.time() - T0 > A.budget:
        print("PAUSE", i, flush=True); break
    t0 = time.time()
    m = S.frame(t, i); bpy.context.view_layer.update()
    m["t"], m["i"] = t, i
    ey = [w2c(sc, S.cam, R2B @ e) for e in S.g.eye_pos]
    to = (S.cam.matrix_world.translation - S.g.gaze.matrix_world.translation).normalized()
    fw = S.g.gaze.matrix_world.to_3x3() @ Vector((0, 0, -1))
    m["eyes"] = [[e.x, 1 - e.y, e.z] for e in ey]; m["facing"] = to.dot(fw)
    crop = (0, 1, 0, 1) if m["full"] else None if m["hide"] else bbox()
    if S.plate and m["hide"]:
        crop = None
    m["crop"] = crop
    if crop or not S.plate:
        shot(f"{A.out}/{i:04d}.exr", A.samples, crop if S.plate and not m["full"] else None)
    json.dump(m, open(meta, "w"))
    print("FRAME", i, round(time.time() - t0, 1), flush=True)
else:
    print("DONE", A.name, flush=True)
