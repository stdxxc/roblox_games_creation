"""Сборка серии: кадры -> туман, свечение, дождь, титры по голосу, заставка, звук -> MP4 1080x1920.
python post.py ep1 ПАПКА out.mp4 --card ПАПКА_ЗАСТАВКИ --voice 1.mp3 --words words.json [--stills 1,5.2]"""
import argparse, importlib.util, json, math, os, random, subprocess, sys
import multiprocessing as mp
import cv2, numpy as np
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
_s = importlib.util.spec_from_file_location("post0", os.path.join(HERE, "..", "post.py")); P0 = importlib.util.module_from_spec(_s); _s.loader.exec_module(P0)
from text import CARD, HOOK, captions
W, H, FPS = 1080, 1920, 24
WHITE, RED, YEL = P0.WHITE, P0.RED, P0.YEL
cv2.setNumThreads(1)
DUR = {"ep1": 21.9, "ep2": 17.9, "ep3": 20.5, "ep4": 23.4, "ep5": 25.6}
EXPO = (2.8, 2.3)
GAIN = {"ep1": {0: 1.7, 5: 1.15}, "ep3": {0: 1.35, 4: 1.35, 6: 1.35}, "ep4": {0: 1.6, 2: 1.4, 4: 1.25}, "ep5": {0: 1.3}}  # светлее отдельные планы
CAP = []
font = lambda n, s: ImageFont.truetype(f"{HERE}/../fonts/{n}", int(s))


def caption(t):
    """фраза крупно; произносимое слово подсвечено"""
    for a, b, L in CAP:
        if a <= t < b: break
    else: return None
    size = 104; words = [(w.upper(), s, r) for w, s, r in L]
    k = 1 + .16 * max(0, 1 - (t - a) / .11) ** 2
    f = font("oswald.ttf", size); sp = f.getlength(" ")
    rows, cur, cw = [], [], 0
    for w in words:
        l = f.getlength(w[0])
        if cur and cw + sp + l > W * .84: rows.append((cur, cw)); cur, cw = [], 0
        cw += (sp if cur else 0) + l; cur.append(w)
    rows.append((cur, cw))
    if len(rows) == 2 and len(rows[1][0]) == 1 and len(rows[0][0]) > 2:  # последнее слово не остаётся одно
        rows[1][0].insert(0, rows[0][0].pop())
    f = font("oswald.ttf", size * k); sp = f.getlength(" ")
    rows = [(row, sum(f.getlength(w[0]) for w in row) + sp * (len(row) - 1)) for row, _ in rows]
    im = Image.new("RGBA", (W, H)); d = ImageDraw.Draw(im); y = H * .70 - (len(rows) - 1) * size * .6
    now = max([s for _, s, _ in words if s <= t + .04], default=words[0][1])
    r = random.Random(int(t * 12))
    for row, rw in rows:
        x = (W - rw) / 2
        for w, s, red in row:
            col = RED if red else YEL if s == now else WHITE; j = 3 if red and s <= t else 0
            d.text((x + r.uniform(-j, j), y + r.uniform(-j, j)), w, font=f, fill=col + (255,), anchor="lm", stroke_width=9, stroke_fill=(6, 5, 8, 255)); x += f.getlength(w) + sp
        y += size * 1.2
    return np.asarray(im, "f") / 255


def base(d, i):
    m = json.load(open(f"{d}/{i:04d}.json")); rgb, z = P0.exr(f"{d}/{i:04d}.exr")
    fc, fk, f0 = ((.008, .014, .032), .016, 9) if m["out"] else ((.007, .009, .014), .008, 6)
    k = cv2.GaussianBlur(np.minimum(.8, 1 - np.exp(-fk * np.maximum(z - f0, 0))), (0, 0), .9)[..., None]  # иначе края зубчатые
    return rgb * (1 - k) + np.array(fc, "f") * 1.6 * k, m


def grade(img, m, i, t):
    h, w = img.shape[:2]; rng = random.Random(i)
    vis = [e for e in m.get("eyes", []) if e[2] > .4 and -.1 < e[0] < 1.1 and -.1 < e[1] < 1.1]
    face = max(0, m.get("facing", 0)); gz = m.get("gaze", 0)
    if vis and face > .3 and gz > .05:
        yy, xx = np.mgrid[0:h, 0:w].astype("f")
        for e in vis:
            r = max(1.5, w * .15 / e[2]); q = ((xx - e[0] * w) ** 2 + (yy - e[1] * h) ** 2) / r ** 2
            img = img + ((np.exp(-q / 2) * .5 + .1 / (1 + q * .22) * min(1.6, max(.5, 14 / e[2]))) * gz * face ** 2)[..., None] * np.array([1, .86, .62], "f")
    x = np.minimum(img * EXPO[m["out"]], 6)
    sm = cv2.resize(np.maximum(x - .75, 0), (180, 320), interpolation=cv2.INTER_AREA)
    x = x + cv2.resize(cv2.GaussianBlur(sm, (0, 0), 4) * .3 + cv2.GaussianBlur(sm, (0, 0), 16) * .3, (w, h))
    fl = m.get("flash", 0)
    if fl: x = x * (1 + 2.5 * fl) + np.array([.95, 1, 1.05], "f") * 3.5 * fl ** 2.2
    x = P0.tone(x)
    hit = 24 if m.get("scare") else 16 * m.get("hit", 0) + 9 * m.get("shake", 0)
    z = W / w * (1.05 if m.get("scare") else 1.035)
    dx, dy = rng.uniform(-hit, hit), rng.uniform(-hit, hit); ang = rng.uniform(-1.5, 1.5) if m.get("scare") else 0
    ca = 7 if m.get("scare") else 1.6; out = np.empty((H, W, 3), "f")
    for c in range(3):
        M = cv2.getRotationMatrix2D((w / 2, h / 2), ang, z * (1 + (c - 1) * ca / W)); M[0, 2] += W / 2 - w / 2 + dx; M[1, 2] += H / 2 - h / 2 + dy
        out[..., c] = cv2.warpAffine(x[..., c], M, (W, H), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
    x = np.clip(out, 0, 1)
    bl = cv2.GaussianBlur(x, (0, 0), 1.6); x = np.clip(x + (x - bl) * .55, 0, 1)
    if m["out"] and not m.get("scare"): x = P0.rain(x, i, 130, .1 + .3 * m.get("run", 0) * math.sin(t * 3), .5)
    if m.get("scare"): x = x * np.array([1.08, .9, .86], "f")
    return x


KEEP = {}


def card_frame(card, u, i, part):
    if card not in KEEP:
        img, m = base(card, 0); KEEP[card] = P0.tone(np.minimum(cv2.resize(img, (W, H), interpolation=cv2.INTER_CUBIC) * 2.1, 5))
    M = cv2.getRotationMatrix2D((W / 2, H * .35), 0, 1.02 + .03 * u); x = cv2.warpAffine(KEEP[card], M, (W, H)) * min(1, u / .12)
    x = x * (1 - .85 * np.clip((np.arange(H)[:, None, None] / H - .52) / .14, 0, 1))
    x = P0.finish(P0.rain(x.astype("f"), i, 130, .12, .5), i)
    return P0.over(x, P0.text_layer([(0, 9, f"ЧАСТЬ {part} ИЗ 5", .1, 110, YEL, "o"), (0, 9, "LATE GATE", .665, 320, WHITE, "a"), (.12, 9, "ПОСЛЕДНЯЯ КАЛИТКА", .755, 118, RED, "a"), (.3, 9, "ИЩИ В ROBLOX", .815, 64, WHITE, "o")], u))


def frame(a):
    name, d, i, card = a; t = i / FPS
    if i >= round(DUR[name] * FPS): return (np.clip(card_frame(card, max(0, t - DUR[name]), i, name[2]), 0, 1) * 255).astype("u1").tobytes()
    img, m = base(d, i)
    img = img * GAIN.get(name, {}).get(m["shot"], 1)
    x = P0.finish(grade(img, m, i, t), i)
    x = P0.over(x, P0.text_layer([(0, 2.6, HOOK[name], .14, 150, RED, "o"), (0, 2.6, f"ЧАСТЬ {name[2]} ИЗ 5", .215, 62, WHITE, "o")], t + .2))
    if not m.get("scare") or name != "ep4": x = P0.over(x, caption(t))
    return (np.clip(x, 0, 1) * 255).astype("u1").tobytes()


def init(c): CAP[:] = c


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("name"); ap.add_argument("dir"); ap.add_argument("out"); ap.add_argument("--card", default=""); ap.add_argument("--stills"); ap.add_argument("--voice"); ap.add_argument("--words", required=True); ap.add_argument("--jobs", type=int, default=os.cpu_count())
    A = ap.parse_args()
    CAP, miss = captions(A.name, json.load(open(A.words))[A.name[2]]); assert not miss, miss
    n = round((DUR[A.name] + CARD) * FPS)
    want = [round(float(v) * FPS) for v in A.stills.split(",")] if A.stills else range(n)
    jobs = [(A.name, A.dir, i, A.card) for i in want]
    with mp.Pool(A.jobs, init, (CAP,)) as pool:
        it = pool.imap(frame, jobs, 2)
        if A.stills:
            for j, b in zip(want, it): Image.fromarray(np.frombuffer(b, "u1").reshape(H, W, 3)).save(f"{A.out}_{j:04d}.jpg", quality=92)
            sys.exit()
        import audio
        wav = A.out + ".wav"; audio.make(A.name, A.voice, wav, DUR[A.name], CARD)
        ff = subprocess.Popen([audio.FFMPEG, "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-maxrate", "9M", "-bufsize", "18M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", A.out], stdin=subprocess.PIPE)
        for b in it: ff.stdin.write(b)
        ff.stdin.close(); assert ff.wait() == 0
    os.remove(wav); print("OK", A.out, n, "кадров")
