"""Садовник: модель, скелет и материалы целиком строятся кодом. 1 единица = 1 стад, вверх Z, лицом к -Y.
python tools/blender/gardener.py папка  ->  gardener.blend (нужен пакет bpy или blender -b --python)"""
import math, os, random, sys
import bpy
from mathutils import Matrix, Vector, noise

R = random.Random(7)
V = Vector
TAU = math.tau
sin, cos, pi = math.sin, math.cos, math.pi


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(t):
    t = max(0, min(1, t))
    return t * t * (3 - 2 * t)


def sample(keys, u):
    """кривая по опорным точкам (u, значения...) с плавным переходом (Catmull-Rom)"""
    n = len(keys)
    for i in range(n - 1):
        if u <= keys[i + 1][0] or i == n - 2:
            a, b = keys[i], keys[i + 1]
            p, q = keys[max(0, i - 1)], keys[min(n - 1, i + 2)]
            t = max(0, min(1, (u - a[0]) / (b[0] - a[0])))
            out = []
            for k in range(1, len(a)):
                m0 = (b[k] - p[k]) / max(b[0] - p[0], 1e-6) * (b[0] - a[0])
                m1 = (q[k] - a[k]) / max(q[0] - a[0], 1e-6) * (b[0] - a[0])
                out.append((2 * t**3 - 3 * t**2 + 1) * a[k] + (t**3 - 2 * t**2 + t) * m0 + (3 * t**2 - 2 * t**3) * b[k] + (t**3 - t**2) * m1)
            return out


def n3(p, s=1.0):
    return noise.noise(V(p) * s)


# ------------------------------------------------------------------ скелет
BONES = {}  # имя: (начало, конец, родитель)


def bone(name, a, b, parent=None):
    BONES[name] = (V(a), V(b), parent)


bone("Root", (0, 0, 0), (0, 0, 0.8))
bone("Pelvis", (0, 0.03, 4.0), (0, 0.03, 4.55), "Root")
bone("Spine1", (0, 0.03, 4.55), (0, 0.1, 5.4), "Pelvis")
bone("Spine2", (0, 0.1, 5.4), (0, 0.08, 6.5), "Spine1")
bone("Neck", (0, 0.04, 6.5), (0, -0.14, 6.98), "Spine2")
bone("Head", (0, -0.14, 6.98), (0, -0.2, 8.1), "Neck")
for s, n in ((-1, "R"), (1, "L")):
    bone("Clav" + n, (s * 0.15, 0.08, 6.42), (s * 0.86, 0.12, 6.4), "Spine2")
    bone("Arm" + n, (s * 0.86, 0.12, 6.4), (s * 1.12, 0.14, 4.72), "Clav" + n)
    bone("Fore" + n, (s * 1.12, 0.14, 4.72), (s * 1.22, -0.08, 3.12), "Arm" + n)
    bone("Hand" + n, (s * 1.22, -0.08, 3.12), (s * 1.24, -0.12, 2.6), "Fore" + n)
    for i, f in enumerate(("Index", "Middle", "Ring", "Pinky")):
        y = -0.29 + i * 0.125
        ln = (0.36, 0.41, 0.38, 0.3)[i]
        a = V((s * 1.24, y, 2.62 + abs(i - 1.2) * 0.02))
        b = a + V((s * 0.02, -0.02, -ln))
        c = b + V((-s * 0.03, -0.02, -ln * 0.95))
        bone(f + "1" + n, a, b, "Hand" + n)
        bone(f + "2" + n, b, c, f + "1" + n)
    a = V((s * 1.18, -0.3, 2.95))
    bone("Thumb1" + n, a, a + V((-s * 0.06, -0.16, -0.24)), "Hand" + n)
    bone("Thumb2" + n, a + V((-s * 0.06, -0.16, -0.24)), a + V((-s * 0.1, -0.2, -0.54)), "Thumb1" + n)
    bone("Thigh" + n, (s * 0.34, 0.03, 4.0), (s * 0.4, -0.02, 2.2), "Pelvis")
    bone("Shin" + n, (s * 0.4, -0.02, 2.2), (s * 0.42, 0.1, 0.45), "Thigh" + n)
    bone("Foot" + n, (s * 0.42, 0.1, 0.45), (s * 0.45, -0.75, 0.1), "Shin" + n)
    # полы плаща: каждая в два звена
    for f, y in (("Front", -0.4), ("Back", 0.52)):
        x = s * (0.42 if f == "Front" else 0.36)
        bone(f"Tail{f}1{n}", (x, y, 4.15), (x * 1.25, y * 1.25, 2.95), "Pelvis")
        bone(f"Tail{f}2{n}", (x * 1.25, y * 1.25, 2.95), (x * 1.45, y * 1.45, 1.5), f"Tail{f}1{n}")
bone("Apron1", (0, -0.52, 4.3), (0, -0.62, 3.2), "Pelvis")
bone("Apron2", (0, -0.62, 3.2), (0, -0.66, 2.1), "Apron1")
bone("Shears", (-1.24, -0.2, 2.42), (-1.24, -0.2, 1.4), "HandR")
bone("BladeA", (-1.24, -0.2, 1.4), (-1.24, -0.2, -0.3), "Shears")
bone("BladeB", (-1.24, -0.2, 1.4), (-1.24, -0.22, -0.3), "Shears")

# ------------------------------------------------------------------ геометрия
PARTS = []


class Part:
    def __init__(self, name, mat, bones, power=5, group="Body"):
        self.name, self.mat, self.bones, self.power, self.group = name, mat, bones, power, group
        self.v, self.f, self.w = [], [], {}
        PARTS.append(self)

    def grid(self, rows, close=True, cap0=False, cap1=False):
        """rows — ряды точек одинаковой длины"""
        o, n = len(self.v), len(rows[0])
        for r in rows:
            self.v += [V(p) for p in r]
        for i in range(len(rows) - 1):
            for j in range(n if close else n - 1):
                k = (j + 1) % n
                self.f.append((o + i * n + j, o + i * n + k, o + (i + 1) * n + k, o + (i + 1) * n + j))
        for on, i in ((cap0, 0), (cap1, len(rows) - 1)):
            if on:
                c = len(self.v)
                self.v.append(sum((V(p) for p in rows[i]), V((0, 0, 0))) / n)
                for j in range(n):
                    a, b = o + i * n + j, o + i * n + (j + 1) % n
                    self.f.append((b, a, c) if i == 0 else (a, b, c))
        return o

    def tube(self, pts, radii, n=8, caps=True, squash=1.0, up=(0, 1, 0)):
        rows = []
        u = V(up)
        for i, p in enumerate(pts):
            d = (V(pts[min(i + 1, len(pts) - 1)]) - V(pts[max(i - 1, 0)])).normalized()
            x = d.cross(u)
            if x.length < 0.05:
                x = d.cross(V((1, 0, 0)))
            x.normalize()
            y = x.cross(d).normalized()
            rows.append([V(p) + x * cos(a) * radii[i] + y * sin(a) * radii[i] * squash for a in (TAU * j / n for j in range(n))])
        return self.grid(rows, True, caps, caps)

    def solid(self, t):
        """толщина тонкому листу: внутренняя сторона и край"""
        me = bpy.data.meshes.new("tmp")
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        ob = bpy.data.objects.new("tmp", me)
        bpy.context.collection.objects.link(ob)
        m = ob.modifiers.new("s", "SOLIDIFY")
        m.thickness, m.offset, m.use_quality_normals = t, -1, True
        ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        q = ev.to_mesh()
        self.v, self.f = [p.co.copy() for p in q.vertices], [tuple(f.vertices) for f in q.polygons]
        ev.to_mesh_clear()
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)


def coat_ring(z):
    """сечение корпуса на высоте z: центр по Y, полуоси"""
    return sample([(3.7, 0.05, 0.62, 0.46), (4.2, 0.03, 0.56, 0.41), (4.7, 0.03, 0.56, 0.41), (5.2, 0.08, 0.66, 0.46), (5.7, 0.15, 0.79, 0.52), (6.15, 0.17, 0.84, 0.5), (6.45, 0.12, 0.7, 0.42), (6.7, 0.02, 0.45, 0.34), (6.95, -0.09, 0.3, 0.29)], z)


def coat_at(z, a, off=0.0):
    """точка на плаще; a = 0 — спереди (-Y), растёт влево"""
    cy, rx, ry = coat_ring(z)
    e = 2.3
    x, y = sin(a), -cos(a)
    k = (abs(x) ** e + abs(y) ** e) ** (-1 / e)
    f = 0.03 * sin(a * 7 + z * 3 + 2 * n3((x, y, z), 0.8)) * smooth((6.3 - z) / 1.5) + 0.05 * n3((x * 1.3, y * 1.3, z * 1.6), 1.2)
    return V((x * k * (rx + off + f), cy + y * k * (ry + off + f), z))


ARMS = ["ClavL", "ClavR"]
# корпус плаща
p = Part("Coat", "coat", ["Pelvis", "Spine1", "Spine2", "Neck", *ARMS])
p.grid([[coat_at(lerp(3.75, 6.92, i / 17), TAU * j / 26) for j in range(26)] for i in range(18)], True, False, True)

# полы плаща: разрез спереди, рваный край
p = Part("Skirt", "coat", ["Pelvis"] + [f"Tail{f}{i}{s}" for f in ("Front", "Back") for i in (1, 2) for s in "LR"], 4)
cols, rowsn = 42, 9
hem = [1.35 + 0.32 * n3((sin(TAU * j / cols) * 3, cos(TAU * j / cols) * 3, 1.7), 1.1) + (R.random() * 0.3 if j % 3 else -0.12) for j in range(cols + 1)]
rows = []
for i in range(rowsn + 1):
    row = []
    u = i / rowsn
    for j in range(cols + 1):
        a = lerp(0.36, TAU - 0.36, j / cols)
        z = lerp(4.42, hem[j], u)
        q = smooth(u)
        rx, ry = lerp(0.6, 1.0, u ** 0.8), lerp(0.45, 0.86, u ** 0.8)
        fold = (0.13 * sin(a * 9 + 1.5 * n3((a, 0, 0), 1.3)) + 0.06 * sin(a * 17 + 2)) * q + 0.09 * n3((a * 1.5, z, 5), 1.3) * q
        row.append(V((sin(a) * (rx + fold), 0.05 - cos(a) * (ry + fold), z)))
    rows.append(row)
p.grid(list(reversed(rows)), False)
p.solid(0.045)

# накидка на плечах, рваная
p = Part("Cape", "coat2", ["Spine2", "Neck", "ClavL", "ClavR", "ArmL", "ArmR"], 3.2)
cols = 36
rows = []
edge = [R.uniform(-0.1, 0.14) + 0.12 * n3((sin(TAU * j / cols) * 2, cos(TAU * j / cols) * 2, 9), 1.3) for j in range(cols)]
for i in range(8):
    u = i / 7
    row = []
    for j in range(cols):
        a = TAU * j / cols
        side = abs(sin(a))
        r = sample([(0, 0.33, 0.33), (0.3, 0.68, 0.48), (0.6, 1.14, 0.63), (0.8, 1.32, 0.71), (1, 1.4, 0.78)], u)
        z = sample([(0, 6.92), (0.3, 6.74), (0.6, 6.56), (0.8, 6.28), (1, 5.92)], u)[0] - (1 - side) * 0.28 * u + edge[j] * smooth((u - 0.6) / 0.4)
        f = (0.05 * sin(a * 11 + 1) + 0.05 * sin(a * 6)) * smooth(u * 1.3)
        cy = lerp(-0.06, 0.17, smooth(u * 1.6))
        row.append(V((sin(a) * (r[0] + f), cy - cos(a) * (r[1] + f), z)))
    rows.append(row)
p.grid(list(reversed(rows)), True)
p.solid(0.05)

# поднятый воротник
p = Part("Collar", "coat", ["Neck", "Spine2"], 3)
rows = []
for i in range(5):
    u = i / 4
    rows.append([V((sin(a) * lerp(0.36, 0.56, u), lerp(-0.04, 0.02, u) - cos(a) * lerp(0.35, 0.47, u), lerp(6.72, 7.13 - 0.22 * max(0, cos(a)) + 0.04 * sin(a * 5), u))) for a in (lerp(0.42, TAU - 0.42, j / 26) for j in range(27))])
p.grid(rows, False)
p.solid(0.05)

# кожаный фартук
p = Part("Apron", "leather", ["Spine1", "Spine2", "Pelvis", "Apron1", "Apron2"], 4)
rows = []
for i in range(14):
    u = i / 13
    z = lerp(6.0, 2.0, u)
    half = sample([(0, 0.36), (0.18, 0.44), (0.42, 0.62), (0.7, 0.68), (1, 0.72)], u)[0]
    row = []
    for j in range(9):
        t = j / 8 * 2 - 1
        x = t * half
        if z > 4.3:
            cy, rx, ry = coat_ring(z)
            a = math.asin(max(-0.96, min(0.96, x / (rx + 0.08))))
            y = coat_at(z, a, 0.075).y
        else:
            y = lerp(coat_at(4.3, x / 0.7, 0.075).y, -0.74 + 0.2 * t * t, smooth((4.3 - z) / 1.2)) + 0.05 * sin(x * 9 + z) * smooth((4.0 - z) / 2)
        row.append(V((x, y, z + (0.07 * n3((x * 5, 0, 3)) - 0.14 * t * t) * smooth((u - 0.85) / 0.15))))
    rows.append(row)
p.grid(list(reversed(rows)), False)
p.solid(0.045)
# карман, ремень и лямки
p = Part("Pocket", "leather2", ["Apron1", "Pelvis"], 4)
rows = [[V((x, lerp(-0.62, -0.75, smooth((3.95 - z) / 0.7)) - 0.05 - 0.07 * (1 - (x / 0.42) ** 4), z)) for x in (lerp(-0.42, 0.42, j / 8) for j in range(9))] for z in (3.1, 3.2, 3.5, 3.8, 3.86)]
p.grid(rows, False)
p.solid(0.05)
p = Part("Belt", "leather2", ["Pelvis", "Spine1"], 3)
p.grid([[coat_at(z, TAU * j / 28, o) for j in range(28)] for z, o in ((4.2, 0.0), (4.26, 0.13), (4.48, 0.13), (4.58, 0.0))])
p = Part("Buckle", "iron", ["Pelvis"])
q = coat_at(4.39, 0, 0.15)
p.tube([q + V((0.13 * x, 0, 0.13 * z)) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))], [0.025] * 5, 6)
for s in (-1, 1):
    p = Part("Strap", "leather2", ["Spine2", "Spine1", "Neck"], 4)
    p.tube([coat_at(z, s * a, 0.09) for z, a in ((5.95, 0.42), (6.15, 0.42), (6.35, 0.5), (6.55, 0.7))], [0.055] * 4, 6, True, 0.35)

# рукава
for s, n in ((-1, "R"), (1, "L")):
    p = Part("Sleeve" + n, "coat", ["Clav" + n, "Arm" + n, "Fore" + n, "Hand" + n], 5)
    A, B, C = BONES["Arm" + n][0], BONES["Arm" + n][1], BONES["Fore" + n][1]
    rows = []
    N = 21
    for i in range(N):
        u = i / (N - 1)
        c = V(sample([(0, *(A + V((-s * 0.12, 0, 0.1)))), (0.12, *(A + V((s * 0.03, 0, -0.12)))), (0.5, *B), (0.96, *C), (1, *(C + V((0, 0, -0.06))))], u))
        r = sample([(0, 0.2), (0.1, 0.28), (0.25, 0.3), (0.5, 0.255), (0.62, 0.25), (0.86, 0.225), (0.93, 0.27), (1, 0.29)], u)[0]
        wr = 0.035 * math.exp(-((u - 0.5) / 0.12) ** 2) + 0.022
        row = []
        for j in range(12):
            a = TAU * j / 12
            f = wr * sin(u * 75 + 1.6 * sin(a + s)) + 0.035 * n3((cos(a), sin(a), u * 6 + s * 5), 1.4)
            row.append(c + V((cos(a) * (r + f), sin(a) * (r + f), (0.05 * R.random() - 0.03) if i == N - 1 else 0)))
        rows.append(row)
    p.grid(list(reversed(rows)), True, False, True)
    # изнанка манжеты
    p.grid([[c + (q - c) * k + V((0, 0, dz)) for q in rows[-1]] for c in [C] for k, dz in ((0.55, 0.3), (0.8, 0.02), (1, 0))])
    # бинт на запястье
    p = Part("Wrap" + n, "burlap", ["Hand" + n, "Fore" + n], 5)
    H = BONES["Hand" + n]
    p.tube([lerp(H[0] + V((0, 0, 0.12)), H[1], t) + V((0, -0.03, 0)) for t in (0, 0.12, 0.2, 0.3, 0.36, 0.48)], [0.14, 0.165, 0.15, 0.17, 0.155, 0.17], 10, False)
    # кисть
    p = Part("Hand" + n, "skin", ["Hand" + n], 5)
    rows = []
    for z, hy, hx, cy in ((3.02, 0.13, 0.11, -0.08), (2.92, 0.2, 0.12, -0.1), (2.78, 0.26, 0.12, -0.11), (2.64, 0.26, 0.11, -0.11), (2.57, 0.24, 0.08, -0.11)):
        rows.append([V((s * 1.235 + cos(a) * hx, cy + sin(a) * hy, z)) for a in (TAU * j / 12 for j in range(12))])
    p.grid(list(reversed(rows)), True, True, True)
    for f in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
        b1, b2 = BONES[f + "1" + n], BONES[f + "2" + n]
        k = 1.12 if f == "Thumb" else 0.88 if f == "Pinky" else 1
        p = Part(f + n, "skin", [f + "1" + n, f + "2" + n, "Hand" + n] if f != "Thumb" else [f + "1" + n, f + "2" + n], 7)
        a, b, c = b1[0], b1[1], b2[1]
        p.tube([a + V((0, 0, 0.06)), lerp(a, b, 0.35), lerp(a, b, 0.85), b, lerp(b, c, 0.15), lerp(b, c, 0.6), lerp(b, c, 0.92)], [x * k for x in (0.075, 0.066, 0.068, 0.076, 0.066, 0.056, 0.04)], 8)
        p = Part("Nail" + f + n, "nail", [f + "2" + n], 7)
        d = (c - b).normalized()
        p.tube([lerp(b, c, 0.8), lerp(b, c, 0.95), c + d * 0.1], [0.042 * k, 0.034 * k, 0.006], 6, True, 0.6)

# ноги и сапоги
for s, n in ((-1, "R"), (1, "L")):
    p = Part("Leg" + n, "trousers", ["Pelvis", "Thigh" + n, "Shin" + n], 5)
    A, B, C = BONES["Thigh" + n][0], BONES["Thigh" + n][1], BONES["Shin" + n][1]
    rows = []
    for i in range(19):
        u = i / 18
        c = V(sample([(0, *(A + V((-s * 0.04, 0, 0.35)))), (0.52, *B), (1, *(C + V((0, 0, 0.35))))], u))
        r = sample([(0, 0.36), (0.15, 0.36), (0.52, 0.27), (0.75, 0.27), (1, 0.24)], u)[0]
        rows.append([c + V((cos(a), sin(a), 0)) * (r + 0.02 * sin(u * 42 + 2 * sin(a)) + 0.04 * n3((cos(a), sin(a), u * 5 + s), 1.3)) for a in (TAU * j / 14 for j in range(14))])
    p.grid(list(reversed(rows)), True, False, True)
    p = Part("Boot" + n, "boot", ["Foot" + n, "Shin" + n], 5)
    x = s * 0.42
    rows = [[V((x + cos(a) * r, 0.1 + sin(a) * r * 1.08, z + 0.03 * sin(a * 3 + s))) for a in (TAU * j / 14 for j in range(14))] for z, r in ((1.32, 0.24), (1.36, 0.31), (1.28, 0.32), (1.0, 0.265), (0.75, 0.255), (0.5, 0.27), (0.3, 0.27))]
    p.grid(list(reversed(rows)), True, True, False)
    rows = []
    for y, w, h, z0 in ((0.42, 0.13, 0.14, 0.18), (0.38, 0.24, 0.26, 0.05), (0.12, 0.27, 0.42, 0.04), (-0.15, 0.27, 0.42, 0.04), (-0.42, 0.29, 0.34, 0.04), (-0.68, 0.29, 0.3, 0.05), (-0.88, 0.22, 0.24, 0.07), (-0.97, 0.1, 0.12, 0.12)):
        rows.append([V((x + s * 0.03 * -y + cos(a) * w * (1 if sin(a) > 0 else 1.04), y, z0 + max(0, 0.5 + 0.5 * sin(a)) ** 0.8 * h)) for a in (TAU * j / 12 for j in range(12))])
    p.grid(rows, True, True, True)
    p = Part("Sole" + n, "leather2", ["Foot" + n], 5)
    out = [(0.42, 0.14), (0.36, 0.25), (0.1, 0.27), (-0.15, 0.25), (-0.42, 0.3), (-0.7, 0.3), (-0.9, 0.22), (-1.0, 0.1)]
    ring = [(-w, y) for y, w in out] + [(w, y) for y, w in reversed(out)]
    p.grid([[V((x + s * 0.03 * -y + px, y, z)) for px, y in ring] for z in (0, 0.09)], True, True, True)

# голова: мешок, стянутый верёвкой
HC = V((0, -0.2, 7.43))


def sack(a, u, off=0.0):
    """a = 0 спереди; u: 0 — шея, 1 — макушка"""
    r, z, cy = sample([(0, 0.27, 6.86, -0.12), (0.1, 0.3, 6.95, -0.13), (0.24, 0.47, 7.09, -0.19), (0.45, 0.6, 7.36, -0.21), (0.65, 0.61, 7.64, -0.2), (0.84, 0.48, 7.92, -0.18), (0.95, 0.27, 8.05, -0.17), (1, 0.03, 8.08, -0.17)], u)
    x, y = sin(a), -cos(a)
    f = 0.035 * sin(a * 10 + 2.5 * n3((x, y, 1), 1.5)) * smooth((0.42 - u) / 0.4) + 0.05 * n3((x * 1.4, y * 1.4, z * 1.4), 1.3)
    f += 0.012 * sin(z * 22 + 3 * x)
    # вмятины глаз, лёгкий выступ носа, впалые щёки
    for s in (-1, 1):
        d = ((a if a < pi else a - TAU) - s * 0.47) ** 2 / 0.05 + (z - 7.46) ** 2 / 0.022
        f -= 0.07 * math.exp(-d)
        d = ((a if a < pi else a - TAU) - s * 0.72) ** 2 / 0.06 + (z - 7.2) ** 2 / 0.03
        f -= 0.05 * math.exp(-d)
    d = (a if a < pi else a - TAU) ** 2 / 0.03 + (z - 7.27) ** 2 / 0.04
    f += 0.06 * math.exp(-d)
    return V((x * (r + f + off), cy + y * (r * 1.02 + f + off), z))


p = Part("Sack", "burlap", ["Head", "Neck"], 4)
p.grid([[sack(TAU * j / 34, i / 21) for j in range(34)] for i in range(22)], True, False, True)
p = Part("SackHem", "burlap", ["Neck", "Head", "Spine2"], 3)
hemj = [R.uniform(-0.07, 0.09) for _ in range(30)]
p.grid([[V((sin(a) * (r + 0.05 * sin(a * 8) * u), cy - cos(a) * (r + 0.05 * sin(a * 8) * u), z + hemj[j] * u * u)) for j, a in enumerate(TAU * j / 30 for j in range(30))] for u, r, cy, z in ((1, 0.6, -0.1, 6.5), (0.6, 0.47, -0.1, 6.64), (0.2, 0.32, -0.12, 6.82), (0, 0.27, -0.12, 6.9))])
p.solid(0.03)
p = Part("Rope", "rope", ["Neck", "Head"], 3)
p.tube([V((sin(a) * 0.335, -0.125 - cos(a) * 0.335, 6.9 + 0.05 * sin(a * 0.5) + a / TAU * 0.05)) for a in (TAU * 2 * j / 32 for j in range(33))], [0.045] * 33, 5)
for x, l in ((-0.07, 0.62), (0.06, 0.45)):
    p.tube([V((x * (1 + t), -0.46 - 0.12 * t, 6.93 - l * t)) for t in (0, 0.25, 0.5, 0.75, 1)], [0.04, 0.036, 0.034, 0.034, 0.055], 6)
# прорези глаз, шов рта, шов на лбу
EYES = []
SGN = 1  # внешние углы глаз опущены или подняты
for s in (-1, 1):
    a = s * 0.47
    c = sack(a % TAU, 0.52)
    du, dz = sack((a + 0.16) % TAU, 0.52) - sack((a - 0.16) % TAU, 0.52), sack(a % TAU, 0.58) - sack(a % TAU, 0.46)
    nrm = du.cross(dz).normalized()
    side = nrm.cross(V((0, 0, 1))).normalized()
    up = side.cross(nrm)
    p = Part("Hole", "hole", ["Head"])
    prof = [(1, 0.022), (0.62, 0.03)]

    def on(t, k, o):
        """точка прорези прямо на поверхности мешка"""
        da = cos(t) * 0.3 * k * (1 + 0.1 * sin(3 * t))
        du = (sin(t) * 0.092 * (1 - 0.3 * max(0, sin(t))) - 0.035 * s * cos(t)) * k
        return sack((a + da) % TAU, 0.52 + du, o)

    ring = lambda k, o: [on(TAU * j / 14, k, o) for j in range(14)]
    p.grid([ring(1.12, 0.01), ring(1.0, 0.075), ring(0.55, 0.075)], True, False, True)
    EYES.append((c + nrm * 0.08, nrm))
    p = Part("Fray", "rope", ["Head"])
    for j in range(9):
        t = TAU * j / 9 + R.uniform(-0.2, 0.2)
        q0 = on(t, 1.22, 0.02)
        q1 = on(t, R.uniform(0.5, 0.75), 0.1)
        p.tube([q0, lerp(q0, q1, 0.5) + nrm * 0.02, q1], [0.012, 0.01, 0.006], 4)
p = Part("Mouth", "thread", ["Head"])
line = [sack((lerp(-0.72, 0.72, j / 16)) % TAU, 0.345 + 0.05 * (abs(j / 8 - 1) ** 2) + 0.012 * sin(j * 2.1), 0.035) for j in range(17)]
p.tube(line, [0.028 + 0.01 * sin(j * 1.7) for j in range(17)], 5)
for j in range(1, 16, 1):
    q, o = line[j], V((line[j].x * 0.8, line[j].y + 0.2, 0)).normalized()
    h = R.uniform(0.07, 0.12)
    k = R.uniform(-0.03, 0.03)
    p.tube([q + V((k, 0, h)) + o * 0.012, q + o * 0.045, q + V((-k, 0, -h)) + o * 0.0], [0.013, 0.016, 0.011], 4)
p = Part("Seam", "thread", ["Head"])
line = [sack(0.12 + 0.04 * sin(j), lerp(0.52, 0.8, j / 8), 0.01) for j in range(9)]
p.tube(line, [0.012] * 9, 4)
for q in line[1:-1:1]:
    p.tube([q + V((-0.07, 0.01, 0.015)), q + V((0, -0.02, 0)), q + V((0.07, 0.01, -0.015))], [0.01, 0.012, 0.01], 4)

# шляпа
TILT = Matrix.Translation(V((0, -0.15, 8.0))) @ Matrix.Rotation(0.02, 4, "X") @ Matrix.Rotation(-0.07, 4, "Y")
p = Part("Hat", "felt", ["Head"])


def brim(a, u):
    r = lerp(0.56, 1.42 + 0.05 * sin(a * 3 + 1), u)
    if abs((a - 2.2 + pi) % TAU - pi) < 0.13 and u > 0.7:
        r -= 0.2 * (u - 0.7) / 0.3
    z = -0.02 - 0.17 * u * u + 0.09 * sin(a * 2 + 0.6) * u * u + 0.04 * sin(a * 5) * u - 0.07 * max(0, cos(a)) * u
    return TILT @ V((sin(a) * r, -cos(a) * r, z))


N = 32
rows = [[brim(TAU * j / N, u) for j in range(N)] for u in (1, 0.82, 0.6, 0.36, 0.14, 0)]
p.grid(rows)
p.solid(0.05)
rows = []
for r, z in ((0.57, -0.03), (0.585, 0.06), (0.575, 0.2), (0.55, 0.4), (0.52, 0.6), (0.48, 0.72), (0.4, 0.77), (0.22, 0.73), (0.03, 0.7)):
    rows.append([TILT @ V((sin(a) * r * (0.95 + 0.03 * sin(a * 3)), -cos(a) * r * 1.05, z - (0.16 * math.exp(-(sin(a) * r / 0.13) ** 2) * smooth((z - 0.5) / 0.25)) + 0.02 * sin(a * 4 + z * 6))) for a in (TAU * j / N for j in range(N))])
p.grid(rows, True, False, True)
p = Part("Band", "leather2", ["Head"])
p.grid([[TILT @ V((sin(a) * r * 0.96, -cos(a) * r * 1.05, z)) for a in (TAU * j / 32 for j in range(24))] for r, z in ((0.59, 0.03), (0.612, 0.04), (0.6, 0.18), (0.575, 0.19))])
# засохшая роза за лентой
p = Part("Rose", "petal", ["Head"])
c = TILT @ V((0.52, -0.38, 0.22))
for k in range(9):
    a, r = k * 2.4, 0.03 + k * 0.012
    o = c + V((cos(a) * r, sin(a) * r * 0.8, 0.02 * k % 0.05))
    p.grid([[o + V((cos(a + t) * q * 0.9, sin(a + t) * q * 0.9, h + 0.02 * sin(t * 3))) for t in (-0.9, -0.3, 0.3, 0.9)] for q, h in ((0.02, -0.06), (0.075, 0.0), (0.085, 0.08))], False)
p.solid(0.012)
p = Part("Stem", "vine", ["Head"])
p.tube([c, c + V((0.02, 0.08, -0.1)), c + V((0.03, 0.25, -0.14)), c + V((0.0, 0.42, -0.1))], [0.02, 0.018, 0.016, 0.012], 5)

# колючая плеть на левой руке
p = Part("Vine", "vine", ["ForeL", "ArmL"], 6)
E_, W_ = BONES["ForeL"][0], BONES["ForeL"][1]
pts = []
for j in range(32):
    t = j / 31
    c = lerp(E_, W_, -0.12 + t * 0.95)
    a = t * TAU * 3.2
    pts.append(c + V((cos(a), sin(a), 0)) * (0.31 - 0.03 * t + 0.015 * sin(j)))
p.tube(pts, [lerp(0.04, 0.02, j / 31) for j in range(32)], 5)
for j in range(2, 31, 2):
    c = lerp(E_, W_, -0.12 + j / 31 * 0.95)
    d = (pts[j] - V((c.x, c.y, pts[j].z))).normalized()
    p.tube([pts[j], pts[j] + d * 0.11 + V((0, 0, 0.03))], [0.022, 0.002], 4)
p = Part("Leaves", "leaf", ["ForeL", "ArmL"], 6)
for j in range(4, 30, 5):
    c = lerp(E_, W_, -0.12 + j / 31 * 0.95)
    d = (pts[j] - V((c.x, c.y, pts[j].z))).normalized()
    t = V((-d.y, d.x, 0.4)).normalized()
    o = pts[j] + d * 0.02
    p.grid([[o + t * l + d.cross(t) * w + d * h for w in (-ww, 0, ww)] for l, ww, h in ((0, 0.005, 0), (0.07, 0.06, 0.03), (0.16, 0.055, 0.04), (0.25, 0.004, 0.0))], False)
p.solid(0.01)

# ножницы: кольца, гвоздь, длинные лезвия
SH = BONES["Shears"][0]
PIV = BONES["BladeA"][0]
for s, nm in ((-1, "BladeA"), (1, "BladeB")):
    o = V((0, s * 0.028, 0))
    p = Part("Ring" + nm, "iron", [nm], 5, "Shears")
    # половина ножниц плоская: в плоскости XZ, лезвие уходит на другую сторону от кольца
    c = V((PIV.x + s * 0.26, PIV.y, SH.z + 0.08)) + o
    p.tube([c + V((cos(a) * 0.2, 0, sin(a) * 0.27)) for a in (TAU * j / 18 for j in range(19))], [0.045] * 19, 7, False)
    p.tube([c + V((-s * 0.03, 0, -0.26)), lerp(c, PIV + o, 0.55) + V((s * 0.02, 0, 0)), PIV + o + V((s * 0.03, 0, 0.16)), PIV + o], [0.05, 0.06, 0.09, 0.12], 7, True, 0.4)
    p = Part("Edge" + nm, "steel", [nm], 5, "Shears")
    rows = []
    for t, w0, w1 in ((0, -0.11, 0.12), (0.08, -0.05, 0.17), (0.3, -0.035, 0.17), (0.6, -0.025, 0.135), (0.85, -0.015, 0.08), (1, -0.004, 0.005)):
        z = PIV.z - 1.75 * t
        x0, x1 = PIV.x - s * w0 - s * 0.0, PIV.x - s * w1
        rows.append([V((x0, PIV.y + o.y * 0.3, z)), V((lerp(x0, x1, 0.6), PIV.y + o.y * 1.9, z)), V((x1, PIV.y + o.y * 1.7, z)), V((x1, PIV.y + o.y * 0.3, z))])
    p.grid(rows, True, True, True)
p = Part("Bolt", "iron", ["Shears"], 5, "Shears")
p.tube([PIV + V((0, y, 0)) for y in (-0.1, -0.085, 0.085, 0.1)], [0.05, 0.075, 0.075, 0.05], 10, True, 1, (0, 0, 1))


# ------------------------------------------------------------------ материалы
def material(name, base, dark, rough, bump, scale, extra=None, metal=0.0, dirt=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    N = lambda kind, **kw: _node(t, kind, kw)
    L = t.links.new
    out, sh = N("ShaderNodeOutputMaterial"), N("ShaderNodeBsdfPrincipled")
    L(sh.outputs[0], out.inputs[0])
    geo = N("ShaderNodeTexCoord")
    pos = geo.outputs["Object"]
    big, fine = N("ShaderNodeTexNoise"), N("ShaderNodeTexNoise")
    for q, sc, det in ((big, scale * 0.35, 6), (fine, scale * 3.2, 4)):
        L(pos, q.inputs["Vector"])
        q.inputs["Scale"].default_value, q.inputs["Detail"].default_value = sc, det
    mix = N("ShaderNodeValToRGB")
    mix.color_ramp.elements[0].position, mix.color_ramp.elements[1].position = 0.34, 0.68
    mix.color_ramp.elements[0].color, mix.color_ramp.elements[1].color = (*dark, 1), (*base, 1)
    L(big.outputs[0], mix.inputs[0])
    col = mix.outputs[0]
    height = fine.outputs[0]

    def blend(a, b, fac, mode="MIX"):
        q = N("ShaderNodeMix", data_type="RGBA", blend_type=mode)
        for i, v in ((0, fac), (6, a), (7, b)):
            if hasattr(v, "links"):
                L(v, q.inputs[i])
            else:
                q.inputs[i].default_value = v if i == 0 else (*v, 1)
        return q.outputs[2]

    def ramp(src, a, b):
        q = N("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        L(src, q.inputs[0])
        q.inputs[1].default_value, q.inputs[2].default_value = a, b
        return q.outputs[0]

    def calc(op, a, b=0.0):
        q = N("ShaderNodeMath", operation=op)
        for i, v in ((0, a), (1, b)):
            if hasattr(v, "links"):
                L(v, q.inputs[i])
            else:
                q.inputs[i].default_value = v
        return q.outputs[0]

    if extra == "weave":  # мешковина и ткань: нити крест-накрест
        waves = []
        for ax in ("X", "Z", "Y"):
            w = N("ShaderNodeTexWave", bands_direction=ax)
            L(pos, w.inputs["Vector"])
            w.inputs["Scale"].default_value, w.inputs["Distortion"].default_value, w.inputs["Detail"].default_value = scale * 1.6, 1.2, 1
            waves.append(w.outputs["Fac"])
        weave = calc("MULTIPLY", calc("ADD", waves[0], waves[2]), calc("ADD", waves[1], 0.3))
        height = calc("ADD", calc("MULTIPLY", weave, 0.6), calc("MULTIPLY", fine.outputs[0], 0.5))
        col = blend(col, dark, calc("SUBTRACT", 0.55, calc("MULTIPLY", weave, 0.6)))
    if extra == "leather":
        c = N("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
        L(pos, c.inputs["Vector"])
        c.inputs["Scale"].default_value = scale * 6
        height = calc("ADD", calc("MULTIPLY", ramp(c.outputs[0], 0, 0.12), 0.16), calc("MULTIPLY", fine.outputs[0], 0.6))
        # потёртости и кровь
        s = N("ShaderNodeTexNoise")
        mp = N("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (5, 1, 0.8)
        L(pos, mp.inputs[0])
        L(mp.outputs[0], s.inputs["Vector"])
        s.inputs["Scale"].default_value, s.inputs["Detail"].default_value = 1.7, 8
        if name == "leather":
            sep = N("ShaderNodeSeparateXYZ")
            L(pos, sep.inputs[0])
            body = ramp(sep.outputs[2], 6.2, 4.3)
            col = blend(col, (0.075, 0.006, 0.004), calc("MULTIPLY", ramp(s.outputs[0], 0.52, 0.6), body))
    if extra == "metal":
        col = blend(col, (0.16, 0.055, 0.02), ramp(fine.outputs[0], 0.52, 0.66))
    # грязь снизу
    if dirt:
        sep = N("ShaderNodeSeparateXYZ")
        L(pos, sep.inputs[0])
        d = calc("MULTIPLY", ramp(calc("ADD", sep.outputs[2], calc("MULTIPLY", big.outputs[0], -1.6)), dirt - 0.6, -0.9), 0.85)
        col = blend(col, (0.075, 0.05, 0.03), d)
    # тени в складках и светлые потёртые рёбра
    ao = N("ShaderNodeAmbientOcclusion", samples=8)
    ao.inputs["Distance"].default_value = 0.6
    col = blend(col, (0, 0, 0), calc("MULTIPLY", calc("SUBTRACT", 1.0, ramp(ao.outputs["AO"], 0.15, 0.95)), 0.8))
    pt = N("ShaderNodeNewGeometry")
    col = blend(col, tuple(min(1, c * 2.6 + 0.02) for c in base), calc("MULTIPLY", ramp(pt.outputs["Pointiness"], 0.52, 0.6), 0.55))
    b = N("ShaderNodeBump")
    b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = bump, 0.03
    L(height, b.inputs["Height"])
    L(b.outputs[0], sh.inputs["Normal"])
    L(col, sh.inputs["Base Color"])
    sh.inputs["Roughness"].default_value, sh.inputs["Metallic"].default_value = rough, metal
    return m


def _node(t, kind, kw):
    q = t.nodes.new(kind)
    for k, v in kw.items():
        setattr(q, k, v)
    return q


def materials():
    return {
        "coat": material("coat", (0.052, 0.046, 0.04), (0.022, 0.02, 0.02), 0.92, 0.5, 9, "weave", 0, 2.6),
        "coat2": material("coat2", (0.06, 0.056, 0.046), (0.026, 0.026, 0.024), 0.95, 0.6, 9, "weave"),
        "leather": material("leather", (0.15, 0.078, 0.04), (0.06, 0.03, 0.018), 0.55, 0.6, 7, "leather", 0, 1.5),
        "leather2": material("leather2", (0.075, 0.042, 0.024), (0.03, 0.018, 0.012), 0.5, 0.5, 9, "leather"),
        "burlap": material("burlap", (0.42, 0.3, 0.17), (0.2, 0.13, 0.07), 0.95, 0.9, 13, "weave"),
        "rope": material("rope", (0.27, 0.19, 0.1), (0.12, 0.08, 0.045), 0.95, 0.7, 22, "weave"),
        "thread": material("thread", (0.022, 0.014, 0.011), (0.01, 0.006, 0.005), 0.8, 0.3, 20),
        "hole": material("hole", (0.003, 0.002, 0.002), (0.001, 0.001, 0.001), 1, 0, 5),
        "felt": material("felt", (0.034, 0.029, 0.025), (0.014, 0.012, 0.011), 0.97, 0.5, 14),
        "skin": material("skin", (0.12, 0.085, 0.062), (0.032, 0.022, 0.017), 0.65, 0.5, 12),
        "nail": material("nail", (0.07, 0.055, 0.04), (0.03, 0.02, 0.016), 0.4, 0.2, 12),
        "trousers": material("trousers", (0.04, 0.04, 0.046), (0.018, 0.018, 0.022), 0.95, 0.5, 10, "weave", 0, 2.2),
        "boot": material("boot", (0.055, 0.036, 0.024), (0.02, 0.013, 0.01), 0.5, 0.6, 8, "leather", 0, 1.3),
        "vine": material("vine", (0.06, 0.055, 0.025), (0.03, 0.022, 0.012), 0.8, 0.4, 16),
        "leaf": material("leaf", (0.075, 0.075, 0.025), (0.06, 0.035, 0.014), 0.8, 0.3, 14),
        "petal": material("petal", (0.06, 0.008, 0.01), (0.022, 0.005, 0.006), 0.8, 0.3, 12),
        "iron": material("iron", (0.1, 0.09, 0.085), (0.035, 0.03, 0.028), 0.5, 0.5, 10, "metal", 0.7),
        "steel": material("steel", (0.36, 0.35, 0.34), (0.14, 0.12, 0.11), 0.36, 0.25, 8, "metal", 0.85),
    }


# ------------------------------------------------------------------ сборка
COAT = ["Pelvis", "Spine1", "Spine2", "Neck", "ClavL", "ClavR"]


def share(q, bones, power):
    w = sorted(((1 / (near(q, *BONES[b][:2]) + 0.02) ** power, b) for b in bones), reverse=True)[:4]
    t = sum(x for x, _ in w)
    return {b: x / t for x, b in w}


def weigh(p, q):
    """веса точки; фартук, ремень и лямки держатся за те же кости, что и плащ под ними, иначе он протыкает их"""
    if p.name in ("Belt", "Buckle", "Strap"):
        return share(q, COAT, 5)
    if p.name in ("Apron", "Pocket"):
        k = smooth((4.4 - q.z) / 0.35)
        w = {b: x * (1 - k) for b, x in share(q, COAT, 5).items()}
        low = smooth((3.45 - q.z) / 0.5)
        w["Apron1"], w["Apron2"] = k * (1 - low), k * low
        best = sorted(w.items(), key=lambda i: -i[1])[:4]
        t = sum(x for _, x in best)
        return {b: x / t for b, x in best}
    return share(q, p.bones, p.power)


def near(p, a, b):
    d = b - a
    t = max(0, min(1, (p - a).dot(d) / max(d.length_squared, 1e-9)))
    return (p - a - d * t).length


def build():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    mats = materials()
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (a, b, par) in BONES.items():
        e = arm.data.edit_bones.new(n)
        e.head, e.tail = a, b
        e.roll = 0
        if par:
            e.parent = arm.data.edit_bones[par]
    bpy.ops.object.mode_set(mode="OBJECT")
    made = {}
    for group in ("Body", "Shears"):
        verts, faces, fm, weights, names = [], [], [], [], []
        for p in PARTS:
            if p.group != group:
                continue
            o = len(verts)
            if p.mat not in names:
                names.append(p.mat)
            verts += [tuple(q) for q in p.v]
            faces += [tuple(o + i for i in f) for f in p.f]
            fm += [names.index(p.mat)] * len(p.f)
            for q in p.v:
                weights.append([(b, x) for b, x in weigh(p, q).items() if x > 0.02])
        me = bpy.data.meshes.new(group)
        me.from_pydata(verts, [], faces)
        for n in names:
            me.materials.append(mats[n])
        me.polygons.foreach_set("material_index", fm)
        me.validate()
        ob = bpy.data.objects.new(group, me)
        bpy.context.collection.objects.link(ob)
        gs = {}
        for i, w in enumerate(weights):
            for b, x in w:
                if b not in gs:
                    gs[b] = ob.vertex_groups.new(name=b)
                gs[b].add([i], x, "REPLACE")
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(48))
        ob.select_set(False)
        ob.parent = arm
        ob.modifiers.new("Rig", "ARMATURE").object = arm
        me.calc_loop_triangles()
        made[group] = len(me.loop_triangles)
    # глаза светятся
    glow = bpy.data.materials.new("eye")
    glow.use_nodes = True
    b = glow.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (1, 0.93, 0.75, 1)
    b.inputs["Emission Color"].default_value = (1, 0.9, 0.68, 1)
    b.inputs["Emission Strength"].default_value = 9
    for i, (c, n) in enumerate(EYES):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.043, location=c)
        e = bpy.context.object
        e.name = "Eye" + "RL"[i]
        e.scale = (1, 0.55, 0.8)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        e.data.materials.append(glow)
        m = e.matrix_world.copy()
        e.parent, e.parent_type, e.parent_bone = arm, "BONE", "Head"
        bpy.context.view_layer.update()
        e.matrix_world = m
    print("глаза:", [(tuple(round(x, 3) for x in c), tuple(round(x, 3) for x in n)) for c, n in EYES])
    print("треугольников:", made, "костей:", len(BONES))
    return arm


if __name__ == "__main__":
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else sys.argv[1]
    os.makedirs(out, exist_ok=True)
    build()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.abspath(out), "gardener.blend"))
