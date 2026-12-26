"""Stage 9: corrections found on full-size test frames, on top of the stage 8 file."""
import os
import sys
import bpy
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); UP = os.path.join(HERE, ".."); sys.path.insert(0, HERE)
from zlib_geo import *   # noqa: E402,F403
OUT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(UP, "zonda_v09_final.blend"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(UP, "zonda_v08_animation.blend")))
OB = bpy.data.objects
exec(open(os.path.join(HERE, "touchup.py")).read())
bpy.data.orphans_purge(do_recursive=True); bpy.context.scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT)
