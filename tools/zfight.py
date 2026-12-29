"""Ищет мерцание: видимые грани двух деталей, которые лежат в одной плоскости и перекрываются.
python tools/zfight.py место.rbxlx [имя папки в Map, по умолчанию Maze]"""
import collections, math, sys
import xml.etree.ElementTree as E

EPS = 0.03  # ближе этого грани начинают спорить, кто впереди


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
        self.block = item.get("class") == "Part" and ("shape" not in p or p["shape"].text == "1")
        self.r = math.dist((0, 0, 0), self.half)

    def inside(self, q, m=0.0):
        d = [q[i] - self.pos[i] for i in range(3)]
        return all(abs(dot(d, self.axes[i])) < self.half[i] - m for i in range(3))


def load(path):
    out = []

    def walk(it, way):
        n = next((s.text or "" for s in it.find("Properties") if s.get("name") == "Name"), "") if it.find("Properties") is not None else ""
        if it.get("class") in ("Part", "MeshPart", "WedgePart"):
            out.append(Part(it, way))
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
    """Совпадающие грани a и b: (площадь, точка, нормаль)."""
    for i in range(3):
        for s in (1, -1):
            n = tuple(s * v for v in a.axes[i])
            fa = dot(a.pos, n) + a.half[i]
            for j in range(3):
                k = dot(b.axes[j], n)
                if abs(k) < 0.9995 or abs(dot(b.pos, n) + b.half[j] - fa) > EPS:
                    continue
                if min(a.half[(i + 1) % 3], a.half[(i + 2) % 3], b.half[(j + 1) % 3], b.half[(j + 2) % 3]) < 0.03:
                    continue  # кромка тоньше 0.06 не видна
                u, v = a.axes[(i + 1) % 3], a.axes[(i + 2) % 3]
                p, q = (j + 1) % 3, (j + 2) % 3
                poly = []
                for x, y in ((1, 1), (1, -1), (-1, -1), (-1, 1)):
                    c = [b.pos[m] + x * b.half[p] * b.axes[p][m] + y * b.half[q] * b.axes[q][m] - a.pos[m] for m in range(3)]
                    poly.append((dot(c, u), dot(c, v)))
                poly = clip(poly, (a.half[(i + 1) % 3], a.half[(i + 2) % 3]))
                if len(poly) > 2:
                    area = abs(sum(poly[m - 1][0] * poly[m][1] - poly[m][0] * poly[m - 1][1] for m in range(len(poly)))) / 2
                    if area > 0.02:
                        mid = [sum(c[m] for c in poly) / len(poly) for m in (0, 1)]
                        pts = [mid] + [((c[0] + mid[0]) / 2, (c[1] + mid[1]) / 2) for c in poly]
                        yield area, [[a.pos[m] + n[m] * a.half[i] + x * u[m] + y * v[m] for m in range(3)] for x, y in pts], n


def find(parts, folder):
    grid = collections.defaultdict(list)
    cells = lambda p: [(x, z) for x in range(int((p.pos[0] - p.r) // 12), int((p.pos[0] + p.r) // 12) + 1) for z in range(int((p.pos[2] - p.r) // 12), int((p.pos[2] + p.r) // 12) + 1)]
    blocks = [p for p in parts if p.block]
    for p in blocks:
        for c in cells(p):
            grid[c].append(p)
    done, bad = set(), []
    for a in blocks:
        if folder not in a.path:
            continue
        for b in {id(q): q for c in cells(a) for q in grid[c]}.values():
            key = (min(id(a), id(b)), max(id(a), id(b)))
            if a is b or key in done or math.dist(a.pos, b.pos) > a.r + b.r:
                continue
            done.add(key)
            for area, pts, n in overlap(a, b):
                near = {id(q): q for c in cells(a) for q in grid[c]}.values()
                seen = [q for q in pts if not any(o.alpha < 0.05 and o.inside([q[m] + n[m] * (EPS + 0.02) for m in range(3)]) for o in near)]
                if seen and seen[0][1] > 0.02 and n[1] > -0.9:
                    bad.append((area, a, b, seen[0], n))
    return bad


if __name__ == "__main__":
    folder = sys.argv[2] if len(sys.argv) > 2 else "Maze"
    bad = find(load(sys.argv[1]), folder)
    print(f"{folder}: мерцающих мест {len(bad)}")
    for k, v in collections.Counter(tuple(sorted((a.name, b.name))) + ("верх" if n[1] > 0.9 else "бок",) for _, a, b, _, n in bad).most_common(20):
        print("  ", v, *k)
    for area, a, b, q, n in sorted(bad, key=lambda t: -t[0])[:12]:
        print("   %6.2f  %s / %s  у (%.1f, %.1f, %.1f)" % (area, a.name, b.name, *q))
    sys.exit(1 if bad else 0)
