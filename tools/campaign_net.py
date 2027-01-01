#!/usr/bin/env python3
"""Сітка вільного руху: python3 tools/campaign_net.py italy (після campaign_map.py й campaign_relief.py).
data/campaigns/<ключ>_net.json: nodes — [x, y, рід] (0 рівнина, 1 горби, 2 гори); перші — міста, у тому ж порядку, що в сценарії;
edges — [а, б, рід дороги, ціна]; tris — трикутники землі, ними гра малює, куди дійде армія.
Дорога — найдешевша, поле дорожче, гори ще дорожче, круті гори без дороги непрохідні, вода теж. Ціни — "road" у файлі сценарію, за відрізок STEP."""
import json, math, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.interpolate import splprep, splev
from scipy.spatial import Delaunay, cKDTree
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
KEY = sys.argv[1]
def scenario(key):
    d = json.load(open(R + "/data/campaigns/%s.json" % key, encoding="utf8"))
    return {**scenario(d["base"]), **d} if "base" in d else d
D = scenario(KEY); L = D["land"]
STEP = float(L.get("step", 28)); FAR = float(L.get("far", 1e9))          # густина сітки; далі FAR від міст ходити нема чого
A = R + "/assets/campaign/" + L["art"]
X0, Y0, WW, HH = L["world"]
rel = np.asarray(Image.open(A + "relief.png"), float); high = nd.gaussian_filter((rel[..., 0] * 256 + rel[..., 1]) / 65535, 4)
zones = np.asarray(Image.open(A + "zones.png")); land = zones[..., 2] > 127
slope = np.asarray(Image.open(A + "slope.png"), float)[..., 2] / 255
S = land.shape[1] / WW
lake = nd.binary_opening((slope > .5) & land, iterations=5)
land = nd.binary_erosion(land, iterations=int(5 * S)) & ~lake
def at(a, p, s=S): return a[min(a.shape[0] - 1, max(0, int((p[1] - Y0) * s))), min(a.shape[1] - 1, max(0, int((p[0] - X0) * s)))]
def height(p): return at(high, p, high.shape[1] / WW)
wall = nd.gaussian_filter((rel[..., 0] * 256 + rel[..., 1]) / 65535, 22 * high.shape[1] / WW)      # громада гір, а не окремий схил
soft = L.get("soft", [9e9] * 4)                 # прямокутник, де гори прохідні: Апенніни
def shut(p): return at(wall, p, high.shape[1] / WW) > .13 and not (soft[0] < p[0] < soft[2] and soft[1] < p[1] < soft[3])
def along(a, b, n=9): return [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for t in np.linspace(0, 1, n)]
towns = [(float(t["x"]), float(t["y"])) for t in D["towns"]]
idx = {t["id"]: i for i, t in enumerate(D["towns"])}
nodes = list(towns); roads = {}
def bend(i, r):               # та сама дуга, що й bend() у campaign_map.gd
    a, b = np.array(towns[idx[r["a"]]]), np.array(towns[idx[r["b"]]]); d = b - a
    c = (a + b) / 2 + np.array([-d[1], d[0]]) * math.sin(i * 2.4 + .6) * (.16 if r.get("kind") in ("pass", "hill") else .08)
    t = np.linspace(0, 1, 60)[:, None]; return (1 - t) ** 2 * a + 2 * t * (1 - t) * c + t * t * b
def node(p, near):
    q = np.hypot(*(np.array(nodes) - p).T); k = int(q.argmin())
    if q[k] < near: return k
    nodes.append((float(p[0]), float(p[1]))); return len(nodes) - 1
for i, r in enumerate(D["roads"]):
    q = bend(i, r); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))]); n = max(1, round(s[-1] / STEP)); was = idx[r["a"]]
    for k in range(1, n + 1):
        p = [np.interp(s[-1] * k / n, s, q[:, j]) for j in (0, 1)]; now = idx[r["b"]] if k == n else node(p, 11)
        if now != was: roads[tuple(sorted((was, now)))] = r.get("kind", "")
        was = now
row = 0; tree = cKDTree(nodes); extra = []
y = Y0 + 70
while y < Y0 + HH - 110:
    x = X0 + 250 + (STEP / 2 if row % 2 else 0)
    while x < X0 + WW - 130:
        p = (x, y)
        if at(land, p) and np.hypot(*(np.array(towns) - p).T).min() < FAR and tree.query(p)[0] > 17 * STEP / 28 and height(p) < .42 and not shut(p): extra.append(p)
        x += STEP
    y += STEP * .87; row += 1
nodes += extra; P = np.array(nodes)
rivers = []
for l in [r[1:] for r in D["rivers"]] + L.get("fords", []):
    q = np.array(l, float); t, _ = splprep(q.T, s=0, k=min(3, len(q) - 1)); rivers.append(np.array(splev(np.linspace(0, 1, 80), t)).T)
def cross(a, b):
    for q in rivers:
        p, r = q[:-1], q[1:]; o = lambda u, v, w: (v[..., 0] - u[..., 0]) * (w[..., 1] - u[..., 1]) - (v[..., 1] - u[..., 1]) * (w[..., 0] - u[..., 0])
        a_, b_ = np.broadcast_to(a, p.shape), np.broadcast_to(b, p.shape)
        if ((o(p, r, a_) * o(p, r, b_) < 0) & (o(a_, b_, p) * o(a_, b_, r) < 0)).any(): return True
    return False
cost = {k: int(v["cost"]) for k, v in D["road"].items()}
tri = Delaunay(P); edges = {}; good = []
def edge(i, j):
    k = (min(i, j), max(i, j))
    if k in edges: return edges[k] is not None
    a, b = P[i], P[j]; far = np.hypot(*(a - b)); kind = None
    if k in roads:
        kind = {"pass": "pass"}.get(roads[k], "")
        if roads[k] == "hill": kind = "plain"          # гірська дорога — як рівне поле
    elif far < STEP * 1.9 and all(at(land, p) for p in along(a, b)):
        h = max(height(p) for p in along(a, b))
        kind = None if h > .34 or shut((a + b) / 2) else "hill" if h > .10 else "plain"
    if kind is not None and kind != "pass" and cross(a, b):
        add = 2 if kind == "" else 4; edges[k] = ["river", max(1, round(cost[kind] * far / STEP)) + add]; return True
    edges[k] = None if kind is None else [kind, max(1, round(cost[kind] * far / STEP))]
    return kind is not None
for t in tri.simplices:
    if all([edge(int(t[a]), int(t[b])) for a, b in ((0, 1), (1, 2), (0, 2))]): good.append([int(x) for x in t])
for i, j in roads: edge(i, j)
live = {k: v for k, v in edges.items() if v}
to = {}
for i, j in live: to.setdefault(i, []).append(j); to.setdefault(j, []).append(i)
root = idx[D["goal"]["towns"][0]]; seen = {root}; q = [root]
while q:
    for j in to.get(q.pop(), []):
        if j not in seen: seen.add(j); q.append(j)
lost = [D["towns"][i]["name"] for i in range(len(towns)) if i not in seen]; assert not lost, lost
keep = [i for i in range(len(nodes)) if i in seen]; new = {o: n for n, o in enumerate(keep)}
kind = lambda p: 2 if height(p) > .22 else 1 if height(p) > .08 else 0
out = {"nodes": [[round(P[i][0]), round(P[i][1]), kind(P[i])] for i in keep], "edges": [[new[i], new[j], *v] for (i, j), v in live.items() if i in seen], "tris": [[new[x] for x in t] for t in good if t[0] in seen]}
json.dump(out, open(R + "/data/campaigns/%s_net.json" % KEY, "w"), separators=(",", ":"))
print("вузлів %d, доріг %d, трикутників %d" % tuple(len(out[k]) for k in ("nodes", "edges", "tris")), {k: sum(e[2] == k for e in out["edges"]) for k in cost})
# скільки ходів між головними містами
import heapq
adj = {}
for a, b, k, c in out["edges"]: adj.setdefault(a, []).append((b, c)); adj.setdefault(b, []).append((a, c))
def way(a, b):
    d = {idx[a]: 0}; h = [(0, idx[a])]
    while h:
        v, i = heapq.heappop(h)
        if i == idx[b]: return v
        for j, c in adj[i]:
            if v + c < d.get(j, 1e9): d[j] = v + c; heapq.heappush(h, (v + c, j))
PAIRS = D["land"].get("pairs") or (("nitstsa", "milan"), ("hrenobl", "milan"), ("trento", "milan"), ("bolonia", "milan"), ("mantuia", "milan"), ("venetsiia", "milan"), ("rym", "bolonia"), ("rym", "milan"), ("milan", "paviia"), ("rym", "neapol"), ("neapol", "bari"), ("neapol", "messina"), ("messina", "palermo"), ("henuia", "florentsiia"))
for a, b in PAIRS:
    c = way(a, b); print(a, b, c, "ходів %.1f" % (c / D["points"]))
im = Image.open("/tmp/relief_view.png") if os.path.exists("/tmp/relief_view.png") else Image.open(A + "land.webp")
from PIL import ImageDraw
im = im.convert("RGB"); d = ImageDraw.Draw(im); f = lambda i: ((out["nodes"][i][0] - X0) * S, (out["nodes"][i][1] - Y0) * S)
for a, b, k, c in out["edges"]: d.line([f(a), f(b)], fill={"": (255, 240, 160), "plain": (90, 90, 40), "hill": (150, 80, 40), "river": (40, 90, 255), "pass": (230, 30, 30)}[k], width=5 if k in ("", "pass", "river") else 1)
im.save("/tmp/net.png")
