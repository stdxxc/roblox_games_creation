"""Картинки значков достижений: python tools/blender/badges.py gardener.blend kit.blend папка пикселей лучей Id,Id,...|all
Пишет папка/Id.png с прозрачным фоном; фон и ободок добавляет tools/badge_post.py. Всё важное — внутри круга: Roblox обрезает углы."""
import math, os, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim

garden, kitfile, out, px, spp, want = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]), sys.argv[6]
pi, sin, cos = math.pi, math.sin, math.cos
V = Vector


def lin(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c] + [1]


def mat(name, a, b=None, rough=.7, metal=0, scale=6, bump=.25, glow=0, glass=False, stretch=(1, 1, 1)):
    """два цвета пятнами шума и такой же рельеф"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]
    p.inputs["Roughness"].default_value, p.inputs["Metallic"].default_value = rough, metal
    if glow:
        p.inputs["Emission Color"].default_value, p.inputs["Emission Strength"].default_value = lin(a), glow
    if glass:
        p.inputs["Transmission Weight"].default_value = .55
    t, mp, x = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeMapping"), n.new("ShaderNodeTexNoise")
    mp.inputs["Scale"].default_value = stretch
    x.inputs["Scale"].default_value, x.inputs["Detail"].default_value = scale, 8
    r = n.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = .36, .66
    r.color_ramp.elements[0].color, r.color_ramp.elements[1].color = lin(b or a), lin(a)
    u = n.new("ShaderNodeBump")
    u.inputs["Strength"].default_value, u.inputs["Distance"].default_value = bump, .06
    l.new(t.outputs["Object"], mp.inputs[0]); l.new(mp.outputs[0], x.inputs["Vector"]); l.new(x.outputs[0], r.inputs[0]); l.new(r.outputs[0], p.inputs["Base Color"])
    l.new(x.outputs[0], u.inputs["Height"]); l.new(u.outputs[0], p.inputs["Normal"])
    return m


def mats():
    return dict(
        rust=mat("b_rust", "8a5234", "3a2a24", .75, .35, 5, .5), iron=mat("b_iron", "6e7276", "2c2e32", .45, .8, 4, .3), brass=mat("b_brass", "c79a4a", "6a4a22", .35, .9, 4, .25),
        wood=mat("b_wood", "8a5f3c", "4a3020", .7, 0, 3, .4, stretch=(1, 1, .16)), dark=mat("b_dark", "3c2a20", "1e1612", .7, 0, 3, .4), paper=mat("b_paper", "e2d3a8", "bfa873", .9, 0, 2.5, .15),
        ink=mat("b_ink", "2a2422", rough=.9), red=mat("b_red", "a3221c", "6e1512", .8), petal=mat("b_petal", "f2eee4", "d2cdbf", .8), stem=mat("b_stem", "5c7a40", "33482a", .8),
        soil=mat("b_soil", "7a553a", "3c281c", .95, 0, 4, .9), wax=mat("b_wax", "eadfc2", "cbb98f", .55, 0, 3, .1), flame=mat("b_flame", "ffb347", glow=9), core=mat("b_core", "ffe9b0", glow=16),
        glass=mat("b_glass", "8fd07c", "5c9a58", .12, 0, 2, .05, glass=True), steel=mat("b_steel", "c4c8cc", "7c8288", .28, .9, 5, .15), stone=mat("b_stone", "8d8f90", "55585a", .9, 0, 4, .6),
        rope=mat("b_rope", "b89a66", "7a6038", .95, 0, 14, .6), pump=mat("b_pump", "e07a24", "a04a18", .6, 0, 3, .3), skin=mat("b_skin", "d3b08c", "b08a68", .8), can=mat("b_can", "7f948c", "46554f", .4, .7, 5, .3),
        sack=mat("b_sack", "a88a5c", "6f5636", .95, 0, 12, .6), blue=mat("b_blue", "3f5568", "26343f", .9), green=mat("b_green", "42604a", "28382c", .9), gilt=mat("b_gilt", "d8a850", "8a5e24", .5, .2, 5, .3), black=mat("b_black", "0b0a0a", rough=.9),
    )


def obj(me, m=None, loc=(0, 0, 0), rot=(0, 0, 0), size=(1, 1, 1), smooth=True):
    o = bpy.data.objects.new("b", me)
    bpy.context.scene.collection.objects.link(o)
    o.location, o.rotation_euler, o.scale = loc, [math.radians(a) for a in rot], size if hasattr(size, "__len__") else (size,) * 3
    if m:
        me.materials.clear(); me.materials.append(m)
    if smooth:
        for f in me.polygons:
            f.use_smooth = True
    return o


def mesh(fn):
    b = bmesh.new(); fn(b); me = bpy.data.meshes.new("b"); b.to_mesh(me); b.free()
    return me


def box(m, loc, size, rot=(0, 0, 0), bevel=.04):
    me = mesh(lambda b: (bmesh.ops.create_cube(b, size=1), bmesh.ops.scale(b, vec=size, verts=b.verts)))
    o = obj(me, m, loc, rot, smooth=False)
    if bevel:
        d = o.modifiers.new("v", "BEVEL"); d.width, d.segments = bevel, 3
    return o


def ball(m, loc, size, rot=(0, 0, 0)):
    return obj(mesh(lambda b: bmesh.ops.create_uvsphere(b, u_segments=40, v_segments=24, radius=1)), m, loc, rot, size)


def lathe(m, prof, loc=(0, 0, 0), rot=(0, 0, 0), n=64):
    """тело вращения вокруг Z по списку (радиус, высота)"""
    v = [(r * cos(2 * pi * j / n), r * sin(2 * pi * j / n), z) for r, z in prof for j in range(n)]
    f = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(prof) - 1) for j in range(n)]
    me = bpy.data.meshes.new("b"); me.from_pydata(v, [], f)
    o = obj(me, m, loc, rot)
    d = o.modifiers.new("e", "EDGE_SPLIT"); d.split_angle = math.radians(40)
    return o


def rod(m, pts, r, closed=False):
    """трубка через точки"""
    c = bpy.data.curves.new("b", "CURVE"); c.dimensions, c.bevel_depth, c.bevel_resolution, c.use_fill_caps = "3D", r, 6, True
    s = c.splines.new("POLY"); s.points.add(len(pts) - 1); s.use_cyclic_u = closed
    for p, q in zip(s.points, pts):
        p.co = (*q, 1)
    c.materials.append(m)
    o = bpy.data.objects.new("b", c); bpy.context.scene.collection.objects.link(o)
    return o


def arc(cx, cz, r, a, b, y=0, n=40):
    return [(cx + r * cos(math.radians(a + (b - a) * i / n)), y, cz + r * sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


def group(objs, loc=(0, 0, 0), rot=(0, 0, 0), size=1):
    e = bpy.data.objects.new("g", None); bpy.context.scene.collection.objects.link(e)
    for o in objs:
        o.parent = e
    e.location, e.rotation_euler, e.scale = loc, [math.radians(a) for a in rot], (size,) * 3
    return e


def new(fn):
    """собирает всё, что создано внутри fn, в список"""
    old = set(bpy.data.objects); fn()
    return [o for o in bpy.data.objects if o not in old and o.parent is None]


def light(kind, loc, power, color, size=2, to=(0, 0, 0)):
    d = bpy.data.lights.new("b", kind); d.energy, d.color = power, lin(color)[:3]
    if kind == "AREA":
        d.size = size
    else:
        d.shadow_soft_size = size
    o = bpy.data.objects.new("b", d); bpy.context.scene.collection.objects.link(o)
    o.location = loc; o.rotation_euler = (V(to) - V(loc)).to_track_quat("-Z", "Y").to_euler()


def kit(name, m):
    if name not in bpy.data.meshes:
        with bpy.data.libraries.load(kitfile) as (a, b):
            b.meshes = [name] if name in a.meshes else []
            b.objects = [] if name in a.meshes else [name]
    me = (bpy.data.meshes.get(name) or bpy.data.objects[name].data).copy()
    lo = [min(v.co[i] for v in me.vertices) for i in range(3)]; hi = [max(v.co[i] for v in me.vertices) for i in range(3)]
    k = 2 / max(h - l for h, l in zip(hi, lo))
    for v in me.vertices:
        v.co = [(v.co[i] - (hi[i] + lo[i]) / 2) * k for i in range(3)]
    return obj(me, m)


# ---------------------------------------------------------------- Садовник
def pose(name, t, more=None):
    arm = bpy.data.objects["Rig"]
    if more:
        base = anim.ALL[name]; anim.ALL["_"] = lambda u: anim.add(base(u), **more); name = "_"
    anim.apply(arm, name, t)


def frozen(name, keep=None):
    """застывшая копия детали Садовника в текущей позе; keep — какие грани оставить"""
    o = bpy.data.objects[name]
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(o.matrix_world)
    if keep:
        b = bmesh.new(); b.from_mesh(me)
        bmesh.ops.delete(b, geom=[f for f in b.faces if not keep(f, me.materials[f.material_index].name)], context="FACES")
        b.to_mesh(me); b.free()
    return me


def centre(me, size):
    lo = [min(v.co[i] for v in me.vertices) for i in range(3)]; hi = [max(v.co[i] for v in me.vertices) for i in range(3)]
    k = size / max(h - l for h, l in zip(hi, lo))
    for v in me.vertices:
        v.co = [(v.co[i] - (hi[i] + lo[i]) / 2) * k for i in range(3)]
    return me


def shears(m, size=2.4, opened=16):
    pose("stance", 0, dict(BladeA=(0, opened, 0), BladeB=(0, -opened, 0)))
    arm = bpy.data.objects["Rig"].pose.bones["Shears"]
    me = frozen("Shears")
    me.transform((bpy.data.objects["Rig"].matrix_world @ arm.matrix).inverted())
    d = [max(v.co[i] for v in me.vertices) - min(v.co[i] for v in me.vertices) for i in range(3)]
    y, x, z = sorted(range(3), key=lambda i: d[i])  # длинной стороной вверх, раскрытием к зрителю
    for v in me.vertices:
        v.co = (v.co[x], v.co[y], v.co[z])
    for i, x in enumerate(me.materials):
        me.materials[i] = m["steel"] if x.name.startswith("steel") else m["rust"]
    return obj(centre(me, size), smooth=False)


def hat(size=2):
    pose("stance", 0)
    return obj(centre(frozen("Body", lambda f, m: m in ("felt", "petal") or m.startswith("leather") and f.calc_center_median().z > 7.3), size))


def figure(show=True):
    for n in ("Body", "EyeL", "EyeR", "Shears"):
        bpy.data.objects[n].hide_render = not show


# ---------------------------------------------------------------- детали
def flower(m, x, z, h, y=0, r=.24, lean=0):
    top = V((x + lean, y, z + h))
    rod(m["stem"], [(x, y, z), (x + lean * .35, y, z + h * .5), top], .026)
    for i in range(7):
        a = 2 * pi * i / 7
        ball(m["petal"], top + V((cos(a) * r * .62, -.02, sin(a) * r * .62)), (r * .46, r * .16, r * .27), (0, -math.degrees(a), 0))
    ball(m["brass"], top + V((0, -.06, 0)), (r * .24, r * .16, r * .24))


def candle(m, x, z, h, y=0, r=.2):
    lathe(m["wax"], [(0, 0), (r * 1.05, 0), (r, h * .6), (r * .95, h - .04), (r * .7, h - .09), (0, h - .1)], (x, y, z))
    for a, l in ((200, .3), (290, .5), (340, .22)):
        ball(m["wax"], (x + cos(math.radians(a)) * r * .95, y + sin(math.radians(a)) * r * .95, z + h - l * .6), (.045, .045, l * .6))
    rod(m["black"], [(x, y, z + h - .1), (x + .01, y, z + h + .07)], .014)
    lathe(m["flame"], [(0, 0), (.05, .03), (.085, .11), (.06, .22), (.025, .33), (0, .4)], (x, y, z + h + .03))
    light("POINT", (x, y - .32, z + h + .22), 9, "ffb060", .08)


def key(m, metal="brass"):
    k = m[metal]
    rod(k, arc(0, .72, .34, 0, 360), .085, True)
    rod(k, [(0, 0, .38), (0, 0, -1.02)], .08)
    ball(k, (0, 0, .34), (.13, .13, .08)); ball(k, (0, 0, .2), (.11, .11, .05))
    box(k, (.2, 0, -.86), (.34, .1, .15)); box(k, (.16, 0, -.62), (.26, .1, .13)); box(k, (.29, 0, -.75), (.12, .1, .36))


def sheet(m, w=1.5, h=2, loc=(0, 0, 0), rot=(0, 0, 0), lines=7, seed=1, skip=(), curl=.1):
    rnd = random.Random(seed); n = 14
    def z(x, y): return curl * (abs(x / w * 2) ** 3 * .8 + (y / h * 2) ** 2 * .5) + .015 * sin(x * 5 + seed) * cos(y * 4)
    def make():
        v = [((i / n - .5) * w, -z((i / n - .5) * w, (j / n - .5) * h), (j / n - .5) * h) for j in range(n + 1) for i in range(n + 1)]
        me = bpy.data.meshes.new("b"); me.from_pydata(v, [], [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(n) for i in range(n)])
        obj(me, m["paper"]).modifiers.new("s", "SOLIDIFY").thickness = .02
        for k in range(lines):
            if k in skip:
                continue
            y = h * (.36 - .72 * k / max(1, lines - 1)); a = -.38 * w; b = w * (.38 if rnd.random() < .7 else rnd.uniform(0, .25))
            p = [(x, -z(x, y) - .022, y + .035 * sin(x * 31 + k * 2) * rnd.uniform(.4, 1)) for x in [a + (b - a) * i / 46 for i in range(47)]]
            rod(m["ink"], p, .02)
    return group(new(make), loc, rot)


# ---------------------------------------------------------------- значки
def Out1(m):  # створки калитки приоткрыты, за ними рассвет
    for s in (-1, 1):
        def leaf():
            for i in range(4):
                h = 1.42 + .12 * i if s < 0 else 1.42 + .12 * i
                x = .1 + i * .21
                hh = 1.05 + .32 * (1 - i / 3) ** 1.2
                rod(m["iron"], [(x, 0, -1), (x, 0, hh - .1)], .035)
                lathe(m["iron"], [(0, -.02), (.065, .02), (.03, .1), (0, .24)], (x, 0, hh - .1), n=24)
            rod(m["iron"], [(.02, 0, -.85), (.82, 0, -.85)], .045); rod(m["iron"], [(.02, 0, .1), (.82, 0, .1)], .045); rod(m["iron"], [(.02, 0, .62), (.82, 0, .62)], .035)
            rod(m["iron"], [(.8, 0, -1.05), (.8, 0, .98)], .06)
        g = new(leaf)
        for o in g:
            o.location.x -= .85
        group(g, (s * 1.0, 0, 0), (0, 0, -34 if s > 0 else 180 + 34), .86)
        box(m["stone"], (s * 1.2, .1, -.1), (.34, .4, 2.1)); box(m["stone"], (s * 1.2, .1, 1.02), (.46, .52, .16))
        ball(m["stone"], (s * 1.2, .1, 1.24), .17)
    box(m["stone"], (0, .3, -1.1), (3, 1.6, .14))


def Out3(m):  # открытый замок с ключом
    def lock():
        box(m["rust"], (0, 0, -.42), (1.5, .5, 1.25), bevel=.16)
        box(m["iron"], (0, -.27, -.42), (1.2, .05, .95), bevel=.02)
        rod(m["iron"], [(-.48, 0, -.1), (-.48, 0, .52)] + arc(0, .52, .48, 180, 0) + [(.48, 0, .36)], .12)
        for x in (-.52, .52):
            for z in (-.8, -.04):
                ball(m["brass"], (x, -.3, z), (.06, .05, .06))
        ball(m["black"], (0, -.29, -.32), (.13, .03, .13)); box(m["black"], (0, -.29, -.52), (.1, .04, .3), bevel=.01)
    g = new(lock)
    for o in g:
        if o.type == "CURVE":
            o.location.z += .3
    group(g, (-.14, 0, -.12), (0, -8, 14), .82)
    group(new(lambda: key(m)), (.6, -.75, -.3), (0, 30, 0), .62)


def Out4(m):  # ножницы воткнуты в землю
    o = shears(m, 2.35, 9); o.location, o.rotation_euler = (0, 0, .1), (0, math.radians(188), 0)
    mound(m, -1.05, 1.0, .42)


def mound(m, z, w, h, seed=3, n=70):
    r = random.Random(seed)
    ball(m["soil"], (0, 0, z), (w, w * .7, h))
    for _ in range(n):
        a, k = r.uniform(0, 2 * pi), r.uniform(.2, 1) ** .5
        s = r.uniform(.05, .15)
        ball(m["soil"], (cos(a) * w * k, sin(a) * w * .7 * k, z + h * math.sqrt(max(0, 1 - k * k)) * .95), (s, s, s * .8), (r.uniform(0, 90),) * 3)


def Out5(m):  # тыква в его шляпе
    p = kit("Pumpkin", m["pump"]); p.location, p.scale = (0, 0, -.42), (.92, .92, .8)
    h = hat(2.2); h.location, h.rotation_euler = (.02, -.05, .42), (math.radians(-6), math.radians(-9), math.radians(-12))
    for s in (-1, 1):
        box(m["black"], (s * .32, -.88, -.28), (.32, .14, .13), (0, s * -26, s * 16), .02)
    rod(m["black"], [(-.42, -.84, -.62), (-.25, -.93, -.71), (-.08, -.96, -.62), (.1, -.96, -.72), (.26, -.93, -.62), (.42, -.84, -.69)], .045)


def Clean(m):  # лезвия раскрыты, а цветок цел
    o = shears(m, 2.3, 40); o.location = (0, .1, -.12)
    flower(m, 0, -1.0, 1.5, -.2, .34); cam((0, -9, .4), (0, 0, -.06), 1.56)
    for s in (-1, 1):
        ball(m["stem"], (s * .2, -.3, -.5 + s * .12), (.24, .03, .09), (0, -s * 35, 0))


def Fast(m):  # карманные часы: красным — восемь минут
    lathe(m["brass"], [(0, -.14), (.9, -.14), (1.0, -.06), (1.02, .04), (.95, .12), (.88, .1), (.86, .05), (0, .05)], (0, 0, -.18), (90, 0, 0), 96)
    lathe(m["paper"], [(0, 0), (.86, 0)], (0, -.06, -.18), (90, 0, 0), 96)
    me = bpy.data.meshes.new("b"); n = 20
    me.from_pydata([(0, 0, 0)] + [(sin(2 * pi * 8 / 60 * i / n) * .8, 0, cos(2 * pi * 8 / 60 * i / n) * .8) for i in range(n + 1)], [], [(0, i + 1, i + 2) for i in range(n)])
    obj(me, m["red"], (0, -.075, -.18), smooth=False)
    for i in range(12):
        a = 2 * pi * i / 12
        box(m["ink"], (sin(a) * .7, -.085, -.18 + cos(a) * .7), (.05 if i % 3 else .08, .02, .13 if i % 3 else .2), (0, math.degrees(a), 0), 0)
    a = 2 * pi * 8 / 60
    rod(m["ink"], [(0, -.12, -.18), (sin(a) * .66, -.12, -.18 + cos(a) * .66)], .032); rod(m["ink"], [(0, -.12, -.18), (0, -.12, .24)], .045)
    ball(m["brass"], (0, -.13, -.18), .07); cam((0, -9, .6), (0, 0, .08), 1.52)
    lathe(m["brass"], [(0, 0), (.1, 0), (.1, .1), (.16, .12), (.16, .24), (0, .26)], (0, 0, .82)); rod(m["brass"], arc(0, 1.13, .19, 0, 360), .04, True)


def Party(m):  # свечи отряда из сторожки
    lathe(m["iron"], [(0, 0), (1.12, 0), (1.18, .06), (1.1, .1), (0, .1)], (0, 0, -1.0), n=80)
    for x, y, h in ((-.78, 0, 1.0), (-.27, -.3, 1.3), (.28, -.1, 1.55), (.78, -.25, 1.12)):
        candle(m, x, -.92, h, y, .21)


def Reader(m):  # раскрытые записки и свеча
    sheet(m, 1.35, 1.75, (-.42, .25, .08), (0, 14, 0), 7, 2)
    sheet(m, 1.35, 1.75, (.22, .0, -.08), (0, -9, 0), 7, 5)
    candle(m, .8, -1.0, .85, -.5, .19); cam((0, -9, .9), (0, 0, 0), 1.48)


def Secret(m):  # между строк проступает ключ
    sheet(m, 1.7, 2.2, (0, 0, 0), (0, 5, 0), 9, 7, (3, 4, 5))
    g = new(lambda: key(dict(m, brass=m["red"])))
    group(g, (-.05, -.09, .0), (0, 95, 0), .62); cam((0, -9, .6), (0, 0, 0), 1.5)


def Archive(m):  # пачка, перевязанная бечёвкой, с печатью
    r = random.Random(4)
    for i in range(9):
        o = box(m["paper"], (r.uniform(-.05, .05), .5 - i * .075, r.uniform(-.04, .04)), (1.62, .05, 2.05), (0, r.uniform(-5, 5), 0), .012)
    sheet(m, 1.6, 2.02, (0, -.2, 0), (0, 2, 0), 8, 9, curl=.03)
    for p in ([(-.86, 0, .1), (.86, 0, .02)], [(.02, 0, -1.08), (-.02, 0, 1.08)]):
        a, b = p
        rod(m["rope"], [(a[0], .55, a[2]), (a[0], -.29, a[2]), (b[0], -.29, b[2]), (b[0], .55, b[2])], .04)
    lathe(m["red"], [(0, 0), (.36, 0), (.38, .05), (.3, .09), (.24, .06), (0, .07)], (0, -.3, .06), (90, 0, 0), 28)
    e = [o for o in new(lambda: key(dict(m, brass=m["red"])))]
    group(e, (0, -.38, .04), (0, 0, 0), .2); cam((0, -9, .6), (0, 0, 0), 1.5)


def Flowers(m):  # букет у деревянного креста
    box(m["wood"], (0, .3, .1), (.28, .2, 2.2)); box(m["wood"], (0, .22, .5), (1.4, .18, .27), (0, 2, 0))
    mound(m, -1.05, 1.15, .4)
    for x, h, l, y in ((-.12, 1.0, -.45, -.5), (.1, 1.05, .42, -.48), (0, 1.25, -.08, -.55), (-.06, .72, -.22, -.72), (.08, .76, .22, -.74)):
        flower(m, x, -.82, h, y, .27, l)
    lathe(m["glass"], [(0, 0), (.26, 0), (.27, .4), (.24, .5)], (0, -.55, -.88))


def Portrait(m):  # семья из четырёх обрывков; у одного вместо лица мешок
    for i, (x, z) in enumerate(((-.42, .5), (.42, .5), (-.42, -.5), (.42, -.5))):
        r = (3, -4, -3, 4)[i]
        def piece():
            box(m["dark"], (0, 0, 0), (.8, .05, .96), bevel=.01)
            ball(m["sack"] if i == 1 else m["skin"], (0, -.06, .1), (.2, .07, .26))
            ball(m[("blue", "black", "red", "green")[i]], (0, -.04, -.33), (.34, .06, .2))
            if i == 1:
                for s in (-1, 1):
                    ball(m["black"], (s * .08, -.13, .15), (.05, .02, .05))
                rod(m["black"], [(-.12, -.12, -.01), (.12, -.12, -.01)], .012)
                for k in range(5):
                    rod(m["black"], [(-.1 + k * .05, -.125, -.05), (-.1 + k * .05, -.125, .03)], .008)
            else:
                for s in (-1, 1):
                    ball(m["black"], (s * .075, -.125, .1), (.024, .02, .03))
                rod(m["black"], [(-.05, -.12, -.03), (.05, -.12, -.03)], .01)
                ball(m[("ink", "ink", "rust", "wood")[i]], (0, -.045, .27), (.225, .085, .13))
        group(new(piece), (x + (.02 if x > 0 else -.02), -.02 * i, z), (0, r, 0))
    for x in (-1, 1):
        box(m["gilt"], (x * .98, 0, 0), (.2, .22, 2.4), bevel=.06)
        box(m["gilt"], (0, 0, x * 1.12), (2.16, .22, .2), bevel=.06)
    cam((0, -9, .5), (0, 0, 0), 1.62)


def Errands(m):  # лейка с цветком
    o = kit("Can", m["can"]); o.scale, o.location, o.rotation_euler = (1.12,) * 3, (0, 0, -.15), (0, 0, math.radians(CAN))
    flower(m, .42, .0, .85, .1, .34, -.12); flower(m, .36, .0, .5, 0, .27, -.62)


CAN = 90


def Bell(m):
    def bell():
        lathe(m["brass"], [(0, .86), (.2, .86), (.38, .76), (.48, .5), (.54, .1), (.66, -.3), (.88, -.58), (.94, -.68), (.86, -.7), (.7, -.6), (.5, -.2), (.4, .4), (0, .6)], n=96)
        for z, r in ((-.42, .76), (.42, .5)):
            rod(m["brass"], [(r * cos(2 * pi * i / 60), r * sin(2 * pi * i / 60), z) for i in range(60)], .025, True)
        rod(m["iron"], [(0, 0, .3), (0, 0, -.7)], .05); ball(m["iron"], (0, 0, -.8), .19)
        rod(m["iron"], arc(0, 1.0, .16, 0, 360), .06, True)
    group(new(bell), (0, 0, .0), (0, 17, 0), 1.05)
    box(m["wood"], (0, .1, 1.22), (2.0, .26, .26)); cam((0, -9, .7), (0, 0, .08), 1.46)


def Bottle(m):  # бутылка разбивается
    def b():
        lathe(m["glass"], [(0, -.9), (.36, -.9), (.4, -.84), (.4, .1), (.34, .32), (.16, .55), (.14, .95), (.19, .97), (.19, 1.07), (.12, 1.08)], n=48)
        lathe(m["paper"], [(.408, -.6), (.408, -.05)], n=48)
        lathe(m["wood"], [(0, .9), (.11, .9), (.12, 1.16), (0, 1.17)], n=24)
    group(new(b), (.12, 0, .12), (0, 38, 0), .98)
    r = random.Random(6)
    for i in range(16):
        a, d = math.radians(r.uniform(150, 300)), r.uniform(.85, 1.3)
        s = r.uniform(.08, .2)
        me = bpy.data.meshes.new("b"); me.from_pydata([(-s, 0, -s * .5), (s * .8, 0, -s * .3), (r.uniform(-.3, .3) * s, 0, s * 1.2)], [], [(0, 1, 2)])
        o = obj(me, m["glass"], (cos(a) * d * .95, r.uniform(-.4, .2), sin(a) * d * .85), (r.uniform(-50, 50), r.uniform(0, 360), r.uniform(-40, 40)), smooth=False)
        o.modifiers.new("s", "SOLIDIFY").thickness = .035


def Flash(m):  # вспышка ему в лицо
    figure(); pose("stance", .4, dict(Spine1=(-12, 0, 0), Spine2=(-14, 0, 6), Head=(6, 12, 4), ArmL=(-62, -34, 0), ForeL=(-88, 0, 0), HandL=(-16, 0, 0)))
    face(1.8, (.3, .1))


def Burrows(m):  # засыпанная нора и лопата
    mound(m, -.95, 1.2, .62, 5, 110)
    def sp():
        rod(m["wood"], [(0, 0, -.2), (0, 0, 1.35)], .065); rod(m["wood"], [(-.24, 0, 1.38), (.24, 0, 1.38)], .07)
        me = bpy.data.meshes.new("b"); w = .34
        me.from_pydata([(-w, 0, -.2), (w, 0, -.2), (w, 0, -.75), (w * .6, 0, -1.0), (0, 0, -1.12), (-w * .6, 0, -1.0), (-w, 0, -.75)], [], [(0, 1, 2, 3, 4, 5, 6)])
        o = obj(me, m["steel"], smooth=False); o.modifiers.new("s", "SOLIDIFY").thickness = .05
        lathe(m["steel"], [(.1, -.4), (.1, -.1), (.075, .05)], n=20)
    group(new(sp), (.12, -.35, .12), (0, 14, 12), .92); cam((0, -9, .9), (0, 0, .12), 1.55)


def Loom(m):  # он за щелями шкафа
    figure(); pose("stance", .3, dict(Spine1=(-9, 0, 0), Spine2=(-10, 0, 0), Head=(10, 7, 0)))
    h = face(1.25, (0, 0))
    for i in range(-4, 5):
        box(m["wood"], (h.x, h.y - 2.4, h.z + .16 + i * .47), (4, .1, .2), (24, 0, 0), .02)
    box(m["dark"], (h.x + 1.0, h.y - 2.5, h.z), (.3, .14, 5)); box(m["dark"], (h.x - 1.0, h.y - 2.5, h.z), (.3, .14, 5))


# ---------------------------------------------------------------- съёмка
HEAD = V((0, 0, 0))


def Canvas(m):  # групповой портрет для рамы в игре: по одному лицу в каждой четверти. Краску и разрывы добавляет tools/portrait.py
    hair, grey, suit, wine, sky, linen, dim = (mat(*q) for q in (("c_hair", "4a3424", "2a1c14", .6, 0, 9, .8, 0, False, (1, 1, .2)), ("c_grey", "8a8076", "5c544c", .6, 0, 9, .8, 0, False, (1, 1, .2)),
        ("c_suit", "4c505a", "33363e", .9), ("c_wine", "8a3a34", "5c2420", .85), ("c_sky", "8ea6b4", "66808e", .85), ("c_linen", "eee6d2", "cfc4aa", .9), ("c_dim", "3a2820", "281a16", .9)))
    skin = mat("c_skin", "e2bd9a", "cc9f7c", .75, 0, 3, .08)
    def blend(mt, objs, v=.035):  # сливает детали в одну гладкую форму
        b = bmesh.new(); dg = bpy.context.evaluated_depsgraph_get()
        for o in objs:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world); b.from_mesh(me); bpy.data.objects.remove(o)
        me = bpy.data.meshes.new("b"); b.to_mesh(me); b.free(); o = obj(me, mt)
        r = o.modifiers.new("r", "REMESH"); r.mode, r.voxel_size, r.use_smooth_shade = "VOXEL", v, True
        s = o.modifiers.new("s", "SMOOTH"); s.factor, s.iterations = .5, 14
        return o
    def person(x, y, z, k, cloth, hr, kind):
        def one():
            w = 1.1 if kind == "man" else .94
            h = [ball(skin, (0, 0, .06), (.47, .5, .56)), ball(skin, (0, -.07, -.27), (.35 * w, .4, .34)), rod(skin, [(0, .05, -1.1), (0, .02, -.3)], .2 * w), rod(skin, [(0, -.47, .1), (0, -.57, -.09)], .07), ball(skin, (0, -.55, -.12), (.1, .09, .075))]
            bpy.context.view_layer.update(); blend(skin, h)
            for s in (-1, 1):
                ball(dim, (s * .185, -.43, .1), (.12, .07, .085)); ball(m["petal"], (s * .185, -.475, .1), (.075, .035, .045)); ball(m["black"], (s * .185, -.505, .1), (.036, .02, .042))
                rod(hr, [(s * .09, -.5, .215), (s * .19, -.5, .25), (s * .29, -.44, .22)], .02); ball(skin, (s * .47, .02, 0), (.05, .09, .13))
            rod(m["red"] if kind != "man" else dim, [(-.11, -.44, -.335), (0, -.475, -.33), (.11, -.44, -.335)], .022)
            g = .92 if kind == "man" else .74 if kind == "lady" else .66
            h = [ball(cloth, (0, .05, -1.62), (.78 * g, .45, .82)), ball(cloth, (0, .05, -2.7), (.86 * g, .5, 1.3))]
            for s in (-1, 1): h += [ball(cloth, (s * .72 * g, .06, -1.2), (.34, .33, .33)), rod(cloth, [(s * .2 * g, .06, -.98), (s * .72 * g, .06, -1.14), (s * 1.02 * g, 0, -2), (s * 1.0 * g, -.1, -3)], .25)]
            bpy.context.view_layer.update(); blend(cloth, h, .05)
            if kind == "man":
                ball(hr, (0, .1, .24), (.5, .5, .46)); ball(hr, (-.16, -.2, .5), (.3, .28, .16), (0, -14, 0))
                for s in (-1, 1):
                    ball(hr, (s * .1, -.52, -.24), (.13, .05, .05), (0, s * 16, 0)); box(linen, (s * .15, -.32, -.78), (.26, .06, .2), (0, s * 32, 0), .02)
                    box(suit, (s * .2, -.4, -1.2), (.22, .05, .9), (-8, s * 17, 0), .02)
                box(linen, (0, -.33, -1.15), (.34, .1, .8), (-8, 0, 0), .02); box(m["black"], (0, -.42, -.9), (.3, .08, .1), bevel=.03); ball(m["black"], (0, -.44, -.9), (.05, .05, .05))
            elif kind == "lady":
                ball(hr, (0, .12, .2), (.54, .5, .5)); ball(hr, (0, .1, .74), (.27, .27, .22))
                for s in (-1, 1): ball(hr, (s * .24, -.3, .42), (.3, .2, .15), (0, s * 34, 0)); ball(hr, (s * .46, -.02, .1), (.1, .26, .3))
                lathe(linen, [(.27, -.86), (.24, -.5)], n=32); ball(m["brass"], (0, -.34, -.86), (.09, .05, .11))
                for i in range(9): ball(linen, (cos(pi + pi * i / 8) * .5, -.36, -.9 + sin(pi + pi * i / 8) * .36), (.1, .05, .08))
            else:
                ball(hr, (0, .12, .2), (.53, .5, .49)); box(hr, (0, -.4, .42), (.62, .16, .16), (24, 0, 0), .07)
                for s in (-1, 1):
                    for i in range(6): ball(hr, (s * (.5 + .03 * i), -.12 - .04 * i, -.16 - .19 * i), (.12 - .008 * i, .12, .13))
                    ball(m["red"], (s * .66, -.36, -1.28), (.13, .07, .08)); ball(linen, (s * .24, -.3, -.78), (.3, .16, .12), (0, s * 24, 0))
                flower(m, .1, -1.95, .85, -.75, .3)
        group(new(one), (x, y, z), (0, 0, -9 if x < 0 else 7), k)
    person(-1.17, .6, 1.42, 1.06, suit, grey, "man")
    person(-1.13, -.9, -.95, 1.0, wine, hair, "lady")
    person(1.13, -.9, -1.15, .9, sky, hair, "girl")
    pose("stance", 0, dict(Head=(4, -6, 9)))
    e = [bpy.data.objects[n].evaluated_get(bpy.context.evaluated_depsgraph_get()) for n in ("EyeL", "EyeR")]
    at = sum((o.matrix_world @ V(o.bound_box[0]) for o in e), V()) / 2
    for n in ("Body", "EyeL", "EyeR"):
        me = frozen(n); me.transform(Matrix.Translation(V((1.14, .7, 1.42))) @ Matrix.Scale(.8, 4) @ Matrix.Translation(-at)); obj(me)
    box(mat("c_back", "6e6248", "4c4634", .95, 0, .5, 0), (0, 3.4, 0), (14, .1, 14), bevel=0)
    cam((0, -16, .2), (0, 0, 0), 2.72)


def face(half, shift):
    """камера прямо в лицо; свет ставится вокруг головы"""
    global HEAD
    e = [bpy.data.objects[n].evaluated_get(bpy.context.evaluated_depsgraph_get()) for n in ("EyeL", "EyeR")]
    HEAD = sum((o.matrix_world @ V(o.bound_box[0]) for o in e), V()) / 2
    cam(HEAD + V((shift[0], -9, -.5)), HEAD + V((shift[0], 0, shift[1])), half)
    return HEAD


def cam(at, to, half=1.36):
    c = bpy.context.scene.camera
    c.location = at; d = V(to) - V(at); c.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    c.data.angle = 2 * math.atan(half / d.length)


NEED = "Out1 Out3 Out4 Out5 Clean Fast Party Reader Secret Archive Flowers Portrait Errands Bell Bottle Flash Burrows Loom".split()
for name in NEED if want == "all" else want.split(","):
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(garden))
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o)
        elif o.type == "MESH" and o.name not in ("Body", "EyeL", "EyeR", "Shears"):
            bpy.data.objects.remove(o)
    figure(False)
    c = bpy.data.cameras.new("c"); sc.camera = bpy.data.objects.new("c", c); sc.collection.objects.link(sc.camera)
    cam((0, -9, .9), (0, 0, 0))
    globals()[name](mats())
    # тёплый ключевой слева сверху, холодный контровой справа сзади, слабое заполнение
    up = HEAD if name in ("Flash", "Loom") else V((0, 0, 0))
    k = 1.7 if name in ("Flash", "Loom") else 1
    if name == "Canvas":
        light("AREA", V((-5, -8, 5)), 2100, "ffe2bc", 3, up); light("AREA", V((5, -9, 0)), 500, "c8d4e4", 5, up); light("SPOT", V((1.1, -6, -1.4)), 260, "ffdcae", .3, V((1.14, .5, 1.3))); light("AREA", V((0, 2.4, 0)), 160, "d8c49a", 3, V((0, 3.4, 0)))
    elif name == "Flash":
        light("AREA", up + V((-1.4, -5, -1.2)), 420, "fff4e0", .4, up)
    elif name == "Loom":
        light("AREA", up + V((-3, -7, 1)), 330, "ffc68a", 2, up); light("AREA", up + V((1.2, -1.9, -1.2)), 40, "b8cbe6", .8, up)
    else:
        light("AREA", V((-3.4, -4.6, 4)), 430, "ffd0a0", 2, up)
    name != "Canvas" and light("AREA", up + V((3.6, 3, 2.6)) * k, 520 * k * k, "8fb4e6", 2, up); light("AREA", up + V((-4, 2.6, -.6)) * k, 150 * k * k, "7a9ccc", 2, up); light("AREA", up + V((2, -6, -1.5)), 45, "b8c4d8", 4, up)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value, w.node_tree.nodes["Background"].inputs[1].default_value = lin("2c3646"), .35
    sc.render.engine = "CYCLES"; sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = spp, True, 6
    sc.render.film_transparent = True; sc.render.resolution_y = px; sc.render.resolution_x = round(px * 3.36 / 4.36) if name == "Canvas" else px; sc.render.resolution_percentage = 100
    sc.view_settings.view_transform, sc.view_settings.look, sc.view_settings.exposure = "AgX", "AgX - Medium High Contrast", 0
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    sc.render.filepath = os.path.join(os.path.abspath(out), name + ".png"); sc.render.use_compositing = False
    bpy.ops.render.render(write_still=True)
