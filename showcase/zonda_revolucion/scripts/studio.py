"""Stage 7: empty white cube with softly rounded inner edges, large softbox along the car, two strips, rear kicker, black flags, cabin light."""
import math
import bmesh
from mathutils import Vector
SC = bpy.context.scene
ROOM, YC, RAD = 14.0, 1.39, .28                   # edge of the cube, its centre along the car, radius of the inner edges


def coll(n, parent=None):
    c = bpy.data.collections.new(n); (parent or SC.collection).children.link(c); return c


ST = coll("STUDIO"); C_ROOM, C_LIGHT, C_FLAG = coll("Studio_Room", ST), coll("Studio_Lights", ST), coll("Studio_Flags", ST)

# ---------------------------------------------------------------- room: one mesh, matte walls that turn into a lightly polished floor
bm = bmesh.new(); bmesh.ops.create_cube(bm, size=ROOM); bmesh.ops.bevel(bm, geom=list(bm.edges), offset=RAD, segments=14, profile=.5, affect="EDGES")
bmesh.ops.translate(bm, verts=bm.verts, vec=(0, YC, ROOM / 2)); bmesh.ops.reverse_faces(bm, faces=bm.faces)
me = bpy.data.meshes.new("Room_Cube"); bm.to_mesh(me); bm.free(); me.shade_smooth()
room = bpy.data.objects.new("Room_Cube", me); C_ROOM.objects.link(room)
wn = room.modifiers.new("wn", "WEIGHTED_NORMAL"); wn.keep_sharp = False; wn.weight = 100
m = bpy.data.materials.new("Room_White"); m.use_nodes = True; N, K = m.node_tree.nodes, m.node_tree.links; B_ = N["Principled BSDF"]
g = N.new("ShaderNodeNewGeometry"); sp = N.new("ShaderNodeSeparateXYZ"); K.new(g.outputs["Position"], sp.inputs[0])
rng = lambda a, b, c, d: (lambda q: (setattr(q, "interpolation_type", "SMOOTHSTEP"), [setattr(q.inputs[i], "default_value", v) for i, v in ((1, a), (2, b), (3, c), (4, d))], K.new(sp.outputs["Z"], q.inputs[0]), q.outputs[0])[-1])(N.new("ShaderNodeMapRange"))
B_.inputs["Base Color"].default_value = (.78, .785, .79, 1)
K.new(rng(.0, RAD, .29, .75), B_.inputs["Roughness"]); K.new(rng(.0, RAD, .50, .12), B_.inputs["Specular IOR Level"])
me.materials.append(m)


# ---------------------------------------------------------------- lights: seen in reflections, never by the camera itself or through the glass
def area(name, loc, target, sx, sy, watt, color=(1, 1, 1), spread=180, up="Y", soft=None):
    l = bpy.data.lights.new(name, "AREA"); l.shape, l.size, l.size_y, l.energy, l.color, l.spread = "RECTANGLE", sx, sy, watt, color, math.radians(spread)
    o = bpy.data.objects.new(name, l); C_LIGHT.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", up).to_euler(); o.visible_camera = o.visible_transmission = False
    if soft:                                       # diffusion cloth: brightness falls off towards the edges, so highlights on the paint end softly
        l.use_nodes = True; N, K = l.node_tree.nodes, l.node_tree.links; em = N["Emission"]; uv = N.new("ShaderNodeNewGeometry"); xy = N.new("ShaderNodeSeparateXYZ"); K.new(uv.outputs["Parametric"], xy.inputs[0]); fs = []
        for ax, k in zip("XY", soft):
            a = N.new("ShaderNodeMath"); a.operation = "PINGPONG"; a.inputs[1].default_value = .5; K.new(xy.outputs[ax], a.inputs[0])       # distance to the nearer edge, 0..0.5
            q = N.new("ShaderNodeMapRange"); q.interpolation_type = "SMOOTHERSTEP"; q.inputs[2].default_value = k; K.new(a.outputs[0], q.inputs[0]); fs.append(q.outputs[0])
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; K.new(fs[0], mu.inputs[0]); K.new(fs[1], mu.inputs[1]); K.new(mu.outputs[0], em.inputs["Strength"])
    return o


KEY = area("Softbox_Top", (0, YC, 3.7), (0, YC, 0), 1.9, 6.8, 470, soft=(.42, .16))
for s, L in ((1, "L"), (-1, "R")): area("Strip_" + L, (s * 4.6, YC, 1.75), (0, YC, .55), 7.4, .55, 210, (.96, .98, 1.0), soft=(.14, .40))
area("Rim_Rear", (0, YC + 6.2, 3.3), (0, 3.2, .7), 4.4, .9, 300, (1, .97, .93), soft=(.42, .42))
CAB = area("Cabin_Light", (0, 1.02, .965), (0, 1.02, 0), .55, .30, 5.0, (1, .95, .88)); CAB.visible_glossy = False
WASH = area("Ceiling_Bounce", (0, YC + 2.6, 5.2), (0, YC + 2.6, 14), 9, 7, 620); WASH.visible_glossy = False      # lifts the walls evenly through the ceiling

# ---------------------------------------------------------------- black flags: exist only for reflections on the car. Rays that start on the floor pass through them
fm = bpy.data.materials.new("Flag_Black"); fm.use_nodes = True; N, K = fm.node_tree.nodes, fm.node_tree.links; N.clear()
out, mx, tr, em = [N.new("ShaderNode" + k) for k in ("OutputMaterial", "MixShader", "BsdfTransparent", "Emission")]; em.inputs["Color"].default_value = (.004, .004, .0045, 1)
lp, ge = N.new("ShaderNodeLightPath"), N.new("ShaderNodeNewGeometry"); v1, v2 = N.new("ShaderNodeVectorMath"), N.new("ShaderNodeVectorMath"); v1.operation, v2.operation = "SCALE", "ADD"
K.new(ge.outputs["Incoming"], v1.inputs[0]); K.new(lp.outputs["Ray Length"], v1.inputs["Scale"]); K.new(v1.outputs[0], v2.inputs[0]); K.new(ge.outputs["Position"], v2.inputs[1])
sz = N.new("ShaderNodeSeparateXYZ"); K.new(v2.outputs[0], sz.inputs[0]); gt = N.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = .004; K.new(sz.outputs["Z"], gt.inputs[0])
K.new(gt.outputs[0], mx.inputs[0]); K.new(tr.outputs[0], mx.inputs[1]); K.new(em.outputs[0], mx.inputs[2]); K.new(mx.outputs[0], out.inputs["Surface"])


def flag(name, loc, target, w, h):
    me = bpy.data.meshes.new(name); me.from_pydata([(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)], [], [(0, 1, 2, 3)]); me.materials.append(fm)
    o = bpy.data.objects.new(name, me); C_FLAG.objects.link(o); o.location = loc; o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.visible_camera = o.visible_diffuse = o.visible_transmission = o.visible_shadow = o.visible_volume_scatter = False
    return o


for s, L in ((1, "L"), (-1, "R")):
    flag("Flag_Side_" + L, (s * 5.4, YC, 2.3), (0, YC, 2.3), 11.0, 4.5)
flag("Flag_Top", (0, YC, 4.9), (0, YC, 0), 10.4, 12.4)
flag("Flag_Front", (0, YC - 6.5, 2.3), (0, YC, 2.3), 9.0, 4.5); flag("Flag_Rear", (0, YC + 6.6, 2.3), (0, YC, 2.3), 9.0, 4.5)

# ---------------------------------------------------------------- scene
w = bpy.data.worlds.new("World_Black"); SC.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[1].default_value = 0
R_ = SC.render; R_.engine = "CYCLES"; R_.resolution_x, R_.resolution_y, R_.resolution_percentage, R_.fps = 1920, 1080, 100, 24
CY = SC.cycles; CY.samples, CY.use_denoising, CY.max_bounces, CY.diffuse_bounces, CY.glossy_bounces, CY.transmission_bounces, CY.transparent_max_bounces = 256, True, 10, 5, 5, 10, 16
CY.caustics_reflective = CY.caustics_refractive = False; CY.sample_clamp_indirect = 6
V_ = SC.view_settings; SC.display_settings.display_device = "sRGB"; V_.view_transform = "AgX"; V_.look = "AgX - Medium High Contrast"; V_.exposure = -.1
cam = bpy.data.objects.new("CAM_Preview", bpy.data.cameras.new("CAM_Preview")); ST.objects.link(cam); SC.camera = cam
cam.location = (3.9, -4.55, 1.35); cam.rotation_euler = (Vector((.05, .95, .50)) - cam.location).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = 42; cam.data.clip_start = .02
