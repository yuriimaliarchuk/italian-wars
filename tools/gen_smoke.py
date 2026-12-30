#!/usr/bin/env python3
"""Дим, знятий з об'ємної хмари: python3 tools/gen_smoke.py → assets/battle/smoke6.png (2048×1024).
Чотири клуби (2×2) двічі. Ліва половина: R — світло справа, G — зліва, B — згори, A — густина.
Права: R — світло знизу, G — від глядача, B — з-за хмари (по краях світиться), A — густина.
Шейдер puff.gdshader складає їх за напрямком сонця, тож той самий клуб зранку світиться з одного боку, а проти сонця — по краю."""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets/battle/")
N, S = 160, 512

def fbm(seed):
    q, a, w = np.random.default_rng(seed), np.zeros((N, N, N), np.float32), 1.0
    for s in (20, 10, 5, 2.4, 1.2):
        n = nd.gaussian_filter(q.standard_normal((N, N, N)).astype(np.float32), s, mode="wrap")
        a += n / n.std() * w
        w *= .55
    return a / a.std()

def cloud(seed):
    q = np.random.default_rng(seed)
    z, y, x = (np.mgrid[0:N, 0:N, 0:N].astype(np.float32) / (N - 1) - .5) * 2
    d = np.full((N, N, N), 9., np.float32)
    for i in range(11):              # купа куль: більші посередині
        c = q.normal(0, .25, 3) * np.array([1.0, .8, 1.25])
        d = np.minimum(d, np.sqrt((z - c[0]) ** 2 + (y - c[1]) ** 2 + (x - c[2]) ** 2) / q.uniform(.26, .46))
    f = np.clip((1.05 - d) * 1.5 + fbm(seed + 50) * .30 - .05, 0, 1)
    edge = np.clip((1 - np.sqrt(x * x + y * y + z * z)) * 5, 0, 1)
    return f * edge

def shoot(v):
    k = 7.0 / N                      # яка густа
    def lit(axis, back):             # скільки світла дійшло до точки з цього боку
        w = np.flip(v, axis) if back else v
        t = np.cumsum(w, axis) - w * .5
        t = np.flip(t, axis) if back else t
        t = nd.gaussian_filter(t, 1.5)         # розсіяння всередині
        return .80 * np.exp(-t * k * .85) + .20 * np.exp(-t * k * .18)
    see = np.exp(-(np.cumsum(v, 0) - v) * k) * (1 - np.exp(-v * k))
    a = see.sum(0)
    out = [(see * l).sum(0) / np.maximum(a, 1e-4) for l in (lit(2, True), lit(2, False), lit(1, False), lit(1, True), lit(0, False), lit(0, True))]
    return out, a

L, R = np.zeros((2 * S, 2 * S, 4), np.float32), np.zeros((2 * S, 2 * S, 4), np.float32)
for i in range(4):
    o, a = shoot(cloud(11 + i * 7))
    big = lambda m: nd.zoom(m, S / N, order=3)[:S, :S]
    a = np.clip((big(a) - .02) / .96, 0, 1)
    y, x = i // 2 * S, i % 2 * S
    for c in range(3):
        L[y:y + S, x:x + S, c] = big(o[c])
        R[y:y + S, x:x + S, c] = big(o[c + 3])
    L[y:y + S, x:x + S, 3] = R[y:y + S, x:x + S, 3] = a
Image.fromarray((np.hstack([L, R]) * 255).clip(0, 255).astype("uint8")).save(OUT + "smoke6.png", optimize=True)
