#!/usr/bin/env python3
"""Заготовки голів для Nomad Sculpt: чотири різні обличчя, грубо зліплені, у тому самому місці й розмірі, що й у грі.
Це не готові моделі: Юрій ліпить поверх. Потрібно: pip install scikit-image numpy.
python3 tools/start_heads.py <тека> → head_start_1.glb … head_start_4.glb"""
import json, struct, sys, os
import numpy as np
from skimage import measure

STEP = 0.0024
LO, HI = np.array([-0.112, 1.485, -0.128]), np.array([0.112, 1.80, 0.168])


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def ell(p, c, r):
    q = (p - np.array(c)) / np.array(r)
    l = np.linalg.norm(q, axis=-1)
    return (l - 1) * min(r)


def cap(p, a, b, ra, rb):
    a, b = np.array(a), np.array(b)
    t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * (b - a), axis=-1) - (ra + (rb - ra) * t)


def head(p, o):
    """o — чим це обличчя не схоже на інші."""
    q = p.copy()
    q[..., 0] = np.abs(q[..., 0])      # обличчя симетричне: асиметрію хай дасть рука
    w, jaw, nose, cheek, brow = o["w"], o["jaw"], o["nose"], o["cheek"], o["brow"]
    d = ell(q, (0, 1.690, -0.008), (0.073 * w, 0.080, 0.092))                       # череп
    d = smin(d, ell(q, (0, 1.632, 0.026), (0.063 * w, 0.084, 0.071)), 0.040)        # лице
    d = smin(d, cap(q, (0.041 * w * jaw, 1.590, 0.014), (0.014, 1.561, 0.064), 0.015, 0.017), 0.040)      # щелепа
    d = smin(d, ell(q, (0, 1.561, 0.078), (0.021 * jaw, 0.017, 0.017)), 0.014)      # підборіддя
    d = smin(d, ell(q, (0.042 * w, 1.627, 0.058), (0.020, 0.013 * cheek, 0.020)), 0.028)      # вилиця
    d = smax(d, -ell(q, (0.030, 1.647, 0.112), (0.019, 0.013, 0.022)), 0.016)       # очниця
    d = smin(d, cap(q, (0.008, 1.664, 0.089), (0.046, 1.665, 0.070), 0.008 * brow, 0.006 * brow), 0.018)      # брова
    d = smin(d, cap(q, (0, 1.662, 0.088), (0, 1.613, 0.098 + 0.014 * nose), 0.0070, 0.0095), 0.013)          # ніс
    d = smin(d, ell(q, (0.0105, 1.607, 0.101 + 0.005 * nose), (0.0085, 0.0070, 0.0095)), 0.006)              # крила носа
    d = smin(d, cap(q, (0, 1.5885, 0.0965), (0.017, 1.5865, 0.088), 0.0050, 0.0030), 0.004)                 # губи
    d = smin(d, cap(q, (0, 1.5785, 0.0955), (0.015, 1.5800, 0.087), 0.0058, 0.0032), 0.004)
    d = smax(d, -cap(q, (0, 1.5838, 0.1030), (0.021, 1.5832, 0.0900), 0.0016, 0.0012), 0.003)               # між ними
    d = smin(d, ell(q, (0.030, 1.6465, 0.0765), (0.0165, 0.0112, 0.0150)), 0.005)            # повіки
    eye = ell(q, (0.030, 1.6465, 0.0770), (0.0118, 0.0118, 0.0118))
    d = smax(d, -cap(q, (0.0195, 1.6455, 0.0930), (0.0410, 1.6470, 0.0850), 0.0040, 0.0034), 0.002)            # розріз ока
    ear = smax(ell(q, (0.076 * w, 1.640, -0.008), (0.009, 0.031, 0.019)), -ell(q, (0.086 * w, 1.642, -0.004), (0.007, 0.018, 0.010)), 0.005)
    d = smin(d, ear, 0.006)
    d = smin(d, cap(q, (0, 1.46, -0.022), (0, 1.60, -0.010), 0.055, 0.050), 0.022)  # шия
    d = smin(d, cap(q, (0.050, 1.580, -0.022), (0.012, 1.500, 0.022), 0.009, 0.009), 0.020)
    if o["beard"]:
        d = smin(d, ell(q, (0, 1.556 - 0.018 * o["beard"], 0.072), (0.030, 0.026 + 0.022 * o["beard"], 0.022)), 0.012)
        d = smin(d, cap(q, (0.004, 1.5965, 0.1010), (0.030, 1.5880, 0.0850), 0.0058, 0.0035), 0.004)
    return np.minimum(d, eye), eye


def paint(v, o):
    q = v.copy(); q[:, 0] = np.abs(q[:, 0])
    c = np.tile(np.array(o["skin"]), (len(v), 1))
    def on(mask, col, k=1.0):
        m = np.clip(mask, 0, 1)[:, None] * k
        c[:] = c * (1 - m) + np.array(col) * m
    soft = lambda d, w: np.clip(0.5 - d / w, 0, 1)
    on(soft(ell(q, (0.046, 1.612, 0.075), (0.024, 0.020, 0.024)), 0.02), [0.72, 0.36, 0.27], 0.25)     # щоки
    on(soft(ell(q, (0, 1.608, 0.112), (0.014, 0.012, 0.014)), 0.01), [0.72, 0.36, 0.27], 0.5)          # кінчик носа
    on(soft(ell(q, (0, 1.5835, 0.095), (0.020, 0.0085, 0.012)), 0.004), [0.58, 0.27, 0.22], 0.8)
    on(soft(cap(q, (0.010, 1.6655, 0.097), (0.046, 1.6670, 0.078), 0.0045, 0.0028), 0.004), o["hair"], 0.85)
    hairline = 1.722 - 0.10 * np.clip((0.055 - q[:, 2]) / 0.09, 0, 1) - 0.25 * np.maximum(0, q[:, 0] - 0.045)
    hairline = np.maximum(hairline, 1.575) + o["bald"]
    on(np.clip((q[:, 1] - hairline) / 0.006, 0, 1) * (np.abs(q[:, 0]) < 0.0745 * o["w"]), o["hair"])
    if o["beard"]:
        on(soft(ell(q, (0, 1.548 - 0.018 * o["beard"], 0.066), (0.050, 0.042 + 0.020 * o["beard"], 0.045)), 0.008), o["hair"], 0.95)
        on(soft(cap(q, (0.004, 1.5965, 0.1010), (0.030, 1.5880, 0.0850), 0.0070, 0.0045), 0.002), o["hair"], 0.95)
        on(soft(ell(q, (0, 1.5815, 0.0975), (0.014, 0.0050, 0.008)), 0.002), [0.58, 0.27, 0.22], 0.9)
    e = ell(q, (0.030, 1.6465, 0.0770), (0.0118,) * 3)
    ball = e < 0.0008
    c[ball] = [0.86, 0.83, 0.78]
    r = np.hypot(q[:, 0] - 0.030, q[:, 1] - 1.6465)
    c[ball & (q[:, 2] > 0.082) & (r < 0.0056)] = o["iris"]
    c[ball & (q[:, 2] > 0.082) & (r < 0.0024)] = [0.03, 0.03, 0.03]
    return c


def lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def glb(path, v, n, c, f):
    v, n, c, f = v.astype("<f4"), n.astype("<f4"), np.c_[lin(c), np.ones(len(c))].astype("<f4"), f.astype("<u4").ravel()
    parts, views, off = [v.tobytes(), n.tobytes(), c.tobytes(), f.tobytes()], [], 0
    for i, b in enumerate(parts):
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(b), "target": 34963 if i == 3 else 34962}); off += len(b)
    acc = [{"bufferView": 0, "componentType": 5126, "count": len(v), "type": "VEC3", "min": v.min(0).tolist(), "max": v.max(0).tolist()},
           {"bufferView": 1, "componentType": 5126, "count": len(v), "type": "VEC3"}, {"bufferView": 2, "componentType": 5126, "count": len(v), "type": "VEC4"},
           {"bufferView": 3, "componentType": 5125, "count": len(f), "type": "SCALAR"}]
    j = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "head"}], "materials": [{"pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.8}}],
         "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2}, "indices": 3, "material": 0}]}], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": off}]}
    t = json.dumps(j).encode(); t += b" " * (-len(t) % 4); b = b"".join(parts)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(b)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(b), b"BIN\0") + b)


FACES = [      # молодий, горбоносий, огрядний, старий бородань
    dict(w=0.97, jaw=0.95, nose=0.6, cheek=0.9, brow=0.8, beard=0, bald=0.0, skin=[0.80, 0.60, 0.47], hair=[0.30, 0.19, 0.10], iris=[0.28, 0.36, 0.42]),
    dict(w=0.94, jaw=0.90, nose=1.6, cheek=1.2, brow=1.1, beard=0.4, bald=0.005, skin=[0.70, 0.48, 0.35], hair=[0.10, 0.07, 0.05], iris=[0.24, 0.14, 0.07]),
    dict(w=1.09, jaw=1.35, nose=1.0, cheek=1.3, brow=1.0, beard=0, bald=0.022, skin=[0.82, 0.57, 0.46], hair=[0.46, 0.30, 0.16], iris=[0.33, 0.38, 0.30]),
    dict(w=1.00, jaw=1.05, nose=1.2, cheek=1.1, brow=1.35, beard=1.6, bald=0.012, skin=[0.72, 0.51, 0.40], hair=[0.52, 0.49, 0.45], iris=[0.30, 0.34, 0.36]),
]

if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    ax = [np.arange(LO[i], HI[i], STEP) for i in range(3)]
    p = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    for i, o in enumerate(FACES, 1):
        d, _ = head(p, o)
        d = np.maximum(d, 1.4965 - p[..., 1])        # зріз шиї: далі комір
        v, f, n, _ = measure.marching_cubes(d, 0.0, spacing=(STEP,) * 3)
        v = v + LO
        a = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        if (a * n[f[:, 0]]).sum() < 0: f = f[:, ::-1]
        if (n * (v - v.mean(0))).sum() < 0: n, f = -n, f[:, ::-1]
        glb(f"{out}/head_start_{i}.glb", v, n, paint(v, o), f)
        print(f"head_start_{i}.glb: трикутників {len(f)}")
