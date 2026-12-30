"""Музыка игры: все темы сочинены здесь, инструменты — FluidR3 GM (MIT). Нужны fluidsynth и набор fluid-soundfont-gm.
python tools/make_music.py [папка для прослушивания]
Всё складывается в assets/sounds/MusicPack.ogg, разметка — в src/shared/MusicPack.luau.
Одна колыбельная проходит через все темы: шкатулка играет её целиком, остальные — обломками."""
import os, struct, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import numpy as np
import soundfile as sf

SR = 44100
SF2 = os.environ.get("SF2", "/usr/share/sounds/sf2/FluidR3_GM.sf2")
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
rng = np.random.default_rng(16)
N = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}
def p(s):  # "A4" -> 69
    return s if isinstance(s, int) else N[s[:-1]] + 12 * (int(s[-1]) + 1)

BOX, CELESTA, PIANO, HARP, BELL, TIMP = 10, 8, 0, 46, 14, 47
VIOLA, CELLO, BASS, TREM, PIZZ, STR, SLOW = 41, 42, 43, 44, 45, 48, 49
CHOIR, OOH, HORN, TROMB, TAIKO = 52, 53, 60, 57, 116


class Song:
    """ноты в долях; рендер через fluidsynth"""
    def __init__(s, bpm, loose=.012):
        s.bpm, s.loose, s.ev, s.ch = bpm, loose, [], {}

    def track(s, prog, vol=100, pan=64, rev=60):
        c = len(s.ch); c += c >= 9
        s.ch[c] = prog
        s.ev += [(0, 0, bytes([0xC0 | c, prog]))] + [(0, 1, bytes([0xB0 | c, k, v])) for k, v in ((7, vol), (10, pan), (91, rev), (93, 10))]
        def note(t, d, n, v=70):
            for q in n if isinstance(n, (list, tuple)) else [n]:
                a = max(0, t + rng.normal(0, s.loose)); w = int(np.clip(v + rng.normal(0, 4), 1, 127))
                s.ev += [(a, 3, bytes([0x90 | c, p(q), w])), (a + d, 2, bytes([0x80 | c, p(q), 0]))]
        def swell(t, d, lo, hi, back=True):  # громкость волной
            for i in range(33):
                k = i / 32; k = np.sin(np.pi * k) if back else k ** 1.6
                s.ev.append((t + d * i / 32, 1, bytes([0xB0 | c, 11, int(lo + (hi - lo) * k)])))
        note.swell = swell
        return note

    def render(s, beats, tail=6.0):
        tpq = 960; out = bytearray(); last = 0
        out += b"\x00\xff\x51\x03" + int(6e7 / s.bpm).to_bytes(3, "big")
        for t, _, m in sorted(s.ev, key=lambda e: (round(e[0] * tpq), e[1])):
            t = round(t * tpq); d = t - last; last = t
            v = [d & 127]; d >>= 7
            while d: v.insert(0, d & 127 | 128); d >>= 7
            out += bytes(v) + m
        end = round((beats + tail * s.bpm / 60) * tpq) - last
        v = [max(end, 0) & 127]; end = max(end, 0) >> 7
        while end: v.insert(0, end & 127 | 128); end >>= 7
        out += bytes(v) + b"\xff\x2f\x00"
        with tempfile.TemporaryDirectory() as d:
            open(d + "/a.mid", "wb").write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, tpq) + b"MTrk" + struct.pack(">I", len(out)) + out)
            subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.45", "-r", str(SR), "-o", "synth.reverb.room-size=0.8", "-o", "synth.reverb.level=0.75",
                            "-o", "synth.reverb.damp=0.35", "-o", "synth.reverb.width=60", "-o", "synth.polyphony=512", "-F", d + "/a.wav", SF2, d + "/a.mid"], check=True, capture_output=True)
            x, _ = sf.read(d + "/a.wav")
        need = int((beats * 60 / s.bpm + tail) * SR)
        return np.pad(x, ((0, max(0, need - len(x))), (0, 0)))[:need]


def loop(make, beats, bpm):
    """играет круг дважды и берёт второй: хвосты нот переходят через стык"""
    s = Song(bpm); make(s, 0); make(s, beats)
    n = int(round(beats * 60 / bpm * SR)); x = s.render(beats * 2, 1)
    y = x[n:2 * n].copy(); m = int(.02 * SR); k = np.linspace(0, 1, m)[:, None]
    y[-m:] = y[-m:] * (1 - k) + x[n - m:n] * k  # последние 20 мс приходят ровно к началу круга
    return y


def once(make, beats, bpm, tail=6):
    s = Song(bpm); make(s, 0); x = s.render(beats, tail)
    m = int(min(tail, 3) * SR); x[-m:] *= np.linspace(1, 0, m)[:, None] ** 1.5
    return x


# ---------------------------------------------------------------- колыбельная: 16 тактов на три четверти, ля минор
TUNE = [(0, 1, "A4"), (1, 1, "C5"), (2, 1, "E5"), (3, 2, "E5"), (5, 1, "D5"), (6, 1, "F5"), (7, 1, "E5"), (8, 1, "D5"), (9, 3, "E5"),
        (12, 1, "C5"), (13, 1, "F5"), (14, 1, "A5"), (15, 2, "G5"), (17, 1, "E5"), (18, 1, "F5"), (19, 1, "D5"), (20, 1, "A4"), (21, 2, "B4"), (23, 1, "G#4"),
        (24, 1, "A4"), (25, 1, "C5"), (26, 1, "E5"), (27, 2, "E5"), (29, 1, "D5"), (30, 1, "F5"), (31, 1, "G5"), (32, 1, "F5"), (33, 2, "D5"), (35, 1, "A#4"),
        (36, 1, "C5"), (37, 1, "B4"), (38, 1, "A4"), (39, 1, "G#4"), (40, 1, "B4"), (41, 1, "D5"), (42, 5, "A4")]
CH = {"Am": ("A2", "E3", "A3", "C4"), "Dm": ("D2", "A3", "D4", "F4"), "F": ("F2", "F3", "A3", "C4"), "C": ("C2", "G3", "C4", "E4"),
      "E": ("E2", "E3", "G#3", "B3"), "Bb": ("A#1", "F3", "A#3", "D4"), "AmE": ("E2", "E3", "A3", "C4")}
HARM = "Am Am Dm Am F C Dm E Am Am Dm Bb AmE E Am Am".split()


def lodge(s, o):  # сторожка: тепло, но не по себе
    box, harp, pad, cello, piano, bass = s.track(BOX, 78, 74, 90), s.track(HARP, 60, 48, 80), s.track(SLOW, 50, 64, 90), s.track(CELLO, 74, 56, 80), s.track(PIANO, 62, 60, 80), s.track(BASS, 60, 64, 50)
    for r in range(2):
        a = o + r * 48
        for b, h in enumerate(HARM):
            c, t = CH[h], a + b * 3
            bass(t, 2.8, c[0] if p(c[0]) > 33 else p(c[0]) + 12, 46)
            pad(t, 3.05, c[1:], 34 + 8 * r)
            if r == 0:
                harp(t + 1, 1.5, c[2], 40); harp(t + 2, 1, c[3], 36)
            else:
                piano(t, 2.6, c[1], 40); piano(t + 1, 1.8, c[2:], 30); piano(t + 2, .9, c[2:], 26)
        for t, d, n in TUNE:
            if r == 0:
                box(a + t, d, p(n) + 12, 66)
            else:
                cello(a + t, d * 1.04, p(n) - 12, 62)
                if t in (9, 21, 42): box(a + t + 1, 1, p(n) + 24, 38); box(a + t + 1.5, 1, p(n) + 19, 32)


def night_a(s, o):  # сад: низкий гул и редкие ноты фортепиано
    low, pad, piano, hi, choir = s.track(BASS, 70, 60, 90), s.track(SLOW, 62, 70, 110), s.track(PIANO, 84, 70, 127), s.track(TREM, 40, 40, 120), s.track(OOH, 46, 84, 120)
    for i, (a, b) in enumerate((("A1", ("A2", "E3", "B3")), ("F1", ("A2", "F3", "B3")), ("A#1", ("A#2", "F3", "E4")), ("E1", ("B2", "E3", "F3")), ("A1", ("A2", "E3", "D#4")), ("D1", ("A2", "F3", "G#3")), ("E1", ("B2", "D3", "G#3")), ("A1", ("A2", "E3", "B3")))):
        t = o + i * 8
        low(t, 8, p(a) + 12, 52); pad(t, 8.2, b, 44); pad.swell(t, 8, 50, 118)
    for t, d, n, v in ((2, 5, "A4", 48), (3, 5, "C5", 42), (4, 7, "E5", 52), (13, 3, "E5", 40), (14, 6, "D#5", 46), (19, 6, "F5", 50), (21, 6, "E4", 36), (27, 5, "G#4", 44), (28.5, 6, "B4", 38),
                       (34, 4, "A4", 46), (35, 4, "C5", 40), (36, 3, "E5", 48), (38, 6, "A5", 44), (43, 6, "G#5", 42), (44, 6, "F5", 36), (51, 6, "B4", 42), (52.5, 6, "G#4", 36), (57, 7, "A3", 50), (57, 7, "E5", 30)):
        piano(o + t, d, n, v)
    for t, n in ((22, ("E6", "F6")), (46, ("G#5", "A5"))):
        hi(o + t, 7, n, 46); hi.swell(o + t, 7, 0, 110)
    choir(o + 40, 8, ("A3", "D#4"), 40); choir(o + 48, 7, ("G#3", "D4"), 40); choir.swell(o + 40, 15, 0, 110)


def night_b(s, o):  # вторая ночная: струнные перекликаются, шкатулка вдалеке
    low, vla, cel, box, harp, bell = s.track(BASS, 70, 64, 90), s.track(SLOW, 58, 44, 110), s.track(CELLO, 66, 84, 110), s.track(BOX, 40, 96, 127), s.track(HARP, 56, 36, 120), s.track(BELL, 34, 64, 127)
    for i, a in enumerate(("A2", "G2", "F2", "E2", "A2", "A#2", "E2", "A2")):
        low(o + i * 7, 7.1, a, 50)
        vla(o + i * 7 + 1, 6, (("C4", "E4"), ("B3", "D4"), ("A3", "E4"), ("G#3", "D4"), ("C4", "E4"), ("D4", "F4"), ("B3", "D4"), ("C4", "E4"))[i], 40)
        vla.swell(o + i * 7 + 1, 6, 20, 112)
    for t, d, n in ((3, 3, "E3"), (6, 1, "F3"), (7, 5, "D3"), (17, 3, "C4"), (20, 1, "B3"), (21, 6, "G#3"), (31, 2, "A3"), (33, 2, "C4"), (35, 6, "A#3"), (45, 2, "D4"), (47, 2, "B3"), (49, 6, "A3")):
        cel(o + t, d, n, 56)
    for k, (t, d, n) in enumerate(TUNE[:8]):
        box(o + 22 + t * 1.15 * (1 + k * .03), d, p(n) + 12, 44)
    for t, n in ((10, "E5"), (10.5, "B4"), (11, "F4"), (38, "D5"), (38.5, "A#4"), (39, "E4")):
        harp(o + t, 4, n, 44)
    bell(o + 14, 8, "A3", 40); bell(o + 42, 8, "E3", 40)


def hunt(s, o):  # он рядом и ищет: тикающее пиццикато и дрожь
    piz, trem, low, tmp, pno, hi = s.track(PIZZ, 82, 50, 60), s.track(TREM, 60, 80, 80), s.track(BASS, 84, 64, 60), s.track(TIMP, 74, 64, 90), s.track(PIANO, 70, 40, 90), s.track(TREM, 44, 30, 90)
    root = "A2 A2 A#2 A2 A2 C3 A#2 G#2 A2 A2 A#2 A2".split()
    for b, r in enumerate(root):
        t = o + b * 4
        for i in range(8):
            if (b * 8 + i) % 16 not in (7, 13):
                piz(t + i / 2, .3, p(r) + (12 if i % 4 == 3 else 0) + (i == 6), 74 if i % 4 == 0 else 50)
        low(t, 3.6, p(r) - 12 if p(r) > 44 else p(r), 58)
        tmp(t, .5, "A2" if b % 2 == 0 else "E2", 48); tmp(t + .75, .4, "A2", 34)
        trem(t, 4, (p(r) + 24, p(r) + 25), 48)
        if b % 4 == 2: pno(t + 1, 5, ("A1", "A#1"), 58)
        if b % 4 == 3: pno(t + 2, 2, "D#5", 46); pno(t + 2.5, 3, "E5", 42)
    for k in range(3):
        trem.swell(o + k * 16, 16, 45, 122); hi(o + k * 16 + 8, 8, ("E6", "F6", "B6"), 46); hi.swell(o + k * 16 + 8, 8, 0, 105, False)


def chase(s, o):  # погоня
    dr, tm, lo, ce, st, br, sc = s.track(TAIKO, 112, 64, 50), s.track(TIMP, 96, 64, 50), s.track(BASS, 100, 64, 30), s.track(CELLO, 92, 48, 40), s.track(STR, 78, 80, 60), s.track(TROMB, 88, 72, 60), s.track(TREM, 66, 44, 60)
    roots = "A2 A2 A2 A#2 A2 A2 C3 A#2 D3 D3 D#3 D3 E3 E3 F3 G#2 A2 A2 A#2 A2 F2 F2 E2 E2".split()
    for b, r in enumerate(roots):
        t = o + b * 4
        for i, k in enumerate((0, 0, 12, 0, 1, 0, 12, 0, 0, 0, 12, 0, 6, 5, 1, 0)):
            ce(t + i / 4, .22, p(r) + k, 92 if i % 4 == 0 else 66)
        for i in range(8):
            lo(t + i / 2, .42, p(r) - 12 if p(r) > 40 else p(r), 96 if i % 4 == 0 else 70)
        for i, v in ((0, 118), (.75, 80), (1.5, 100), (2, 108), (2.75, 78), (3.25, 86), (3.5, 96)):
            dr(t + i, .5, "C3" if i in (0, 2) else "G3", v)
        if b % 4 == 3:
            for i in range(8): tm(t + 2 + i / 4, .25, "E2", 60 + i * 7)
        elif b % 2 == 0: tm(t, 1, "A2", 96)
        if b % 2 == 0: br(t, .5, (p(r), p(r) + 6, p(r) + 13), 104); br(t + 1.5, .4, (p(r), p(r) + 6, p(r) + 13), 88)
        if b >= 8:
            for i in range(4): st(t + i, .85, (p(r) + 24 + (0, 1, 6, 5)[i], p(r) + 36 + (0, 1, 6, 5)[i]), 84)
        sc(t, 4, (p("A5") + b // 3, p("A#5") + b // 3), 60)
    for k in range(3): sc.swell(o + k * 32, 32, 40, 120, False)


def escape(s, o):  # калитка открыта: колыбельная бегом
    dr, tm, ce, vl, hn, lo, ch = s.track(TAIKO, 104, 64, 60), s.track(TIMP, 88, 64, 60), s.track(CELLO, 78, 44, 50), s.track(STR, 78, 84, 60), s.track(HORN, 104, 60, 80), s.track(BASS, 94, 64, 40), s.track(CHOIR, 66, 64, 100)
    for r in range(2):
        a = o + r * 48
        for b, h in enumerate(HARM):
            c, t = CH[h], a + b * 3; q = [p(x) for x in c]
            for i, k in enumerate((q[1], q[2], q[3], q[2], q[3], q[2])):
                ce(t + i / 2, .42, k, 82 if i == 0 else 58)
                if r: vl(t + i / 2, .42, k + 12, 64 if i % 2 else 78)
            lo(t, 2.7, q[0] if q[0] > 28 else q[0] + 12, 84)
            dr(t, .5, "C3", 108); dr(t + 1.5, .5, "G3", 70); dr(t + 2, .5, "G3", 84)
            if b % 4 == 3: [tm(t + i / 2, .5, "E2" if b == 7 else "A2", 58 + i * 8) for i in range(6)]
            if r: ch(t, 3, [k + 12 for k in q[1:]], 60)
        for t, d, n in TUNE:
            hn(a + t, d * .96, p(n) - 12, 92)
            if r: vl(a + t, d * .98, (p(n), p(n) + 12), 88)


def dawn(s, o):  # спасся: та же мелодия находит мажор
    pn, st, hr, bx = s.track(PIANO, 80, 60, 100), s.track(SLOW, 76, 64, 100), s.track(HARP, 66, 44, 100), s.track(BOX, 50, 84, 110)
    for t, c in ((0, ("F2", "C3", "A3", "C4")), (4, ("G2", "D3", "B3", "D4")), (8, ("A2", "E3", "A3", "C#4", "E4"))):
        st(o + t, 4.2 if t < 8 else 9, c, 56)
        for i, n in enumerate(c): hr(o + t + i / 4, 3, p(n) + 12, 48)
    for t, d, n in ((0, 1, "C5"), (1, 1, "F5"), (2, 2, "A5"), (4, 1, "G5"), (5, 1, "D5"), (6, 2, "B4"), (8, 1, "A4"), (9, 1, "C#5"), (10, 6, "E5")):
        pn(o + t, d, n, 60); bx(o + t, d, p(n) + 12, 40)
    st.swell(o, 17, 50, 120)


def lost(s, o):  # остался в саду: мелодия оседает и гаснет
    pn, st, lo, bl, bx = s.track(PIANO, 84, 60, 110), s.track(SLOW, 74, 64, 110), s.track(BASS, 84, 64, 80), s.track(BELL, 70, 64, 120), s.track(BOX, 54, 84, 120)
    bl(o, 8, "A3", 78); bl(o + 6, 8, "A3", 60)
    for t, c, b in ((0, ("A3", "C4", "E4"), "A1"), (3, ("A#3", "D4", "F4"), "A#1"), (6, ("G#3", "B3", "D4"), "E1"), (9, ("A3", "C4", "D#4"), "A1")):
        st(o + t, 3.1 if t < 9 else 6, c, 52); lo(o + t, 3 if t < 9 else 6, p(b) + 12, 66)
    for i, (t, n) in enumerate(((0, "E5"), (1, "D5"), (2, "C5"), (3, "D5"), (5, "A#4"), (6, "B4"), (8, "G#4"), (9.4, "A4"))):
        pn(o + t, 3, n, 60 - i * 3)
    bx(o + 11, 3, "A5", 34); bx(o + 12.3, 3, "D#6", 28)


def box(s, o):  # шкатулка из детской: завод кончается
    b = s.track(BOX, 120, 64, 24); t = o
    last = 0
    for q, d, n in TUNE:
        t += (q - last) * (1 + max(0, q - 20) / 22 * .9); last = q
        b(t, d + 1, p(n) + 12, 92 - q * .5)
        if d >= 2 or q % 6 == 0: b(t, d + 1, p(n), 60)


def toll():
    """удар колокола: обертоны литого колокола, каждый гаснет со своей скоростью"""
    t = np.arange(int(SR * 6.5)) / SR; f = 146.8; x = np.zeros((len(t), 2))
    for r, a, d in ((.5, .8, .45), (1, 1, .7), (1.183, .75, .9), (1.506, .45, 1.2), (2, .9, 1), (2.51, .35, 1.9), (2.66, .3, 2.1), (3.01, .35, 2.4), (4.1, .22, 3.4), (5.43, .13, 5), (6.8, .08, 7)):
        for c, dt in ((0, -.18), (1, .18)):  # чуть разные частоты слева и справа: биение
            x[:, c] += a * np.sin(2 * np.pi * (f * r + dt * r) * t + rng.uniform(0, 6)) * np.exp(-t * d)
    hit = rng.standard_normal(len(t)) * np.exp(-t * 90); x += .5 * hit[:, None]
    return x * np.minimum(1, t / .002)[:, None] * np.minimum(1, (6.5 - t) / 1.5)[:, None]


SONGS = {  # имя: (как получить, громкость в дБ RMS, сколько дБ убрать внизу, сколько добавить наверху)
    "Lodge": (lambda: loop(lodge, 96, 84), -21, 4, 3), "NightA": (lambda: once(night_a, 64, 60, 6), -23), "NightB": (lambda: once(night_b, 56, 60, 7), -23),
    "Hunt": (lambda: loop(hunt, 48, 104), -20, 9, 14), "Pursuit": (lambda: loop(chase, 96, 152), -16, 13, 13), "Escape": (lambda: loop(escape, 96, 174), -17),
    "Dawn": (lambda: once(dawn, 17, 72, 5), -20), "Lost": (lambda: once(lost, 15, 66, 6), -20), "BoxTune": (lambda: once(box, 60, 132, 4), -21, 0, 0), "Toll": (toll, -19, 0, 2),
}


def level(x, db, sub=5, air=9):
    """убавляет низ, который маленькие динамики не играют, и добавляет воздуха: набор инструментов глуховат"""
    n = len(x); f = np.fft.rfftfreq(n, 1 / SR); lf = np.log2(np.maximum(f, 1) / 1000)
    g = -sub / (1 + np.exp((lf + 2.9) * 4)) - 24 / (1 + np.exp((lf + 5) * 5)) + air / (1 + np.exp(-(lf - .6) * 1.8)) - 14 / (1 + np.exp(-(lf - 3.7) * 6))
    x = np.fft.irfft(np.fft.rfft(x - x.mean(0), axis=0) * (10 ** (g / 20))[:, None], n, axis=0)  # по кругу: стык петли цел
    x *= 10 ** (db / 20) / np.sqrt((x ** 2).mean())
    return np.where(np.abs(x) > .7, np.sign(x) * (.7 + .28 * np.tanh((np.abs(x) - .7) / .28)), x)  # пики мягко прижаты


if __name__ == "__main__":
    out = {}
    for name, (f, *eq) in SONGS.items():  # по порядку: ноты слегка случайны, но одинаковы от запуска к запуску
        rng = np.random.default_rng(sum(map(ord, name)))
        out[name] = level(f(), *eq)
    if len(sys.argv) > 1:
        os.makedirs(sys.argv[1], exist_ok=True)
        for k, x in out.items(): sf.write(f"{sys.argv[1]}/{k}.wav", x, SR)
    gap = np.zeros((int(.4 * SR), 2)); parts, marks, at = [gap], [], .4
    for k, x in out.items():
        marks.append(f"\t{k} = {{ {{ {at:.3f}, {at + len(x) / SR:.3f} }} }},"); parts += [x, gap]; at += len(x) / SR + .4
    x = np.concatenate(parts)
    with sf.SoundFile(os.path.join(ROOT, "assets/sounds/MusicPack.ogg"), "w", SR, 2, "VORBIS", format="OGG", compression_level=.6) as fh:
        for i in range(0, len(x), SR): fh.write(x[i:i + SR])
    open(os.path.join(ROOT, "src/shared/MusicPack.luau"), "w", encoding="utf-8").write(
        "-- Сгенерировано tools/make_music.py: где внутри MusicPack.ogg лежит каждая тема (секунды)\nreturn {\n" + "\n".join(marks) + "\n}\n")
    print(f"{at:.0f} с, {os.path.getsize(os.path.join(ROOT, 'assets/sounds/MusicPack.ogg')) / 1e6:.1f} МБ")
