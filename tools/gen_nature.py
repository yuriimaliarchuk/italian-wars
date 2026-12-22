"""Текстури землі й листя. Запуск: python3 tools/gen_nature.py"""
import numpy as np, cairocffi as cairo, os
from PIL import Image
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/battle")
rng = np.random.default_rng(4); N = 1024
def fft_noise(p, lo=0):
	f = np.fft.fftfreq(N) * N; r = np.hypot(*np.meshgrid(f, f)); r[0, 0] = 1
	x = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * r ** -p * (r > lo)).real
	return (x - x.min()) / (x.max() - x.min())
def strokes(n, length, w):
	"""Травинки, намальовані штрихами; плитка без швів."""
	s = cairo.ImageSurface(cairo.FORMAT_ARGB32, N, N); c = cairo.Context(s); c.set_source_rgb(0, 0, 0); c.paint()
	for i in range(n):
		x, y = rng.uniform(0, N, 2); a = rng.uniform(0, 6.283); l = length * rng.uniform(.5, 1.3); g = rng.uniform(.25, 1)
		dx, dy = np.cos(a) * l, np.sin(a) * l; bx, by = -dy * .25 * rng.uniform(-1, 1), dx * .25 * rng.uniform(-1, 1)
		for ox in (0, N, -N):
			for oy in (0, N, -N):
				if -60 < x + ox < N + 60 and -60 < y + oy < N + 60:
					c.set_source_rgba(g, g, g, .8); c.set_line_width(w * rng.uniform(.7, 1.3)); c.move_to(x + ox, y + oy); c.curve_to(x + ox + dx * .3 + bx, y + oy + dy * .3 + by, x + ox + dx * .7 + bx, y + oy + dy * .7 + by, x + ox + dx, y + oy + dy); c.stroke()
	return np.frombuffer(s.get_data(), np.uint8).reshape(N, N, 4)[..., 0] / 255.
grass = strokes(16000, 26, 2.2) * .75 + fft_noise(1.2, 3) * .25
dirt = fft_noise(1.5, 2) * .6 + fft_noise(.5, 60) * .4
peb = np.zeros((N, N)); yy, xx = np.mgrid[-9:10, -9:10]
for i in range(1500):
	x, y = rng.integers(0, N, 2); r = rng.uniform(1.5, 7); m = np.clip(1.2 - np.hypot(xx, yy) / r, 0, 1) ** .5 * rng.uniform(.5, 1); ix, iy = (x + xx) % N, (y + yy) % N; peb[iy, ix] = np.maximum(peb[iy, ix], m)
dirt = np.clip(dirt * .8 + peb * .35, 0, 1)
def norm(h, k): return np.clip(.5 + (np.roll(h, 1, 1) - np.roll(h, -1, 1)) * k, 0, 1), np.clip(.5 + (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * k, 0, 1)
gx, gy = norm(grass, .5); dx, dy = norm(dirt, 1.2)
Image.fromarray((np.dstack([grass, dirt, fft_noise(2.0, 1)]) * 255).astype(np.uint8)).save(OUT + "/ground.png")
Image.fromarray((np.dstack([gx, gy, dx, dy]) * 255).astype(np.uint8), "RGBA").save(OUT + "/ground_n.png")
# гілка з листям
S = 512; s = cairo.ImageSurface(cairo.FORMAT_ARGB32, S * 2, S); c = cairo.Context(s)
for k in range(2):
	for lay in range(3):
		for i in range(130):
			a = rng.uniform(0, 6.283); r = 205 * rng.uniform(0, 1) ** .55; x = S * k + S / 2 + np.cos(a) * r; y = S / 2 + np.sin(a) * r * .92
			g = rng.uniform(.45, .8) + lay * .14; c.save(); c.translate(x, y); c.rotate(a + rng.uniform(-1, 1)); L = rng.uniform(24, 40) if k == 0 else rng.uniform(26, 44); w = L * (.30 if k == 0 else .13)
			c.set_source_rgb(g * .80, g, g * .42); c.move_to(-L / 2, 0); c.curve_to(-L / 6, -w * 1.6, L / 4, -w, L / 2, 0); c.curve_to(L / 4, w, -L / 6, w * 1.6, -L / 2, 0); c.fill()
			c.set_source_rgba(g * .5, g * .65, g * .25, .6); c.set_line_width(1.2); c.move_to(-L / 2, 0); c.line_to(L / 2, 0); c.stroke(); c.restore()
a = np.frombuffer(s.get_data(), np.uint8).reshape(S, S * 2, 4).astype(float); al = a[..., 3:] / 255; rgb = np.where(al > 0, a[..., 2::-1] / np.maximum(al, .01), 0)
solid = np.where(al > .5, rgb, np.array([120., 150., 65.]))
Image.fromarray(np.dstack([np.clip(solid, 0, 255), a[..., 3]]).astype(np.uint8), "RGBA").save(OUT + "/leaves.png")
