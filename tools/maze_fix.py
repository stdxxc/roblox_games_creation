"""Убирает мерцание стен лабиринта в плейсе, сохранённом из Studio. Меняет только размер и место стен (Hedge)
и перекладину арки, остальной файл байт в байт.
python tools/maze_fix.py было.rbxlx стало.rbxlx"""
import re, sys

EPS = 0.02
ITEM = re.compile(r'<Item class="Part"[^>]*>\s*<Properties>.*?</Properties>', re.S)


def field(block, tag, name, axis):
    m = re.search(r'<%s name="%s">.*?<%s>([^<]*)</%s>' % (tag, name, axis, axis), block, re.S)
    return m.start(1), m.end(1), float(m.group(1))


def fmt(v):
    return "%.9g" % v


def trim(walls):
    """walls: списки [x0, x1, z0, z1, верх]. Та же логика, что в tools/build_map.luau."""
    cuts, cross = 0, []
    along_x = [w for w in walls if w[1] - w[0] > w[3] - w[2]]
    along_z = [w for w in walls if w[1] - w[0] <= w[3] - w[2]]

    def cut(a, b, i):  # конец стены a внутри стены b -> обрезать a по ближней грани b
        if abs(a[i] - b[i]) < EPS and b[i + 1] < a[i + 1]:
            a[i] = b[i + 1]
        elif abs(a[i + 1] - b[i + 1]) < EPS and b[i] > a[i]:
            a[i + 1] = b[i]
        else:
            return False
        return True

    for a in along_x:
        for b in along_z:
            if min(a[1], b[1]) - max(a[0], b[0]) < EPS or min(a[3], b[3]) - max(a[2], b[2]) < EPS:
                continue
            if cut(a, b, 0) or cut(b, a, 2):
                cuts += 1
            else:
                cross.append((a, b))
    return cuts, cross


def main(old, new):
    raw = open(old, encoding="utf-8", newline="").read()
    walls, beams = [], []
    for m in ITEM.finditer(raw):
        t = m.group(0)
        name = re.search(r'<string name="Name">([^<]*)<', t).group(1)
        if name not in ("Hedge", "Part"):
            continue
        f = {(g, x): field(t, *g, x) for g in (("CoordinateFrame", "CFrame"), ("Vector3", "size")) for x in "XYZ"}
        c = [f[("CoordinateFrame", "CFrame"), x][2] for x in "XYZ"]
        s = [f[("Vector3", "size"), x][2] for x in "XYZ"]
        if name == "Hedge":
            assert re.search(r"<R00>1</R00>.*<R11>1</R11>.*<R22>1</R22>", t, re.S), "стена повёрнута"
            walls.append(([c[0] - s[0] / 2, c[0] + s[0] / 2, c[2] - s[2] / 2, c[2] + s[2] / 2, c[1] + s[1] / 2], m.start(), f))
        elif abs(c[0]) < EPS and abs(c[1] - 11) < EPS and abs(c[2] - 42) < EPS and abs(s[0] - 9.6) < EPS:
            beams.append((m.start(), f))
    before = [list(w[0]) for w in walls]
    cuts, cross = trim([w[0] for w in walls])
    flat = [(a, b) for a, b in cross if abs(a[4] - b[4]) < 0.05]
    edits = []

    def put(at, f, group, axis, v):
        p = f[group, axis]
        edits.append((at + p[0], at + p[1], fmt(v)))

    moved = 0
    for (w, at, f), o in zip(walls, before):
        for lo, hi, axis in ((0, 1, "X"), (2, 3, "Z")):
            if (w[lo], w[hi]) != (o[lo], o[hi]):
                moved += 1
                put(at, f, ("CoordinateFrame", "CFrame"), axis, (w[lo] + w[hi]) / 2)
                put(at, f, ("Vector3", "size"), axis, w[hi] - w[lo])
    for a, b in flat:  # перекрёсток, где верх двух стен почти на одной высоте
        for w, at, f in walls:
            if w is b:
                put(at, f, ("Vector3", "size"), "Y", f[("Vector3", "size"), "Y"][2] - 0.2)
                put(at, f, ("CoordinateFrame", "CFrame"), "Y", f[("CoordinateFrame", "CFrame"), "Y"][2] - 0.1)
    for at, f in beams:
        put(at, f, ("Vector3", "size"), "X", 9.8)
    assert len({e[0] for e in edits}) == len(edits)
    for a, b, v in sorted(edits, reverse=True):
        raw = raw[:a] + v + raw[b:]
    open(new, "w", encoding="utf-8", newline="").write(raw)
    print(f"стен {len(walls)}, обрезано концов {cuts} у {moved} стен, перекрёстков {len(cross)}, из них с одинаковым верхом {len(flat)}, перекладин {len(beams)}")


if __name__ == "__main__":
    main(*sys.argv[1:3])
