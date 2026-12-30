"""Звук серий: голос + записи из SoundPack.ogg + простой синтез. Музыка и шумы сами притихают под голосом."""
import importlib.util, os, subprocess, sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, sosfiltfilt
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
_s = importlib.util.spec_from_file_location("audio0", os.path.join(HERE, "..", "audio.py")); A0 = importlib.util.module_from_spec(_s); _s.loader.exec_module(A0)
from text import LEAD, VOICE_END
SR, FFMPEG = A0.SR, A0.FFMPEG
TUNE = (0, 4, 7, 12, 11, 7, 4, 2, 0, 4, 7, 9, 7, 4, 2, -5, 0, 4, 7, 12, 11, 7, 4, 0)


class Mix(A0.Mix):
    def music(self, a, b, g=.5, slow=None, bed=True):
        """шкатулка из игры; slow — с какого момента кончается завод"""
        t, i = a, 0
        while t < b:
            k = 0 if slow is None or t < slow else (t - slow) / (b - slow)
            u = np.arange(int(1.4 * SR)) / SR; f = 1046.5 * 2 ** ((TUNE[i % 24] - 1.2 * k * k) / 12)
            s = sum(h * np.sin(2 * np.pi * f * m * u) * np.exp(-u * d) for m, h, d in ((1, .5, 4), (2.76, .22, 8), (5.4, .1, 16), (.5, .12, 5)))
            s *= np.minimum(1, u / .002); self.put(np.stack([s, s * .85], 1), t, g * .5, -.15); self.ev("Key", t, .05 * g, v=0, speed=3, cut=.06)
            t += .3 * (1 + 2.6 * k * k); i += 1

    def bell(self, t, g=.9):
        u = np.arange(int(4 * SR)) / SR
        s = sum(h * np.sin(2 * np.pi * 146 * m * u) * np.exp(-u * d) for m, h, d in ((.5, .5, .7), (1, .6, 1), (1.19, .35, 1.4), (1.5, .3, 1.9), (2, .35, 2.4), (2.7, .2, 4), (4.1, .12, 7)))
        self.put(np.stack([s, s], 1) * np.minimum(1, u / .004)[:, None], t, g * .5); self.ev("Knock", t, .4 * g)

    def snip(self, t, g=.5, pan=0.):
        self.ev("Unlock", t, g, pan, 2.1, cut=.16)

    def flash(self, t):
        u = np.arange(int(1.6 * SR)) / SR; n = sosfilt(butter(2, 900, "high", fs=SR, output="sos"), self.rng.normal(size=len(u)))
        self.put(np.stack([n, n], 1) * np.exp(-u * 9)[:, None], t, .5); self.boom(t, .8, 160, 40)
        s = np.sin(2 * np.pi * 5200 * u) * np.exp(-u * 2.2) * .06; self.put(np.stack([s, s], 1), t)  # звон в ушах

    def pulse(self, a, b, g=.35, f=55):
        """низкий тянущийся тон вместо музыки"""
        u = np.arange(int((b - a) * SR)) / SR; q = np.linspace(0, 1, len(u))
        s = (np.sin(2 * np.pi * f * u) + .6 * np.sin(2 * np.pi * f * 1.06 * u) + .25 * np.sin(2 * np.pi * f * 2.12 * u)) * (.3 + .7 * q) * np.minimum(1, q * 12) * np.minimum(1, (1 - q) * 25)
        self.put(np.stack([s, s], 1), a, g * .4)

    def steps(self, a, b, d, g0, g1, name="Step", pan=0.):
        T = np.arange(a, b, d)
        for t in T: self.ev(name, t, g0 + (g1 - g0) * (t - a) / max(.01, b - a), pan)


def ep1(m):
    m.bed("RoofRain", 0, 24.1, .3); m.bed("Drone", 0, 20.6, .25, .7); m.pulse(6.9, 17.6, .4)
    m.steps(.3, 2.7, .62, .6, .45, "WoodWalk" if "WoodWalk" in A0.IDX else "Step"); m.boom(.05, .6)
    for t in (4.45, 5.3, 6.15): m.ev("Rustle", t - .3, .5, cut=.4); m.ev("Knock", t, .55, cut=.25); m.boom(t, .5)
    m.ev("Rustle", 9.35, .6, cut=.35); m.boom(9.68, 1.2, 110, 30); m.ev("Alert", 9.7, .35, cut=1, fade=.7)
    m.ev("Rustle", 10.7, .7, speed=.8); m.ev("ThunderFar", 13.2, .4, cut=2.4, fade=1)
    for t in (16.35, 16.55, 16.85): m.ev("Unlock", t, .35, speed=3, cut=.06)
    m.boom(16.6, .8); m.ev("Gust", 17.6, .8, cut=1.4, fade=.6); m.boom(17.95, .9)
    m.ev("Creak", 18.6, .9, 0, .85, v=2, cut=1.4); m.heart(18.0, 20.8, .7, .42, .9); m.ev("Breath", 19.3, .8, cut=1.5, fade=.3)
    m.boom(20.2, .7, 60, 30); m.riser(19.6, 20.92, .28); m.scare(20.95, .95)


def ep2(m):
    m.bed("Rain", 0, 20.1, .32); m.bed("Drone", 0, 16.8, .2, .7); m.bed("Wind", 0, 20.1, .2); m.boom(.05, .6)
    for t in np.arange(.2, 2.6, .22): m.ev("Rustle", t, .4, .2, .7, cut=.25)
    m.pulse(2.6, 8.8, .35); m.ev("Owl", 2.7, .35, -.5); m.boom(3.75, .9, 90, 32); m.ev("Alert", 3.77, .3, cut=.8, fade=.6)
    for t in np.arange(5.1, 7.2, .3): m.ev("Rustle", t, .7, -.3, .65, cut=.4)
    m.ev("Groan", 5.3, .5, -.2, cut=1.8, fade=.5)
    for t in np.arange(7.3, 8.8, .24): m.ev("Rustle", t, .9, .3, .65, cut=.4)
    m.boom(7.35, .8); m.ev("Groan", 7.5, .7, .3, .85, cut=1.3, fade=.4)
    for t in np.arange(9.0, 10.8, .6): m.ev("Knock", t, .4, .2, .8, cut=.12); m.ev("Rustle", t + .12, .8, 0, .7, cut=.4)
    m.ev("Breath", 10.2, .7, cut=1.2, fade=.4); m.ev("Owl", 11.8, .5, .5)
    for t in np.arange(13.4, 16.8, .26): m.ev("Rustle", t, .35 + (t - 13.4) * .22, .4, .6, cut=.35)
    m.boom(14.2, .7, 60, 30); m.heart(13.4, 16.8, .75, .36, .9); m.ev("Groan", 14.9, .8, .4, .8, cut=1.8, fade=.4)
    m.riser(15.2, 16.92, .28); m.scare(16.95, .95)


def ep3(m):
    m.bed("RoofRain", 0, 22.7, .28); m.bed("Drone", 0, 17.2, .15, .35)
    m.music(.1, 2.9, .7); m.music(3.0, 9.2, .3); m.boom(.02, .4)
    m.ev("Rustle", 2.9, .6, speed=.9); m.boom(5.45, .7, 70, 30); m.ev("Breath", 5.8, .35, -.3, .7, cut=2.2, fade=.6)
    for t in np.arange(8.6, 9.35, .15): m.ev("Unlock", t, .4, 0, 2.6, cut=.08)
    m.music(9.45, 17.05, .55, slow=13.4)
    m.ev("Rustle", 9.8, .8, cut=.6); m.ev("Creak", 10.0, .7, .5, v=1, cut=.9)
    for t, g in ((10.2, .7), (10.7, .95), (11.2, 1.2), (11.75, 1.5)): m.ev("Step", t, g, .3)
    m.heart(10.4, 17.2, .7, .55, .55); m.ev("Breath", 12.3, .4, 0, .7, cut=2.4, fade=.6)
    m.boom(17.1, .5); m.ev("Creak", 17.8, 1.0, -.2, .8, v=2, cut=.8); m.ev("Step", 18.2, 1.3)
    m.heart(17.4, 19.4, .42, .3, 1.); m.ev("Rustle", 18.75, 1.1); m.ev("Knock", 18.95, .9, cut=.3); m.ev("Alert", 19.0, .5, cut=.5)
    m.boom(19.45, .9); m.ev("Rustle", 19.5, 1.2, cut=.4); m.riser(18.6, 19.87, .28); m.scare(19.9, .62)


def ep4(m):
    m.bed("RoofRain", 0, 13.1, .28); m.bed("Rain", 13.1, 25.6, .34); m.bed("Drone", 0, 21.9, .2, .6); m.boom(.05, .6)
    m.heart(.4, 2.3, .85, .95, .6); m.pulse(3.8, 9.3, .4)     # сердце замолкает на «пульса нет»
    for t in np.arange(5.25, 7.35, 2 * np.pi / 11): m.snip(t, .75)
    m.ev("Creak", 7.8, .6, 0, .9, v=2, cut=.9); m.boom(8.1, .5, 60, 30); m.riser(8.6, 9.43, .15); m.flash(9.45); m.ev("Groan", 9.6, .9, cut=1.8, fade=.5)
    m.ev("Groan", 11.9, .5, .2, .85, cut=1.2, fade=.4); m.ev("Key", 13.2, .5, cut=.8, fade=.3); m.boom(13.1, .5)
    m.ev("Alert", 14.9, .7, cut=1); m.bed("Chase", 14.95, 16.72, .6, .9, .05); m.steps(15.0, 15.9, .17, .6, 1.5)
    m.ev("Scream", 15.9, .8, cut=.8, fade=.1); m.boom(15.9, 1.); m.flash(16.72); m.ev("Groan", 16.9, .9, cut=1, fade=.4)
    m.steps(17.9, 20.05, .3, .9, .9, "GrassRun"); m.bed("Breath", 17.9, 20.1, .5, .7); m.bed("Chase", 17.9, 20.1, .4, .5)
    m.heart(20.1, 21.9, .55, .34, .9); m.boom(21.2, 1.0, 90, 30); m.ev("Alert", 21.95, .8, cut=.6); m.steps(21.95, 22.5, .15, 1.2, 1.7); m.scare(22.5, .85)


def ep5(m):
    for t in (.1, 1.45): m.bell(t, .9)
    m.bell(2.8, .4); m.bed("Rain", 0, 27.8, .3); m.bed("Wind", 0, 27.8, .22); m.bed("Drone", 1.9, 22.8, .2, .55)
    for t, g in ((2.1, .7), (2.7, .6), (3.3, .5)): m.ev("GrassWalk", t, g)
    m.ev("Key", 3.6, .8, cut=1, fade=.3); m.ev("Unlock", 4.85, 1.1); m.ev("Knock", 5.5, .9, cut=.3); m.boom(5.52, .7)
    m.ev("Rustle", 6.3, .7, speed=.85); m.pulse(6.3, 13, .4); m.boom(10.4, .8, 70, 30); m.ev("Breath", 11.0, .5, 0, .7, cut=2, fade=.6)
    m.ev("Creak", 12.7, 1.0, 0, .75, v=2, cut=1.6); m.ev("Door", 15.0, 1.1, v=0, cut=.8); m.boom(15.02, 1.0)
    m.steps(13.1, 14.9, .55, .9, .35, "GrassWalk")
    for t in (15.25, 16.0, 16.8, 17.6, 18.35): m.boom(t, .45); m.ev("Gust", t, .3, cut=.4, fade=.2)
    m.pulse(19.2, 22.9, .5, 49); m.heart(19.3, 21.6, .9, .6, .6)
    for t in (21.5, 21.74): m.ev("Unlock", t, .35, speed=3, cut=.06)
    m.boom(21.92, 1.3, 120, 28, 1.6); m.ev("Alert", 21.95, .35, cut=.9, fade=.7); m.boom(22.95, .7)
    for u in np.arange(np.pi / 5.2, 2.6, np.pi / 5.2 * 2):
        if u > .5: m.snip(22.95 + u, 2.2)
    m.pulse(22.95, 25.7, .8, 41)


def voice(path, name):
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", path, "-af", "highpass=f=70,acompressor=threshold=-32dB:ratio=4:attack=6:release=140:makeup=6", "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    v = np.frombuffer(raw, "f4").astype("f8").copy()
    if name in VOICE_END: v = v[:int(VOICE_END[name] * SR)]; f = int(.06 * SR); v[-f:] *= np.linspace(1, 0, f)
    loud = np.abs(v) > .03
    return v * (.17 / np.sqrt((v[loud] ** 2).mean()))


def make(name, path, out, dur, card):
    m = Mix(dur + card); globals()[name](m)
    m.boom(dur, 1.1, 70, 28, 1.6); m.ev("ThunderFar", dur + .05, .6, cut=card, fade=1)
    v = voice(path, name); x = np.zeros(m.n); i = int(LEAD * SR); q = v[:m.n - i]; x[i:i + len(q)] = q
    env = np.sqrt(np.maximum(0, sosfiltfilt(butter(1, 5, fs=SR, output="sos"), x ** 2))); duck = 1 - .62 * np.clip(env / .08, 0, 1)
    fx = np.tanh(m.x * .72 * duck[:, None] * .9)
    y = fx + x[:, None]; y[-int(.25 * SR):] *= np.linspace(1, 0, int(.25 * SR))[:, None]
    on = env > .05; r = lambda s: 20 * np.log10(np.sqrt((s[on] ** 2).mean()) + 1e-9)
    print(name, "голос громче фона на", round(r(np.stack([x, x], 1)) - r(fx), 1), "дБ")
    tmp = out + ".raw.wav"; wavfile.write(tmp, SR, (y / max(1, abs(y).max()) * 32000).astype("i2"))
    subprocess.run([FFMPEG, "-v", "error", "-y", "-i", tmp, "-af", "loudnorm=I=-14:TP=-1.2:LRA=14", "-ar", str(SR), out], check=True); os.remove(tmp)


if __name__ == "__main__":
    make(sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), 2.2)
