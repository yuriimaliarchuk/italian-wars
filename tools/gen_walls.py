"""Фактури для хат: колір і висота (альфа), кожна плитка — 2 × 2 м без швів. Запуск: python3 tools/gen_walls.py"""
import numpy as np, os
from PIL import Image
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/battle")
rng = np.random.default_rng(5); N = 512
yy, xx = np.mgrid[0:N, 0:N]
def noise(p, lo=0, sx=1., sy=1.):
	fy = np.fft.fftfreq(N)[:, None] * N * sy; fx = np.fft.fftfreq(N)[None] * N * sx; r = np.hypot(fx, fy); r[0, 0] = 1
	x = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * r ** -p * (r > lo)).real
	return (x - x.min()) / (x.max() - x.min())
def save(name, rgb, h):
	Image.fromarray((np.clip(np.dstack([rgb, h]), 0, 1) * 255).astype(np.uint8), "RGBA").save(f"{OUT}/{name}.png", optimize=True)
def mix(a, b, k): return np.array(a) / 255. * (1 - k[..., None]) + np.array(b) / 255. * k[..., None]
def cells(rows, cols, shift):
	"""Черепиця: номер ряду, номер у ряду, місце всередині (0…1)."""
	v = yy / N * rows; r = np.floor(v).astype(int); u = xx / N * cols + shift * (r % 2); q = np.floor(u).astype(int) % cols
	return r % rows, q, u % 1., v % 1.
tint = lambda r, q, n=64: rng.uniform(size=(n, n))[r % n, q % n]

# «бобровий хвіст»: пласка черепиця з круглим краєм, кожен ряд зсунуто
r, q, u, v = cells(8, 12, .5)
edge = 1 - .30 * (1 - np.sqrt(np.clip(1 - (2 * u - 1) ** 2, 0, 1)))          # де кінчається круглий край
over = v > edge
r2, q2 = np.where(over, r + 1, r), np.where(over, np.floor(xx / N * 12 + .5 * ((r + 1) % 2)).astype(int) % 12, q)
k = tint(r2 % 8, q2); h = np.where(over, .25, .45 + .55 * v) - .5 * (np.abs(u - .5) > .465) * ~over
c = mix([118, 68, 50], [164, 102, 72], k * .75 + noise(1.2) * .25) * (1 - .55 * np.clip((v - edge) * 9 + 1, 0, 1) * over)[..., None] * (1 - .45 * ((np.abs(u - .5) > .46) & ~over))[..., None]
c = c * (1 - .28 * (tint(r2 % 8, q2) > .88))[..., None]
moss = np.clip(noise(1.6, 2) * 2.6 - 1.55, 0, 1); save("tiles", c * (1 - moss[..., None] * .5) + mix([70, 78, 40], [96, 98, 50], noise(.6)) * moss[..., None] * .5, h)

# «монахи й черниці»: жолоби Італії
r, q, u, v = cells(5, 9, 0.)
up = np.sin(np.pi * np.clip(u / .62, 0, 1)); low = u > .62; k = tint(r, q + 9 * low.astype(int))
h = np.where(low, .10 + .15 * ((u - .81) / .19) ** 2, .35 + .5 * up) + .14 * v
c = mix([150, 84, 54], [206, 148, 104], k * .7 + noise(1.1) * .3) * (.42 + .62 * np.where(low, .15, up ** .7))[..., None] * (1 - .5 * (v < .06))[..., None]
moss = np.clip(noise(1.5, 2) * 2.4 - 1.45, 0, 1); save("tiles_it", c * (1 - moss[..., None] * .4) + mix([104, 98, 62], [140, 132, 88], noise(.6)) * moss[..., None] * .4, h)

# солома: стебла вниз, шарами
st = noise(.75, 0, 1., 14.); sh = (yy / N * 4 + .10 * noise(1.4, 0, .5, 4.)) % 1.
c = mix([96, 82, 58], [178, 156, 112], np.clip(st * 1.5 - .25, 0, 1)) * (.62 + .45 * sh)[..., None]; c = c * (1 - .35 * np.clip(noise(1.7, 1) * 2 - .9, 0, 1))[..., None]
save("thatch", c, .25 + .45 * st + .3 * sh)

# буте: каміння врозсип на розчині
P = rng.uniform(0, N, (150, 2)); d1 = np.full((N, N), 1e9); d2 = d1.copy(); who = np.zeros((N, N), int)
for i, (py, px) in enumerate(P):
	dy = np.abs(yy - py); dx = np.abs(xx - px); d = np.hypot(np.minimum(dy, N - dy) * 1.35, np.minimum(dx, N - dx))
	new = d < d1; d2 = np.where(new, d1, np.minimum(d2, d)); who = np.where(new, i, who); d1 = np.where(new, d, d1)
gap = np.clip((d2 - d1) / 7., 0, 1); k = rng.uniform(size=150)[who]
c = mix([112, 104, 90], [168, 156, 134], k * .6 + noise(1.1) * .4) * (.80 + .3 * gap)[..., None]; c = np.where((gap < .32)[..., None], mix([150, 140, 118], [172, 162, 138], noise(.6)), c)
save("stone", c, gap ** .6 * (.7 + .3 * k) + noise(.8) * .12)

# тиньк: плями, тріщини, сколи
n = noise(1.5); crack = np.exp(-(np.abs(noise(2.1, 1) - .5) / .0022) ** 2) * np.clip(noise(2.0, 1) * 6 - 3.2, 0, 1)
c = mix([196, 182, 152], [226, 216, 190], n * .6 + noise(.5, 20) * .4); save("plaster", c * (1 - .38 * crack[..., None]), .55 + .25 * noise(.7, 6) + .15 * n - .5 * crack)

# дошки: вздовж стін, із волокном і щілинами
r = np.floor(xx / N * 9).astype(int); u = xx / N * 9 % 1; g = noise(.9, 0, 1., 12.); gap = np.clip(np.minimum(u, 1 - u) / .05, 0, 1)
c = mix([82, 60, 40], [136, 106, 74], np.clip(g * 1.3 - .3 + rng.uniform(-.25, .25, 9)[r], 0, 1)) * (.35 + .65 * gap)[..., None]
save("planks", c, gap * .6 + g * .4)
print("готово")
