#!/usr/bin/env python3
"""Матеріали землі: python3 tools/gen_ground.py → assets/battle/ground2.png і ground2_n.png (1024×1024, без швів).
ground2:   R — щебінь (висота), G — потріскана глина (висота), B — солома й стерня, A — плями на всю плитку
ground2_n: RG — нормаль щебеню, BA — нормаль глини"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets/battle/")
N = 1024
r = np.random.default_rng(12)

def noise(s, seed):
    a = nd.gaussian_filter(np.random.default_rng(seed).standard_normal((N, N)), s, mode="wrap")
    a -= a.min()
    return a / a.max()

def cells(n, seed, jitter=1.0):          # Вороний, що сходиться краями: відстані до двох найближчих
    q = np.random.default_rng(seed)
    p = q.random((n, 2)) * N
    all_p = np.concatenate([p + np.array([i, j]) * N for i in (-1, 0, 1) for j in (-1, 0, 1)])
    y, x = np.mgrid[0:N, 0:N]
    w = np.stack([x + (noise(9, seed + 1) - .5) * 26 * jitter, y + (noise(9, seed + 2) - .5) * 26 * jitter], -1).reshape(-1, 2)
    d, i = cKDTree(all_p).query(w, k=2)
    return d[:, 0].reshape(N, N), d[:, 1].reshape(N, N), (i[:, 0] % n).reshape(N, N)

def norm(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    l = np.sqrt(gx * gx + gy * gy + 1)
    return -gx / l * .5 + .5, -gy / l * .5 + .5

# щебінь: камінці трьох розмірів, більші лежать зверху
gravel = noise(3, 5) * .18 + noise(1.2, 6) * .10
for n, size, seed, part in [(5200, 6.5, 21, .75), (1500, 12, 31, .50), (260, 25, 41, .40)]:
    a, b, i = cells(n, seed, .5)
    q = np.random.default_rng(seed + 9)
    big = q.random(n) < part
    rad = size * (.65 + .5 * q.random(n))
    dome = np.sqrt(np.clip(1 - (a / rad[i]) ** 2, 0, 1)) * big[i] * (.30 + .35 * size / 25 + .15 * q.random(n)[i])
    gravel = np.where(dome > 0, np.maximum(gravel, .22 + dome * (.92 + .16 * noise(2, seed + 5))), gravel)
gravel = np.clip(gravel / gravel.max(), 0, 1)
# глина: пластини з тріщинами, край пластини трохи загнутий
a, b, i = cells(520, 71)
gap = np.clip((b - a) / 7.0, 0, 1)
clay = (.35 + .5 * gap ** .6) * (.85 + .25 * np.random.default_rng(3).random(520)[i]) + noise(5, 72) * .16 + noise(1.3, 73) * .07
clay = np.clip((clay - clay.min()) / (clay.max() - clay.min()), 0, 1)
# солома: короткі штрихи врізнобіч
straw = np.zeros((N, N))
q = np.random.default_rng(91)
for k in range(9000):
    x, y, t, l, v = q.random() * N, q.random() * N, q.normal(0, .9), q.uniform(8, 26), q.uniform(.35, 1)
    s = np.arange(0, l, .5)
    straw[(y + np.sin(t) * s).astype(int) % N, (x + np.cos(t) * s).astype(int) % N] = v
straw = np.clip(nd.gaussian_filter(straw, .7, mode="wrap") * 1.8, 0, 1)
spots = noise(46, 95) * .6 + noise(14, 96) * .4
spots = np.clip((spots - spots.min()) / (spots.max() - spots.min()), 0, 1)
u8 = lambda *c: Image.fromarray((np.dstack(c) * 255).clip(0, 255).astype("uint8"))
u8(gravel, clay, straw, spots).save(OUT + "ground2.png", optimize=True)
u8(*norm(nd.gaussian_filter(gravel, .7, mode="wrap"), 9), *norm(nd.gaussian_filter(clay, .8, mode="wrap"), 6)).save(OUT + "ground2_n.png", optimize=True)
