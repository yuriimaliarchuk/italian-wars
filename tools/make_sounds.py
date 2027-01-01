#!/usr/bin/env python3
"""Чернетки фонових звуків: копита, рись, кроки, сутичка, вітер, дощ. Усе синтезовано з шуму й синусів, чужих записів нема.
Пише в assets/sounds, тож гра їх підхопить; однойменні ogg там перезапише. Інша тека — SOUNDS_OUT=/шлях. Потрібні numpy, scipy і ffmpeg.
python3 tools/make_sounds.py [назва …]"""
import subprocess, sys, tempfile, os
import numpy as np
from scipy.io import wavfile
SR = 44100
OUT = os.environ.get("SOUNDS_OUT", os.path.join(os.path.dirname(__file__), "..", "assets", "sounds"))
rng = np.random.default_rng(1525)


def shaped(n, curve):
    """Шум із заданим спектром; він сам по собі кільцевий, тож шва нема."""
    f = np.fft.rfftfreq(n, 1 / SR)
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * curve(np.maximum(f, 1.0)), n)
    return x / np.sqrt(np.mean(x * x))


def band(lo, hi, k=2):
    return lambda f: 1 / np.sqrt((1 + (lo / f) ** (2 * k)) * (1 + (f / hi) ** (2 * k)))


def put(buf, at, x, gain, pan):
    """Кладе звук у кільце: хвіст переходить на початок."""
    i = (int(at * SR) + np.arange(len(x))) % buf.shape[1]
    a = (pan + 1) * np.pi / 4
    np.add.at(buf[0], i, x * gain * np.cos(a)); np.add.at(buf[1], i, x * gain * np.sin(a))


def room(buf, tail=0.5, wet=0.25, hi=2500):
    """Відлуння поля."""
    n = buf.shape[1]; t = np.arange(n) / SR
    for c in range(2):
        ir = np.fft.irfft(np.fft.rfft(rng.standard_normal(n) * np.exp(-t * 6.9 / tail)) * band(120, hi)(np.maximum(np.fft.rfftfreq(n, 1 / SR), 1)), n)
        ir /= np.sqrt(np.sum(ir * ir))
        buf[c] += wet * np.fft.irfft(np.fft.rfft(buf[c]) * np.fft.rfft(ir), n)
    return buf


def far(x, d):
    """Далеке глухіше."""
    n = len(x); return np.fft.irfft(np.fft.rfft(x) / np.sqrt(1 + (np.fft.rfftfreq(n, 1 / SR) / (7000 / (1 + d * 4))) ** 2), n)


def thud(f0, ln, turf, hard):
    n = int(SR * 0.22); t = np.arange(n) / SR
    body = np.sin(2 * np.pi * (f0 * t + f0 * 0.6 * 0.02 * (1 - np.exp(-t / 0.02)))) * np.exp(-t / ln) * np.minimum(1, t / 0.002)
    clod = shaped(n, band(180, 850)) * np.exp(-t / 0.028) * np.minimum(1, t / 0.003)
    snap = shaped(n, band(900, 3200)) * np.exp(-t / 0.009)
    return body + clod * turf + snap * hard


def ring(f, ln, n=0.5):
    """Залізо: негармонійні обертони, високі гаснуть швидше."""
    t = np.arange(int(SR * n)) / SR; x = np.zeros_like(t)
    for k, r in enumerate([1, 1.51, 2.14, 2.76, 3.52, 4.3, 5.4]):
        fr = f * r * rng.uniform(0.985, 1.015)
        if fr < 15000: x += np.sin(2 * np.pi * fr * t + rng.uniform(0, 6)) * np.exp(-t * (1 + k * 0.6) / ln) / (1 + k * 0.5)
    return x * np.minimum(1, t / 0.0006)


def horses(sec, count, period, beats, gain_hit):
    b = np.zeros((2, int(sec * SR)))
    for h in range(count):
        d = rng.uniform(0, 1) ** 0.7; pan = rng.uniform(-0.9, 0.9); steps = round(sec / (period * rng.uniform(0.92, 1.08))); per = sec / steps; off = rng.uniform(0, per)
        f0 = rng.uniform(52, 78); hits = [far(thud(f0 * rng.uniform(0.94, 1.06), rng.uniform(0.035, 0.05), 0.42, 0.10), d) for _ in range(6)]
        for s in range(steps):
            for q, a in beats:
                put(b, off + (s + q) * per + rng.normal(0, 0.007), hits[rng.integers(6)], gain_hit * a * rng.uniform(0.7, 1.1) / (1 + 2.2 * d), pan)
            if rng.random() < 0.35:      # вудила й лати
                put(b, off + (s + rng.random()) * per, far(ring(rng.uniform(2600, 5200), 0.03, 0.15), d), 0.030 / (1 + 2 * d), pan)
    return b


def hooves():
    b = horses(16, 26, 0.47, [(0.0, 0.9), (0.13, 1.0), (0.43, 0.85), (0.57, 1.0)], 1.0)
    n = b.shape[1]; low = shaped(n, band(35, 110)); b += low * 0.25 * np.sqrt(np.mean(b * b))      # земля гуде
    return room(b, 0.45, 0.22, 1500)


def trot():
    return room(horses(16, 16, 0.66, [(0.0, 1.0), (0.015, 0.6), (0.5, 1.0), (0.515, 0.6)], 0.8), 0.4, 0.18, 1800)


def march():
    sec = 13.2; b = np.zeros((2, int(sec * SR))); per = 0.55; m = int(SR * 0.16); t = np.arange(m) / SR
    grass = [shaped(m, band(700, 4200, 1)) * np.sin(np.pi * np.minimum(1, t / 0.13)) ** 2 for _ in range(14)]
    for man in range(60):
        d = rng.uniform(0, 1) ** 0.7; pan = rng.uniform(-0.95, 0.95); late = rng.normal(0, 0.055); foot = far(thud(rng.uniform(70, 105), 0.022, 0.55, 0.12), d)
        for s in range(round(sec / per)):
            at = s * per + late + rng.normal(0, 0.018); g = rng.uniform(0.6, 1.1) / (1 + 2 * d)
            put(b, at, foot, 0.55 * g, pan); put(b, at - 0.03, far(grass[rng.integers(14)], d), 0.16 * g, pan)
            if rng.random() < 0.05: put(b, at + rng.uniform(0, 0.3), far(ring(rng.uniform(900, 2600), 0.02, 0.12), d), 0.10 * g, pan)
    return room(b, 0.35, 0.15, 2500)


def melee():
    sec = 24; b = np.zeros((2, int(sec * SR)))
    for _ in range(int(sec * 9)):      # клинки, древка, щити
        d = rng.uniform(0.1, 1); pan = rng.uniform(-0.9, 0.9); at = rng.uniform(0, sec); g = rng.uniform(0.3, 1.0) ** 1.5 / (1 + 2.5 * d); k = rng.random()
        if k < 0.42:
            f = rng.uniform(1300, 3400); put(b, at, far(ring(f, rng.uniform(0.04, 0.16)), d), 0.30 * g, pan); put(b, at, far(thud(rng.uniform(180, 320), 0.012, 0.2, 0.9), d), 0.30 * g, pan)
            if rng.random() < 0.4: put(b, at + rng.uniform(0.09, 0.22), far(ring(f * rng.uniform(0.8, 1.25), 0.06), d), 0.20 * g, pan)
        elif k < 0.78: put(b, at, far(thud(rng.uniform(230, 420), rng.uniform(0.012, 0.022), 0.5, 0.45), d), 0.55 * g, pan)
        else: put(b, at, far(thud(rng.uniform(85, 130), 0.035, 0.5, 0.1), d), 0.75 * g, pan)
    n = b.shape[1]; r = np.sqrt(np.mean(b * b)); t = np.arange(n) / SR
    sway = 1 + 0.35 * np.sin(2 * np.pi * t * 3 / sec) + 0.2 * np.sin(2 * np.pi * t * 7 / sec + 1)
    for c in range(2): b[c] += shaped(n, band(250, 1500, 1)) * 0.30 * r * sway + shaped(n, band(45, 140)) * 0.30 * r      # тупіт і шарудіння юрби
    return room(b, 0.6, 0.35, 2600)


def bow(k):
    """Залп арбалетів: кілька тятив врізнобій. Удар дуги, коротке дерево й шелест болтів."""
    r = np.random.default_rng(40 + k); n = int(SR * 0.9); x = np.zeros(n)
    for _ in range(9 + k):
        m = int(SR * 0.22); t = np.arange(m) / SR; f = r.uniform(95, 150)
        snap = r.standard_normal(m) * np.exp(-t * 420) * 0.8
        body = np.sin(2 * np.pi * f * t * (1 - 0.6 * t)) * np.exp(-t * 38) + 0.5 * np.sin(2 * np.pi * f * 3.1 * t) * np.exp(-t * 75)
        i = int(r.uniform(0, 0.30) * SR); x[i:i + m] += (snap + body) * r.uniform(0.5, 1.0)
    t = np.arange(n) / SR
    x += 0.10 * shaped(n, band(1800, 5200)) * np.clip((t - 0.05) / 0.12, 0, 1) * np.exp(-t * 5.5)
    return np.stack([x, np.roll(x, 90)])


def field():
    sec = 40; n = sec * SR; t = np.arange(n) / SR; b = np.zeros((2, n))
    gust = lambda p: 0.55 + 0.25 * np.sin(2 * np.pi * t * 2 / sec + p) + 0.14 * np.sin(2 * np.pi * t * 5 / sec + 2 * p) + 0.10 * np.sin(2 * np.pi * t * 11 / sec + 3 * p)
    for c in range(2):
        g = gust(0.4 * c); b[c] = shaped(n, band(90, 420, 1)) * g + shaped(n, band(1800, 5200, 1)) * 0.16 * g ** 2.2
    for _ in range(9):      # жайворонок десь угорі
        at = rng.uniform(0, sec); pan = rng.uniform(-0.8, 0.8)
        for k in range(rng.integers(4, 11)):
            m = int(SR * rng.uniform(0.035, 0.08)); u = np.arange(m) / m; f = rng.uniform(2900, 4300) * (1 + rng.uniform(-0.18, 0.18) * u)
            put(b, at + k * rng.uniform(0.08, 0.12), np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * u) ** 2, 0.045, pan)
    return room(b, 0.9, 0.12, 5000)


def rain():
    sec = 30; n = sec * SR; b = np.zeros((2, n))
    for c in range(2): b[c] = shaped(n, band(900, 9000, 1)) + shaped(n, band(150, 600, 1)) * 0.35
    for _ in range(sec * 60):
        m = int(SR * 0.02); u = np.arange(m) / SR
        put(b, rng.uniform(0, sec), np.sin(2 * np.pi * rng.uniform(900, 3800) * u) * np.exp(-u / 0.004), rng.uniform(0.3, 1.6), rng.uniform(-1, 1))
    return b


ALL = {"hooves": (hooves, -17), "trot": (trot, -19), "march": (march, -21), "melee": (melee, -19), "field": (field, -25), "rain": (rain, -21),
       "bow_1": (lambda: bow(1), -17), "bow_2": (lambda: bow(2), -17), "bow_3": (lambda: bow(3), -17)}
for name in sys.argv[1:] or ALL:
    fn, rms = ALL[name]; b = fn(); b -= b.mean(axis=1, keepdims=True)
    b *= 10 ** (rms / 20) / np.sqrt(np.mean(b * b)); b = np.tanh(b / 0.85) * 0.85      # м'який обмежувач
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        wavfile.write(f.name, SR, (b.T * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", f.name, "-c:a", "libvorbis", "-q:a", "3", os.path.join(OUT, name + ".ogg")], check=True)
    print("%-7s %5.1f с, пік %.2f, перепад на шві %.4f" % (name, b.shape[1] / SR, np.abs(b).max(), abs(b[:, 0] - b[:, -1]).max()))
