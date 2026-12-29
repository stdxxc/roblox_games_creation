"""Кадры сцен вытаскивания глазами игрока.
python tools/blender/pull.py gardener_game.blend pull.json папка Вид [секунды через запятую|all] [высота]
pull.json пишет: lune run tests/pull.luau pull.json"""
import json, math, os, sys
import bpy
from mathutils import Matrix

blend, data, out, kind = sys.argv[1:5]
want = sys.argv[5] if len(sys.argv) > 5 else "all"
px = int(sys.argv[6]) if len(sys.argv) > 6 else 270
D = json.load(open(data))[kind]
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend))
s = bpy.context.scene
arm = bpy.data.objects["Rig"]
s.render.engine = "CYCLES"
s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces, s.cycles.transparent_max_bounces = 12, True, 3, 24
s.view_settings.view_transform = "AgX"
s.render.use_persistent_data = True
w = bpy.data.worlds.new("w")
s.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.016, 0.026, 1)
BODY = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # оси модели Blender -> тело в игре
WORLD = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # мир Roblox -> мир Blender


def M(c):
    return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))


hide = M(D["hide"])
mats = {}


def add(p):
    if p["sh"] == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.5)
    elif p["sh"] == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.5, depth=1, rotation=(0, math.pi / 2, 0))
        bpy.ops.object.transform_apply(rotation=True)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.data.transform(Matrix.Diagonal((*p["s"], 1)))
    k = tuple(round(x, 2) for x in p["c"])
    if k not in mats:
        m = bpy.data.materials.new("m")
        m.use_nodes = True
        t = m.node_tree
        b = t.nodes["Principled BSDF"]
        b.inputs["Roughness"].default_value = 0.85
        b.inputs["Base Color"].default_value = (*(x ** 2.2 for x in p["c"]), 1)
        geo, tr, mix = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeBsdfTransparent"), t.nodes.new("ShaderNodeMixShader")
        t.links.new(geo.outputs["Backfacing"], mix.inputs[0])  # изнутри детали Roblox не видны
        t.links.new(b.outputs[0], mix.inputs[1])
        t.links.new(tr.outputs[0], mix.inputs[2])
        t.links.new(mix.outputs[0], t.nodes["Material Output"].inputs[0])
        mats[k] = m
    o.data.materials.append(mats[k])
    o.matrix_world = WORLD @ M(p["cf"])
    return o


moving = []
for p in list(D["near"] or []) + list(D["extra"] or []):
    o = add(p)
    if p.get("g"):
        moving.append((o, p["g"], M(p["at"])))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
s.collection.objects.link(cam)
s.camera = cam
cam.data.sensor_fit, cam.data.angle, cam.data.clip_start = "VERTICAL", math.radians(70), 0.05
lamp = bpy.data.lights.new("t", "SPOT")
lamp.energy, lamp.spot_size, lamp.spot_blend, lamp.shadow_soft_size, lamp.color = 700, math.radians(75), 0.8, 0.1, (1, 0.87, 0.68)
torch = bpy.data.objects.new("t", lamp)
s.collection.objects.link(torch)
wide = bpy.data.objects.new("wide", bpy.data.lights.new("wide", "POINT"))  # мягкий отсвет фонарика
wide.data.energy, wide.data.shadow_soft_size = 25, 0.3
s.collection.objects.link(wide)
s.render.resolution_y, s.render.resolution_x = px, px * 16 // 9
frames = D["frames"]
pick = frames if want == "all" else [min(frames, key=lambda f: abs(f["t"] - float(t))) for t in want.split(",")]
for f in pick:
    c = WORLD @ M(f["cam"])
    cam.matrix_world = c
    torch.matrix_world = WORLD @ M(f["lamp"])
    torch.hide_render = wide.hide_render = f["dark"]
    wide.matrix_world = torch.matrix_world
    for o, g, at in moving:
        if g in f["move"]:
            o.matrix_world = WORLD @ hide @ M(f["move"][g]) @ at
    arm.matrix_world = WORLD @ M(f["base"]) @ BODY
    local = {n: M(m) for n, m in f["bones"].items()}
    for b in arm.data.bones:  # сдвиг кости относительно родителя: без пересчёта сцены на каждую
        p = b.parent
        rest = p.matrix_local.inverted() @ b.matrix_local if p else b.matrix_local
        now = local[p.name].inverted() @ local[b.name] if p else local[b.name]
        arm.pose.bones[b.name].matrix_basis = rest.inverted() @ now
    s.render.filepath = os.path.join(os.path.abspath(out), f"{kind}_{f['t']:.1f}.png")
    bpy.ops.render.render(write_still=True)
