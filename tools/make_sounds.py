"""Синтез звуков игры (без чужих записей). python3 tools/make_sounds.py -> assets/sounds/*.ogg"""
import os
import numpy as np
import soundfile as sf

SR = 44100
rng = np.random.default_rng(7)
out = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
os.makedirs(out, exist_ok=True)

def T(sec): return np.arange(int(SR * sec)) / SR
def noise(n): return rng.standard_normal(n)
def band(x, lo, hi):
    """Полосовой фильтр через БПФ с мягкими краями (по кругу, поэтому годится для петель)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 6) / (1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))
def norm(x, peak=0.85): return x / (np.abs(x).max() + 1e-9) * peak
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / SR)
def tail(x, sec=1.6, wet=0.35):
    """Простая реверберация затухающим шумом."""
    n = int(SR * sec)
    ir = band(noise(n), 120, 3500) * np.exp(-np.arange(n) / SR * 4 / sec)
    L = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)
    return np.pad(x, (0, n)) + wet * norm(y, np.abs(x).max())
def loop(n, k):
    """Медленная огибающая, замкнутая в петлю."""
    t = np.arange(n) / n
    return sum(np.sin(2 * np.pi * (i * t + rng.random())) / i for i in range(1, k + 1))
def save(name, x, peak=0.85):
    x = norm(x, peak)
    path = os.path.join(out, name + ".ogg")
    with sf.SoundFile(path, "w", SR, 1, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(x), SR):  # длинные куски роняют кодировщик
            f.write(x[i:i + SR])
    print(f"{name}: {len(x) / SR:.1f} c")

# дождь: ровный шум и отдельные капли
n = SR * 14
x = band(noise(n), 500, 9000) * (1 + 0.12 * loop(n, 4)) + 0.7 * band(noise(n), 90, 500)
for _ in range(900):
    i = rng.integers(0, n - 700); f = rng.uniform(900, 3800)
    x[i:i + 700] += np.sin(2 * np.pi * f * np.arange(700) / SR) * np.exp(-np.arange(700) / 90) * rng.uniform(.3, 2.2)
save("Rain", x, .7)

# гул дома: низкие ноты в диссонансе и ветер в щелях
n = SR * 16; t = np.arange(n) / SR
q = lambda f: round(f * 16) / 16  # целое число периодов — петля без щелчка
x = sum(a * np.sin(2 * np.pi * q(f) * t + p) for f, a, p in [(41, 1, 0), (43.6, .8, 1), (61.5, .5, 2), (87, .3, 3), (92.4, .25, 4)])
x = x * (1 + .3 * loop(n, 3)) + .9 * norm(band(noise(n), 180, 420) * (1.4 + loop(n, 5)))
save("Drone", x, .7)

# погоня: частый глухой пульс и визжащий кластер
bpm = 150; beats = 24; n = int(SR * 60 / bpm * beats); t = np.arange(n) / SR; x = np.zeros(n)
for b in range(beats):
    i = int(b * SR * 60 / bpm); m = min(int(SR * .38), n - i); tt = np.arange(m) / SR
    x[i:i + m] += sweep(48 + 70 * np.exp(-tt * 30)) * np.exp(-tt * 9) * (1.5 if b % 4 == 0 else 1)
    if b % 2: x[i:i + m] += .25 * norm(band(noise(m), 1500, 6000)) * np.exp(-tt * 40)
D = n / SR
for f in (466, 494, 523, 698, 740):
    f = round(f * D) / D
    x += .1 * np.sin(2 * np.pi * f * t + 3 * np.sin(2 * np.pi * round(5.5 * D) / D * t)) * (1 + .5 * loop(n, 3))
save("Chase", np.tanh(x))

# гром
t = T(7); n = len(t)
env = np.exp(-t * .75) * (1 - np.exp(-t * 60)) * (1 + .7 * np.interp(t, np.linspace(0, 7, 40), rng.uniform(-1, 1, 40)))
x = norm(band(noise(n), 22, 170)) * env + .5 * norm(band(noise(n), 200, 2500)) * np.exp(-t * 5)
save("Thunder", np.tanh(2.2 * x))

# скрип дерева: прерывистое трение, возбуждающее резонансы
def creak(sec, f0, f1, res):
    t = T(sec); n = len(t)
    f = np.linspace(f0, f1, n) * (1 + .12 * np.interp(t, np.linspace(0, sec, 18), rng.uniform(-1, 1, 18)))
    ph = np.cumsum(f) / SR
    pulses = np.diff(np.floor(ph), prepend=0) * rng.uniform(.6, 1, n)
    y = np.zeros(n)
    for r, a, d in res:
        m = int(SR * .05); k = np.arange(m) / SR
        y += a * np.convolve(pulses, np.sin(2 * np.pi * r * k) * np.exp(-k * d))[:n]
    return y * np.sin(np.pi * t / sec) ** .6
wood = [(420, 1, 90), (910, .7, 120), (1650, .4, 160), (2700, .2, 220)]
save("Creak", tail(creak(1.5, 38, 85, wood), 1.2, .3))
t = T(.25); thud = norm(band(noise(len(t)), 50, 260) * np.exp(-t * 22))
save("Door", tail(np.concatenate([creak(1.15, 95, 40, wood) / 2, thud * 1.4]), 1.3, .3))

# тяжёлый шаг
t = T(.45)
x = sweep(45 + 60 * np.exp(-t * 35)) * np.exp(-t * 14) + .35 * norm(band(noise(len(t)), 300, 1800)) * np.exp(-t * 28)
save("Step", tail(x, .7, .2))

# хриплое дыхание через мешковину
n = int(SR * 6.4); t = np.arange(n) / SR; x = np.zeros(n)
for a, d, lo, hi, g in [(0, 1.2, 350, 1300, .8), (1.5, 1.5, 180, 800, 1), (3.2, 1.2, 380, 1400, .8), (4.7, 1.6, 170, 760, 1)]:
    i = int(a * SR); m = int(d * SR); e = np.sin(np.pi * np.arange(m) / m) ** 1.5
    rasp = 1 + .7 * np.sign(np.sin(2 * np.pi * 33 * np.arange(m) / SR + 2 * rng.random()))
    x[i:i + m] += norm(band(noise(m), lo, hi)) * e * rasp * g
save("Breath", x, .7)

# сердце: два удара
t = T(.6); x = np.zeros(len(t))
for a, g in [(0, 1), (.2, .7)]:
    i = int(a * SR); tt = t[:len(t) - i]
    x[i:] += g * sweep(42 + 38 * np.exp(-tt * 40)) * np.exp(-tt * 18) * (1 - np.exp(-tt * 400))
save("Heart", x)

# скример и окрик
t = T(1.5); n = len(t)
f = 620 + 260 * np.exp(-t * 6) + 60 * np.sin(2 * np.pi * 31 * t)
x = sum(sweep(f * k) * g for k, g in [(1, 1), (1.06, .9), (1.49, .7), (2.13, .6), (.5, .8)])
x = np.tanh(3 * x + 2.5 * norm(band(noise(n), 900, 7000))) * np.exp(-t * 1.5) * (1 - np.exp(-t * 300))
save("Scream", tail(x, 1.2, .3), .95)
t = T(1.3); f = 105 - 35 * t / 1.3 + 9 * np.sin(2 * np.pi * 23 * t)
x = np.tanh(3 * sum(sweep(f * k) / k for k in range(1, 9)) + .8 * norm(band(noise(len(t)), 200, 1500))) * np.sin(np.pi * np.minimum(1, t / 1.3) ** .5)
save("Alert", tail(band(x, 60, 1800), 2, .5))

# ключ, замок, шорох
t = T(1.4)
x = sum(g * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, g, d in [(2093, 1, 7), (3322, .6, 9), (4978, .35, 14), (1046, .3, 5)])
i = int(.11 * SR); y = x.copy(); y[i:] += .7 * np.interp(np.arange(len(x) - i) * 1.19, np.arange(len(x)), x, right=0)
save("Key", tail(y, 1.4, .25), .6)
x = np.zeros(int(SR * .9))
for a, g in [(0, .6), (.16, .8), (.42, 1)]:
    i = int(a * SR); m = min(int(.3 * SR), len(x) - i); k = np.arange(m) / SR
    x[i:i + m] += g * (norm(band(noise(m), 700, 5000)) * np.exp(-k * 70) + .5 * np.sin(2 * np.pi * 1380 * k) * np.exp(-k * 35) + .6 * np.sin(2 * np.pi * 160 * k) * np.exp(-k * 30))
save("Unlock", tail(x, .8, .2))
t = T(.9); e = np.clip(np.interp(t, np.linspace(0, .9, 30), rng.uniform(-.4, 1, 30)), 0, 1) * np.sin(np.pi * t / .9)
save("Rustle", band(noise(len(t)), 1200, 8000) * e, .6)
