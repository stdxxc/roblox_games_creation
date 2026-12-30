"""Реквизит: семейное фото (с Садовником и без), записки, таблички на грядках. python props.py  ->  props/*.png"""
from world import *
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "props"); FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fonts")
os.makedirs(OUT, exist_ok=True)
R = np.random.default_rng(4)


def cloud(w, h, n, amp):
    a = np.zeros((h, w), "f")
    for k in (n, n * 3, n * 9):
        q = R.normal(0, 1, (max(2, h * k // max(w, h)), max(2, w * k // max(w, h)))).astype("f")
        a += np.asarray(Image.fromarray(q).resize((w, h), Image.BICUBIC)) / (k / n) ** .7
    return a * amp


def photo():
    reset(); cam = setup(1000, 1250, 48, 40, (.09, .09, .09))
    sc = bpy.context.scene; sc.view_settings.view_transform = "AgX"; sc.view_settings.exposure = .9
    sc.render.image_settings.media_type = "IMAGE"; sc.render.image_settings.file_format = "PNG"
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 9.4
    cam.matrix_world = look((0, 4.7, -30), (0, 4.7, 0)); cam.data.clip_end = 100
    box("back", [((0, 5, 6), (30, 30, .2), (92, 86, 78)), ((0, -.1, 0), (30, .2, 30), (70, 64, 58))], "fabric")
    skin = (214, 190, 164)
    put(dude("father", (44, 42, 46), (36, 34, 38), skin, (50, 36, 26), k=1.5), Matrix.Translation((1.75, 0, 1.6)) @ Matrix.Rotation(PI * .04, 4, "Y"))
    put(dude("mother", (120, 98, 88), None, skin, (84, 56, 38), True, .84), Matrix.Translation((1.75, 0, -1.2)))
    put(dude("boy", (92, 96, 100), (60, 56, 54), skin, (74, 52, 34), k=.66), Matrix.Translation((-1.05, 0, -1.6)))
    put(dude("girl", (196, 184, 168), None, skin, (116, 82, 50), True, .7), Matrix.Translation((-2.75, 0, -1.4)))
    add_light("SPOT", (6, 12, -14), 9000, (1, 1, 1), 1.2, (0, 4, 0), 60, .6); add_light("POINT", (-9, 7, -10), 700, (1, 1, 1), 2)
    G = Gardener()
    for nm in ("with", "without"):
        if nm == "with":
            G.pose((-1.75, 0, 2.6), .05, "stance", 0, gaze=0, glow=.25, tweak=dict(Head=(6, 0, 4)))
        else:
            G.park()
        sc.render.filepath = f"{OUT}/raw.png"; sc.update_tag(); bpy.ops.render.render(write_still=True)
        a = np.asarray(Image.open(f"{OUT}/raw.png").convert("RGB"), "f") / 255
        l = a @ np.array([.35, .5, .15], "f")
        if nm == "with": st, gr = cloud(1000, 1250, 5, .035), R.normal(0, .035, (1250, 1000))
        yy, xx = np.mgrid[0:1250, 0:1000]; vig = 1 - .45 * (((xx / 1000 - .5) * 1.7) ** 2 + ((yy / 1250 - .5) * 1.7) ** 2)
        l = np.clip((l * 1.15 + .05 + st + gr) * vig, 0, 1)[..., None]
        s = np.array([.10, .065, .04]) * (1 - l) + np.array([.93, .82, .62]) * l
        im = Image.fromarray((s * 255).astype("u1"))
        # четыре обрывка с рваными краями
        cx, cy = 500, 625; edge = [cloud(1250, 2, 9, 9)[0], cloud(1250, 2, 9, 9)[0]] if nm == "with" else edge
        for k, (sx, sy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
            dx = xx - cx - edge[0][yy]; dy = yy - cy - edge[1][xx]
            d = np.minimum(dx if sx else -dx, dy if sy else -dy) - 2
            al = np.clip(d, 0, 1); rim = np.clip(1 - d / 9, 0, 1)[..., None] * .8
            q = np.asarray(im, "f") / 255 * (1 - rim) + np.array([.86, .8, .68]) * rim
            Image.fromarray((np.concatenate([q, al[..., None]], -1) * 255).astype("u1"), "RGBA").save(f"{OUT}/photo_{nm}_{k}.png")
    os.remove(f"{OUT}/raw.png")


def paper(name, lines, font, size, w=900, h=1200, ink=(38, 28, 30), align="l", tone=(205, 188, 146)):
    im = Image.new("RGB", (w, h), tone); d = ImageDraw.Draw(im); f = ImageFont.truetype(f"{FONTS}/{font}.ttf", size)
    y = 110
    for s in lines:
        x = 90 if align == "l" else (w - f.getlength(s)) / 2
        for c in s:
            d.text((x + R.uniform(-1.5, 1.5), y + R.uniform(-3, 3)), c, font=f, fill=ink); x += f.getlength(c)
        y += size * 1.22
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(.7)), "f") / 255
    yy, xx = np.mgrid[0:h, 0:w]; e = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy)) + cloud(w, h, 14, 7)
    a = a * (1 + cloud(w, h, 6, .06))[..., None] * (1 - .5 * np.exp(-np.maximum(e, 0) / 60))[..., None]
    for x in (w // 2,):  # сгиб
        a *= (1 - .18 * np.exp(-((xx - x) / 3) ** 2))[..., None]
    Image.fromarray((np.clip(np.concatenate([a, np.clip(e - 6, 0, 1)[..., None]], -1), 0, 1) * 255).astype("u1"), "RGBA").save(f"{OUT}/{name}.png")


def plank(name, text):
    im = Image.new("RGB", (900, 420), (128, 100, 70)); a = np.asarray(im, "f") / 255
    a = a * (1 + np.asarray(Image.fromarray(cloud(60, 420, 40, .16)).resize((900, 420), Image.BICUBIC)))[..., None]
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype("u1")); d = ImageDraw.Draw(im); size = 210
    f = ImageFont.truetype(f"{FONTS}/caveat.ttf", size)
    while f.getlength(text) > 780: size -= 8; f = ImageFont.truetype(f"{FONTS}/caveat.ttf", size)
    d.text((450, 205), text, font=f, fill=(30, 20, 16) if text != "ТЫ" else (120, 14, 10), anchor="mm")
    im.filter(ImageFilter.GaussianBlur(1)).save(f"{OUT}/{name}.png")


if __name__ == "__main__":
    photo()
    paper("back", ["Вся семья,", "15 октября.", "", "Он настоял,", "чтобы встать", "с нами,", "возле девочки."], "caveat", 122, tone=(190, 172, 136))
    paper("child", ["Когда он ходит", "ночью, я завожу", "шкатулку.", "Он встаёт рядом", "и слушает.", "Тогда он меня", "НЕ ТРОГАЕТ"], "bad-script", 100, ink=(50, 44, 92))
    paper("next", ["Следующему", "садовнику", "", "Замки не от гостей.", "Они от меня.", "", "Когда откроют все,", "мне можно будет уйти,", "а кто-то другой", "останется."], "caveat", 86, ink=(60, 18, 16))
    for i, s in enumerate(("ОТЕЦ", "МАТЬ", "МАЛЬЧИК", "ДЕВОЧКА", "КУХАРКА", "", "ТЫ")):
        plank(f"row{i + 1}", s)
