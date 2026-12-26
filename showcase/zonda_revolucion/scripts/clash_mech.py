"""All-pairs intersection list for the mechanics. usage: clash_mech.py file.blend [prefix filter]"""
import os, sys
import bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from zlib_geo import bvh
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(sys.argv[1]))
A = [o for c in ("Mechanics", "Wheels") for o in bpy.data.collections[c].objects if o.type == "MESH"]
B = [o for c in ("Body", "Aero", "Interior", "Lights") for o in bpy.data.collections[c].objects if o.type == "MESH"]
import numpy as np
box, tr = {}, {}
for o in A + B:
    P = np.array([o.matrix_world @ v.co for v in o.data.vertices]); box[o.name] = (P.min(0), P.max(0)); tr[o.name] = bvh(o)
def hit(a, b):
    p, q = box[a.name], box[b.name]
    if (p[0] > q[1]).any() or (q[0] > p[1]).any(): return 0
    return len(tr[a.name].overlap(tr[b.name]))
def base(n): return n.split(".")[0]
seen = []
for i, a in enumerate(A):
    if a.name.endswith(("_R", "_FR", "_RR", "_R1", "_R2")): continue
    for b in A[i + 1:] + B:
        k = hit(a, b)
        if k: seen.append((a.name, b.name, k))
# Bolted, welded, pressed or threaded joints: contact is intended there. Anything else is an error.
JOINTS = """Tyre Tyre_Marking|Engine_PlugCover Script_Plug|Script_Plug Script_Plug|Upright Caliper|HubBearing DriveJointOuter|HubBearing Upright|HubBearing BrakeBell|Wishbone(Upper|Lower) (Frame_PivotLug|Frame_LowerLug|FrontPivot|Fasteners_)|Wishbone Upright
RockerPlate (Fasteners_|RockerPivot|PullRod|RollBarLink|Shock_)|RollBar RollBar|DriveShaft DriveJoint|DriveJointInner Gearbox|ToeLink (Upright|Frame_)|TieRod (Upright|SteeringRack)|PullRod Wishbone
Shock_(\\w\\w) Shock_\\1|Shock ShockClevis|Shock Fasteners|SteeringRack SteeringRack|FrontSubframe (FrontPivot|SteeringRack)
Engine_ Engine_|Engine_ Fasteners|Engine_RearPlate Gearbox|Engine_Head Exhaust_(Primaries|Flanges)|Engine_IntakeRunners Intake_Plenum|Intake_ (Intake_|Fasteners)|Engine_WiringLoom (Engine_|Gearbox|Intake_)
Exhaust_ Exhaust_|Exhaust_Hanger Fasteners|Gearbox (Gearbox|Fasteners|ShockClevis|Frame_|Cradle_)|ShockClevis (Fasteners|ShockClevis)
(Frame_|Cradle_) (Frame_|Cradle_|Fasteners)|Frame_(Main|Roof|Lower)\\w* Monocoque_RearBulkhead|DiffuserStay (Frame_|Diffuser)|(Oil|Coolant)Tank (Oil|Coolant)Hose|OilHose Engine|(OilHose|Engine_WiringLoom) Monocoque_RearBulkhead|CoolantHose Monocoque|Radiator_ Radiator_
Tyre Rim|Tyre TyreValve|Rim (RimStripe|TyreValve|CentreNut)|Brake(Disc|Bell) Brake(Bell|Bobbins)|Caliper (BrakePads|Fasteners)|BrakePads Fasteners
TowHook (TowHook|Cradle_|Fasteners)|ServiceConnector (ServiceConnector|DiffuserPlate|Cradle_Bracket)|Exhaust_Hanger Cradle_Leg
Fasteners_DoorHinge DoorHinge|DoorHinge_Bracket DoorHinge_Link|DoorHinge_Arm (Door_|DoorHinge_Link)""".replace("\n", "|")
import re
def split_top(t):
    out, d, c = [], 0, ""
    for ch in t:
        d += (ch == "(") - (ch == ")")
        if ch == "|" and d == 0: out.append(c); c = ""
        else: c += ch
    return out + [c]
RULES = split_top(JOINTS)
def joint(a, b):
    for r in RULES:
        p, q = split_sp(r)
        for x, y in ((a, b), (b, a)):
            if re.match("(?:%s).* (?:%s)" % (p, q), x + " " + y): return True
    return False
def split_sp(r):
    d = 0
    for i, ch in enumerate(r):
        d += (ch == "(") - (ch == ")")
        if ch == " " and d == 0: return r[:i], r[i + 1:]
bad = [x for x in seen if not joint(x[0], x[1])]
if "-v" in sys.argv:
    for x in seen: print("%-26s %-26s %5d %s" % (*x, "" if x in bad else "joint"))
print("MECH PAIRS touching %d, intended joints %d, ERRORS %d" % (len(seen), len(seen) - len(bad), len(bad)))
for a, b, k in bad: print("   CLASH %-26s %-26s %d" % (a, b, k))
