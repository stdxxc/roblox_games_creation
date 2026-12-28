"""Stage 7: headlight correction, then the white room and the lighting. Runs on top of the stage 6 file."""
import os
import sys
import time
import bpy
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from zlib_geo import *   # noqa: E402,F403
from spec import *       # noqa: E402,F403
import zlib_geo as ZG    # noqa: E402
import materials as MT   # noqa: E402
from stripes import world, put  # noqa: E402
T0 = time.time()


def tick(n): print("%6.1fs  %s" % (time.time() - T0, n), flush=True)


OUT = os.path.abspath(os.path.join(HERE, "..", "zonda_v07_light.blend"))
if "nocheck" in sys.argv: OUT = os.path.abspath(sys.argv[-1])
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(HERE, "..", "zonda_v06_materials.blend")))
OB = bpy.data.objects
CAR = bpy.data.collections["ZONDA"]
MT.lamp_materials()
NEW = {m.name: m for m in bpy.data.materials}
exec(open(os.path.join(HERE, "headlights.py")).read())
tick("headlights")
if os.path.exists(os.path.join(HERE, "studio.py")): exec(open(os.path.join(HERE, "studio.py")).read())
tick("studio")
if "nocheck" not in sys.argv: exec(open(os.path.join(HERE, "checks.py")).read())
bpy.data.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
tick("saved")
