"""UV map in metres for woven parts: panels are flattened with little stretch, every island is turned so the cloth runs along the car
and scaled to real size. u = 0 lies on the centre line, so the shader can mirror the weave left and right like the real lay-up."""
import heapq
import math
import bpy
import bmesh
import numpy as np


COS = math.cos(math.radians(72))


def _tris(me):
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    lt = np.empty(n * 3, np.int32); me.loop_triangles.foreach_get("loops", lt)
    tp = np.empty(n, np.int32); me.loop_triangles.foreach_get("polygon_index", tp)
    lv = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", lv)
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co)
    return lt.reshape(-1, 3), tp, lv, co.reshape(-1, 3).astype(float)


def islands(me, angle, recut=(), old=None, cone=42):
    """Label of the smooth island of every polygon: split at sharp edges."""
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
    lab = np.full(len(bm.faces), -1); k = 0
    for f in bm.faces:
        if lab[f.index] >= 0: continue
        st = [f]; lab[f.index] = k
        while st:
            a = st.pop()
            for e in a.edges:
                if len(e.link_faces) != 2: continue
                b = e.link_faces[0] if e.link_faces[1] is a else e.link_faces[1]
                if lab[b.index] < 0 and b.material_index == a.material_index and e.calc_face_angle(9) < angle:
                    lab[b.index] = k; st.append(b)
        k += 1
    # an island that closes on itself (outer skin + rolled edge + inner skin) is cut where it bends most
    if old is not None: lab, k = old.copy(), int(old.max()) + 1
    A = np.array([f.calc_area() for f in bm.faces]); N = np.array([f.normal for f in bm.faces])
    vec = np.stack([np.bincount(lab, N[:, i] * A, k) for i in range(3)], 1); tot = np.bincount(lab, A, k)
    cos = COS if old is None else math.cos(math.radians(cone))
    for i in (np.nonzero((np.linalg.norm(vec, axis=1) < .45 * tot) & (tot > 1e-7))[0] if old is None else recut):
        todo = set(np.nonzero(lab == i)[0].tolist()); first = True
        order = sorted(todo, key=lambda j: -A[j])
        for j in order:
            if j not in todo: continue
            if not first: k += 1
            lb = i if first else k - 1
            first = False
            m = N[j] * A[j]; hp = [(0., j)]; todo.discard(j)
            while hp:
                _, a = heapq.heappop(hp)
                mm = m / np.linalg.norm(m)
                if a != j and N[a] @ mm < cos: todo.add(a); continue
                lab[a] = lb; m = m + N[a] * A[a] * (a != j)
                for e in bm.faces[a].edges:
                    for b in e.link_faces:
                        if b.index in todo: todo.discard(b.index); heapq.heappush(hp, (e.calc_face_angle(9), b.index))
    if old is None:                                        # steep walls inside a skin stay with it; only the rolled edge between two skins is cut
        ar = np.bincount(lab, A); big = ar > .12 * ar.max(); root = {int(i): int(i) for i in np.nonzero(~big)[0]}; nb = {}

        def top(i):
            while root[i] != i: i = root[i]
            return i
        pairs = {tuple(sorted((lab[e.link_faces[0].index], lab[e.link_faces[1].index]))) for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(9) < angle}
        for a, b in pairs:
            if a != b and not big[a] and not big[b]: root[top(b)] = top(a)
        for a, b in pairs:
            if big[a] != big[b]: nb.setdefault(top(int(b if big[a] else a)), set()).add(int(a if big[a] else b))
        to = np.array([i if big[i] or len(nb.get(top(int(i)), ())) != 1 else next(iter(nb[top(int(i))])) for i in range(len(ar))]); lab = to[lab]
    for e in bm.edges: e.seam = bool(len(e.link_faces) != 2 or lab[e.link_faces[0].index] != lab[e.link_faces[1].index])
    bm.to_mesh(me); bm.free()
    return lab, k


def carbon_uv(ob, flatten=True, angle=42, name="CarbonUV", method="CONFORMAL", _lab=None):
    me = ob.data
    lab, k = islands(me, math.radians(angle)) if _lab is None else (_lab, 0)
    k = int(lab.max()) + 1
    uvl = me.uv_layers.get(name) or me.uv_layers.new(name=name)
    me.uv_layers.active = uvl; uvl.active_render = True
    lt, tp, lv, co = _tris(me)
    M = np.array(ob.matrix_world); P = co @ M[:3, :3].T + M[:3, 3]
    p = P[lv[lt]]                                          # triangle corners in the closed pose
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]); A = np.linalg.norm(n, axis=1); n /= np.maximum(A, 1e-15)[:, None]
    isl = lab[tp]
    if flatten:
        for o in bpy.context.view_layer.objects.selected: o.select_set(False)
        hid = ob.hide_get(); ob.hide_set(False)
        bpy.context.view_layer.objects.active = ob; ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.unwrap(method=method, margin=.001)
        bpy.ops.object.mode_set(mode="OBJECT"); ob.select_set(False); ob.hide_set(hid)
        me = ob.data; uvl = me.uv_layers[name]
        uv = np.empty(len(me.loops) * 2, np.float32); uvl.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2).astype(float)
    else:
        uv = np.zeros((len(me.loops), 2))
    out = np.zeros_like(uv); stats = []
    for i in range(k):
        s = isl == i
        if not s.any(): continue
        ps, ns, As = p[s], n[s], A[s]
        nm = (ns * As[:, None]).sum(0); flat = np.linalg.norm(nm) / As.sum(); nm /= max(np.linalg.norm(nm), 1e-12)
        ref = np.array((0, 1., 0)) if abs(nm[1]) < .80 else np.array((0, 0, 1.))       # cloth runs along the car, or upright on faces that look fore and aft
        L = lt[s]
        done = False
        if flatten and flat < .9985:
            q = uv[L]; e1, e2 = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]; det = e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]
            if ((np.abs(det) > 1e-14) & (As > 1e-11)).any():
                sg = np.sign(det.sum())
                ok = (np.abs(det) > 1e-14) & (As > 1e-11)
                E1, E2 = ps[:, 1] - ps[:, 0], ps[:, 2] - ps[:, 0]
                # derivative of uv along the reference direction laid on the surface
                r = ref - ns * (ns @ ref)[:, None]
                G = np.stack([E1, E2], 2); g = np.einsum("nki,nkj->nij", G, G); d2 = np.linalg.det(g); ok &= d2 > 1e-23
                ab = np.zeros((len(ps), 2)); ab[ok] = np.linalg.solve(g[ok], np.einsum("nki,nk->ni", G, r)[ok][..., None])[..., 0]
                duv = e1 * ab[:, :1] + e2 * ab[:, 1:]
                z = (duv[:, 0] + 1j * duv[:, 1] * 1) * As
                th = np.angle(z[ok].sum()); rr = np.sqrt(As / np.maximum(np.abs(det), 1e-30)); oo = np.argsort(rr); sc = rr[oo][np.searchsorted(np.cumsum(As[oo]), As.sum() / 2)]
                c_, s_ = math.cos(math.pi / 2 - th), math.sin(math.pi / 2 - th)       # reference direction -> +v
                R = np.array(((c_, -s_), (s_, c_))) * sc
                a3, a2 = As, np.abs(det) * sc * sc; ra = np.sqrt(a2[ok] / a3[ok]); o_ = np.argsort(ra); cw = np.cumsum(a3[ok][o_]) / a3[ok].sum()
                q5, q95 = ra[o_][min(len(cw) - 1, np.searchsorted(cw, .05))], ra[o_][min(len(cw) - 1, np.searchsorted(cw, .95))]
                cs = np.abs(ns @ nm); oc = np.argsort(cs); p5 = cs[oc][np.searchsorted(np.cumsum(As[oc]), As.sum() * .05)]     # flat projection: worst stretch 1/cos
                if q95 / max(q5, 1e-6) <= 1 / max(p5, 1e-6) * 1.05:
                    ix = np.unique(L); out[ix] = uv[ix] @ R.T; done = True
                    stats.append((As.sum() / 2, i, q5, q95, 1.))
                else: stats.append((As.sum() / 2, i, p5, 1., 0.))
        if not done:
            v_ = ref - nm * (nm @ ref); v_ /= np.linalg.norm(v_); u_ = np.cross(v_, nm)
            ix = np.unique(L); w = P[lv[ix]]; out[ix] = np.stack([w @ u_, w @ v_], 1)
        # put u = 0 on the centre line, left parts on the plus side and right parts on the minus side
        cx = ps.mean(1)[:, 0]; U = out[L].mean(1)[:, 0]; near = np.abs(cx) < .03
        if near.any() and abs((cx * As).sum() / As.sum()) < .03: out[ix, 0] -= np.average(U[near] - cx[near], weights=As[near] + 1e-15)
        elif (cx * As).sum() > 0: out[ix, 0] += .10 - out[ix, 0].min()
        else: out[ix, 0] -= .10 + out[ix, 0].max()
    bad = [a[1] for a in stats if a[0] > 2e-4 and (a[2] < .66 or a[3] > 1.5)]
    if bad and _lab is None:                               # not flattenable in one piece: cut along its creases and try again
        return carbon_uv(ob, flatten, angle, name, method, islands(me, 0, bad, lab)[0])
    uvl.data.foreach_set("uv", out.astype(np.float32).ravel())
    me.update()
    return stats, dict(p=p, isl=isl, A=A, uv=out[lt], n=n)
