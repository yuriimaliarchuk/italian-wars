#!/usr/bin/env python3
"""Знімає рухи з двох чужих коней і переносить на нашого: лише криві (нахил тулуба, шия, хвіст, де копито), моделі свої.
  крок, легкий галоп, дибки — Warhorse Lite (Literock Studios; самого файлу в сховище не кладемо, ліцензія забороняє його роздавати);
  повний галоп і хвицання — Animated Animal Pack (Quaternius).
Запуск: python3 tools/bake_horse.py <godot> <Warhorse_Lite.glb> <Horse.fbx>   → assets/anim/horse.res, shaders/horse_clips.gdshaderinc
Рядки текстури: крок 0–31, легкий галоп 32–63, галоп 64–95, дибки 96–127, хвицання 128–159. Стовпці: тулуб, шия-голова-хвіст, чотири ноги.
Нога алюру — у власній фазі: рядки 0–15 копито на землі, 16–31 у повітрі; тож шейдер сам підганяє довжину опори до швидкості, і копита не ковзають."""
import json, subprocess, sys, os, tempfile
import numpy as np
G, WAR, QUA = sys.argv[1:4]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TMP = tempfile.mkdtemp(); J = TMP + "/h.json"
def godot(*a): subprocess.run([G, "--headless", "--path", ROOT, "-s", "tools/horse_dump.gd", "--", *a], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
godot(os.path.abspath(WAR), os.path.abspath(QUA), J)
d = json.load(open(J))
CF = {"w": dict(k=1.28 / 1.29, back="pelvis", fore="spine_03", n0="neck_01", n1="head", t0="tail_01", t1="tail_03", legs=["finger_R", "finger_L", "toe_R", "toe_L"]),
      "q": dict(k=1.28 / 2.9, back="Back", fore="Torso3", n0="Neck1", n1="Head", t0="Tail2", t1="Tail5", legs=["FF.R", "FF.L", "FFB.R", "FFB.L"])}
wrap = lambda a: (a + np.pi) % (2 * np.pi) - np.pi
ang = lambda v: np.arctan2(v[..., 2], v[..., 1])

def feats(src, clip):
    o, c = d[src], CF[src]; ix = {n: i for i, n in enumerate(o["names"])}; k = c["k"]
    F = np.array(o["clips"][clip]["fr"]); R = np.array(o["rest"]) * k; P = F[..., :3] * k; A = F[..., 3]
    g = lambda n: P[:, ix[n]]; r = lambda n: R[ix[n]]
    tv, tr = g(c["fore"]) - g(c["back"]), r(c["fore"]) - r(c["back"])
    pit = -(np.arctan2(tv[:, 1], tv[:, 2]) - np.arctan2(tr[1], tr[2]))
    m0 = (r(c["fore"]) + r(c["back"])) / 2; mid = (g(c["fore"]) + g(c["back"])) / 2
    # зсув тої точки, довкола якої обертає наш шейдер: (0, 1.20, 0)
    v = np.array([1.20 - m0[1], -m0[2]]); my = mid[:, 1] + v[0] * np.cos(pit) - v[1] * np.sin(pit) - 1.20; mz = mid[:, 2] + v[0] * np.sin(pit) + v[1] * np.cos(pit)
    nk = wrap(ang(g(c["n1"]) - g(c["n0"])) - ang(r(c["n1"]) - r(c["n0"]))) - pit
    hd = wrap(A[:, ix[c["n1"]]]) - nk - pit
    tl = wrap(ang(g(c["t1"]) - g(c["t0"])) - ang(r(c["t1"]) - r(c["t0"]))) - pit
    legs = [np.c_[(g(l) - r(l))[:, [2, 1]], np.unwrap(wrap(A[:, ix[l]]))] for l in c["legs"]]
    return np.c_[pit, my, mz], np.c_[nk, hd, tl], legs

def at(a, u, loop):
    n = len(a) - 1; x = (np.asarray(u) % 1.0 if loop else np.clip(u, 0, 1)) * n; i = np.minimum(np.floor(x).astype(int), n - 1); f = (x - i)[:, None]
    return a[i] * (1 - f) + a[i + 1] * f

rows, info = [], []
for name, src, clip in [("walk", "w", "walk_loop"), ("canter", "w", "canter_loop"), ("gallop", "q", "Gallop")]:
    tr, nk, legs = feats(src, clip); N = 480; u = np.arange(N) / N; st = []
    for l in legs:
        s = at(l, u, True); low = s[:, 1] - np.sort(s[:, 1])[N // 12]; dz = (np.roll(s[:, 0], -4) - np.roll(s[:, 0], 4)) * N / 8
        on = (low < 0.055) & (dz < -1.0); best = (0, 0); i = 0
        q = np.r_[on, on]
        while i < 2 * N:
            j = i
            while j < 2 * N and q[j]: j += 1
            if j - i > best[1] - best[0] and i < N: best = (i, j)
            i = j + 1
        st.append((best[0] / N, (best[1] - best[0]) / N, low.min() + s[:, 1].min()))
    t0 = st[2][0]; g0 = [x[1] for x in st]; block = np.zeros((32, 6, 3))
    block[:, 0] = at(tr, np.arange(32) / 32 + t0, True); block[:, 1] = at(nk, np.arange(32) / 32 + t0, True)
    sw = []
    for i, l in enumerate(legs):
        a, g, _ = st[i]; s = at(l, u, True); base = np.sort(s[:, 1])[N // 12]
        loc = np.r_[np.arange(16) / 16 * g, g + np.arange(16) / 16 * (1 - g)] + a
        b = at(l, loc, True); b[:, 1] = np.maximum(0, b[:, 1] - base); b[:, 2] = b[:, 2] - np.round(np.median(b[4:12, 2]) / (2 * np.pi)) * 2 * np.pi
        z0, z1 = b[0, 0], b[16, 0]; b[:17, 0] = z0 + (z1 - z0) * np.arange(17) / 16      # опора — рівним ходом
        b[1:14, 1] = 0.0
        sw.append(z0 - z1); block[:, 2 + i] = b
    off = [(x[0] - t0) % 1.0 for x in st]
    rows += block.tolist(); info.append((name, off, g0, sw)); print(name, "дотик", np.round(off, 2), "опора", np.round(g0, 2), "мах", np.round(sw, 2))
for name, src, clip in [("rear", "w", "rear"), ("kick", "q", "Attack_Kick")]:
    tr, nk, legs = feats(src, clip); u = np.linspace(0, 1, 32); block = np.zeros((32, 6, 3))
    for i, a in enumerate([tr, nk] + legs): block[:, i] = at(a, u, False)
    e = np.minimum(1, np.minimum(np.arange(32), 31 - np.arange(32)) / 3.0)[:, None, None]; rows += (block * e).tolist()
json.dump(rows, open(TMP + "/rows.json", "w")); godot("--save", TMP + "/rows.json")
with open(ROOT + "/shaders/horse_clips.gdshaderinc", "w") as f:
    f.write("// Пише tools/bake_horse.py, руками не правити. Коли котра нога торкається землі, яку частку кроку стоїть, на скільки метрів її проносить.\n")
    v = lambda a: "vec4(%s)" % ", ".join("%.3f" % x for x in a)
    for k, name in enumerate(["OFF", "ON", "SWEEP"]): f.write("const vec4 H_%s[3] = { %s };\n" % (name, ", ".join(v(q[k + 1]) for q in info)))
