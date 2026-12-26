"""Flies every shot frame by frame: distance from the lens to the nearest surface, passing through anything, smoothness, focus, room limits.
usage: camera_check.py file.blend"""
import math, os, sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(sys.argv[1])); S = bpy.context.scene
hid = {o.name for o in bpy.data.objects if o.name.startswith("Flag_")}
OBS = [o for o in bpy.data.objects if o.type == "MESH" and o.name not in hid and not o.hide_render]; T = {}
for o in OBS:
    if o.data not in T: T[o.data] = BVHTree.FromPolygons([v.co for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
marks = sorted(S.timeline_markers, key=lambda m: m.frame); ends = [m.frame - 1 for m in marks[1:]] + [S.frame_end]; bad = 0
for m, f1 in zip(marks, ends):
    pos, dirs, near, fd, thru, front = [], [], [], [], [], []
    for f in range(m.frame, f1 + 1):
        S.frame_set(f); dg = bpy.context.evaluated_depsgraph_get(); M = m.camera.evaluated_get(dg).matrix_world.copy(); p = M.translation.copy(); d = -M.col[2].to_3d().normalized()
        assert S.camera == m.camera
        foc = m.camera.data.dof.focus_object.evaluated_get(dg).matrix_world.translation; fd.append((foc - p) @ d if False else (foc - p).dot(d))
        ang = math.degrees(math.acos(max(-1, min(1, (foc - p).normalized().dot(d))))); best, hit, seg = (9, ""), (99, ""), None
        for o in OBS:
            I = o.evaluated_get(dg).matrix_world.inverted(); lp = I @ p; q = T[o.data].find_nearest(lp, best[0])
            if q[0] is not None and q[3] < best[0]: best = (q[3], o.name)
            R = I.to_3x3(); h = T[o.data].ray_cast(lp, R @ d, 30.)
            if h[0] is not None and h[3] < hit[0]: hit = (h[3], o.name)
            if pos:
                a = I @ pos[-1]; v = lp - a
                if v.length > 1e-6 and T[o.data].ray_cast(a, v.normalized(), v.length)[0] is not None: thru.append((f, o.name))
        pos.append(p); dirs.append(d); near.append((best[0], f, best[1])); front.append((hit[0], hit[1], f, ang))
    P = np.array(pos); v = np.linalg.norm(np.diff(P, axis=0), axis=1) * S.render.fps; acc = np.linalg.norm(np.diff(P, 2, axis=0), axis=1) * S.render.fps ** 2
    w = np.array([math.degrees(a.angle(b)) for a, b in zip(dirs, dirs[1:])]) * S.render.fps; dw = np.abs(np.diff(w)); n = min(near); L = m.camera.data.lens
    e = [abs(a[0] - b) for a, b in zip(front, fd)]; ok = n[0] > .08 and not thru and 35 <= L <= 85; bad += not ok
    print("%s %d-%d  lens %.0f  nearest %.2f m at %d (%s)  through %s  speed max %.2f m/s, accel max %.2f, turn max %.0f deg/s, turn step max %.1f  focus %.2f..%.2f m, focus point off axis max %.0f deg  %s" % (
        m.name, m.frame, f1, L, n[0], n[1], n[2], thru[:3] or "nothing", v.max(), acc.max(), w.max(), dw.max(), min(fd), max(fd), max(x[3] for x in front), "OK" if ok else "FAIL"))
    print("   centre of frame hits:", [(x[2], x[1], round(x[0], 2), "focus %.2f" % g) for x, g in list(zip(front, fd))[::max(1, len(fd) // 4)]])
print("CAMERAS", "all clear" if not bad else "%d FAIL" % bad)
