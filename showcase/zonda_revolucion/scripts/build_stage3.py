"""Stage 3: wheels, brakes, suspension, V12, intake, exhaust, rear frame. Runs on top of the stage 2 file."""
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


OUT = os.path.abspath(os.path.join(HERE, "..", "zonda_v03_mechanics.blend"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(HERE, "..", "zonda_v02_body.blend")))
OB = bpy.data.objects
CAR = bpy.data.collections["ZONDA"]
C = {n: bpy.data.collections[n] for n in ("Body", "Glass", "Aero", "Lights", "Wheels", "Mechanics", "Interior")}
TMP = collection("_tmp")
for o in list(C["Wheels"].objects) + list(C["Mechanics"].objects):
    if not o.name.startswith("Hub_"):
        OB.remove(o)
for n in ("FrontGrilleBack", "RearGrilleBack", "RearOpeningBack", "Monocoque_Tub", "Monocoque_FrontBulkhead"):
    OB.remove(OB[n])
bpy.data.orphans_purge(do_recursive=True)
for m in bpy.data.materials:
    MATS[m.name] = m
AERO, DARK, RED, METAL, SEAL = (MATS["BLK_" + n] for n in ("Aero", "Opening", "Red", "Metal", "Seal"))
TYRE = material("BLK_Tyre", (.018, .018, .019), .85)
RIM = material("BLK_Rim", (.022, .022, .024), .35)
YEL = material("BLK_Yellow", (.85, .50, .02), .4)
DISC = material("BLK_Disc", (.42, .40, .38), .35, 1)
MACH = material("BLK_Machined", (.62, .63, .64), .32, 1)
CHROME = material("BLK_Polished", (.82, .82, .83), .10, 1)
CAST = material("BLK_Cast", (.17, .16, .15), .55, .6)
CERAM = material("BLK_Ceramic", (.74, .70, .62), .6)
GOLD = material("BLK_GoldCover", (.52, .33, .10), .38, .8)
OHL = material("BLK_ShockYellow", (.86, .47, .01), .3, .3)
COIL = material("BLK_Coil", (.012, .012, .013), .3)
BRONZE = material("BLK_Bronze", (.16, .085, .05), .35, .9)
BLUE = material("BLK_Fitting", (.01, .09, .42), .3, .8)
HOSE = material("BLK_Hose", (.42, .42, .41), .75)
TITAN = material("BLK_TipMetal", (.36, .29, .23), .28, 1)
WHITE = material("BLK_WhitePlate", (.78, .78, .77), .35, .2)
exec(open(os.path.join(HERE, "wheels.py")).read())
tick("wheels")
WX = build_wheels()
print("wheel planes", WX)
if "--wheels" not in sys.argv:
    exec(open(os.path.join(HERE, "mechanics.py")).read())
bpy.data.collections.remove(TMP) if not len(TMP.objects) else print("LEFT IN TMP", [o.name for o in TMP.objects])
tick("checks")
exec(open(os.path.join(HERE, "checks.py")).read())
bpy.data.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT if "--wheels" not in sys.argv else sys.argv[-1], compress=True)
tick("saved")
