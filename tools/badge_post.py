"""Фон, ободок и цвет для картинок значков: python tools/badge_post.py папка_с_рендером папка_готовых [лист.png]"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

src, dst = sys.argv[1:3]
N = 512
# цвет фона по смыслу: побег — рассвет и луна, чтение — свеча, дела — сад, отпор — тревога
TONE = dict(Out1="d9803c", Out3="5f86b4", Out4="7fa0c8", Out5="b23a22", Clean="5f86b4", Fast="b0803c", Party="b0702c", Reader="9a6a30", Secret="8a4a30", Archive="9a6a30",
            Flowers="5c8068", Portrait="6a5a80", Errands="5c8a58", Bell="4f7a90", Bottle="4c7a58", Flash="e8e4d8", Burrows="7a5c3c", Loom="3c4a5c")
MOON = {"Out1", "Out4", "Out5"}
yy, xx = np.mgrid[0:N * 2, 0:N * 2] / (N * 2) * 2 - 1
R = np.hypot(xx, yy)
noise = np.asarray(Image.fromarray((np.random.default_rng(3).random((24, 24)) * 255).astype("uint8")).resize((N * 2, N * 2), 3), float) / 255 - .5
noise = np.asarray(Image.fromarray(((noise + .5) * 255).clip(0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(30)), float) / 255 - .5
os.makedirs(dst, exist_ok=True)
done = []
for name, tone in TONE.items():
    f = f"{src}/{name}.png"
    if not os.path.exists(f):
        continue
    c = np.array([int(tone[i:i + 2], 16) for i in (0, 2, 4)], float)
    glow = np.clip(1 - np.hypot(xx, yy + .12) / 1.05, 0, 1) ** 1.35 * (1 + noise * .5)
    bg = np.array([13, 14, 18.0]) + glow[..., None] * c * (.95 if name == "Flash" else .9)
    if name in MOON:
        d = np.clip((.62 - np.hypot(xx, yy + .1)) * 60, 0, 1)[..., None] * (.82 + noise[..., None] * .35)
        if name == "Out1":  # рассвет: внизу краснее
            d = d * (1 - .45 * np.clip(yy + .5, 0, 1))[..., None]
        bg = bg * (1 - d) + d * np.array(dict(Out1=(250, 176, 84), Out4=(225, 226, 214), Out5=(206, 72, 38))[name], float)
    im = Image.fromarray(np.clip(bg, 0, 255).astype("uint8")).convert("RGBA")
    top = Image.open(f).convert("RGBA").resize(im.size, 3)
    sh = Image.new("RGBA", im.size, (0, 0, 0, 255)); sh.putalpha(top.getchannel("A").filter(ImageFilter.GaussianBlur(22)).point(lambda v: int(v * .6)))
    im.alpha_composite(sh, (0, 14)); im.alpha_composite(top)
    a = np.asarray(im.convert("RGB"), float)
    if name == "Flash":  # сама вспышка: белый шар с лучами снизу слева
        dx, dy = xx + .62, yy - .5
        d, w = np.hypot(dx, dy), np.arctan2(dy, dx)
        rays = np.abs(np.cos(w * 4 + .3)) ** 40 * np.exp(-d * 2.6) + np.abs(np.cos(w * 4 + 1.1)) ** 60 * np.exp(-d * 4.5)
        a = 255 - (255 - a) * (1 - np.clip(np.exp(-(d / .2) ** 2) + .45 * np.exp(-d * 2.4) + rays * .9, 0, 1))[..., None]
    a *= (1 - .55 * np.clip((R - .62) / .4, 0, 1) ** 1.6)[..., None]  # к краю темнее
    t = np.clip(1 - np.abs(R - .955) / .028, 0, 1)  # железный ободок
    rim = (118 + 38 * (-xx - yy) + noise * 60)[..., None] * np.array([1, .93, .82])
    k = np.clip(t * 3, 0, 1)[..., None]
    a = a * (1 - k) + rim * (.45 + .55 * t[..., None]) * k
    a *= np.where(R > .985, .12, 1)[..., None]
    im = Image.fromarray(np.clip(a, 0, 255).astype("uint8")).resize((N, N), Image.LANCZOS)
    im.save(f"{dst}/{name}.png", optimize=True)
    done.append(im)
if len(sys.argv) > 3 and done:
    w = 6; s = 300; h = (len(done) + w - 1) // w
    sheet = Image.new("RGB", (w * s, h * s), (30, 32, 36))
    mask = Image.new("L", (s * 4, s * 4)); ImageDraw.Draw(mask).ellipse((24, 24, s * 4 - 24, s * 4 - 24), fill=255); mask = mask.resize((s, s))
    for i, im in enumerate(done):
        sheet.paste(im.resize((s, s), Image.LANCZOS), (i % w * s, i // w * s), mask)
        sheet.paste(im.resize((50, 50), Image.LANCZOS), (i % w * s, i // w * s))
    sheet.save(sys.argv[3])
print("готово", len(done))
