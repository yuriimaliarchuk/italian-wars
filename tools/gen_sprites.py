"""Тимчасові спрайти бійців (поки нема намальованих). Запуск: python3 tools/gen_sprites.py
Пурпур #d010d0 і його відтінки гра перефарбовує в колір формації — у своїх малюнках роби так само.
units.png   — 4 стовпці (стоїть, крок 1, крок 2, б'є/стріляє) × 15 рядків: 5 родів (піка, аркебуза, меч, алебарда, стрілець із мечем) збоку, ті самі 5 зі спини, ті самі 5 в обличчя, клітинка 128×160.
riders.png  — 4 стовпці × 6 рядків (зі списом: збоку, зі спини, в обличчя; з пістолем: так само), клітинка 224×208. corpses.png — 4 × 1, клітинка 160×96. Збоку всі дивляться праворуч. Піки й аркебузи малює гра (3D), на спрайті їх нема."""
import cairocffi as cairo, math, os
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/battle")
INK = (.13, .09, .07); SKIN = (.87, .68, .52); STEEL = (.70, .73, .77); STEEL_D = (.48, .51, .56)
CL = (.82, .06, .82); CLD = (.52, .04, .52); CREAM = (.93, .87, .72); LEATH = (.45, .29, .17); WOOD = (.55, .38, .22)

def path(c, pts, close=True):
	c.move_to(*pts[0])
	for p in pts[1:]:
		c.line_to(*p) if len(p) == 2 else c.curve_to(*p)
	if close: c.close_path()

def fs(c, col, w=2.6):
	c.set_source_rgb(*col); c.fill_preserve(); c.set_source_rgb(*INK); c.set_line_width(w); c.stroke()

def line(c, a, b, col, w, ink=2.4):
	for cc, ww in ((INK, w + ink * 2), (col, w)):
		c.set_source_rgb(*cc); c.set_line_width(ww); c.move_to(*a); c.line_to(*b); c.stroke()

def poly(c, pts, col, w=2.6): path(c, pts); fs(c, col, w)
def oval(c, x, y, rx, ry, col, w=2.6):
	c.save(); c.translate(x, y); c.scale(rx, ry); c.arc(0, 0, 1, 0, 7); c.restore(); fs(c, col, w)

def hatch(c, x0, y0, x1, y1, n):
	"""Штрихування тіні, як на гравюрі."""
	c.set_source_rgba(*INK, .5); c.set_line_width(1.1)
	for i in range(n):
		y = y0 + (y1 - y0) * i / n
		c.move_to(x0, y); c.line_to(x1, y - 4); c.stroke()

def leg(c, hx, hy, fx, fy, back):
	kx, ky = (hx + fx) / 2 + 3, (hy + fy) / 2 - 2
	line(c, (kx, ky), (fx, fy - 4), CREAM if not back else (.74, .68, .55), 6.5)
	poly(c, [(fx - 5, fy - 7), (fx + 4, fy - 7), (fx + 12, fy - 1), (fx + 12, fy + 2), (fx - 6, fy + 2)], LEATH if not back else (.3, .19, .12), 2.2)
	# широкі розрізні штани
	poly(c, [(hx - 9, hy - 4), (hx + 9, hy - 4), (kx + 10, ky + 3), (kx - 9, ky + 3)], CL if not back else CLD)
	c.set_source_rgb(*CREAM); c.set_line_width(2)
	if not back:
		for d in (-4, 2): c.move_to(hx + d, hy); c.line_to(kx + d, ky); c.stroke()

STEP = [((56, 152), (70, 152)), ((44, 150), (80, 152)), ((60, 152), (66, 146)), ((46, 152), (84, 152))]

def arm(c, sx, sy, ex, ey, hx, hy, col=CL):
	line(c, (ex, ey), (hx, hy), CREAM, 6)
	line(c, (sx, sy), (ex, ey), col, 11)
	c.set_source_rgb(*CREAM); c.set_line_width(1.8)
	for k in (.3, .65):
		x, y = sx + (ex - sx) * k, sy + (ey - sy) * k
		c.move_to(x - 3, y - 4); c.line_to(x + 3, y + 4); c.stroke()
	oval(c, hx, hy, 4.4, 4.4, SKIN, 2)

def head(c, kind, x=66, y=38):
	oval(c, x, y, 10.5, 12, SKIN)
	poly(c, [(x + 2, y + 5), (x + 10, y + 4), (x + 9, y + 15), (x + 1, y + 11)], (.35, .22, .13), 1.8)   # борода
	c.set_source_rgb(*INK); c.arc(x + 6, y - 1, 1.6, 0, 7); c.fill()
	if kind == "morion":
		path(c, [(x - 12, y - 4), (x - 12, y - 20, x + 12, y - 20, x + 12, y - 4)]); fs(c, STEEL)
		path(c, [(x - 8, y - 14), (x - 4, y - 27, x + 6, y - 27, x + 10, y - 12)]); fs(c, STEEL_D, 2)
		path(c, [(x - 20, y - 9), (x - 8, y - 1, x + 8, y - 1, x + 21, y - 9), (x + 10, y + 2, x - 10, y + 2, x - 20, y - 9)]); fs(c, STEEL)
	elif kind == "hat":
		path(c, [(x - 10, y - 6), (x - 11, y - 22, x + 9, y - 23, x + 10, y - 6)]); fs(c, LEATH)
		path(c, [(x - 22, y - 8), (x - 8, y - 2, x + 10, y - 2, x + 23, y - 11), (x + 8, y - 9, x - 8, y - 9, x - 22, y - 8)]); fs(c, LEATH)
		path(c, [(x - 6, y - 13), (x - 16, y - 30, x - 26, y - 26, x - 28, y - 14), (x - 22, y - 20, x - 14, y - 18, x - 6, y - 9)]); fs(c, CREAM, 2)
	elif kind == "beret":
		path(c, [(x - 19, y - 7), (x - 20, y - 22, x + 20, y - 24, x + 20, y - 9), (x + 8, y - 5, x - 8, y - 4, x - 19, y - 7)]); fs(c, CL)
		for dx in (-10, -3):
			path(c, [(x + dx, y - 16), (x + dx - 8, y - 38, x + dx - 22, y - 34, x + dx - 24, y - 20), (x + dx - 14, y - 27, x + dx - 8, y - 22, x + dx + 3, y - 14)]); fs(c, CREAM, 2)

def torso(c, armor):
	poly(c, [(50, 54), (76, 54), (80, 72), (76, 96), (50, 96), (47, 72)], STEEL if armor else CL)
	if armor:
		c.set_source_rgb(1, 1, 1); c.set_line_width(2.5); c.move_to(70, 60); c.line_to(72, 86); c.stroke()
		poly(c, [(47, 92), (79, 92), (84, 106), (43, 106)], STEEL_D)
	else:
		c.set_source_rgb(*CREAM); c.set_line_width(2)
		for x in (56, 63, 70): c.move_to(x, 60); c.line_to(x + 1, 88); c.stroke()
		poly(c, [(47, 90), (79, 90), (82, 102), (44, 102)], CLD)
	hatch(c, 50, 62, 57, 94, 7)

def foot(c, row, f):
	(b, a) = STEP[f]
	leg(c, 60, 104, *b, True); leg(c, 65, 104, *a, False)
	act = f == 3
	if row == 0:      # піка сама малюється у 3D; тут лише руки, що її тримають
		if act: arm(c, 54, 62, 46, 78, 60, 82, CLD)
		torso(c, True); head(c, "morion")
		if act: arm(c, 70, 62, 82, 74, 94, 76)
		else: arm(c, 70, 62, 80, 76, 82, 64); arm(c, 56, 64, 62, 84, 80, 90)
	elif row == 1:
		torso(c, False); head(c, "hat")
		c.set_source_rgb(*LEATH); c.set_line_width(5); c.move_to(51, 58); c.line_to(78, 94); c.stroke()
		for k in range(4): oval(c, 55 + k * 6.4, 66 + k * 8.5, 2.6, 4, WOOD, 1.6)
		if act:
			arm(c, 72, 62, 82, 76, 90, 60)
		else:
			arm(c, 70, 62, 84, 74, 82, 88)
	elif row == 4:    # стрілець із мечем, аркебуза за спиною
		line(c, (40, 96), (72, 50), WOOD, 5); torso(c, False); head(c, "hat")
		if act: line(c, (90, 62), (126, 40), (.9, .92, .95), 3.4); arm(c, 70, 62, 80, 74, 90, 64)
		else: line(c, (84, 78), (100, 44), (.9, .92, .95), 3.4); arm(c, 70, 62, 80, 80, 84, 78)
	elif row == 2:
		torso(c, True); head(c, "morion")
		if act: line(c, (92, 60), (126, 44), (.9, .92, .95), 3.4); arm(c, 54, 60, 74, 56, 90, 61)
		else: line(c, (50, 90), (30, 62), (.9, .92, .95), 3.4); arm(c, 54, 62, 46, 76, 50, 90)
		oval(c, 84, 78, 15, 20, CL, 3); oval(c, 84, 78, 10, 14, STEEL, 2); oval(c, 86, 78, 3.5, 4.5, STEEL_D, 1.6)
	else:
		torso(c, False); head(c, "beret")
		a, b = ((40, 96), (118, 40)) if act else ((84, 140), (80, 4))
		line(c, a, b, WOOD, 4)
		c.save(); c.translate(*b); c.rotate(math.atan2(b[1] - a[1], b[0] - a[0]))
		poly(c, [(-22, 3), (-10, 3), (-4, 17), (-28, 17)], STEEL, 2.2); poly(c, [(-16, -3), (-10, -3), (-18, -13)], STEEL, 2); poly(c, [(-4, -3), (14, 0), (-4, 3)], STEEL, 2)
		c.restore()
		if act: arm(c, 56, 64, 52, 82, 60, 82, CLD); arm(c, 72, 62, 84, 70, 92, 59)
		else: arm(c, 70, 62, 84, 74, 82, 62); arm(c, 58, 64, 66, 86, 83, 92)

def foot_fb(c, row, f, back):
	"""Той самий боєць зі спини (back) або в обличчя."""
	act = f == 3; lift = {0: (0, 0), 1: (8, 0), 2: (0, 8), 3: (2, 0)}[f]
	for i, x in enumerate((54, 74)):
		fy = 152 - lift[i]
		line(c, (x, 128), (x, fy - 4), CREAM, 6.5); oval(c, x, fy - 2, 7, 4.5, LEATH, 2.2)
		poly(c, [(x - 10, 100), (x + 10, 100), (x + 11, 130 - lift[i] / 2), (x - 11, 130 - lift[i] / 2)], CL if i else CLD)
		c.set_source_rgb(*CREAM); c.set_line_width(2)
		for d in (-4, 3): c.move_to(x + d, 104); c.line_to(x + d, 126 - lift[i] / 2); c.stroke()
	armor = row in (0, 2)
	poly(c, [(46, 54), (82, 54), (84, 74), (79, 98), (49, 98), (44, 74)], STEEL if armor else CL)
	if armor:
		c.set_source_rgb(*INK); c.set_line_width(1.6); c.move_to(64, 56); c.line_to(64, 96); c.stroke()
		if back: line(c, (50, 56), (74, 96), LEATH, 3, 1); line(c, (78, 56), (54, 96), LEATH, 3, 1)
		poly(c, [(46, 94), (82, 94), (87, 107), (41, 107)], STEEL_D)
	else:
		c.set_source_rgb(*CREAM); c.set_line_width(2)
		for x in (54, 64, 74): c.move_to(x, 60); c.line_to(x, 90); c.stroke()
		poly(c, [(47, 92), (81, 92), (84, 104), (44, 104)], CLD)
		if row in (1, 4): line(c, (48, 58), (80, 94), LEATH, 5, 1.4)
	hatch(c, 46, 62, 54, 94, 7)
	r, l = (1, -1) if back else (-1, 1)          # де на картинці права й ліва рука
	X = lambda s, d: 64 + s * d
	if row == 0: arm(c, X(r, 19), 61, X(r, 25), 78, X(r, 16), 66 if not act else 80); arm(c, X(l, 19), 61, X(l, 24), 80, X(l, 6), 84)
	elif row == 1:
		if act: arm(c, X(r, 19), 61, X(r, 29), 68, X(r, 14), 56); arm(c, X(l, 19), 61, X(l, 24), 70, X(r, 4), 55)
		else: arm(c, X(r, 19), 61, X(r, 26), 80, X(r, 18), 88); arm(c, X(l, 19), 61, X(l, 24), 82, X(l, 22), 98)
	elif row in (2, 4):
		tip = (X(r, 44), 30) if not act else (X(r, 10), 20)
		line(c, (X(r, 28), 74 if not act else 52), tip, (.9, .92, .95), 3.4)
		arm(c, X(r, 19), 61, X(r, 30), 74 if not act else 62, X(r, 28), 74 if not act else 52)
		if row == 2:
			oval(c, X(l, 22), 80, 13, 19, CL, 3); oval(c, X(l, 22), 80, 8, 13, STEEL if not back else LEATH, 2)
		else: arm(c, X(l, 19), 61, X(l, 25), 80, X(l, 22), 96)
	else:
		a, b = ((X(r, 24), 140), (X(r, 26), 6)) if not act else ((X(r, 30), 118), (X(l, 6), 8))
		line(c, a, b, WOOD, 4)
		poly(c, [(b[0] - 3, b[1] + 6), (b[0] + r * 18, b[1] + 2), (b[0] + r * 18, b[1] + 24), (b[0] - 3, b[1] + 20)], STEEL, 2.2)
		arm(c, X(r, 19), 61, X(r, 30), 72, X(r, 25), 62); arm(c, X(l, 19), 61, X(l, 22), 82, X(r, 14), 92)
	oval(c, 64, 38, 11, 12, SKIN if not back else (.35, .22, .13))
	if not back:
		c.set_source_rgb(*INK)
		for d in (-4, 4): c.arc(64 + d, 37, 1.6, 0, 7); c.fill()
		poly(c, [(57, 43), (71, 43), (69, 54), (64, 57), (59, 54)], (.35, .22, .13), 1.8)
	if row in (0, 2):
		path(c, [(52, 34), (52, 16, 76, 16, 76, 34)]); fs(c, STEEL); line(c, (64, 11), (64, 26), STEEL_D, 3, 1.6)
		path(c, [(44, 33), (54, 38, 74, 38, 84, 33), (74, 29, 54, 29, 44, 33)]); fs(c, STEEL)
	elif row in (1, 4):
		path(c, [(53, 32), (52, 14, 76, 14, 75, 32)]); fs(c, LEATH); path(c, [(40, 31), (54, 38, 74, 38, 88, 31), (74, 27, 54, 27, 40, 31)]); fs(c, LEATH)
		path(c, [(X(l, 8), 25), (X(l, 16), 8, X(l, 28), 10, X(l, 30), 24), (X(l, 22), 18, X(l, 14), 22, X(l, 8), 29)]); fs(c, CREAM, 2)
	else:
		path(c, [(43, 32), (44, 16, 84, 16, 85, 32), (74, 36, 54, 36, 43, 32)]); fs(c, CL)
		for d in (6, 13): path(c, [(X(l, d), 22), (X(l, d + 6), 2, X(l, d + 18), 4, X(l, d + 20), 18), (X(l, d + 12), 13, X(l, d + 6), 18, X(l, d), 26)]); fs(c, CREAM, 2)

def pistol(c, h, tip):
	line(c, h, tip, WOOD, 4.5); line(c, ((h[0] + tip[0]) / 2, (h[1] + tip[1]) / 2), tip, STEEL_D, 3)

def rider_fb(c, f, back, pis=False):
	HO = (.36, .24, .16); HD = (.24, .16, .11); up = {0: (0, 0), 1: (14, 0), 2: (0, 14), 3: (6, 0)}[f]; r = 1 if back else -1
	for i, x in enumerate((92, 132)): line(c, (x, 140), (x, 196 - up[i]), HO if i else HD, 10)
	path(c, [(78, 100), (74, 160, 88, 166, 112, 166), (136, 166, 150, 160, 146, 100), (134, 84, 90, 84, 78, 100)]); fs(c, CL, 3)
	c.set_source_rgb(*CREAM); c.set_line_width(3); c.move_to(80, 150); c.curve_to(92, 158, 132, 158, 144, 150); c.stroke()
	if back: poly(c, [(104, 104), (120, 104), (122, 156), (112, 168), (102, 156)], HD)
	for x in (80, 144): line(c, (x, 98), (x + (4 if x < 100 else -4), 134), STEEL, 11); oval(c, x + (4 if x < 100 else -4), 138, 8, 5, STEEL_D, 2.4)
	poly(c, [(92, 54), (132, 54), (136, 80), (128, 106), (96, 106), (88, 80)], STEEL, 3); poly(c, [(90, 98), (134, 98), (138, 112), (86, 112)], STEEL_D)
	c.set_source_rgb(*INK); c.set_line_width(1.8); c.move_to(112, 58); c.line_to(112, 96); c.stroke()
	oval(c, 112, 38, 13, 14, STEEL, 3)
	if not back: c.set_source_rgb(*INK); c.rectangle(102, 35, 20, 3.4); c.fill()
	path(c, [(110, 25), (104, 2, 80, 6, 82, 28), (92, 16, 104, 20, 116, 28)]); fs(c, CL, 2.4)
	x = 112 + r * 34
	if pis: pistol(c, (x, 86), (x + r * 3, 50) if f == 3 else (x - r * 2, 64))
	elif f == 3: line(c, (x, 86), (x - r * 8, 40), CREAM, 5)
	else: line(c, (x, 100), (x + r * 4, 0), CREAM, 4.6)
	arm(c, 112 + r * 20, 64, 112 + r * 32, 82, x, 86, STEEL); arm(c, 112 - r * 20, 64, 112 - r * 28, 84, 112 - r * 12, 96, STEEL)
	if not back:
		poly(c, [(98, 86), (126, 86), (124, 126), (118, 144), (106, 144), (100, 126)], HO, 3); poly(c, [(103, 88), (121, 88), (117, 132), (107, 132)], STEEL, 2.2)
		for d in (-10, 10): poly(c, [(112 + d - 4, 88), (112 + d + 4, 88), (112 + d * 1.3, 74)], HD, 2)

def rider(c, f, pis=False):
	g = [((62, 74), (150, 160)), ((36, 92), (128, 192)), ((82, 66), (146, 170)), ((44, 84), (170, 192))][f]
	yb = 198 if f in (0,) else 192
	HO = (.36, .24, .16); HD = (.24, .16, .11)
	for i, (hx, fx) in enumerate(((66, g[0][0]), (142, g[1][0]))): line(c, (hx, 140), (fx - 4, yb - 4), HD, 10)
	path(c, [(48, 104), (40, 134, 66, 150, 104, 146), (140, 150, 164, 138, 160, 108), (140, 92, 76, 92, 48, 104)]); fs(c, HO, 3)
	poly(c, [(50, 106), (36, 120), (30, 156), (42, 146), (54, 122)], HD)                                # хвіст
	poly(c, [(144, 118), (160, 62), (182, 50), (206, 78), (200, 88), (178, 82), (168, 126)], HO, 3)     # шия й голова
	poly(c, [(166, 60), (184, 50), (206, 78), (198, 84)], STEEL, 2.4)                                   # налобник
	poly(c, [(150, 110), (158, 66), (150, 64), (140, 100)], HD, 2)
	path(c, [(46, 100), (40, 140, 58, 148, 92, 148), (96, 126), (118, 126), (124, 148), (158, 146, 168, 130, 162, 104), (120, 92, 80, 92, 46, 100)]); fs(c, CL, 3)  # попона
	c.set_source_rgb(*CREAM); c.set_line_width(3); c.move_to(48, 132); c.curve_to(56, 142, 70, 142, 92, 141); c.move_to(124, 141); c.curve_to(142, 141, 156, 138, 163, 126); c.stroke()
	for i, (hx, fx) in enumerate(((60, g[0][1]), (150, g[1][1]))):
		line(c, (hx, 144), ((hx + fx) / 2 + 4, 168), HO, 11); line(c, ((hx + fx) / 2 + 4, 168), (fx, yb), HO, 7)
	line(c, (106, 104), (118, 134), STEEL, 13); poly(c, [(112, 134), (128, 134), (138, 142), (112, 142)], STEEL_D, 2.4)
	poly(c, [(88, 56), (118, 56), (122, 80), (116, 106), (90, 106), (84, 78)], STEEL, 3)
	poly(c, [(86, 98), (120, 98), (126, 114), (82, 114)], STEEL_D)
	oval(c, 105, 40, 13, 14, STEEL, 3); c.set_source_rgb(*INK); c.rectangle(108, 36, 11, 3.4); c.fill()
	path(c, [(100, 27), (92, 4, 70, 6, 66, 26), (78, 16, 90, 22, 104, 30)]); fs(c, CL, 2.4)
	if pis:
		h = (142, 70) if f == 3 else (124, 90)
		pistol(c, h, (182, 62) if f == 3 else (140, 62)); arm(c, 112, 64, (h[0] + 104) / 2 - 4, 82, h[0], h[1], STEEL)
	elif f == 3: line(c, (70, 82), (223, 70), CREAM, 4.6); arm(c, 112, 64, 104, 82, 124, 78, STEEL)
	else: line(c, (118, 100), (128, 0), CREAM, 4.6); arm(c, 112, 64, 104, 84, 120, 92, STEEL)

def corpse(c, k):
	c.translate(80, 50); c.rotate(-.15 + k * .1)
	if k == 3:
		c.scale(1.25, 1.1); path(c, [(-52, 0), (-46, -26, 34, -26, 44, -6), (62, -22), (72, -8), (50, 12), (30, 18, -40, 20, -52, 0)]); fs(c, (.34, .23, .15)); poly(c, [(-34, -16), (24, -17), (28, 12), (-36, 12)], CL)
		for x in (-40, -26, 26, 36): line(c, (x, 12), (x + 10, 30), (.28, .18, .12), 5)
		return
	line(c, (-58, 6), (-26, 2), CREAM, 6); line(c, (-56, -10), (-24, -4), CREAM, 6)
	poly(c, [(-30, -12), (-4, -12), (-4, 12), (-30, 10)], CLD); poly(c, [(-6, -14), (28, -13), (30, 12), (-6, 13)], CL if k == 1 else STEEL)
	line(c, (20, -12), (36, -28), CL, 9); line(c, (18, 12), (4, 28), CL, 9); oval(c, 42, 0, 10, 10, SKIN)
	if k == 0: line(c, (-70, 24), (72, 20), WOOD, 3)
	elif k == 1: line(c, (-20, 26), (40, 30), WOOD, 5)
	else: oval(c, 8, 30, 13, 9, STEEL)

def sheet(name, cw, ch, cols, rows, draw):
	s = cairo.ImageSurface(cairo.FORMAT_ARGB32, cw * cols, ch * rows)
	for r in range(rows):
		for f in range(cols):
			c = cairo.Context(s); c.rectangle(f * cw, r * ch, cw, ch); c.clip(); c.translate(f * cw, r * ch)
			c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND); draw(c, r, f)
	s.write_to_png(os.path.join(OUT, name))

sheet("units.png", 128, 160, 4, 15, lambda c, r, f: foot(c, r, f) if r < 5 else foot_fb(c, r % 5, f, r < 10))
sheet("riders.png", 224, 208, 4, 6, lambda c, r, f: rider(c, f, r > 2) if r % 3 == 0 else rider_fb(c, f, r % 3 == 1, r > 2))
sheet("corpses.png", 160, 96, 4, 1, lambda c, r, f: corpse(c, f))
# клуб диму
import numpy as np
from PIL import Image
n = 128; rng = np.random.default_rng(4); y, x = np.mgrid[0:n, 0:n] / (n / 2) - 1
a = np.zeros((n, n))
for i in range(26):
	cx, cy = rng.normal(0, .3, 2); r = rng.uniform(.22, .5); a += np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (r * r) * 2.4) * .28
a = np.clip(a, 0, 1) * np.clip(1.15 - np.hypot(x, y), 0, 1) ** .7
sh = np.clip(.9 - y * .12, 0, 1)
Image.fromarray(np.dstack([sh * 250, sh * 244, sh * 232, a * 255]).clip(0, 255).astype("uint8"), "RGBA").save(OUT + "/smoke.png")
