"""Stage 8: six shots, 25 s at 24 fps. Every shot has its own camera on a curve, an aim empty and a focus empty; cuts are timeline markers."""
import math
from mathutils import Vector
SC = bpy.context.scene; FPS = 24; CT = OB["CTRL_Car"]
ST = bpy.data.collections["STUDIO"]; CC = bpy.data.collections.new("CAMERAS"); SC.collection.children.link(CC)
for k in list(CT.keys()):
    if isinstance(CT[k], float): CT[k] = 0.


def fcurves(idb):
    a = idb.animation_data.action
    return [f for l in a.layers for s in l.strips for b in s.channelbags for f in b.fcurves]


def ease(idb, path, keys, soft=.42):
    """keys: (frame, value) pairs. Bezier with flat handles at the first and last key, smooth ones in between."""
    for fr, v in keys:
        if path.startswith('["'): idb[path[2:-2]] = float(v)
        elif isinstance(v, (int, float)): setattr(idb, path, v)
        else: setattr(idb, path, v)
        idb.keyframe_insert(path, frame=fr)
    for f in fcurves(idb):
        if f.data_path != path: continue
        ks = f.keyframe_points; n = len(ks); X_ = [k.co.x for k in ks]; Y_ = [k.co.y for k in ks]; m = [0.] * n
        for i in range(1, n - 1):                                    # monotone slopes: no overshoot, no stop in the middle of a move
            d0, d1 = (Y_[i] - Y_[i - 1]) / (X_[i] - X_[i - 1]), (Y_[i + 1] - Y_[i]) / (X_[i + 1] - X_[i]); m[i] = 0. if d0 * d1 <= 0 else 2 * d0 * d1 / (d0 + d1)
        for i, k in enumerate(ks):
            k.interpolation = "BEZIER"; k.handle_left_type = k.handle_right_type = "FREE"
            a = (X_[i] - X_[i - 1] if i else 10) * soft; b = (X_[i + 1] - X_[i] if i < n - 1 else 10) * soft
            k.handle_left, k.handle_right = (X_[i] - a, Y_[i] - m[i] * a), (X_[i] + b, Y_[i] + m[i] * b)
        f.update()


def empty(name, kind, size, keys):
    e = bpy.data.objects.new(name, None); e.empty_display_type, e.empty_display_size = kind, size; CC.objects.link(e); ease(e, "location", keys); return e


def on_hood(x, y):
    o = OB["FrontHood"]; I = o.matrix_world.inverted(); h = o.ray_cast(I @ Vector((x, y, 2)), I.to_3x3() @ Vector((0, 0, -1))); return tuple(o.matrix_world @ h[1])


# name, first and last frame, lens, f-stop, camera path, aim keys (u, point), focus keys (u, point); u runs 0..1 over the shot
SHOTS = [
    ("S1_Macro", 1, 72, 85, 4.0, [(.60, -1.46, .66), (.63, -1.20, .72), (.58, -.90, .80)],
     [(0, on_hood(-.01, -.76)), (.5, on_hood(-.01, -.52)), (1, on_hood(0, -.27))], None),
    ("S2_Side", 73, 168, 50, 2.8, [(1.72, 2.75, .40), (1.98, 1.55, .37), (2.10, .55, .37), (1.72, -.06, .38)],
     [(0, (1.00, .75, .42)), (.55, (.97, .22, .37)), (1, (.91, .13, .335))], [(0, (.98, .45, .42)), (.55, (.97, .14, .37)), (1, (.89, .16, .335))]),
    ("S3_Front", 169, 288, 40, 4.0, [(3.65, -2.05, .58), (2.55, -3.95, .52), (.05, -4.85, .55), (-2.45, -4.05, .66), (-3.55, -2.55, .85)],
     [(0, (.25, .15, .50)), (.5, (0, -.25, .47)), (1, (-.10, .20, .50))], [(0, (.75, -.55, .56)), (.5, (0, -.80, .42)), (1, (-.75, -.55, .56))]),
    ("S4_Cabin", 289, 432, 35, 3.2, [(3.65, 2.95, 1.30), (2.55, 2.42, 1.18), (1.55, 1.80, 1.03), (.88, 1.36, .90)],
     [(0, (.55, .95, .62)), (.6, (.36, .80, .62)), (1, (.18, .62, .63))], [(0, (.95, 1.05, .70)), (.6, (.36, .80, .64)), (.82, (.34, .78, .66)), (1, (.05, .52, .70))]),
    ("S5_Engine", 433, 528, 45, 4.0, [(-3.05, .35, 2.02), (-2.55, .95, 1.88), (-1.92, 1.55, 1.60)],
     [(0, (0, 2.35, .78)), (1, (-.02, 2.36, .53))], [(0, (-.55, 2.3, .85)), (.6, (-.30, 2.2, .60)), (1, (-.27, 2.15, .56))]),
    ("S6_Final", 529, 600, 42, 5.6, [(3.15, -3.35, 1.02), (3.65, -4.05, 1.20), (4.12, -4.68, 1.33)],
     [(0, (.20, .55, .62)), (1, (.05, 1.00, .50))], [(0, (.70, -.40, .60)), (1, (.60, -.30, .55))]),
]
for m in list(SC.timeline_markers): SC.timeline_markers.remove(m)
old = OB.get("CAM_Preview")
for name, f0, f1, lens, stop, pts, aim, foc in SHOTS:
    at = lambda u: f0 + (f1 - f0) * u
    cu = bpy.data.curves.new("PATH_" + name, "CURVE"); cu.dimensions, cu.resolution_u, cu.use_path, cu.twist_mode = "3D", 64, True, "Z_UP"
    sp = cu.splines.new("BEZIER"); sp.bezier_points.add(len(pts) - 1)
    for b, p in zip(sp.bezier_points, pts): b.co = p; b.handle_left_type = b.handle_right_type = "AUTO"
    pth = bpy.data.objects.new("PATH_" + name, cu); CC.objects.link(pth); pth.hide_render = True
    A = empty("AIM_" + name, "SPHERE", .04, [(at(u), p) for u, p in aim]); F_ = empty("FOCUS_" + name, "PLAIN_AXES", .08, [(at(u), p) for u, p in (foc or aim)])
    cd = bpy.data.cameras.new("CAM_" + name); c = bpy.data.objects.new("CAM_" + name, cd); CC.objects.link(c)
    cd.lens, cd.sensor_width, cd.clip_start, cd.clip_end = lens, 36, .02, 60; cd.dof.use_dof = True; cd.dof.focus_object = F_; cd.dof.aperture_fstop = stop; cd.dof.aperture_blades = 9
    k = c.constraints.new("FOLLOW_PATH"); k.target, k.use_fixed_location, k.use_curve_follow = pth, True, False
    q = c.constraints.new("TRACK_TO"); q.target, q.track_axis, q.up_axis = A, "TRACK_NEGATIVE_Z", "UP_Y"
    ease(c, 'constraints["%s"].offset_factor' % k.name, [(f0, 0.), (f1, 1.)]) if False else None
    for fr, v in ((f0, 0.), (f1, 1.)): k.offset_factor = v; k.keyframe_insert("offset_factor", frame=fr)
    for f in fcurves(c):
        a, b = f.keyframe_points; a.interpolation = b.interpolation = "BEZIER"
        for h in (a, b): h.handle_left_type = h.handle_right_type = "FREE"
        d = (f1 - f0) * .42; a.handle_left, a.handle_right = (f0 - d, 0), (f0 + d, 0); b.handle_left, b.handle_right = (f1 - d, 1), (f1 + d, 1); f.update()
    mk = SC.timeline_markers.new(name, frame=f0); mk.camera = c
    if f0 == 1: SC.camera = c
if old: bpy.data.objects.remove(old)

# what the car does, frame by frame
bpy.data.lights["Cabin_Light"].energy = 8.
CARKEYS = dict(headlights=[(1, 0), (212, 0), (232, 1), (600, 1)], taillights=[(1, 0), (212, 0), (232, 1), (600, 1)],
               door_left=[(1, 0), (293, 0), (352, 1), (531, 1), (580, 0)], display=[(1, 0), (388, 0), (402, 1), (600, 1)],
               rear_clip=[(1, 0), (437, 0), (496, 1), (529, 1), (584, 0)])
for k, v in CARKEYS.items(): ease(CT, '["%s"]' % k, v)
SC.frame_start, SC.frame_end, SC.render.fps = 1, 600, FPS; SC.render.use_motion_blur, SC.render.motion_blur_shutter = True, .5
SC.frame_set(1)
