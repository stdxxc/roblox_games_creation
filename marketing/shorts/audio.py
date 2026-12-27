"""Звук роликов: только записи из assets/sounds/SoundPack.ogg и простой синтез ударов."""
import math, os, re, subprocess, sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import resample, butter, sosfilt

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SOUNDS = os.environ.get("SOUNDS")  # папка с SoundPack.ogg и SoundPack.luau, если рядом нет репозитория
OGG, LUAU = (f"{SOUNDS}/SoundPack.ogg", f"{SOUNDS}/SoundPack.luau") if SOUNDS else (f"{ROOT}/assets/sounds/SoundPack.ogg", f"{ROOT}/src/shared/SoundPack.luau")
try:
    import imageio_ffmpeg
    FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
except ImportError:
    FFMPEG = "ffmpeg"
IDX = {n: [(float(a), float(b)) for a, b in re.findall(r"\{ ([\d.]+), ([\d.]+) \}", body)]
       for n, body in re.findall(r"^\t(\w+) = \{ (.*) \},$", open(LUAU, encoding="utf8").read(), re.M)}
C = [0, 2.6, 4.8, 7.2, 9.2, 11.4, 13.45]


def pack():
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", OGG, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "f4").reshape(-1, 2)


class Mix:
    def __init__(self, dur):
        self.P, self.n = pack(), int(dur * SR)
        self.x = np.zeros((self.n, 2)); self.rng = np.random.default_rng(5); self.k = 0

    def clip(self, name, v=None, speed=1.):
        L = IDX[name]; self.k += 1
        a, b = L[(self.k if v is None else v) % len(L)]
        s = self.P[int(a * SR):int(b * SR)]
        return s if speed == 1 else resample(s, int(len(s) / speed))

    def put(self, s, t, g=1., pan=0.):
        i = int(t * SR)
        if i >= self.n: return
        s = s[:self.n - i] * g * np.array([min(1, 1 - pan), min(1, 1 + pan)])
        self.x[i:i + len(s)] += s

    def ev(self, name, t, g=1., pan=0., speed=1., v=None, cut=None, fade=.05):
        s = self.clip(name, v, speed).copy()
        if cut: s = s[:int(cut * SR)]
        f = min(len(s), int(fade * SR)); s[-f:] *= np.linspace(1, 0, f)[:, None]
        self.put(s, t, g, pan)

    def bed(self, name, a, b, g0, g1=None, fade=.15):
        s = self.clip(name, 0); n = int((b - a) * SR); s = np.tile(s, (n // len(s) + 1, 1))[:n]
        env = np.linspace(g0, g0 if g1 is None else g1, n); f = min(n // 2, int(fade * SR))
        env[:f] *= np.linspace(0, 1, f); env[-f:] *= np.linspace(1, 0, f)
        self.put(s * env[:, None], a)

    def boom(self, t, g=.8, f0=95, f1=34, d=.9):
        u = np.arange(int(d * SR)) / SR; f = f1 + (f0 - f1) * np.exp(-u * 16)
        s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-u * 4.5); self.put(np.stack([s, s], 1), t, g)

    def riser(self, a, b, g=.3):
        n = int((b - a) * SR); u = np.linspace(0, 1, n)
        nz = self.rng.normal(size=n); nz = sosfilt(butter(2, [300, 2600], "band", fs=SR, output="sos"), nz)
        tone = np.sin(2 * np.pi * np.cumsum(70 + 260 * u ** 2) / SR) * .5
        s = (nz + tone) * u ** 2.5; self.put(np.stack([s, s], 1), a, g)

    def scare(self, t, dur=1.1):
        self.x[int((t - .03) * SR):int(t * SR)] *= .05
        self.ev("Scream", t, 1.5, cut=dur, fade=.1); self.ev("Alert", t, .9, cut=dur, fade=.1); self.boom(t, 1.2, 140, 30, 1.2)
        r = np.arange(int(.5 * SR)) / SR  # резкий диссонанс
        s = sum(np.sign(np.sin(2 * np.pi * f * r)) for f in (622, 659, 933)) * np.exp(-r * 5) * .11; self.put(np.stack([s, s], 1), t)

    def heart(self, a, b, p0, p1, g=.8):
        t = a
        while t < b:
            self.ev("Heart", t, g); t += p0 + (p1 - p0) * (t - a) / (b - a)


def nights(m):
    m.bed("Rain", 0, 16.2, .38); m.bed("Drone", 0, 13.4, .25, .8); m.bed("Wind", 0, 16.2, .2)
    for t in np.arange(.15, 2.5, .314): m.ev("Unlock", t, .3, .35, 2.1, cut=.16)  # ножницы
    for t in (.4, 1.3, 2.1): m.ev("Rustle", t, .5, .3)
    m.ev("Owl", 2.7, .5, -.4)
    for t in np.arange(2.7, 4.8, .8): m.ev("Step", t, .8)
    m.ev("Creak", 5.5, 1.1, 0, .9, v=2, cut=1.6); m.boom(6.45, .9); m.ev("Knock", 6.42, .4, cut=.3)
    for t in np.arange(7.4, 9.2, .5): m.ev("Step", t, 1.1 + (t - 7.4) * .3)
    m.bed("Chase", 7.2, 9.2, .35, .6); m.ev("Rustle", 9.8, .8, .8); m.ev("Rustle", 10.0, .9, .6)
    for t in (10.0, 10.25, 10.5): m.ev("Step", t, 1.4, .4)
    m.ev("Alert", 10.45, .7, .3, cut=.9); m.boom(10.45, .9)
    m.heart(11.45, 12.3, .28, .28, .9); m.boom(12.0, .7, 60, 30); m.ev("Alert", 12.32, .9, cut=1.0); m.bed("Chase", 12.3, 13.45, .7, 1.1, .05)
    for t in np.arange(12.36, 13.44, .17): m.ev("Step", t, .7 + (t - 12.36) * .9)
    m.riser(12.3, 13.42, .22); m.scare(13.45, .85)
    for k, t in enumerate(C[1:6]): m.boom(t, .8 + .06 * k); m.ev("Thunder", t, .3 + .1 * k, cut=1.6, fade=1)


def closet(m):
    m.bed("RoofRain", 0, 15.9, .4); m.bed("Drone", 0, 13.1, .3, .6)
    m.ev("Door", 0, .9, v=1, cut=.7); m.heart(.5, 4.4, .8, .62, .8); m.ev("Breath", .3, .35, cut=2.2, fade=.4)
    m.ev("ThunderFar", 1.6, .5, -.4, cut=3, fade=1); m.ev("Creak", 3.0, .7, .7, v=0); m.ev("Gust", 3.4, .5, cut=1.2, fade=.5); m.boom(4.15, .7)
    m.ev("Door", 4.35, .8, .7, v=0, cut=.9)
    for t, g, p in ((4.75, .9, .7), (5.25, 1.2, .5), (5.8, 1.5, .25), (6.3, 1.5, 0), (8.1, 1.4, -.25), (8.55, 1.1, -.5), (9.0, .8, -.7), (9.5, .5, -.8), (10.0, .3, -.8)): m.ev("Step", t, g, p)
    m.bed("Breath", 6.3, 8.2, 1.1, 1.1, .3); m.ev("Creak", 6.6, .8, 0, .85, v=2, cut=1.4); m.heart(4.4, 9, .55, .5, 1.0)
    m.heart(9.2, 11.4, .8, 1.0, .5); m.ev("Drip", 9.8, .4, cut=1.6, fade=.4)
    m.boom(11.52, 1.2, 120, 30); m.ev("Alert", 11.52, .8, cut=1.3, fade=.5); m.bed("Breath", 11.7, 13.15, 1.3, 1.5)
    for t in (12.75, 12.9, 13.05): m.ev("Knock", t, .9, cut=.13)
    m.riser(12.2, 13.17, .25); m.ev("Door", 13.2, 1.2, speed=1.5); m.scare(13.2, .8)


def chase(m):
    m.bed("Rain", 0, 13.5, .4); m.bed("Drone", 0, 10.2, .25, .7); m.bed("Wind", 0, 13.5, .2)
    for t in np.arange(.2, 2.3, .62): m.ev("GrassWalk", t, .7)
    m.boom(.6, .7); m.ev("Key", 2.3, 1.0, cut=1.2, fade=.3); m.ev("Rustle", 2.55, 1.1); m.ev("Step", 2.62, 1.2)
    m.ev("Creak", 3.2, .7, v=0, cut=.6); m.boom(3.02, 1.0); m.ev("Alert", 3.45, 1.0, cut=2.2, fade=.8)
    for t in np.arange(3.8, 7.0, .3): m.ev("GrassRun", t, 1.0)
    for t in np.arange(4.0, 7.3, .19): m.ev("Step", t, max(.15, 1.1 - abs(t - 5.1) * .45))
    m.bed("Chase", 3.7, 7.5, .8, 1.0, .1); m.heart(3.8, 7.4, .36, .32, .7); m.bed("Breath", 3.9, 8.6, .4, .7)
    m.boom(7.0, 1.0); m.heart(7.5, 10.1, .5, .75, 1.0); m.ev("ThunderFar", 7.9, .5, cut=2, fade=1)
    for t in (9.0, 9.2, 9.5): m.ev("Knock", t, .3, speed=2.4, cut=.05)
    m.ev("Rustle", 9.55, 1.0, -.6); m.ev("Step", 9.75, 1.3, -.2); m.riser(9.5, 10.22, .16); m.scare(10.25, 1.35)


def make(name, out, dur, card):
    m = Mix(dur + card); {"nights": nights, "closet": closet, "chase": chase}[name](m)
    m.boom(dur, 1.1, 70, 28, 1.6); m.ev("ThunderFar", dur + .05, .6, cut=card, fade=1)
    x = np.tanh(m.x * .9); x[-int(.25 * SR):] *= np.linspace(1, 0, int(.25 * SR))[:, None]
    tmp = out + ".raw.wav"; wavfile.write(tmp, SR, (x / max(1, abs(x).max()) * 32000).astype("i2"))
    subprocess.run([FFMPEG, "-v", "error", "-y", "-i", tmp, "-af", "loudnorm=I=-14:TP=-1.2:LRA=14", "-ar", str(SR), out], check=True); os.remove(tmp)


if __name__ == "__main__":
    make(sys.argv[1], sys.argv[2], {"nights": 14.3, "closet": 14.0, "chase": 11.6}[sys.argv[1]], 1.9)
