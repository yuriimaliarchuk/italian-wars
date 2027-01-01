#!/usr/bin/env python3
"""Малює стратегічну карту з data/campaigns/milan.json: python3 tools/campaign_map.py
assets/campaign/land.webp    — рельєф, поля, гаї, річки, озера, море (папір і акварель)
assets/campaign/zones.png    — червоний: чия земля (номер міста × 4), зелений: висота (для зимового снігу), синій: суходіл
assets/campaign/pieces.png   — міста чотирьох розмірів, табір облоги, корабель, роза вітрів; клітинка 256; далі клуб диму, схрещені мечі, полум'я
assets/campaign/scene_*.webp — картинки до подій: бій, взяте місто, полонені, пожежа, платня. Солдати попереду — силуети з ui/cards
Лише картинки до подій: python3 tools/campaign_map.py scenes
Інший сценарій: python3 tools/campaign_map.py italy — лише земля й володіння, у свою теку; обриси — tools/campaign_italy.py
Гори, узбережжя й озера — справжні обриси за широтою й довготою, дрібниця — шум з одного зерна, тож малюнок щоразу той самий."""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
KEY = next((a for a in sys.argv[1:] if a != "scenes"), "milan")      # python3 tools/campaign_map.py italy — інший сценарій
def scenario(key):
    d = json.load(open(R + "/data/campaigns/%s.json" % key, encoding="utf8"))
    return {**scenario(d["base"]), **d} if "base" in d else d
D = scenario(KEY)
LAND = D.get("land", {"art": "", "world": [-330, -80, 2040, 1000]})
OUT = R + "/assets/campaign/" + LAND["art"]
X0, Y0 = LAND["world"][:2]; X1, Y1 = X0 + LAND["world"][2], Y0 + LAND["world"][3]        # скільки світу намальовано
GEO = {}                                     # обриси, яких у міланської карти нема
if KEY != "milan": exec(open(R + "/tools/campaign_%s.py" % KEY, encoding="utf8").read(), GEO)
S = LAND.get("scale", 1.6)
FIELDS = 5200 if KEY == "milan" else 13000; TREES = 52000 if KEY == "milan" else 120000
W, H = round((X1 - X0) * S), round((Y1 - Y0) * S)
rng = np.random.default_rng(7)
F = np.float64 if KEY == "milan" else np.float32          # велика карта інакше не влазить у вісім гігабайтів


ALONE = GEO.get("ALONE", False)              # карта без Італії: усе своє
LLQ = GEO.get("LL", (5.55, .71 * 255, 26, 46.42, 255, 20))
def ll(la, lo): return ((lo - LLQ[0]) * LLQ[1] + LLQ[2], (LLQ[3] - la) * LLQ[4] + LLQ[5])
def px(p): return ((p[0] - X0) * S, (p[1] - Y0) * S)
def geo(l): return [px(ll(*p)) for p in l]


def scenes():
    """Картинки до подій: повітряна далечінь, місто, ліс пік, а попереду силуети Юрія."""
    w, h = 1000, 360
    r = np.random.default_rng(11)
    sheet = Image.open(OUT + "pieces.png")
    piece = lambda i, k: sheet.crop((i * 256, 0, i * 256 + 256, 256)).resize((int(256 * k),) * 2, Image.LANCZOS)
    def card(name, k):
        im = Image.open(R + "/ui/cards/" + name + ".PNG").convert("RGBA"); im = im.crop(im.getbbox())
        return im.resize((int(im.width * k * 330 / im.height), int(k * 330)), Image.LANCZOS)
    def hexa(s): return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)
    def fbm(cell, hh=h, ww=w):
        o = 0
        for q in range(4):
            c = max(2, cell / 2 ** q); g = r.random((int(hh / c) + 3, int(ww / c) + 3)); yy, xx = np.mgrid[0:hh, 0:ww]
            o = o + nd.map_coordinates(g, [yy / c, xx / c], order=1) / 2 ** q
        return o / 1.875
    def sky(top, low, sun=None, glow="#fff0c0"):
        y = np.linspace(0, 1, h)[:, None, None]; c = hexa(top) + (hexa(low) - hexa(top)) * np.clip(y * 1.5, 0, 1) * np.ones((h, w, 3))
        band = np.clip((fbm(44) - .46) * 4, 0, 1)[..., None] * (1 - y) * .55
        c = c + (hexa("#f3e2bd") - c) * band
        if sun:
            yy, xx = np.mgrid[0:h, 0:w]; d = np.hypot(xx - sun[0], yy - sun[1]); c = c + (hexa(glow) - c) * (np.exp(-(d / 150) ** 1.3) * .85 + (d < 23) * .5).clip(0, 1)[..., None]
        return Image.fromarray(c.clip(0, 255).astype("uint8")).convert("RGBA")
    def hill(im, y, amp, col, seed, rough=2.0):
        q = np.random.default_rng(seed); x = np.arange(w); f = sum(np.sin(x / (170 / (k + 1)) + q.random() * 9) * amp / (k + 1) ** 1.3 for k in range(6)) + nd.gaussian_filter1d(q.standard_normal(w), 2) * rough
        m = Image.new("L", (w, h)); ImageDraw.Draw(m).polygon([(0, h)] + [(int(a), float(y + b)) for a, b in zip(x, f)] + [(w, h)], fill=255)
        c = hexa(col) * (0.86 + 0.22 * fbm(26))[..., None] * np.linspace(1.10, .80, h)[:, None, None]
        im.paste(Image.fromarray(c.clip(0, 255).astype("uint8")), (0, 0), m); return y + f
    def pikes(im, x0, x1, y, n, tall, col, lean=0.0, flags=()):
        big = Image.new("RGBA", (w * 2, h * 2)); d = ImageDraw.Draw(big)
        for i, x in enumerate(np.sort(r.uniform(x0, x1, n))):
            t = tall * r.uniform(.84, 1.08); l = lean * t + r.normal(0, 2.4); b = y + r.uniform(-3, 5)
            d.line([(x * 2, b * 2), ((x + l) * 2, (b - t) * 2)], fill=col, width=3); d.polygon([((x + l) * 2 - 3, (b - t) * 2), ((x + l * 1.03) * 2, (b - t - 7) * 2), ((x + l) * 2 + 3, (b - t) * 2)], fill=(208, 206, 196, 255))
        for x in np.linspace(x0, x1, max(4, int((x1 - x0) / 7))):
            z = y + r.uniform(-3, 6); k = r.uniform(.9, 1.15)
            d.rounded_rectangle([(x - 5 * k) * 2, (z - 20 * k) * 2, (x + 5 * k) * 2, (z + 16) * 2], 7, fill=col); d.ellipse([(x - 4 * k) * 2, (z - 28 * k) * 2, (x + 4 * k) * 2, (z - 19 * k) * 2], fill=col); d.ellipse([(x - 7 * k) * 2, (z - 28 * k) * 2, (x + 7 * k) * 2, (z - 24 * k) * 2], fill=col)
        for x, cloth, mark, saltire in flags:
            T = y - tall * 1.12; d.line([(x * 2, y * 2), (x * 2, T * 2)], fill=(40, 28, 18, 255), width=6)
            g = lambda u, v: ((x + u * 74) * 2, (T + v * 46 + math.sin(u * 5) * 4) * 2)
            e = [g(u, 0) for u in np.linspace(0, 1, 12)] + [g(u, 1) for u in np.linspace(1, 0, 12)]; d.polygon(e, fill=cloth)
            for a, b in ([((0, 0), (1, 1)), ((0, 1), (1, 0))] if saltire else [((0, .5), (1, .5)), ((.42, 0), (.42, 1))]):
                d.line([g(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for t in np.linspace(0, 1, 12)], fill=mark, width=17)
            d.line(e + [e[0]], fill=(40, 28, 18, 255), width=3)
        im.alpha_composite(big.resize((w, h), Image.LANCZOS))
    def smoke(im, x, y, s, col, n=7, drift=.5, a=150):
        p = np.asarray(piece(7, 1)).copy(); p[..., :3] = col; p[..., 3] = (p[..., 3] * (a / 255)).astype("uint8"); base = Image.fromarray(p)
        for i in range(n):
            k = s * (.45 + i * .16); q = base.resize((int(256 * k),) * 2).rotate(r.uniform(0, 360)); X = x + i * s * 34 * drift + r.normal(0, 9) - 128 * k; Y = y - i * s * 26 - 128 * k
            paste(im, q, X, Y)
    def paste(im, q, X, Y):
        lay = Image.new("RGBA", im.size); lay.paste(q, (int(X), int(Y))); im.alpha_composite(lay)
    def put(im, q, x, foot, dark=None):
        if dark is not None:
            a = np.asarray(q).copy(); a[..., :3] = (a[..., :3] * dark[1] + np.array(dark[0]) * (1 - dark[1])).astype("uint8"); q = Image.fromarray(a)
        paste(im, q, x - q.width / 2, foot - q.height)
    def done(im, name):
        c = np.asarray(im.convert("RGB"), float); g = fbm(3); yy, xx = np.mgrid[0:h, 0:w]
        l = c.mean(-1, keepdims=True); c = c * .84 + l * hexa("#ffe9c4") / 255 * .20                # спільна тепла барва
        c *= (.95 + g * .10)[..., None]; v = ((xx / w - .5) ** 2 * 1.1 + (yy / h - .5) ** 2 * .9); c *= (1 - v * .75)[..., None]
        Image.fromarray(c.clip(0, 255).astype("uint8")).save(OUT + "scene_%s.webp" % name, quality=88, method=6)
    B, F1, E1 = (22, 17, 14, 255), ("#33489a", "#f4ecd8", False), ("#efe2c0", "#a8262c", True)
    # бій
    im = sky("#7c94a6", "#e9c78e", (520, 170)); hill(im, 190, 16, "#a7a58d", 1); hill(im, 222, 10, "#8c8a5c", 2)
    pikes(im, 40, 400, 244, 90, 96, (52, 40, 32, 255), .10, [(110, *F1), (290, *F1)]); pikes(im, 600, 960, 244, 90, 96, (56, 42, 30, 255), -.10, [(700, *E1), (880, *E1)])
    smoke(im, 420, 262, 1.0, (236, 226, 206), 6, .55, 190); smoke(im, 560, 256, .9, (226, 214, 192), 6, -.3, 180); hill(im, 292, 7, "#6b6a3c", 3); smoke(im, 300, 300, .7, (232, 222, 202), 4, .8, 120)
    put(im, card("pike", .82), 150, 352); put(im, card("shot", .80), 845, 354); done(im, "fight")
    # взяте місто
    im = sky("#86a3b4", "#f0dcae", (760, 120)); hill(im, 176, 24, "#9fa7a0", 4); hill(im, 214, 12, "#a5a468", 5); put(im, piece(3, 1.55), 560, 330)
    hill(im, 288, 8, "#77783f", 6); pikes(im, 40, 390, 304, 70, 78, (46, 34, 26, 255), .05); smoke(im, 640, 150, .55, (90, 80, 72), 5, .7, 120); put(im, card("general", .86), 850, 356); done(im, "town")
    # полонені
    im = sky("#8f8f9c", "#d9b58a", (250, 150)); hill(im, 188, 18, "#8f8a7c", 7); hill(im, 226, 9, "#83804f", 8); smoke(im, 700, 214, .8, (120, 108, 96), 6, .5, 140)
    pikes(im, 270, 740, 268, 0, 60, (62, 50, 42, 255)); hill(im, 286, 6, "#6d6838", 9)
    big = Image.new("RGBA", (w * 2, h * 2)); d = ImageDraw.Draw(big)
    for i, x in enumerate(np.linspace(300, 700, 13)):
        z = 300 + r.uniform(-5, 7); k = 1.6 * r.uniform(.94, 1.06); c0 = (44 + i % 3 * 8, 34 + i % 3 * 6, 28, 255)
        d.rounded_rectangle([(x - 6 * k) * 2, (z - 24 * k) * 2, (x + 6 * k) * 2, z * 2], 9, fill=c0); d.ellipse([(x - 4 * k) * 2, (z - 32 * k) * 2, (x + 4 * k) * 2, (z - 23 * k) * 2], fill=(150, 112, 82, 255)); d.polygon([((x - 6 * k) * 2, z * 2), ((x - 5 * k) * 2, (z + 16 * k) * 2), (x * 2, z * 2), ((x + 5 * k) * 2, (z + 16 * k) * 2), ((x + 6 * k) * 2, z * 2)], fill=c0)
    d.line([(300 * 2, 284 * 2)] + [(x * 2, (289 + (i % 2) * 5) * 2) for i, x in enumerate(np.linspace(330, 670, 11))] + [(700 * 2, 284 * 2)], fill=(196, 168, 112, 255), width=5)
    im.alpha_composite(big.resize((w, h), Image.LANCZOS)); put(im, card("musket", .88), 150, 356); put(im, card("pike", .88), 850, 356); done(im, "spoils")
    # пожежа
    im = sky("#33303c", "#b9552c", (520, 230), "#ffb45a"); hill(im, 196, 18, "#3d3436", 10); put(im, piece(2, 1.35), 500, 322, ((60, 30, 20), .45))
    for x, k, y in ((420, .34, 254), (486, .5, 240), (560, .42, 250), (610, .28, 262), (520, .3, 212)): put(im, piece(9, k), x, y + 30 * k)
    smoke(im, 470, 170, 1.1, (52, 42, 42), 7, .6, 190); smoke(im, 570, 190, .9, (70, 52, 46), 6, .8, 170); hill(im, 296, 7, "#2b2420", 11); pikes(im, 30, 260, 312, 34, 70, (16, 12, 10, 255), .04); put(im, card("gendarmes", .84), 850, 356); done(im, "fire")
    # платня або додому
    im = sky("#9fb0b2", "#ecd9ab", (300, 130)); hill(im, 190, 20, "#a2a68c", 12); hill(im, 228, 8, "#96935a", 13)
    for x, k in ((330, .62), (450, .5), (610, .56), (720, .66)): put(im, piece(4, k), x, 268 + k * 40)
    pikes(im, 250, 790, 300, 60, 92, (54, 40, 32, 255), .02, [(520, "#a8262c", "#f4ecd8", False)]); hill(im, 306, 5, "#6f6c3a", 14)
    put(im, card("pike", .92), 130, 358); put(im, card("pike", .84), 262, 356); put(im, card("general", .88), 850, 356); done(im, "pay")
    print("сцени готові")


if sys.argv[1:] == ["scenes"]:
    scenes(); sys.exit()


def noise(cell, oct=4, ridge=False):
    out = np.zeros((H, W), F); amp = 1.0; tot = 0
    for _ in range(oct):
        c = cell * S
        g = rng.random((int(H / c) + 4, int(W / c) + 4))
        yy, xx = np.mgrid[0:H, 0:W].astype(F)
        n = nd.map_coordinates(g, [yy / c + 1, xx / c + 1], order=3, mode="nearest", output=F) if c > 3 else rng.random((H, W)).astype(F)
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
yy, xx = np.mgrid[0:H, 0:W].astype(F)
def ragged(m, a): return nd.map_coordinates(m.astype(F), [yy + shift * a, xx + shift2 * a], order=1, mode="nearest") > .5
sea = mask(geo(liguria) + [(px((X1, 0))[0] * .62, H + 500), (-500, H + 500)]) | mask(geo(adria) + [(W + 900, H), (W + 900, 0)])
if GEO: sea = ~np.logical_or.reduce([mask(geo(l)) for l in GEO["SHORES"](liguria, adria)])
sea = ragged(sea, 13 * S)
plain = mask(geo([(44.40, 7.55), (44.64, 7.42), (45.07, 7.42), (45.30, 7.62), (45.47, 7.85), (45.57, 8.1), (45.70, 8.5), (45.80, 8.85), (45.79, 9.1), (45.72, 9.5), (45.69, 9.85), (45.60, 10.2), (45.50, 10.6), (45.50, 11.0), (45.68, 11.5), (45.85, 12.0), (46.05, 12.8), (45.9, 14.5),
             (44.1, 14.5), (44.02, 12.4), (44.20, 12.0), (44.42, 11.3), (44.60, 10.7), (44.72, 10.2), (44.88, 9.6), (44.98, 9.1), (44.76, 8.8), (44.68, 8.5), (44.80, 8.1), (44.62, 7.95), (44.38, 7.85)]))
if ALONE: plain[:] = False
for l in GEO.get("PLAINS", []): plain |= mask(geo(l))
plain = ragged(plain, 16 * S)
towns = {t["id"]: px((t["x"], t["y"])) for t in D["towns"]}


def road(i, r):
    """Та сама дуга, що й bend() у campaign_map.gd."""
    a, b = np.array(towns[r["a"]]), np.array(towns[r["b"]]); d = b - a
    c = (a + b) / 2 + np.array([-d[1], d[0]]) * math.sin(i * 2.4 + 0.6) * (.16 if r.get("kind") in ("pass", "hill") else .08)
    t = np.linspace(0, 1, 24)[:, None]
    return (1 - t) ** 2 * a + 2 * t * (1 - t) * c + t * t * b


# ---- висота ----
dp = (nd.distance_transform_edt(~plain) / S).astype(F)
ds = (nd.distance_transform_edt(~sea) / S).astype(F)
base = (1 - np.exp(-dp / 42)) * (1 - np.exp(-ds / 26))
lon = (xx / S + X0 - LLQ[2]) / LLQ[1] + LLQ[0]; lat = LLQ[3] - (yy / S + Y0 - LLQ[5]) / LLQ[4]
def step(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
alps = step(44.15, 44.75, lat + (7.6 - lon) * .35) * step(4.7, 6.9, lon + (noise(110, 3) - .5) * 2.6)        # Альпи високі, Апенніни нижчі, Прованс і Тоскана — горби
apen = np.maximum(.55 * (1 - step(20, 120, np.abs(dp - 45))) + .22, .22)
strength = np.maximum(alps, np.where(lon > 7.9, apen, .32))
if GEO: strength = GEO["strength"](np, lon, lat, alps, step, noise)
ways = Image.new("L", (W, H), 255); dr = ImageDraw.Draw(ways)
for i, r in enumerate(D["roads"]): dr.line([tuple(p) for p in road(i, r)], fill=0, width=3)
dr2 = (nd.distance_transform_edt(np.asarray(ways) > 0) / S).astype(F)
dt = np.full((H, W), 1e9, F)
for x, y in towns.values(): np.minimum(dt, np.hypot(xx - x, yy - y), out=dt)      # по одному: шістдесят карт одразу не влазять у пам'ять
dt /= S
valley = (.45 + .55 * step(4, 30, dr2)) * (.12 + .88 * step(14, 46, dt))
rid = noise(74, 6, True) ** 1.5
h = base * strength * (.22 + 1.35 * rid) * valley
h += .015 * noise(40, 3) + .045 * step(.15, .6, noise(60, 2)) * (dp < 1) * .3
h[sea] = 0
# ---- кольори ----
def rgb(s): return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], F)
def mix(a, b, t): return a + (b - a) * t[..., None]
c = np.zeros((H, W, 3), F) + rgb("#d9cc93")
n1, n2, n3 = noise(90, 4), noise(22, 3), noise(5, 2)
c = mix(c, rgb("#b9bd7c"), step(.38, .66, n1) * .75)
c = mix(c, rgb("#e6d6a2"), step(.52, .7, n2) * .6)
# клапті полів на рівнині
from scipy.spatial import cKDTree
seeds = rng.random((FIELDS, 2)) * [W, H]
def ask(tree, x, y, k):          # смугами: одразу вся карта забирає гігабайти
    l = [tree.query(np.stack([x[i:i + 256], y[i:i + 256]], -1), k=k) for i in range(0, H, 256)]
    return np.concatenate([a.astype(F) for a, _ in l]), np.concatenate([b.astype(np.int32) for _, b in l])
fx, fy = xx * .92 + yy * .3 + shift * 20, yy * 1.35 - xx * .2 + shift2 * 20
dd, ii = ask(cKDTree(np.stack([seeds[:, 0] * .92 + seeds[:, 1] * .3, seeds[:, 1] * 1.35 - seeds[:, 0] * .2], -1)), fx, fy, 2)
tone = rng.random(FIELDS)[ii[..., 0]]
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
c = np.where((lit < 1)[..., None], c * (1 - (1 - lit[..., None]) * np.array([.60, .60, .50], F)), c + (rgb("#fff3d2") - c) * (np.clip(lit - 1, 0, 1) * .42)[..., None])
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
    return np.asarray(im.resize((W, H), Image.LANCZOS), F) / 255
def riv(l, seed): return curve(geo(l), .9, 5, seed)
if ALONE:
    big = [curve([px(p) for p in D["rivers"][0][1:]], .55, 5, 3)]; mid = [curve([px(p) for p in l[1:]], .5, 5, 4 + i) for i, l in enumerate(D["rivers"][1:])]
else:
    po = curve([px(p) for p in D["rivers"][0][1:]] + geo([(44.96, 12.1), (44.96, 12.55)]), .55, 5, 3)
    big = [po]
    mid = [curve([px(p) for p in l[1:]] , .5, 5, 4 + i) for i, l in enumerate(D["rivers"][1:3])]
    mid.append(curve([px(p) for p in D["rivers"][3][1:]] + geo([(45.15, 12.3)]), .5, 5, 9))
small = [riv(l, 20 + i) for i, l in enumerate([
    [(44.15, 7.75), (44.55, 7.85), (44.78, 8.05), (44.93, 8.35), (44.93, 8.62), (45.01, 8.80)], [(45.85, 7.95), (45.6, 8.25), (45.35, 8.42), (45.15, 8.55)], [(45.75, 7.2), (45.6, 7.75), (45.4, 7.85), (45.18, 7.92)], [(45.1, 6.9), (45.12, 7.3), (45.08, 7.72)],
    [(45.75, 10.0), (45.45, 9.95), (45.2, 10.25), (45.05, 10.65)], [(45.42, 10.72), (45.2, 10.78), (45.05, 10.95)], [(44.55, 9.3), (44.8, 9.45), (45.05, 9.6)], [(44.45, 9.8), (44.7, 10.1), (45.0, 10.35)], [(44.3, 10.5), (44.6, 10.75), (45.0, 11.15)], [(44.15, 11.2), (44.5, 11.2), (44.75, 11.6), (44.62, 12.1)],
    [(43.75, 11.7), (43.77, 11.2), (43.68, 10.7), (43.68, 10.28)], [(45.55, 6.6), (45.3, 6.05), (45.18, 5.7), (45.05, 5.2), (45.0, 4.85)], [(44.9, 6.65), (44.55, 6.45), (44.3, 5.95), (43.85, 5.4), (43.92, 4.8)], [(46.5, 5.0), (45.75, 4.84), (45.0, 4.83), (44.2, 4.7), (43.4, 4.7)], [(44.2, 6.85), (43.95, 7.1), (43.66, 7.2)], [(46.2, 11.9), (45.8, 11.75), (45.45, 11.95), (45.42, 12.3)]])]
if ALONE: small = []
small += [riv(l, 50 + i) for i, l in enumerate(GEO.get("SMALL", []))]
rivw = np.maximum.reduce([paint(big, lambda q, k: 1.7 + 2.1 * k / len(q)), paint(mid, lambda q, k: 1.2 + 1.1 * k / len(q)), paint(small, lambda q, k: .7 + .9 * k / len(q))])
lakes = [([(46.17, 8.80), (46.0, 8.70), (45.93, 8.55), (45.75, 8.60)], 4.5), ([(46.17, 9.40), (46.03, 9.28), (45.98, 9.22), (45.90, 9.13)], 3.8), ([(45.98, 9.24), (45.86, 9.39)], 3), ([(45.88, 10.85), (45.70, 10.72), (45.58, 10.66), (45.47, 10.68)], 7.5), ([(45.80, 10.06), (45.67, 9.96)], 3.2),
         ([(46.40, 6.90), (46.48, 6.55), (46.36, 6.25), (46.21, 6.15)], 8), ([(45.97, 8.97), (45.93, 8.90)], 2.6)]
if ALONE: lakes = []
lakes += GEO.get("LAKES", [])
lak = paint([curve(geo(l), .5, 3, 60 + i) for i, (l, w) in enumerate(lakes)], lambda q, k: 0)
lak = np.maximum.reduce([paint([curve(geo(l), .5, 3, 60 + i)], lambda q, k, w=w: w * (.55 + .75 * k / len(q))) for i, (l, w) in enumerate(lakes)])
bank = np.clip(nd.gaussian_filter(np.maximum(rivw, lak), 1.6 * S) * 1.4, 0, 1)
c = mix(c, rgb("#6f6a42"), bank * .35)
c = mix(c, rgb("#6d97a0"), np.clip(rivw * .95, 0, 1) * (~sea))
c = mix(c, rgb("#5f8d9a"), lak)
# море: глибина й лінії вздовж берега, що рідшають, як на друкованих картах
deep = (nd.distance_transform_edt(sea) / S).astype(F)
sc = mix(np.zeros((H, W, 3), F) + rgb("#9cc0bd"), rgb("#5b8a98"), step(0, 95, deep)); sc = mix(sc, rgb("#47717f"), step(90, 330, deep))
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
for x, y in rng.random((TREES, 2)) * [W - 1, H - 1]:
    i, j = int(y), int(x); z = h[i, j]
    want = 1.0 if wood[i, j] > (.60 if z < .06 else .50) - GEO.get("WOOD", 0) and z < .36 else (.012 if z < .1 else 0)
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
c = np.asarray(im.resize((W, H), Image.LANCZOS), F)
# папір: волокна, плями, темніші краї
c *= (1 + (noise(3, 2) - .5) * .07 + (noise(160, 3) - .5) * .16)[..., None]
c = mix(c, c * np.array([1.03, .985, .90], F), np.ones((H, W), F))
Image.fromarray(np.clip(c, 0, 255).astype("uint8")).save(OUT + "land.webp", quality=90, method=6)
# ---- чия земля ----
NOBODY = 63 if not GEO else 127; PITCH = 4 if not GEO else 2          # у великої карти понад 63 міста: номер × 2
sites = [(px((t["x"], t["y"])), NOBODY if "gate" in t else i) for i, t in enumerate(D["towns"])]
ids = {t["id"]: i for i, t in enumerate(D["towns"])}
# сусіди, яких у грі нема: Савоя, Вале, Граубюнден, Ферара, Венеція, Тоскана — нічия земля; Дофіне, Прованс і Романья — продовження своїх
if GEO: sites += [(px(p), NOBODY) for p in GEO["WILD"]]
else:
    sites += [(px(p), 63) for p in [(215, 150), (330, 40), (480, 60), (330, 250), (820, 40), (930, 60), (240, 400), (1170, 420), (1010, 640), (900, 560), (1250, 250), (1400, 150), (1090, 640), (980, 760), (1240, 330)]]
    sites += [(px(p), ids[k]) for p, k in [((-80, 330), "hrenobl"), ((-100, 60), "hrenobl"), ((60, 160), "hrenobl"), ((-40, 560), "ambren"), ((100, 640), "ambren"), ((180, 760), "ambren"), ((1190, 540), "bolonia"), ((1300, 640), "bolonia"), ((1090, -20), "trento"), ((1120, 60), "trento")]]
wa, wb = noise(70, 3) - .5, noise(70, 3) - .5
_, near = ask(cKDTree(np.array([q[0] for q in sites])), xx + wa * 56 * S, yy + wb * 56 * S, 1)
idx = np.array([q[1] for q in sites])[near]
zones = np.stack([idx * PITCH, np.clip(h / .8 * 255, 0, 255), (~sea) * 255], -1).astype("uint8")
Image.fromarray(zones).save(OUT + "zones.png", optimize=True)

if KEY != "milan": print("земля готова:", KEY); sys.exit()

# ================= фігурки =================
C, K = 256, 4
INK = (46, 32, 21, 255)
sheet = Image.new("RGBA", (C * 10, C))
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
# 7 — клуб диму (біле, барву дає гра)
a = np.hypot(*(np.mgrid[0:C, 0:C] - C / 2)) / (C / 2); r8 = np.random.default_rng(8)
wob = nd.gaussian_filter(r8.standard_normal((C, C)), 14); wob /= np.abs(wob).max()
al = np.clip(1.05 - a * (1.25 + wob * .5), 0, 1) ** 1.5 * 235 * np.clip((1 - a) * 5, 0, 1)
sheet.paste(Image.fromarray(np.dstack([np.full((C, C, 3), 255), al]).astype("uint8"), "RGBA"), (C * 7, 0))
# 8 — схрещені мечі
p = Pen(); shadow(p, 128, 196, 70, 14)
for sx in (-1, 1):
    f = lambda u, v: (128 + sx * (u * .72 - v * .69), 190 - (u * .69 + v * .72) + 0)      # u — уздовж клинка, v — поперек
    g = lambda u, v: f(u - 82, v)
    p.poly([g(40, -6), g(190, -5), g(208, 0), g(190, 5), g(40, 6)], (222, 224, 226, 255), 3); p.line([g(46, 0), g(190, 0)], 2, (150, 155, 162, 255))
    p.poly([g(36, -24), g(42, -24), g(42, 24), g(36, 24)], (200, 147, 43, 255), 2.6); p.poly([g(8, -4), g(36, -4), g(36, 4), g(8, 4)], (110, 66, 38, 255), 2.4); p.oval(*g(4, 0), 7, 7, (200, 147, 43, 255), 2.4)
p.put(8)
# 9 — полум'я
p = Pen()
def fire(x, y, k):
    for r, col in ((1, (196, 62, 26, 255)), (.7, (236, 134, 34, 255)), (.4, (252, 216, 104, 255))):
        q = [(0, 0), (-26, -14), (-30, -44), (-14, -70), (-12, -96), (2, -124), (10, -90), (24, -72), (32, -40), (26, -12)]
        from scipy.interpolate import splprep, splev
        w = np.array(q + [q[0]], float).T; tck, _ = splprep(w, s=0, per=True); m = np.array(splev(np.linspace(0, 1, 60), tck)).T
        p.poly([(x + a * k * r, y + b * k * r) for a, b in m], col, 2 if r == 1 else 0)
fire(94, 200, .8); fire(166, 204, .7); fire(130, 214, 1.15); p.put(9)
sheet.save(OUT + "pieces.png", optimize=True)
print("land %dx%d" % (W, H))
scenes()
