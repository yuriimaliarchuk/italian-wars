extends Control
## Мінікарта: загони обох сторін, рів, гаї, погляд камери й тривоги. Клік переносить камеру.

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


var _relief: ImageTexture
var _relief_of

## Рельєф згори: схили до світла ясніші, від світла темніші; круті місця видно одразу.
func _shade(s) -> ImageTexture:
	var n := 150
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for j in n:
		for i in n:
			var p: Vector2 = (Vector2(i + 0.5, j + 0.5) / n - Vector2(0.5, 0.5)) * s.HALF * 2.0
			var z: float = s.height(p)
			var k := clampf((z - s.height(p + Vector2(-5, -5))) * 0.6, -0.5, 0.5)
			var c := Color(0.55, 0.54, 0.33).lerp(Color(0.80, 0.72, 0.46), clampf(z / 12.0, 0.0, 1.0)).lerp(Color(0.33, 0.31, 0.19), clampf(-z / 2.2, 0.0, 1.0))
			im.set_pixel(i, j, c.lightened(k) if k > 0.0 else c.darkened(-k))
	return ImageTexture.create_from_image(im)


## Своя сторона завжди внизу.
func _at(p: Vector2) -> Vector2:
	var q: Vector2 = p / (view.sim.HALF * 2.0) * (1.0 if view.player_side == 0 else -1.0)
	return (q + Vector2(0.5, 0.5)) * size


func _gui_input(ev: InputEvent) -> void:
	if view == null:
		return
	if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		view.lens.target = (ev.position / size - Vector2(0.5, 0.5)) * view.sim.HALF * 2.0 * (1.0 if view.player_side == 0 else -1.0)
		accept_event()


func _draw() -> void:
	if view == null or view.sim == null:
		return
	var s = view.sim
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.54, 0.33, 0.92))
	if _relief == null or _relief_of != s:
		_relief_of = s
		_relief = _shade(s)
	draw_set_transform(size / 2.0, 0.0 if view.player_side == 0 else PI)
	draw_texture_rect(_relief, Rect2(-size / 2.0, size), false)
	draw_set_transform(Vector2.ZERO)
	if not s.sea.is_empty():
		var q0 := _at(Vector2(-s.HALF, -s.HALF))
		var q1 := _at(Vector2(s.route.sea_x(), s.HALF))
		draw_rect(Rect2(q0, q1 - q0).abs(), Color(0.30, 0.42, 0.47, 0.95))
	for h in s.spec.get("forests", []):
		draw_circle(_at(Vector2(h["x"], h["y"])), float(h["r"]) / 600.0 * size.x, Color(0.27, 0.34, 0.18, 0.9))
	for v in s.spec.get("villages", []):
		draw_circle(_at(Vector2(v["x"], v["y"])), float(v["r"]) / 600.0 * size.x, Color(0.62, 0.48, 0.30, 0.85))
	for h in s.houses:
		var hu: Vector2 = Vector2.from_angle(h["a"]) * h["l"] * 0.5
		draw_line(_at(h["p"] - hu), _at(h["p"] + hu), Color("#8d4a2c"), maxf(2.5, h["w"] / 600.0 * size.x))
	if not s.ditch.is_empty():
		draw_line(_at(s.ditch[0]), _at(s.ditch[1]), Color("#4a3320"), 3.0)
	for w in s.works:
		if not (s.phase.deploying and int(w["side"]) == 1 - view.player_side):
			draw_line(_at(w["a"]), _at(w["b"]), Color("#e8e0cc") if w["kind"] == "wall" else Color("#3c2c1c"), 1.6)
	if not s.goal.is_empty():
		var gc := Color("#e8e0cc") if int(s.goal["now"]) < 0 else (Color("#7fe07a") if int(s.goal["now"]) == view.player_side else Color("#ff5a48"))
		draw_arc(_at(Vector2(s.goal["x"], s.goal["y"])), float(s.goal["r"]) / 600.0 * size.x, 0, TAU, 28, gc, 2.0, true)
	if s.phase.deploying:
		var z: Rect2 = s.phase.deploy_zone(view.player_side)
		draw_rect(Rect2(_at(z.position), Vector2.ZERO).expand(_at(z.end)), Color(1.0, 0.9, 0.5, 0.9), false, 1.5)
	var k: float = size.x / (s.HALF * 2.0)
	for f in s.forms:
		if f.gone or not view.shown(f):
			continue
		var mine: bool = f.side == view.player_side
		var col := Color("#3f7f3a") if mine else Color("#a8281e")
		if f.routed:
			col = Color("#d8d2c0")
		elif f.shaky and int(Time.get_ticks_msec() / 250) % 2 == 0:
			col = Color.WHITE
		for b in f.blocks:
			if b.n == 0:
				continue
			var a: float = b.face.angle() + PI / 2.0 + (0.0 if view.player_side == 0 else PI)
			draw_set_transform(_at(b.c), a)
			var h2 := Vector2(maxf(1.6, b.hw * k), maxf(1.4, b.hd * k))
			draw_rect(Rect2(-h2, h2 * 2.0), col)
			if f.is_gen:
				draw_circle(Vector2.ZERO, 3.6, Color("#ffd24a"))
			if f in view.hand.selected:
				draw_rect(Rect2(-h2, h2 * 2.0).grow(1.0), Color(1.0, 0.92, 0.45), false, 1.2)
		draw_set_transform(Vector2.ZERO)
	var eye := _at(Vector2(view.lens.cam.position.x, view.lens.cam.position.z)).clamp(Vector2(2, 2), size - Vector2(2, 2))
	var at := _at(view.lens.target)
	var side := (at - eye).orthogonal() * 0.55
	draw_polyline(PackedVector2Array([at + side, eye, at - side]), Color(1, 1, 1, 0.75), 1.2, true)
	for p in pings:
		var u: float = fposmod(p["t"], 1.0)
		draw_arc(_at(p["p"]), 3.0 + u * 12.0, 0, TAU, 20, Color(p["col"], 1.0 - u), 2.0, true)
	draw_rect(Rect2(Vector2.ZERO, size), Style.INK, false, 2.0)
