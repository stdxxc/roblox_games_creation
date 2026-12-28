"""Wheels turn a full revolution past the fixed brake parts; front wheels steer past arms and body. usage: motion_check.py file.blend"""
import math, os, sys
import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(sys.argv[1]))
OB = bpy.data.objects
def tree(o, M=None):
    m = (M or Matrix()) @ o.matrix_world
    return BVHTree.FromPolygons([m @ v.co for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
for t in ("FL", "RL"):
    hub = OB["Hub_" + t].matrix_world.translation
    fix = {n: tree(OB[n + t]) for n in ("Caliper_", "BrakePads_", "Fasteners_Caliper_", "Upright_")}
    bad = {}
    for a in range(0, 45, 3):                             # spokes repeat every 45 degrees
        M = Matrix.Translation(hub) @ Matrix.Rotation(math.radians(a), 4, "X") @ Matrix.Translation(-hub)
        for n in ("Rim_", "TyreValve_", "BrakeDisc_", "BrakeBobbins_", "BrakeBell_"):
            q = tree(OB[n + t], M)
            for k, f in fix.items():
                c = len(q.overlap(f))
                if c: bad[(n + t, k + t)] = max(c, bad.get((n + t, k + t), 0))
    print("SPIN %s:" % t, bad or "clear over a full turn")
hub = OB["Hub_FL"].matrix_world.translation
S_ = {o.name: tree(o) for c in ("Mechanics", "Interior", "Body", "Aero") for o in bpy.data.collections[c].objects
      if o.type == "MESH" and not o.name.endswith(("_FR", "_R", "_RL", "_RR")) and OB["Hub_FL"] not in (o.parent,)
      and min((o.matrix_world @ v.co).y for v in o.data.vertices) < .8 and not o.name.startswith(("Upright_F", "HubB"))}
for a in (-30, -25, -20, -15, -10, -5, 5, 10, 15, 20, 25, 30):
    M = Matrix.Translation(hub) @ Matrix.Rotation(math.radians(a), 4, "Z") @ Matrix.Translation(-hub)
    hit = {}
    for n in ("Tyre_FL", "Rim_FL"):
        q = tree(OB[n], M)
        for k, f in S_.items():
            c = len(q.overlap(f))
            if c: hit[k] = c
    print("STEER left wheel %+d deg:" % a, hit or "clear")
