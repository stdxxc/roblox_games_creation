"""Мир для сериала: карта и предметы из файла плейса, модели карты и Садовник со скелетом из tools/blender игры.
Нужны: PLACE=путь/LastGate.rbxlx, GAME=папка игры (src, tools), MODELS=папка с kit.blend и gardener_game.blend."""
import json, math, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from scene import *
import scene

PI = math.pi
GAME, MODELS = os.environ["GAME"], os.environ["MODELS"]
sys.path.insert(0, os.path.join(GAME, "tools", "blender"))
import anim

MAT = {"Wood": "wood", "WoodPlanks": "wood", "Fabric": "fabric", "Slate": "stone", "Marble": "stone", "Rock": "stone", "Metal": "metal", "CorrodedMetal": "metal",
       "LeafyGrass": "leafy", "Grass": "grass", "SmoothPlastic": "smooth", "Mud": "mud", "Glass": "glass", "Neon": "neon"}


def V3(*a):
    return Vector(a)


# ---------------------------------------------------------------- данные расстановки
def decor():
    s = open(os.path.join(GAME, "src/shared/DecorData.luau"), encoding="utf8").read()
    a, b, c = s.index("\titems = {"), s.index("\thidden = {"), s.index("\tsolids = {")
    items = []
    for key, rows in re.findall(r'\["([^"]+)"\] = "([^"]*)"', s[a:b]):
        mesh, mat, _, small = key.split()
        for row in rows.split(";"):
            v = row.split(","); n = [float(x) for x in v[:9]]; col = int(v[9], 16)
            m = Matrix.Translation(n[:3]) @ Matrix.Rotation(n[4], 4, "Y") @ Matrix.Rotation(n[3], 4, "X") @ Matrix.Rotation(n[5], 4, "Z")
            items.append((mesh, MAT.get(mat, "smooth"), m, n[6:9], tuple(((col >> k & 255) / 255) ** 2.2 for k in (16, 8, 0)), small == "1"))
    gone = {}
    for rows in re.findall(r'"([^"]*)"', s[b:c]):
        for row in rows.split(";"):
            v = [float(x) for x in row.split(",")]
            gone.setdefault((round(v[0]), round(v[1]), round(v[2])), []).append(v)
    return items, gone


def is_gone(gone, p):
    x, y, z = p.cf.translation; s = sum(p.size)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for v in gone.get((round(x) + dx, round(y) + dy, round(z) + dz), ()):
                    if abs(v[0] - x) < .08 and abs(v[1] - y) < .08 and abs(v[2] - z) < .08 and abs(v[3] - s) < .12:
                        return True
    return False


def kit_material(kind):
    """как material(kind), но цвет берётся у объекта, а рисунок — по месту в мире"""
    n = "kit_" + kind
    if n in bpy.data.materials:
        return bpy.data.materials[n]
    m = material(kind).copy(); m.name = n
    N, K = m.node_tree.nodes, m.node_tree.links
    info, geo = N.new("ShaderNodeObjectInfo"), N.new("ShaderNodeNewGeometry")
    for q in list(N):
        if q.type == "ATTRIBUTE":
            src = info.outputs["Color"] if q.attribute_name == "col" else geo.outputs["Position"]
            for l in list(q.outputs["Color"].links) + list(q.outputs["Vector"].links):
                K.new(src, l.to_socket)
    return m


_kit = {}


def kit():
    if not _kit:
        with bpy.data.libraries.load(os.path.join(MODELS, "kit.blend")) as (a, b):
            b.objects = list(a.objects)
        for o in b.objects:
            if o and o.type == "MESH":
                _kit[o.name] = o.data
    return _kit


class World:
    """near(центр, радиус) строит карту вокруг места съёмки"""
    cache = {}

    def __init__(self):
        for n in ("Map", "Extras", "Props"):
            if n not in self.cache:
                self.cache[n] = load(n)
        if "decor" not in self.cache:
            self.cache["decor"] = decor()

    def build(self, c, r, floor=None, skip=lambda p: False, leaves=0, grass=0, lamps=14, k=1., reg=None):
        """c — центр (x, z), r — радиус; floor — (y0, y1) для съёмки в доме"""
        items, gone = self.cache["decor"]
        c = Vector((c[0], 0, c[1]))

        def inside(v, big=0):
            return math.hypot(v[0] - c.x, v[2] - c.z) < r + big and (floor is None or floor[0] < v[1] < floor[1])
        P = self.cache["Map"] + [p for p in self.cache["Extras"]]
        def big(p): return max(p.size) / 2
        keep = lambda p: inside(p.cf.translation, big(p)) and p.name not in ("Hedge", "Solid", "Spot", "PromptPart", "Laid", "Fill", "Bucket") and not p.name.startswith("Scrap")
        build_map(P, keep, lambda p: skip(p) or is_gone(gone, p))
        me = kit()
        for mesh, kind, m, s, col, small in items:
            if not inside(m.translation, 14 if mesh.startswith(("Pine", "Tree")) else 4) or mesh not in me:
                continue
            o = bpy.data.objects.new("k", me[mesh])
            if not me[mesh].materials:
                me[mesh].materials.append(None)
            o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = kit_material(kind)
            o.color = (*col, 1)
            o.matrix_world = R2B @ m @ B2R @ Matrix.Diagonal((s[0], s[2], s[1], 1))
            bpy.context.scene.collection.objects.link(o)
        reg = reg or (lambda x: math.hypot(x[0] - c.x, x[2] - c.z) < r)
        if leaves:
            H = [p for p in P if p.name == "Hedge" and inside(p.cf.translation, big(p))]
            if H: scatter(H, reg, leaves, .32, "leaves")
        if grass:
            G = [p for p in P if p.name == "Ground"]
            scatter(G, reg, grass, .5, "grass", faces="top", upright=True)
        L = []
        for p in P:
            if p.lights and inside(p.cf.translation):
                L.append(((p.cf.translation - Vector((c.x, p.cf.translation.y, c.z))).length, p))
        L.sort(key=lambda q: q[0])
        self.lamps = map_lights([p for _, p in L[:lamps]], lambda p: True, k)
        for o in self.lamps:
            o.data["e0"] = o.data.energy
        return P


def part_mesh(ps, name, kind=None):
    """отдельный предмет из деталей, чтобы двигать"""
    g = {}
    for p in ps:
        g.setdefault(kind or KIND.get(p.mat, "smooth"), []).append((p.cf, p.size, p.color, shape_of(p)))
    return [make_mesh(f"{name}_{k}", v, material(k)) for k, v in g.items()]


def box(name, items, kind):
    """items: (центр, размер, цвет sRGB 0..255[, поворот Matrix])"""
    out = []
    for q in items:
        m = Matrix.Translation(q[0]) @ (q[3] if len(q) > 3 and q[3] is not None else Matrix())
        out.append((m, q[1], tuple((c / 255) ** 2.2 for c in q[2]), q[4] if len(q) > 4 else "box"))
    o = make_mesh(name, out, material(kind), False); o.matrix_world = R2B
    return o


def textured(name, path, w, h, rough=.8, emit=0.):
    """прямоугольник с картинкой: лежит в плоскости XY игры, лицом к -Z"""
    me = bpy.data.meshes.new(name)
    me.from_pydata([(w / 2, -h / 2, 0), (-w / 2, -h / 2, 0), (-w / 2, h / 2, 0), (w / 2, h / 2, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name="UV")
    for i, q in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = q
    m = bpy.data.materials.new(name); m.use_nodes = True
    N, K = m.node_tree.nodes, m.node_tree.links
    t = N.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(os.path.abspath(path), check_existing=True)
    b = N["Principled BSDF"]; K.new(t.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = rough
    if t.image.channels == 4:
        K.new(t.outputs[1], b.inputs["Alpha"])
    if emit:
        K.new(t.outputs[0], b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = emit
    me.materials.append(m)
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    return o


def put(o, m):
    """m — матрица в осях игры для предмета, построенного в своих осях"""
    for q in (o if isinstance(o, list) else [o]):
        q.matrix_world = R2B @ m


HIDE = Matrix.Translation((0, -500, 0))


# ---------------------------------------------------------------- позы, которых нет в anim.py (перенос из GardenerRig.luau)
def _pull(p, t, k, grab):
    A = anim.add
    A(p, ArmR=(-40 - 62 * k, 6 - 34 * k, 0), ForeR=(-52, 0, 0), HandR=(24, 0, 0), Shears=(26, 0, 0))
    anim.curl(p, "L", 34 if grab else -20, 40 if grab else 4)
    b = 8 + 12 * abs(math.sin(t * 11)) if grab else 16
    return A(p, BladeA=(0, b, 0), BladeB=(0, -b, 0))


def stun(t):
    p, w = anim.stance(t, .4), math.sin(t * 5.2)
    b = 16 * max(0, math.sin(t * 9))
    return anim.add(p, Spine1=(-8, 4 * w, 0), Spine2=(-6, 3 * w, 9 * math.sin(t * 3.1)), Head=(20, 8 * w, 12 * math.sin(t * 3.1)), ArmL=(-118, 14, 0), ForeL=(-92, 0, 30),
                    ArmR=(-34 + 22 * math.sin(t * 6.3), -24, 0), ForeR=(-30, 0, 0), BladeA=(0, b, 0), BladeB=(0, -b, 0))


def rise(t):
    p, u = anim.stance(t, 1.2), max(0, 1 - t / 2.2)
    return anim.add(p, Spine1=(26 * u, 0, 0), Spine2=(18 * u, 0, 8 * math.sin(t * 4) * u), Head=(-30 * u, 0, 0), ArmL=(-120 * u, -10, 0), ForeL=(-30 * u, 0, 0),
                    ArmR=(-96 * u, 10, 0), ForeR=(-26 * u, 0, 0))


def still(t):
    """стоит, как выключенный: голова упала на грудь"""
    p = anim.stance(0, 1.1)
    return anim.add(p, Head=(44, 0, 7), Neck=(12, 0, 0))


anim.ALL.update(stun=stun, rise=rise, still=still)


class Gardener:
    def __init__(self):
        with bpy.data.libraries.load(os.path.join(MODELS, "gardener_game.blend")) as (a, b):
            b.objects = [n for n in a.objects if n in ("Rig", "Gardener", "EyeL", "EyeR")]
        self.ob = {o.name.split(".")[0]: o for o in b.objects}
        for o in b.objects:
            bpy.context.scene.collection.objects.link(o)
        self.arm = self.ob["Rig"]
        self.eyes = [self.ob["EyeL"], self.ob["EyeR"]]
        for m in self.eyes[0].data.materials:
            self.glow = m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"]
        self.gaze = add_light("SPOT", (0, 0, 0), 500, (1, .9, .72), .1, (0, 0, -1), 50, .9, "gaze")
        self.face = add_light("POINT", (0, 0, 0), 0, (1, .82, .62), .25)
        self.park()

    def _place(self, m, gaze, glow):
        self.arm.matrix_world = m
        bpy.context.view_layer.update()
        h = self.arm.matrix_world @ self.arm.pose.bones["Head"].matrix @ self.arm.data.bones["Head"].matrix_local.inverted()
        self.head = h  # голова: оси модели (лицом к -Y), начало у ног
        self.eye_pos = [B2R @ (h @ Vector(c)) for c in ((-.289, -.771, 7.44), (.291, -.799, 7.457))]
        self.fwd = (h.to_3x3() @ Vector((0, -1, 0))).normalized()
        mid = (h @ Vector((0, -.785, 7.45)))
        self.mid = B2R @ mid
        q = self.fwd.to_track_quat("-Z", "Y").to_matrix().to_4x4()
        self.gaze.matrix_world = Matrix.Translation(mid + self.fwd * .5) @ q
        self.gaze.data.energy = 420 * gaze
        self.glow.default_value = 9 * glow
        for e in self.eyes:
            e.hide_render = glow < .02  # закрытые глаза — просто тёмные дыры
        self.on = glow
        self.face.data.energy = 0

    def pose(self, pos, yaw, act="stance", t=0., gaze=.6, glow=1., tweak=None, sink=0., tilt=0.):
        """pos — точка на полу, yaw как в игре: 0 смотрит в -Z, растёт против часовой"""
        if tweak:
            base = anim.ALL[act]
            anim.ALL["_"] = lambda q: anim.add(base(q), **tweak); act = "_"
        anim.apply(self.arm, act, t)
        lift = self.arm.location.z
        self._place(Matrix.Translation(R2B @ Vector(pos)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Translation((0, 0, lift - sink)), gaze, glow)

    def bones(self, base, bones, gaze=0., glow=1.):
        """поза из tests/pull.luau: матрицы костей и место тела (Matrix в осях игры)"""
        for b in self.arm.data.bones:
            p = b.parent
            rest = p.matrix_local.inverted() @ b.matrix_local if p else b.matrix_local
            now = bones[p.name].inverted() @ bones[b.name] if p else bones[b.name]
            pb = self.arm.pose.bones[b.name]; pb.rotation_mode = "QUATERNION"
            pb.matrix_basis = rest.inverted() @ now
        body = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        self._place(R2B @ base @ body, gaze, glow)

    def rest(self):
        for pb in self.arm.pose.bones:
            pb.matrix_basis = Matrix()

    def park(self):
        self.pose((0, -400, 0), 0, gaze=0)

    def lit(self, eye, k=1.):
        """подсветка лица для крупного плана: снизу-сбоку от камеры"""
        f = (Vector(eye) - self.mid).normalized(); r = f.cross(Vector((0, 1, 0))).normalized()
        self.face.matrix_world = Matrix.Translation(R2B @ (self.mid + f * 1.5 + r * .9 + Vector((0, -1., 0))))
        self.face.data.energy = 60 * k


# ---------------------------------------------------------------- игрок и семья: простые фигурки из блоков
def dude(name, shirt, pants, skin, hair=None, dress=False, k=1.):
    """стоит в начале координат, лицом к -Z, рост 5"""
    I = [((0, 3, 0), (2, 2, 1), shirt), ((-1.5, 3, 0), (.96, 2, .96), shirt), ((1.5, 3, 0), (.96, 2, .96), shirt), ((-1.5, 2.05, 0), (.9, .3, .9), skin), ((1.5, 2.05, 0), (.9, .3, .9), skin)]
    if dress:
        I += [((0, 1.5, 0), (2.3, 1.2, 1.4), shirt), ((0, .6, 0), (2.7, 1.2, 1.7), shirt)]
    else:
        I += [((-.5, 1, 0), (.97, 2, .97), pants), ((.5, 1, 0), (.97, 2, .97), pants)]
    I += [((0, 4.6, 0), (1.25, 1.2, 1.2), skin)]
    if hair:
        I += [((0, 5.15, .08), (1.4, .35, 1.4), hair), ((0, 4.7, .55), (1.4, 1.1 if not dress else 1.7, .35), hair)]
    I += [((x, 4.68, -.61), (.13, .2, .04), (24, 20, 20)) for x in (-.25, .25)] + [((0, 4.3, -.61), (.36, .06, .04), (60, 34, 30))]
    I = [(tuple(v * k for v in q[0]), tuple(v * k for v in q[1]), q[2]) for q in I]
    return box(name, I, "fabric")
