#!/usr/bin/env python3
"""Оздоба екрана кампанії: python3 tools/campaign_ui.py → assets/campaign/ui_*.
ui_wood.webp   — горіхова дошка, стелеться без швів
ui_frame.png   — латунна рамка 192×192, краї по 44, середина прозора (дев'ять шматків)
ui_round.png   — кругла кнопка, клітинки по 128: звичайна, під мишею, натиснута
ui_medal.png   — велика медаль «кінець ходу» 256×256, звичайна й під мишею
ui_icons.png   — значки по 96, порядок — ICONS нижче й у campaign_ui.gd"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets/campaign/")
r = np.random.default_rng(5)
def per(shape, s):                      # шум, що сходиться краями
    a = nd.gaussian_filter(r.standard_normal(shape), s, mode="wrap"); a -= a.min(); return a / a.max()
# ---- дошка ----
W, H = 768, 256
grain = per((H, W), (1.1, 60)) * .55 + per((H, W), (5, 170)) * .8; fine = per((H, W), (.6, 14)); pores = (per((H, W), (.5, 7)) > .80) * 1.0
wave = np.sin((grain * 15 + per((H, W), (22, 110)) * 6) * 2 * np.pi / 2.4) * .5 + .5
base = np.array([54, 33, 21.]) + (np.array([92, 58, 36.]) - np.array([54, 33, 21.])) * (wave * .42 + fine * .30 + per((H, W), 50) * .28)[..., None]
base *= (1 - nd.gaussian_filter(pores, (.4, 1.2), mode="wrap") * .30)[..., None]
Image.fromarray(base.clip(0, 255).astype("uint8")).save(OUT + "ui_wood.webp", quality=92)
# ---- метал: рельєф за полем висот ----
def metal(h, a, tone=(198, 152, 74), dark=(70, 44, 18), light=(255, 236, 176), gain=2.4):
    gy, gx = np.gradient(h); n = np.sqrt((gx * gain) ** 2 + (gy * gain) ** 2 + 1); l = (gx * gain * .55 + gy * gain * .70 + .46) / n
    l = l + (nd.gaussian_filter(r.standard_normal(h.shape), 2.5) * .10)
    t = np.array(tone, float); c = np.where((l < .46)[..., None], np.array(dark) + (t - np.array(dark)) * np.clip(l / .46, 0, 1)[..., None], t + (np.array(light) - t) * np.clip((l - .46) / .54, 0, 1)[..., None] ** 1.2)
    return np.dstack([c, a * 255]).clip(0, 255).astype("uint8")
def bump(d, w): return np.sqrt(np.clip(1 - (d / w) ** 2, 0, 1)) * w         # валик завширшки 2w
def down(im, k): return im.resize((im.width // k, im.height // k), Image.LANCZOS)
K = 3
# ---- рамка ----
N = 192 * K; yy, xx = np.mgrid[0:N, 0:N] / K; e = np.minimum(np.minimum(xx, 192 - xx), np.minimum(yy, 192 - yy))
h = np.maximum(bump(e - 5.5, 4.2), bump(e - 13, 1.1)); a = ((np.abs(e - 5.5) < 4.2) | (np.abs(e - 13) < 1.1)).astype(float)
qx, qy = np.minimum(xx, 192 - xx), np.minimum(yy, 192 - yy)
# наріжник: кругла бляха з чотирма пелюстками
cx = np.hypot(qx - 15, qy - 15); th = np.arctan2(qy - 15, qx - 15); pet = 11.5 + 3.6 * np.abs(np.cos(th * 2)) ** 2.2
leaf = np.maximum(bump(np.hypot((qx - 31) * .55, qy - 9.5), 3.6), bump(np.hypot(qx - 9.5, (qy - 31) * .55), 3.6))
corner = np.maximum(np.sqrt(np.clip(1 - (cx / pet) ** 2, 0, 1)) * 6 + 2 * (cx < pet), bump(cx, 5.2) * 1.1 + 6.5 * (cx < 5.2)); corner = np.where((cx > 6) & (cx < 7.3), corner - 2, corner)
h = np.maximum(h, np.maximum(corner, leaf + 2 * (leaf > 0))); a = np.maximum(a, ((cx < pet) | (leaf > 0)).astype(float))
im = Image.fromarray(metal(nd.gaussian_filter(h * K, .8), nd.gaussian_filter(a, .7)))
sh = np.zeros((N, N, 4), "uint8"); sh[..., 3] = (nd.gaussian_filter(a, 4 * K) * 230).clip(0, 150); sh[..., :3] = (12, 7, 3)
sh[e < 1.2, 3] = 0; base = Image.fromarray(sh); base.alpha_composite(im); down(base, K).save(OUT + "ui_frame.png")
# ---- круглі кнопки ----
def disc(n, R, ring, face, press=0, glow=0):
    N = n * K; yy, xx = np.mgrid[0:N, 0:N] / K; d = np.hypot(xx - n / 2, yy - n / 2)
    h = np.maximum(bump(d - (R - ring), ring), bump(d - (R - ring * 2.7), ring * .28)); a = (d < R).astype(float)
    m = metal(nd.gaussian_filter(h * K, .8), nd.gaussian_filter(a, .7))
    inner = R - ring * 2; f = np.clip(1 - d / inner, 0, 1)[..., None]; top = np.clip((n / 2 - (yy if not press else n - yy)) / inner * .5 + .5, 0, 1)[..., None]
    c = np.array(face, float) * (.62 + .50 * top + .22 * f + glow * .45 * f); c = c * (.93 + .14 * per((N, N), 6)[..., None])
    c *= (1 - .55 * np.exp(-((inner - d) / 3.2) ** 2))[..., None]
    out = np.where(((d < inner) & (np.abs(d - (R - ring * 2.7)) > ring * .28))[..., None], np.dstack([c, a * 255]), m).clip(0, 255).astype("uint8")
    s = np.zeros((N, N, 4), "uint8"); s[..., :3] = (10, 6, 3); s[..., 3] = (nd.gaussian_filter(np.roll(a, 3 * K, 0), 3 * K) * 170).astype("uint8")
    b = Image.fromarray(s); b.alpha_composite(Image.fromarray(out)); return down(b, K)
sheet = Image.new("RGBA", (384, 128))
for i, q in enumerate([dict(face=(74, 46, 30)), dict(face=(122, 74, 40), glow=1), dict(face=(58, 34, 22), press=1)]): sheet.paste(disc(128, 57, 5.5, **q), (128 * i, 0))
sheet.save(OUT + "ui_round.png")
# ---- медаль ----
def medal(glow):
    im = disc(256, 120, 9, (138, 34, 26), glow=glow); d = ImageDraw.Draw(im)
    big = Image.new("RGBA", (256 * 4,) * 2); d = ImageDraw.Draw(big); m = 512
    for i in range(48):
        t = i * math.pi / 24; q = 350 if i % 4 else 332; d.line([(m + math.cos(t) * q, m + math.sin(t) * q), (m + math.cos(t) * 372, m + math.sin(t) * 372)], fill=(250, 220, 150, 235), width=7 if i % 4 else 12)
    P, B, D = (250, 236, 200, 255), (214, 166, 84, 255), (54, 30, 16, 255)
    for y in (-216, 190): d.rounded_rectangle([m - 142, m + y, m + 142, m + y + 34], 14, fill=B, outline=D, width=8)
    for x in (-120, 104): d.rectangle([m + x, m - 184, m + x + 18, m + 192], fill=B, outline=D, width=5)
    glass = [(-88, -178), (88, -178), (80, -96), (16, -8), (16, 14), (80, 104), (88, 186), (-88, 186), (-80, 104), (-16, 14), (-16, -8), (-80, -96)]
    d.polygon([(m + x, m + y) for x, y in glass], fill=(252, 244, 222, 225)); d.line([(m + x, m + y) for x, y in glass + glass[:2]], fill=D, width=9, joint="curve")
    d.polygon([(m - 60, m - 86), (m + 60, m - 86), (m + 10, m - 10), (m - 10, m - 10)], fill=B); d.rectangle([m - 4, m - 12, m + 4, m + 120], fill=B); d.polygon([(m - 78, m + 180), (m + 78, m + 180), (m + 44, m + 132), (m, m + 104), (m - 44, m + 132)], fill=B)
    im.alpha_composite(big.resize((256, 256), Image.LANCZOS)); return im
s = Image.new("RGBA", (512, 256)); s.paste(medal(0), (0, 0)); s.paste(medal(1), (256, 0)); s.save(OUT + "ui_medal.png")
# ---- значки ----
ICONS = ["march", "camp", "ambush", "raid", "sortie", "goal", "lists", "help", "menu", "fight", "fall", "pay", "move", "siege", "plus", "minus", "gold", "all"]
C, Q = 96, 6
P, D, G, RD, O = (248, 232, 194, 255), (44, 26, 14, 255), (220, 170, 82, 255), (188, 48, 34, 255), (232, 128, 44, 255)
sheet = Image.new("RGBA", (C * len(ICONS), C))
class Pen:
    def __init__(s): s.im = Image.new("RGBA", (C * Q,) * 2); s.d = ImageDraw.Draw(s.im)
    def poly(s, p, f=P, w=3): p = [(x * Q, y * Q) for x, y in p]; s.d.polygon(p, fill=f); w and s.d.line(p + p[:2], fill=D, width=int(w * Q), joint="curve")
    def line(s, p, w=5, f=P, o=2.4):
        p = [(x * Q, y * Q) for x, y in p]
        for ww, ff in ((w + o * 2, D), (w, f)):
            s.d.line(p, fill=ff, width=int(ww * Q), joint="curve")
            for x, y in (p[0], p[-1]): s.d.ellipse([x - ww * Q / 2, y - ww * Q / 2, x + ww * Q / 2, y + ww * Q / 2], fill=ff)
    def oval(s, x, y, a, b, f=P, w=3): s.d.ellipse([(x - a) * Q, (y - b) * Q, (x + a) * Q, (y + b) * Q], fill=f, outline=D if w else None, width=int(w * Q))
def boot(p, x, y, k):
    q = [(0, 0), (16, 0), (17, 24), (34, 32), (37, 42), (0, 42), (-1, 24)]; p.poly([(x + a * k, y + b * k) for a, b in q]); p.poly([(x - 1 * k, y + 42 * k), (x + 38 * k, y + 42 * k), (x + 38 * k, y + 47 * k), (x - 1 * k, y + 47 * k)], G, 2.4); p.poly([(x - 2 * k, y - 3 * k), (x + 18 * k, y - 3 * k), (x + 18 * k, y + 6 * k), (x - 2 * k, y + 6 * k)], G, 2.4)
def tent(p): p.poly([(12, 74), (48, 22), (84, 74)]); p.poly([(48, 22), (84, 74), (60, 74)], G, 2.6); p.poly([(40, 74), (48, 46), (56, 74)], D, 0); p.line([(48, 22), (48, 12)], 3, P, 2); p.poly([(49, 11), (65, 16), (49, 21)], RD, 2)
def swords(p):
    for s in (-1, 1):
        X = lambda u, v: (48 + s * (u * .707 - v * .707), 48 - (u * .707 + v * .707)); g = lambda u, v: X(u, v)
        p.poly([g(-14, -3.6), g(38, -3), g(46, 0), g(38, 3), g(-14, 3.6)], (232, 232, 226, 255), 2.4); p.poly([g(-19, -12), g(-14, -12), g(-14, 12), g(-19, 12)], G, 2.2); p.poly([g(-34, -3), g(-19, -3), g(-19, 3), g(-34, 3)], (140, 84, 46, 255), 2.2); p.oval(*g(-37, 0), 4, 4, G, 2)
def flame(p, x=48, y=84, k=1.0):
    for z, f in ((1, RD), (.72, O), (.42, (252, 222, 120, 255))):
        q = [(0, 0), (-20, -7), (-27, -25), (-17, -42), (-15, -30), (-8, -50), (-2, -72), (9, -52), (13, -36), (18, -46), (26, -24), (19, -6)]; p.poly([(x + a * k * z, y + b * k * z) for a, b in q], f, 3 if z == 1 else 0)
def tower(p, x, y, w, hh, f=P):
    p.poly([(x, y), (x + w, y), (x + w, y - hh), (x, y - hh)], f); u = w / 5
    for i in (0, 2, 4): p.poly([(x + i * u, y - hh), (x + (i + 1) * u, y - hh), (x + (i + 1) * u, y - hh - u * 1.2), (x + i * u, y - hh - u * 1.2)], f, 2.4)
def coin(p, x, y, a, f=G): p.oval(x, y, a, a, f, 3); p.oval(x, y, a * .68, a * .68, None, 1.6); p.line([(x, y - a * .36), (x, y + a * .36)], 3, P, 0)
def draw(n, p):
    if n == "march": boot(p, 40, 24, 1.05); [p.line([(9 + d, 40 + d * .0), (28 + d * .4, 40)], 4) for d in (0,)]; p.line([(6, 54), (28, 54)], 4); p.line([(12, 67), (30, 67)], 4)
    elif n == "camp": tent(p)
    elif n == "ambush": p.poly([(8, 50), (26, 33), (48, 27), (70, 33), (88, 50), (70, 65), (48, 70), (26, 65)]); p.oval(48, 49, 15, 15, G); p.oval(48, 49, 6.5, 6.5, D, 0); p.line([(20, 25), (13, 16)], 3.6); p.line([(48, 18), (48, 8)], 3.6); p.line([(76, 25), (83, 16)], 3.6)
    elif n == "raid": flame(p, 48, 86, 1.06)
    elif n == "sortie": tower(p, 10, 80, 22, 50); tower(p, 64, 80, 22, 50); p.poly([(30, 80), (66, 80), (66, 42), (30, 42)], P); p.poly([(36, 80), (36, 60), (48, 50), (60, 60), (60, 80)], D, 0); p.line([(48, 86), (48, 64)], 5, RD); p.poly([(38, 80), (48, 93), (58, 80)], RD, 2.4)
    elif n == "goal":
        for s in (-1, 1):
            for i in range(7): t = .35 + i * .36; x, y = 48 + s * math.sin(t) * 33, 50 + math.cos(t) * 33; a = t * s; p.poly([(x - 5 * math.cos(a), y + 5 * math.sin(a)), (x + 11 * math.sin(a + s * .9), y + 11 * math.cos(a + .9 * s) * -1 * .9), (x + 5 * math.cos(a), y - 5 * math.sin(a))], (150, 172, 84, 255), 2)
        p.poly([(27, 60), (24, 34), (37, 45), (48, 27), (59, 45), (72, 34), (69, 60)], G); p.poly([(27, 60), (69, 60), (69, 68), (27, 68)], G, 2.6)
    elif n == "lists": p.poly([(22, 14), (74, 14), (74, 82), (22, 82)]); [p.line([(31, y), (65, y)], 3.4, D, 0) for y in (28, 40, 52)]; p.oval(60, 72, 11, 11, RD)
    elif n == "menu": [p.line([(20, y), (76, y)], 8) for y in (28, 48, 68)]
    elif n == "fight": swords(p)
    elif n == "fall": tower(p, 28, 84, 40, 46); p.poly([(41, 84), (41, 68), (48, 60), (55, 68), (55, 84)], D, 0); p.line([(48, 30), (48, 8)], 3.4); p.poly([(50, 8), (74, 14), (50, 22)], RD, 2.4)
    elif n == "pay": coin(p, 36, 60, 22); coin(p, 62, 40, 22); 
    elif n == "gold": coin(p, 48, 48, 34)
    elif n == "move": p.line([(30, 86), (30, 12)], 4.5); p.poly([(33, 12), (80, 19), (70, 31), (80, 44), (33, 48)], RD)
    elif n == "siege": tower(p, 52, 80, 34, 44); tent2 = [(6, 82), (27, 46), (48, 82)]; p.poly(tent2, G); p.poly([(21, 82), (27, 62), (33, 82)], D, 0)
    elif n == "plus": p.line([(24, 48), (72, 48)], 11); p.line([(48, 24), (48, 72)], 11); p.line([(26, 48), (70, 48)], 9, P, 0)
    elif n == "minus": p.line([(24, 48), (72, 48)], 11)
    elif n == "all": p.oval(48, 48, 34, 34, (120, 160, 168, 255)); p.oval(48, 48, 14, 34, None, 2.6); p.line([(15, 48), (81, 48)], 2.4, D, 0); p.line([(20, 31), (76, 31)], 2, D, 0); p.line([(20, 65), (76, 65)], 2, D, 0)
    elif n == "help":
        from PIL import ImageFont
        f = ImageFont.truetype(os.path.join(os.path.dirname(OUT), "../../fonts/Lora-Variable.ttf") if os.path.exists(os.path.join(os.path.dirname(OUT), "../../fonts/Lora-Variable.ttf")) else [os.path.join(os.path.dirname(OUT), "../../fonts", q) for q in os.listdir(os.path.join(os.path.dirname(OUT), "../../fonts")) if q.endswith("ttf")][0], 78 * Q); p.d.text((48 * Q, 48 * Q), "?", font=f, fill=P, anchor="mm", stroke_width=int(3.4 * Q), stroke_fill=D)
for i, n in enumerate(ICONS): p = Pen(); draw(n, p); sheet.paste(p.im.resize((C, C), Image.LANCZOS), (C * i, 0))
sheet.save(OUT + "ui_icons.png"); print("оздоба готова")
