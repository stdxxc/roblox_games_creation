"""Detached slivers left by the panel cuts: closed islands far smaller than the panel they belong to. One panel is one shell."""
import bmesh
PANELS = [n for n in ("FrontHood", "RearHood", "Roof") + tuple(a + "_" + L for L in "LR" for a in ("Door", "FrontFender", "RearFender", "Sill", "RearBumper", "FrontArchFlare")) if n in OB]
for n in PANELS:
    me = OB[n].data; bm = bmesh.new(); bm.from_mesh(me); seen, isl = set(), []
    for v in bm.verts:
        if v in seen: continue
        st, g = [v], []; seen.add(v)
        while st:
            a = st.pop(); g.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen: seen.add(b); st.append(b)
        c = [max(q.co[i] for q in g) - min(q.co[i] for q in g) for i in range(3)]; isl.append((sum(x * x for x in c) ** .5, g))
    big = max(s for s, _ in isl); small = [(s, g) for s, g in isl if s < .08]
    print("panel", n, "islands", len(isl), "size %.2f m" % big, "slivers", [(round(s, 3), len(g), tuple(round(x, 2) for x in g[0].co)) for s, g in small], "others", [round(s, 2) for s, g in isl if .08 <= s < big])
    if small:
        bmesh.ops.delete(bm, geom=[v for _, g in small for v in g], context="VERTS"); bm.to_mesh(me); me.update()
    bm.free()
