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
for h in filter(None, os.environ.get("HIDE", "").split(",")):          # HIDE=RearHood,RearFender hides them with children
    for o in list(bpy.data.objects):
        if o.name.startswith(h):
            for q in [o] + list(o.children_recursive): q.hide_render = True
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
    # close-ups for detail checks
    "c_nose": ((1.0, -3.4, 1.05), (.05, -.6, .40), None, 60, 1200, 800),
    "c_hood": ((.0, -2.2, 2.1), (0, -.25, .60), None, 50, 1200, 800),
    "c_side": ((4.2, -.2, 1.0), (.9, 1.35, .42), None, 60, 1200, 700),
    "c_tail": ((2.2, 5.9, 1.25), (.25, 3.3, .50), None, 50, 1200, 800),
    "c_roof": ((1.9, 4.6, 2.5), (.1, 1.9, .85), None, 50, 1200, 800),
    "c_lamp": ((1.15, -1.75, 1.35), (.70, -.45, .60), None, 60, 1200, 800),
    "c_fender": ((1.7, -.25, 1.35), (.80, .20, .76), None, 60, 1200, 800),
    "c_duct": ((.35, -2.6, .45), (-.55, -.7, .28), None, 60, 1200, 800),
    "c_deck": ((.55, 4.7, 1.05), (.0, 3.4, .62), None, 60, 1200, 800),
    "c_under": ((1.5, 5.4, .75), (-.55, 3.5, .33), None, 70, 1200, 800),
    "c_head": ((1.25, -1.45, .95), (.70, -.54, .58), None, 85, 1200, 800),
    "w_front": ((3.0, -.75, .42), (.95, 0, .32), None, 85, 1000, 900),
    "w_rear": ((3.1, 3.25, .50), (.95, 2.785, .35), None, 80, 1000, 900),
    "w_macro": ((1.55, .40, .50), (.95, .06, .42), None, 60, 1200, 800),
    "m_rear": ((0, 4.75, 1.20), (0, 2.35, .42), None, 42, 1400, 850),
    "m_top": ((.05, 3.75, 1.45), (0, 2.38, .45), None, 48, 1400, 933),
    "m_q": ((1.75, 4.25, 1.50), (.10, 2.55, .36), None, 46, 1400, 933),
    "m_susp": ((.10, 3.70, .95), (.52, 2.72, .42), None, 60, 1400, 900),
    "m_side": ((3.2, 2.6, .55), (0, 2.5, .38), None, 45, 1500, 800),
    "m_front": ((1.1, -2.0, 1.35), (.35, .0, .32), None, 50, 1400, 900),
    "t_rear": ((0, 7.4, .72), (0, 3.6, .50), None, 95, 1500, 700),
    "t_q": ((1.5, 5.3, .95), (.05, 3.6, .45), None, 60, 1300, 800),
    "c_foot": ((1.25, -.35, 1.15), (.62, .47, .72), None, 90, 1100, 800),
    "i_driver": ((.80, 1.47, 1.02), (.02, .55, .50), None, 27, 1200, 900),
    "i_door": ((1.50, 1.62, 1.02), (.18, .78, .50), None, 40, 1310, 900),
    "i_pass": ((-.62, 1.42, .98), (.42, .62, .50), None, 26, 1200, 900),
    "i_top": ((0, .86, 3.2), (0, .80, .3), None, 60, 1300, 1100),
    "i_wheel": ((.44, 1.32, .80), (.33, .72, .60), None, 45, 1200, 900),
    "i_console": ((.02, 1.22, .74), (.02, .50, .50), None, 45, 1100, 1000),
    "i_pedals": ((.40, .98, .46), (.36, .28, .26), None, 34, 1100, 800),
    "i_card": ((-.35, 1.08, .56), (.80, 1.08, .50), None, 32, 1300, 800),
    "i_corner": ((1.35, 1.15, .95), (.62, .47, .60), None, 60, 1100, 900),
    "i_roof": ((.02, .86, .46), (.0, 1.42, .92), None, 20, 1200, 900),
    "i_seat": ((.95, .10, 1.15), (.37, 1.18, .50), None, 50, 1000, 1000),
    "r_open_f": ((4.6, -4.7, 2.0), (0, 1.05, .62), None, 42, 1600, 900),
    "r_open_r": ((4.4, 7.3, 2.1), (0, 1.75, .70), None, 42, 1600, 900),
    "r_open_s": ((12, 1.32, .85), (0, 1.32, .85), 6.4, 0, 1600, 640),
    "r_engine": ((2.6, 4.9, 1.75), (.0, 2.35, .55), None, 45, 1500, 900),
    "r_nose": ((2.3, -3.3, 1.25), (.1, -.15, .42), None, 42, 1500, 900),
    "r_door": ((3.4, .15, 1.15), (.55, .95, .52), None, 42, 1400, 900),
    "r_hinge": ((1.50, -.42, 1.02), (.93, .38, .53), None, 62, 1300, 900),
    "r_steer": ((2.6, -3.9, .75), (.25, -.1, .42), None, 48, 1500, 850),
    "r_tail": ((1.7, 6.6, .95), (.0, 3.5, .60), None, 55, 1500, 850),
    "r_display": ((.33, 1.20, .93), (.30, .52, .63), None, 42, 1300, 850),
    "q_front_low": ((3.2, -4.2, .75), (.1, .6, .5), None, 45, 1600, 900),
}
VH = {"i_driver": "Door_L", "i_door": "Door_L", "i_wheel": "", "i_top": "Roof,Windshield,Door_,Headliner,Wiper,Cage_MainHoop", "i_seat": "Roof,Door_L,Windshield,Dashboard,Wiper,FrontHood,FrontFender_L", "i_corner": "Door_L", "i_card": "Seat_,Door_R,SteeringWheel", "i_pass": "Door_R", "i_pedals": "SteeringWheel,SteeringCord"}
ALLO = dict(door_left=1, door_right=1, front_clip=1, rear_clip=1)
VP = {"r_open_f": ALLO, "r_open_r": ALLO, "r_open_s": ALLO, "r_engine": dict(rear_clip=1), "r_nose": dict(front_clip=1), "r_door": dict(door_left=1), "r_hinge": dict(door_left=.8, front_clip=1),
      "r_steer": dict(steer=15, headlights=1), "r_tail": dict(taillights=1, brake_lights=.6, wing_flap=-9), "r_display": dict(display=1, door_left=1)}      # rig poses
DIM = {"r_steer": .22, "r_tail": .30, "r_display": .35}                      # darker studio where the car's own lights are on
fill = []
for p_, e_ in (((0, 1.0, .97), 9), ((.45, .62, .52), 2.5), ((-.45, .62, .52), 2.5)):      # small work lights for the cabin views only
    l = bpy.data.lights.new("fill", "AREA"); l.size = .5 if e_ > 5 else .15; l.energy = e_
    lo_ = bpy.data.objects.new("fill", l); lo_.location = p_; S.collection.objects.link(lo_); lo_.visible_camera = False; fill.append(lo_)
base_hide = {o.name for o in bpy.data.objects if o.hide_render}
CT = bpy.data.objects.get("CTRL_Car")
LG = {o.name: o.data.energy for o in S.collection.objects if o.type == "LIGHT"}
for v in views:
    if CT:
        for k_ in list(CT.keys()):
            if isinstance(CT[k_], float): CT[k_] = float(VP.get(v, {}).get(k_, 0))
        CT.update_tag(); bpy.context.view_layer.update()
    for n_, e_ in LG.items(): bpy.data.objects[n_].data.energy = e_ * DIM.get(v, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .55 * DIM.get(v, 1)
    for o in bpy.data.objects: o.hide_render = o.name in base_hide
    for lo_ in fill: lo_.hide_render = not v.startswith("i_")
    for h in filter(None, VH.get(v, "").split(",")):
        for o in list(bpy.data.objects):
            if o.name.startswith(h):
                for q in [o] + list(o.children_recursive): q.hide_render = True
    loc, tgt, ortho, lens, W, H = V[v]
    cam.location = loc
    q = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y")
    cam.rotation_euler = q.to_euler()
    if v == "top":                       # nose to the left, as on the drawing
        cam.rotation_euler = (0, 0, math.radians(90))
    cam.data.type = "ORTHO" if ortho else "PERSP"
    if ortho: cam.data.ortho_scale = ortho
    else: cam.data.lens = lens
    cam.data.clip_start = .02
    S.render.resolution_x, S.render.resolution_y = W, H
    S.render.resolution_percentage = int(os.environ.get("PCT", 100))
    S.render.filepath = os.path.join(os.path.abspath(out), v + ".png")
    bpy.ops.render.render(write_still=True)
