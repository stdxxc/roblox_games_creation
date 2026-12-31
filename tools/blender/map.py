"""Виды карты: python tools/blender/map.py kit.blend папка old|new высота вид,вид,...
HUB=1 — виды сторожки. Берёт build/map.json и build/decor.json (у сторожки hub.json и hubdecor.json). Свет приблизительный: лампы карты, луна и слабое небо."""
import json, math, os, sys
import bpy
from mathutils import Matrix, Vector

blend, out, mode, px, want = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), sys.argv[5].split(",")
VIEWS = {  # откуда, куда
    "maze": ((0, 5.3, 57), (0, 5, 90)), "maze2": ((-35, 5.3, 69), (-52, 4.5, 69)), "plaza": ((-9, 5.5, 87), (1, 6, 99.5)), "bush": None,
    "front": ((9, 5.5, 43), (-6, 11, 20)), "facade": ((-94, 13, 40), (0, 13, 20)), "grave": ((-88, 5.5, -13), (-123, 3, -33)), "grave2": ((-98, 6, -16), (-116, 3.5, -40)),
    "garden": ((72, 6, -10), (100, 2, -38)), "shed": ((104, 5.5, -14), (112, 3, -36)), "green": ((116, 6.2, 5.4), (115, 4, 26)), "back": ((-40, 7, -62), (12, 8, -30)),
    "tomb": ((-115.5, 6, 23), (-125, 2.5, 25)), "gate": ((3, 5.5, 150), (0, 8, 168)), "wall": ((90, 6, 38), (128, 5, 41)), "top": ((0, 235, -100), (0, 0, 28)),
    "living": ((-14, 6.3, 8), (-31, 3.5, 16)), "dining": ((-14, 6.3, -4), (-28, 3.5, -14)), "library": ((15, 6.3, 21), (32, 4.5, 8)), "bed": ((-17, 19.3, 9), (-34, 15.5, 21)),
    "attic": ((-8, 32.3, 4), (-20, 29.5, 12)), "bath": ((18, 19.5, -8), (32, 15, -20)), "kids": ((-15, 19.5, -4), (-32, 16, -20)), "hall": ((5, 6.3, 19), (6, 5, -8)),
    "billiard": ((-38, 6.5, 3), (-55, 3.5, 15)), "service": ((-37.5, 6.5, -5), (-55, 5, -18)), "study": ((38, 6.5, 13), (58, 3.5, 13)), "workshop": ((38, 6.5, -4), (54, 3.5, -16)),
    "ball": ((0, 6.3, -26), (0, 4, -46)), "ball2": ((-19, 6.3, -50), (12, 4, -32)), "gallery": ((-62, 19.5, 2), (-42, 18, 18)), "sewing": ((-38, 19.5, -14), (-56, 16, -5)), "ward": ((38, 19.5, 6), (56, 16, 20)), "archive": ((62, 19.5, -8), (44, 16, -18)),
    "servant": ((-38, 32.3, 0), (-58, 29, 7)), "atticeast": ((37.5, 32.3, 3), (58, 29, 6)), "chapel": ((-118, 6, -58), (-133, 10, -76)), "chapelin": ((-132, 6, -71.5), (-132, 4, -92)),
    "sign": ((17, 5.5, 33), (11.5, 6, 38)), "burrow": ((72, 5.5, -11), (79, 0.3, -9)), "newgrave": ((-93, 5.5, -23), (-97, 1.5, -13)), "bell": ((-130, 5.5, -80), (-136, 4, -74)), "box": ((-22, 18.5, -4), (-26.4, 16, -9.6)),
    "frame": ((-45, 19, 12), (-43.4, 18.5, 20)), "flowers": ((116.5, 6, 3), (121, 1.5, 8)), "well": ((79, 6, 10), (85, 4, 18)), "angel": ((3.5, 5, 107), (0, 3, 100)), "desk": ((49, 6.5, 9), (53, 4, 13.6)),
    "orchard": ((-66, 6, -64), (-104, 4, -90)), "linen": ((-4, 6, -61), (3, 4.5, -90)), "pond": ((68, 6, -66), (90, 1, -88)), "gazebo": ((58, 6, -66), (46, 4, -86)), "barn": ((126, 6, -79.5), (126, 3, -97)), "yardback": ((0, 60, -150), (0, 0, -40)),
}
HUB = os.environ.get("HUB")
if HUB:
    VIEWS = {k: tuple((x, y + 1, z - 1400) for x, y, z in v) for k, v in {
        "spawn": ((0, 5.5, -14.5), (0, 6, 10)), "left": ((-4, 5.5, -9), (-18, 5.5, 8)), "right": ((4, 5.5, -9), (18, 5.5, 4)), "back": ((0, 5.5, 8), (0, 5.5, -22)),
        "corner": ((-3, 5.5, -4), (-22, 3, -20)), "duo": ((-6, 5.5, 4), (-11, 6, 17)), "party": ((10, 5.5, 2), (20, 6, 10)), "top": ((0, 60, -30), (0, 0, 2)), "crates": ((4, 5.5, -6), (20, 3.5, -20)),
    }.items()} | {"bush": ()}
data = json.load(open("build/hub.json" if HUB else "build/map.json"))
deco = json.load(open("build/hubdecor.json" if HUB else "build/decor.json"))
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend))
s = bpy.context.scene
W = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def M(c):
    return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))


kit = {o.name: o.data for o in bpy.data.objects if o.type == "MESH"}
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
mats = {}


def mat(c, t, neon, leafy=False):
    k = (*(round(x, 2) for x in c), round(t, 1), neon, leafy)
    if k in mats:
        return mats[k]
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    col = (*(x ** 2.2 for x in c), 1)
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = 0.85
    b.inputs["Alpha"].default_value = 1 - t
    if neon:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = 6 if t < 0.5 else 0
    if leafy:  # рисунок листвы, как у материала LeafyGrass
        n, g = m.node_tree.nodes.new("ShaderNodeTexVoronoi"), m.node_tree.nodes.new("ShaderNodeNewGeometry")
        n.inputs["Scale"].default_value = 9
        r = m.node_tree.nodes.new("ShaderNodeMix")
        r.data_type = "RGBA"
        r.inputs[6].default_value = tuple(x * 0.35 for x in col[:3]) + (1,)
        r.inputs[7].default_value = tuple(min(1, x * 1.7) for x in col[:3]) + (1,)
        sep = m.node_tree.nodes.new("ShaderNodeSeparateColor")
        m.node_tree.links.new(g.outputs["Position"], n.inputs["Vector"])
        m.node_tree.links.new(n.outputs["Color"], sep.inputs[0])
        m.node_tree.links.new(sep.outputs[0], r.inputs[0])
        m.node_tree.links.new(r.outputs[2], b.inputs["Base Color"])
    mats[k] = m
    return m


SCENE = os.environ.get("SCENE")  # кадры из укрытий: lune run tests/hideout.luau файл
base = {}
for sh in ("Block", "Ball", "Cylinder", "Wedge"):
    if sh == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=0.5)
    elif sh == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.5, depth=1, rotation=(0, math.pi / 2, 0))
        bpy.ops.object.transform_apply(rotation=True)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    if sh == "Wedge":
        for v in o.data.vertices:
            if v.co.y > 0 and v.co.z > 0:  # скат падает к переднему краю (-Z игры)
                v.co.z = -0.5
    base[sh] = o.data
    o.data.materials.append(None)
    for c in list(o.users_collection):
        c.objects.unlink(o)


def inst(me, m, material):
    o = bpy.data.objects.new("i", me)
    if not me.materials:
        me.materials.append(None)
    o.material_slots[0].link = "OBJECT"
    o.material_slots[0].material = material
    o.matrix_world = m
    s.collection.objects.link(o)
    return o


def key(p):
    return tuple(round(v * 4) for v in p)


gone = {}
if mode == "new":
    for h in deco["hidden"]:
        gone.setdefault(key(h[:3]), []).append(h)
lost = 0
for p in data["parts"]:
    c = p["cf"]
    if p["t"] > 0.97 or p.get("n") in ("MoonPatch", "Solid") or mode == "new" and p.get("n") == "Hedge":
        continue
    if mode == "new" and any(sum(abs(a - b) for a, b in zip(h, (*c[:3], sum(p["s"])))) < 0.1 for h in gone.get(key(c[:3]), [])):
        lost += 1
        continue
    leafy = p.get("n") in ("Hedge", "Leaves", "Ground")
    inst(base[p["sh"]], W @ M(c) @ W.inverted() @ Matrix.Diagonal((p["s"][0], p["s"][2], p["s"][1], 1)), mat(p["c"], p["t"], p["neon"], leafy))
items = []
if mode == "new":
    for d in deco["items"]:
        a = d["s"]
        items.append(inst(kit[d["mesh"]], W @ M(d["cf"]) @ W.inverted() @ Matrix.Diagonal((a[0], a[2], a[1], 1)), mat(d["c"], 0, False, d["mesh"].startswith(("Hedge", "Clump", "Bush", "Pine")))))
print(mode, "спрятано", lost)
lamps = [(Vector((W @ M(p["cf"])).translation), p["l"]) for p in data["parts"] if p.get("l")]
s.render.engine = "CYCLES"
s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces, s.cycles.transparent_max_bounces = 16, True, 3, 12
s.render.use_persistent_data = True
s.view_settings.view_transform = "AgX"
s.view_settings.exposure = float(os.environ.get("EXPO", "0.6"))
w = bpy.data.worlds.new("w")
s.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.065, 0.1, 1)
sun = bpy.data.objects.new("moon", bpy.data.lights.new("moon", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 0.22, (0.6, 0.75, 1), 0.05
sun.rotation_euler = (1.05, 0.0, 0.7)
s.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
s.collection.objects.link(cam)
s.camera = cam
cam.data.sensor_fit, cam.data.angle, cam.data.clip_start, cam.data.clip_end = "VERTICAL", math.radians(70), 0.1, 900
torch = bpy.data.objects.new("torch", bpy.data.lights.new("torch", "SPOT"))
torch.data.energy, torch.data.spot_size, torch.data.spot_blend, torch.data.color, torch.data.shadow_soft_size = 1700, math.radians(80), 1.0, (1, 0.87, 0.68), 0.1
s.collection.objects.link(torch)
s.render.resolution_y, s.render.resolution_x = px, px * 16 // 9
if VIEWS["bush"] is None:
    b = next(d for d in data["dens"] if d["kind"] == "Bush")
    m = M(b["cf"])
    a, c = m @ Vector((2.5, 5.3, -9)), m @ Vector((0, 2.4, 0))
    VIEWS["bush"] = (tuple(a), tuple(c))
for i, d in enumerate(data["dens"]):  # из укрытия наружу: Closet0, Barrel1, ... ; снаружи на него: toCloset0
    y, z = {"Closet": (5.2, -1.7), "Bed": (1.0, -3.6), "Barrel": (4.6, -2.2), "Bush": (3.6, -2), "Tomb": (3, -2.6)}[d["kind"]]
    m = M(d["cf"])
    VIEWS[d["kind"] + str(i)] = (tuple(m @ Vector((0, y, z))), tuple(m @ Vector((0.6, y - 0.6, z - 6))))
    VIEWS["to" + d["kind"] + str(i)] = (tuple(m @ Vector((2.6, 5.5, -7.5))), tuple(m @ Vector((0, 3, 0))))
live, scenes = [], {}
if SCENE:
    scenes = {f["name"]: f for f in json.load(open(SCENE))}
    want = [n for n in scenes if any(n.startswith(w) for w in want)]


def culled(m):  # изнутри детали Roblox не видны
    m = m.copy()
    t = m.node_tree
    end = t.nodes["Material Output"].inputs[0]
    geo, tr, mix = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeBsdfTransparent"), t.nodes.new("ShaderNodeMixShader")
    t.links.new(geo.outputs["Backfacing"], mix.inputs[0])
    t.links.new(end.links[0].from_socket, mix.inputs[1])
    t.links.new(tr.outputs[0], mix.inputs[2])
    t.links.new(mix.outputs[0], end)
    return m


homes = {}
for v in want:
    f = scenes.get(v)
    if f:
        cam.matrix_world = W @ M(f["cam"])
        a = cam.matrix_world.translation.copy()
        b = cam.matrix_world @ Vector((0, 0, -10))
    else:
        a, b = (W @ Vector(q) for q in VIEWS[v])
        cam.matrix_world = Matrix.LocRotScale(a, (b - a).to_track_quat("-Z", "Y"), None)
    torch.matrix_world = cam.matrix_world @ Matrix.Translation((0.5, -0.5, 0))
    torch.hide_render = v == "top" or bool(f and f["inside"])
    for o in live:
        bpy.data.objects.remove(o)
    live = []
    for p, l in sorted(lamps, key=lambda q: (q[0] - (a * 0.6 + b * 0.4)).length)[:14 if v != "top" else 60]:
        cone = len(l) > 5 and l[5]
        o = bpy.data.objects.new("l", bpy.data.lights.new("l", "SPOT" if cone else "POINT"))
        o.data.energy, o.data.color, o.data.shadow_soft_size = l[1] * l[0] * 34, l[2:5], 0.25
        o.location = p + Vector((0, 0, -0.9 if cone else 0.5))
        if cone:
            o.data.spot_size, o.data.spot_blend = math.radians(cone), 0.35
        s.collection.objects.link(o)
        live.append(o)
    if f:
        for i, (o, m) in homes.items():
            o.matrix_world, o.hide_render = m, False
        for m in f["moved"]:
            o = items[m["i"]]
            if m["i"] not in homes:
                homes[m["i"]] = (o, o.matrix_world.copy())
                o.material_slots[0].material = culled(o.material_slots[0].material)
            o.hide_render = not m.get("cf")
            if m.get("cf"):
                k = homes[m["i"]][1].to_scale()
                o.matrix_world = W @ M(m["cf"]) @ W.inverted() @ Matrix.Diagonal((*k, 1))
        for e in f["extras"]:
            leafy = bool(e.get("mesh"))
            k = e["k"] if leafy else e["s"]
            live.append(inst(kit[e["mesh"]] if leafy else base[e["sh"]], W @ M(e["cf"]) @ W.inverted() @ Matrix.Diagonal((k[0], k[2], k[1], 1)), mat(e["c"], 0, False, leafy)))
        if f["inside"]:
            o = bpy.data.objects.new("l", bpy.data.lights.new("l", "POINT"))
            o.data.energy, o.data.color, o.data.shadow_soft_size = f["glow"] * 5 * 6, (0.75, 0.77, 0.82), 0.2
            o.location = a + Vector((0, 0, -0.5))
            s.collection.objects.link(o)
            live.append(o)
    s.render.filepath = os.path.join(os.path.abspath(out), f"{v}_{mode}.png")
    bpy.ops.render.render(write_still=True)
