"""Stage 6: materials. Runs on top of the stage 5 file."""
import os
import sys
import time
import bpy
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from zlib_geo import *   # noqa: E402,F403
from spec import *       # noqa: E402,F403
import materials as MT                        # noqa: E402
from carbon_uv import carbon_uv               # noqa: E402
from stripes import paint_fields, put, world  # noqa: E402
T0 = time.time()


def tick(n): print("%6.1fs  %s" % (time.time() - T0, n), flush=True)


OUT = os.path.abspath(os.path.join(HERE, "..", "zonda_v06_materials.blend"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(HERE, "..", "zonda_v05_rig.blend")))
OB = bpy.data.objects
CAR = bpy.data.collections["ZONDA"]
NEW = MT.build()
MESH = [o for o in OB if o.type == "MESH"]
done = {}
for o in MESH:                                # swap placeholders slot by slot, on every mesh once
    if o.data in done: continue
    done[o.data] = 1
    for i, m in enumerate(o.data.materials):
        if m.name.startswith("BLK_"): o.data.materials[i] = NEW[MT.pick(o.name, m.name)]
tick("materials")
paint_fields(MESH)
for n in ("Windshield", "SideGlass_L", "SideGlass_R"):
    p = world(OB[n]); put(OB[n].data, "Frit", "POINT", "FLOAT", "value", p[:, 1] - .35 * p[:, 0] ** 2 - .692 if n == "Windshield" else -np.ones(len(p)))
worst, NUV, CF = [], {}, os.environ.get("UVCACHE", "")
UVC = dict(np.load(CF)) if CF and os.path.exists(CF) else {}
for o in MESH:
    ms = [m.name for m in o.data.materials]
    if any(m.startswith(("Carbon", "Webbing")) for m in ms):
        if o.data.users > 1: print("SHARED MESH", o.name)
        put(o.data, "P0", "POINT", "FLOAT_VECTOR", "vector", world(o))
        if o.name in UVC:                     # developer shortcut (UVCACHE=file.npz): reuse the flattening of an earlier run
            (o.data.uv_layers.get("CarbonUV") or o.data.uv_layers.new(name="CarbonUV")).data.foreach_set("uv", UVC[o.name]); continue
        st, _ = carbon_uv(o)
        q = np.empty(len(o.data.loops) * 2, np.float32); o.data.uv_layers["CarbonUV"].data.foreach_get("uv", q); NUV[o.name] = q
        worst += [(a[0], o.name, round(float(a[2]), 2), round(float(a[3]), 2)) for a in st if a[0] > .004 and (a[2] < .7 or a[3] > 1.42)]
    elif "Titanium_Burnt" in ms: put(o.data, "P0", "POINT", "FLOAT_VECTOR", "vector", world(o))
print("UV STRETCH beyond 0.70..1.42:", [(n, round(float(a), 4), lo, hi) for a, n, lo, hi in sorted(worst, reverse=True)])
if CF and NUV: np.savez(CF, **{**UVC, **NUV})
tick("uv")
if os.path.exists(os.path.join(HERE, "decals.py")): exec(open(os.path.join(HERE, "decals.py")).read())
tick("decals")
if "nocheck" not in sys.argv: exec(open(os.path.join(HERE, "checks.py")).read())
left = [(o.name, m.name) for o in OB if o.type == "MESH" for m in o.data.materials if m.name.startswith("BLK_")]
print("PLACEHOLDERS LEFT", left)
bpy.data.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT if "nocheck" not in sys.argv else sys.argv[-1], compress=True)
tick("saved")
