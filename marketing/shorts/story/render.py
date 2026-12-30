"""python render.py ep1|...|card ПАПКА [--at 0.5,3] [--shot N] [--scale 1] [--samples 6] [--part 0/2] [--gpu]. Готовые кадры пропускает."""
import argparse, sys, time
from eps import *
from bpy_extras.object_utils import world_to_camera_view as w2c

ap = argparse.ArgumentParser()
ap.add_argument("name"); ap.add_argument("out"); ap.add_argument("--at"); ap.add_argument("--shot", type=int); ap.add_argument("--scale", type=float, default=1)
ap.add_argument("--samples", type=int, default=6); ap.add_argument("--gpu", action="store_true"); ap.add_argument("--part", default="0/1"); ap.add_argument("--dq", default="BALANCED"); ap.add_argument("--threads", type=int, default=0)
A = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else None)
A.out = os.path.abspath(A.out); os.makedirs(A.out, exist_ok=True)
dur, shots = EPS[A.name]
n = max(1, round(dur * FPS)); want = [round(float(v) * FPS) for v in A.at.split(",")] if A.at else range(n)
part, parts = map(int, A.part.split("/"))
for k, (a, fn, out) in enumerate(shots):
    b = shots[k + 1][0] if k + 1 < len(shots) else dur
    fr = [i for i in want if a - 1e-6 <= i / FPS < b - 1e-6 or A.name == "card"]
    todo = [i for i in fr if not os.path.exists(f"{A.out}/{i:04d}.json")]
    if A.shot is not None and k != A.shot or k % parts != part or not todo:
        continue
    t0 = time.time(); 
    scene_kit = __import__("world")._kit; scene_kit.clear()
    reset(); cam = setup(int(576 * A.scale) // 2 * 2, int(1024 * A.scale) // 2 * 2, A.samples, 70)
    sc = bpy.context.scene; sc.cycles.transparent_max_bounces = 12; sc.cycles.denoising_quality = A.dq
    if A.threads: sc.render.threads_mode = "FIXED"; sc.render.threads = A.threads
    X = Stage(cam); frame = fn(X)
    if A.gpu: use_gpu()
    print("SHOT", A.name, k + 1, "built", round(time.time() - t0, 1), flush=True); t0 = time.time()
    for i in todo:
        t = i / FPS; cam.data.angle_y = math.radians(70)
        m = frame(t, i) or {}
        bpy.context.view_layer.update()
        G = X.G; ey = [w2c(sc, cam, R2B @ e) for e in G.eye_pos]
        m.update(t=t, i=i, shot=k, out=out, eyes=[[e.x, 1 - e.y, e.z] for e in ey], glow=G.on, facing=(cam.matrix_world.translation - R2B @ G.mid).normalized().dot(G.fwd))
        sc.render.filepath = f"{A.out}/{i:04d}.exr"
        sc.update_tag(); bpy.ops.render.render(write_still=True)
        json.dump(m, open(f"{A.out}/{i:04d}.json", "w"))
    print("DONE", A.name, k + 1, len(todo), "кадров", round((time.time() - t0) / len(todo), 2), "с/кадр", flush=True)
