"""Звуки игры: CC0-записи из assets/sounds/src (см. CREDITS.md) плюс синтез. python3 tools/make_sounds.py
Всё складывается в один файл assets/sounds/SoundPack.ogg, разметка — в src/shared/SoundPack.luau."""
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
synth = {}
def save(name, x, peak=0.85):
    synth[name] = norm(x, peak)

# дождь: ровный шум и отдельные капли
n = SR * 14
x = band(noise(n), 500, 9000) * (1 + 0.12 * loop(n, 4)) + 0.7 * band(noise(n), 90, 500)
for _ in range(900):
    i = rng.integers(0, n - 700); f = rng.uniform(900, 3800)
    x[i:i + 700] += np.sin(2 * np.pi * f * np.arange(700) / SR) * np.exp(-np.arange(700) / 90) * rng.uniform(.3, 2.2)
save("Rain", x, .8)
# тот же дождь изнутри дома: дробь по крыше и стёклам
n = SR * 12; x = .5 * band(noise(n), 120, 900) * (1 + .15 * loop(n, 4))
for _ in range(1500):
    i = rng.integers(0, n - 1800); f = rng.uniform(260, 1100); k = np.arange(1800)
    x[i:i + 1800] += np.sin(2 * np.pi * f * k / SR) * np.exp(-k / rng.uniform(90, 330)) * rng.uniform(.3, 2.4)
save("RoofRain", x, .75)
# ветер с воем в щелях
n = SR * 15; g = np.clip(.55 + .3 * loop(n, 5), .08, 2)
x = norm(band(noise(n), 90, 650)) * g + .55 * norm(band(noise(n), 560, 640)) * g ** 2 + .35 * norm(band(noise(n), 820, 900)) * np.roll(g, SR * 2) ** 3
save("Wind", x, .75)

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

# молния рядом: сухой рвущийся треск, удар и долгий раскат
def rumble(sec, decay, lo=28, hi=220):
    t = T(sec); n = len(t)
    env = np.exp(-t * decay) * (1 + .8 * np.interp(t, np.linspace(0, sec, int(sec * 6)), rng.uniform(-1, 1, int(sec * 6))))
    return norm(band(noise(n), lo, hi)) * env * (1 - np.exp(-t * 25)) * np.clip((sec - t) / 1.5, 0, 1)
x = 0.9 * rumble(7.5, .5); n = len(x)
crack = band(noise(n), 700, 11000)
at = 0.0
while at < .55:  # череда разрядов, которые становятся реже и тише
    i = int(at * SR); m = int(SR * .16); k = np.arange(m) / SR
    x[i:i + m] += 3.2 * np.exp(-at * 4.5) * crack[i:i + m] / 3 * np.exp(-k * rng.uniform(30, 90))
    at += rng.uniform(.008, .03 + at * .12)
t = T(1.2); i = int(.05 * SR)
x[i:i + len(t)] += 1.8 * sweep(38 + 90 * np.exp(-t * 14)) * np.exp(-t * 4.5) + 1.2 * norm(band(noise(len(t)), 90, 900)) * np.exp(-t * 6)
save("Thunder", np.tanh(1.7 * x), .97)
# далёкий гром: только раскат, накатывает волнами
t = T(7.5)
save("ThunderFar", np.tanh(1.8 * rumble(7.5, .28, 30, 320) * (1 - np.exp(-t * 2.2))), .8)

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

# шаг Садовника: тяжёлый сапог, подкованный каблук и волочащийся звон ножниц
t = T(.75); n = len(t)
x = 1.6 * sweep(40 + 75 * np.exp(-t * 28)) * np.exp(-t * 9) + .6 * norm(band(noise(n), 200, 1500)) * np.exp(-t * 26)
i = int(.09 * SR); k = t[:n - i]
x[i:] += .5 * norm(band(noise(n - i), 900, 3800)) * np.exp(-k * 38)
i = int(.2 * SR); k = t[:n - i]
x[i:] += sum(.13 * np.sin(2 * np.pi * f * k) for f in (2310, 3170, 4420)) * np.exp(-k * 13)
save("Step", tail(np.tanh(1.5 * x), 1, .3), .95)

# шаги игрока: своя запись для каждого способа ходьбы и покрытия
def foot(sec, body, body_d, lo, hi, d, scuff, attack):
    t = T(sec); n = len(t)
    x = body * sweep(75 + 60 * np.exp(-t * 40)) * np.exp(-t * body_d) + norm(band(noise(n), lo, hi)) * np.exp(-t * d) * (1 - np.exp(-t * attack))
    return x + scuff * norm(band(noise(n), lo * 1.5, hi * 1.3)) * np.sin(np.pi * np.minimum(1, t / sec)) ** 2
save("WoodSneak", foot(.34, .12, 26, 180, 900, 22, .22, 70), .5)
save("WoodWalk", foot(.26, .7, 26, 160, 1500, 42, .03, 900), .7)
x = foot(.3, 1.3, 20, 150, 2600, 34, .02, 2000); i = int(.055 * SR)
x[i:] += .55 * foot(.3, .3, 30, 300, 3000, 60, 0, 2000)[:len(x) - i]
save("WoodRun", x, .85)
save("GrassSneak", foot(.4, .03, 26, 1300, 6000, 14, .5, 40), .45)
def squelch(x, g):  # чавканье мокрой земли
    t = np.arange(len(x)) / SR
    return x + g * sweep(260 + 500 * np.minimum(t / .16, 1)) * np.exp(-((t - .09) / .035) ** 2) * (1 + .6 * np.sin(2 * np.pi * 70 * t))
save("GrassWalk", squelch(foot(.32, .3, 28, 700, 5200, 20, .15, 200), .25), .65)
save("GrassRun", squelch(foot(.3, .8, 22, 500, 6500, 24, .12, 700), .55), .85)

# редкие звуки окружения
t = T(2.6)
x = sum(np.where((t > a) & (t < a + d), np.sin(np.pi * np.clip((t - a) / d, 0, 1)) ** .7, 0) * sweep(np.full(len(t), 345.) + 14 * np.sin(2 * np.pi * 5 * t)) for a, d in [(0, .4), (.75, .22), (1.05, .8)])
save("Owl", tail(x + .15 * x ** 2, 2.2, .5), .6)
x = np.zeros(int(SR * 1.5))
for a, g in [(0, 1), (.42, .8), (.86, 1.1)]:
    i = int(a * SR); k = T(.3); x[i:i + len(k)] += g * (np.sin(2 * np.pi * 145 * k) * np.exp(-k * 26) + .5 * norm(band(noise(len(k)), 200, 1300)) * np.exp(-k * 55))
save("Knock", tail(x, 1.3, .35), .8)
x = np.zeros(int(SR * 2.4))
for a in (0, .7, 1.55):
    i = int(a * SR); k = T(.14); x[i:i + len(k)] += sweep(900 + 1500 * k / .14) * np.exp(-k * 38)
save("Drip", tail(x, 1.6, .45), .55)
save("Groan", tail(band(creak(3.2, 16, 30, [(130, 1, 28), (260, .7, 40), (415, .4, 60)]), 60, 900), 2, .5), .85)
t = T(3.4); x = norm(band(noise(len(t)), 260, 900)) * np.sin(np.pi * t / 3.4) ** 2 * (1 + .5 * np.sin(2 * np.pi * 3.1 * t))
save("Gust", x, .8)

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

# ---------------------------------------------------------------- настоящие записи
def rec(name, rate=1.0):
    """Запись в 44.1 кГц; rate < 1 — ниже и медленнее."""
    x, r = sf.read(os.path.join(out, "src", name + ".ogg"))
    n = int(len(x) * SR / r / rate)
    return np.interp(np.arange(n) * r * rate / SR, np.arange(len(x)), x)
def fades(x, a=.003, z=.05):
    a, z = max(1, int(a * SR)), max(1, int(min(z * SR, len(x) / 2)))
    x = x.copy(); x[:a] *= np.linspace(0, 1, a); x[-z:] *= np.linspace(1, 0, z)
    return x
def seamless(x, sec=2.0):
    """Петля: конец плавно перетекает в начало."""
    m = int(sec * SR); k = np.linspace(0, np.pi / 2, m); y = x[:-m].copy()
    y[:m] = x[:m] * np.sin(k) + x[-m:] * np.cos(k)
    return y
def lift(x, rms, limit=.95):
    """Выравнивание громкости с мягким ограничением пиков."""
    x = x * rms / (np.sqrt(np.mean(x ** 2)) + 1e-9)
    return np.tanh(x / limit) * limit
def trim(x, th=.03):
    i = np.flatnonzero(np.abs(x) > th * np.abs(x).max())
    return x[max(0, i[0] - 60):i[-1] + 1]
def step(name, peak, rate=1.0, lo=60, hi=12000, soft=.001):
    return norm(fades(band(trim(rec(name, rate)), lo, hi), soft, .06), peak)
def mix(*xs):
    y = np.zeros(max(map(len, xs)))
    for x in xs: y[:len(x)] += x
    return y

def shelf(x, f0, db):
    """убавить всё, что ниже f0"""
    f = np.fft.rfftfreq(len(x), 1 / SR); g = 10 ** (db / 20)
    return np.fft.irfft(np.fft.rfft(x) * (g + (1 - g) * f ** 4 / (f ** 4 + f0 ** 4)), len(x))
def roll(x, seed, rise):
    """Дальний гром без глухих толчков: выравнивает удары, убирает гул и размазывает остаток эхом в ровный раскат."""
    n = len(x); r = np.random.default_rng(seed)
    def env(y, sec):
        k = np.hanning(int(sec * SR)); m = 2 ** int(np.ceil(np.log2(len(y) + len(k))))
        return np.sqrt(np.maximum(np.fft.irfft(np.fft.rfft(y * y, m) * np.fft.rfft(k / k.sum(), m), m)[len(k) // 2:][:len(y)], 1e-9))
    x = norm(shelf(x, 150, -14)); t = T(2.6)
    x = norm(x * np.minimum(env(x, 1.6) / (env(x, .09) + .02), 3))
    echo = band(r.standard_normal(len(t)), 60, 1500) * np.exp(-t * 2.2) * (1 - np.exp(-t * 14)); m = 2 ** int(np.ceil(np.log2(n + len(t))))
    y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(echo, m), m)[:n]
    y = .25 * x + norm(y); y *= np.minimum(1.5, .5 / (env(y, .5) / env(y, .5).max() + .15))
    k = np.arange(n) / SR
    return y * (1 - np.exp(-k / rise)) * np.clip((n / SR - k) / (n / SR * .6), 0, 1) ** 1.3

def palm(src, rate, f0, seed):
    """Ладонь по оконному стеклу: глухой прогиб листа, звон записи, опущенный до размера окна, дребезг в раме."""
    r = np.random.default_rng(seed); t = T(.55); x = np.zeros(len(t))
    for m in range(1, 9):  # собственные частоты листа; мягкая ладонь почти не будит верхние и сразу их глушит
        for k in range(1, 9):
            f = f0 * (m * m + 1.7 * k * k) / 2.7
            if f < 5200:
                x += r.uniform(.5, 1) / (1 + (f / 420) ** 1.25) * np.sin(2 * np.pi * f * t + r.uniform(0, 6)) * np.exp(-t * (17 + f / 48))
    x = norm(x) * (1 - np.exp(-t * 900))
    slap = norm(band(r.standard_normal(len(t)), 500, 3800) * np.exp(-t * 95))  # шлепок кожи
    ring = norm(band(trim(rec(src, rate)), 350, 5200)); n = min(len(ring), len(t))
    x += .3 * slap; x[:n] += .75 * ring[:n] * np.exp(-t[:n] * 9)
    for at, g in ((.026, .2), (.047, .13), (.074, .07)):  # лист стучит о раму
        i = int((at + r.uniform(-.004, .004)) * SR); q = t[:len(t) - i]
        x[i:] += g * norm(band(r.standard_normal(len(q)), 900, 3200) * np.exp(-q * 170))
    return norm(fades(tail(np.tanh(1.2 * x), .5, .1), .0005, .3), .8)

crack = synth["Thunder"][:int(SR * .9)]  # сухой треск разряда поверх настоящего грома
near = fades(rec("thunder_near"), .002, 3)
pack = {
    "Rain": [lift(seamless(rec("rain")), .2)],
    "RoofRain": [lift(seamless(band(rec("rain_window"), 90, 2600)) , .13) + .22 * np.resize(synth["RoofRain"], int(len(rec("rain_window")) - 2 * SR))],
    "Wind": [lift(seamless(band(rec("storm_wind"), 60, 3000), 3), .16)],
    "Drone": [lift(seamless(rec("eerie"), 3), .13)],
    "Chase": [synth["Chase"]],
    "Thunder": [np.clip(np.tanh(1.5 * mix(shelf(near, 130, -9), .75 * fades(crack, .001, .5))), -.97, .97)],
    "ThunderFar": [norm(fades(roll(rec("thunder_far", .9), 7, .35), .01, .8), .9), norm(fades(roll(band(rec("thunder_near", .8), 25, 900), 8, .7), .5, 3), .9)],
    "Creak": [norm(fades(rec(f"floor_creak{i}")), .8) for i in (1, 2, 3)],
    "Groan": [norm(tail(fades(rec("tree_creak", .7)), 1.6, .3), .8), norm(tail(fades(rec("floor_creak3", .6)), 1.6, .35), .8)],
    "Door": [norm(fades(rec("door_open")), .8), norm(fades(rec("door_close")), .8)],
    "Knock": [norm(tail(mix(rec("hit1", .8), np.pad(rec("hit1", .78) * .8, (int(.43 * SR), 0)), np.pad(rec("hit1", .8), (int(.88 * SR), 0))), 1.2, .3), .8)],
    "Drip": [synth["Drip"]], "Owl": [synth["Owl"]],
    "Gust": [norm(fades(rec("gust"), .3, .8), .85)],
    # шаг Садовника: подкованный сапог, замедленный до тяжёлого удара, и звон ножниц
    "Step": [norm(tail(mix(1.1 * norm(rec(b, .62)), .8 * synth["Step"][:int(.8 * SR)]), .9, .25), .97) for b in ("boot1", "boot2")],
    "WoodSneak": [step(f"wood_step{i}", .5, .92, 80, 1400, .02) for i in (1, 2, 3)],
    "WoodWalk": [step(f"wood_step{i}", .8) for i in (1, 2, 3, 4)],
    "WoodRun": [np.tanh(1.6 * step(f"wood_hard{i}", .9, .94)) for i in (1, 2, 3)],
    "GrassSneak": [step(f"leaves{i}", .5, .95, 200, 4500, .03) for i in (1, 2)],
    "GrassWalk": [step(f"wet_step{i}", .8) for i in (1, 2, 3)],
    "GrassRun": [np.tanh(1.5 * mix(step("mud", .8, .95), step(f"wet_step{i}", .7, 1.05))) for i in (1, 2, 3)],
    "Breath": [lift(seamless(rec("breath", .85), .6), .16)],
    "Heart": [norm(fades(rec("heart")), .9)],
    "Scream": [np.tanh(1.8 * fades(mix(rec("scream"), .5 * synth["Scream"]), .001, 1))],
    "Alert": [norm(tail(fades(rec("roar", .6)), 2, .5), .9)],
    "Key": [norm(mix(trim(rec("keys")), .35 * synth["Key"]), .7)],
    "Unlock": [norm(np.concatenate([rec("lock_open"), rec("lock")]), .85)],
    "Rustle": [norm(fades(rec("cloth")), .6), norm(fades(rec("leaves2", .8)), .6)],
    # новое — только в конец: места остальных звуков в файле не сдвигаются
    "Glass": [palm("glass1", .42, 92, 1), palm("glass2", .4, 104, 2), palm("glass3", .3, 84, 3)],
}

# ---------------------------------------------------------------- сборка одного файла
gap = np.zeros(int(SR * .4)); parts = [gap]; pos = len(gap)
lua = ["-- Сгенерировано tools/make_sounds.py: где внутри SoundPack.ogg лежат варианты каждого звука (секунды)", "return {"]
for name, variants in pack.items():
    spans = []
    for x in variants:
        assert np.isfinite(x).all() and np.abs(x).max() <= 1.0, name
        spans.append(f"{{ {pos / SR:.3f}, {(pos + len(x)) / SR:.3f} }}")
        parts += [x, gap]; pos += len(x) + len(gap)
    print(f"{name:11} {len(variants)} x {len(variants[0]) / SR:5.2f} c  rms {np.sqrt(np.mean(variants[0] ** 2)):.3f}")
    lua.append(f"\t{name} = {{ {', '.join(spans)} }},")
x = np.concatenate(parts)
with sf.SoundFile(os.path.join(out, "SoundPack.ogg"), "w", SR, 1, format="OGG", subtype="VORBIS") as f:
    for i in range(0, len(x), SR):  # длинные куски роняют кодировщик
        f.write(x[i:i + SR])
with open(os.path.join(os.path.dirname(__file__), "..", "src", "shared", "SoundPack.luau"), "w") as f:
    f.write("\n".join(lua) + "\n}\n")
print(f"SoundPack: {len(x) / SR:.0f} c")
