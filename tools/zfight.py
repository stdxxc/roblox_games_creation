"""Ищет мерцание: видимые грани двух деталей, которые лежат в одной плоскости и перекрываются.
python tools/zfight.py место.rbxlx [папка, по умолчанию Workspace]   — найти
python tools/zfight.py место.rbxlx --fix стало.rbxlx               — исправить

Исправление двигает грань на SHIFT: торец, целиком закрытый соседом, утапливается в него (на вид ничего не меняется),
в остальных случаях чуть выступает меньшая деталь. Меняются только положение и размер деталей, остальной файл — байт в байт."""
import collections, math, re, sys
import xml.etree.ElementTree as E

EPS = 0.018  # ближе этого грани начинают спорить, кто впереди; намеренные слои отстоят от 0.025
SHIFT = 0.03


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


class Part:
    def __init__(self, item, path):
        p = {q.get("name"): q for q in item.find("Properties")}
        num = lambda q: [float(v.text) for v in q]
        self.name, self.path, self.item = p["Name"].text, path, item
        c = num(p["CFrame"])
        self.pos, r = c[:3], c[3:]
        self.axes = [(r[i], r[i + 3], r[i + 6]) for i in range(3)]
        self.half = [v / 2 for v in num(p.get("size", p.get("Size")))]
        self.color = p["Color3uint8"].text if "Color3uint8" in p else ""
        self.mat = p["Material"].text if "Material" in p else ""
        self.alpha = float(p["Transparency"].text) if "Transparency" in p else 0
        shape = p["shape"].text if "shape" in p else "1"
        self.block = item.get("class") == "Part" and shape == "1"
        self.round = item.get("class") == "Part" and shape == "2"  # цилиндр: плоские только торцы
        self.wedge = item.get("class") == "WedgePart"
        self.r = math.dist((0, 0, 0), self.half)
        self.moved = {}  # (ось, сторона) -> на сколько сдвинута грань
        self.old = (list(self.pos), list(self.half))

    def flat(self, i, s):
        return self.block or self.round and i == 0 or self.wedge and (i, s) not in ((1, 1), (2, -1))

    def foot(self, i):  # у цилиндра вместо круга берём вписанный квадрат
        return self.half[i] * (0.7 if self.round and i else 1)

    def push(self, i, s, d):
        self.half[i] += d / 2
        self.pos = [self.pos[m] + self.axes[i][m] * s * d / 2 for m in range(3)]
        self.moved[i, s] = self.moved.get((i, s), 0) + d

    def inside(self, q, m=0.0):
        d = [q[i] - self.pos[i] for i in range(3)]
        return not self.wedge and all(abs(dot(d, self.axes[i])) < self.foot(i) - m for i in range(3))


def load(path):
    out = []

    def walk(it, way):
        n = next((s.text or "" for s in it.find("Properties") if s.get("name") == "Name"), "") if it.find("Properties") is not None else ""
        if it.get("class") in ("Part", "MeshPart", "WedgePart"):
            out.append(Part(it, way))
            out[-1].index = len(out) - 1
        for c in it.findall("Item"):
            walk(c, way + [n])

    for it in E.parse(path).getroot().findall("Item"):
        if it.get("class") == "Workspace":
            walk(it, [])
    return [p for p in out if p.alpha < 0.98]


def clip(poly, box):
    for ax, s, lim in ((0, 1, box[0]), (0, -1, box[0]), (1, 1, box[1]), (1, -1, box[1])):
        new = []
        for i, a in enumerate(poly):
            b = poly[(i + 1) % len(poly)]
            da, db = lim - s * a[ax], lim - s * b[ax]
            if da >= 0:
                new.append(a)
            if (da >= 0) != (db >= 0):
                t = da / (da - db)
                new.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        poly = new
        if not poly:
            return []
    return poly


def overlap(a, b):
    """Совпадающие грани a и b: (площадь, точки, нормаль, грань a, грань b)."""
    for i in range(3):
        for s in (1, -1):
            if not a.flat(i, s):
                continue
            n = tuple(s * v for v in a.axes[i])
            fa = dot(a.pos, n) + a.half[i]
            for j in range(3):
                k = dot(b.axes[j], n)
                if abs(k) < 0.9995 or abs(dot(b.pos, n) + b.half[j] - fa) > EPS:
                    continue
                if not b.flat(j, 1 if k > 0 else -1):
                    continue
                if min(a.half[(i + 1) % 3], a.half[(i + 2) % 3], b.half[(j + 1) % 3], b.half[(j + 2) % 3]) < 0.03:
                    continue  # кромка тоньше 0.06 не видна
                u, v = a.axes[(i + 1) % 3], a.axes[(i + 2) % 3]
                p, q = (j + 1) % 3, (j + 2) % 3
                poly = []
                for x, y in ((1, 1), (1, -1), (-1, -1), (-1, 1)):
                    c = [b.pos[m] + x * b.foot(p) * b.axes[p][m] + y * b.foot(q) * b.axes[q][m] - a.pos[m] for m in range(3)]
                    poly.append((dot(c, u), dot(c, v)))
                poly = clip(poly, (a.foot((i + 1) % 3), a.foot((i + 2) % 3)))
                if len(poly) > 2:
                    area = abs(sum(poly[m - 1][0] * poly[m][1] - poly[m][0] * poly[m - 1][1] for m in range(len(poly)))) / 2
                    if area > 0.02:
                        mid = [sum(c[m] for c in poly) / len(poly) for m in (0, 1)]
                        pts = [mid] + [((c[0] + mid[0]) / 2, (c[1] + mid[1]) / 2) for c in poly] + [((c[0] * 9 + mid[0]) / 10, (c[1] * 9 + mid[1]) / 10) for c in poly]
                        yield area, [[a.pos[m] + n[m] * a.half[i] + x * u[m] + y * v[m] for m in range(3)] for x, y in pts], n, (i, s), (j, 1 if k > 0 else -1)


def layers(p):
    return "Patch" in p.name  # запечённые тени и лунный свет лежат слоями намеренно


class Scene:
    def __init__(self, parts):
        blocks = [p for p in parts if p.block or p.round or p.wedge]
        grid = collections.defaultdict(list)
        cells = lambda p: [(x, z) for x in range(int((p.pos[0] - p.r) // 8), int((p.pos[0] + p.r) // 8) + 1) for z in range(int((p.pos[2] - p.r) // 8), int((p.pos[2] + p.r) // 8) + 1)]
        # границы вдоль осей мира с запасом, чтобы не перебирать далёкие пары
        for p in blocks:
            e = [sum(abs(p.axes[k][m]) * p.half[k] for k in range(3)) + 0.2 for m in range(3)]
            p.lo, p.hi = [p.pos[m] - e[m] for m in range(3)], [p.pos[m] + e[m] for m in range(3)]
            for c in cells(p):
                grid[c].append(p)
        self.pairs, self.near = [], collections.defaultdict(list)
        seen = set()
        for cell in grid.values():
            for x, a in enumerate(cell):
                for b in cell[:x]:
                    if layers(a) and layers(b):
                        continue
                    if any(a.lo[m] > b.hi[m] or b.lo[m] > a.hi[m] for m in (0, 2, 1)):
                        continue
                    k = (a.index, b.index)
                    if k not in seen:
                        seen.add(k)
                        self.pairs.append((a, b))
                        if a.alpha < 0.05:
                            self.near[b.index].append(a)
                        if b.alpha < 0.05:
                            self.near[a.index].append(b)

    def find(self, folder="Workspace", only=None):
        bad = []
        for a, b in self.pairs:
            if folder not in a.path and folder not in b.path or only is not None and a.index not in only and b.index not in only:
                continue
            for area, pts, n, fa, fb in overlap(a, b):
                seen = [q for q in pts if not any(o.inside([q[m] + n[m] * (EPS + 0.02) for m in range(3)]) for o in self.near[a.index])]
                if seen and (n[1] > -0.9 and seen[0][1] > 0.02 or seen[0][1] > 1.5 or seen[0][1] < -100):
                    bad.append((area, a, b, seen[0], n, fa, fb))
        return bad


def fix(parts):
    scene, only, found = Scene(parts), None, []
    for turn in range(14):
        found = [t for t in found if t[1].index not in only and t[2].index not in only] + scene.find(only=only)
        bad, only = found, set()
        print(f"  проход {turn}: {len(bad)}")
        if not bad:
            break
        busy = set()
        for area, a, b, q, n, fa, fb in sorted(bad, key=lambda t: -t[0]):
            if (id(a), fa) in busy or (id(b), fb) in busy:
                continue
            size = lambda p, f: 4 * p.half[(f[0] + 1) % 3] * p.half[(f[0] + 2) % 3]
            free = [(p, f, o) for p, f, o in ((a, fa, b), (b, fb, a)) if not layers(p)]  # тени не двигаем
            ways = [(p, f, -SHIFT) for p, f, o in free if not layers(o) and area > size(p, f) * 0.995 and not o.inside(p.pos) and p.half[f[0]] > 0.1]
            ways += [(p, f, SHIFT) for p, f, o in sorted(free, key=lambda w: (size(w[0], w[1]), w[0].pos))]
            ways += [(p, f, -SHIFT) for p, f, o in free]
            # грань, сдвинутая в одну сторону, обратно не идёт, иначе детали гоняют друг друга по кругу
            p, f, d = next((w for w in ways if w[0].moved.get(w[1], 0) * w[2] >= 0), ways[0])
            p.push(f[0], f[1], d)
            only.add(p.index)
            busy.add((id(p), f))
    return bad


def save(old, new, parts):
    raw = open(old, encoding="utf-8", newline="").read()
    start = raw.index('<Item class="Workspace"')
    spans = [m.start() for m in re.finditer(r'<Item class="(?:Part|MeshPart|WedgePart)"', raw)]
    spans = [s for s in spans if s > start]
    edits = []
    for p in parts:
        if not p.moved:
            continue
        at = spans[p.index]
        block = raw[at : raw.index("</Properties>", at)]
        assert '<string name="Name">%s</string>' % p.name in block, p.name
        half = [(p.half[i], p.old[1][i]) for i in range(3)]
        for name, vals in (("CFrame", list(zip(p.pos, p.old[0]))), ("[sS]ize", [(2 * x, 2 * y) for x, y in half])):
            for axis, (now, was) in zip("XYZ", vals):
                if abs(now - was) > 1e-6:
                    m = re.search(r'name="%s">.*?<%s>([^<]*)</%s>' % (name, axis, axis), block, re.S)
                    assert abs(float(m.group(1)) - was) < 1e-4, (p.name, m.group(1), was)
                    edits.append((at + m.start(1), at + m.end(1), "%.9g" % now))
    out, at = [], 0
    for a, b, v in sorted(edits):
        out += [raw[at:a], v]
        at = b
    open(new, "w", encoding="utf-8", newline="").write("".join(out) + raw[at:])
    return len(edits)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    parts = load(sys.argv[1])
    if len(sys.argv) > 3 and sys.argv[2] == "--fix":
        left = fix(parts)
        moved = [p for p in parts if p.moved]
        far = max([abs(d) for p in moved for d in p.moved.values()], default=0)
        edits = save(sys.argv[1], sys.argv[3], parts)
        for area, a, b, q, n, fa, fb in left[:8]:
            print("   осталось", round(area, 2), a.name, b.name, [round(v, 2) for v in q], n)
        print(f"сдвинуто деталей {len(moved)} из {len(parts)}, самое большое смещение {far:.2f}, правок в файле {edits}, осталось мест {len(left)}")
        sys.exit(1 if left else 0)
    folder = sys.argv[2] if len(sys.argv) > 2 else "Workspace"
    bad = Scene(parts).find(folder)
    print(f"{folder}: мерцающих мест {len(bad)}")
    for k, v in collections.Counter(tuple(sorted((t[1].name, t[2].name))) for t in bad).most_common(12):
        print("  ", v, *k)
    sys.exit(1 if bad else 0)
