"""Постановка трёх роликов: что происходит в каждый момент t (секунды)."""
import math
from scene import *

FPS = 30
PI = math.pi


def ease(t, a, b, x0=0., x1=1.):
    k = min(1, max(0, (t - a) / (b - a)))
    return x0 + (x1 - x0) * k * k * (3 - 2 * k)


def lin(t, a, b, x0=0., x1=1.):
    return x0 + (x1 - x0) * min(1, max(0, (t - a) / (b - a)))


def noise(t, s=0.):
    return (math.sin(t * 1.3 + s) + math.sin(t * 2.9 + s * 2.1) * .5 + math.sin(t * 5.3 + s * 3.7) * .25) / 1.75


def shake(i, k):
    r = random.Random(i * 7919)
    return [r.uniform(-k, k) for _ in range(3)]


def scare_pose(g, eye, yaw, i, e=1., dist=3.3):
    """Как View.jumpscare: лицо вплотную к камере, обе руки подняты. yaw: куда смотрит игрок."""
    f = Vector((-math.sin(yaw), 0, -math.cos(yaw)))
    dist = 6.5 - (6.5 - dist) * min(1, e / .16)
    p = Vector(eye) + f * dist + Vector((0, -7.35, 0))
    r = shake(i, .09)
    g.pose(p, yaw + PI, 0, 0, 0, 2.2, 2.75, head=(r[0], r[1], r[2]), gaze=0)
    if not hasattr(g, "face"):
        g.face = add_light("POINT", (0, 0, 0), 0, (1, .8, .62), .25)
    r = Vector((math.cos(yaw), 0, -math.sin(yaw)))
    g.face.matrix_world = Matrix.Translation(R2B @ (Vector(eye) + f * .3 + r * -.9 + Vector((0, -1.3, 0)))); g.face.data.energy = 210


class Short:
    plate = False      # фон рендерится один раз, покадрово только область вокруг Садовника
    size = (540, 960)
    fov = 70
    bright = 1.


class Nights(Short):
    """Один коридор лабиринта, шесть ночей."""
    plate, size, dur = True, (720, 1280), 14.3
    CUTS = [0, 2.6, 4.8, 7.2, 9.2, 11.4]
    eye = (-60, 5.2, 152.2)

    def build(self):
        P = load("Map")
        near = lambda p: any(k in p.path for k in ("Maze", "Ground", "Yard"))
        ped = lambda p: "Maze" in p.path and p.name == "Part" and abs(p.cf.translation.x + 60) < 3 and p.cf.translation.z > 147
        build_map(P, near, ped)
        reg = lambda x: -70 < x[0] < -42 and 78 < x[2] < 156
        scatter([p for p in P if p.name in ("Hedge", "Leaves") or p.mat == 1284 and "Maze" in p.path], reg, 26, .32, "leaves")
        scatter([p for p in P if p.name == "Ground"], lambda x: -65 < x[0] < -48 and 84 < x[2] < 153, 14, .5, "grass", faces="top", upright=True)
        map_lights(P, lambda p: (p.cf.translation - Vector((-60, 5, 120))).length < 45, 1.4)
        add_light("SUN", (0, 0, 0), .35, (.42, .6, 1)).matrix_world = look((-25, 60, 60), (-60, 0, 120))
        self.g = Gardener()
        e = self.eye
        self.cam.matrix_world = look(e, (-60, 5.0, 120))
        self.torch = add_light("SPOT", (e[0] + .5, e[1] - .6, e[2]), 9000, (1, .9, .74), .08, (-60, 4.0, 122), 58, 1)

    def frame(self, t, i):
        g, x = self.g, -60
        n = max(k for k, c in enumerate(self.CUTS) if t >= c - 1e-6)
        u = t - self.CUTS[n]
        full, scare = False, 0
        if n == 0:    # стрижёт изгородь
            g.pose((-60.7, 0, 137.5), -PI / 2 - .2, 0, 0, -.12 + .03 * math.sin(u * 5), 1.2 + .1 * math.sin(u * 5 + 1), 1.5 + .28 * math.sin(u * 10),
                   head=(0, .15 * math.sin(u * 2), .08 * math.sin(u * 2.5)), gaze=.15)
        elif n == 1:  # бредёт прочь, засыпая
            g.pose((x + .5 * math.sin(u * 2), 0, 134 - 2.6 * u), .12 * math.sin(u * 2.2), u * PI / .8, .6, -.2, head=(.35, 0, .3 * math.sin(u * 2.4)),
                   roll=.07 * math.sin(u * 2.4), gaze=.2)
        elif n == 2:  # стоит спиной, голова поворачивается сама
            tw = ease(u, .75, 1.35, 0, 2.3) + ease(u, 1.6, 1.75, 0, .72)
            g.pose((x, 0, 138), 0, .4, .15, -.08, head=(0, tw, -.18 * ease(u, 1.6, 1.75)), gaze=ease(u, .75, 1.3, .2, 1))
        elif n == 3:  # идёт на камеру
            g.pose((x + .25 * math.sin(u * 4), 0, 125 + 8.5 * u), PI, u * PI / .5, 1, -.16, .1, .35, head=(0, .1 * math.sin(u * 3), 0), gaze=.8)
            full = True
        elif n == 4:  # срезает путь: выходит из прохода справа, у самой камеры
            k = ease(u, .75, 1.45)
            g.pose((-51.5 - 7.6 * k, 0, 144.6), PI / 2 + 1.2 * ease(u, 1.5, 1.8), k * 6.5, 1 - ease(u, 1.3, 1.6), -.16, .2, .9 * ease(u, 1.4, 1.8),
                   head=(0, 1.0 * ease(u, 1.15, 1.4) - .75 * ease(u, 1.5, 1.8), -.25 * ease(u, 1.7, 1.8)), gaze=.6)
        else:
            if u < 2.05:  # появляется вдали и бежит
                d = max(0, u - .95)
                g.pose((x + .3 * math.sin(u * 9), 0, 102 + 44 * min(1, d / 1.1) ** 1.15), PI, d * PI / .17, 1 if d else 0, -.24 if d else -.05, 1.1 if d else 0,
                       1.4 if d else 0, head=(0, 0, 0), gaze=1.2 if u > .55 else 0)
                full = u > .55
            else:
                scare_pose(g, self.eye, 0, i, u - 2.05); self.torch.data.energy = 0; full = True; scare = 1
        dark = n == 5 and (u < .55 and int(u * 14) % 3 != 0 or .55 <= u < .95)
        return {"night": n, "u": u, "full": full, "scare": scare, "dark": dark, "gaze": g.gaze.data.energy / 900, "plate": "main", "hide": n == 5 and u < .55 or n == 4 and u < .7}


class Closet(Short):
    """Вид из шкафа в спальне хозяев."""
    plate, size, dur, fov = True, (720, 1280), 14.0, 74
    eye = (-13.4, 19.0, 5)

    def build(self):
        P = load("Map")
        ward = lambda p: (p.cf.translation - Vector((-14.2, 18.3, 5))).length < 5 and "Furniture" in p.path
        near = lambda p: any(k in p.path for k in ("House", "Furniture", "Doors")) and p.cf.translation.x < 2 and 12 < p.cf.translation.y < 28
        door = lambda p: "Doors" in p.path and abs(p.cf.translation.z) < 4 and p.cf.translation.x > -28 and p.cf.translation.x < -20
        build_map(P, near, lambda p: ward(p) or door(p))
        self.candles = [o for o in map_lights(P, lambda p: p.name == "Flame" and -36 < p.cf.translation.x < -12 and p.cf.translation.z > .5 and 13 < p.cf.translation.y < 25, 1.5)]
        add_light("SPOT", (-34.6, 21.5, 12), 5200, (.42, .6, 1), .7, (-21, 14, 4), 85, 1)
        add_light("SPOT", (-34.6, 21.5, 2.5), 2200, (.42, .6, 1), .7, (-21, 14, 6), 85, 1)
        add_light("POINT", (-17, 24, -.0 + 9), 60, (.4, .55, 1), 2)
        self.lamp = add_light("POINT", (-31, 21, 9), 900, (1, .55, .2), .4)
        self.candles.append(self.lamp)
        add_light("SPOT", (-14.5, 24.5, 1.6), 1300, (.5, .68, 1), .4, (-21.2, 19, 5.5), 44, 1)
        self.near = add_light("POINT", (-14.7, 18.2, 6.6), 0, (.62, .78, 1), .2)
        self.g = Gardener()
        self.cam.matrix_world = look(self.eye, (-24, 18.4, 5))

    def on(self, t):
        return 0 if t > 4.15 else 1

    def frame(self, t, i):
        g = self.g
        lit = self.on(t)
        for o in self.candles:
            o.data.energy = o.data.get("e0", o.data.energy) * lit if lit else 0
        full = scare = 0
        self.near.data.energy = 26 if 11.5 <= t < 13.2 else 0
        y = 14
        if t < 8.9:
            # входит справа, останавливается перед щелью, осматривается, уходит влево
            if t < 6.3:
                k = lin(t, 4.7, 6.3); z = -1.5 + 6.7 * k; w = 1 - ease(t, 6.0, 6.3); ph = k * PI * 3; yaw = PI
                hd = 0
            elif t < 7.9:
                z, w, ph, yaw = 5.2, 0, PI * 3, PI + ease(t, 6.7, 7.1, 0, .35)
                hd = ease(t, 6.5, 7.0, 0, 1.2) - ease(t, 7.5, 7.9, 0, 1.2)
                yaw -= ease(t, 7.5, 7.9, 0, .35)
            else:
                k = lin(t, 7.9, 8.9); z = 5.2 + 5 * k; w = ease(t, 7.9, 8.1); ph = PI * 3 + k * PI * 2; yaw = PI; hd = 0
            # лицом к шкафу = +X, это поворот головы вправо-влево относительно пути вдоль +Z
            g.pose((-21.2, y, z), yaw, ph, w * .8, -.12, 0, .55 + .1 * math.sin(t * 3), head=(0, hd, -.12 * hd), gaze=.55)
        elif t < 11.5:
            g.pose((-21, y - 60, 5), PI, gaze=0)
        elif t < 13.2:
            # лицо вплывает в щель сбоку
            k = ease(t, 11.5, 11.72); s = shake(i, .012)
            g.pose((-16.7, y - 3.05, 5 + 3.2 * (1 - k)), -PI / 2, 0, 0, 0, 0, 0, head=(s[0], s[1], .2 * k + .28 * ease(t, 12.5, 12.7)), gaze=.0)
        else:
            scare_pose(g, (self.eye[0] - .6, self.eye[1], self.eye[2]), PI / 2, i, t - 13.2 + .05); scare = 1; full = 1
        near = 11.5 <= t < 13.2
        return {"plate": "lit" if lit else "dark", "scare": scare, "full": bool(full), "gaze": 0 if near or scare else .55, "hide": t < 4.7 or 8.9 < t < 11.5, "near": near}


class Chase(Short):
    """Погоня от первого лица: коридор, поворот, тупик."""
    size, dur, fov = (576, 1024), 11.6, 74
    PATH = [(-60, 150), (-60, 91), (-58.5, 87.5), (-55, 86.5), (-51.5, 85), (-50, 81), (-50, 76)]

    def build(self):
        P = load("Map")
        near = lambda p: any(k in p.path for k in ("Maze", "Ground", "Yard"))
        ped = lambda p: "Maze" in p.path and p.name == "Part" and abs(p.cf.translation.x + 60) < 3 and p.cf.translation.z > 147
        build_map(P, near, ped)
        reg = lambda x: -70 < x[0] < -40 and 56 < x[2] < 160
        scatter([p for p in P if p.name in ("Hedge", "Leaves") or p.mat == 1284 and "Maze" in p.path], reg, 20, .34, "leaves")
        scatter([p for p in P if p.name == "Ground"], lambda x: -65 < x[0] < -45 and 63 < x[2] < 154, 11, .5, "grass", faces="top", upright=True)
        map_lights(P, lambda p: (p.cf.translation - Vector((-58, 5, 110))).length < 55, 1.2)
        add_light("SUN", (0, 0, 0), .3, (.42, .6, 1)).matrix_world = look((-25, 60, 60), (-60, 0, 120))
        self.g = Gardener()
        self.key = make_mesh("key", [(p.cf, p.size, p.color, shape_of(p)) for p in load("Props") if "/Key" in p.path and p.tr < .9], material("metal"), False)
        self.keyl = add_light("POINT", (0, 0, 0), 60, (1, .75, .3), .1)
        self.torch = add_light("SPOT", (0, 0, 0), 7000, (1, .9, .74), .06, (0, 0, -1), 60, 1)
        L = [0]
        for a, b in zip(self.PATH, self.PATH[1:]):
            L.append(L[-1] + math.dist(a, b))
        self.L = L

    def at(self, s):
        s = min(max(s, 0), self.L[-1] - 1e-4)
        for k in range(len(self.L) - 1):
            if s <= self.L[k + 1]:
                q = (s - self.L[k]) / (self.L[k + 1] - self.L[k]); a, b = self.PATH[k], self.PATH[k + 1]
                return a[0] + (b[0] - a[0]) * q, a[1] + (b[1] - a[1]) * q

    def dist(self, t):
        d = 5 * min(t, 2.3)                       # крадётся со скоростью игры
        if t > 3.75:                              # бег: 18 студов в секунду
            d += 20 * (min(t, 7.1) - 3.75)
        return min(d, self.L[-1])

    def frame(self, t, i):
        g = self.g
        d = self.dist(t); x, z = self.at(d)
        run = 1 if 3.75 < t < 7.1 and d < self.L[-1] - .5 else 0
        sneak = 1 if t < 2.3 else 0
        ph = t * PI / .3 if run else t * PI / .62
        amp = .3 if run else .1 if sneak else .02
        eye = Vector((x + math.cos(ph) * amp * .5, 4.0 + 1.0 * ease(t, 2.4, 3.2) + abs(math.sin(ph)) * amp, z))
        # куда смотрим: вперёд по пути, с оглядкой
        x2, z2 = self.at(d + 5)
        if d >= self.L[-1] - 4:
            (x1, z1), (x2, z2) = self.at(self.L[-1] - 4), self.at(self.L[-1])
            yaw = ease(t, 6.2, 6.6, math.atan2(x1 - x2, z1 - z2), 0)
        else:
            yaw = math.atan2(x - x2, z - z2)
        pitch = -.06 + .02 * noise(t * 1.4) + (-.05 if run else 0)
        if t < 3.75:
            pitch += -.16 * ease(t, .8, 1.8) * (1 - ease(t, 2.5, 2.75))
            yaw += PI * (ease(t, 2.75, 3.02) - ease(t, 3.6, 3.78))
        if 4.7 < t < 5.55:                        # оглядывается на бегу
            yaw += PI * .97 * (ease(t, 4.7, 4.92) - ease(t, 5.3, 5.52))
        if t > 7.7:                               # тупик: разворачивается
            yaw = -PI * ease(t, 7.7, 8.5) + .05 * noise(t, 2) if t > 7.7 else yaw
        yaw += .025 * noise(t * 1.2, 5); roll = math.cos(ph) * (.035 if run else .012)
        f = Vector((-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)))
        r = Vector((math.cos(yaw), 0, -math.sin(yaw)))
        # ключ на траве
        k = Vector((-60, 1.4, 134.5))
        got = t > 2.3
        self.key.matrix_world = R2B @ (Matrix.Translation(k if not got else (0, -50, 0)) @ angles(0, t * 2, .3) @ Matrix.Scale(1.3, 4))
        self.keyl.matrix_world = Matrix.Translation(R2B @ (k + Vector((0, .6, 0)))); self.keyl.data.energy = 0 if got else 70
        scare = 0
        off = t > 9.0 and (t < 9.12 or 9.2 < t < 9.3 or 9.5 < t < 10.25)
        if t < 2.7:
            g.pose((-60, -60, 150), 0, gaze=0)
        elif t < 3.78:                            # стоит за спиной
            tilt = ease(t, 3.25, 3.4)
            g.pose((-60.4, 0, 149.3), 0, .3, .1, -.1, 0, .5 * tilt, head=(0, 0, -.35 * tilt), gaze=.8)
        elif t < 6.3:                             # бежит следом
            gz = 149.3 - 23.5 * (t - 3.95) if t > 3.95 else 149.3
            g.pose((-60 + .3 * math.sin(t * 8), 0, gz), 0, t * PI / .19, 1, -.24, 1.1, 1.4, gaze=1)
        elif t < 10.25:
            g.pose((-60, -60, 150), 0, gaze=0)
        else:
            f0 = -PI; scare_pose(g, eye, f0, i, t - 10.25); scare = 1
            s = shake(i, .02); f = Vector((s[0], s[1], 1)).normalized(); r = Vector((-1, 0, 0))
        self.cam.matrix_world = look(eye, eye + f * 10, roll)
        sway = Vector((.012 * noise(t * 2, 9), .012 * noise(t * 2, 4), 0))
        self.torch.matrix_world = look(eye + r * .5 + Vector((0, -.6, 0)), eye + (f + sway) * 14 + Vector((0, -.5, 0)))
        self.torch.data.energy = 0 if off or scare else 7000
        return {"scare": scare, "full": True, "dark": off, "gaze": g.gaze.data.energy / 900, "hide": False, "run": run, "yaw": yaw}


class Card(Short):
    """Финальная заставка: Садовник на фоне луны."""
    size, dur, fov = (1080, 1920), 1 / 30, 62

    def build(self):
        Nights.build(self)
        m = make_mesh("moon", [(Matrix.Translation((-58, 41, 60)), (30, 30, 30), (.11, .12, .135), "ball")], material("neon"))
        self.torch.data.energy = 0
        add_light("SPOT", (-57.5, 1.2, 146), 2600, (1, .72, .45), .3, (-60, 7, 134), 60, 1)
        add_light("SPOT", (-66, 20, 122), 16000, (.5, .68, 1), .5, (-60, 6, 134), 50, 1)
        self.cam.matrix_world = look((-60.3, 2.4, 147), (-60, 6.6, 133))

    eye = Nights.eye

    def frame(self, t, i):
        self.g.pose((-60, 0, 134.5), PI - .12, .5, .3, -.05, .25, 1.7, head=(-.05, .1, .2), gaze=.1)
        return {"scare": 0, "full": True, "hide": False, "gaze": 0}


SHORTS = {"card": Card, "nights": Nights, "closet": Closet, "chase": Chase}
