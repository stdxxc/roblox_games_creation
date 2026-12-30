"""Постановка пяти серий. Каждый план — функция: строит место и возвращает кадр(t) для времени серии t."""
from world import *
HERE = os.path.dirname(os.path.abspath(__file__))
FPS = 24
sin, cos = math.sin, math.cos
UPR = Matrix.Rotation(PI / 2, 4, "Z")


def ease(t, a, b, x0=0., x1=1.):
    k = min(1, max(0, (t - a) / (b - a)))
    return x0 + (x1 - x0) * k * k * (3 - 2 * k)


def noise(t, s=0.):
    return (sin(t * 1.3 + s) + sin(t * 2.9 + s * 2.1) * .5 + sin(t * 5.3 + s * 3.7) * .25) / 1.75


def yaw_to(a, b):
    return math.atan2(a[0] - b[0], a[-1] - b[-1])


def mix(a, b, k):
    """поза между двумя: a, b — (имя, время)"""
    p, q = anim.ALL[a[0]](a[1]), anim.ALL[b[0]](b[1])
    r = {n: tuple(x + (y - x) * k for x, y in zip(p.get(n, (0, 0, 0)), q.get(n, (0, 0, 0)))) for n in set(p) | set(q)}
    anim.ALL["_mix"] = lambda t: dict(r)
    return "_mix"


class Stage:
    def __init__(self, cam):
        self.cam, self.W, self.G = cam, World(), Gardener()
        for n in ("mud", "grass"):
            material(n).node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .92
        self.torch = add_light("SPOT", (0, 0, 0), 0, (1, .9, .74), .08, (0, 0, -1), 62, 1, "torch")

    def eye(self, e, a, t, hand=.02, roll=0., torch=0., aim=None, push=0.):
        """камера с дрожью руки; torch — мощность фонарика"""
        e = Vector(e); a = Vector(a) + V3(noise(t, 1), noise(t, 2.3), noise(t, 4)) * hand * (Vector(a) - e).length
        self.e, self.a = e, a
        self.cam.matrix_world = look(e, a, roll + noise(t * .7, 7) * hand * .5)
        f = (a - e).normalized(); r = f.cross(V3(0, 1, 0)).normalized()
        self.torch.data.energy = torch
        self.torch.matrix_world = look(e + r * .5 + V3(0, -.6, 0) + f * push, Vector(aim) if aim else e + f * 12 + V3(noise(t * 1.6, 9), noise(t * 1.6, 3), 0) * .25)

    def held(self, o, d=2.2, x=0., y=0., roll=0.):
        """предмет перед камерой, лицом к ней"""
        f = (self.a - self.e).normalized(); r = f.cross(V3(0, 1, 0)).normalized(); u = r.cross(f)
        m = Matrix((-r, u, f)).transposed().to_4x4()
        put(o, Matrix.Translation(self.e + f * d + r * x + u * y) @ m @ Matrix.Rotation(roll, 4, "Z"))

    def note(self, o, t, d, light=75):
        """записка в руке: выше титров и ровно освещена"""
        self.held(o, d, .02 * noise(t, 3), .225 * d + .02 * noise(t, 5), .03 + .02 * noise(t, 8))
        c = B2R @ o.matrix_world.translation; f = (self.a - self.e).normalized(); r = f.cross(V3(0, 1, 0)).normalized()
        self.torch.data.energy = light * (1 + .05 * noise(t * 6))
        self.torch.matrix_world = look(self.e + r * .7 + V3(0, .5, 0), c)

    def facecam(self, d, side=0., up=0., t=0., hand=.008, low=0.):
        """камера прямо перед лицом, куда бы ни была повёрнута голова"""
        f = (B2R.to_3x3() @ self.G.fwd).normalized(); r = f.cross(V3(0, 1, 0)).normalized()
        self.eye(self.G.mid + f * d + r * side + V3(0, up, 0), self.G.mid + V3(0, -low, 0), t, hand)

    def moon(self, c, k=.3):
        add_light("SUN", (0, 0, 0), k, (.42, .6, 1)).matrix_world = look((c[0] + 35, 60, c[1] - 60), (c[0], 0, c[1]))

    def rim(self, at, frm, p=6000, col=(.5, .68, 1), ang=60):
        return add_light("SPOT", frm, p, col, .5, at, ang, 1, "rim")

    def outside(self, c, r=60, leaves=0, grass=9, moon=.3, reg=None, **k):
        self.W.build(c, r, leaves=leaves, grass=grass, reg=reg, **k); self.moon(c, moon)


def lunge(X, eye, floor, yaw, u, i, far=7., near=2.3, k=1.):
    """скример: он влетает лицом в камеру; yaw — куда смотрел игрок"""
    f = V3(-sin(yaw), 0, -cos(yaw)); d = far + (near - far) * min(1, u / .15)
    p = Vector(eye) + f * d; r = random.Random(i * 77)
    s = min(1, u / .15)
    X.G.pose((p.x, floor + .25 * sin(u * 40), p.z), yaw + PI, "scare", u, gaze=0)
    q = min(1, u / .12); f2 = (B2R.to_3x3() @ X.G.fwd).normalized()
    eye = Vector(eye).lerp(X.G.mid + f2 * near, q)
    X.eye(eye, X.G.mid + V3(r.uniform(-.1, .1), -.15 + r.uniform(-.1, .1), 0), 0, 0)
    X.cam.data.angle_y = math.radians(70 - 14 * s)
    X.G.lit(eye, 2.2 * k)
    return dict(scare=1)


def soil(X, c, n=9):
    """нора: кольцо комьев, дыра, насыпь и летящие крошки. Возвращает функцию (дыра 0..1, насыпь 0..1, дрожь, t, крошки)"""
    R = random.Random(int(c[0] * 7 + c[1])); C = (58, 43, 33)
    var = lambda: (lambda q: tuple(v * q for v in C))(R.uniform(.7, 1.25))
    ring = [((0, .1, 0), (.3, 5.4, 5.4), var(), UPR, "cyl")]
    for i in range(16):
        a, s = i / 16 * 2 * PI + R.uniform(-.2, .2), R.uniform(.7, 1.5); q = R.uniform(1.9, 2.5)
        ring.append(((cos(a) * q, .2, sin(a) * q), (s, s * .7, s * R.uniform(.7, 1.1)), var(), Matrix.Rotation(R.uniform(0, 6), 4, "Y"), "ball"))
    ring = box("ring", ring, "mud"); hole = box("hole", [((0, .29, 0), (.06, 3.3, 3.3), (2, 2, 3), UPR, "cyl")], "smooth")
    M = [((0, 0, 0), (4.4, 2, 4.4), var(), None, "ball")]
    for i in range(30):
        a, q, s = R.uniform(0, 6.28), R.uniform(0, 1.9) , R.uniform(.35, .9)
        M.append(((cos(a) * q, .95 * math.sqrt(max(0, 1 - (q / 2.2) ** 2)), sin(a) * q), (s, s * .6, s), var(), Matrix.Rotation(R.uniform(0, 6), 4, "Y"), "ball"))
    fill = box("fill", M, "mud")
    bits = [(box("bit", [((0, 0, 0), (s, s * .7, s), var())], "mud"), R.uniform(0, 1), R.uniform(0, 6.28), R.uniform(.6, 2.6), R.uniform(5, 10), s) for s in (R.uniform(.12, .42) for _ in range(26))]
    at = Matrix.Translation((c[0], 0, c[1]))

    def show(open_, mound, shake, t, fly=0., into=False):
        j = V3(noise(t * 9, 1), abs(noise(t * 11, 2)), noise(t * 10, 3)) * .12 * shake
        put(ring, at @ Matrix.Translation(j * .5) @ Matrix.Scale(max(.01, max(open_, mound * .9)), 4))
        put(hole, at @ Matrix.Scale(max(.01, open_), 4) if open_ > .02 else HIDE)
        put(fill, at @ Matrix.Translation(j) @ Matrix.Diagonal((mound, mound * (1 + .25 * shake * abs(noise(t * 8, 5))), mound, 1)) if mound > .02 else HIDE)
        for k, (b, p, a, q, v, s) in enumerate(bits):
            w = ((t * 1.35 + p) % 1) * .9
            if k >= fly * len(bits):
                put(b, HIDE); continue
            if into:  # землю сбрасывают в дыру
                y = 3.2 - 9 * w * w; r0 = q * .5
                put(b, at @ Matrix.Translation((cos(a) * r0, max(.2, y), sin(a) * r0)) @ Matrix.Rotation(t * 9 + k, 4, "X") @ Matrix.Scale(1.5, 4))
            else:
                y = .4 + v * w - 14 * w * w
                put(b, at @ Matrix.Translation((cos(a) * (1 + q * w * 1.6), y, sin(a) * (1 + q * w * 1.6))) @ Matrix.Rotation(t * 9 + k, 4, "X"))
    return show


NOHOLES = lambda p: "/Burrow" in p.path
PL = lambda f: os.path.join(HERE, "props", f + ".png")

# ================================================================ 1. Лишний на фото
FR = Matrix.Translation((-43.4, 14, 20.2)) @ Matrix.Rotation(math.radians(14), 4, "Y")
TILT = Matrix.Rotation(math.radians(8), 4, "X")
FN = (FR.to_3x3() @ V3(0, 0, -1)).normalized()
FC = FR @ V3(0, 4.8, .3)


def pieces(which="with"):
    P = [textured(f"ph_{which}_{k}", PL(f"photo_{which}_{k}"), 3.36, 4.2, .55) for k in range(4)]
    for k, o in enumerate(P): o["z"] = .015 * k  # обрывки не лежат в одной плоскости
    return P


def set_piece(o, k=1., swing=0., z=.0):
    """k: 0 — ещё летит снизу, 1 — на месте"""
    if k <= 0: return put(o, HIDE)
    q = (1 - k) ** 2
    put(o, FR @ Matrix.Translation((0 + swing * q * 2, 4.8 - 4.5 * q, -.02 + .2 - z - o["z"] - 2.5 * q)) @ TILT @ Matrix.Rotation(swing * q, 4, "Z"))


def gallery(X, lamps=1.):
    X.W.build((-49, 12), 24, (12, 28), lamps=8, k=lamps)
    X.rim((-46, 17, 16), (-60, 24, 4), 500, ang=70)


def e1_1(X):
    gallery(X)
    def f(t, i):
        k = ease(t, -.6, 3.1)
        e = Vector((-51.5, 19.2, 4)).lerp(Vector((-46.2, 19.2, 11.2)), k) + V3(0, .09 * abs(sin(t * 5)), 0)
        X.eye(e, FC + V3(0, -.3 * (1 - k), 0), t, .014, torch=1700)
    return f


def e1_2(X):
    gallery(X); P = pieces()
    T = (4.45, 6.15, 5.3)  # отец, дети, мать
    def f(t, i):
        X.eye(FC + FN * (5.7 - .35 * ease(t, 2.9, 7)) + V3(.1, -.2, 0), FC, t, .008, torch=620)
        for o, a, s in ((P[0], T[0], .5), (P[2], T[2], .6), (P[3], T[1], -.6)):
            set_piece(o, ease(t, a - .3, a), s)
        put(P[1], HIDE)
        return dict(hit=max(0, 1 - (t - max([a for a in T if t >= a] or [-9])) / .12))
    return f


def e1_3(X):
    gallery(X); P = pieces()
    tr = FR @ V3(-.8, 6.0, .1)
    def f(t, i):
        k = ease(t, 7.2, 9.7)
        X.eye((FC + FN * 5.2).lerp(tr + FN * 2.7, k), FC.lerp(tr, k), t, .008, torch=620 - 420 * k)
        for j in (0, 2, 3): set_piece(P[j])
        set_piece(P[1], ease(t, 9.4, 9.68), -.5, .01)
        return dict(hit=1 if 9.68 <= t < 9.85 else 0)
    return f


def e1_4(X):
    gallery(X); n = textured("back", PL("back"), 1.8, 2.4)
    def f(t, i):
        X.eye(FC + FN * 6 + V3(-.4, .4, 0), FC + V3(-1, -1.2, 0), t, .012, torch=420)
        X.note(n, t, 3.05 - .25 * ease(t, 10.7, 14.8))
    return f


def e1_5(X):
    gallery(X); P, Q = pieces(), pieces("without")
    tr = FR @ V3(-.75, 5.7, .1)
    def f(t, i):
        X.eye(tr + FN * (3.5 - .4 * ease(t, 14.7, 17.7)), tr, t, .008, torch=250)
        off = 16.35 < t < 16.47 or 16.55 < t < 16.75 or 16.85 < t < 16.95
        gone = t >= 16.6
        for j in range(4):
            set_piece((Q if gone else P)[j]); put((P if gone else Q)[j], HIDE)
        if off: X.torch.data.energy = 8
        return dict(dark=off)
    return f


E1EYE = FC + FN * 6.2 + V3(0, .3, 0)


def e1_6(X):
    gallery(X, .8); P = pieces("without")
    y0 = yaw_to(E1EYE, FC); g = E1EYE + FN * 5.8; g.y = 14
    def f(t, i):
        for j in range(4): set_piece(P[j])
        k = ease(t, 18.7, 20.35); yaw = y0 + PI * k + .02 * noise(t * 2)
        out = t > 17.95
        for o in X.W.lamps: o.data.energy = 0 if out else o.data["e0"]
        d = V3(-sin(yaw), -.02 + .16 * ease(t, 19.6, 20.5), -cos(yaw))
        X.eye(E1EYE, E1EYE + d * 8, t, .01, torch=0 if 17.95 < t < 18.25 or 18.35 < t < 18.42 else 620)
        X.G.pose(g, yaw_to(g, E1EYE), "loom", t - 17, gaze=0, glow=1 if t > 20.2 else .12)
        return dict(gaze=.4)
    return f


def e1_7(X):
    gallery(X, 0)
    y = yaw_to(E1EYE, FC) + PI
    return lambda t, i: lunge(X, E1EYE, 14, y, t - 20.95, i, 4.6)


# ================================================================ 2. Это не кроты
A2, B2 = (-79, -63), (-105, -43)


def bare(*C):
    """трава не растёт на норах"""
    return lambda x: math.hypot(x[0] - C[0][0], x[2] - C[0][1]) < 60 and all(math.hypot(x[0] - c[0], x[2] - c[1]) > 3 for c in C)


def e2_1(X):
    X.outside(A2, 60, reg=bare(A2), skip=NOHOLES, moon=.4); s = soil(X, A2); X.rim((A2[0], 1, A2[1]), (A2[0] + 14, 9, A2[1] - 16), 5000)
    def f(t, i):
        X.eye((A2[0] + 5.4 - .7 * t / 2.6, 1.5, A2[1] + 6.4 - .9 * t / 2.6), (A2[0], 1.3, A2[1]), t, .012, torch=900)
        p = .35 + .5 * abs(noise(t * 2.2, 1))
        s(0, .28 + .5 * ease(t, .1, 2.6), 1, t, .3 + p * .6)
        return dict(shake=.35)
    return f


def e2_2(X):
    X.outside(A2, 45, reg=bare(A2), skip=NOHOLES); s = soil(X, A2)
    e = box("eyes", [((x, 0, 0), (.13, .13, .13), (255, 232, 180), None, "ball") for x in (-.26, .26)], "neon")
    def f(t, i):
        k = ease(t, 2.5, 4.9)
        X.eye((A2[0] + 1.5 - .6 * k, 5.6 - 1.7 * k, A2[1] + 4.6 - 1.9 * k), (A2[0], .2, A2[1] - .1), t, .012, torch=1300)
        s(1, 0, 0, t)
        on = 3.75 < t < 4.05 or 4.17 < t < 4.72
        put(e, Matrix.Translation((A2[0] + .1, .4, A2[1])) @ Matrix.Rotation(.3, 4, "Y") if on else HIDE)
        return dict(hit=1 if 3.75 <= t < 3.85 else 0)
    return f


def climb(X, c, yaw, show, t, a, b, down):
    k = ease(t, a, b); s = k if down else 1 - k
    X.G.pose((c[0], 0, c[1]), yaw, mix(("rise", .15), ("loom" if not down else "stance", t), 1 - s), t, gaze=.3, sink=7.6 * s)


def e2_3(X):
    X.outside(A2, 60, reg=bare(A2), skip=NOHOLES, moon=.45); s = soil(X, A2); X.rim((A2[0], 5, A2[1]), (A2[0] - 12, 12, A2[1] - 14), 9000)
    e = (A2[0] + 7.5, 3.6, A2[1] + 10)
    def f(t, i):
        X.eye((e[0] - .5 * (t - 4.9), e[1], e[2]), (A2[0], 3.6 - 1.4 * ease(t, 5, 7.3), A2[1]), t, .01, torch=1500)
        climb(X, A2, yaw_to(A2, e) + .5, s, t, 5.2, 7.2, True)
        s(1, 0, 1, t, .75)
        return dict(shake=.3, gaze=.3)
    return f


def e2_4(X):
    X.outside(B2, 60, reg=bare(B2), skip=NOHOLES, moon=.45); s = soil(X, B2); X.rim((B2[0], 5, B2[1]), (B2[0] + 13, 12, B2[1] + 12), 9000)
    e = (B2[0] + 5, 2.4, B2[1] - 11)
    def f(t, i):
        X.eye(e, (B2[0], 2.6 + 1.6 * ease(t, 7.3, 8.7), B2[1]), t, .012, torch=1500)
        climb(X, B2, yaw_to(B2, e) - .3, s, t, 7.15, 8.75, False)
        s(1, 0, 1, t, 1)
        return dict(shake=.5, gaze=.4)
    return f


def shovel():
    return box("shovel", [((0, 1.6, 0), (.16, 3.6, .16), (120, 92, 62)), ((0, 3.4, 0), (.7, .16, .18), (120, 92, 62)), ((0, -.7, 0), (1, 1.3, .12), (92, 96, 100))], "wood")


def e2_5(X):
    X.outside(A2, 45, reg=bare(A2), skip=NOHOLES); s = soil(X, A2); sh = shovel()
    def f(t, i):
        w = sin(t * 5.2)
        X.eye((A2[0] - .6, 5.1 + .16 * w, A2[1] + 4.6), (A2[0], .5, A2[1] - .2), t, .012, torch=1300)
        k = ease(t, 9.0, 10.7)
        s(1 - ease(t, 10.0, 10.8), k, 0, t, .9 if t < 10.7 else 0, True)
        put(sh, Matrix.Translation((A2[0] + 1.25 - .5 * w, 1.6 + .8 * w, A2[1] + 1.7)) @ Matrix.Rotation(-.85 + .35 * w, 4, "X") @ Matrix.Rotation(.45, 4, "Z") if t < 10.8 else
            Matrix.Translation((A2[0] + 1.7, 1.4 - .3 * ease(t, 10.8, 11.1), A2[1] + 1.2)) @ Matrix.Rotation(.12, 4, "Z"))
    return f


def e2_6(X):
    """игрок над засыпанной норой; за спиной начинает шевелиться земля"""
    P0 = (A2[0], A2[1] + 6.2); D = (A2[0] - 4.9, A2[1] + 13.2)
    X.outside((A2[0], A2[1] + 8), 62, skip=NOHOLES, moon=.45, reg=bare(A2, D)); s, z = soil(X, A2), soil(X, D); sh = shovel()
    d = dude("hero", (64, 92, 120), (44, 50, 64), (222, 186, 148), (52, 36, 28)); X.rim((D[0], 4, D[1]), (D[0] - 9, 12, D[1] + 12), 14000)
    add_light("SPOT", (A2[0] - 5, 7, A2[1] - 4), 1700, (1, .88, .7), .3, (P0[0], 3.4, P0[1]), 40, 1)
    add_light("SPOT", (D[0] + 1, 5, D[1] - 9), 1500, (1, .84, .62), .3, (D[0], 2.5, D[1]), 45, 1)
    e = V3(A2[0] - 1.75, 3.4, A2[1] - 4.2)
    def f(t, i):
        k = ease(t, 12.9, 16.9)
        X.eye(e + V3(-.3 * k, .3 * k, 1.5 * k), (e.x + .55 - .5 * k, 3.5 + .2 * k, P0[1]), t, .009)
        s(0, 1, 0, t)
        put(d, Matrix.Translation((P0[0], .05 * sin(t * 2.2), P0[1])) @ Matrix.Rotation(.12, 4, "Y") @ Matrix.Rotation(-.06, 4, "X"))
        put(sh, Matrix.Translation((P0[0] + 1.6, 1.6, P0[1] - .6)))
        up = ease(t, 14.3, 16.9)
        z(1 if up > .1 else ease(t, 13.6, 14.4), .5 * ease(t, 13.4, 13.9) * (1 - ease(t, 14.0, 14.5)), 1, t, ease(t, 13.4, 14.2))
        if t > 14.2:
            X.G.pose((D[0], 0, D[1]), yaw_to(D, e), mix(("rise", .15), ("loom", t), up), t, gaze=.2 * up, glow=1 if t > 15.3 else .1, sink=7.8 * (1 - up))
        else: X.G.park()
        return dict(shake=.4 * ease(t, 13.5, 14), gaze=.35 if t > 15.3 else 0)
    return f


def e2_7(X):
    X.outside((A2[0], A2[1] + 8), 50, skip=NOHOLES)
    return lambda t, i: lunge(X, V3(A2[0], 5, A2[1] + 6.2), 0, PI, t - 16.95, i)


# ================================================================ 3. Пока играет музыка
BOX = V3(-26.4, 14, -9.6)


def music(X):
    ps = [p for p in X.W.cache["Extras"] if "/MusicBox" in p.path and p.tr < .9]
    fig = [p for p in ps if KIND.get(p.mat) == "smooth"]; crank = [p for p in ps if KIND.get(p.mat) == "metal" and max(p.size) < .6]
    part_mesh([p for p in ps if p not in fig and p not in crank], "mbox")
    c = Matrix.Translation(BOX); ci = c.inverted()
    F = [make_mesh("fig", [(ci @ p.cf, p.size, p.color, shape_of(p)) for p in fig] + [(Matrix.Translation(q), s, k, sh) for q, s, k, sh in (
        ((0, 2.72, 0), (.5, .26, .5), (.55, .2, .24), "ball"), ((.2, 3.06, 0), (.42, .07, .08), (.6, .5, .4), "box"), ((-.17, 3.2, 0), (.08, .4, .08), (.6, .5, .4), "box"), ((0, 3.36, .06), (.26, .16, .26), (.1, .05, .03), "ball"))], material("smooth"), False)]
    K = make_mesh("crank", [(crank[0].cf, crank[0].size, crank[0].color, "box")], material("metal"), False) if crank else None
    kc = crank[0].cf.translation if crank else BOX
    X.glowl = add_light("POINT", (BOX.x + .5, 17.4, BOX.z + .9), 26, (1, .72, .4), .15)

    def show(a, turn=0.):
        for o in F: put(o, c @ Matrix.Rotation(a, 4, "Y"))
        if K:
            ax = Matrix.Rotation(turn, 4, crank[0].cf.to_3x3() @ V3(1, 0, 0))
            put(K, Matrix.Translation(kc) @ ax @ Matrix.Translation(-kc))
    return show


def nursery(X, k=.7):
    X.W.build((-26, -12), 20, (12, 28), skip=lambda p: "/MusicBox" in p.path, lamps=8, k=k)
    X.rim((-27, 15, -12), (-34, 24, -3), 700, ang=75)


def turn_at(t):
    """угол фигурки: завод кончается"""
    k = lambda x: x * 2.6
    return k(min(t, 13.5)) + (2.6 * (min(t, 17.0) - 13.5) - 2.6 / 7 * (min(t, 17.0) - 13.5) ** 2 if t > 13.5 else 0)


def e3_1(X):
    nursery(X); m = music(X)
    def f(t, i):
        k = ease(t, -.8, 3.1)
        X.eye(V3(-22.4, 18.3, -4.9).lerp(V3(-24.7, 17.5, -7.3), k), (-26.4, 16.75, -9.6), t, .01, torch=330)
        m(t * 2.4)
    return f


def e3_2(X):
    nursery(X); m = music(X); n = textured("child", PL("child"), 1.8, 2.4)
    def f(t, i):
        X.eye((-24, 18.6, -5.2), (-26.8, 16.4, -10), t, .012, torch=330); m(t * 2.4)
        X.note(n, t, 2.8 - .25 * ease(t, 2.9, 5.5))
    return f


GS = V3(-29.4, 14, -8.4)


def e3_3(X):
    nursery(X, 1); m = music(X); X.rim((GS.x, 19, GS.z), (-20, 24, -18), 3000, ang=50); add_light('POINT', (GS.x + 2.6, 19.6, GS.z + 1.2), 38, (1, .74, .45), .2)
    def f(t, i):
        k = ease(t, 5.0, 8.8)
        X.eye(V3(-22.2, 17.7, -3.4).lerp(V3(-23.2, 18.3, -3.9), k), (-28.0, 17.9, -9.1), t, .008, torch=650)
        X.G.pose(GS, yaw_to(GS, BOX) + .25, "listen", t, gaze=0, glow=.55, tweak=dict(Head=(12, 0, 0), Neck=(6, 0, 0)))
        m(t * 2.4)
        return dict(gaze=.12)
    return f


def e3_4(X):
    nursery(X); m = music(X)
    def f(t, i):
        X.eye((-24.5 + .1 * (t - 8.5), 17.2, -7.9), (-26.2, 16.8, -9.6), t, .012, torch=280)
        m(0 if t < 9.3 else (t - 9.3) * 3.5, -t * 9 if t < 9.4 else 0)
    return f


BE = V3(-30.6, 14.95, -18.95)
LAST = V3(-28.6, 14, -12.6)


def bedlight(X):
    X.rim((-28, 15, -12), (-21, 22, -3), 2200, (1, .74, .45), 60); add_light("POINT", (-29.2, 15.6, -17.0), 34, (.5, .65, 1), .4)


def e3_5(X):
    nursery(X, 1.); m = music(X); bedlight(X)
    def f(t, i):
        d = ease(t, 9.7, 10.4)
        X.eye(BE + V3(0, -.35 + .35 * d, .9 * (1 - d)), (-28.6, 15.6, -11), t, .012, roll=.1 * (1 - d))
        w = min(1, max(0, (t - 10.0) / 1.8)); p = V3(-19.5, 14, -11.2).lerp(LAST, w)
        if t < 10.0: X.G.park()
        elif w < 1: X.G.pose(p, yaw_to(V3(-19.5, 14, -11.2), LAST), "walk", (t - 10.0) * 1.25, gaze=.1)
        else: X.G.pose(LAST, yaw_to(LAST, V3(-19.5, 14, -11.2)) + PI + ease(t, 11.9, 12.6, 0, -1.5), "listen", t, gaze=.1)
        m(t * 2.4)
        return dict(shake=.5 if any(0 <= t - q < .15 for q in (10.7, 11.2, 11.75)) else 0, gaze=0)
    return f


def e3_6(X):
    nursery(X, .8); m = music(X)
    def f(t, i):
        k = ease(t, 13.9, 17.3)
        X.eye(V3(-24.7, 17.4, -7.6).lerp(V3(-25.2, 17.2, -8.2), k), (-26.35, 16.95, -9.6), t, .008, torch=260 - 90 * k)
        m(turn_at(t)); X.glowl.data.energy = 26 - 18 * ease(t, 16, 17.2)
    return f


def e3_7(X):
    nursery(X, .8); m = music(X); bedlight(X); m(turn_at(18))
    y0 = yaw_to(LAST, BOX)
    def f(t, i):
        X.eye(BE, (-28.9, 15.5, -11), t, .016)
        k = ease(t, 17.75, 18.3)
        X.G.pose(LAST, yaw_to(LAST, V3(-19.5, 14, -11.2)) + PI - 1.5 + 1.75 * k, mix(("listen", t), ("stance", t), k), t, gaze=.1)
        return dict(gaze=0)
    return f


def e3_8(X):
    nursery(X, .5); m = music(X); bedlight(X); m(turn_at(18))
    D = json.load(open(os.path.join(MODELS, "pull.json")))["Bed"]; Fr = D["frames"]
    def f(t, i):
        u = .42 + (t - 18.6); fr = min(Fr, key=lambda q: abs(q["t"] - u))
        X.cam.matrix_world = R2B @ cf_matrix(fr["cam"])
        X.e = B2R @ X.cam.matrix_world.translation
        X.torch.matrix_world = R2B @ cf_matrix(fr["lamp"]); X.torch.data.energy = 0 if u < .8 else 130
        X.G.bones(cf_matrix(fr["base"]), {n: cf_matrix(m_) for n, m_ in fr["bones"].items()})
        if u > 1.3: X.G.lit(X.e, .5)
        return dict(scare=1 if u > 1.32 else 0, gaze=0)
    return f


# ================================================================ 4. Пульса нет
WP = V3(50, 14, 13)


def ward(X, k=.8):
    X.W.build((50, 12), 22, (12, 28), lamps=8, k=k); X.rim((50, 18, 13), (61, 24, 20), 1800, ang=55)


def e4_1(X):
    ward(X); y = yaw_to(WP, (41, 0, 5))
    def f(t, i):
        k = ease(t, -.5, 2.6)
        X.eye(V3(39.6, 18.6, 3.4).lerp(V3(42.2, 18.6, 5.8), k), (50, 19.6, 13), t, .01, torch=2300, aim=(50, 18.2, 13))
        X.G.pose(WP, y, "still", 0, gaze=0, glow=0)
        return dict(gaze=0)
    return f


def e4_2(X):
    """от груди к лицу под полями шляпы: глаза — пустые дыры"""
    ward(X); y = yaw_to(WP, (43, 0, 6)); f_ = V3(-sin(y), 0, -cos(y)); r = V3(cos(y), 0, -sin(y))
    def f(t, i):
        X.G.pose(WP, y, "still", 0, gaze=0, glow=0)
        k = ease(t, 2.9, 4.1); fw = (B2R.to_3x3() @ X.G.fwd).normalized()
        c = WP + V3(0, 4.9, 0) + f_ * .5
        X.eye((c + f_ * 3.3 + r * .9).lerp(X.G.mid + fw * (3.3 - .5 * ease(t, 4, 5.2)) + r * .35, k), c.lerp(X.G.mid + V3(0, -.35, 0), k), t, .008, torch=420)
        return dict(gaze=0)
    return f


def e4_3(X):
    ward(X); y = yaw_to(WP, (43, 0, 6)); f_ = V3(-sin(y), 0, -cos(y)); r = V3(cos(y), 0, -sin(y))
    def f(t, i):
        s = max(0, sin(t * 11)) ** .7
        X.G.pose(WP, y, "still", 0, gaze=0, glow=0, tweak=dict(ArmR=(-48, 4, 8), ForeR=(-46, 0, 8), Shears=(-10, 0, 0), BladeA=(0, 26 * s, 0), BladeB=(0, -26 * s, 0)))
        B = X.G.arm.pose.bones; M = X.G.arm.matrix_world
        c = B2R @ (M @ ((B["HandR"].head + B["BladeA"].tail) / 2))
        X.eye(c + f_ * 4.4 + r * .8 + V3(0, 1.3, 0), c + V3(0, -.35, 0), t, .012, torch=650)
        return dict(gaze=0)
    return f


def face4(X, act, t, y, glow, d, side=0.):
    f_ = V3(-sin(y), 0, -cos(y)); r = V3(cos(y), 0, -sin(y))
    X.G.pose(WP, y, act, t, gaze=0, glow=glow)
    c = WP + V3(0, 6.9, 0) + f_ * .7
    X.eye(c + f_ * d + r * side + V3(0, -.6, 0), c, t, .01, torch=420)


def e4_4(X):
    ward(X, .5); y = yaw_to(WP, (43, 0, 6)); L = add_light("POINT", (45, 19, 8), 0, (.9, .95, 1), .3)
    def f(t, i):
        q = max(0, 1 - (t - 9.45) / .9) if t >= 9.45 else 0
        k = ease(t, 9.5, 9.72)
        up = ease(t, 7.9, 8.4)
        act = mix(("still", 0), ("stance", t), up) if t < 9.45 else mix(("stance", t), ("stun", t), k)
        face4(X, act, t, y, up if t < 9.6 else 0, 4.4 - .5 * ease(t, 7.4, 9.4) + 1.2 * k)
        L.data.energy = 9000 * q ** 2
        return dict(gaze=.25 * up if t < 9.45 else 0, flash=max(0, 1 - (t - 9.45) / .4) if t >= 9.45 else 0)
    return f


def e4_5(X):
    ward(X, .5); y = yaw_to(WP, (43, 0, 6))
    def f(t, i):
        X.G.pose(WP + V3(.3 * sin(t * 2), 0, .3 * cos(t * 1.6)), y, "stun", t, gaze=0, glow=0)
        X.eye((44.4, 16.4, 9.2), (50, 18.6, 13), t, .016, torch=1500)
        return dict(gaze=0)
    return f


MAZE = (-44, 72)


def maze(X, moon=.3, r=48):
    X.outside(MAZE, r, leaves=20, grass=10, moon=moon, reg=lambda x: -58 < x[0] < -24 and 42 < x[2] < 100)


def e4_6(X):
    maze(X)
    m = box("flash", [((0, 0, 0), (.9, .34, .34), (150, 152, 154), UPR, "cyl"), ((0, .53, 0), (.2, 1, 1), (196, 198, 200), UPR, "cyl"), ((0, -.4, 0), (.16, .42, .42), (132, 40, 34), UPR, "cyl")], "metal")
    h = box("hand", [((0, -.75, .1), (.62, 1.0, .62), (222, 186, 148)), ((0, -1.6, .1), (.66, .8, .66), (64, 92, 120))], "fabric")
    def f(t, i):
        X.eye((-50, 5, 50 + 1.2 * (t - 13)), (-50, 4.4, 64), t, .014, torch=5200, push=4)
        y = -.62 + .32 * ease(t, 13.0, 13.6) + .03 * noise(t, 2)
        X.held([m, h], 3.0, .42 + .03 * noise(t, 5), y, -.18)
        L.matrix_world = Matrix.Translation(R2B @ (X.e + (X.a - X.e).normalized() * 1.2 + V3(-.2, .1, 0)))
    L = add_light("POINT", (0, 0, 0), 4, (1, .85, .66), .1)
    return f


def e4_7(X):
    maze(X); L = add_light("POINT", (-50, 6, 55), 0, (.9, .95, 1), .3); e = V3(-50, 5.2, 52)
    def f(t, i):
        r = random.Random(i)
        d = 30 - 26.6 * min(1, max(0, (t - 14.95) / .95)) ** 1.2
        q = max(0, 1 - (t - 16.72) / 1.) if t >= 16.72 else 0
        if t < 15.9:
            X.G.pose((e.x + .2 * sin(t * 9), 0, e.z + d), 0, "chase", (t - 14.9), gaze=.7)
            X.eye(e, (-50, 5.8, 70), t, .02, torch=6000 * min(1, (d / 22) ** 2))
        elif t < 16.72:
            X.G.pose((e.x, 0, e.z + 3.4), 0, "scare", t, gaze=0)
            X.facecam(2.7, r.uniform(-.14, .14), r.uniform(-.14, .14), t, .03, .35); X.G.lit(X.e, 1.2)
        else:
            b = ease(t, 16.75, 17.8)
            X.G.pose((e.x, 0, e.z + 4 + 3.5 * b), 0, "stun", t, gaze=0, glow=0)
            X.eye(e - V3(0, 0, 1.6 * b), (-50, 6.2, 62), t, .03, torch=5200)
        L.data.energy = 26000 * q ** 2
        return dict(scare=1 if 15.9 <= t < 16.72 else 0, gaze=.6 if t < 15.9 else 0, flash=max(0, 1 - (t - 16.72) / .42) if t >= 16.72 else 0)
    return f


def e4_8(X):
    maze(X); X.rim((-31, 5, 90), (-34, 11, 80), 9000, ang=50)
    def f(t, i):
        d = 17 * (t - 17.9); p = t * PI / .3
        look_back = ease(t, 18.7, 18.95) - ease(t, 19.35, 19.6)
        yaw = .06 * noise(t * 2) + look_back * 3.1
        e = V3(-31 + .25 * cos(p), 5 + .3 * abs(sin(p)), 88 - d)
        X.eye(e, e + V3(-sin(yaw), -.07, -cos(yaw)) * 9, t, .02, roll=.04 * cos(p), torch=6500 * (1 - .93 * min(1, 5 * look_back * (1 - look_back))) * (1 - .6 * ease(t, 19.6, 20.1)))
        X.G.pose((-31, 0, 90.5), .1, "stun", t, gaze=0, glow=0)
        return dict(run=1)
    return f


def e4_9(X):
    maze(X); g = V3(-50, 0, 60); X.rim((-50, 6, 60), (-51.5, 12, 72), 5000, ang=45)
    def f(t, i):
        k = ease(t, 19.9, 20.9); on = t > 21.2
        X.G.pose(g, 0, mix(("stun", t), ("loom", t), k), t, gaze=0, glow=1 if on else 0)
        X.facecam(4.4 - 1.3 * ease(t, 20, 21.9), .3, 0, t, .008, .4); X.torch.data.energy = 300
        return dict(gaze=.45 if on else 0, hit=1 if 21.2 <= t < 21.3 else 0)
    return f


def e4_10(X):
    maze(X); e = V3(-50, 5.2, 52)
    def f(t, i):
        u = t - 21.95
        if u < .55:
            X.G.pose((e.x, 0, e.z + 26 - 34 * u), 0, "chase", u, gaze=1)
            X.eye(e, (-50, 5.8, 70), t, .03, torch=6000 * min(1, ((26 - 34 * u) / 22) ** 2))
            return dict(gaze=1)
        return lunge(X, e, 0, PI, u - .55, i)
    return f


# ================================================================ 5. Шестой ряд
ROPE = V3(-135.8, 11.8, -74.4)


def e5_1(X):
    X.W.build((-132, -80), 30, skip=lambda p: "/Bell" in p.path, lamps=10, k=1.2); X.rim((-135.8, 4, -74.4), (-128, 8, -88), 900)
    o = part_mesh([p for p in X.W.cache["Extras"] if "/Bell" in p.path and p.tr < .9], "rope")
    h = [box("h", [((0, 0, 0), (.6, .75, .6), (222, 186, 148)), ((0, -.85, 0), (.66, 1.0, .66), (64, 92, 120))], "fabric") for _ in range(2)]
    for q in o: q["m"] = 0
    B = [q.matrix_world.copy() for q in o]
    def f(t, i):
        y = -.9 * max(0, sin(t * 4.6)) ** 2; a = .05 * sin(t * 2.3)
        m = Matrix.Translation(ROPE + V3(0, y, 0)) @ Matrix.Rotation(a, 4, "X") @ Matrix.Translation(-ROPE)
        for q, b in zip(o, B): q.matrix_world = R2B @ m @ B2R @ b
        for k, q in enumerate(h): put(q, m @ Matrix.Translation((ROPE.x + .1, 4.6 + .75 * k, ROPE.z - .25)) @ Matrix.Rotation(.9 if k else .6, 4, "X"))
        X.eye((-133.2, 5.0, -79.6), (-135.6, 5.6, -74.2), t, .02, torch=520)
        return dict(shake=.4 if y < -.6 else 0)
    return f


def e5_2(X):
    X.outside((-126, -62), 60, moon=.5); X.rim((-128, 5, -64), (-138, 14, -52), 9000)
    a, b = V3(-119, 0, -55), V3(-129, 0, -66)
    def f(t, i):
        k = (t - 1.9) / 1.8; p = a.lerp(b, k * .75)
        X.G.pose(p, yaw_to(a, b), "walk", t, gaze=.4)
        X.eye((-114.5, 3.6, -48 - .8 * k), (-128, 7.4, -66), t, .01, torch=900)
        return dict(gaze=0)
    return f


GZ = 166


def gate(X, locks=True):
    """створки и замки отдельно, чтобы двигались"""
    P = X.W.cache["Map"]
    mine = [p for p in P if abs(p.cf.translation.x) < 4.2 and abs(p.cf.translation.z - GZ) < .9 and .5 < p.cf.translation.y < 11 and p.tr < .9 and p.name != "MoonPatch" and max(p.size) < 11]
    L = [p for p in mine if p.cf.translation.z < 165.75]; D = [p for p in mine if p not in L]
    bars = [p for p in L if max(p.size) > 3]; L = [p for p in L if p not in bars]
    ids = {id(p) for p in mine}
    X.outside((0, 156), 62, grass=8, skip=lambda p: id(p) in ids, moon=.45)
    doors = [part_mesh([p for p in D if (p.cf.translation.x < 0) == s], "door") for s in (True, False)]
    chain = part_mesh(bars, "chain") if bars else []
    keep = {}
    for p in L: keep.setdefault(round((p.cf.translation.y - .25) / 1.05), []).append(p)
    keep = [part_mesh(v, "lock") for _, v in sorted(keep.items())]
    base = {o.name: o.matrix_world.copy() for q in doors + keep + [chain] for o in q}

    def move(q, m):
        for o in q: o.matrix_world = R2B @ m @ B2R @ base[o.name]

    def show(a, falls=(), cross=False):
        for q, s in zip(doors, (-1, 1)):
            h = V3(4 * s, 0, GZ); move(q, Matrix.Translation(h) @ Matrix.Rotation(-s * a, 4, "Y") @ Matrix.Translation(-h))
        move(chain, Matrix() if cross else HIDE)
        for k, q in enumerate(keep):
            y = falls[k] if k < len(falls) else 99
            move(q, HIDE if y >= 99 else Matrix.Translation((0, -y, -.1 * y)) )
    show.locks = len(keep)
    return show


def e5_3(X):
    g = gate(X); kp = [p for p in X.W.cache["Props"] if "/Key" in p.path and p.tr < .9]
    c0 = sum((p.cf.translation for p in kp), V3(0, 0, 0)) / len(kp); ext = max(max((p.cf.translation - c0)) for p in kp)
    key = make_mesh("key", [(Matrix.Translation(-c0) @ p.cf, p.size, p.color, shape_of(p)) for p in kp], material("metal"), False)
    X.rim((0, 5, 166), (-6, 10, 158), 1200)
    add_light("POINT", (1.2, 5.6, 163.2), 16, (1, .82, .55), .2)
    def f(t, i):
        k = ease(t, 3.4, 4.7); tr = ease(t, 4.75, 5.25)
        fall = max(0, t - 5.5); y = 16 * fall * fall
        X.eye((-1.1, 5.7, 162.3 + .3 * ease(t, 3.4, 6)), (.15, 5.1 - .4 * ease(t, 5.5, 5.8), 166), t, .01, torch=700)
        n = g.locks
        g(0, [y if j == n // 2 else 99 for j in range(n)])
        put(key, Matrix.Translation(V3(1.5, 3.6, 163.4).lerp(V3(.3, 5.05, 165.05), k)) @ Matrix.Rotation(tr * 1.5, 4, "Z") @ Matrix.Rotation(PI / 2, 4, "Y") @ Matrix.Scale(.42, 4) if t < 5.45 else HIDE)
        return dict(hit=1 if 5.5 <= t < 5.58 else 0)
    return f


def e5_4(X):
    g = gate(X); g(0); n = textured("next", PL("next"), 1.8, 2.4)
    def f(t, i):
        X.eye((0, 5.3, 159), (0, 4.6, 166), t, .012, torch=420)
        k = ease(t, 6.3, 10.6)
        X.note(n, t, 3.15 - .25 * k)
    return f


def e5_5(X):
    g = gate(X); g(0); p = V3(0, 0, 160); X.rim((0, 7, 160), (-4, 12, 171), 5000, ang=45)
    def f(t, i):
        k = ease(t, 11.2, 12.4)
        X.G.pose(p, 0, mix(("still", 0), ("stance", t), k), t, gaze=0, glow=.15 + .85 * k, tweak=dict(Head=(-14 * k, 0, 0)))
        c = p + V3(0, 7.0, -.7)
        X.eye(c + V3(.6, -.7, -4.3 + .6 * ease(t, 10.5, 13.2)), c, t, .008, torch=330)
        return dict(gaze=.25 * k)
    return f


def e5_6(X):
    g = gate(X); X.rim((0, 5, 172), (5, 14, 188), 9000, ang=60); X.rim((0, 1, 180), (0, 16, 196), 14000, ang=70)
    def f(t, i):
        o = ease(t, 12.6, 13.6) - ease(t, 14.35, 15.05)
        g(1.35 * o)
        X.G.pose((.2, 0, 163.5 + 6.6 * (t - 13.2)), PI, "walk", t * 1.2, gaze=.3)
        X.eye((-.6, 4.4, 152.5 - .4 * (t - 13.2)), (0, 5.4, 168), t, .01, torch=1500)
        return dict(gaze=0, shake=1 if 15.0 <= t < 15.15 else 0)
    return f


ROWS = (-36, -31, -26, -21, -11, -6)


def rows(X, last):
    X.outside((80, -20), 58, moon=.4, skip=NOHOLES)
    X.rim((80, 2, -20), (92, 16, 6), 9000, ang=80)
    box("newbed", [((88.5, .3, -6), (27, .7, 2.8), (62, 44, 34)), ((88.5, .4, -7.5), (27, .9, .2), (92, 70, 50)), ((88.5, .4, -4.5), (27, .9, .2), (92, 70, 50))], "mud")
    box("mound", [((78.4 + .2 * i, .6 + .25 * sin(i / 14 * PI), -6), (1.3, .9, 2.2), (58 + i % 3 * 6, 42, 32), None, "ball") for i in range(18)], "mud")
    R = random.Random(3); P = []
    for k, z in enumerate(ROWS):
        m = Matrix.Translation((74.4, 1.75, z)) @ Matrix.Rotation(PI / 2 + R.uniform(-.1, .1), 4, "Y") @ Matrix.Rotation(R.uniform(-.06, .06), 4, "Z")
        put(box("post", [((0, -.7, .12), (.18, 2.6, .12), (96, 74, 52)), ((0, 0, .06), (2.3, 1.06, .1), (110, 86, 60))], "wood"), m)
        n = k + 1 if k < 5 else 6
        put(textured(f"row{n}", PL(f"row{n}"), 2.2, 1.0), m @ Matrix.Translation((0, 0, -.01)))
        P.append(m)
    you = textured("row7", PL("row7"), 2.2, 1.0)
    return P, you


def e5_7(X):
    P, you = rows(X, 0); put(you, HIDE)
    def f(t, i):
        z = ROWS[0] + sum((b - a) * ease(t, q, q + .45) for a, b, q in zip(ROWS, ROWS[1:5], (15.95, 16.75, 17.55, 18.3)))
        X.eye((69.0, 3.0, z - .5 + .1 * (t - 17)), (74.4, 1.75, z), t, .01, torch=760)
    return f


def e5_8(X):
    P, you = rows(X, 1)
    def f(t, i):
        k = ease(t, 19.1, 22.9)
        X.eye(V3(68.9, 3.2, -7.4).lerp(V3(71.5, 2.4, -6.3), k), (74.4, 1.8, -6), t, .008, torch=420)
        on = t > 21.9
        put(you, P[5] @ Matrix.Translation((0, 0, -.03)) if on else HIDE)
        off = 21.5 < t < 21.62 or 21.74 < t < 21.92
        if off: X.torch.data.energy = 6
        return dict(dark=off, hit=1 if 21.92 <= t < 22.02 else 0)
    return f


def e5_9(X):
    """глазами нового садовника: в руке его ножницы"""
    P, you = rows(X, 1); put(you, P[5] @ Matrix.Translation((0, 0, -.03)))
    p = V3(70.6, 0, -8.2); y = yaw_to(p, (77, 0, -6))
    f_ = V3(-sin(y), 0, -cos(y)); r = V3(cos(y), 0, -sin(y))
    for e in X.G.eyes: e.hide_render = True
    def f(t, i):
        u = t - 22.95; s = max(0, sin(u * 5.2)) ** .6 * ease(u, .5, .8)
        up = ease(u, 0, .6)
        X.G.pose(p, y, "stance", t, gaze=0, tweak=dict(ArmR=(-62 * up, 14, 0), ForeR=(-52 * up, 0, 16), ArmL=(-58 * up, -14, 0), ForeL=(-52 * up, 0, -14), HandL=(-14, 0, 0), BladeA=(0, 24 * s, 0), BladeB=(0, -24 * s, 0), Head=(20, 0, 0)))
        X.eye(p + V3(0, 7.7, 0) + f_ * 2.5, p + f_ * 5 + r * .3 + V3(0, 4.3 + .2 * u, 0), t, .012, torch=190, push=.8)
        return dict(gaze=0)
    return f


def card(X):
    """заставка: он на фоне луны"""
    X.outside((-50, 78), 48, leaves=26, grass=12, moon=.35, reg=lambda x: -58 < x[0] < -42 and 46 < x[2] < 96)
    make_mesh("moon", [(Matrix.Translation((-50, 38, 130)), (27, 27, 27), (.11, .12, .135), "ball")], material("neon"))
    X.rim((-50, 6, 66), (-47.5, 1.2, 55.5), 2300, (1, .72, .45)); X.rim((-50, 7, 66), (-44, 18, 78), 14000, ang=50)
    def f(t, i):
        X.G.pose((-50, 0, 66), .12, "loom", 1.6, gaze=0, tweak=dict(ArmR=(-62, -10, 0), ForeR=(-20, 0, 0), BladeA=(0, 14, 0), BladeB=(0, -14, 0)))
        X.cam.data.angle_y = math.radians(62); X.eye((-50.3, 2.3, 54), (-50, 6.7, 67), 0, 0)
        return dict(gaze=0)
    return f


# серия: длина, планы (начало, функция, улица ли это)
EPS = {
    "ep1": (21.9, [(0, e1_1, 0), (2.95, e1_2, 0), (6.95, e1_3, 0), (10.7, e1_4, 0), (14.75, e1_5, 0), (17.6, e1_6, 0), (20.95, e1_7, 0)]),
    "ep2": (17.9, [(0, e2_1, 1), (2.6, e2_2, 1), (4.9, e2_3, 1), (7.3, e2_4, 1), (8.8, e2_5, 1), (11.65, e2_6, 1), (16.95, e2_7, 1)]),
    "ep3": (20.5, [(0, e3_1, 0), (2.9, e3_2, 0), (5.45, e3_3, 0), (8.55, e3_4, 0), (9.85, e3_5, 0), (14.0, e3_6, 0), (17.3, e3_7, 0), (18.6, e3_8, 0)]),
    "ep4": (23.4, [(0, e4_1, 0), (2.3, e4_2, 0), (5.15, e4_3, 0), (7.4, e4_4, 0), (11.8, e4_5, 0), (13.1, e4_6, 1), (14.95, e4_7, 1), (17.9, e4_8, 1), (20.1, e4_9, 1), (21.95, e4_10, 1)]),
    "ep5": (25.6, [(0, e5_1, 0), (1.9, e5_2, 1), (3.55, e5_3, 1), (6.3, e5_4, 1), (10.4, e5_5, 1), (13.0, e5_6, 1), (15.2, e5_7, 1), (19.2, e5_8, 1), (22.95, e5_9, 1)]),
    "card": (1 / FPS, [(0, card, 1)]),
}
