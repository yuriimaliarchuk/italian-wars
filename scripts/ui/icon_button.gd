extends Button
## Кнопка-піктограма. kind — що намальовано; для шикувань (kind = "mode") малюнок — справжня схема з formations.json.
## Літера клавіші — в кутку, пояснення — у підказці під курсором.

const Style := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")
const ROUND := preload("res://assets/campaign/ui_round.png")      # латунь: звичайна, під мишею, натиснута

const INK := Color("#f0dfb4")            # значок світлий: лице кнопки — темне дерево
const RED := Color("#ff7a5c")
const GREEN := Color("#a9cf6c")
const DARK := Color("#2a160b")
const FACE := {"pike": Color("#e0705c"), "shot": Color("#7fb2e6"), "musket": Color("#7fb2e6"), "sword": Color("#e6b655"), "halberd": Color("#e6b655"),
	"cav": Color("#b795d8"), "gun": Color("#c9c4b8"), "lightgun": Color("#c9c4b8")}
static var _faces := {}

@export var kind := ""
@export var key := ""
@export var off := false          # режим вимкнено: піктограма перекреслена
var form                          # для kind = "mode"
var mode := ""
var horse := false                # для "run": кінь замість людини
var busy := false                 # для "run": біжать
var shell := 0                    # для "shell": 0 — самі вирішують, 1 — ядра, 2 — картеч
var fill := -1.0                  # смужка внизу: скільки вже зроблено, 0…1


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(40, 40)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for q in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(q, _face(q))
	for q in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(q, INK)


static func _face(q: String) -> StyleBoxTexture:
	if not _faces.has(q):
		var b := StyleBoxTexture.new()
		b.texture = ROUND
		b.region_rect = Rect2({"normal": 0, "hover": 1, "pressed": 2, "hover_pressed": 2, "disabled": 0}[q] * 128, 0, 128, 128)
		if q == "disabled":
			b.modulate_color = Color(0.60, 0.55, 0.52)
		_faces[q] = b
	return _faces[q]


## Назва своєї картинки: біг і картеч мають по кілька малюнків. Нема окремого — береться спільний (run.png).
func _own() -> Texture2D:
	var names := [kind]
	match kind:
		"mode": names = ["mode_" + mode]
		"run": names = [("horse_" if horse else "man_") + ("run" if busy else "stand"), "run"]
		"shell": names = ["shell_" + ["auto", "ball", "canister"][shell]]
	for n in names:
		var t := Look.tex("icons/" + n)
		if t != null:
			return t
	return null


func _draw() -> void:
	var ink := Color(INK, 0.3 if disabled else 1.0)
	var c := Vector2.ZERO
	var fit := size.x / 40.0 * (0.95 if kind != "mode" else 0.86)       # значки малювались для ширшої кнопки
	if toggle_mode and button_pressed:
		draw_arc(size / 2.0, size.x * 0.43, 0, TAU, 40, Style.GOLD.lightened(0.55), 2.5, true)
	draw_set_transform(size / 2.0 + Vector2(0, 1), 0.0, Vector2(fit, fit))
	var own := _own()
	if own != null:
		draw_texture_rect(own, Look.fit(own, Rect2(Vector2(-15, -15), Vector2(30, 30))), false, Color(1, 1, 1, 0.35 if disabled else 1.0))
	match kind if own == null else "":
		"pause":      # дві риски, а на паузі — далі
			if busy:
				draw_colored_polygon(_pts(c, [-6, -9, 10, 0, -6, 9]), ink)
			else:
				for x in [-7.0, 2.0]:
					draw_rect(Rect2(x, -8, 5, 16), ink)
		"mode": _mode(c, ink)
		"hold":       # щит
			draw_colored_polygon(_pts(c, [-9, -9, 9, -9, 9, 1, 0, 11, -9, 1]), ink)
			draw_line(c + Vector2(0, -6), c + Vector2(0, 7), DARK, 2.0)
			draw_line(c + Vector2(-6, -2), c + Vector2(6, -2), DARK, 2.0)
		"run":        # кінь чи людина: біжить або стоїть
			if horse:
				_horse(c, ink)
			else:
				_man(c, ink)
		"shell":      # ядро, картеч або обидва: вирішують самі
			if shell == 1:
				draw_circle(c, 7.5, ink)
			else:
				var at := Vector2(0, 0) if shell == 2 else Vector2(6, 0)
				if shell == 0:
					draw_circle(c + Vector2(-7, 0), 5.5, ink)
				for p in [Vector2(0, 0), Vector2(5, -5), Vector2(5, 5), Vector2(-4, -6), Vector2(-4, 6), Vector2(9, 0), Vector2(-7, 0)].slice(0, 7 if shell == 2 else 5):
					draw_circle(c + at + p * (1.0 if shell == 2 else 0.8), 2.4 if shell == 2 else 1.9, RED if not disabled else ink)
		"charge":     # схрещені мечі
			for s in [-1.0, 1.0]:
				draw_line(c + Vector2(-9 * s, 9), c + Vector2(9 * s, -9), ink, 2.6, true)
				draw_line(c + Vector2(-8 * s, 2), c + Vector2(-2 * s, 8), ink, 2.6, true)
		"fire":       # дуло й спалах
			draw_line(c + Vector2(-12, 4), c + Vector2(1, 0), ink, 4.0, true)
			for a in [-0.75, -0.25, 0.25, 0.75]:
				var d := Vector2.from_angle(a - 0.3)
				draw_line(c + Vector2(3, -1) + d * 2.0, c + Vector2(3, -1) + d * 10.0, RED if not disabled else ink, 2.0, true)
		"skirm":      # стрілець відбігає від піки
			draw_circle(c + Vector2(1, -5), 3.2, ink)
			draw_line(c + Vector2(1, -2), c + Vector2(1, 9), ink, 4.0)
			_arrow(c + Vector2(-2, 4), c + Vector2(-13, 4), GREEN if not disabled else ink)
			draw_line(c + Vector2(13, 2), c + Vector2(7, 2), RED if not disabled else ink, 2.0, true)
		"free":       # від ядра в боки
			draw_rect(Rect2(c - Vector2(4, 5), Vector2(8, 10)), ink)
			for s in [-1.0, 1.0]:
				_arrow(c + Vector2(6 * s, 4), c + Vector2(12 * s, -7), ink)
		"auto":       # голова з власною думкою
			draw_circle(c + Vector2(-3, 1), 7.0, ink)
			draw_rect(Rect2(c + Vector2(-6, 6), Vector2(7, 5)), ink)
			for a in [-1.2, -0.6, 0.0]:
				var d := Vector2.from_angle(a)
				draw_line(c + Vector2(-2, -1) + d * 9.5, c + Vector2(-2, -1) + d * 14.0, GREEN if not disabled else ink, 2.0, true)
		"give":       # щит і крок назад
			draw_colored_polygon(_pts(c + Vector2(0, -4), [-6, -7, 6, -7, 6, 0, 0, 7, -6, 0]), ink)
			for s in [-1.0, 1.0]:
				_arrow(c + Vector2(9 * s, -4), c + Vector2(9 * s, 10), RED if not disabled else ink)
		"line", "two", "echelon", "column":      # як стануть кілька загонів: ми знизу, ворог угорі
			for q: Vector2 in {"line": [Vector2(-10, 0), Vector2(-3.3, 0), Vector2(3.3, 0), Vector2(10, 0)], "two": [Vector2(-9, -5), Vector2(0, -5), Vector2(9, -5), Vector2(-4.5, 5), Vector2(4.5, 5)],
					"echelon": [Vector2(-10, 8), Vector2(-3.3, 3), Vector2(3.3, -2), Vector2(10, -7)], "column": [Vector2(0, -9), Vector2(0, -3), Vector2(0, 3), Vector2(0, 9)]}[kind]:
				draw_rect(Rect2(c + q - Vector2(2.8, 2.0), Vector2(5.6, 4.0)), ink)
		"leave":      # край поля й дорога за нього
			draw_line(c + Vector2(6, -11), c + Vector2(6, 11), ink, 2.4, true)
			for y in [-5.0, 0.0, 5.0]:
				draw_circle(c + Vector2(-10 + absf(y) * 0.2, y), 2.1, ink)
			_arrow(c + Vector2(-5, 0), c + Vector2(13, 0), GREEN if not disabled else ink)
		"work":       # кілки
			for i in 4:
				draw_line(c + Vector2(-12 + i * 6, 9), c + Vector2(-6 + i * 6, -9), ink, 3.0, true)
			draw_line(c + Vector2(-13, 5), c + Vector2(11, 5), RED if not disabled else ink, 1.6)
		"split":      # частини розходяться
			for s in [-1.0, 1.0]:
				draw_rect(Rect2(c + Vector2(11 * s - 3, -10), Vector2(6, 9)), ink)
				_arrow(c + Vector2(2 * s, 5), c + Vector2(11 * s, 5), RED if not disabled else ink)
		"join":       # частини сходяться
			draw_rect(Rect2(c - Vector2(6, 10), Vector2(12, 9)), ink)
			for s in [-1.0, 1.0]:
				_arrow(c + Vector2(12 * s, 5), c + Vector2(3 * s, 5), GREEN if not disabled else ink)
		"merge":      # два поріділі — один повний
			for s in [-1.0, 1.0]:
				for y in [-6.0, 0.0, 6.0]:
					draw_circle(c + Vector2(10 * s, y), 2.2, ink)
			for y in [-6.0, 0.0, 6.0]:
				for x in [-2.5, 2.5]:
					draw_circle(c + Vector2(x, y), 2.2, GREEN if not disabled else ink)
		"serry":      # піки сходяться плече до плеча
			var gap := lerpf(6.5, 3.2, maxf(0.0, fill))
			for i in 5:
				var x := (i - 2) * gap
				draw_line(c + Vector2(x, 8), c + Vector2(x, -8), ink, 2.2, true)
				draw_colored_polygon(_pts(c + Vector2(x, -8), [-2, 0, 2, 0, 0, -5]), RED if not disabled else ink)
		"group":      # велика картка й малі поруч
			draw_rect(Rect2(c + Vector2(-13, -9), Vector2(11, 18)), ink, false, 2.4)
			for y in [-9.0, 1.5]:
				draw_rect(Rect2(c + Vector2(1, y), Vector2(5, 7.5)), Style.GOLD.lightened(0.25) if not disabled else ink)
				draw_rect(Rect2(c + Vector2(8, y), Vector2(5, 7.5)), Style.GOLD.lightened(0.25) if not disabled else ink)
	draw_set_transform(Vector2.ZERO)
	var r := size.x / 2.0
	if fill > 0.0 and not disabled:
		draw_arc(size / 2.0, r * 0.90, -PI / 2.0, -PI / 2.0 + TAU * minf(fill, 1.0), 40, GREEN.lightened(0.25), 2.5, true)
	if off and not disabled:
		var d := Vector2(r, -r) * 0.55
		draw_line(size / 2.0 - d, size / 2.0 + d, RED, 3.0, true)
	if key != "":
		var f := get_theme_font("font", "Label")
		var at := Vector2(size.x - 9, size.y - 1)
		draw_string_outline(f, at, key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 5, Color(0.1, 0.05, 0.02, 0.9))
		draw_string(f, at, key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Style.PAPER, 0.45 if disabled else 1.0))


func _pts(c: Vector2, a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(c + Vector2(a[i], a[i + 1]))
	return out


func _limb(c: Vector2, a: Array, ink: Color, w: float) -> void:
	draw_polyline(_pts(c, a), ink, w, true)
	draw_circle(c + Vector2(a[0], a[1]), w * 0.5, ink)


func _horse(c: Vector2, ink: Color) -> void:
	c += Vector2(0, 1)
	if busy:
		c += Vector2(0, -1)
		draw_colored_polygon(_pts(c, [-9, -2.5, -4, -4, 2, -5, 5.5, -9.5, 8.5, -12.5, 9.5, -10.5, 13.5, -8, 12.5, -6, 9, -7, 7.5, -2, 5, 0.5, -2, 0, -7, 2, -10, 0]), ink)
		_limb(c, [-9, -2, -12, -4.5, -14.5, -3.5], ink, 1.8)              # хвіст за вітром
		_limb(c, [5, -1, 10, 1, 13, 5.5], ink, 1.9)
		_limb(c, [4, -1, 5.5, 4, 1.5, 7], ink, 1.9)
		_limb(c, [-6.5, 0, -5, 5, -8.5, 9], ink, 1.9)
		_limb(c, [-8, 0, -10.5, 4, -14, 6], ink, 1.9)
	else:
		draw_colored_polygon(_pts(c, [-9, -4, -4, -4, 3, -4, 6, -9, 8, -12.5, 10, -11.5, 13, -7, 11.5, -5.5, 9, -7.5, 8, -2, 6, 1.5, -2, 1, -7, 1.5, -10, -1]), ink)
		_limb(c, [-9, -3, -11.5, 0, -11, 6], ink, 1.8)
		for x in [-8.0, -5.0, 4.0, 6.5]:
			_limb(c, [x, 0, x, 9], ink, 1.9)


func _man(c: Vector2, ink: Color) -> void:
	if busy:
		draw_circle(c + Vector2(4.5, -9), 2.9, ink)
		_limb(c, [3, -5, -1, 2], ink, 4.6)
		_limb(c, [3, -5, 7, -1.5, 10.5, -4], ink, 2.2)
		_limb(c, [2, -5, -4, -5.5, -6, -1], ink, 2.2)
		_limb(c, [-0.5, 2, 5, 3.5, 4.5, 10], ink, 2.6)
		_limb(c, [-1, 2, -4, 6.5, -10.5, 6], ink, 2.6)
	else:
		draw_circle(c + Vector2(0, -9), 2.9, ink)
		_limb(c, [0, -4.5, 0, 2], ink, 5.4)
		for s in [-1.0, 1.0]:
			_limb(c, [2.6 * s, -5, 4.2 * s, 2], ink, 2.0)
			_limb(c, [1.4 * s, 2, 1.8 * s, 10], ink, 2.6)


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
		rs.append([o, h, a, FACE[b.role]])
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
				draw_line(c + Vector2(-9 + i * 6, -11), c + Vector2(-9 + i * 6, -15), Color(RED, ink.a), 1.6)
		"caracole":
			draw_arc(c + Vector2(9, 1), 8.0, -PI * 0.5, PI * 0.5, 12, Color(RED, ink.a), 1.8, true)
			_arrow(c + Vector2(11, 9), c + Vector2(7, 9.5), Color(RED, ink.a))
