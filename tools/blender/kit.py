"""Набор моделей для карты: изгородь, деревья, мебель, кладбище, садовые мелочи.
python tools/blender/kit.py kit.blend [kit.fbx]
Размеры в стадах, точка опоры — середина низа, перед смотрит в +Y (в игре это -Z). Каждая модель одного материала:
цвет и материал задаёт игра (src/client/Decor.luau), поэтому картинок в наборе нет."""
import math, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise

KIT = {}
pi, sin, cos = math.pi, math.sin, math.cos
R = random.Random(7)


def V(*a):
    return Vector(a)


class Mesh:
    def __init__(self):
        self.b = bmesh.new()

    def add(self, verts, m):
        bmesh.ops.transform(self.b, matrix=m, verts=verts)
        return verts

    def box(self, sx, sy, sz, x=0, y=0, z=0, rot=None, bevel=0.0, seg=1):
        """середина в x, y, z"""
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1)
        bmesh.ops.scale(t, vec=(sx, sy, sz), verts=t.verts)
        if bevel:
            bmesh.ops.bevel(t, geom=t.edges[:], offset=bevel, segments=seg, affect="EDGES", profile=0.5)
        self.join(t, Matrix.Translation((x, y, z)) @ (rot or Matrix()))

    def join(self, t, m=Matrix()):
        t.transform(m)
        me = bpy.data.meshes.new("t")
        t.to_mesh(me)
        t.free()
        self.b.from_mesh(me)
        bpy.data.meshes.remove(me)

    def lathe(self, prof, n=12, m=Matrix(), wobble=0.0):
        """prof: (радиус, высота) снизу вверх; радиус 0 закрывает конец"""
        t, rings = bmesh.new(), []
        for r, z in prof:
            if r <= 0:
                rings.append([t.verts.new((0, 0, z))])
            else:
                rings.append([t.verts.new((r * cos(i / n * 2 * pi) * (1 + wobble * R.uniform(-1, 1)), r * sin(i / n * 2 * pi) * (1 + wobble * R.uniform(-1, 1)), z)) for i in range(n)])
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                if len(a) == 1 and len(b) > 1:
                    t.faces.new((a[0], b[j], b[i]))
                elif len(b) == 1 and len(a) > 1:
                    t.faces.new((a[i], a[j], b[0]))
                elif len(a) > 1:
                    t.faces.new((a[i], a[j], b[j], b[i]))
        self.join(t, m)

    def tube(self, pts, rad, n=6, closed=True):
        """трубка по точкам, rad — радиус в каждой"""
        t, rings, up = bmesh.new(), [], V(0.13, 0.2, 1).normalized()
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            x = d.cross(up)
            x = x.normalized() if x.length > 0.05 else d.cross(V(1, 0, 0)).normalized()
            y = d.cross(x)
            up = x.cross(d) if False else up
            rings.append([t.verts.new(p + (x * cos(k / n * 2 * pi) + y * sin(k / n * 2 * pi)) * rad[i]) for k in range(n)])
        for a, b in zip(rings, rings[1:]):
            off = min(range(n), key=lambda o: sum((a[k].co - b[(k + o) % n].co).length for k in range(n)))
            for k in range(n):
                t.faces.new((a[k], a[(k + 1) % n], b[(k + 1 + off) % n], b[(k + off) % n]))
        if closed:
            t.faces.new(rings[0])
            t.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        self.join(t)

    def ball(self, r, x, y, z, sub=2, sq=(1, 1, 1), rough=0.0, freq=1.0):
        t = bmesh.new()
        bmesh.ops.create_icosphere(t, subdivisions=sub, radius=1)
        for v in t.verts:
            d = v.co.normalized()
            k = 1 + rough * noise.noise(d * freq * 2 + V(x, y, z))
            v.co = V(d.x * sq[0], d.y * sq[1], d.z * sq[2]) * r * k
        self.join(t, Matrix.Translation((x, y, z)))

    def blade(self, p, yaw, h, w, lean):
        """травинка с двух сторон: в Roblox обратная сторона грани не видна"""
        d, s = V(cos(yaw), sin(yaw), 0), V(-sin(yaw), cos(yaw), 0)
        a, b = p - s * w / 2, p + s * w / 2
        m = p + d * lean * 0.35 + V(0, 0, h * 0.6)
        c, e, tip = m - s * w * 0.35, m + s * w * 0.35, p + d * lean + V(0, 0, h)
        for flip in (False, True):
            v = [self.b.verts.new(q) for q in (a, b, e, c, tip)]
            for f in ((v[0], v[1], v[2], v[3]), (v[3], v[2], v[4])):
                self.b.faces.new(f[::-1] if flip else f)


def boxm(sx, sy, sz, x, y, z, rot=Matrix()):
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1)
    bmesh.ops.scale(t, vec=(sx, sy, sz), verts=t.verts)
    t.transform(Matrix.Translation((x, y, z)) @ rot)
    return t


def kit(name, smooth=30.0, tris=None):
    def wrap(fn):
        m = Mesh()
        fn(m)
        me = bpy.data.meshes.new(name)
        m.b.to_mesh(me)
        m.b.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        if tris:
            count = sum(len(p.vertices) - 2 for p in me.polygons)
            if count > tris:
                d = ob.modifiers.new("d", "DECIMATE")
                d.ratio = tris / count
        t = ob.modifiers.new("t", "TRIANGULATE")
        dg = bpy.context.evaluated_depsgraph_get()
        me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = me2
        me2.name = name
        for p in me2.polygons:
            p.use_smooth = True
        if smooth < 180:
            me2.set_sharp_from_angle(angle=math.radians(smooth))
        KIT[name] = ob
        return fn
    return wrap


def remesh(m, voxel):
    """сливает куски в одну оболочку"""
    me = bpy.data.meshes.new("r")
    m.b.to_mesh(me)
    ob = bpy.data.objects.new("r", me)
    bpy.context.scene.collection.objects.link(ob)
    k = ob.modifiers.new("r", "REMESH")
    k.mode, k.voxel_size = "VOXEL", voxel
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    m.b.clear()
    m.b.from_mesh(me2)
    bpy.data.objects.remove(ob)


# ---------------------------------------------------------------- зелень
def hedge(seed):
    def fn(m):
        # подстриженная когда-то стена: скруглённый верх, бока в буграх. Середина 10 x 2 x 11, снаружи чуть больше
        L, H, W = 10.0, 11.0, 1.0
        nx, prof = 12, []
        for z, w in ((-0.1, 0.98), (1.2, 1.2), (3.2, 1.26), (5.4, 1.2), (7.6, 1.24), (9.6, 1.18), (10.7, 0.98), (11.35, 0.55), (11.6, 0.0)):
            prof.append((w * W, z))
        ring = prof + [(-w, z) for w, z in prof[-2::-1]]
        t, cols = bmesh.new(), []
        for i in range(nx + 1):
            x = -L / 2 + L * i / nx
            end = max(0.0, abs(x) - (L / 2 - 0.9)) / 0.9
            col = []
            for w, z in ring:
                q = V(x * 0.42 + seed * 17, math.copysign(3, w) if w else 0, z * 0.45)
                b = noise.noise(q * 1.6) * 0.62 + noise.noise(q * 3.4) * 0.34
                k = 1 - 0.1 * end
                y = w * k + math.copysign(min(max(b, -0.16), 0.42), w) * (0 if w == 0 else 1) * min(1, abs(w))
                col.append(t.verts.new((x + (0 if i in (0, nx) else R.uniform(-0.25, 0.25)), y, z + (0.45 * noise.noise(V(x * 0.5, seed, 1)) - 0.1 * end) * (z / H) ** 4 + R.uniform(-0.12, 0.12) * (z > 0))))
            cols.append(col)
        for a, b in zip(cols, cols[1:]):
            for k in range(len(ring) - 1):
                t.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
        for col, sgn in ((cols[0], -1), (cols[-1], 1)):  # торцы выпуклые
            c = t.verts.new((sgn * (L / 2 + 0.22), 0, 5.5))
            for k in range(len(ring)):
                t.faces.new((c, col[k], col[(k + 1) % len(ring)]))
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        m.join(t)
    return fn


for i in range(3):
    kit("Hedge%d" % (i + 1), 180)(hedge(i + 1))


@kit("Clump", 180, 190)
def _(m):  # ком листвы 2 x 2 x 2: торчит из изгороди, растёт у стен
    for i in range(6):
        a = i * 1.05
        m.ball(0.62, cos(a) * 0.42, sin(a) * 0.42, 1 + 0.42 * sin(i * 2.3), 2, rough=0.5, freq=1.6)
    remesh(m, 0.16)


@kit("Bush", 180, 620)
def _(m):  # куст-укрытие 5.4 x 3.4 x 5.4
    r = random.Random(3)
    for i in range(26):
        z = r.uniform(0.7, 4.3)
        w = 1.0 - max(0, z - 2.4) / 4.4
        a = r.uniform(0, 2 * pi)
        m.ball(r.uniform(0.85, 1.25), cos(a) * 1.75 * w, sin(a) * 0.75 * w, z, 2, rough=0.45, freq=1.5)
    m.box(3.6, 1.6, 3.4, 0, 0, 1.9)
    remesh(m, 0.22)


def pine(seed, tiers):
    def fn(m):  # высота 10, ярусы лап с провисшими концами
        r = random.Random(seed)
        n = 10
        for k in range(tiers):
            u = k / tiers
            z, rad = 1.6 + 8.0 * u, 2.3 * (1 - u) ** 0.85 + 0.16
            h, t = 9.6 / tiers * 1.7, bmesh.new()
            top = t.verts.new((0, 0, z + h))
            turn = r.uniform(0, 2)
            rim, low = [], []
            for i in range(n * 2):
                a = turn + i / (n * 2) * 2 * pi
                out = rad * (r.uniform(0.92, 1.12) if i % 2 == 0 else r.uniform(0.55, 0.7))
                rim.append(t.verts.new((cos(a) * out, sin(a) * out, z - (0.3 if i % 2 == 0 else -0.12) * rad * 0.6 + r.uniform(-0.08, 0.08))))
            c = t.verts.new((0, 0, z + h * 0.22))
            for i in range(n * 2):
                j = (i + 1) % (n * 2)
                t.faces.new((rim[i], rim[j], top))
                t.faces.new((rim[j], rim[i], c))
            m.join(t)
    return fn


kit("Pine1", 40)(pine(1, 7))
kit("Pine2", 40)(pine(2, 8))


def tree(seed, bend, forks):
    def fn(m):  # голое дерево высотой 10
        r = random.Random(seed)

        def limb(p, d, length, rad, depth):
            pts, rads, n = [p.copy()], [rad], 6 if depth == 0 else 4
            for i in range(n):
                d = (d + V(r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-0.55, 0.65)) * bend).normalized()
                p = p + d * length / n
                pts.append(p.copy())
                rads.append(rad * (1 - 0.8 * (i + 1) / n) + 0.012)
            m.tube(pts, rads, 7 if depth == 0 else 5 if depth == 1 else 3)
            if depth < 2:
                for i in range(2 if depth else 3, n + 1):
                    for _ in range(forks if depth == 0 else 1):
                        a = r.uniform(0, 2 * pi)
                        side = V(cos(a), sin(a), r.uniform(0.05, 0.7)).normalized()
                        limb(pts[i], (side + d * 0.35).normalized(), length * r.uniform(0.34, 0.5), rads[i] * 0.62, depth + 1)
        limb(V(0, 0, 0.1), V(0, 0, 1), 7.4, 0.4, 0)
        for i in range(5):  # корни
            a = i * 1.26 + r.uniform(-0.3, 0.3)
            m.tube([V(0, 0, 0.75), V(cos(a) * 0.42, sin(a) * 0.42, 0.22), V(cos(a) * 1.05, sin(a) * 1.05, -0.12)], [0.2, 0.15, 0.03], 5)
    return fn


kit("Tree1", 60)(tree(11, 0.26, 2))
kit("Tree2", 60)(tree(23, 0.42, 2))


@kit("Tuft", 180)
def _(m):
    r = random.Random(5)
    for i in range(9):
        a = r.uniform(0, 2 * pi)
        m.blade(V(cos(a), sin(a), 0) * r.uniform(0, 0.34), a + r.uniform(-0.6, 0.6), r.uniform(0.55, 1.15), 0.13, r.uniform(0.15, 0.5))


@kit("Fern", 60)
def _(m):
    r = random.Random(9)
    for i in range(7):
        a = i * 0.9 + r.uniform(-0.2, 0.2)
        L, d = r.uniform(1.0, 1.5), V(cos(a), sin(a), 0)
        s = V(-sin(a), cos(a), 0)
        pts = [d * L * u + V(0, 0, 1.25 * sin(u * 2.3) * L * 0.62) for u in (0, 0.25, 0.5, 0.75, 1)]
        w = (0.05, 0.3, 0.34, 0.22, 0.0)
        for flip in (False, True):
            for k in range(4):
                q = [m.b.verts.new(c) for c in (pts[k] - s * w[k], pts[k] + s * w[k], pts[k + 1] + s * w[k + 1], pts[k + 1] - s * w[k + 1])]
                m.b.faces.new(q[::-1] if flip else q)


@kit("Ivy", 20)
def _(m):  # плющ на стене: 6 x 9, прижат к плоскости y = 0; листья видны только снаружи
    r = random.Random(12)
    for i in range(190):
        z = 9 * r.random() ** 1.5
        w = 2.9 * (1 - z / 9.6) ** 0.6 * (0.75 + 0.25 * sin(z * 2.3))
        x = w * (1 - 2 * r.random())
        x = 0.55 * x + 0.45 * round(x / 1.15) * 1.15  # держится плетей
        s, a, y = r.uniform(0.34, 0.6), r.uniform(-0.7, 0.7), 0.05 + 0.22 * r.random()
        c = [V(0, 0.05, 0.42), V(-0.5, -0.02, 0.1), V(-0.24, 0.02, -0.38), V(0, 0.1, -0.62), V(0.24, 0.02, -0.38), V(0.5, -0.02, 0.1)]
        rot = Matrix.Rotation(a, 3, "Y") @ Matrix.Rotation(r.uniform(-0.45, 0.1), 3, "X")
        q = [m.b.verts.new(V(x, y, z + 0.4) + rot @ (p * s * 1.7)) for p in c]
        m.b.faces.new((q[0], q[3], q[2], q[1])[::-1] if False else (q[0], q[1], q[2], q[3])[::-1])
        m.b.faces.new((q[0], q[3], q[4], q[5])[::-1])


@kit("Rock1", 35)
def _(m):
    m.ball(1, 0, 0, 0.42, 2, (1.25, 0.95, 0.68), 0.55, 0.9)


@kit("Rock2", 35)
def _(m):
    m.ball(0.85, -0.3, 0, 0.45, 2, (0.9, 1.0, 1.05), 0.6, 0.8)
    m.ball(0.5, 0.75, 0.25, 0.2, 1, (1.1, 0.9, 0.7), 0.5, 1)


@kit("Mushrooms", 60)
def _(m):
    for x, y, h, r in ((0, 0, 0.75, 0.42), (0.55, 0.2, 0.5, 0.3), (-0.4, 0.35, 0.38, 0.24), (0.1, -0.5, 0.45, 0.26)):
        m.lathe([(r * 0.2, -0.05), (r * 0.17, h * 0.8), (r, h * 0.72), (r * 0.86, h * 0.98), (r * 0.45, h * 1.18), (0, h * 1.25)], 9, Matrix.Translation((x, y, 0)))


@kit("Cabbage", 180)
def _(m):
    m.ball(0.5, 0, 0, 0.45, 2, (1, 1, 0.9), 0.2, 2)
    for i in range(7):
        a = i * 0.9
        d, s = V(cos(a), sin(a), 0), V(-sin(a), cos(a), 0)
        for flip in (False, True):
            q = [m.b.verts.new(c) for c in (d * 0.25 - s * 0.2, d * 0.25 + s * 0.2, d * 0.8 + s * 0.38 + V(0, 0, 0.35), d * 0.95 + V(0, 0, 0.62), d * 0.8 - s * 0.38 + V(0, 0, 0.35))]
            m.b.faces.new(q[::-1] if flip else q)


@kit("Pumpkin", 24)
def _(m):  # поперечник 1
    n = 32
    t = bmesh.new()
    rings = []
    for k in range(1, 7):
        f = k / 7 * pi
        rings.append([t.verts.new((sin(f) * 0.52 * cos(i / n * 2 * pi) * (0.76 + 0.24 * abs(cos(i / n * 2 * pi * 4)) ** 0.5), sin(f) * 0.52 * sin(i / n * 2 * pi) * (0.76 + 0.24 * abs(cos(i / n * 2 * pi * 4)) ** 0.5), 0.38 - 0.4 * cos(f))) for i in range(n)])
    lo, hi = t.verts.new((0, 0, 0.04)), t.verts.new((0, 0, 0.68))
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    for i in range(n):
        t.faces.new((rings[0][(i + 1) % n], rings[0][i], lo))
        t.faces.new((rings[-1][i], rings[-1][(i + 1) % n], hi))
    m.join(t)
    m.tube([V(0, 0, 0.66), V(0.02, 0.02, 0.85), V(0.1, 0.05, 0.95)], [0.09, 0.05, 0.06], 5)


@kit("Pot", 40)
def _(m):  # высота 1, горло открыто, внутри земля
    m.lathe([(0, 0), (0.36, 0), (0.48, 0.74), (0.56, 0.74), (0.56, 0.96), (0.46, 0.96), (0.44, 0.84), (0, 0.86)], 12)


@kit("Plant", 180)
def _(m):  # увядший куст в горшок, высота около 1
    r = random.Random(31)
    for i in range(12):
        a = r.uniform(0, 2 * pi)
        m.blade(V(cos(a), sin(a), 0) * 0.08, a, r.uniform(0.5, 1.05), 0.26, r.uniform(0.2, 0.75))


# ---------------------------------------------------------------- мебель
@kit("Wardrobe")
def _(m):  # корпус 4.8 x 2.8 x 9.05, дверцы отдельно
    m.box(4.8, 2.74, 7.7, 0, -0.03, 4.55)
    m.box(5.0, 2.9, 0.55, 0, 0, 0.6, bevel=0.07)
    for x in (-2.15, 2.15):
        for y in (-1.1, 1.1):
            m.lathe([(0.12, 0), (0.24, 0.14), (0.2, 0.34), (0, 0.36)], 8, Matrix.Translation((x, y, 0)))
        m.box(0.36, 0.22, 7.3, x * 1.07, 1.42, 4.5, bevel=0.06)
    m.box(5.1, 3.0, 0.22, 0, 0, 8.42, bevel=0.05)
    m.box(5.34, 3.24, 0.26, 0, 0, 8.68, bevel=0.1)
    m.box(4.6, 2.6, 0.2, 0, 0, 8.9, bevel=0.06)
    n = 10  # резной верх
    t = bmesh.new()
    pts = [(-2.2 + 4.4 * i / n, 8.95 + 0.62 * sin(i / n * pi) ** 1.5) for i in range(n + 1)]
    f = [[t.verts.new((x, y, z)) for x, z in pts] for y in (1.42, 1.2)]
    g = [[t.verts.new((x, y, 8.85)) for x, z in pts] for y in (1.42, 1.2)]
    for i in range(n):
        t.faces.new((f[0][i], f[0][i + 1], f[1][i + 1], f[1][i]))
        t.faces.new((g[0][i], g[0][i + 1], f[0][i + 1], f[0][i]))
        t.faces.new((g[1][i + 1], g[1][i], f[1][i], f[1][i + 1]))
    bmesh.ops.recalc_face_normals(t, faces=t.faces)
    m.join(t)


@kit("Door")
def _(m):  # дверца шкафа 2.1 x 7.3, снизу филёнка, сверху жалюзи; точка опоры — середина низа
    for x in (-0.88, 0.88):
        m.box(0.34, 0.24, 7.3, x, 0, 3.65, bevel=0.04)
    for z, h in ((0.2, 0.4), (3.75, 0.4), (7.1, 0.4)):
        m.box(1.5, 0.22, h, 0, 0, z, bevel=0.03)
    m.box(1.5, 0.08, 6.8, 0, -0.06, 3.65)
    m.box(1.1, 0.16, 2.6, 0, 0.02, 2.0, bevel=0.07)
    for i in range(8):
        m.box(1.46, 0.3, 0.07, 0, 0.0, 4.25 + i * 0.35, Matrix.Rotation(-0.7, 4, "X"))


@kit("Knob", 60)
def _(m):
    m.box(0.16, 0.06, 0.6, 0, 0, 0.3, bevel=0.03)
    m.ball(0.12, 0, 0.13, 0.32, 1)


@kit("TableTop")
def _(m):  # 1 x 1 по плану и 0.35 в высоту нельзя растягивать вместе с фаской: края тонкие, растяжение незаметно
    m.box(1, 1, 0.24, 0, 0, 0.23, bevel=0.03, seg=2)
    m.box(0.9, 0.84, 0.24, 0, 0, 0.0)


@kit("Leg", 50)
def _(m):  # точёная ножка высотой 1, толщина 0.4
    m.lathe([(0, 0), (0.11, 0), (0.15, 0.04), (0.09, 0.09), (0.12, 0.2), (0.17, 0.46), (0.13, 0.6), (0.1, 0.64), (0.17, 0.68), (0.1, 0.72)], 8)
    m.box(0.36, 0.36, 0.3, 0, 0, 0.86, bevel=0.03)


@kit("Chair")
def _(m):  # сиденье на высоте 2, спинка у -Y, высота 4.75
    m.box(1.86, 1.8, 0.2, 0, 0.03, 2.02, bevel=0.07)
    m.box(1.6, 1.5, 0.2, 0, 0, 1.84)
    for x in (-0.72, 0.72):
        m.lathe([(0.09, 0), (0.13, 0.25), (0.09, 0.4), (0.14, 1.2), (0.1, 1.5), (0.14, 1.8)], 7, Matrix.Translation((x, 0.68, 0)))
        m.tube([V(x, -0.78, 0), V(x, -0.7, 1.9), V(x * 0.98, -0.86, 3.4), V(x * 0.94, -1.0, 4.55)], [0.1, 0.13, 0.12, 0.09], 6)
        m.box(0.09, 1.4, 0.09, x, 0, 0.75)
        m.ball(0.14, x * 0.94, -1.0, 4.66, 1)
    m.box(1.4, 0.09, 0.09, 0, 0, 0.75)
    m.box(1.5, 0.14, 0.62, 0, -0.95, 4.2, Matrix.Rotation(0.1, 4, "X"), bevel=0.05)
    for x in (-0.42, -0.14, 0.14, 0.42):
        m.box(0.12, 0.08, 1.85, x, -0.84, 3.05, Matrix.Rotation(0.1, 4, "X"))


@kit("Cornice")
def _(m):  # карниз шкафа: 1 x 1 по плану, растягивается
    m.box(1.0, 1.0, 0.16, 0, 0, 0.08, bevel=0.02)
    m.box(1.05, 1.12, 0.2, 0, 0, 0.25, bevel=0.03)
    m.box(0.97, 0.94, 0.14, 0, 0, 0.4, bevel=0.02)


@kit("Books")
def _(m):  # стопка корешков 1 x 1 x 1
    r = random.Random(17)
    x, n = -0.5, 5
    for i in range(n):
        w = 0.2 * r.uniform(0.82, 1.0)
        h = r.uniform(0.78, 1.0)
        m.box(w, r.uniform(0.84, 1.0), h, x + 0.1, 0, h / 2, Matrix.Rotation(0.07 if i == 3 else 0, 4, "Y"))
        x += 0.2


@kit("BedFrame")
def _(m):  # 9.6 x 1 (ширина растягивается) — боковины и спинки; изголовье у +X
    for y in (-0.47, 0.47):
        m.box(8.8, 0.05, 0.85, 0, y, 1.95, bevel=0.012)
        for x, h in ((4.6, 5.3), (-4.6, 3.4)):
            m.lathe([(0.14, 0), (0.2, 0.3), (0.13, 0.6), (0.2, 1.3), (0.2, h * 0.62), (0.12, h * 0.68), (0.2, h * 0.8), (0.11, h * 0.92), (0.2, h * 0.97), (0.14, h * 1.04), (0, h * 1.07)], 8,
                    Matrix.Translation((x, y, 0)) @ Matrix.Diagonal((1, 0.17, 1, 1)))
    for x, h in ((4.6, 5.0), (-4.6, 3.1)):
        n, t = 10, bmesh.new()
        top = [(-0.45 + 0.9 * i / n, h * (0.82 + 0.2 * sin(i / n * pi))) for i in range(n + 1)]
        a = [[t.verts.new((x + s, y, z)) for y, z in top] for s in (-0.13, 0.13)]
        b = [[t.verts.new((x + s, y, 0.9)) for y, z in top] for s in (-0.13, 0.13)]
        for i in range(n):
            t.faces.new((a[0][i], a[0][i + 1], a[1][i + 1], a[1][i]))
            t.faces.new((b[0][i], b[0][i + 1], a[0][i + 1], a[0][i]))
            t.faces.new((b[1][i + 1], b[1][i], a[1][i], a[1][i + 1]))
            t.faces.new((b[0][i + 1], b[0][i], b[1][i], b[1][i + 1]))
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        m.join(t)


@kit("Mattress", 50)
def _(m):  # 8.6 x 1 x 0.8
    m.box(8.6, 1, 0.8, 0, 0, 0.4, bevel=0.05, seg=2)


def cloth(m, nx, ny, sx, sy, f):
    t = bmesh.new()
    g = [[t.verts.new(f((i / nx - 0.5) * sx, (j / ny - 0.5) * sy)) for j in range(ny + 1)] for i in range(nx + 1)]
    for i in range(nx):
        for j in range(ny):
            t.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    m.join(t)


@kit("Blanket", 180)
def _(m):  # смятое одеяло 5.6 x 1 (ширина растягивается), свисает с боков на 0.75
    def f(x, y):
        a = abs(y) / 0.62
        drop = max(0, a - 0.8) / 0.2
        z = 0.24 + 0.16 * noise.noise(V(x * 0.8, y * 4, 3)) + 0.1 * noise.noise(V(x * 1.9, y * 8, 8))
        e = max(0, abs(x) - 2.5) / 0.3
        return V(x + 0.15 * noise.noise(V(y * 6, x, 1)), math.copysign(min(abs(y), 0.505 + 0.012 * sin(x * 5)), y), z * (1 - 0.7 * min(1, e)) - drop * (0.9 + 0.18 * sin(x * 2.1)))
    cloth(m, 16, 12, 5.6, 1.24, f)


@kit("Pillow", 180)
def _(m):  # 1.6 x 1 x 0.55
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1)
    bmesh.ops.subdivide_edges(t, edges=t.edges[:], cuts=4, use_grid_fill=True)
    for v in t.verts:
        x, y = v.co.x * 2, v.co.y * 2
        k = (1 - abs(x) ** 3 * 0.85) * (1 - abs(y) ** 3 * 0.85)
        v.co = V(v.co.x * 1.6, v.co.y, 0.27 + v.co.z * 0.6 * (0.18 + 0.82 * k) - 0.08 * math.exp(-(x * x + y * y) * 2) * (v.co.z > 0))
    m.join(t)


def sofa(w, cush):
    def fn(m):
        for s in (-1, 1):  # подлокотники-валики
            x = s * (w / 2 - 0.42)
            m.box(0.7, 2.85, 1.9, x, 0, 1.25, bevel=0.12)
            m.join(cyl(0.47, 2.95, 14), Matrix.Translation((x, 0, 2.3)) @ Matrix.Rotation(pi / 2, 4, "X"))
            for y in (-1.15, 1.15):
                m.lathe([(0.1, 0), (0.18, 0.2), (0.14, 0.34), (0, 0.36)], 7, Matrix.Translation((x, y, 0)))
        m.box(w - 1.2, 2.6, 0.9, 0, 0, 0.78, bevel=0.06)
        for i in range(cush):
            cw = (w - 1.6) / cush
            m.box(cw - 0.05, 2.3, 0.55, -(w - 1.6) / 2 + cw * (i + 0.5), 0.2, 1.45, bevel=0.17, seg=2)
            m.box(cw - 0.05, 0.6, 2.0, -(w - 1.6) / 2 + cw * (i + 0.5), -0.92, 2.65, Matrix.Rotation(-0.12, 4, "X"), bevel=0.2, seg=2)
        m.box(w - 0.8, 0.5, 3.4, 0, -1.3, 2.2, bevel=0.2, seg=2)
    return fn


def cyl(r, h, n=12):
    t = bmesh.new()
    bmesh.ops.create_cone(t, cap_ends=True, segments=n, radius1=r, radius2=r, depth=h)
    return t


kit("Sofa", 40)(sofa(7, 3))
kit("Armchair", 40)(sofa(3.9, 1))


@kit("Barrel", 40)
def _(m):  # поперечник 1 у края и 1.12 посередине, высота 5.2, сверху утопленная крышка
    n = 16
    m.lathe([(0, 0), (0.5, 0), (0.55, 1.3), (0.565, 2.6), (0.55, 3.9), (0.5, 5.2), (0.455, 5.2), (0.455, 4.98), (0, 4.98)], n)


@kit("Hoops", 60)
def _(m):  # только наружные стороны: изнутри бочки их не видно
    for z, r in ((0.55, 0.535), (1.7, 0.57), (3.5, 0.57), (4.65, 0.535)):
        n, t = 16, bmesh.new()
        a, b, c, d = ([t.verts.new((cos(i / n * 2 * pi) * q, sin(i / n * 2 * pi) * q, h)) for i in range(n)] for q, h in ((r - 0.02, z - 0.16), (r + 0.012, z - 0.15), (r + 0.012, z + 0.15), (r - 0.02, z + 0.16)))
        for i in range(n):
            j = (i + 1) % n
            for p, q in ((a, b), (b, c), (c, d)):
                t.faces.new((p[i], p[j], q[j], q[i]))
        m.join(t)


@kit("Crate")
def _(m):  # куб 1 x 1 x 1 из досок с рамой
    m.box(0.94, 0.94, 0.94, 0, 0, 0.5)
    for k in range(4):
        rot = Matrix.Rotation(k * pi / 2, 4, "Z")
        for z in (0.07, 0.93):
            m.join(boxm(1.0, 0.06, 0.14, 0, 0.485, z), rot)
        m.join(boxm(0.13, 0.055, 0.8, 0.435, 0.483, 0.5), rot)
        m.join(boxm(0.13, 0.055, 0.8, -0.435, 0.483, 0.5), rot)
        m.join(boxm(0.12, 0.045, 1.0, 0, 0.478, 0.5, Matrix.Rotation(0.78, 4, "Y")), rot)
    for x in (-0.36, -0.12, 0.12, 0.36):
        m.box(0.225, 0.98, 0.04, x, 0, 0.985)


@kit("Clock")
def _(m):  # напольные часы 2 x 1.4 x 8.4
    m.box(2.2, 1.5, 0.5, 0, 0, 0.25, bevel=0.06)
    m.box(1.9, 1.3, 1.6, 0, 0, 1.2, bevel=0.04)
    m.box(1.4, 1.05, 4.0, 0, 0, 3.8)
    for x in (-0.68, 0.68):
        m.box(0.16, 0.2, 3.8, x, 0.5, 3.8, bevel=0.04)
    m.box(1.9, 1.3, 0.2, 0, 0, 5.85, bevel=0.06)
    m.box(1.8, 1.2, 1.9, 0, 0, 6.85)
    m.box(2.1, 1.4, 0.2, 0, 0, 7.85, bevel=0.06)
    m.join(cyl(0.95, 1.1, 18), Matrix.Translation((0, 0, 7.75)) @ Matrix.Rotation(pi / 2, 4, "X"))
    for x in (-0.9, 0.9):
        m.ball(0.17, x, 0.3, 8.15, 1)


@kit("Piano")
def _(m):  # 7 x 1.8, клавиатура вперёд; высота 4.8
    m.box(6.8, 1.6, 4.3, 0, -0.3, 2.2)
    m.box(7.2, 1.9, 0.24, 0, -0.25, 4.62, bevel=0.07)
    m.box(7.0, 1.3, 0.34, 0, 1.05, 2.76, bevel=0.06)
    for x in (-3.3, 3.3):
        m.box(0.34, 1.4, 0.75, x, 1.02, 3.0, bevel=0.08)
        m.lathe([(0.12, 0), (0.2, 0.2), (0.13, 0.5), (0.22, 1.7), (0.14, 2.3), (0.22, 2.6)], 8, Matrix.Translation((x, 1.45, 0)))
    m.box(7.1, 1.9, 0.3, 0, -0.2, 0.15, bevel=0.05)
    for x in (-2.2, 0, 2.2):
        m.box(1.8, 0.1, 1.0, x, 0.52, 3.95, bevel=0.04)
    m.box(2.6, 0.08, 0.6, 0, 0.62, 3.75, Matrix.Rotation(0.25, 4, "X"))


@kit("Bath", 50)
def _(m):  # ванна на лапах 7 x 3.6 x 2.7
    n = 22
    t, rings = bmesh.new(), []
    for z, k, inner in ((0.55, 0.72, 0), (0.75, 0.84, 0), (1.6, 0.93, 0), (2.5, 0.97, 0), (2.62, 1.0, 0), (2.7, 0.99, 0), (2.68, 0.91, 0), (2.4, 0.88, 0)):
        rings.append([t.verts.new((3.5 * k * math.copysign(abs(cos(a)) ** 0.62, cos(a)), 1.8 * k * math.copysign(abs(sin(a)) ** 0.8, sin(a)), z + 0.22 * max(0, cos(a)) ** 3 * (z > 2.3))) for a in (i / n * 2 * pi for i in range(n))])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    t.faces.new(rings[0][::-1])
    m.join(t)
    for x in (-2.3, 2.3):
        for y in (-1.05, 1.05):
            m.tube([V(x * 0.95, y * 0.9, 0.85), V(x * 1.08, y * 1.12, 0.5), V(x, y * 1.05, 0.2), V(x * 1.05, y * 1.2, 0.02)], [0.22, 0.2, 0.13, 0.17], 6)


@kit("Water", 180)
def _(m):  # вода в ванне: овал 6.3 x 3.2
    m.b.faces.new([m.b.verts.new((3.12 * math.copysign(abs(cos(a)) ** 0.62, cos(a)), 1.6 * math.copysign(abs(sin(a)) ** 0.8, sin(a)), 0)) for a in (i / 22 * 2 * pi for i in range(22))])
    m.box(0.2, 0.2, 0.04, 0, 0, -0.03)


@kit("Sheet", 180, 520)
def _(m):  # что-то под простынёй: плечи, голова, складки до пола
    n, t, rings = 28, bmesh.new(), []
    for z, r, fold, dx in ((0.02, 1.62, 0.24, 0), (0.7, 1.42, 0.2, 0), (1.8, 1.24, 0.13, 0), (3.0, 1.14, 0.07, 0), (3.7, 1.06, 0.03, 0), (4.05, 0.82, 0.02, 0.02), (4.3, 0.62, 0.0, 0.08), (4.75, 0.66, 0.0, 0.14), (5.2, 0.55, 0.0, 0.16), (5.5, 0.28, 0.0, 0.16)):
        row = []
        for i in range(n):
            a = i / n * 2 * pi
            k = r * (1 + fold * sin(a * 7 + z * 0.5) + fold * 0.4 * sin(a * 4 + 1))
            row.append(t.verts.new((k * cos(a) * (1.1 if z < 4.1 else 0.95), k * sin(a) * 0.86 + dx, z)))
        rings.append(row)
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    t.faces.new(rings[-1])
    m.join(t)


# ---------------------------------------------------------------- камень
@kit("Grave1", 40)
def _(m):  # плита со скруглённым верхом 2.4 x 0.7, высота 1 (растягивается)
    n, t = 12, bmesh.new()
    out = [(-0.5, 0.0), (-0.5, 0.68)] + [(-0.5 * cos(i / n * pi), 0.7 + 0.3 * sin(i / n * pi)) for i in range(1, n)] + [(0.5, 0.68), (0.5, 0.0)]
    rows = []
    for y, k in ((0.5, 0.93), (0.4, 1.0), (-0.4, 1.0), (-0.5, 0.95)):
        rows.append([t.verts.new((x * 2.4 * k, y * 0.7, z * (0.985 if k < 1 else 1))) for x, z in out])
    for a, b in zip(rows, rows[1:]):
        for i in range(len(out) - 1):
            t.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    # лицевая сторона с утопленной доской
    f = rows[0]
    c = [t.verts.new((v.co.x * 0.8, 0.35, 0.12 + v.co.z * 0.78)) for v in f]
    d = [t.verts.new((v.co.x * 0.78, 0.29, 0.13 + v.co.z * 0.765)) for v in f]
    for p, q in ((f, c), (c, d)):
        for i in range(len(f)):
            j = (i + 1) % len(f)
            t.faces.new((p[j], p[i], q[i], q[j]))
    t.faces.new(d[::-1])
    t.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(t, faces=t.faces)
    m.join(t)
    m.box(2.8, 1.05, 0.12, 0, 0, 0.04)


@kit("Grave2", 40)
def _(m):  # кельтский крест, высота 5
    m.box(1.7, 1.1, 0.5, 0, 0, 0.2, bevel=0.08)
    m.box(1.2, 0.85, 0.4, 0, 0, 0.6, bevel=0.08)
    m.box(0.62, 0.46, 4.2, 0, 0, 2.7, bevel=0.07)
    m.box(2.6, 0.44, 0.6, 0, 0, 3.6, bevel=0.07)
    n, t, g = 18, bmesh.new(), []
    for r, y in ((0.98, 0.16), (0.98, -0.16), (0.72, -0.16), (0.72, 0.16)):
        g.append([t.verts.new((cos(i / n * 2 * pi) * r, y, 3.6 + sin(i / n * 2 * pi) * r)) for i in range(n)])
    for k in range(4):
        for i in range(n):
            t.faces.new((g[k][i], g[k][(i + 1) % n], g[(k + 1) % 4][(i + 1) % n], g[(k + 1) % 4][i]))
    bmesh.ops.recalc_face_normals(t, faces=t.faces)
    m.join(t)


@kit("TombBox")
def _(m):  # саркофаг 8 x 4 x 2.6 (длинная сторона по X)
    m.box(8.3, 4.3, 0.4, 0, 0, 0.2, bevel=0.1)
    m.box(7.6, 3.6, 1.9, 0, 0, 1.3)
    for s in (-1, 1):  # верхний пояс рамкой: изнутри крышку видно, когда её сдвигают
        m.box(8.1, 0.3, 0.28, 0, s * 1.9, 2.42, bevel=0.08)
        m.box(0.3, 3.6, 0.28, s * 3.9, 0, 2.42, bevel=0.06)
    for y in (-1.82, 1.82):
        for x in (-3.72, -1.86, 0, 1.86, 3.72):
            m.box(0.4, 0.26, 1.75, x, y, 1.35, bevel=0.07)
    for x in (-3.82, 3.82):
        m.box(0.2, 2.4, 1.1, x, 0, 1.35, bevel=0.08)


@kit("TombLid")
def _(m):  # крышка 8.4 x 4.4 x 0.75
    m.box(8.4, 4.4, 0.3, 0, 0, 0.15, bevel=0.09)
    m.box(7.7, 3.7, 0.2, 0, 0, 0.37, bevel=0.08)
    m.box(5.6, 0.5, 0.16, 0, 0, 0.5, bevel=0.06)
    m.box(0.5, 2.1, 0.16, 1.4, 0, 0.5, bevel=0.06)


@kit("Basin", 40)
def _(m):  # чаша фонтана: поперечник 13, борт 2.05
    m.lathe([(6.75, 0), (6.75, 0.35), (6.45, 0.5), (6.3, 1.2), (6.45, 1.55), (6.85, 1.68), (6.85, 1.98), (6.6, 2.08), (5.95, 2.08), (5.8, 1.95), (5.8, 1.5)], 28)


@kit("Plinth", 40)
def _(m):  # постамент 3 x 3 x 4
    m.box(3.5, 3.5, 0.5, 0, 0, 1.75, bevel=0.1)
    m.box(2.7, 2.7, 1.6, 0, 0, 2.7)
    m.box(3.2, 3.2, 0.25, 0, 0, 3.6, bevel=0.08)
    m.box(2.9, 2.9, 0.25, 0, 0, 3.87, bevel=0.08)


@kit("Angel", 50, 2200)
def _(m):  # плачущий ангел высотой 6.4: лицо в ладонях, крылья сложены
    n, t, rings = 26, bmesh.new(), []
    for z, r, fold, dy in ((0, 1.12, 0.14, 0), (0.5, 0.98, 0.14, 0), (1.6, 0.82, 0.11, 0), (2.6, 0.68, 0.07, 0.02), (3.1, 0.62, 0.04, 0.05), (3.8, 0.74, 0.02, 0.08), (4.25, 0.72, 0, 0.12), (4.5, 0.42, 0, 0.18), (4.7, 0.24, 0, 0.24), (4.95, 0.22, 0, 0.32)):
        rings.append([t.verts.new((r * cos(a) * (1.12 if z > 3 else 1) * (1 + fold * sin(a * 8)), r * sin(a) * 0.74 * (1 + fold * sin(a * 8 + 0.8)) + dy, z)) for a in (i / n * 2 * pi for i in range(n))])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    t.faces.new(rings[-1])
    m.join(t)
    m.ball(0.48, 0, 0.5, 5.2, 2, (0.86, 1, 1.12))
    m.ball(0.54, 0, 0.36, 5.3, 2, (0.96, 0.95, 1.05), 0.25, 3)  # волосы
    m.ball(0.3, 0, -0.1, 5.35, 1)
    for s in (-1, 1):
        m.tube([V(s * 0.72, 0.1, 4.2), V(s * 0.92, 0.55, 3.5), V(s * 0.8, 0.98, 3.55)], [0.26, 0.24, 0.2], 7)
        m.tube([V(s * 0.8, 0.95, 3.5), V(s * 0.42, 1.12, 4.35), V(s * 0.24, 1.02, 4.95)], [0.27, 0.16, 0.11], 7)
        for k in range(4):  # пальцы закрывают лицо
            m.tube([V(s * (0.08 + k * 0.09), 1.06, 4.92), V(s * (0.06 + k * 0.095), 1.03, 5.2), V(s * (0.07 + k * 0.08), 0.92, 5.46 - k * 0.03)], [0.055, 0.05, 0.035], 4)
        # крыло: три ряда перьев
        for row, (count, L, w) in enumerate(((8, 4.1, 0.42), (7, 2.7, 0.38), (6, 1.5, 0.34))):
            for k in range(count):
                u = k / (count - 1)
                root = V(s * (0.32 + 0.95 * u), -0.62 - 0.16 * u - row * -0.07, 4.5 + 0.95 * sin(u * 2.2) - row * 0.05)
                a = s * (0.1 + 0.24 * u)
                ln = L * (1 - 0.3 * u)
                tt = bmesh.new()
                q = [tt.verts.new(c) for c in ((-w / 2, 0.05, 0), (w / 2, 0.05, 0), (w / 2, 0.05, -ln * 0.86), (0, 0.05, -ln), (-w / 2, 0.05, -ln * 0.86))]
                b = [tt.verts.new((c.co.x, -0.06, c.co.z)) for c in q]
                tt.faces.new(q)
                tt.faces.new(b[::-1])
                for i in range(5):
                    tt.faces.new((q[(i + 1) % 5], q[i], b[i], b[(i + 1) % 5]))
                bmesh.ops.recalc_face_normals(tt, faces=tt.faces)
                m.join(tt, Matrix.Translation(root) @ Matrix.Rotation(-a, 4, "Y") @ Matrix.Rotation(s * 0.18, 4, "Z"))
        m.tube([V(s * 0.25, -0.5, 4.1), V(s * 0.5, -0.72, 5.1), V(s * 1.0, -0.8, 5.5), V(s * 1.4, -0.78, 5.1)], [0.2, 0.2, 0.17, 0.08], 6)


@kit("Pedestal", 40)
def _(m):  # каменная чаша под ключ: верх на 3.05
    m.box(1.7, 1.7, 0.3, 0, 0, 0.15, bevel=0.07)
    m.lathe([(0.62, 0.3), (0.5, 0.5), (0.4, 0.7), (0.36, 1.8), (0.5, 2.1), (0.42, 2.25), (0.75, 2.5), (1.12, 2.85), (1.18, 3.05), (0, 3.05)], 14)


@kit("Urn", 40)
def _(m):  # каменная ваза высотой 3.2
    m.box(1.7, 1.7, 0.8, 0, 0, 0.4, bevel=0.08)
    m.lathe([(0.5, 0.8), (0.55, 0.95), (0.28, 1.15), (0.3, 1.35), (0.72, 1.75), (0.9, 2.3), (0.78, 2.7), (0.98, 2.95), (1.0, 3.1), (0.84, 3.1), (0.78, 2.85), (0, 2.85)], 14)


@kit("Bench", 40)
def _(m):  # каменная скамья 6 x 1.8 x 1.9
    m.box(6, 1.8, 0.32, 0, 0, 1.75, bevel=0.09)
    for x in (-2.2, 2.2):
        m.box(0.6, 1.5, 0.3, x, 0, 0.15, bevel=0.06)
        m.box(0.42, 1.1, 1.2, x, 0, 0.9, bevel=0.1)
        m.box(0.6, 1.5, 0.22, x, 0, 1.5, bevel=0.06)


@kit("WallCap", 40)
def _(m):  # гранёная верхушка столба 2.6 x 2.6 x 1.9
    m.box(2.6, 2.6, 0.35, 0, 0, 0.17, bevel=0.08)
    m.lathe([(1.5, 0.35), (0.9, 0.75), (0.34, 1.0), (0.5, 1.25), (0.5, 1.5), (0.26, 1.8), (0, 1.95)], 10)


# ---------------------------------------------------------------- садовые мелочи
@kit("Barrow", 40)
def _(m):  # тачка, колесо вперёд: 2.6 x 6 x 2.6
    t = bmesh.new()
    a = [t.verts.new(c) for c in ((-0.75, -0.8, 1.05), (0.75, -0.8, 1.05), (0.75, 1.1, 1.05), (-0.75, 1.1, 1.05))]
    b = [t.verts.new(c) for c in ((-1.15, -1.3, 2.05), (1.15, -1.3, 2.05), (1.15, 1.9, 2.25), (-1.15, 1.9, 2.25))]
    c = [t.verts.new((v.co.x * 0.92, v.co.y * 0.94 + 0.02, v.co.z)) for v in b]
    d = [t.verts.new((v.co.x * 0.95, v.co.y * 0.95, v.co.z + 0.1)) for v in a]
    t.faces.new(a[::-1])
    t.faces.new(d)
    for i in range(4):
        j = (i + 1) % 4
        t.faces.new((a[i], a[j], b[j], b[i]))
        t.faces.new((b[i], b[j], c[j], c[i]))
        t.faces.new((c[i], c[j], d[j], d[i]))
    m.join(t)
    for s in (-1, 1):
        m.tube([V(s * 0.35, 2.3, 0.75), V(s * 0.7, 0.6, 0.95), V(s * 0.95, -1.4, 1.35), V(s * 1.05, -3.0, 1.75)], [0.09, 0.1, 0.1, 0.1], 6)
        m.tube([V(s * 0.8, -0.6, 1.1), V(s * 0.9, -0.9, 0)], [0.09, 0.08], 5)
    m.join(cyl(0.75, 0.24, 16), Matrix.Translation((0, 2.35, 0.75)) @ Matrix.Rotation(pi / 2, 4, "Y"))
    m.join(cyl(0.1, 0.8, 8), Matrix.Translation((0, 2.35, 0.75)) @ Matrix.Rotation(pi / 2, 4, "Y"))


@kit("Can", 40)
def _(m):  # лейка высотой 1.7
    m.lathe([(0, 0), (0.52, 0), (0.5, 1.0), (0.36, 1.15), (0.34, 1.1), (0, 1.05)], 12)
    m.tube([V(0, 0.45, 0.2), V(0, 1.0, 0.7), V(0, 1.45, 1.35)], [0.11, 0.09, 0.07], 6)
    m.lathe([(0.07, 0), (0.22, 0.22), (0, 0.24)], 10, Matrix.Translation((0, 1.42, 1.3)) @ Matrix.Rotation(-0.7, 4, "X"))
    m.tube([V(0, 0.28, 1.12), V(0, 0.1, 1.6), V(0, -0.45, 1.55), V(0, -0.75, 1.0), V(0, -0.5, 0.4)], [0.05] * 5, 5)


@kit("Stump", 40)
def _(m):  # пень с торчащим топором делают две модели: пень и топор
    m.lathe([(1.5, -0.1), (1.12, 0.25), (0.95, 0.8), (0.92, 1.45), (0.82, 1.52), (0, 1.5)], 13, wobble=0.07)
    for i in range(5):
        a = i * 1.3
        m.tube([V(cos(a) * 0.8, sin(a) * 0.8, 0.4), V(cos(a) * 1.4, sin(a) * 1.4, 0.1), V(cos(a) * 2.0, sin(a) * 2.0, -0.15)], [0.3, 0.2, 0.06], 5)


@kit("Axe", 40)
def _(m):  # лезвие вошло в пень; рукоять назад и вверх
    m.tube([V(0, 0.1, 0.35), V(0, -1.2, 0.85), V(0, -2.4, 1.25)], [0.085, 0.075, 0.1], 6)
    t = bmesh.new()
    q = [t.verts.new(c) for c in ((0.13, -0.18, 0.62), (0.13, 0.3, 0.5), (0.0, 0.45, -0.3), (0.0, -0.35, -0.22), (-0.13, -0.18, 0.62), (-0.13, 0.3, 0.5))]
    for f in ((0, 3, 2, 1), (4, 5, 2, 3), (0, 1, 5, 4), (1, 2, 5), (0, 4, 3)):
        t.faces.new([q[i] for i in f])
    bmesh.ops.recalc_face_normals(t, faces=t.faces)
    m.join(t)


@kit("Shutter")
def _(m):  # ставня 1.7 x 6, петли по левому краю
    for x in (0.12, 1.58):
        m.box(0.24, 0.18, 6, x, 0, 3, bevel=0.03)
    for z in (0.15, 3.0, 5.85):
        m.box(1.3, 0.17, 0.3, 0.85, 0, z, bevel=0.03)
    for i in range(14):
        m.box(1.3, 0.22, 0.06, 0.85, 0, 0.5 + i * 0.385, Matrix.Rotation(-0.75, 4, "X"))


# Метки: по ним игра узнаёт, как набор повернулся и растянулся при загрузке (src/client/Decor.luau)
def ruler(name):
    return kit(name)(lambda m: m.box(1, 2, 3, 0, 0, 1.5))


ruler("Ruler0")
ruler("RulerX")
ruler("RulerY")

if __name__ == "__main__":
    for o in list(bpy.data.objects):
        if o.name not in KIT:
            bpy.data.objects.remove(o)
    order = [n for n in KIT if not n.startswith("Ruler")]
    KIT["Ruler0"].location = (0, 0, 0)
    KIT["RulerX"].location = (40, 0, 0)
    KIT["RulerY"].location = (0, 40, 0)
    total = 0
    bpy.context.view_layer.update()
    for i, n in enumerate(order):  # сетка 20 x 20 стад; место каждой знает и игра
        KIT[n].location = (20 * (i % 8), -20 * (1 + i // 8), 0)
        c = len(KIT[n].data.polygons)
        total += c
        s = KIT[n].dimensions
        print("%-10s %5d  %.2f x %.2f x %.2f" % (n, c, *s))
    print("моделей", len(order), "треугольников", total)
    here = __import__("os").path.dirname(__import__("os").path.abspath(__file__))
    with open(here + "/kit.json", "w") as f:  # место в наборе, размер и середина: читают tools/decor.luau и игра
        __import__("json").dump({n: [int(KIT[n].location.x), int(KIT[n].location.y), *(round(v, 4) for v in KIT[n].dimensions), *(round((min(c[a] for c in KIT[n].bound_box) + max(c[a] for c in KIT[n].bound_box)) / 2, 4) for a in range(3))] for n in KIT}, f, indent=0)
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[1])
    if len(sys.argv) > 2:
        for o in KIT.values():
            o.data.materials.clear()
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.fbx(filepath=sys.argv[2], use_selection=True, object_types={"MESH"}, apply_scale_options="FBX_SCALE_UNITS", bake_anim=False, mesh_smooth_type="FACE")
        print("fbx", __import__("os").path.getsize(sys.argv[2]))
