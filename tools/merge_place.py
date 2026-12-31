"""Переносит правки кода и свет в плейс, сохранённый из Studio; всё остальное остаётся байт в байт.
python tools/merge_place.py плейс.rbxlx со_светом.rbxlx src_старый src_новый стало.rbxlx [папка_готовых] [сборка.rbxlx] [Hub,Map]
папка_готовых — уже слитые скрипты (client/, server/, shared/, first/): они встают как есть.
сборка — отсюда берётся новая сторожка (Workspace.Hub), карта (Workspace.Map), предметы побочных дел (Workspace.Extras); их лампы попадают в те же группы LightKit, что и старые.
Скрипты сливаются в три стороны (git merge-file): отличия плейса от репозитория сохраняются, конфликт останавливает работу."""
import base64, collections, html, os, re, struct, subprocess, sys, tempfile, uuid

ROOTS = {
    "/ReplicatedStorage:ReplicatedStorage/Shared:Folder/": "shared",
    "/ServerScriptService:ServerScriptService/Server:Script/": "server",
    "/StarterPlayer:StarterPlayer/StarterPlayerScripts:StarterPlayerScripts/Client:LocalScript/": "client",
}
# строки, которые в плейсе уже переведены: чтобы соседняя правка не считалась конфликтом
SAID = {
    'prompt(n, "Прочитать", Config.Notes[id].Title, 7)': 'prompt(n, "Read", Config.Notes[id].Title.en, 7)',
    'prompt(model.PromptPart, "Спрятаться", ': 'prompt(model.PromptPart, "Hide", ',
    'prompt(key.Shaft, "Взять", "Ржавый ключ", 9)': 'prompt(key.Shaft, "Take", "Rusty Key", 9)',
}
LIGHT = {"Brightness", "Range", "Angle", "Color", "Density", "Haze", "Glare", "Ambient", "OutdoorAmbient", "ExposureCompensation", "FogEnd", "FogStart", "Contrast", "Saturation", "TintColor", "Intensity"}
LIGHTS = {"PointLight", "SpotLight", "SurfaceLight", "Lighting", "Atmosphere", "ColorCorrectionEffect", "BloomEffect"}
TOKEN = re.compile(r'<Item class="([^"]+)"[^>]*>|</Item>|<Properties>|</Properties>|<!\[CDATA\[.*?\]\]>', re.S)


def items(text):
    """путь предмета -> (начало, конец) его свойств; начало всего предмета — в starts"""
    out, starts, seen, stack, begin = {}, {}, collections.Counter(), [], 0
    for m in TOKEN.finditer(text):
        t = m.group(0)
        if t.startswith("<Item"):
            stack.append([m.group(1), None, m.start()])
        elif t == "</Item>":
            stack.pop()
        elif t == "<Properties>":
            begin = m.end()
        elif t == "</Properties>" and stack and stack[-1][1] is None:
            n = re.search(r'<string name="Name">([^<]*)</string>', text[begin:m.start()])
            top = stack[-1]
            way = stack[-2][1] if len(stack) > 1 else ""
            top[1] = f"{way}/{html.unescape(n.group(1)) if n else top[0]}:{top[0]}"
            key = f"{top[1]}#{seen[top[1]]}"
            seen[top[1]] += 1
            out[key], starts[key] = (begin, m.start()), top[2]
    return out, starts


def props(body):
    return {m.group(2): m for m in re.finditer(r'<(\w+) name="([^"]+)">(.*?)</\1>', body, re.S)}


def attrs(b64):
    """имя -> (тип, байты значения)"""
    b = base64.b64decode(re.sub(r"<!\[CDATA\[|\]\]>|\s", "", html.unescape(b64)))
    out, o = {}, 4
    for _ in range(struct.unpack_from("<I", b)[0] if len(b) >= 4 else 0):
        k = struct.unpack_from("<I", b, o)[0]
        name, o = b[o + 4:o + 4 + k].decode(), o + 4 + k
        t = b[o]
        o += 1
        n = {3: 1, 4: 4, 5: 4, 6: 8, 14: 4, 15: 12, 17: 12, 16: 8, 9: 8, 10: 16}.get(t) or (4 + struct.unpack_from("<I", b, o)[0] if t == 2 else None)
        if n is None:
            return None
        out[name] = (t, b[o:o + n])
        o += n
    return out


def pack(a):
    return base64.b64encode(struct.pack("<I", len(a)) + b"".join(struct.pack("<I", len(k.encode())) + k.encode() + bytes([t]) + v for k, (t, v) in a.items())).decode()


def value(t, v):
    return round(struct.unpack("<f" if t == 5 else "<d", v)[0], 4) if t in (5, 6) else tuple(round(x * 255) for x in struct.unpack("<3f", v)) if t == 15 else v


def nums(s):
    return [float(x) for x in re.sub(r"<[^>]+>", " ", s).split()]


def merge(user, base, new, name):
    for a, b in SAID.items():
        if b in user:
            base, new = base.replace(a, b), new.replace(a, b)
    with tempfile.TemporaryDirectory() as d:
        for n, s in (("user", user), ("base", base), ("new", new)):
            open(os.path.join(d, n), "w", encoding="utf-8", newline="\n").write(s)
        r = subprocess.run(["git", "merge-file", "-p", "--diff3", *(os.path.join(d, n) for n in ("user", "base", "new"))], capture_output=True)
    out = r.stdout.decode("utf-8")
    if r.returncode:
        i = out.find("<<<<<<<")
        sys.exit(f"конфликт в {name}:\n{out[max(0, i - 200):i + 2500]}")
    return out


FOLDERS = {  # группа LightKit по папке, где стоит лампа
    "Lodge": "Indoor", "Pads": "Indoor", "Outside": "Street",
    "House": "Indoor", "Furniture": "Indoor", "Maze": "Street", "Yard": "Street", "Gate": "Street",
}


def graft(raw, build, root, nl):
    """папка Workspace.root из сборки текстом, теги ссылаются на SharedStrings самого плейса"""
    known = {base64.b64decode(re.sub(r"\s", "", m.group(2))): m.group(1) for m in re.finditer(r'<SharedString md5="([^"]+)">([^<]{0,400})</SharedString>', raw)}
    own, starts = items(build)
    begin, depth = starts[f"/Workspace:Workspace/{root}:Folder#0"], 0
    for m in TOKEN.finditer(build, begin):
        depth += m.group(0).startswith("<Item") - (m.group(0) == "</Item>")
        if depth == 0:
            end = m.end()
            break
    edits, lamps = [], collections.Counter()
    for k, (a, b) in own.items():
        if not begin <= a < end:
            continue
        p = props(build[a:b])
        assert not [n for n, m in p.items() if m.group(1) == "SharedString" and n != "Tags"], f"чужие данные: {k}"
        way = [x.split("#")[0].split(":") for x in k.split("/")[1:]]
        name, cls = way[-1]
        tag = base64.b64decode(re.sub(r"<!\[CDATA\[|\]\]>|\s", "", p["Tags"].group(3))) if "Tags" in p else b""
        if cls in LIGHTS:
            group = "Moonlight" if cls == "SurfaceLight" else FOLDERS[way[2][0]]
            tag = (b"Flicker\0" if b"Flicker" in tag else b"") + b"LightGroup:" + group.encode()
            lamps[group] += 1
        elif name == "MoonPatches":
            tag = b"LightShadow:Moonlight"
        elif name == "BakedShadows" and root == "Hub":
            tag = b"LightShadow:Indoor"
        elif len(way) > 2 and way[-2][0] == "BakedShadows" and cls == "Folder":
            tag = b"LightShadow:" + name.encode()
        if "Tags" in p:
            edits.append((a + p["Tags"].start(), a + p["Tags"].end(), ""))
        if tag:
            edits.append((b, b, f'<SharedString name="Tags">{known[tag]}</SharedString>'))
    out, at = [], begin
    for a, b, t in sorted(edits):
        out += [build[at:a], t]
        at = b
    text = "".join(out) + build[at:end]
    text = re.sub(r'referent="([^"]*)"', lambda m: f'referent="{root.upper()}{m.group(1)}"', text)
    text = re.sub(r'(<Ref name="[^"]*">)(?!null)([^<]+)', lambda m: f"{m.group(1)}{root.upper()}{m.group(2)}", text)
    print(f"{root}: ламп {dict(lamps)}, предметов", text.count("<Item "))
    return text.replace("\r\n", "\n").replace("\n", nl)


def main(old, lit, src0, src1, new, ready=None, build=None, roots="Hub"):
    sys.stdout.reconfigure(encoding="utf-8")
    raw = open(old, encoding="utf-8", newline="").read()
    light = open(lit, encoding="utf-8", newline="").read()
    nl = "\r\n" if "\r\n" in raw[:2000] else "\n"
    read = lambda d, n: open(os.path.join(d, n), encoding="utf-8").read()
    mine, starts = items(raw)
    theirs, _ = items(light)
    edits, moved = [], collections.Counter()
    def source(text):
        return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>").replace("\n", nl) + "]]>"
    # свет
    for key, (a, b) in mine.items():
        cls = key.rsplit(":", 1)[1].split("#")[0]
        if key not in theirs or not (cls in LIGHTS or "/LightGroups:" in key):
            continue
        p, q = props(raw[a:b]), props(light[slice(*theirs[key])])
        for n in LIGHT & set(p) & set(q):
            x, y = nums(p[n].group(3)), nums(q[n].group(3))
            if len(x) != len(y) or any(abs(i - j) > 1e-3 for i, j in zip(x, y)):
                inner = q[n].group(3)
                if "<R>" in p[n].group(3):
                    inner = p[n].group(3)
                    for ch, v in zip("RGB", y):
                        inner = re.sub(f"<{ch}>[^<]*</{ch}>", f"<{ch}>{v:.9g}</{ch}>", inner)
                edits.append((a + p[n].start(3), a + p[n].end(3), inner))
                moved[f"{cls}.{n} {x} -> {y}"] += 1
        if "AttributesSerialize" in p and "AttributesSerialize" in q:
            m = p["AttributesSerialize"]
            x, y = attrs(m.group(3)), attrs(q["AttributesSerialize"].group(3))
            if x is None or y is None:
                assert re.sub(r"<[^>]*\[|\]\]>|\s", "", m.group(3)) == re.sub(r"<[^>]*\[|\]\]>|\s", "", q["AttributesSerialize"].group(3)), f"непонятные атрибуты: {key}"
                continue
            diff = [k for k in y if k not in x or value(*x[k]) != value(*y[k])]
            if diff:
                for k in diff:
                    moved[f"{key.split('/')[-1].split('#')[0]}@{k} {value(*x[k]) if k in x else 'нет'} -> {value(*y[k])}"] += 1
                    x[k] = y[k]
                edits.append((a + m.start(3), a + m.end(3), f"<![CDATA[{pack(x)}]]>"))
    for root in roots.split(",") if build else ():
        key = f"/Workspace:Workspace/{root}:Folder#0"
        if key not in starts:  # такой папки в плейсе ещё нет: встаёт перед картой
            a = starts["/Workspace:Workspace/Map:Folder#0"]
            edits.append((a, a, graft(raw, open(build, encoding="utf-8", newline="").read(), root, nl) + nl))
            continue
        a, depth = starts[key], 0
        for m in TOKEN.finditer(raw, a):
            depth += m.group(0).startswith("<Item") - (m.group(0) == "</Item>")
            if depth == 0:
                break
        edits = [e for e in edits if not a <= e[0] < m.end()]
        edits.append((a, m.end(), graft(raw, open(build, encoding="utf-8", newline="").read(), root, nl)))
    done = set()
    for folder in ("client", "server", "shared", "first") if ready else ():
        for f in sorted(os.listdir(os.path.join(ready, folder))) if os.path.isdir(os.path.join(ready, folder)) else ():
            name = f.split(".")[0]
            root = {v: k for k, v in ROOTS.items()}.get(folder, "/ReplicatedFirst:ReplicatedFirst/")
            key = root[:-1] + "#0" if name == "init" else f"{root}{name}:ModuleScript#0"
            a, b = mine[key if key in mine else key.replace(":ModuleScript", ":LocalScript")]  # экран загрузки — LocalScript
            m = props(raw[a:b])["Source"]
            edits.append((a + m.start(3), a + m.end(3), source(read(ready, f"{folder}/{f}"))))
            done.add(f"{folder}/{name}")
            print("готовый скрипт", folder, f)
    # скрипты
    for root, folder in ROOTS.items():
        for f in sorted(os.listdir(os.path.join(src1, folder))):
            if f"{folder}/{f.split(chr(46))[0]}" in done:
                continue
            fresh = read(src1, f"{folder}/{f}")
            has = os.path.exists(os.path.join(src0, folder, f))
            if has and read(src0, f"{folder}/{f}") == fresh:
                continue
            name = f.split(".")[0]
            key = root[:-1] + "#0" if name == "init" else f"{root}{name}:ModuleScript#0"
            if has:
                a, b = mine[key]
                m = props(raw[a:b])["Source"]
                was = m.group(3)
                was = was[9:-3].replace("]]]]><![CDATA[>", "]]>") if was.startswith("<![CDATA[") else html.unescape(was)
                out = merge(was.replace("\r\n", "\n"), read(src0, f"{folder}/{f}"), fresh, name)
                edits.append((a + m.start(3), a + m.end(3), source(out)))
                print("скрипт", folder, f)
            else:
                assert key not in mine, f"{name} уже есть"
                at = min(p for k, p in starts.items() if k.startswith(root) and k.endswith(":ModuleScript#0") and "/" not in k[len(root):])  # перед первым соседом
                edits.append((at, at, f'<Item class="ModuleScript" referent="RBX{uuid.uuid4().hex.upper()}">{nl}<Properties>{nl}<string name="Name">{name}</string>{nl}<ProtectedString name="Source">{source(fresh)}</ProtectedString>{nl}</Properties>{nl}</Item>{nl}'))
                print("новый скрипт", folder, f)
    # папка настроек SoundKit: появляется один раз, дальше в ней только то, что настроили в Studio
    if "/ReplicatedStorage:ReplicatedStorage/SoundSettings:Configuration#0" not in mine:
        at = starts["/ReplicatedStorage:ReplicatedStorage/Shared:Folder#0"]
        edits.append((at, at, f'<Item class="Configuration" referent="RBX{uuid.uuid4().hex.upper()}">{nl}<Properties>{nl}<string name="Name">SoundSettings</string>{nl}</Properties>{nl}</Item>{nl}'))
        print("новая папка SoundSettings")
    for k, n in sorted(moved.items()):
        print(f"свет ×{n}: {k}")
    edits.sort()
    out, at = [], 0
    for a, b, t in edits:
        assert a >= at
        out += [raw[at:a], t]
        at = b
    open(new, "w", encoding="utf-8", newline="").write("".join(out) + raw[at:])
    print("правок:", len(edits))


if __name__ == "__main__":
    main(*sys.argv[1:9])
