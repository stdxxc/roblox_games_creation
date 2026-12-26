"""Stage 4: cabin. Runs on top of the stage 3 file."""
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


OUT = os.path.abspath(os.path.join(HERE, "..", "zonda_v04_interior.blend"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(HERE, "..", "zonda_v03_mechanics.blend")))
OB = bpy.data.objects
CAR = bpy.data.collections["ZONDA"]
C = {n: bpy.data.collections[n] for n in ("Body", "Glass", "Aero", "Lights", "Wheels", "Mechanics", "Interior")}
TMP = collection("_tmp")
for n in ("Dashboard", "Monocoque_Tub"):
    OB.remove(OB[n])
bpy.data.orphans_purge(do_recursive=True)
for m in bpy.data.materials:
    MATS[m.name] = m
AERO, DARK, RED, METAL, MACH, CHROME, YEL, WHITE = (MATS["BLK_" + n] for n in ("Aero", "Opening", "Red", "Metal", "Machined", "Polished", "Yellow", "WhitePlate"))
TRIM = material("BLK_BlackPart", (.016, .016, .017), .38)
LEATHER = material("BLK_Leather", (.42, .018, .012), .45)
ALC = material("BLK_Alcantara", (.020, .020, .021), .95)
BELT = material("BLK_Belt", (.045, .045, .048), .7)
SCREEN = material("BLK_Screen", (.004, .004, .005), .12)
UI = material("BLK_ScreenUI", (.75, .85, .95), .4)
BTN_G = material("BLK_ButtonGreen", (.01, .32, .12), .25)
BTN_B = material("BLK_ButtonBlue", (.01, .12, .55), .25)
GOLDA = material("BLK_GoldAnodised", (.62, .36, .07), .3, .9)
exec(open(os.path.join(HERE, "interior.py")).read())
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
