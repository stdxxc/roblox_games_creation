"""Cabin parts against body, glass and each other. usage: clash_cabin.py file.blend [-v]"""
import os, re, sys
import bpy
import numpy as np
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from zlib_geo import bvh
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(sys.argv[1]))
G = lambda *c: [o for n in c for o in bpy.data.collections[n].objects if o.type == "MESH"]
A, B = G("Interior"), G("Body", "Glass", "Aero", "Mechanics", "Wheels")
box, tr = {}, {}
for o in A + B:
    P = np.array([o.matrix_world @ v.co for v in o.data.vertices]); box[o.name] = (P.min(0), P.max(0)); tr[o.name] = bvh(o)
fam = lambda n: re.split(r"[_]", n)[0]
# parts of one assembly may touch, plus these mounts
FAM = [{"Seat", "Harness", "Fasteners"}, {"SteeringWheel", "Tacho", "Fasteners"}, {"Display", "Fasteners"}, {"GaugePod", "Gauge", "Fasteners"}, {"Console", "Fasteners"}, {"SillBadge"}, {"Vent"}, {"Extinguisher"}, {"Pedal"}, {"CutOff", "ConsoleBox"},
       {"ConsoleBox", "Fasteners"}, {"DoorCard", "DoorPull", "DoorStrap", "Fasteners"}, {"Cage", "Fasteners"}, {"HeelPlate"}, {"FootRest"}, {"Monocoque", "Footwell", "Floor"}]
MOUNT = [("Vent|Display|GaugePod|Console", "Dashboard"), ("Cage", "Monocoque"), ("Fasteners_Cage", "Monocoque"), ("SteeringColumn", "SteeringColumn|SteeringShaft|SteeringWheel|Cage"), ("SteeringWheel_QuickRelease", "Steering"), ("SteeringShaft", "Monocoque|SteeringRack|SteeringShaft"),
         ("SteeringCord", "SteeringWheel|ConsoleBox"), ("Seat_Brackets|Extinguisher_Clamps|Pedal|HeelPlate|FootRest|CentreTunnel|ConsoleBox", "Floor|CentreTunnel|Monocoque"), ("ConsoleBox", "CentreTunnel"), ("SillBadge", "Monocoque"), ("DoorCard|DoorPull", "Door_"),
         ("Footwell", "Dashboard|Monocoque|Scuttle"), ("Harness", "Cage"), ("Monocoque", "Dashboard"), ("Frame_|OilHose|Engine_Wiring|CoolantHose|Fasteners_Frame", "Monocoque"), ("Monocoque_Scuttle", "Windshield|FrontHood|FrontFender"), ("Console_Bridge", "Dashboard"), ("Headliner", "Monocoque"), ("GaugePod", "Display"), ("Vent_Duct", "Dashboard")]
def ok(a, b):
    if any(fam(a) in f and fam(b) in f for f in FAM): return True
    return any((re.match(p, x) and re.match(q, y)) for p, q in MOUNT for x, y in ((a, b), (b, a)))
bad, n = [], 0
for i, a in enumerate(A):
    if a.name.endswith("_R") and "Pod" not in a.name: continue
    for b in A[i + 1:] + B:
        p, q = box[a.name], box[b.name]
        if (p[0] > q[1]).any() or (q[0] > p[1]).any(): continue
        k = len(tr[a.name].overlap(tr[b.name]))
        if k:
            n += 1
            if not ok(a.name, b.name): bad.append((a.name, b.name, k))
print("CABIN PAIRS touching %d, ERRORS %d" % (n, len(bad)))
for x in bad: print("   CLASH %-26s %-26s %d" % x)

# steering wheel turned both ways: the rim, paddles and buttons must stay clear of everything that does not turn
import math
from mathutils import Matrix
W = bpy.data.objects["SteeringWheel"]
parts = [W] + [o for o in W.children_recursive if o.type == "MESH"]
fixed = [o for o in A if o not in parts and o.name not in ("SteeringColumn", "SteeringCord")]
hit, M0 = {}, W.matrix_world.copy()
for d in range(-180, 181, 15):
    W.matrix_world = M0 @ Matrix.Rotation(math.radians(d), 4, "Z")
    bpy.context.view_layer.update()
    for p_ in parts:
        t = bvh(p_)
        P = np.array([p_.matrix_world @ Vector(c) for c in p_.bound_box])
        for o in fixed:
            q = box[o.name]
            if (P.min(0) > q[1]).any() or (q[0] > P.max(0)).any(): continue
            if t.overlap(tr[o.name]): hit.setdefault((p_.name, o.name), []).append(d)
print("WHEEL TURN -180..180:", hit or "clear")
