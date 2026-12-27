"""Карта и Садовник из assets/*.rbxmx в Blender. Координаты Roblox (x, y, z) -> Blender (x, -z, y)."""
import math, random, os
import xml.etree.ElementTree as ET
import numpy as np
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PLACE = os.environ.get("PLACE")  # путь к .rbxlx, если рядом нет папки assets
R2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
B2R = R2B.inverted()

KIND = {272: "smooth", 288: "neon", 512: "wood", 528: "wood", 784: "stone", 800: "stone", 816: "stone", 848: "stone",
        880: "stone", 1040: "metal", 1088: "metal", 1280: "grass", 1284: "leafy", 1312: "fabric", 1344: "mud", 1568: "glass"}


class Part:
    __slots__ = ("path", "name", "cls", "cf", "size", "color", "mat", "tr", "shape", "lights")


def _props(item):
    d = {}
    ps = item.find("Properties")
    if ps is not None:
        for p in ps:
            d[p.get("name")] = [float(v.text) for v in p] if p.tag in ("CoordinateFrame", "Vector3", "Color3") else p.text
    return d


def cf_matrix(c):
    return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))


_place = None


def load(name):
    out = []

    def walk(item, path):
        d = _props(item)
        n = d.get("Name", "")
        if "CFrame" in d and "size" in d:
            p = Part()
            p.path, p.name, p.cls = path, n, item.get("class")
            p.cf, p.size = cf_matrix(d["CFrame"]), d["size"]
            c = int(d.get("Color3uint8") or 0)
            p.color = tuple(((c >> s & 255) / 255) ** 2.2 for s in (16, 8, 0))
            p.mat, p.tr = int(d.get("Material") or 272), float(d.get("Transparency") or 0)
            p.shape = d.get("shape")
            p.lights = [(ch.get("class"), _props(ch)) for ch in item.findall("Item") if "Light" in ch.get("class")]
            out.append(p)
        for ch in item.findall("Item"):
            walk(ch, path + "/" + n)

    if PLACE:
        global _place
        _place = _place or ET.parse(PLACE).getroot()
        items = [i for i in _place.iter("Item") if i.get("class") == "Folder" and _props(i).get("Name") == name][:1]
    else:
        items = ET.parse(os.path.join(ROOT, "assets", name + ".rbxmx")).getroot().findall("Item")
    for it in items:
        walk(it, "")
    return out


# ---------------------------------------------------------------- геометрия
BOX_V = [(-.5, -.5, -.5), (.5, -.5, -.5), (.5, .5, -.5), (-.5, .5, -.5), (-.5, -.5, .5), (.5, -.5, .5), (.5, .5, .5), (-.5, .5, .5)]
BOX_F = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)]
WED_V = [(-.5, -.5, -.5), (.5, -.5, -.5), (.5, -.5, .5), (-.5, -.5, .5), (-.5, .5, .5), (.5, .5, .5)]
WED_F = [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)]


def _cyl(n=20):
    v = [(s, .5 * math.cos(2 * math.pi * i / n), .5 * math.sin(2 * math.pi * i / n)) for s in (-.5, .5) for i in range(n)]
    f = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
    return v, f


def _ball(u=20, w=12):
    v = [(0, .5, 0)]
    for j in range(1, w):
        a = math.pi * j / w
        v += [(.5 * math.sin(a) * math.cos(2 * math.pi * i / u), .5 * math.cos(a), .5 * math.sin(a) * math.sin(2 * math.pi * i / u)) for i in range(u)]
    v.append((0, -.5, 0))
    f = [(0, 1 + (i + 1) % u, 1 + i) for i in range(u)]
    for j in range(w - 2):
        a, b = 1 + j * u, 1 + (j + 1) * u
        f += [(a + i, a + (i + 1) % u, b + (i + 1) % u, b + i) for i in range(u)]
    e, a = len(v) - 1, 1 + (w - 2) * u
    f += [(a + i, a + (i + 1) % u, e) for i in range(u)]
    return v, f


SHAPES = {"box": (BOX_V, BOX_F), "wedge": (WED_V, WED_F), "cyl": _cyl(), "ball": _ball()}


def shape_of(p):
    return "wedge" if p.cls == "WedgePart" else {"2": "cyl", "0": "ball"}.get(p.shape, "box")


def make_mesh(name, items, mat, to_blender=True):
    """items: (matrix, size, color, shape). Один меш с цветом и локальными координатами в атрибутах."""
    V, F, C, L = [], [], [], []
    rng = random.Random(name)
    for m, s, col, sh in items:
        v, f = SHAPES[sh]
        off = len(V)
        mm = (R2B @ m) if to_blender else m
        o = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
        order = sorted(range(3), key=lambda k: -s[k])  # волокно вдоль длинной стороны
        k = rng.uniform(0.86, 1.12)
        for q in v:
            loc = Vector((q[0] * s[0], q[1] * s[1], q[2] * s[2]))
            V.append(mm @ loc)
            L.append((loc[order[0]] + o[0], loc[order[1]] + o[1], loc[order[2]] + o[2]))
            C.append((col[0] * k, col[1] * k, col[2] * k, 1))
        F += [tuple(off + i for i in q) for q in f]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in V], [], F)
    a = me.attributes.new("col", "FLOAT_COLOR", "POINT"); a.data.foreach_set("color", np.array(C, "f").ravel())
    a = me.attributes.new("lc", "FLOAT_VECTOR", "POINT"); a.data.foreach_set("vector", np.array(L, "f").ravel())
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------- материалы
def material(kind):
    m = bpy.data.materials.get(kind)
    if m:
        return m
    m = bpy.data.materials.new(kind)
    m.use_nodes = True
    N, K = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]
    col = N.new("ShaderNodeAttribute"); col.attribute_name = "col"
    if kind == "leaf":
        K.new(col.outputs["Color"], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = .55
        return m
    if kind == "neon":
        b.inputs["Base Color"].default_value = (0, 0, 0, 1)
        K.new(col.outputs["Color"], b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = 6
        return m
    lc = N.new("ShaderNodeAttribute"); lc.attribute_name = "lc"
    mp = N.new("ShaderNodeMapping"); K.new(lc.outputs["Vector"], mp.inputs["Vector"])
    nz = N.new("ShaderNodeTexNoise"); K.new(mp.outputs["Vector"], nz.inputs["Vector"])
    scale, detail, lo, hi, rough, bump, metal = {
        "wood": ((.35, 5, 5), 5, .45, 1.5, .55, .35, 0), "fabric": ((3, 3, 3), 6, .7, 1.25, .95, .4, 0),
        "stone": ((1.1, 1.1, 1.1), 7, .5, 1.4, .75, .6, 0), "metal": ((1.6, 1.6, 1.6), 6, .4, 1.6, .42, .3, .55),
        "grass": ((1.3, 1.3, 1.3), 7, .45, 1.5, .8, .8, 0), "leafy": ((2.2, 2.2, 2.2), 5, .3, 1.6, .7, 1, 0),
        "mud": ((1, 1, 1), 6, .5, 1.4, .45, .7, 0), "smooth": ((1, 1, 1), 3, .92, 1.06, .5, .05, 0),
        "glass": ((.5, .5, .5), 2, .9, 1.1, .08, .02, 0), "leaf": ((.4, .4, .4), 2, .6, 1.4, .5, 0, 0)}[kind]
    mp.inputs["Scale"].default_value = scale
    nz.inputs["Scale"].default_value = 1; nz.inputs["Detail"].default_value = min(detail, 3); nz.inputs["Roughness"].default_value = .62
    r = N.new("ShaderNodeMapRange"); r.inputs["From Min"].default_value = .3; r.inputs["From Max"].default_value = .7
    r.inputs["To Min"].default_value = lo; r.inputs["To Max"].default_value = hi
    K.new(nz.outputs["Fac"], r.inputs["Value"])
    mul = N.new("ShaderNodeVectorMath"); mul.operation = "SCALE"
    K.new(col.outputs["Color"], mul.inputs[0]); K.new(r.outputs["Result"], mul.inputs["Scale"])
    K.new(mul.outputs["Vector"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if bump:
        bp = N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = bump; bp.inputs["Distance"].default_value = .12
        K.new(nz.outputs["Fac"], bp.inputs["Height"]); K.new(bp.outputs["Normal"], b.inputs["Normal"])
    if kind == "glass":
        b.inputs["Alpha"].default_value = .55
    return m


# ---------------------------------------------------------------- карта
SKIP = ("BakedShadows", "RainZones", "HideSpots", "KeySpots", "GardenSpots")


def build_map(parts, keep, skip=lambda p: False):
    groups = {}
    for p in parts:
        if p.tr > .9 or p.name in ("MoonPatch", "Barrier") or any(s in p.path for s in SKIP) or skip(p) or not keep(p):
            continue
        groups.setdefault(KIND.get(p.mat, "smooth"), []).append((p.cf, p.size, p.color, shape_of(p)))
    return {k: make_mesh("map_" + k, v, material(k)) for k, v in groups.items()}


def add_light(kind, pos, power, color, radius=.15, target=None, angle=60, blend=.5, name="L"):
    d = bpy.data.lights.new(name, kind)
    d.energy, d.color = power, color
    if kind != "SUN":
        d.shadow_soft_size = radius
    if kind == "SPOT":
        d.spot_size, d.spot_blend = math.radians(angle), blend
    o = bpy.data.objects.new(name, d)
    bpy.context.scene.collection.objects.link(o)
    o.matrix_world = look(pos, target) if target is not None else Matrix.Translation(R2B @ Vector(pos))
    return o


def look(pos, target, roll=0):
    """Матрица камеры или прожектора в Blender: обе смотрят вдоль -Z."""
    p, t = R2B @ Vector(pos), R2B @ Vector(target)
    q = (t - p).to_track_quat("-Z", "Y")
    return Matrix.Translation(p) @ q.to_matrix().to_4x4() @ Matrix.Rotation(roll, 4, "Z")


def map_lights(parts, keep, k=1.0):
    out = []
    for p in parts:
        if keep(p):
            for cls, d in p.lights:
                if cls == "PointLight":
                    c = tuple(max(0, v) ** 2.2 for v in d.get("Color", [1, .7, .4]))
                    out.append(add_light("POINT", p.cf.translation, float(d.get("Brightness", 1)) * float(d.get("Range", 16)) * 6 * k, c, .25))
    return out


def scatter(parts, keep, density, size, name, seed=1, faces="sides", tint=(1, 1, 1), upright=False):
    """Листья на изгороди или трава на земле: четырёхугольники поверх граней деталей."""
    rng = np.random.default_rng(seed)
    V, C = [], []
    for p in parts:
        m = np.array(p.cf); s = p.size
        for ax in range(3):
            for sg in (-1, 1):
                n = m[:3, ax] * sg
                if (faces == "sides" and n[1] < -.5) or (faces == "top" and n[1] < .5):
                    continue
                u, w = [k for k in range(3) if k != ax]
                cnt = rng.poisson(s[u] * s[w] * density)
                if not cnt:
                    continue
                q = np.zeros((cnt, 3)); q[:, ax] = sg * s[ax] / 2
                q[:, u] = rng.uniform(-.5, .5, cnt) * s[u]; q[:, w] = rng.uniform(-.5, .5, cnt) * s[w]
                pos = q @ m[:3, :3].T + m[:3, 3]
                ok = np.array([keep(x) for x in pos]); pos = pos[ok]; cnt = len(pos)
                if not cnt:
                    continue
                sz = rng.uniform(.6, 1.3, (cnt, 1)) * size
                if upright:
                    a = rng.uniform(0, 6.28, cnt); side = np.stack([np.cos(a), a * 0, np.sin(a)], 1) * sz * .13
                    tip = np.stack([rng.normal(0, .3, cnt), np.ones(cnt), rng.normal(0, .3, cnt)], 1) * sz
                    quad = np.stack([pos - side, pos + side, pos + side * .25 + tip, pos - side * .25 + tip], 1)
                else:
                    pos = pos + n * rng.uniform(-.05, .4, (cnt, 1))
                    a = rng.normal(size=(cnt, 3)) + n * .5; a /= np.linalg.norm(a, axis=1, keepdims=True)
                    b = np.cross(a, rng.normal(size=(cnt, 3))); b /= np.linalg.norm(b, axis=1, keepdims=True)
                    c = np.cross(a, b)
                    quad = np.stack([pos - b * sz, pos + c * sz * .5, pos + b * sz, pos - c * sz * .5], 1)
                V.append(quad)
                k = rng.uniform(.5, 1.7, (cnt, 1)) * np.array(p.color) * np.array(tint)
                k[rng.random(cnt) < .035] = (.16, .06, .015)  # редкие жухлые листья
                C.append(np.repeat(k, 4, 0))
    V = np.concatenate(V); C = np.concatenate(C); n = len(V)
    v = V.reshape(-1, 3); v = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], np.arange(n * 4).reshape(-1, 4))
    a = me.attributes.new("col", "FLOAT_COLOR", "POINT"); a.data.foreach_set("color", np.concatenate([C, np.ones((n * 4, 1))], 1).astype("f").ravel())
    a = me.attributes.new("lc", "FLOAT_VECTOR", "POINT"); a.data.foreach_set("vector", v.astype("f").ravel())
    me.materials.append(material("leaf"))
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------- Садовник
def angles(x, y, z):
    return Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(z, 4, "Z")


class Gardener:
    """Те же суставы и походка, что в src/client/GardenerView.luau."""

    def __init__(self):
        self.limbs, self.joints = {}, {}
        ps = [p for p in load("Props") if "/Gardener/" in p.path]
        for p in ps:
            if p.name == "Joint":
                self.joints[p.path.split("/")[-1]] = p.cf
        self.eyes = []
        for limb, j in self.joints.items():
            inv, groups = j.inverted(), {}
            for p in ps:
                if p.path.split("/")[-1] == limb and p.name not in ("Joint", "Gaze") and p.tr < .9:
                    k = "neon" if p.name == "Eye" else KIND.get(p.mat, "smooth")
                    groups.setdefault(k, []).append((inv @ p.cf, p.size, p.color, shape_of(p)))
                    if p.name == "Eye":
                        self.eyes.append((inv @ p.cf).translation)
            self.limbs[limb] = [make_mesh(f"g_{limb}_{k}", v, material(k), False) for k, v in groups.items()]
        self.gaze = add_light("SPOT", (0, 0, 0), 900, (.86, .93, 1), .1, (0, 0, -1), 52, .8, "gaze")

    def pose(self, pos, facing, phase=0, walk=0., lean=-.1, arm_l=0., arm_r=0., head=(0, 0, 0), roll=0., gaze=1.):
        """pos: точка на полу; facing: угол, 0 = смотрит в -Z, растёт против часовой."""
        s = math.sin(phase)
        base = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(facing, 4, "Y")
        torso = Matrix.Translation((0, abs(math.cos(phase)) * .22 * walk, 0)) @ angles(lean, 0, s * .05 * walk + roll)
        jt = Matrix.Translation((0, 4, 0)); jti = jt.inverted()
        P = {"LegL": angles(s * .62 * walk, 0, 0), "LegR": angles(-s * .62 * walk, 0, 0), "Torso": torso}
        up = {"Head": angles(-lean * .7 + head[0], head[1], head[2]), "ArmL": angles(-s * .45 * walk + arm_l, 0, -.06),
              "ArmR": angles(s * .35 * walk + arm_r, 0, .06)}
        for limb, obs in self.limbs.items():
            j = self.joints[limb]
            m = base @ (jt @ torso @ jti @ j @ up[limb] if limb in up else j @ P[limb])
            if limb == "Head":
                self.head = m
            for o in obs:
                o.matrix_world = R2B @ m
        self.eye_pos = [m_ @ e for m_ in (self.head,) for e in self.eyes]
        mid = (self.eye_pos[0] + self.eye_pos[1]) / 2
        fwd = (self.head.to_3x3() @ Vector((0, 0, -1))).normalized()
        self.gaze.matrix_world = look(mid + fwd * .5, mid + fwd * 10 + Vector((0, -1.5, 0)))
        self.gaze.data.energy = 900 * gaze


# ---------------------------------------------------------------- рендер
def setup(w=540, h=960, samples=8, fov=70, sky=(.012, .02, .045)):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
    c = sc.cycles
    c.samples, c.use_adaptive_sampling, c.use_denoising = samples, False, True
    c.denoiser, c.denoising_input_passes = "OPENIMAGEDENOISE", "RGB_ALBEDO_NORMAL"
    c.denoising_quality, c.denoising_prefilter = "BALANCED", "FAST"
    c.max_bounces, c.diffuse_bounces, c.glossy_bounces, c.transparent_max_bounces = 1, 1, 1, 4
    c.sample_clamp_indirect, c.sample_clamp_direct = 2, 0
    c.caustics_reflective = c.caustics_refractive = False
    c.use_light_tree = False
    sc.render.use_persistent_data = True
    sc.view_layers[0].use_pass_z = True
    sc.view_settings.view_transform = "Raw"
    sc.render.image_settings.media_type = "MULTI_LAYER_IMAGE"
    sc.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
    sc.render.image_settings.color_depth, sc.render.image_settings.exr_codec = "16", "ZIP"
    wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True
    wd.node_tree.nodes["Background"].inputs[0].default_value = (*sky, 1)
    cd = bpy.data.cameras.new("cam"); cd.sensor_fit = "VERTICAL"; cd.angle_y = math.radians(fov); cd.clip_start = .02; cd.clip_end = 600
    cam = bpy.data.objects.new("cam", cd); sc.collection.objects.link(cam); sc.camera = cam
    return cam


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def use_gpu():
    pr = bpy.context.preferences.addons["cycles"].preferences
    for t in ("OPTIX", "CUDA"):
        try:
            pr.compute_device_type = t; pr.refresh_devices()
            if any(d.type == t for d in pr.devices):
                for d in pr.devices:
                    d.use = d.type == t
                bpy.context.scene.cycles.device = "GPU"; bpy.context.scene.cycles.denoising_use_gpu = True
                return t
        except TypeError:
            pass
    return "CPU"
