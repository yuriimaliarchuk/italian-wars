"""Гілки з листям для крон: ліворуч широколиста, праворуч вузьколиста. Запуск: python3 tools/gen_leaves.py
Гілка росте знизу вгору: крона ставить картку основою до стовбура, тож по краях видно кінчики гілок, а не кола."""
import numpy as np, cairocffi as cairo, os, math
from PIL import Image
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/battle")
rng = np.random.default_rng(11); S = 1024
s = cairo.ImageSurface(cairo.FORMAT_ARGB32, S * 2, S); c = cairo.Context(s)

def leaf(x, y, a, L, slim, g):
	w = L * slim
	c.save(); c.translate(x, y); c.rotate(a)
	warm = rng.uniform(-.06, .10)
	c.set_source_rgb(g * (.80 + warm), g, g * (.44 - warm * .5))
	c.move_to(0, 0); c.curve_to(L * .25, -w * 1.25, L * .7, -w, L, 0); c.curve_to(L * .7, w, L * .25, w * 1.25, 0, 0); c.fill()
	# половина листка в тіні, жилка світліша
	c.set_source_rgba(0, 0, 0, .16); c.move_to(0, 0); c.curve_to(L * .25, w * 1.25, L * .7, w, L, 0); c.close_path(); c.fill()
	c.set_source_rgba(min(1, g * 1.15), min(1, g * 1.3), g * .7, .55); c.set_line_width(1.6); c.move_to(0, 0); c.line_to(L * .9, 0); c.stroke()
	c.restore()

def twig(x, y, a, L, w, depth, k, out):
	"""Гілочка кроками; out збирає місця для листя."""
	n = 7
	for i in range(n):
		a += rng.uniform(-.16, .16); nx, ny = x + math.cos(a) * L / n, y + math.sin(a) * L / n
		c.set_source_rgb(.30, .27, .17); c.set_line_width(max(2.0, w * (1 - i / n * .7))); c.set_line_cap(cairo.LINE_CAP_ROUND)
		c.move_to(x, y); c.line_to(nx, ny); c.stroke(); x, y = nx, ny
		if depth and i >= (1 if depth == 1 else 0):
			side = 1 if (i % 2) else -1
			twig(x, y, a + side * rng.uniform(.55, 1.0), L * rng.uniform(.42, .60) * (1 - i / n * .35), w * .55, depth - 1, k, out)
		if depth < 2:
			for q in range(4 if k == 0 else 5): out.append((x, y, a + rng.choice([-1, 1]) * rng.uniform(.3, 1.25), depth))
	for q in range(3): out.append((x, y, a + rng.uniform(-.7, .7), 0))

for k in range(2):
	c.save(); c.rectangle(S * k + 6, 6, S - 12, S - 12); c.clip()
	out = []
	for t in range(5): twig(S * k + S / 2 + (t - 2) * 14, S - 20, -math.pi / 2 + (t - 2) * .36 + rng.uniform(-.06, .06), S * [.42, .58, .66, .58, .42][t], 9, 2, k, out)
	rng.shuffle(out)
	for i, (x, y, a, d) in enumerate(out):
		if rng.random() < .15: continue
		lay = i / len(out)              # нижні шари темніші, верхні світліші
		leaf(x, y, a, rng.uniform(26, 42) if k == 0 else rng.uniform(30, 48), .30 if k == 0 else .13, .40 + .42 * lay + rng.uniform(-.08, .12))
	c.restore()
a = np.frombuffer(s.get_data(), np.uint8).reshape(S, S * 2, 4).astype(float); al = a[..., 3:] / 255
rgb = np.where(al > 0, a[..., 2::-1] / np.maximum(al, .01), 0); solid = np.where(al > .5, rgb, np.array([105., 128., 62.]))
Image.fromarray(np.dstack([np.clip(solid, 0, 255), a[..., 3]]).astype(np.uint8), "RGBA").save(OUT + "/leaves.png", optimize=True)
print("листя вкриває %.0f%% і %.0f%%" % tuple(100 * (a[:, S * k:S * k + S, 3] > 100).mean() for k in range(2)))
