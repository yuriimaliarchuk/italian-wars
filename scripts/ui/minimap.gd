class_name MiniMap extends Control
## Мінікарта, як штабна мапа: папір, горизонталі, умовні знаки, загони прямокутниками зі стрілками наказів. Клік переносить камеру.
## Місцевість лежить окремим шаром (_Land) і малюється раз; загони — двадцять разів на секунду.
## Знаки ті самі, що у вигляді полководця (клавіша 0): залитий — піхота, світла середина — стрільці, риска навскіс — кіннота, крапка — гармати, золотий ромб — полководець.

const Style := preload("res://scripts/ui/style.gd")
var view: BattleView
var pings: Array = []       # {p, t, col}


func ping(p: Vector2, col: Color) -> void:
	pings.append({"p": p, "t": 0.0, "col": col})


var _t := 0.0


func _process(d: float) -> void:
	for p in pings:
		p["t"] += d
	pings = pings.filter(func(p): return p["t"] < 4.0)
	_t -= d
	if _t <= 0.0 and is_visible_in_tree():       # двадцять разів на секунду досить: бій рахується не частіше
		_t = 0.05
		queue_redraw()


const OURS := Color("#3d6b2f")
const FOES := Color("#a3271c")
const LINE := Color("#7a5a34")           # горизонталі й дороги
const WATER := Color("#5f7f86")
const WOOD_INK := Color("#4d5f33")
## Вигляд: 0 — штабна мапа (папір і горизонталі), 1 — польова, за взірцем Napoleon: Total War (висоти ступенями зеленого, знаки однакового розміру).
## Права кнопка на мінікарті перемикає: проба, доки Юрій не вибрав.
static var field := false

const STEP := 3.0                        # метрів між горизонталями
const CELLS := 60

var _land := _Land.new()
var _land_of


func _init() -> void:
	_land.map = self
	_land.show_behind_parent = true
	_land.clip_contents = true
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_land.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_land)
	resized.connect(_land.queue_redraw)
	clip_contents = true


## Місцевість: усе, що за бій не міняється.
class _Land extends Control:
	var map
	var rings := {}            # висота → пари точок у метрах поля
	var bands: ImageTexture    # ступені висот для польового вигляду

	func survey(s) -> void:
		rings = contours(s)
		bands = _bands(s)
		queue_redraw()

	## Дерева гаю: соняшником, рівно й без випадковості; густота — від розміру на екрані, щоб не злились.
	func _trees(h: Dictionary, k: float, area: float) -> Array:
		var r := float(h["r"]) * k - 2.0
		var n := maxi(3, int(PI * r * r / area))
		var o: Vector2 = map._at(Vector2(h["x"], h["y"]))
		return range(n).map(func(i): return o + Vector2.from_angle(i * 2.39996) * r * sqrt((i + 0.5) / n))

	## Висоти рівними ступенями: що вище, то світліше; яри темніші.
	func _bands(s) -> ImageTexture:
		var n := CELLS + 1
		var z := Image.create(n, n, false, Image.FORMAT_RF)
		for j in n:
			for i in n:
				z.set_pixel(i, j, Color(s.height(Vector2(i, j) / float(CELLS) * s.HALF * 2.0 - Vector2(s.HALF, s.HALF)), 0, 0))
		var m := 256
		z.resize(m, m, Image.INTERPOLATE_CUBIC)
		var im := Image.create(m, m, false, Image.FORMAT_RGBA8)
		for j in m:
			for i in m:
				var v := z.get_pixel(i, j).r
				var l := floorf((v + 1.6) / (STEP * 0.8))
				im.set_pixel(i, j, Color("#8fa362").lerp(Color("#d3d9a0"), clampf(l / 5.0, 0.0, 1.0)) if l >= 0.0 else Color("#6c8250").lerp(Color("#53693f"), clampf(-l - 1.0, 0.0, 1.0)))
		im.generate_mipmaps()
		return ImageTexture.create_from_image(im)

	## Горизонталі «квадратами, що йдуть»: у кожній клітинці — відрізок там, де схил перетинає висоту.
	static func contours(s) -> Dictionary:
		var out := {}
		var n := CELLS + 1
		var z := PackedFloat32Array()
		z.resize(n * n)
		var at := func(i: int, j: int) -> Vector2: return Vector2(i, j) / float(CELLS) * s.HALF * 2.0 - Vector2(s.HALF, s.HALF)
		for j in n:
			for i in n:
				z[j * n + i] = s.height(at.call(i, j))
		for j in CELLS:
			for i in CELLS:
				var q := [z[j * n + i], z[j * n + i + 1], z[(j + 1) * n + i + 1], z[(j + 1) * n + i]]
				var lo: float = q.min()
				var hi: float = q.max()
				var l := ceili((lo - STEP * 0.5) / STEP)
				while (l + 0.5) * STEP < hi:
					var h := (l + 0.5) * STEP
					l += 1
					var cut: Array = []
					var p := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
					for e in 4:
						var a: float = q[e]
						var b: float = q[(e + 1) % 4]
						if (a < h) != (b < h):
							cut.append(p[e].lerp(p[(e + 1) % 4], (h - a) / (b - a)))
					if not out.has(h): out[h] = PackedVector2Array()
					for e in range(0, cut.size() - 1, 2):
						out[h].append(cut[e])
						out[h].append(cut[e + 1])
		for h in out:
			out[h] = chain(out[h])
		return out

	## Відрізки докупи в довгі лінії: інакше згладжування лишає вузлик на кожному стику.
	static func chain(cuts: PackedVector2Array) -> Array:
		var ends := {}
		for i in cuts.size():
			var q := Vector2i((cuts[i] * 100.0).round())
			if not ends.has(q): ends[q] = []
			ends[q].append(i / 2)
		var used := {}
		var lines: Array = []
		for i in cuts.size() / 2:
			if used.has(i): continue
			used[i] = true
			var l := [cuts[i * 2], cuts[i * 2 + 1]]
			for side in 2:                         # тягнемо в один бік, тоді в другий
				while true:
					var q := Vector2i((l[-1] * 100.0).round())
					var next: Array = ends[q].filter(func(n): return not used.has(n))
					if next.is_empty(): break
					var n: int = next[0]
					used[n] = true
					l.append(cuts[n * 2 + 1] if Vector2i((cuts[n * 2] * 100.0).round()) == q else cuts[n * 2])
				l.reverse()
			lines.append(PackedVector2Array(l))
		return lines

	func _draw() -> void:
		if map.view != null and map.view.sim != null and MiniMap.field:
			_field(map.view.sim)
			return
		var full := Rect2(Vector2.ZERO, size)
		draw_rect(full, Style.PAPER.lerp(Style.PAPER_D, 0.45))
		if map.view == null or map.view.sim == null:
			return
		var s = map.view.sim
		var k: float = size.x / (s.HALF * 2.0)
		for i in range(1, 6):                    # сітка по сто метрів
			var t := size.x * i / 6.0
			draw_line(Vector2(t, 0), Vector2(t, size.y), Color(Style.INK, 0.09), 1.0)
			draw_line(Vector2(0, t), Vector2(size.x, t), Color(Style.INK, 0.09), 1.0)
		for h in rings:
			for ring in rings[h]:
				var l := PackedVector2Array()
				for p in ring: l.append(map._at(p))
				if h > 0.0 and l[0].distance_to(l[-1]) < 0.5 and Geometry2D.triangulate_polygon(l.slice(1)).size() > 0:
					draw_colored_polygon(l.slice(1), Color(LINE, 0.10))      # що вище, то темніший папір
				draw_polyline(l, Color(LINE, 0.75) if h > 0.0 else Color(WATER.darkened(0.15), 0.9), 0.6, true)
		for v in s.spec.get("villages", []):
			var o := Vector2(v["x"], v["y"])
			for rd in v.get("roads", []):
				var d := Vector2.from_angle(deg_to_rad(float(rd))) * float(v["r"]) * 4.6
				draw_dashed_line(map._at(o - d), map._at(o + d), Color(LINE.darkened(0.1), 0.9), 1.4, 4.0, true, true)
		for h in s.spec.get("forests", []):
			var o: Vector2 = map._at(Vector2(h["x"], h["y"]))
			draw_circle(o, float(h["r"]) * k, Color(WOOD_INK, 0.20))
			draw_arc(o, float(h["r"]) * k, 0, TAU, 28, Color(WOOD_INK, 0.75), 1.0, true)
			for c in _trees(h, k, 11.0):
				draw_circle(c, 0.9, Color(WOOD_INK, 0.9))
		for h in s.houses:
			var u: Vector2 = Vector2.from_angle(h["a"]) * h["l"] * 0.5
			draw_line(map._at(h["p"] - u), map._at(h["p"] + u), Style.INK, maxf(2.5, h["w"] * k))
		if not s.ditch.is_empty():                 # рів: лінія із зубцями
			var a: Vector2 = map._at(s.ditch[0])
			var b: Vector2 = map._at(s.ditch[1])
			draw_line(a, b, Style.INK, 1.6, true)
			var side: Vector2 = (b - a).normalized().orthogonal() * 3.0
			for i in int(a.distance_to(b) / 4.0):
				var p := a.move_toward(b, 2.0 + i * 4.0)
				draw_line(p, p + side, Style.INK, 1.0, true)

	## Польовий вигляд.
	func _field(s) -> void:
		var k: float = size.x / (s.HALF * 2.0)
		draw_set_transform(size / 2.0, 0.0 if map.view.player_side == 0 else PI)
		draw_texture_rect(bands, Rect2(-size / 2.0, size), false)
		draw_set_transform(Vector2.ZERO)
		for v in s.spec.get("villages", []):
			var o := Vector2(v["x"], v["y"])
			for rd in v.get("roads", []):
				var d := Vector2.from_angle(deg_to_rad(float(rd))) * float(v["r"]) * 4.6
				draw_line(map._at(o - d), map._at(o + d), Color("#6d6a4c"), 1.5, true)
		if not s.ditch.is_empty():
			draw_line(map._at(s.ditch[0]), map._at(s.ditch[1]), Color("#4b3a22"), 2.4, true)
		for h in s.houses:
			var u: Vector2 = Vector2.from_angle(h["a"]) * h["l"] * 0.5
			draw_line(map._at(h["p"] - u), map._at(h["p"] + u), Color("#5b5a58"), maxf(3.0, h["w"] * k))
		for h in s.spec.get("forests", []):
			for c in _trees(h, k, 7.0):               # крони кульками: тінь, темне, світлий бік
				draw_circle(c + Vector2(0.6, 0.9), 2.5, Color(0.12, 0.16, 0.06, 0.45))
				draw_circle(c, 2.3, Color("#46592a"))
				draw_circle(c - Vector2(0.6, 0.6), 1.1, Color("#74884a"))


## Своя сторона завжди внизу.
func _at(p: Vector2) -> Vector2:
	var q: Vector2 = p / (view.sim.HALF * 2.0) * (1.0 if view.player_side == 0 else -1.0)
	return (q + Vector2(0.5, 0.5)) * size


func _gui_input(ev: InputEvent) -> void:
	if view == null:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and not ev.ctrl_pressed:
		field = not field
		_land.queue_redraw()
		queue_redraw()
		accept_event()
		return
	if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		view.lens.target = (ev.position / size - Vector2(0.5, 0.5)) * view.sim.HALF * 2.0 * (1.0 if view.player_side == 0 else -1.0)
		accept_event()


func _draw() -> void:
	if view == null or view.sim == null:
		return
	var s = view.sim
	var k: float = size.x / (s.HALF * 2.0)
	var key := [s, view.player_side]
	if _land_of != key:
		_land_of = key
		_land.survey(s)
	if not s.sea.is_empty():
		var q0 := _at(Vector2(-s.HALF, -s.HALF))
		var q1 := _at(Vector2(s.route.sea_x(), s.HALF))
		var sea := Rect2(q0, q1 - q0).abs()
		draw_rect(sea, Color("#7d99a6") if field else Color("#a9bdb8"))
		for i in 4:                          # берег: лінії, що рідшають від суші
			var x: float = q1.x + (i * (2.0 + i)) * signf(q0.x - q1.x)
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(WATER.darkened(0.2), 0.9 - i * 0.2), 1.0)
	for w in s.works:
		if not (s.phase.deploying and int(w["side"]) == 1 - view.player_side):
			draw_line(_at(w["a"]), _at(w["b"]), Style.INK if w["kind"] == "wall" else (WOOD_INK if w["kind"] == "hedge" else LINE.darkened(0.3)), 1.8 if w["kind"] == "wall" else 1.4, true)
	var flag := []
	if not s.goal.is_empty():
		var gc := Style.INK if int(s.goal["now"]) < 0 else (OURS if int(s.goal["now"]) == view.player_side else FOES)
		var g := _at(Vector2(s.goal["x"], s.goal["y"]))
		draw_circle(g, float(s.goal["r"]) * k, Color(gc, 0.22))
		draw_arc(g, float(s.goal["r"]) * k, 0, TAU, 28, gc, 0.7, true)
		flag = [g, gc]
	if s.phase.deploying:
		var z: Rect2 = s.phase.deploy_zone(view.player_side)
		draw_rect(Rect2(_at(z.position), Vector2.ZERO).expand(_at(z.end)), Color(OURS, 0.85), false, 1.4)
		if field:
			draw_rect(Rect2(_at(z.position), Vector2.ZERO).expand(_at(z.end)), Color(0.30, 0.48, 0.62, 0.30))
	for f in s.forms:                         # накази своїх — під знаками
		if f.side == view.player_side and f.active() and not f.is_gen:
			_order(f)
	for f in s.forms:
		if not f.gone and view.shown(f):
			_sign(f, k)
	if not flag.is_empty():                   # прапорець мети — поверх загонів
		var g: Vector2 = flag[0]
		draw_line(g + Vector2(0, 2), g + Vector2(0, -10), Style.INK, 1.2, true)
		var cloth := PackedVector2Array([g + Vector2(0, -10), g + Vector2(8, -7.5), g + Vector2(0, -5)])
		draw_colored_polygon(cloth, Style.PAPER if flag[1] == Style.INK else flag[1].lightened(0.2))
		cloth.append(cloth[0])
		draw_polyline(cloth, Style.INK, 0.7, true)
	var eye := _at(Vector2(view.lens.cam.position.x, view.lens.cam.position.z)).clamp(Vector2(2, 2), size - Vector2(2, 2))
	var at := _at(view.lens.target)
	at = eye.move_toward(at, size.x * 0.11)        # короткий кут погляду: довгий заступав загони
	var side := (at - eye).orthogonal() * 0.55
	for q in [[Color(Style.PAPER, 0.9), 2.2], [Color(Style.INK, 0.9), 0.8]]:
		draw_polyline(PackedVector2Array([at + side, eye, at - side]), q[0], q[1], true)
	for p in pings:
		var u: float = fposmod(p["t"], 1.0)
		draw_arc(_at(p["p"]), 3.0 + u * 12.0, 0, TAU, 20, Color(p["col"], 1.0 - u), 2.0, true)
	draw_rect(Rect2(Vector2.ZERO, size), Style.INK, false, 2.0)


## Умовний знак загону: один прямокутник на весь загін, рубець — де чоло.
func _sign(f, k: float) -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	var big = null
	var r: Vector2 = f.right()
	for b in f.blocks:
		if b.n == 0:
			continue
		if big == null or b.n > big.n: big = b
		var turn: float = absf(b.face.dot(f.face))
		var h := Vector2(b.hw, b.hd).lerp(Vector2(b.hd, b.hw), 1.0 - turn)
		var o := Vector2((b.c - f.c).dot(r), (b.c - f.c).dot(f.face))
		lo = lo.min(o - h)
		hi = hi.max(o + h)
	if big == null:
		return
	var runs: bool = f.routed
	var col := OURS if f.side == view.player_side else FOES
	if runs:
		col = Style.PAPER
	elif f.shaky and int(Time.get_ticks_msec() / 250) % 2 == 0:
		col = col.lightened(0.6)
	var mid: Vector2 = _at(f.c + r * (lo.x + hi.x) / 2.0 + f.face * (lo.y + hi.y) / 2.0)
	draw_set_transform(mid, f.face.angle() + PI / 2.0 + (0.0 if view.player_side == 0 else PI))
	var rim := OURS if runs and f.side == view.player_side else (FOES if runs else Style.INK)
	if f.is_gen:
		var d := PackedVector2Array([Vector2(0, -4.5), Vector2(4.5, 0), Vector2(0, 4.5), Vector2(-4.5, 0)])
		draw_colored_polygon(d, Style.GOLD.lightened(0.25))
		d.append(d[0])
		draw_polyline(d, col.darkened(0.2), 1.6, true)
		if f in view.hand.selected:
			draw_arc(Vector2.ZERO, 6.5, 0, TAU, 20, Style.GOLD, 1.8, true)
		draw_set_transform(Vector2.ZERO)
		return
	if field:
		_token(f, big.role, col, rim)
		draw_set_transform(Vector2.ZERO)
		return
	var h := ((hi - lo) / 2.0 * k).max(Vector2(4.2, 2.8)).min(Vector2(60, 9))
	var box := Rect2(-h, h * 2.0)
	if f in view.hand.selected:
		draw_rect(box.grow(2.2), Style.GOLD.lightened(0.2))
	draw_rect(box, col)
	var pale := Color(Style.PAPER, 0.95)
	if not runs:
		if big.role == "cav":
			draw_line(Vector2(-h.x, h.y), Vector2(h.x, -h.y), pale, 1.3, true)
		elif big.role in ["gun", "lightgun"]:
			draw_circle(Vector2.ZERO, 1.7, pale)
		elif f.blocks.all(func(b): return b.n == 0 or b.is_shooter()):
			draw_rect(Rect2(-h * 0.5, h), pale)
	draw_rect(box, rim, false, 1.0)
	draw_line(Vector2(0, -h.y), Vector2(0, -h.y - 2.6), rim, 1.4, true)
	draw_set_transform(Vector2.ZERO)


## Польовий знак: квадрат — піхота, трикутник — кіннота, хрест — гармати. Розмір у всіх один.
func _token(f, role: String, col: Color, rim: Color) -> void:
	var p := PackedVector2Array([Vector2(-3.6, -3.6), Vector2(3.6, -3.6), Vector2(3.6, 3.6), Vector2(-3.6, 3.6)])
	if role == "cav":
		p = PackedVector2Array([Vector2(0, -5.2), Vector2(4.6, 3.6), Vector2(-4.6, 3.6)])
	elif role in ["gun", "lightgun"]:
		p.clear()
		for q in [[-1, -3], [1, -3], [1, -1], [3, -1], [3, 1], [1, 1], [1, 3], [-1, 3], [-1, 1], [-3, 1], [-3, -1], [-1, -1]]:
			p.append(Vector2(q[0], q[1]) * 1.5)
	if f in view.hand.selected:
		for q in Geometry2D.offset_polygon(p, 2.4): draw_colored_polygon(q, Color("#ffe27a"))
	for q in Geometry2D.offset_polygon(p, 0.9): draw_colored_polygon(q, rim)
	draw_colored_polygon(p, col.lightened(0.14))
	if role not in ["cav", "gun", "lightgun"] and f.blocks.all(func(b): return b.n == 0 or b.is_shooter()):
		draw_rect(Rect2(-1.5, -1.5, 3, 3), Style.PAPER)


## Наказ стрілкою, як на схемах битв: пунктир — іти, суцільна червона — атакувати.
func _order(f) -> void:
	var on: bool = f in view.hand.selected
	if f.order == "move":
		var pts: Array = [f.c] + f.route + [f.dest]
		for w in f.path:
			pts.append(w[0])
		if f.c.distance_to(pts[-1]) < 12.0:
			return
		var ink := Color(OURS.darkened(0.25), 1.0 if on else 0.6)
		for i in pts.size() - 1:
			draw_dashed_line(_at(pts[i]), _at(pts[i + 1]), ink, 1.3, 3.0, true, true)
		_tip(_at(pts[-2]), _at(pts[-1]), ink)
	elif f.order == "attack" and f.target != null and f.target.active() and view.shown(f.target) and not f.engaged:
		var ink := Color(FOES, 1.0 if on else 0.6)
		var foe := _at(f.target.c)
		foe = foe.move_toward(_at(f.c), 7.0)      # вістря — перед знаком ворога, а не під ним
		draw_line(_at(f.c), foe, ink, 1.3, true)
		_tip(_at(f.c), foe, ink)


func _tip(a: Vector2, b: Vector2, col: Color) -> void:
	if a.distance_to(b) < 3.0:
		return
	var d := (b - a).normalized() * 5.0
	draw_colored_polygon(PackedVector2Array([b, b - d + d.orthogonal() * 0.5, b - d - d.orthogonal() * 0.5]), col)
