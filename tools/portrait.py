"""Портрет для рамы: python tools/portrait.py рендер.png папка [просмотр.png]
Берёт рендер Canvas из tools/blender/badges.py, пишет маслом, старит и рвёт на четыре обрывка: папка/Portrait1..4.png (512×512, прозрачные края)."""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

src, out = sys.argv[1], sys.argv[2]
W, H = 1024, 1024
rng = np.random.default_rng(15)
im = Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS)
a = np.asarray(im, float) / 255


def blur(x, r):
    """среднее по окну 2r+1 через накопленные суммы"""
    p = np.pad(x, [(r + 1, r), (r + 1, r)] + [(0, 0)] * (x.ndim - 2), "edge").cumsum(0).cumsum(1); k = 2 * r + 1
    return (p[k:, k:] - p[:-k, k:] - p[k:, :-k] + p[:-k, :-k]) / k ** 2


def noise(cell, seed):
    r = np.random.default_rng(seed); s = r.random((H // cell + 3, W // cell + 3)).astype("f4")
    return np.asarray(Image.fromarray(s).resize((W, H), Image.BICUBIC), float)


def oil(x, r):  # фильтр Кувахары: из четырёх соседних окон берётся самое ровное, получаются мазки
    m, v = blur(x, r), blur(x ** 2, r); v = (v - m ** 2).sum(2)
    c = [(np.roll(m, (i * r, j * r), (0, 1)), np.roll(v, (i * r, j * r), (0, 1))) for i in (-1, 1) for j in (-1, 1)]
    k = np.argmin([q[1] for q in c], 0)
    return np.take_along_axis(np.stack([q[0] for q in c]), k[None, ..., None], 0)[0]


yy, xx = np.mgrid[0:H, 0:W] / np.array([H, W])[:, None, None]
lift = .5 * np.exp(-(((xx - .775) / .1) ** 2 + ((yy - .255) / .06) ** 2))  # лицо под шляпой должно читаться
a = a ** (1 - lift[..., None] * .95)
a = np.clip(a, 0, 1) ** .74  # в доме темно: краски светлее, чем на обычной картине
b = oil(oil(a, 5), 3)
b = b * .7 + oil(a, 2) * .3
lum = b.mean(2, keepdims=True); b = lum + (b - lum) * 1.12
stroke = noise(5, 1) + noise(11, 2) - 1; b *= 1 + .1 * stroke[..., None]
b = b * np.array([1.03, .985, .87]) + np.array([.02, .012, 0])  # пожелтевший лак
n = noise(46, 3) * .6 + noise(19, 4) * .4; n2 = noise(38, 5) * .6 + noise(16, 6) * .4
crack = np.minimum(np.abs((n * 9) % 1 - .5), np.abs((n2 * 9) % 1 - .5))
b *= (1 - .42 * np.clip(1 - crack / .022, 0, 1) * (noise(90, 7) > .42))[..., None]
b *= (1 - .3 * np.clip((np.hypot(xx - .5, yy - .5) - .45) / .3, 0, 1))[..., None]
weave = .03 * (np.sin(np.arange(W) * 2.1)[None] + np.sin(np.arange(H) * 2.1)[:, None]); b *= (1 + weave)[..., None]
b = np.clip(b, 0, 1)

os.makedirs(out, exist_ok=True)
back = np.zeros((H, W, 3)) + np.array([34, 28, 24]) / 255; whole = back.copy()
h = W // 2
edge = lambda s: 15 * (noise(40, s) - .5) * 2 + 9 * (noise(13, s + 1) - .5) * 2 + 4 * (noise(5, s + 2) - .5) * 2
for i, (cx, cy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
    sl = np.s_[cy * h:cy * h + h, cx * h:cx * h + h]
    y, x = np.mgrid[0:h, 0:h]
    inner = np.minimum(h - x if cx == 0 else x, h - y if cy == 0 else y)  # до линий разрыва
    outer = np.minimum(x if cx == 0 else h - x, y if cy == 0 else h - y)
    d = np.minimum(inner - 24 + edge(20 + i * 7)[sl], outer - 7 + edge(60 + i * 7)[sl] * .35)
    al = np.clip(d / 2 + .5, 0, 1)
    rim = np.clip(1 - (d - 3) / 7, 0, 1)[..., None]  # на разрыве видна светлая основа холста
    c = b[sl] * (1 - rim) + np.array([.84, .77, .61]) * (.85 + .3 * noise(4, 90 + i)[sl])[..., None] * rim
    shade = np.clip(d / 26, 0, 1)[..., None]; c = np.clip(c * (.86 + .14 * shade), 0, 1)
    q = np.dstack([c, al]); Image.fromarray((q * 255).astype("u1"), "RGBA").save(f"{out}/Portrait{i + 1}.png", optimize=True)
    whole[sl] = whole[sl] * (1 - al[..., None]) + c * al[..., None]
if len(sys.argv) > 3:
    v = Image.fromarray((whole * 255).astype("u1")).resize((790, 1024), Image.LANCZOS)
    s = Image.new("RGB", (1180, 1024), (18, 17, 18)); s.paste(v, (0, 0))
    s.paste(v.resize((197, 256), Image.LANCZOS), (840, 60))  # издали
    s.paste(v.resize((197, 256), Image.LANCZOS).point(lambda p: int(p * .3)), (840, 380))  # издали и в темноте
    s.save(sys.argv[3])
