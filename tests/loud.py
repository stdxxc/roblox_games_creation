"""Слышно ли музыку сквозь дождь: громкость каждой темы в игре (запись × Pack из Config) против шума, на фоне которого она играет."""
import math, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

cfg = open("src/shared/Config.luau", encoding="utf-8").read()
where = {}
for name in ("SoundPack", "MusicPack"):
    for m in re.finditer(r"(\w+) = \{ \{ ([\d.]+), ([\d.]+) \}", open(f"src/shared/{name}.luau", encoding="utf-8").read()):
        where[m[1]] = (f"assets/sounds/{name}.ogg", float(m[2]), float(m[3]))
master = float(re.search(r"Music = \{\s*Volume = ([\d.]+)", cfg)[1])


def level(name):
    f, a, b = where[name]
    e = subprocess.run(["ffmpeg", "-hide_banner", "-ss", str(a), "-t", str(b - a), "-i", f, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", e)[-1]) + 20 * math.log10(float(re.search(r"\t%s = \{ Pack = ([\d.]+)" % name, cfg)[1]))


# тема: насколько она может быть тише (−) или громче дождя; в сторожке дождь глуше на 9 дБ (Weather)
NEED = {"Lodge": (-7, 0), "NightA": (-6, -1), "NightB": (-6, -1), "Hunt": (-6, 0), "Pursuit": (-1, 4), "Escape": (-4, 2), "Dawn": (-5, 2), "Lost": (-5, 2)}
with ThreadPoolExecutor(4) as p:
    got = dict(zip(["Rain", *NEED], p.map(level, ["Rain", *NEED])))
bad = 0
print("Громкость музыки: дождь", round(got["Rain"], 1))
for n, (lo, hi) in NEED.items():
    d = got[n] + 20 * math.log10(master) - got["Rain"]
    if not lo <= d <= hi:
        bad += 1; print(f"  ОШИБКА: {n} относительно дождя {d:+.1f} дБ, надо от {lo} до {hi}")
print("ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" if not bad else f"ОШИБОК: {bad}")
sys.exit(bad > 0)
