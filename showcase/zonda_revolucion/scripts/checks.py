"""Numeric checks shared by the build scripts (run inside their namespace)."""
import bmesh as _bm
bpy.context.view_layer.update()
lo, hi, who, bad, tot = np.full(3, 9.), np.full(3, -9.), {}, [], 0
for o in CAR.all_objects:
    if o.type != "MESH": continue
    P = np.array([o.matrix_world @ v.co for v in o.data.vertices])
    if not len(P): bad.append("EMPTY " + o.name); continue
    tot += len(o.data.polygons)
    if o.name.split("_")[0] not in ("Mirror", "MirrorGlass", "MirrorStalk"):
        for a in range(3):
            if P[:, a].min() < lo[a]: lo[a] = P[:, a].min(); who["min" + "xyz"[a]] = o.name
            if P[:, a].max() > hi[a]: hi[a] = P[:, a].max(); who["max" + "xyz"[a]] = o.name
    b = _bm.new(); b.from_mesh(o.data)
    k = sum(not e.is_manifold for e in b.edges)
    if k: bad.append("%s open edges %d" % (o.name, k))
    b.free()
print("BBOX without mirrors", (hi - lo).round(4), lo.round(4), hi.round(4), who)
print("OBJECTS", sum(o.type == "MESH" for o in CAR.all_objects), "POLYS", tot)
print("TOPOLOGY", bad or "ok")
trees = {}
def _t(n):
    if n not in trees: trees[n] = bvh(OB[n])
    return trees[n]
BIG = ["FrontHood", "RearHood", "Roof", "Windshield"] + [n + "_" + L for L in "LR" for n in
       ("Door", "FrontFender", "RearFender", "Sill", "RearBumper", "SideGlass", "FrontArchFlare")]
PANELS = BIG
clash = []
for i, a in enumerate(PANELS):
    for b in PANELS[i + 1:]:
        k = _t(a).overlap(_t(b))
        if k: clash.append("%s x %s (%d)" % (a, b, len(k)))
for a in ("Tyre_FL", "Tyre_RL", "Tyre_FR", "Tyre_RR", "RearWing_Flap", "Seat_L", "Seat_R", "Dashboard", "SteeringWheel", "Engine_Plenum"):
    if a not in OB: continue
    for b in PANELS + ["RearWing_Main", "WingEndplate_L", "WingEndplate_R", "Monocoque_RearBulkhead", "SkirtBlock_L1", "SkirtBlock_L2"]:
        if b in OB and _t(a).overlap(_t(b)): clash.append(a + " x " + b)
for L in "LR":                                    # lamps must stay under their covers
    for j in "12":
        g_ = "HeadlightGlass_%s%s" % (L, j)
        for n in ("HeadlightProjector", "Headlight"):
            if _t(g_).overlap(_t("%s_%s%s" % (n, L, j))): clash.append(n + " x " + g_)
for L in "LR":
    for n in ("FrontInnerPanel_", "RearInnerPanel_"):
        for b in PANELS + ["Tyre_F" + L, "Tyre_R" + L]:
            if _t(n + L).overlap(_t(b)): clash.append(n + L + " x " + b)
# air passages must be open: a ray into the mouth may only stop deep inside
for n, o_, d_, deep in [("FrontDuct_L", (.60, -1.4, .20), (0, 1, 0), .60), ("FrontDuct_R", (-.60, -1.4, .20), (0, 1, 0), .60), ("RoofScoop", (0, .6, 1.10), (0, 1, 0), .45),
                        ("FenderScoop_L", (.775, 1.9, .84), (0, 1, 0), .24), ("FenderScoop_R", (-.775, 1.9, .84), (0, 1, 0), .24)]:
    h_ = _t(n).ray_cast(Vector(o_), Vector(d_))
    print("  opening %s: %s" % (n, "open" if h_[0] is None or h_[3] > deep else "BLOCKED at %.3f" % h_[3]))
def gap(a, b):
    """Panel gap: 5th percentile / median of the nearest distance along the facing edges."""
    me, mw = OB[a].data, OB[a].matrix_world
    d = [_t(b).find_nearest(mw @ v.co, .012)[3] for v in me.vertices]
    d = np.array([x for x in d if x is not None])
    return "%s | %s: min %.1f, median %.1f mm" % (a, b, d.min() * 1000, np.median(d[d < max(.006, d.min() * 1.6)]) * 1000) if len(d) else "%s | %s: no contact" % (a, b)
for a, b in (("Door_L", "FrontFender_L"), ("Door_L", "RearFender_L"), ("Door_L", "Roof"), ("Door_L", "Sill_L"), ("FrontHood", "FrontFender_L"),
             ("RearHood", "RearFender_L"), ("RearHood", "Roof"), ("RearFender_L", "RearBumper_L"), ("SideGlass_L", "Door_L"), ("Windshield", "Roof")):
    print("  gap", gap(a, b))
print("CLASHES", clash or "none")
