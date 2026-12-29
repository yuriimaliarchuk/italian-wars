#!/usr/bin/env python3
"""Малює стратегічну карту з data/campaigns/milan.json: python3 tools/campaign_map.py
assets/campaign/land.webp    — рельєф, поля, гаї, річки, озера, море (папір і акварель)
assets/campaign/zones.png    — червоний: чия земля (номер міста × 8), зелений: висота (для зимового снігу), синій: суходіл
assets/campaign/pieces.png   — міста чотирьох розмірів, табір облоги, корабель, роза вітрів; клітинка 256
Гори, узбережжя й озера — справжні обриси за широтою й довготою, дрібниця — шум з одного зерна, тож малюнок щоразу той самий."""
import json, math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = R + "/assets/campaign/"
D = json.load(open(R + "/data/campaigns/milan.json", encoding="utf8"))
X0, Y0, X1, Y1 = -330, -80, 1710, 920        # скільки світу намальовано; те саме — WORLD у campaign_map.gd
S = 1.6
W, H = int((X1 - X0) * S), int((Y1 - Y0) * S)
rng = np.random.default_rng(7)


def ll(la, lo): return ((lo - 5.55) * .71 * 255 + 26, (46.42 - la) * 255 + 20)
def px(p): return ((p[0] - X0) * S, (p[1] - Y0) * S)
def geo(l): return [px(ll(*p)) for p in l]


def noise(cell, oct=4, ridge=False):
    out = np.zeros((H, W)); amp = 1.0; tot = 0
    for _ in range(oct):
        c = cell * S
        g = rng.random((int(H / c) + 4, int(W / c) + 4))
        yy, xx = np.mgrid[0:H, 0:W]
        n = nd.map_coordinates(g, [yy / c + 1, xx / c + 1], order=3, mode="nearest") if c > 3 else rng.random((H, W))
        if ridge: n = 1 - np.abs(np.clip(n, 0, 1) * 2 - 1)
        out += n * amp; tot += amp; amp *= .5; cell /= 2
    return out / tot


def mask(poly, blur=0):
    im = Image.new("L", (W, H)); ImageDraw.Draw(im).polygon(poly, fill=255)
    return np.asarray(im) > 127


def curve(pts, wob=0.0, step=5, seed=1):
    """Плавна лінія через точки, з дрібними звивинами."""
    from scipy.interpolate import splprep, splev
    p = np.array(pts, float); k = min(3, len(p) - 1)
    tck, _ = splprep(p.T, s=0, k=k)
    n = max(8, int(np.hypot(*np.diff(p, axis=0).T).sum() / step))
    q = np.array(splev(np.linspace(0, 1, n), tck)).T
    if wob:
        r = np.random.default_rng(seed)
        w = nd.gaussian_filter1d(r.standard_normal((n, 2)), 3, axis=0) * 3.2 * wob * S
        w *= np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / 5)[:, None]
        q += w
    return q


# ---- обриси ----
liguria = [(43.33, 3.4), (43.4, 4.6), (43.4, 5.0), (43.28, 5.35), (43.1, 5.9), (43.02, 6.15), (43.12, 6.4), (43.27, 6.68), (43.42, 6.77), (43.55, 7.02), (43.58, 7.13), (43.68, 7.28), (43.73, 7.42), (43.79, 7.6), (43.82, 7.8), (43.89, 8.05),
           (44.03, 8.22), (44.2, 8.44), (44.32, 8.55), (44.38, 8.75), (44.37, 8.95), (44.33, 9.12), (44.29, 9.2), (44.32, 9.33), (44.23, 9.45), (44.12, 9.7), (44.04, 9.84), (44.09, 9.92), (44.05, 10.05), (43.93, 10.2), (43.7, 10.27), (43.5, 10.33), (43.3, 10.5), (43.0, 10.53), (42.6, 10.8)]
adria = [(46.0, 14.2), (45.72, 13.6), (45.66, 13.1), (45.55, 12.75), (45.43, 12.38), (45.2, 12.3), (45.05, 12.42), (44.95, 12.52), (44.78, 12.4), (44.6, 12.28), (44.4, 12.33), (44.2, 12.42), (44.05, 12.6), (43.9, 12.95), (43.6, 13.5), (43.0, 14)]
shift = noise(26, 4) - .5; shift2 = noise(26, 4) - .5
yy, xx = np.mgrid[0:H, 0:W].astype(float)
def ragged(m, a): return nd.map_coordinates(m.astype(float), [yy + shift * a, xx + shift2 * a], order=1, mode="nearest") > .5
sea = mask(geo(liguria) + [(px((X1, 0))[0] * .62, H + 500), (-500, H + 500)]) | mask(geo(adria) + [(W + 900, H), (W + 900, 0)])
sea = ragged(sea, 13 * S)
plain = mask(geo([(44.40, 7.55), (44.64, 7.42), (45.07, 7.42), (45.30, 7.62), (45.47, 7.85), (45.57, 8.1), (45.70, 8.5), (45.80, 8.85), (45.79, 9.1), (45.72, 9.5), (45.69, 9.85), (45.60, 10.2), (45.50, 10.6), (45.50, 11.0), (45.68, 11.5), (45.85, 12.0), (46.05, 12.8), (45.9, 14.5),
             (44.1, 14.5), (44.02, 12.4), (44.20, 12.0), (44.42, 11.3), (44.60, 10.7), (44.72, 10.2), (44.88, 9.6), (44.98, 9.1), (44.76, 8.8), (44.68, 8.5), (44.80, 8.1), (44.62, 7.95), (44.38, 7.85)]))
plain = ragged(plain, 16 * S)
towns = {t["id"]: px((t["x"], t["y"])) for t in D["towns"]}


def road(i, r):
    """Та сама дуга, що й bend() у campaign_map.gd."""
    a, b = np.array(towns[r["a"]]), np.array(towns[r["b"]]); d = b - a
    c = (a + b) / 2 + np.array([-d[1], d[0]]) * math.sin(i * 2.4 + 0.6) * (.16 if r.get("kind") in ("pass", "hill") else .08)
    t = np.linspace(0, 1, 24)[:, None]
    return (1 - t) ** 2 * a + 2 * t * (1 - t) * c + t * t * b


# ---- висота ----
dp = nd.distance_transform_edt(~plain) / S
ds = nd.distance_transform_edt(~sea) / S
base = (1 - np.exp(-dp / 42)) * (1 - np.exp(-ds / 26))
lon = (xx / S + X0 - 26) / (.71 * 255) + 5.55; lat = 46.42 - (yy / S + Y0 - 20) / 255
def step(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
alps = step(44.15, 44.75, lat + (7.6 - lon) * .35) * step(4.7, 6.9, lon + (noise(110, 3) - .5) * 2.6)        # Альпи високі, Апенніни нижчі, Прованс і Тоскана — горби
apen = np.maximum(.55 * (1 - step(20, 120, np.abs(dp - 45))) + .22, .22)
strength = np.maximum(alps, np.where(lon > 7.9, apen, .32))
ways = Image.new("L", (W, H), 255); dr = ImageDraw.Draw(ways)
for i, r in enumerate(D["roads"]): dr.line([tuple(p) for p in road(i, r)], fill=0, width=3)
dr2 = nd.distance_transform_edt(np.asarray(ways) > 0) / S
dt = np.min([np.hypot(xx - x, yy - y) for x, y in towns.values()], axis=0) / S
valley = (.45 + .55 * step(4, 30, dr2)) * (.12 + .88 * step(14, 46, dt))
rid = noise(74, 6, True) ** 1.5
h = base * strength * (.22 + 1.35 * rid) * valley
h += .015 * noise(40, 3) + .045 * step(.15, .6, noise(60, 2)) * (dp < 1) * .3
h[sea] = 0
# ---- кольори ----
def rgb(s): return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)
def mix(a, b, t): return a + (b - a) * t[..., None]
c = np.zeros((H, W, 3)) + rgb("#d9cc93")
n1, n2, n3 = noise(90, 4), noise(22, 3), noise(5, 2)
c = mix(c, rgb("#b9bd7c"), step(.38, .66, n1) * .75)
c = mix(c, rgb("#e6d6a2"), step(.52, .7, n2) * .6)
# клапті полів на рівнині
from scipy.spatial import cKDTree
seeds = rng.random((5200, 2)) * [W, H]
q = np.stack([xx * .92 + yy * .3 + shift * 20, yy * 1.35 - xx * .2 + shift2 * 20], -1)
dd, ii = cKDTree(np.stack([seeds[:, 0] * .92 + seeds[:, 1] * .3, seeds[:, 1] * 1.35 - seeds[:, 0] * .2], -1)).query(q, k=2)
tone = rng.random(5200)[ii[..., 0]]
farm = (1 - step(0, 14, dp)) * (1 - step(.10, .2, h)) * step(.36, .52, noise(60, 3))
pal = np.array([rgb(k) for k in ("#c9c07e", "#aab56f", "#dcc887", "#bdb573", "#cfae6c")])
c = mix(c, pal[(tone * 5).astype(int)], farm * .62)
c = mix(c, rgb("#8c8a52"), farm * (1 - step(.4, 1.7, dd[..., 1] - dd[..., 0])) * .42)
c = mix(c, rgb("#a3a267"), step(.05, .17, h) * .75)
c = mix(c, rgb("#8d8a5c"), step(.14, .30, h) * .7)
c = mix(c, rgb("#a18e6f"), step(.28, .50, h) * .8)
c = mix(c, rgb("#b7a78c"), step(.45, .66, h) * .85)
# світло з північного заходу, велике й дрібне
def shade(z, k):
    gy, gx = np.gradient(nd.gaussian_filter(z, k * S)); g = 52 * S
    nx, ny = -gx * g, -gy * g; l = np.sqrt(nx * nx + ny * ny + 1)
    return (-.62 * nx - .58 * ny + .53) / l / .53
sh = .55 * shade(h, 1.1) + .45 * shade(h, 3.2)
snow = step(.66, .84, h + (n3 - .5) * .1 + (sh - 1) * .05)
c = mix(c, rgb("#f3efe4"), snow * .93)
lit = np.clip(sh, .12, 1.9)
c = np.where((lit < 1)[..., None], c * (1 - (1 - lit[..., None]) * np.array([.60, .60, .50])), c + (rgb("#fff3d2") - c) * (np.clip(lit - 1, 0, 1) * .42)[..., None])
# туш по крутих затінених схилах: штрихи, як на гравюрі
along = np.sin((xx * .8 - yy * .6) * 1.19 / S + n2 * 8)
c = mix(c, rgb("#4b3a28"), np.clip((.60 - sh) * 1.1, 0, 1) * step(.25, .8, along) * .34 * (h > .1))
# ---- вода ----
def paint(lines, width):      # маска води з м'яким краєм
    im = Image.new("L", (W * 2, H * 2)); d = ImageDraw.Draw(im)
    for q in lines:
        for k in range(len(q) - 1):
            w = width(q, k); d.line([tuple(q[k] * 2), tuple(q[k + 1] * 2)], fill=255, width=max(1, round(w * 2 * S)))
            e = w * S; d.ellipse([q[k][0] * 2 - e, q[k][1] * 2 - e, q[k][0] * 2 + e, q[k][1] * 2 + e], fill=255)
    return np.asarray(im.resize((W, H), Image.LANCZOS), float) / 255
def riv(l, seed): return curve(geo(l), .9, 5, seed)
po = curve([px(p) for p in D["rivers"][0][1:]] + geo([(44.96, 12.1), (44.96, 12.55)]), .55, 5, 3)
big = [po]
mid = [curve([px(p) for p in l[1:]] , .5, 5, 4 + i) for i, l in enumerate(D["rivers"][1:3])]
mid.append(curve([px(p) for p in D["rivers"][3][1:]] + geo([(45.15, 12.3)]), .5, 5, 9))
small = [riv(l, 20 + i) for i, l in enumerate([
    [(44.15, 7.75), (44.55, 7.85), (44.78, 8.05), (44.93, 8.35), (44.93, 8.62), (45.01, 8.80)], [(45.85, 7.95), (45.6, 8.25), (45.35, 8.42), (45.15, 8.55)], [(45.75, 7.2), (45.6, 7.75), (45.4, 7.85), (45.18, 7.92)], [(45.1, 6.9), (45.12, 7.3), (45.08, 7.72)],
    [(45.75, 10.0), (45.45, 9.95), (45.2, 10.25), (45.05, 10.65)], [(45.42, 10.72), (45.2, 10.78), (45.05, 10.95)], [(44.55, 9.3), (44.8, 9.45), (45.05, 9.6)], [(44.45, 9.8), (44.7, 10.1), (45.0, 10.35)], [(44.3, 10.5), (44.6, 10.75), (45.0, 11.15)], [(44.15, 11.2), (44.5, 11.2), (44.75, 11.6), (44.62, 12.1)],
    [(43.75, 11.7), (43.77, 11.2), (43.68, 10.7), (43.68, 10.28)], [(45.55, 6.6), (45.3, 6.05), (45.18, 5.7), (45.05, 5.2), (45.0, 4.85)], [(44.9, 6.65), (44.55, 6.45), (44.3, 5.95), (43.85, 5.4), (43.92, 4.8)], [(46.5, 5.0), (45.75, 4.84), (45.0, 4.83), (44.2, 4.7), (43.4, 4.7)], [(44.2, 6.85), (43.95, 7.1), (43.66, 7.2)], [(46.2, 11.9), (45.8, 11.75), (45.45, 11.95), (45.42, 12.3)]])]
rivw = np.maximum.reduce([paint(big, lambda q, k: 1.7 + 2.1 * k / len(q)), paint(mid, lambda q, k: 1.2 + 1.1 * k / len(q)), paint(small, lambda q, k: .7 + .9 * k / len(q))])
lakes = [([(46.17, 8.80), (46.0, 8.70), (45.93, 8.55), (45.75, 8.60)], 4.5), ([(46.17, 9.40), (46.03, 9.28), (45.98, 9.22), (45.90, 9.13)], 3.8), ([(45.98, 9.24), (45.86, 9.39)], 3), ([(45.88, 10.85), (45.70, 10.72), (45.58, 10.66), (45.47, 10.68)], 7.5), ([(45.80, 10.06), (45.67, 9.96)], 3.2),
         ([(46.40, 6.90), (46.48, 6.55), (46.36, 6.25), (46.21, 6.15)], 8), ([(45.97, 8.97), (45.93, 8.90)], 2.6)]
lak = paint([curve(geo(l), .5, 3, 60 + i) for i, (l, w) in enumerate(lakes)], lambda q, k: 0)
lak = np.maximum.reduce([paint([curve(geo(l), .5, 3, 60 + i)], lambda q, k, w=w: w * (.55 + .75 * k / len(q))) for i, (l, w) in enumerate(lakes)])
bank = np.clip(nd.gaussian_filter(np.maximum(rivw, lak), 1.6 * S) * 1.4, 0, 1)
c = mix(c, rgb("#6f6a42"), bank * .35)
c = mix(c, rgb("#6d97a0"), np.clip(rivw * .95, 0, 1) * (~sea))
c = mix(c, rgb("#5f8d9a"), lak)
# море: глибина й лінії вздовж берега, що рідшають, як на друкованих картах
deep = nd.distance_transform_edt(sea) / S
sc = mix(np.zeros((H, W, 3)) + rgb("#9cc0bd"), rgb("#5b8a98"), step(0, 95, deep)); sc = mix(sc, rgb("#47717f"), step(90, 330, deep))
sc += ((n2 - .5) * 16 + (n1 - .5) * 18)[..., None]
ph = np.sqrt(np.maximum(0, deep + n2 * 3)) * 1.75
sc = mix(sc, rgb("#30545f"), step(.80, .97, np.cos(ph * 2 * np.pi / 1.9) * .5 + .5) * np.exp(-deep / 34) * .55)
c = np.where(sea[..., None], sc, c)
edge = np.exp(-(np.minimum(deep + (~sea) * 99, ds + sea * 99) / 1.0) ** 2)
c = mix(c, rgb("#3b2c1e"), np.clip(edge, 0, 1) * .85)
# ---- гаї й поодинокі дерева ----
im = Image.fromarray(np.clip(c, 0, 255).astype("uint8")).resize((W * 2, H * 2), Image.LANCZOS); d = ImageDraw.Draw(im, "RGBA")
wood = noise(48, 3); taken = np.minimum(dt - 24, dr2 - 5)
pts = []
for x, y in rng.random((52000, 2)) * [W - 1, H - 1]:
    i, j = int(y), int(x); z = h[i, j]
    want = 1.0 if wood[i, j] > (.60 if z < .06 else .50) and z < .36 else (.012 if z < .1 else 0)
    if sea[i, j] or taken[i, j] < 0 or bank[i, j] > .15 or rng.random() > want * .55: continue
    pts.append((y, x, z))
for y, x, z in sorted(pts):
    r = rng.uniform(1.7, 2.6) * S * 2 * .9; X, Y = x * 2, y * 2; g = rng.uniform(-9, 9)
    d.ellipse([X - r * .7, Y - r * .1, X + r * 1.7, Y + r * .75], fill=(50, 40, 20, 70))
    if z > .17:        # ялина
        d.polygon([(X - r * .8, Y + r * .4), (X, Y - r * 1.9), (X + r * .8, Y + r * .4)], fill=(int(74 + g), int(88 + g), 58, 255), outline=(45, 45, 28, 255))
        d.polygon([(X, Y - r * 1.9), (X + r * .8, Y + r * .4), (X + r * .1, Y + r * .4)], fill=(48, 60, 42, 150))
    else:
        d.ellipse([X - r, Y - r * 1.25, X + r, Y + r * .55], fill=(int(112 + g), int(124 + g), 66, 255), outline=(62, 62, 32, 255))
        d.ellipse([X - r * .7, Y - r * 1.05, X + r * .15, Y - r * .25], fill=(156, 164, 92, 150))
c = np.asarray(im.resize((W, H), Image.LANCZOS), float)
# папір: волокна, плями, темніші краї
c *= (1 + (noise(3, 2) - .5) * .07 + (noise(160, 3) - .5) * .16)[..., None]
c = mix(c, c * np.array([1.03, .985, .90]), np.ones((H, W)))
Image.fromarray(np.clip(c, 0, 255).astype("uint8")).save(OUT + "land.webp", quality=90, method=6)
# ---- чия земля ----
sites = [(px((t["x"], t["y"])), 31 if "gate" in t else i) for i, t in enumerate(D["towns"])]
ids = {t["id"]: i for i, t in enumerate(D["towns"])}
# сусіди, яких у грі нема: Савоя, Вале, Граубюнден, Ферара, Венеція, Тоскана — нічия земля; Дофіне, Прованс і Романья — продовження своїх
sites += [(px(p), 31) for p in [(215, 150), (330, 40), (480, 60), (330, 250), (820, 40), (930, 60), (240, 400), (1170, 420), (1010, 640), (900, 560), (1250, 250), (1400, 150), (1090, 640), (980, 760), (1240, 330)]]
sites += [(px(p), ids[k]) for p, k in [((-80, 330), "hrenobl"), ((-100, 60), "hrenobl"), ((60, 160), "hrenobl"), ((-40, 560), "ambren"), ((100, 640), "ambren"), ((180, 760), "ambren"), ((1190, 540), "bolonia"), ((1300, 640), "bolonia"), ((1090, -20), "trento"), ((1120, 60), "trento")]]
wa, wb = noise(120, 3) - .5, noise(120, 3) - .5
_, near = cKDTree(np.array([q[0] for q in sites])).query(np.stack([xx + wa * 120 * S, yy + wb * 120 * S], -1))
idx = np.array([q[1] for q in sites])[near]
zones = np.stack([idx * 8, np.clip(h / .8 * 255, 0, 255), (~sea) * 255], -1).astype("uint8")
Image.fromarray(zones).save(OUT + "zones.png", optimize=True)

# ================= фігурки =================
C, K = 256, 4
INK = (46, 32, 21, 255)
sheet = Image.new("RGBA", (C * 7, C))
class Pen:
    def __init__(s): s.im = Image.new("RGBA", (C * K, C * K)); s.d = ImageDraw.Draw(s.im)
    def poly(s, p, f, w=2.2):
        p = [(x * K, y * K) for x, y in p]; s.d.polygon(p, fill=f)
        if w: s.d.line(p + [p[0], p[1]], fill=INK, width=int(w * K), joint="curve")
    def line(s, p, w=2, f=INK): s.d.line([(x * K, y * K) for x, y in p], fill=f, width=int(w * K), joint="curve")
    def oval(s, x, y, a, b, f, w=0):
        s.d.ellipse([(x - a) * K, (y - b) * K, (x + a) * K, (y + b) * K], fill=f, outline=INK if w else None, width=int(w * K))
    def put(s, i): sheet.paste(s.im.resize((C, C), Image.LANCZOS), (C * i, 0))
WALL, SIDE = (238, 222, 184, 255), (196, 170, 126, 255)
ROOF, ROOF2 = (193, 98, 62, 255), (150, 68, 44, 255)
STONE, STONE2 = (216, 198, 160, 255), (164, 143, 108, 255)

def house(p, x, y, w, hh, dd=.55, roof=ROOF, roof2=ROOF2):
    e = w * dd; r = w * .5
    p.poly([(x + w, y), (x + w + e, y - e * .45), (x + w + e, y - e * .45 - hh), (x + w, y - hh)], SIDE)
    p.poly([(x, y), (x + w, y), (x + w, y - hh), (x + w / 2, y - hh - r), (x, y - hh)], WALL)
    p.poly([(x + w + 1.5, y - hh + 1), (x + w + e + 1.5, y - e * .45 - hh + 1), (x + w / 2 + e, y - e * .45 - hh - r), (x + w / 2, y - hh - r)], roof2)
    p.poly([(x - 1.5, y - hh + 1), (x + w / 2, y - hh - r), (x + w / 2 + e, y - e * .45 - hh - r), (x + e * .5, y - e * .25 - hh + 1)][:2] + [(x + w / 2 + e * .1, y - hh - r)], roof, 1.4)
    if w > 13: p.poly([(x + w * .38, y), (x + w * .62, y), (x + w * .62, y - hh * .5), (x + w * .38, y - hh * .5)], (92, 62, 40, 255), 0)

def tower(p, x, y, w, hh, cap=None, st=STONE):
    p.poly([(x, y), (x + w, y), (x + w, y - hh), (x, y - hh)], st)
    p.poly([(x + w * .62, y), (x + w, y), (x + w, y - hh), (x + w * .62, y - hh)], STONE2, 0); p.line([(x, y), (x + w, y), (x + w, y - hh), (x, y - hh), (x, y)], 2.2)
    if cap: p.poly([(x - 2.5, y - hh), (x + w / 2, y - hh - cap), (x + w + 2.5, y - hh)], ROOF); p.poly([(x + w / 2, y - hh - cap), (x + w + 2.5, y - hh), (x + w * .62, y - hh)], ROOF2, 1.2)
    else:
        q = w / 5
        for k in (0, 2, 4): p.poly([(x + k * q, y - hh), (x + (k + 1) * q, y - hh), (x + (k + 1) * q, y - hh - q * 1.3), (x + k * q, y - hh - q * 1.3)], st, 1.6)
    p.line([(x + w * .45, y - hh * .62), (x + w * .45, y - hh * .48)], 2.6)

def wall(p, a, b, hh):
    p.poly([a, b, (b[0], b[1] - hh), (a[0], a[1] - hh)], STONE)
    n = max(3, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 9))
    for k in range(n):
        t, u = (k + .15) / n, (k + .65) / n
        f = lambda t, z: (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - hh - z)
        p.poly([f(t, 0), f(u, 0), f(u, 5), f(t, 5)], STONE, 1.5)
def shadow(p, x, y, a, b):
    s = Image.new("RGBA", p.im.size); ImageDraw.Draw(s).ellipse([(x - a) * K, (y - b) * K, (x + a) * K, (y + b) * K], fill=(45, 30, 12, 120))
    p.im.alpha_composite(s.filter(ImageFilter.GaussianBlur(7 * K))); p.d = ImageDraw.Draw(p.im)
def church(p, x, y, k=1.0, dome=False):
    house(p, x, y, 24 * k, 26 * k, 1.1); tower(p, x - 13 * k, y, 13 * k, 52 * k, 20 * k)
    p.line([(x - 6.5 * k, y - 72 * k), (x - 6.5 * k, y - 82 * k)], 1.8); p.line([(x - 10 * k, y - 78 * k), (x - 3 * k, y - 78 * k)], 1.8)
# 0 — містечко: хати й дзвіниця
p = Pen(); shadow(p, 134, 176, 78, 26); house(p, 140, 142, 24, 17); house(p, 78, 150, 22, 16); church(p, 116, 164, 1.0); house(p, 62, 180, 26, 18); house(p, 158, 176, 26, 19); house(p, 112, 188, 24, 17); p.put(0)
# 1 — мале місто за муром
def city(p, x0, x1, y, hh, rows, extra):
    cx = (x0 + x1) / 2; back = y - (x1 - x0) * .30
    wall(p, (x0, y - (x1 - x0) * .15), (cx, back), hh * .8); wall(p, (cx, back), (x1, y - (x1 - x0) * .15), hh * .8)
    for q in rows: house(p, *q)
    extra(p)
    l, r = (x0, y - (x1 - x0) * .13), (x1, y - (x1 - x0) * .13)
    wall(p, l, (cx, y + (x1 - x0) * .06), hh); wall(p, (cx, y + (x1 - x0) * .06), r, hh)
p = Pen(); shadow(p, 134, 178, 92, 30)
city(p, 50, 206, 180, 20, [(84, 146, 22, 16), (150, 146, 22, 17), (68, 164, 24, 17), (160, 164, 22, 16), (104, 176, 24, 17)], lambda p: church(p, 126, 164, 1.0))
for x, y in ((42, 164), (198, 164)): tower(p, x, y, 17, 38, 15)
tower(p, 118, 194, 20, 40, 16); p.put(1)
# 2 — велике місто
p = Pen(); shadow(p, 134, 182, 112, 34)
city(p, 30, 226, 186, 24, [(74, 138, 22, 17), (112, 130, 22, 18), (160, 136, 24, 18), (52, 160, 24, 18), (82, 158, 24, 20), (176, 160, 24, 19), (66, 182, 25, 18), (152, 180, 26, 19), (100, 188, 25, 18)],
     lambda p: (tower(p, 92, 152, 14, 64), tower(p, 164, 152, 12, 50, 14), church(p, 130, 168, 1.25)))
for x, y in ((22, 168), (216, 168), (70, 186), (166, 186)): tower(p, x, y, 19, 44, 17)
tower(p, 116, 202, 24, 46); p.put(2)
# 3 — Мілан: замок і собор зі шпилями
p = Pen(); shadow(p, 128, 184, 108, 34)
def duomo(p):
    G, G2 = (236, 230, 216, 255), (188, 178, 160, 255); x, y = 128, 170
    p.poly([(x - 30, y), (x + 34, y), (x + 34, y - 34), (x + 2, y - 60), (x - 30, y - 34)], G); p.poly([(x + 34, y), (x + 62, y - 12), (x + 62, y - 44), (x + 34, y - 34)], G2); p.poly([(x + 2, y - 60), (x + 34, y - 34), (x + 62, y - 44), (x + 30, y - 68)], G2)
    for k, t in ((-30, 52), (-14, 62), (2, 86), (18, 62), (34, 52), (48, 52), (62, 56)): p.poly([(x + k - 3.4, y - 28), (x + k, y - t), (x + k + 3.4, y - 28)], G, 1.7)
    for k in (-20, 2, 24): p.poly([(x + k - 4, y), (x + k + 4, y), (x + k + 4, y - 13), (x + k, y - 20), (x + k - 4, y - 13)], (104, 74, 50, 255), 1)
city(p, 16, 240, 190, 25, [(100, 126, 20, 17), (150, 124, 22, 17), (186, 138, 23, 18), (44, 162, 24, 18), (72, 170, 22, 18), (200, 162, 23, 18), (56, 188, 25, 18), (176, 188, 26, 19), (90, 194, 25, 18), (140, 194, 25, 17)],
     lambda p: (tower(p, 52, 146, 18, 52), tower(p, 88, 142, 18, 52), wall(p, (62, 146), (96, 146), 32), tower(p, 68, 148, 17, 72, 18), duomo(p)))
for x, y in ((8, 170), (230, 170), (62, 190), (176, 190)): tower(p, x, y, 20, 46, 18)
tower(p, 116, 207, 25, 50); p.put(3)
# 4 — намет облоги
p = Pen(); shadow(p, 130, 176, 74, 20)
def tent(x, y, k, f, g):
    p.poly([(x - 34 * k, y), (x, y - 58 * k), (x + 34 * k, y)], f, 3); p.poly([(x, y - 58 * k), (x + 34 * k, y), (x + 10 * k, y)], g, 2); p.poly([(x - 7 * k, y), (x, y - 32 * k), (x + 7 * k, y)], (70, 48, 32, 255), 2)
    p.line([(x, y - 58 * k), (x, y - 74 * k)], 3)
tent(88, 164, .9, WALL, SIDE); tent(172, 162, .85, WALL, SIDE); tent(130, 182, 1.15, (240, 228, 198, 255), (202, 178, 136, 255)); p.put(4)
# 5 — корабель
p = Pen(); T = (92, 62, 38, 255)
p.poly([(48, 160), (62, 190), (170, 192), (204, 146), (188, 142), (174, 162), (78, 164), (64, 146), (46, 146)], T, 3); p.line([(66, 176), (178, 176)], 2, (190, 150, 90, 255))
for x, t, w in ((92, 66, 30), (138, 50, 38), (178, 84, 20)):
    p.line([(x, 162), (x, t)], 3.4); p.poly([(x - w, t + 16), (x + w, t + 12), (x + w * 1.12, 142), (x, 134), (x - w * .8, 146)], (242, 232, 206, 255), 2.4); p.poly([(x, t), (x + 24, t + 5), (x, t + 11)], (168, 40, 34, 255), 1.6)
p.line([(56, 206), (84, 201), (112, 206), (140, 201), (168, 206), (196, 201)], 2.5, (48, 84, 95, 200)); p.put(5)
# 6 — роза вітрів
p = Pen(); m = 128
p.oval(m, m, 70, 70, None, 2); p.oval(m, m, 64, 64, None, 1.2)
t = lambda b, l: (m + math.cos(b) * l, m + math.sin(b) * l)
for ring in (1, 2, 0):
    for k in range(16):
        kind = 0 if k % 4 == 0 else (2 if k % 2 == 0 else 1)
        if kind != ring: continue
        r = {0: 110, 2: 82, 1: 56}[kind]; a = k * math.pi / 8 - math.pi / 2; g = {0: 22, 2: 17, 1: 11}[kind]
        p.poly([(m, m), t(a - math.pi / 8 * (1 if kind == 0 else .8), g), t(a, r)], (240, 226, 190, 255), 1.6); p.poly([(m, m), t(a + math.pi / 8 * (1 if kind == 0 else .8), g), t(a, r)], (150, 44, 34, 255) if kind == 0 else (120, 88, 52, 255), 1.6)
p.oval(m, m, 7, 7, (200, 147, 43, 255), 2); p.put(6)
sheet.save(OUT + "pieces.png", optimize=True)
print("land %dx%d" % (W, H))
