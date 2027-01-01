#!/usr/bin/env python3
"""Рельєф для об'ємної карти кампанії: python3 tools/campaign_relief.py [italy] (спершу — tools/campaign_map.py, обриси спільні).
assets/campaign/relief.png — висота: червоний — старший байт, зелений — молодший (0…1)
assets/campaign/slope.png  — куди дивиться схил (червоний, зелений) і вода (синій)
assets/campaign/ground.webp — барва землі без тіней: світло кладе гра
assets/campaign/cover.png  — червоний: ліс, зелений: дорога (яскравіша — у долині, тьмяніша — гірська), синій: близькість берега
Гори «вимиває» вода: піднімаємо землю там, де Альпи й Апенніни, і пускаємо стік, доки не проріжуться долини."""
import heapq, os
import numpy as np
from numba import njit
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(HERE + "/campaign_map.py", encoding="utf8").read().split("# ---- гаї й поодинокі дерева ----")[0]
import sys; sys.argv = ["campaign_map.py"] + sys.argv[1:]; __file__ = HERE + "/campaign_map.py"
exec(compile(src, "campaign_map.py", "exec"))
TALL = 95
Q = 4                                      # стік рахуємо вчетверо грубіше
gh, gw = H // Q, W // Q
down = lambda a: np.asarray(a, float)[:gh * Q, :gw * Q].reshape(gh, Q, gw, Q).mean((1, 3))


@njit(cache=False)
def order(z, fix):
    """Куди тече вода з кожної клітинки, від гирл угору; западини заливаємо."""
    n, m = z.shape; seen = np.zeros((n, m), np.bool_); to = np.full(n * m, -1); out = np.empty(n * m, np.int64); k = 0
    q = [(0.0, 0)]; q.pop()
    for i in range(n):
        for j in range(m):
            if fix[i, j] or i == 0 or j == 0 or i == n - 1 or j == m - 1:
                heapq.heappush(q, (z[i, j], i * m + j)); seen[i, j] = True
    while q:
        v, c = heapq.heappop(q); out[k] = c; k += 1; i, j = c // m, c % m
        for a in range(-1, 2):
            for b in range(-1, 2):
                y, x = i + a, j + b
                if 0 <= y < n and 0 <= x < m and not seen[y, x]:
                    seen[y, x] = True; to[y * m + x] = c; heapq.heappush(q, (max(z[y, x], v + 1e-5), y * m + x))
    return to, out


@njit(cache=False)
def cut(z, up, fix, hard, K, M, dt):
    n, m = z.shape; to, seq = order(z, fix); area = np.ones(n * m)
    for t in range(n * m - 1, -1, -1):
        c = seq[t]
        if to[c] >= 0: area[to[c]] += area[c]
    f = z.ravel()
    for c in seq:
        r = to[c]
        if r < 0: continue
        d = 1.0 if (c // m == r // m or c % m == r % m) else 1.414
        k = K * dt * hard.ravel()[c] * area[c] ** M / d
        f[c] = (f[c] + up.ravel()[c] * dt + k * f[r]) / (1 + k)
    return f.copy().reshape(n, m), area.reshape(n, m)


# міста, річки й дороги — дно долин: звідси вода починає точити схил угору
for _k in ("c", "sc", "fx", "fy", "rid", "valley", "alps", "apen", "lat", "lon", "sh", "snow", "lit", "along", "farm", "ph", "edge", "bank", "h", "im", "dr", "shift", "shift2", "seeds", "ways"): globals().pop(_k, None)          # пам'ять: далі вони ні до чого
wet = np.maximum(rivw, lak); dw = (nd.distance_transform_edt(wet < .3) / S).astype(F)
env = down(nd.gaussian_filter(base * strength, 5 * S)) * (1 - down(sea))
low = (down(plain | sea) > .5) | (down(wet) > .30) | (down(dt < 20) > .5)
path = down(dr2 < 2.5) > .3
rise = np.where(path, down(base * strength) * .16, 0.0)          # перевал вищий за рівнину
fix = low | path
up = env * (.55 + .9 * down(noise(120, 3)))
hard = np.exp(.75 * nd.gaussian_filter(rng.standard_normal((gh, gw)), .7) / .4)          # де порода м'якша: ламає сітку клітинок
z = np.where(fix, rise, .25 * env * down(noise(70, 5)))
SOFT = 3                                      # що м'якше, то ширші хребти
for i in range(220):
    if i % 3 == 0: z += rng.random(z.shape) * .01 * env * ~fix          # щоб стік не йшов по лінійці
    z, area = cut(z, up, fix, hard, 9.0, .50, .05)
    for _ in range(SOFT): z += .2 * nd.laplace(z, mode="nearest") * ~fix
z = np.maximum(z, 0)
peak = float(env.max()); high = (env > .6) if peak > .7 else (env > .7 * peak)          # Нідерланди: самі горби, і вони мають лишитись низькими
top = np.percentile(z[high], 99.5) / (1 if peak > .7 else peak); z = z / top
big = nd.zoom(z.astype(F), (H / gh, W / gw), order=3)[:H, :W]
wx, wy = (noise(30, 2) - .5) * 22, (noise(30, 2) - .5) * 22          # зламати сітку грубих клітинок
big = np.clip(nd.map_coordinates(big, [yy + wy, xx + wx], order=1, mode="nearest", output=F), 0, 1.15)
big = nd.gaussian_filter(big, .8 * S)
big *= 1 + (noise(18, 3) - .5) * .20 * step(.10, .4, big)
h3 = big * step(6, 34, dt) * (.35 + .65 * step(1.5, 14, dr2))
coast = step(0, 9, ds)
h3 = .012 * coast + h3 * step(0, 14, ds) + .010 * noise(46, 3) * coast
h3 *= step(0, 60, np.minimum.reduce([xx, yy, W - 1 - xx, H - 1 - yy]) / S)          # край світу сходить у папір
h3 = np.where(lak > .4, nd.minimum_filter(h3, 5), h3); h3[sea] = 0
h3 = np.clip(h3 / 1.15, 0, 1); print("висота: медіана гір %.2f" % np.median(h3[(base * strength) > .5]))
# висота удвічі грубіша за малюнок: вершини сітки стоять рівно на її клітинках
half = nd.uniform_filter(h3, 2)[::2, ::2]; v16 = (half * 65535).astype(int)
Image.fromarray(np.stack([v16 >> 8, v16 & 255, v16 * 0], -1).astype("uint8")).save(OUT + "relief.png", optimize=True)
# нахил схилу для світла (tall — TALL у campaign_relief.gd, у точках світу) і вода
gy, gx = np.gradient(nd.gaussian_filter(h3, .7) * TALL * S); ln = np.sqrt(gx * gx + gy * gy + 1)
Image.fromarray(np.stack([(q.clip(0, 1) * 255).astype("uint8") for q in (-gx / ln * .5 + .5, -gy / ln * .5 + .5, np.where(sea, 1, wet))], -1)).save(OUT + "slope.png", optimize=True)

# ---- барва землі: без тіней і без туші ----
del gx, gy, ln, big, wx, wy, base, strength
gy, gx = np.gradient(nd.gaussian_filter(h3, 1.2 * S)); slope = np.hypot(gx, gy) * 62 * S
g = np.zeros((H, W, 3), F) + rgb("#8d9150")
g = mix(g, rgb("#a39a5c"), step(.40, .66, n1) * .8); g = mix(g, rgb("#74813f"), step(.50, .70, n2) * .6)
crops = np.array([rgb(k) for k in ("#b8a552", "#7d9446", "#cbb25f", "#8f7a4a", "#a7a04e")])
field = (1 - step(0, 12, dp)) * (1 - step(.05, .10, h3)) * step(.30, .46, noise(60, 3))
rows = .5 + .5 * np.sin((xx * np.cos(tone * 9) + yy * np.sin(tone * 9)) * 1.7)
g = mix(g, crops[(tone * 5).astype(int)] * (.93 + .10 * rows)[..., None], field * .80)
hedge = field * (1 - step(.5, 1.8, dd[..., 1] - dd[..., 0])); g = mix(g, rgb("#4f5a2c"), hedge * .65)
g = mix(g, rgb("#6f7a42"), step(.05, .16, h3) * .75); g = mix(g, rgb("#7e7a52"), step(.24, .42, h3) * .7)
rock = np.maximum(step(.75, 1.5, slope + (n3 - .5) * .5), step(.27, .44, h3 + (n2 - .5) * .10)); g = mix(g, rgb("#857c72"), rock * .88)
g = mix(g, rgb("#6b6157"), rock * step(.5, .75, noise(7, 2)) * .5)
g = mix(g, rgb("#c9b88a"), (1 - step(1, 4.5, ds)) * .8)                      # піщаний берег
bankz = np.clip(nd.gaussian_filter(wet, 2.2 * S) * 1.5, 0, 1); g = mix(g, rgb("#5d6b37"), bankz * .5 * (~sea))
g *= (1 + (noise(3, 2) - .5) * .12)[..., None]
hollow = np.clip((nd.gaussian_filter(h3, 7 * S) - h3) * 5, -.18, .45); g *= (1 - hollow)[..., None]          # у глибині долин темніше
Image.fromarray(np.clip(g, 0, 255).astype("uint8")).save(OUT + "ground.webp", quality=90, method=6)

# ---- ліс, дороги, берег ----
WOOD = GEO.get("WOOD", 0)
w = step(.50 - WOOD, .60 - WOOD, wood_n := noise(48, 3)) * step(.02, .06, h3) + step(.60 - WOOD, .68 - WOOD, wood_n) * .8
w = w * (1 - step(.22, .32, h3)) * (1 - step(1.0, 1.7, slope)) * (dt > 25) * (dr2 > 4) * (dw > 3) * (ds > 5)
rd = np.zeros((H, W), F)
for i, r in enumerate(D["roads"]):
    im = Image.new("L", (W * 2, H * 2)); q = road(i, r) * 2; ImageDraw.Draw(im).line([tuple(p) for p in q], fill=255, width=round(2.7 * S * 2), joint="curve")
    rd = np.maximum(rd, np.asarray(im.resize((W, H), Image.LANCZOS), F) / 255 * (.36 if r.get("kind") == "pass" else .62 if r.get("kind") == "hill" else 1.0))
shore = np.where(sea, np.exp(-deep / 16), np.exp(-ds / 5))
Image.fromarray(np.stack([(q.clip(0, 1) * 255).astype("uint8") for q in (w, rd, shore)], -1)).save(OUT + "cover.png", optimize=True)
# погляд згори з тінню — перевірити очима
sh3 = shade(h3 * 1.2, .8); Image.fromarray(np.clip(g * np.clip(sh3, .25, 1.7)[..., None], 0, 255).astype("uint8")).save("/tmp/relief_view.png")
print("готово", [os.path.getsize(OUT + n) // 1024 for n in ("relief.png", "ground.webp", "cover.png")], "КБ")
