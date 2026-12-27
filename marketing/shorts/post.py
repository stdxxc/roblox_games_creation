"""Сборка: кадры Blender -> туман, свечение, дождь, титры, звук -> MP4 1080x1920.
python post.py nights ПАПКА out.mp4 --card ПАПКА_ЗАСТАВКИ [--stills 1.0,5.2]"""
import argparse, json, math, os, random, subprocess, sys
from multiprocessing import Pool
import cv2, numpy as np, OpenEXR
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
W, H, FPS, CARD = 1080, 1920, 30, 1.9
WHITE, RED, YEL = (244, 238, 222), (226, 56, 40), (255, 205, 70)
DUR = {"nights": 14.3, "closet": 14.0, "chase": 11.6}
SCARE = {"nights": 13.45, "closet": 13.2, "chase": 10.25}
FOG = {"nights": ((.008, .014, .032), .016, 6), "chase": ((.008, .014, .032), .018, 6), "closet": ((.007, .009, .014), .01, 4)}
# начало, конец, текст, высота, кегль, цвет, шрифт
N = [("НОЧЬ 0", "ПРОСТО СТРИЖЁТ КУСТЫ"), ("НОЧЬ 1", "ПОЧТИ СПИТ"), ("НОЧЬ 2", "СЛЫШИТ ТВОЙ БЕГ"), ("НОЧЬ 3", "ОН НА РАБОТЕ"), ("НОЧЬ 4", "СРЕЗАЕТ ПУТЬ"), ("НОЧЬ 5", "ВОЗРОЖДЕНИЙ НЕТ")]
C = [0, 2.6, 4.8, 7.2, 9.2, 11.4, 13.45]
TEXT = {
    "nights": [(C[k], C[k + 1], N[k][0], .135, 190, RED if k > 3 else WHITE, "o") for k in range(6)]
    + [(C[k] + (.25 if k else 1.25), C[k + 1], N[k][1], .72, 84, YEL if k < 5 else RED, "o") for k in range(6)]
    + [(0, 1.2, "ДО КАКОЙ НОЧИ ДОЖИВЁШЬ?", .72, 84, YEL, "o")],
    "closet": [(0, 2.1, "ТЫ УСПЕЛ СПРЯТАТЬСЯ", .15, 96, WHITE, "o"), (2.3, 4.5, "СВЕЧИ ГАСНУТ,", .13, 96, YEL, "o"), (2.9, 4.5, "КОГДА ОН РЯДОМ", .19, 96, YEL, "o"),
               (4.9, 7.6, "НЕ ДЫШИ", .74, 130, RED, "o"), (9.2, 11.4, "КАЖЕТСЯ, УШЁЛ...", .15, 100, WHITE, "o"), (12.2, 13.2, "ОН ПРОВЕРЯЕТ ШКАФЫ", .15, 100, RED, "o")],
    "chase": [(0, 1.5, "ГЛАВНОЕ ПРАВИЛО:", .14, 100, WHITE, "o"), (.6, 1.5, "НЕ БЕГАТЬ", .205, 140, RED, "o"), (1.6, 2.7, "ОН СЛЫШИТ БЕГ", .14, 100, WHITE, "o"),
              (2.05, 2.7, "ЧЕРЕЗ ВЕСЬ САД", .2, 100, YEL, "o"), (3.1, 3.75, "ОЙ", .15, 190, WHITE, "o"), (3.8, 5.9, "БЕГИ!", .72, 230, RED, "o"),
              (7.0, 8.0, "ТУПИК", .15, 190, WHITE, "o"), (8.8, 10.1, "ГДЕ ОН?", .15, 160, WHITE, "o")],
}
FONT = {"o": "oswald.ttf", "a": "amatic-sc.ttf"}


def exr(path):
    f = OpenEXR.File(path, separate_channels=True)
    ch = {k: v.pixels for p in f.parts for k, v in p.channels.items()}
    rgb = np.stack([ch["ViewLayer.Combined." + c] for c in "RGB"], -1).astype("f")
    return rgb, ch["ViewLayer.Depth.Z"].astype("f")


def text_layer(items, t):
    im = Image.new("RGBA", (W, H)); any_ = False
    for a, b, s, y, size, col, fn in items:
        if not a <= t < b:
            continue
        any_ = True
        u = t - a
        k = 1 + .28 * max(0, 1 - u / .13) ** 2  # резкий вход
        f = ImageFont.truetype(f"{HERE}/fonts/{FONT[fn]}", int(size * k))
        w = f.getlength(s)
        if w > W * .88:
            f = ImageFont.truetype(f"{HERE}/fonts/{FONT[fn]}", int(size * k * W * .88 / w))
        r = random.Random(int(t * 12)); j = 5 if col == RED else 0
        ImageDraw.Draw(im).text((W / 2 + r.uniform(-j, j), H * y + r.uniform(-j, j)), s, font=f, fill=col + (255,), anchor="mm", stroke_width=max(5, size // 16), stroke_fill=(6, 5, 8, 255))
    return np.asarray(im, "f") / 255 if any_ else None


def over(img, layer):
    if layer is None:
        return img
    a = layer[..., 3:]
    sh = cv2.GaussianBlur(a, (0, 0), 16)[..., None] * .55
    img = img * (1 - sh)
    return img * (1 - a) + layer[..., :3] * a


def tone(x):
    x = np.maximum(x, 0)
    return np.clip(x * (2.51 * x + .03) / (x * (2.43 * x + .59) + .14), 0, 1) ** (1 / 2.2)


def rain(img, i, n, slant, k=1.):
    r = np.random.default_rng(i); lay = np.zeros((H, W), "f")
    for _ in range(n):
        d = r.uniform(.25, 1); L = 150 * d; x, y = r.uniform(-80, W + 80), r.uniform(-150, H)
        cv2.line(lay, (int(x), int(y)), (int(x + slant * L), int(y + L)), float(.22 * d), 2 if d > .7 else 1, cv2.LINE_AA)
    return img + cv2.GaussianBlur(lay, (0, 0), .9)[..., None] * np.array([.62, .75, 1], "f") * k


def doors(img, t, warm):
    """Створки шкафа вокруг щели; в финале их распахивают."""
    op = max(0, (t - 13.2) / .1); rat = 0
    if 12.75 < t < 13.2:
        rat = 7 * math.sin(t * 95)
    b = math.sin(t * 2.1) * 9; cx = W * .5 + b + rat
    hw = (235 + 14 * math.sin(t * .9)) * (1 + op * 5)
    X = np.arange(W, dtype="f")[None, :, None]; Y = np.arange(H, dtype="f")[:, None, None]
    cxl = cx + (Y - H / 2) * .012
    d = np.abs(X - cxl) - hw
    a = np.clip(d / 16 + .5, 0, 1)
    side = np.where(X < cx, -1, 1)
    plank = np.sin((d + 60) / 118 * 2 * np.pi) ; seam = np.exp(-((d + 40) % 178 - 89) ** 2 / 9) * .6
    wood = (.024 + .008 * plank + GRAIN * .02) * (1 - seam) * np.array([1, .72, .5], "f")
    rim = np.exp(-np.maximum(d, 0) / 26) * (np.array([.30, .17, .07], "f") if warm else np.array([.05, .075, .12], "f"))
    return img * (1 - a) + (wood * np.exp(-np.maximum(d, 0) / 330) + rim * (.55 + GRAIN)) * a


GRAIN = cv2.resize(np.random.default_rng(3).normal(0, .5, (50, W)).astype("f"), (W, H), interpolation=cv2.INTER_CUBIC)[..., None]
VIG = 1 - .5 * (((np.arange(W)[None, :] / W - .5) * 1.5) ** 2 + ((np.arange(H)[:, None] / H - .5) * 1.35) ** 2)[..., None].astype("f")
PL = {}


def base(name, d, i):
    """Линейный кадр в размере рендера."""
    m = json.load(open(f"{d}/{i:04d}.json"))
    p = f"{d}/{i:04d}.exr"
    fc, fk, f0 = FOG[name]

    def fog(rgb, z):
        k = np.minimum(.8, 1 - np.exp(-fk * np.maximum(z - f0, 0)))[..., None]
        return rgb * (1 - k) + np.array(fc, "f") * 1.6 * k
    if "plate" not in m:
        return fog(*exr(p)), m
    key = m["plate"]
    if key not in PL:
        PL[key] = fog(*exr(f"{d}/plate_{key}.exr"))
    img = PL[key].copy()
    if m["crop"]:
        c = fog(*exr(p)); h, w = img.shape[:2]; x0, x1, y0, y1 = m["crop"]
        X, Y = round(x0 * w), h - round(y1 * h); ch, cw = min(c.shape[0], h - Y), min(c.shape[1], w - X)
        e = np.ones((ch, cw), "f"); n = min(14, ch, cw); r = np.linspace(0, 1, n, dtype="f")
        if X > 0: e[:, :n] *= r
        if X + cw < w: e[:, -n:] *= r[::-1]
        if Y > 0: e[:n] *= r[:, None]
        if Y + ch < h: e[-n:] *= r[::-1][:, None]
        img[Y:Y + ch, X:X + cw] = img[Y:Y + ch, X:X + cw] * (1 - e[..., None]) + c[:ch, :cw] * e[..., None]
    return img, m


def frame(a):
    name, d, i, card = a
    t = i / FPS; rng = random.Random(i)
    if t >= DUR[name]:
        return card_frame(card, t - DUR[name], i)
    img, m = base(name, d, i)
    h, w = img.shape[:2]
    if name == "nights":
        n, u = m["night"], m["u"]
        if m["dark"]: img = img * .07
        elif n == 5 and not m["scare"]: img = img * (.8 + .2 * rng.random())
        if n and u < .3: img = img * (1 + 2.2 * (1 - u / .3) * (1 if int(u * 30) % 3 else .3)) * np.array([.92, 1, 1.12], "f")  # молния на стыке
    if name == "closet" and 3.3 < t < 4.15:       # свеча мигает перед тем, как погаснуть
        q = .5 + .5 * math.sin(t * 40) * math.sin(t * 17)
        img = base(name, d, int(9.5 * FPS))[0] * (1 - q) + img * q  # на 9,5 с в кадре только тёмный фон
    if name == "chase" and m["dark"]: img = img * .8
    # свет глаз: ореол, особенно когда он смотрит прямо на нас
    vis = [e for e in m.get("eyes", []) if e[2] > .4 and -.1 < e[0] < 1.1 and -.1 < e[1] < 1.1] if not (m.get("hide") or name == "chase" and (t < 2.7 or 6.3 <= t < 10.25)) else []
    face = max(0, m.get("facing", 0))
    if vis and face > .3:
        yy, xx = np.mgrid[0:h, 0:w].astype("f")
        for e in vis:
            r = max(1.5, w * .15 / e[2]); q = ((xx - e[0] * w) ** 2 + (yy - e[1] * h) ** 2) / r ** 2
            g = np.exp(-q / 2) * .6 + .1 / (1 + q * .22) * min(1.6, max(.5, 14 / e[2])) * (m["gaze"] > .3)
            img += (g * face ** 2 * (.07 if m.get("scare") or m.get("near") else 1))[..., None] * np.array([.72, .85, 1], "f")
    ex = {"nights": 2.0, "chase": 2.1, "closet": 2.2}[name]
    x = np.minimum(img * ex, 6)
    sm = cv2.resize(np.maximum(x - .75, 0), (180, 320), interpolation=cv2.INTER_AREA)
    x = x + cv2.resize(cv2.GaussianBlur(sm, (0, 0), 4) * .3 + cv2.GaussianBlur(sm, (0, 0), 16) * .3, (w, h))
    x = tone(x)
    # лёгкое движение камеры, удары и хроматическая аберрация
    amp = 1 if name != "chase" else 0
    z = W / w * (1.05 if amp else 1.02); hit = 0
    if m.get("scare"): hit = 26; z *= 1.03
    if name == "nights" and m["u"] < .12 and m["night"]: hit = 14
    dx = amp * 11 * math.sin(t * 1.1) + rng.uniform(-hit, hit); dy = amp * 13 * math.sin(t * 1.7 + 1) + rng.uniform(-hit, hit)
    ang = amp * .35 * math.sin(t * .8) + (rng.uniform(-1.5, 1.5) if hit > 20 else 0)
    ca = 7 if m.get("scare") else 1.6
    out = np.empty((H, W, 3), "f")
    for c in range(3):
        k = z * (1 + (c - 1) * ca / W)
        M = cv2.getRotationMatrix2D((w / 2, h / 2), ang, k); M[0, 2] += W / 2 - w / 2 + dx; M[1, 2] += H / 2 - h / 2 + dy
        out[..., c] = cv2.warpAffine(x[..., c], M, (W, H), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
    x = np.clip(out, 0, 1)
    if name == "closet": x = doors(x, t, m["plate"] == "lit")
    elif not m.get("scare"): x = rain(x, i, 150, .12 if name == "nights" else .05 + .3 * m.get("run", 0) * math.sin(t * 3), .55)
    if m.get("scare"): x = x * np.array([1.08, .9, .86], "f")
    x = finish(x, i)
    return (np.clip(over(x, text_layer(TEXT[name], t)), 0, 1) * 255).astype("u1").tobytes()


def finish(x, i):
    g = cv2.resize(np.random.default_rng(i + 99).normal(0, 1, (H // 2, W // 2)).astype("f"), (W, H))[..., None]
    l = x.mean(-1, keepdims=True)
    return np.clip((l + (x - l) * .92) * VIG + g * (.012 + .03 * np.sqrt(np.clip(l, 0, 1)) * (1 - l)), 0, 1)


def card_frame(card, u, i):
    if "card" not in PL:
        rgb, z = exr(f"{card}/0000.exr")
        k = np.minimum(.6, 1 - np.exp(-.012 * np.maximum(z - 12, 0)))[..., None] * (rgb.max(-1, keepdims=True) < 1.5)
        x = np.minimum((rgb * (1 - k) + np.array((.010, .017, .04), "f") * k) * 2, 5)
        s = cv2.resize(np.maximum(x - .7, 0), (W // 4, H // 4), interpolation=cv2.INTER_AREA)
        PL["card"] = tone(cv2.resize(x, (W, H)) + cv2.resize(cv2.GaussianBlur(s, (0, 0), 5) * .25 + cv2.GaussianBlur(s, (0, 0), 24) * .25, (W, H)))
    z = 1.02 + .03 * u; M = cv2.getRotationMatrix2D((W / 2, H * .4), 0, z)
    x = cv2.warpAffine(PL["card"], M, (W, H)) * min(1, u / .12)
    x = x * (1 - .8 * np.clip((np.arange(H)[:, None, None] / H - .5) / .16, 0, 1))
    x = finish(rain(x.astype("f"), i, 150, .12, .55), i)
    T = [(0, 9, "LATE GATE", .655, 330, WHITE, "a"), (.12, 9, "ПОСЛЕДНЯЯ КАЛИТКА", .75, 118, RED, "a"), (.3, 9, "ИЩИ В ROBLOX", .815, 64, WHITE, "o")]
    return (np.clip(over(x, text_layer(T, u)), 0, 1) * 255).astype("u1").tobytes()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("name"); ap.add_argument("dir"); ap.add_argument("out"); ap.add_argument("--card", default=""); ap.add_argument("--stills")
    A = ap.parse_args(); cv2.setNumThreads(1)
    if A.stills:
        fr = [int(float(v) * FPS) for v in A.stills.split(",")]
        with Pool(4) as p:
            ims = [cv2.resize(np.frombuffer(b, "u1").reshape(H, W, 3), (432, 768), interpolation=cv2.INTER_AREA) for b in p.imap(frame, [(A.name, A.dir, i, A.card) for i in fr])]
        k = 5; ims += [ims[0] * 0] * (-len(ims) % k)
        Image.fromarray(np.concatenate([np.concatenate(ims[j:j + k], 1) for j in range(0, len(ims), k)], 0)).save(A.out, quality=88)
        sys.exit()
    import audio
    wav = A.out[:-4] + ".wav"; audio.make(A.name, wav, DUR[A.name], CARD)
    ff = subprocess.Popen([audio.FFMPEG, "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "medium",
                           "-crf", "19", "-maxrate", "14M", "-bufsize", "20M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", A.out], stdin=subprocess.PIPE)
    n = int((DUR[A.name] + CARD) * FPS)
    with Pool(4) as p:
        for b in p.imap(frame, [(A.name, A.dir, i, A.card) for i in range(n)], chunksize=4):
            ff.stdin.write(b)
    ff.stdin.close(); ff.wait(); os.remove(wav); print("OK", A.out)
