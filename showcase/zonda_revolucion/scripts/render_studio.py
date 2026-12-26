"""Renders with the lights stored in the file. usage: render_studio.py file.blend outdir views [samples]; env PCT, SET='Softbox_Top=400,exposure=.3'"""
import os, sys, bpy, addon_utils
from mathutils import Vector
addon_utils.enable("cycles")
blend, out, views = sys.argv[1], sys.argv[2], sys.argv[3].split(","); spp = int(sys.argv[4]) if len(sys.argv) > 4 else 64
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend)); S = bpy.context.scene; CT = bpy.data.objects["CTRL_Car"]; cam = S.camera
for q in filter(None, os.environ.get("SET", "").split(",")):
    k, v = q.split("="); v = float(v)
    if k == "exposure": S.view_settings.exposure = v
    else: bpy.data.objects[k].data.energy = v
ALLO = dict(door_left=1, door_right=1, front_clip=1, rear_clip=1); LIT = dict(headlights=1, taillights=1)
V = {  # location, target, lens, rig pose, hidden (only where the camera would stand inside a part)
    "front": ((0, -5.2, .72), (0, 0, .56), 70, {}, ""), "side": ((6.5, 1.33, .80), (0, 1.33, .62), 40, {}, ""), "rear": ((0, 8.0, .78), (0, 3, .60), 70, {}, ""),
    "q_front": ((3.9, -4.55, 1.35), (.05, .95, .50), 42, {}, ""), "q_rear": ((3.9, 7.3, 1.55), (.05, 1.75, .50), 42, {}, ""),
    "l_front": ((-3.3, -4.3, .62), (.05, .55, .50), 42, LIT, ""), "l_rear": ((-3.0, 7.2, .80), (.0, 2.3, .52), 42, LIT, ""), "l_open": ((4.4, -4.8, 1.9), (0, 1.15, .62), 36, ALLO, ""),
    "l_engine": ((2.15, 1.25, 1.75), (.0, 2.42, .52), 45, dict(rear_clip=1), ""), "l_engine2": ((2.6, 4.9, 1.75), (.12, 2.45, .52), 68, dict(rear_clip=1), ""), "l_cabin": ((1.75, 1.75, 1.05), (.10, .72, .52), 35, dict(door_left=1, display=1), ""),
    "l_macro": ((.62, -1.75, .98), (.12, -.62, .47), 85, {}, ""), "l_low": ((2.6, -1.35, .42), (.85, .35, .42), 50, {}, ""), "l_lamp": ((1.35, -2.0, .92), (.72, -.52, .57), 85, dict(headlights=1), ""),
    "l_lamp0": ((1.35, -2.0, .92), (.72, -.52, .57), 85, {}, ""), "l_room": ((5.9, -4.9, 2.4), (-.6, 2.0, .9), 35, {}, "")}
S.cycles.samples = spp; S.render.resolution_percentage = int(os.environ.get("PCT", 100))
for v in views:
    loc, tgt, lens, pose, _ = V[v]
    for k in list(CT.keys()):
        if isinstance(CT[k], float): CT[k] = float(pose.get(k, 0))
    CT.update_tag(); bpy.context.view_layer.update()
    cam.location = loc; cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = lens
    S.render.filepath = os.path.join(os.path.abspath(out), v + ".png"); bpy.ops.render.render(write_still=True)
