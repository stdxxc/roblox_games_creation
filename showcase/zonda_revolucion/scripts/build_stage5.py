"""Stage 5: tail correction and rig. Runs on top of the stage 4 file."""
import math
import os
import sys
import time
import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from zlib_geo import *   # noqa: E402,F403
from spec import *       # noqa: E402,F403
T0 = time.time()


def tick(n):
    print("%6.1fs  %s" % (time.time() - T0, n), flush=True)


OUT = os.path.abspath(os.path.join(HERE, "..", "zonda_v05_rig.blend"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(HERE, "..", "zonda_v04_interior.blend")))
OB = bpy.data.objects
CAR = bpy.data.collections["ZONDA"]
C = {n: bpy.data.collections[n] for n in ("Body", "Glass", "Aero", "Lights", "Wheels", "Mechanics", "Interior")}
TMP = collection("_tmp")
for m in bpy.data.materials:
    MATS[m.name] = m
AERO, DARK, RED, METAL, MACH, CHROME, YEL, WHITE, TRIM = (MATS["BLK_" + n] for n in ("Aero", "Opening", "Red", "Metal", "Machined", "Polished", "Yellow", "WhitePlate", "BlackPart"))
exec(open(os.path.join(HERE, "tail.py")).read())
if os.path.exists(os.path.join(HERE, "rig.py")): exec(open(os.path.join(HERE, "rig.py")).read())
bpy.data.collections.remove(TMP) if not len(TMP.objects) else print("LEFT IN TMP", [o.name for o in TMP.objects])
for o in bpy.data.objects:                                # booleans leave empty material slots behind
    if o.type == "MESH" and None in list(o.data.materials):
        ms, ix = list(o.data.materials), [p.material_index for p in o.data.polygons]
        good = [m for m in ms if m]
        new = [good.index(ms[min(i, len(ms) - 1)]) if ms[min(i, len(ms) - 1)] else 0 for i in ix]
        o.data.materials.clear()
        for m in good: o.data.materials.append(m)
        o.data.polygons.foreach_set("material_index", new)
tick("checks")
exec(open(os.path.join(HERE, "checks.py")).read())
bpy.data.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
tick("saved")
