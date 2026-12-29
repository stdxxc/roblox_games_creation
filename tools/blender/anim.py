"""Позы и движения Садовника. Угол каждой кости задан вокруг осей мира в исходной стойке (градусы):
X+ наклон вперёд / рука назад / колено; Y — вбок; Z — поворот. Тот же расчёт переносится в клиент игры."""
import math
from mathutils import Matrix, Vector

sin, cos, pi = math.sin, math.cos, math.pi
FINGERS = ("Index", "Middle", "Ring", "Pinky")


def add(p, **k):
    for n, a in k.items():
        o = p.get(n, (0, 0, 0))
        p[n] = tuple(x + y for x, y in zip(o, a))
    return p


def curl(p, side, a, b=None):
    s = 1 if side == "L" else -1
    b = a if b is None else b
    for i, f in enumerate(FINGERS):
        add(p, **{f + "1" + side: (0, s * a * (1 + i * 0.08), 0), f + "2" + side: (0, s * b * 1.2, 0)})
    add(p, **{"Thumb1" + side: (-a * 0.15, s * a * 0.25, 0), "Thumb2" + side: (0, s * b * 0.3, 0)})
    return p


def stance(t, hunch=1.0):
    """сутулая стойка, дышит"""
    b = sin(t * 1.7)
    p = {}
    add(p, Spine1=(9 * hunch + b * 0.8, 0, 0), Spine2=(13 * hunch + b * 1.2, 0, 0), Neck=(9 * hunch, 0, 0), Head=(-23 * hunch - b, 0, 0))
    add(p, ArmL=(9 * hunch, -8, 0), ArmR=(9 * hunch, 8, 0), ForeL=(-24, 0, 0), ForeR=(-24, 0, 0), HandL=(-6, 0, 0), HandR=(4, 0, 0))
    add(p, ThighL=(-5, 0, 0), ThighR=(-5, 0, 0), ShinL=(10, 0, 0), ShinR=(10, 0, 0), FootL=(-5, 0, 0), FootR=(-5, 0, 0))
    curl(p, "L", 14, 20)
    curl(p, "R", 38, 45)
    return p


def legs(p, ph, stride, knee, lift=0):
    for s, n in ((0, "L"), (pi, "R")):
        a = ph + s
        hip = -stride * sin(a) - lift * max(0, cos(a))
        k = knee * max(0, cos(a)) ** 1.2 + 6 + 9 * max(0, -cos(a)) * max(0, sin(a))
        roll = 16 * max(0, -sin(a)) * max(0, -cos(a - 0.9))
        add(p, **{"Thigh" + n: (hip, 0, 0), "Shin" + n: (k, 0, 0), "Foot" + n: (-hip * 0.75 - k * 0.7 + roll - 8 * max(0, sin(a)), 0, 0)})
    return p


def tails(p, ph, amt, back=0):
    for n, s in (("L", 0), ("R", pi)):
        w = sin(ph + s)
        add(p, **{"TailFront1" + n: (-amt * max(0, w) * 1.3, 0, 0), "TailFront2" + n: (amt * 0.5 * sin(ph + s - 0.9), 0, 0)})
        add(p, **{"TailBack1" + n: (amt * max(0, -w) + back, 0, 0), "TailBack2" + n: (amt * 0.7 * sin(ph + s - 2.2) + back * 0.7, 0, 0)})
    add(p, Apron1=(-amt * abs(sin(ph)) * 0.9, 0, 0), Apron2=(amt * 0.5 * sin(2 * ph - 1), 0, 0))
    return p


def walk(t):
    """тяжёлая походка: припадает на правую ногу, плечи раскачиваются"""
    ph = t * pi / 0.8
    p = legs(stance(t), ph, 30, 46)
    s, c = sin(ph), cos(ph)
    add(p, Pelvis=(2, 3 * c, 5 * s), Spine1=(0, -3 * c, -5 * s), Spine2=(1.5 * abs(c), -2 * c, -6 * s), Neck=(0, 1, 3 * s), Head=(1.5 * sin(2 * ph), 2 * c, 3 * s))
    add(p, ArmL=(19 * s, 0, 0), ArmR=(-13 * s, 0, 0), ForeL=(-8 - 8 * s, 0, 0), ForeR=(-5 + 5 * s, 0, 0), HandL=(5 * sin(ph - 0.8), 0, 0))
    add(p, Shears=(7 * sin(ph - 1), 0, 0))
    return tails(p, ph, 13)


def chase(t):
    """погоня: подаётся вперёд, ножницы занесены, левая рука хватает"""
    ph = t * pi / 0.36
    p = legs(stance(t, 1.25), ph, 42, 74, 10)
    s, c = sin(ph), cos(ph)
    add(p, Pelvis=(9, 2 * c, 8 * s), Spine1=(9, -2 * c, -7 * s), Spine2=(6, 0, -9 * s), Neck=(4, 0, 4 * s), Head=(-19, 3 * c, 4 * s))
    add(p, ArmL=(-84 + 14 * s, -9, 0), ForeL=(-8 - 8 * s, 0, 0), HandL=(-24, 0, 0), ArmR=(-138 - 9 * s, -26, 0), ForeR=(-48 + 8 * s, 0, 0), HandR=(26, 0, 0), Shears=(18, 0, 0))
    curl(p, "L", -14 + 8 * c, 8)
    add(p, BladeA=(0, 11 + 9 * s, 0), BladeB=(0, -11 - 9 * s, 0))
    return tails(p, ph, 20, 16)


def twirl(t):
    p = stance(t, 0.8)
    u = max(0, min(1, (t % 3.2 - 0.5) / 2))
    add(p, ArmR=(-34, 10, 0), ForeR=(-58, 0, 12), HandR=(10, 0, 0), Head=(13, -6, 9), Neck=(4, 0, 3), ArmL=(4, 0, 0))
    add(p, Shears=(-360 * 3 * u * u * (3 - 2 * u) + 4 * sin(t * 3), 0, 0))
    curl(p, "R", 14, 10)
    return add(p, Index1R=(-6, -34, 0), Index2R=(0, -30, 0))


def flowers(t):
    p = stance(t, 1.2)
    add(p, Spine1=(10, 0, 4 * sin(t * 0.55)), Spine2=(5, 0, 5 * sin(t * 0.55)), Head=(14, 9 * sin(t * 0.8), -8), Neck=(6, 0, 0))
    add(p, ArmL=(-52 + 7 * sin(t * 1.9), 4, 0), ForeL=(-46 + 9 * sin(t * 1.3), 0, 10), HandL=(18 + 10 * sin(t * 2.3), 0, 0), ArmR=(6, 0, 0), ForeR=(-8, 0, 0))
    return curl(p, "L", 14 + 12 * sin(t * 2.3), 18)


def trim(t):
    p = stance(t, 0.7)
    k = max(0, sin(t * 6)) if sin(t * 0.9) > -0.4 else 0.15
    w = 11 * sin(t * 0.6)
    add(p, Spine1=(0, 0, w), Spine2=(2, 0, w), Head=(4, 0, -w * 0.6), ArmR=(-66 + 9 * sin(t * 0.9), 4, 10), ForeR=(-26, 0, 8), HandR=(0, 0, 0), Shears=(-14, 0, 0))
    add(p, ArmL=(-58, 0, -14), ForeL=(-44, 0, -10), HandL=(12, 0, 0))
    curl(p, "L", 18, 22)
    return add(p, BladeA=(0, 24 * k, 0), BladeB=(0, -24 * k, 0))


def inspect(t):
    p = stance(t, 1.1)
    k = [(0, 0), (0.7, 66), (1.8, 66), (2.8, -66), (4, -66), (4.8, 0), (99, 0)]
    g = 0
    for a, b in zip(k, k[1:]):
        if a[0] <= t < b[0]:
            u = (t - a[0]) / (b[0] - a[0])
            g = a[1] + (b[1] - a[1]) * u * u * (3 - 2 * u)
    add(p, Spine1=(0, 0, g * 0.12), Spine2=(0, 0, g * 0.2), Neck=(0, 0, g * 0.28), Head=(-2, g * 0.06, g * 0.4), ArmR=(-16, 4, 0), ForeR=(-24, 0, 0))
    k = max(0, sin(t * 1.6))
    return add(p, BladeA=(0, 14 * k, 0), BladeB=(0, -14 * k, 0))


def loom(t):
    p = stance(t, 1.5)
    w = sin(t * 0.9)
    add(p, Head=(4, 17 * w, 5 * w), Neck=(4, 6 * w, 0), Spine2=(4, 3 * w, 0), ArmL=(-46, -10, 0), ForeL=(-58, 0, 6), HandL=(-26, 0, 0), ArmR=(-20, 6, 0), ForeR=(-34, 0, 0))
    curl(p, "L", -26 + 6 * sin(t * 1.4), 6)
    k = max(0, sin(t * 1.3))
    return add(p, BladeA=(0, 20 * k, 0), BladeB=(0, -20 * k, 0))


def listen(t):
    p = stance(t, 1.1)
    return add(p, Head=(2, 23, 14), Neck=(0, 9, 8), Spine2=(2, 5, 6), ArmL=(-6, 0, 0), ForeL=(-16, 0, 0), ArmR=(-6, 0, 0))


def dig(t):
    p = stance(t, 1.3)
    d = sin(t * 2.4)
    add(p, Pelvis=(16, 0, 0), Spine1=(20, 0, 0), Spine2=(14 + 2 * d, 0, 0), Head=(-26, 0, 0))
    add(p, ThighL=(-62, 0, 0), ShinL=(84, 0, 0), FootL=(-38, 0, 0), ThighR=(-24, 0, 0), ShinR=(96, 0, 0), FootR=(-16, 0, 0))
    return add(p, ArmL=(-34, 0, 0), ForeL=(-20 + 6 * d, 0, 0), ArmR=(-52 + 9 * d, 0, 0), ForeR=(-14 - 9 * d, 0, 0), BladeA=(0, 12 * max(0, d), 0), BladeB=(0, -12 * max(0, d), 0))


def squeeze(t):
    """протискивается боком: распластан, голова повёрнута вдоль щели"""
    ph = t * pi / 0.9
    p = stance(t, 0.5)
    s = sin(ph)
    add(p, Head=(0, 6, 52), Neck=(0, 0, 24), Spine2=(-4, 0, 6), ArmL=(-8, -48 - 8 * s, 0), ForeL=(8, -22, 0), HandL=(0, -12, 0), ArmR=(-4, 26 - 7 * s, 0), ForeR=(6, 4, 0))
    return add(p, ThighL=(0, -9 - 9 * s, 0), ShinL=(0, 6 + 5 * s, 0), ThighR=(0, 9 - 9 * s, 0), ShinR=(0, -6 + 5 * s, 0))


def reach(t):
    p = stance(t, 1.5)
    u = min(1, t / 0.45)
    add(p, Pelvis=(14 * u, 0, 0), Spine1=(13 * u, 0, -9 * u), Spine2=(12 * u, 0, -16 * u), Head=(-30 * u, 0, 16 * u), Neck=(-4 * u, 0, 6 * u))
    add(p, ArmL=(-132 * u, -4, 0), ForeL=(18 * u, 0, 0), HandL=(-14 * u, 0, 0), ArmR=(20 * u, 14 * u, 0), ForeR=(-50 * u, 0, 0))
    add(p, ThighL=(-34 * u, 0, 0), ShinL=(34 * u, 0, 0), FootL=(-10 * u, 0, 0), ThighR=(20 * u, 0, 0), ShinR=(8 * u, 0, 0), FootR=(-18 * u, 0, 0))
    return curl(p, "L", -14 * u, 4)


def scare(t):
    """скример: обе руки на вас, лезвия раскрыты"""
    p = stance(t, 0.6)
    add(p, Head=(6, 8 * sin(t * 21), 0), ArmL=(-112, -14, 0), ForeL=(-16, 0, 8), HandL=(-40, 0, 0), ArmR=(-128, -20, 0), ForeR=(-34, 0, 0), Shears=(30, 0, 0))
    curl(p, "L", -12, 26)
    k = 16 + 14 * sin(t * 16)
    return add(p, BladeA=(0, k, 0), BladeB=(0, -k, 0))


def cloth(p):
    """фартук и передние полы ложатся на поднятое бедро"""
    l, r = p.get("ThighL", (0, 0, 0))[0], p.get("ThighR", (0, 0, 0))[0]
    a = p.get("Apron1", (0, 0, 0))
    up = min(0, min(l, r) + 6)
    p["Apron1"] = (min(a[0], up * 1.05), a[1], a[2])
    b = p.get("Apron2", (0, 0, 0))
    p["Apron2"] = (b[0] - up * 0.7, b[1], b[2])
    for n, x in (("L", l), ("R", r)):
        a = p.get("TailFront1" + n, (0, 0, 0))
        p["TailFront1" + n] = (min(a[0], min(0, x + 6) * 0.95), a[1], a[2])
    return p


ALL = dict(stance=stance, walk=walk, chase=chase, twirl=twirl, flowers=flowers, trim=trim, inspect=inspect, loom=loom, listen=listen, dig=dig, squeeze=squeeze, reach=reach, scare=scare)


def apply(arm, name, t):
    """ставит позу и опускает модель так, чтобы нижняя подошва стояла на земле"""
    import bpy
    p = cloth(ALL[name](t))
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
        x, y, z = (math.radians(a) for a in p.get(b.name, (0, 0, 0)))
        r = (Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X"))
        m = b.bone.matrix_local.to_3x3()
        b.rotation_quaternion = (m.inverted() @ r @ m).to_quaternion()
    arm.location = (0, 0, 0)
    bpy.context.view_layer.update()
    low = 9
    for n in "LR":
        b = arm.pose.bones["Foot" + n]
        m = b.matrix @ b.bone.matrix_local.inverted()
        x = 0.42 if n == "L" else -0.42
        for y in (0.4, -0.9):
            low = min(low, (m @ Vector((x, y, 0))).z)
    arm.location.z = -low
    bpy.context.view_layer.update()
