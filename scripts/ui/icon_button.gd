extends Button
## Кнопка-піктограма. kind — що намальовано; для шикувань (kind = "mode") малюнок — справжня схема з formations.json.
## Літера клавіші — в кутку, пояснення — у підказці під курсором.

const Style := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")

@export var kind := ""
@export var key := ""
@export var off := false          # режим вимкнено: піктограма перекреслена
var form                          # для kind = "mode"
var mode := ""
var fill := -1.0                  # смужка внизу: скільки вже зроблено, 0…1


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(40, 34)


func _draw() -> void:
	var ink := Color(Style.INK, 0.3 if disabled else 1.0)
	var c := size / 2.0 + Vector2(-3, 1)
	var own := Look.tex("icons/" + (kind if kind != "mode" else "mode_" + mode))
	if own != null:
		draw_texture_rect(own, Look.fit(own, Rect2(Vector2(4, 3), size - Vector2(8, 6))), false, Color(1, 1, 1, 0.35 if disabled else 1.0))
	match kind if own == null else "":
		"mode": _mode(c, ink)
		"hold":       # щит
			draw_colored_polygon(_pts(c, [-9, -9, 9, -9, 9, 1, 0, 11, -9, 1]), ink)
			draw_line(c + Vector2(0, -6), c + Vector2(0, 7), Style.PAPER, 2.0)
			draw_line(c + Vector2(-6, -2), c + Vector2(6, -2), Style.PAPER, 2.0)
		"run":        # дві стрілки вперед
			for y in [2.0, -6.0]:
				draw_line(c + Vector2(-8, y + 6), c + Vector2(0, y - 1), ink, 3.0, true)
				draw_line(c + Vector2(8, y + 6), c + Vector2(0, y - 1), ink, 3.0, true)
		"charge":     # схрещені мечі
			for s in [-1.0, 1.0]:
				draw_line(c + Vector2(-9 * s, 9), c + Vector2(9 * s, -9), ink, 2.6, true)
				draw_line(c + Vector2(-8 * s, 2), c + Vector2(-2 * s, 8), ink, 2.6, true)
		"fire":       # дуло й спалах
			draw_line(c + Vector2(-12, 4), c + Vector2(1, 0), ink, 4.0, true)
			for a in [-0.75, -0.25, 0.25, 0.75]:
				var d := Vector2.from_angle(a - 0.3)
				draw_line(c + Vector2(3, -1) + d * 2.0, c + Vector2(3, -1) + d * 10.0, Style.RED if not disabled else ink, 2.0, true)
		"skirm":      # стрілець відбігає від піки
			draw_circle(c + Vector2(1, -5), 3.2, ink)
			draw_line(c + Vector2(1, -2), c + Vector2(1, 9), ink, 4.0)
			_arrow(c + Vector2(-2, 4), c + Vector2(-13, 4), Style.GREEN if not disabled else ink)
			draw_line(c + Vector2(13, 2), c + Vector2(7, 2), Style.RED if not disabled else ink, 2.0, true)
		"free":       # від ядра в боки
			draw_rect(Rect2(c - Vector2(4, 5), Vector2(8, 10)), ink)
			for s in [-1.0, 1.0]:
				_arrow(c + Vector2(6 * s, 4), c + Vector2(12 * s, -7), ink)
		"auto":       # голова з власною думкою
			draw_circle(c + Vector2(-3, 1), 7.0, ink)
			draw_rect(Rect2(c + Vector2(-6, 6), Vector2(7, 5)), ink)
			for a in [-1.2, -0.6, 0.0]:
				var d := Vector2.from_angle(a)
				draw_line(c + Vector2(-2, -1) + d * 9.5, c + Vector2(-2, -1) + d * 14.0, Style.GREEN if not disabled else ink, 2.0, true)
		"give":       # щит і крок назад
			draw_colored_polygon(_pts(c + Vector2(0, -4), [-6, -7, 6, -7, 6, 0, 0, 7, -6, 0]), ink)
			for s in [-1.0, 1.0]:
				_arrow(c + Vector2(9 * s, -4), c + Vector2(9 * s, 10), Style.RED if not disabled else ink)
		"work":       # кілки
			for i in 4:
				draw_line(c + Vector2(-12 + i * 6, 9), c + Vector2(-6 + i * 6, -9), ink, 3.0, true)
			draw_line(c + Vector2(-13, 5), c + Vector2(11, 5), Style.RED if not disabled else ink, 1.6)
		"split":      # частини розходяться
			for s in [-1.0, 1.0]:
				draw_rect(Rect2(c + Vector2(11 * s - 3, -10), Vector2(6, 9)), ink)
				_arrow(c + Vector2(2 * s, 5), c + Vector2(11 * s, 5), Style.RED if not disabled else ink)
		"join":       # частини сходяться
			draw_rect(Rect2(c - Vector2(6, 10), Vector2(12, 9)), ink)
			for s in [-1.0, 1.0]:
				_arrow(c + Vector2(12 * s, 5), c + Vector2(3 * s, 5), Style.GREEN if not disabled else ink)
		"merge":      # два поріділі — один повний
			for s in [-1.0, 1.0]:
				for y in [-6.0, 0.0, 6.0]:
					draw_circle(c + Vector2(10 * s, y), 2.2, ink)
			for y in [-6.0, 0.0, 6.0]:
				for x in [-2.5, 2.5]:
					draw_circle(c + Vector2(x, y), 2.2, Style.GREEN if not disabled else ink)
		"serry":      # піки сходяться плече до плеча
			var gap := lerpf(6.5, 3.2, maxf(0.0, fill))
			for i in 5:
				var x := (i - 2) * gap
				draw_line(c + Vector2(x, 8), c + Vector2(x, -8), ink, 2.2, true)
				draw_colored_polygon(_pts(c + Vector2(x, -8), [-2, 0, 2, 0, 0, -5]), Style.RED if not disabled else ink)
		"group":      # велика картка й малі поруч
			draw_rect(Rect2(c + Vector2(-13, -9), Vector2(11, 18)), ink, false, 2.4)
			for y in [-9.0, 1.5]:
				draw_rect(Rect2(c + Vector2(1, y), Vector2(5, 7.5)), Style.GOLD.darkened(0.15) if not disabled else ink)
				draw_rect(Rect2(c + Vector2(8, y), Vector2(5, 7.5)), Style.GOLD.darkened(0.15) if not disabled else ink)
	if fill > 0.0 and not disabled:
		draw_rect(Rect2(5, size.y - 5, (size.x - 20) * fill, 2.5), Style.GREEN)
	if off and not disabled:
		draw_line(Vector2(6, size.y - 6), Vector2(size.x - 9, 6), Style.RED, 3.0, true)
	draw_string(get_theme_font("font", "Label"), Vector2(size.x - 11, size.y - 4), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ink, ink.a * 0.8))


func _pts(c: Vector2, a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(c + Vector2(a[i], a[i + 1]))
	return out


func _arrow(a: Vector2, b: Vector2, col: Color) -> void:
	draw_line(a, b, col, 2.0, true)
	var d := (b - a).normalized()
	for s in [-0.7, 0.7]:
		draw_line(b, b - d.rotated(s) * 4.5, col, 2.0, true)


## Схема шикування: частини формації згори, кольором — рід військ.
func _mode(c: Vector2, ink: Color) -> void:
	if form == null or not form.def["modes"].has(mode):
		return
	var at: Dictionary = form.def["modes"][mode]["at"]
	var rs: Array = []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for b in form.blocks:
		var a: Dictionary = at[b.id]
		var o := Vector2(float(a["x"]), -float(a["y"]))
		var h := Vector2.ZERO
		if a.has("cols"):
			h = Vector2(float(a["cols"]) * b.sp, ceilf(b.n0 / float(a["cols"])) * b.spy) / 2.0
		elif a.has("hollow"):
			h = Vector2.ONE * sqrt(b.n0 + pow(float(a["hollow"]) / b.sp, 2)) * b.sp / 2.0
		else:
			h = Vector2(13, 11)
		rs.append([o, h, a, Style.ROLE[b.role]])
		lo = lo.min(o - h)
		hi = hi.max(o + h)
	var span := (hi - lo).max(Vector2(14, 14))
	var k := minf(29.0 / span.x, 23.0 / span.y)
	var mid := (lo + hi) / 2.0
	for r in rs:
		var q := Rect2(c + (r[0] - r[1] - mid) * k, (r[1] * 2.0 * k).max(Vector2(2, 2)))
		var col := Color(r[3], ink.a)
		if r[2].has("hollow"):
			var th := maxf(2.0, (r[1].x - float(r[2]["hollow"]) / 2.0) * k)
			draw_rect(q.grow(-th / 2.0), col, false, th)
			if r[2].get("allround", false):
				for e in [Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0)]:
					var p: Vector2 = q.get_center() + e * (q.size.x / 2.0)
					draw_line(p, p + e * 3.5, col, 1.5)
		elif r[2].has("wedge"):
			draw_colored_polygon(PackedVector2Array([Vector2(q.get_center().x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]), col)
		else:
			draw_rect(q, col)
	match str(form.def["modes"][mode]["fire"]):
		"salvo":
			for i in 4:
				draw_line(c + Vector2(-9 + i * 6, -11), c + Vector2(-9 + i * 6, -15), Color(Style.RED, ink.a), 1.6)
		"caracole":
			draw_arc(c + Vector2(9, 1), 8.0, -PI * 0.5, PI * 0.5, 12, Color(Style.RED, ink.a), 1.8, true)
			_arrow(c + Vector2(11, 9), c + Vector2(7, 9.5), Color(Style.RED, ink.a))
