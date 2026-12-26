"""Stage 8: cameras and animation on top of the stage 7 file."""
import os
import sys
import bpy
HERE = os.path.dirname(os.path.abspath(__file__)); UP = os.path.join(HERE, "..")
OUT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(UP, "zonda_v08_animation.blend"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(UP, "zonda_v07_light.blend")))
OB = bpy.data.objects
exec(open(os.path.join(HERE, "cleanup.py")).read())
exec(open(os.path.join(HERE, "animation.py")).read())
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT)
