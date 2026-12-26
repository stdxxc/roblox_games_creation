"""Clay check renders. usage: render_views.py file.blend outdir [views] [samples]"""
import math, os, sys
import bpy, addon_utils
from mathutils import Vector
addon_utils.enable("cycles")
blend, out = sys.argv[1], sys.argv[2]
views = sys.argv[3].split(",") if len(sys.argv) > 3 else ["front", "side", "rear", "top", "q_front", "q_rear"]
spp = int(sys.argv[4]) if len(sys.argv) > 4 else 48
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend))
S = bpy.context.scene
S.render.engine = "CYCLES"
S.cycles.samples = spp
S.cycles.use_denoising = True
S.cycles.max_bounces = 6
S.render.film_transparent = False
w = bpy.data.worlds.new("w"); S.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.72, .74, .78, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = .55


def area(loc, target, sx, sy, e):
    l = bpy.data.lights.new("a", "AREA"); l.shape = "RECTANGLE"; l.size, l.size_y, l.energy = sx, sy, e
    o = bpy.data.objects.new("a", l); S.collection.objects.link(o)
    o.location = loc; o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


area((0, 1.3, 4.2), (0, 1.3, 0), 1.6, 5.5, 170)
area((4.5, 1.3, 1.9), (0, 1.3, .5), 6, .5, 90)
area((-4.5, 1.3, 1.9), (0, 1.3, .5), 6, .5, 90)
area((0, -5, 2.2), (0, 0, .4), 3.5, .6, 70)
area((0, 7.5, 2.2), (0, 2.5, .5), 3.5, .6, 70)
me = bpy.data.meshes.new("floor"); me.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
fl = bpy.data.objects.new("floor", me); S.collection.objects.link(fl)
m = bpy.data.materials.new("floor"); m.use_nodes = True
m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.5, .5, .5, 1)
me.materials.append(m)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); S.collection.objects.link(cam); S.camera = cam

V = {  # name: location, target, ortho scale or None, lens, w, h
    "side": ((12, 1.32, .60), (0, 1.32, .60), 5.2, 0, 1600, 520),
    "front": ((0, -12, .60), (0, 0, .60), 2.4, 0, 1200, 700),
    "rear": ((0, 14, .60), (0, 0, .60), 2.4, 0, 1200, 700),
    "top": ((0, 1.32, 12), (0, 1.32, 0), 5.2, 0, 1600, 720),
    "q_front": ((4.0, -4.9, 1.75), (0, 1.0, .45), None, 50, 1600, 900),
    "q_rear": ((3.9, 7.2, 1.9), (0, 1.6, .45), None, 50, 1600, 900),
    "q_front_low": ((3.2, -4.2, .75), (.1, .6, .5), None, 45, 1600, 900),
}
for v in views:
    loc, tgt, ortho, lens, W, H = V[v]
    cam.location = loc
    q = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y")
    cam.rotation_euler = q.to_euler()
    if v == "top":                       # nose to the left, as on the drawing
        cam.rotation_euler = (0, 0, math.radians(90))
    cam.data.type = "ORTHO" if ortho else "PERSP"
    if ortho: cam.data.ortho_scale = ortho
    else: cam.data.lens = lens
    S.render.resolution_x, S.render.resolution_y = W, H
    S.render.filepath = os.path.join(os.path.abspath(out), v + ".png")
    bpy.ops.render.render(write_still=True)
