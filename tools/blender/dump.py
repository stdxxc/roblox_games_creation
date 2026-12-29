"""Позы, посчитанные Blender, — образец для tests/rig.luau. python tools/blender/dump.py gardener.blend tests/rig.json"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import anim

bpy.ops.wm.open_mainfile(filepath=os.path.abspath(sys.argv[1]))
arm = bpy.data.objects["Rig"]
r = lambda m: [round(x, 5) for row in m for x in row]
out = {"rest": {b.name: {"m": r(b.matrix_local), "p": b.parent.name if b.parent else None} for b in arm.data.bones}, "poses": []}
for name, t in (("stance", 0.3), ("walk", 0.2), ("walk", 1.1), ("chase", 0.1), ("chase", 0.5), ("twirl", 1.4), ("flowers", 1.0), ("trim", 0.3), ("inspect", 1.2), ("loom", 1.7), ("listen", 1.0), ("dig", 0.6), ("squeeze", 0.4), ("reach", 0.2), ("scare", 0.3)):
    anim.apply(arm, name, t)
    out["poses"].append({"name": name, "t": t, "lift": round(arm.location.z, 5), "bones": {b.name: r(b.matrix) for b in arm.pose.bones}})
json.dump(out, open(sys.argv[2], "w"), separators=(",", ":"))
