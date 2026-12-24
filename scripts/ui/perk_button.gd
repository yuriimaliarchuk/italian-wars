extends Button
## Кнопка перка: малюнок і назва. У бою — компактна, на екрані вишколу — картка з плюсом і ціною.

const Style := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")
const KIND := {"passive": "уміють завжди", "toggle": "режим", "once": "разовий наказ"}
const W := 236.0

var id := ""
var label := ""
var key := ""
var on := false
var info := {}
var locked := ""             # чому цього перка ще не існує


func setup(p: String, n: String, k: String) -> void:
	id = p
	label = n
	key = k
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(164, 46)


func describe(q: Dictionary) -> void:
	info = q
	custom_minimum_size = Vector2(W, 176)


func _draw() -> void:
	var f := get_theme_font("font", "Label")
	var a := 0.35 if disabled else 1.0
	var ink := Color(Style.INK, a)
	if on:
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(Style.GOLD, 0.32))
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(Style.GOLD, a), false, 3.0)
	_icon(Vector2(24, 23), ink, a)
	draw_string(f, Vector2(46, 28 if info.is_empty() else 22), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 50, 13 if info.is_empty() else 17, ink)
	if key != "":
		draw_string(f, Vector2(size.x - 13, size.y - 5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(ink, ink.a * 0.8))
	if info.is_empty():
		return
	draw_string(f, Vector2(46, 38), KIND[info["kind"]] if locked == "" else locked, HORIZONTAL_ALIGNMENT_LEFT, size.x - 50, 12, Color(ink, ink.a * 0.75))
	var y := 64.0
	for q in [["+ ", info["gain"], Style.GREEN.darkened(0.35)], ["− ", info["cost"], Style.RED]]:
		var s: String = q[0] + str(q[1])
		draw_multiline_string(f, Vector2(12, y), s, HORIZONTAL_ALIGNMENT_LEFT, size.x - 22, 13, -1, Color(q[2], a))
		y += f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, size.x - 22, 13).y + 6.0


func _icon(c: Vector2, ink: Color, a: float) -> void:
	var own := Look.tex("icons/perk_" + id)
	if own != null:
		draw_texture_rect(own, Look.fit(own, Rect2(c - Vector2(18, 18), Vector2(36, 36))), false, Color(1, 1, 1, a))
		return
	var red := Color(Style.RED, a)
	match id:
		"muskets", "guns":       # дула: довге — мушкет, багато — більше аркебуз
			for i in (1 if id == "muskets" else 3):
				var y := 0.0 if id == "muskets" else i * 7.0 - 7.0
				draw_line(c + Vector2(-13, y + 3), c + Vector2(6, y - 1), ink, 5.0 if id == "muskets" else 3.0, true)
				draw_line(c + Vector2(9, y - 2), c + Vector2(15, y - 3), red, 2.5, true)
		"ram":                   # вузька колона вперед
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -14), c + Vector2(7, -4), c + Vector2(-7, -4)]), red)
			draw_rect(Rect2(c + Vector2(-5, -3), Vector2(10, 16)), ink)
		"halberds", "swords":    # квадрат і загони збоку
			draw_rect(Rect2(c + Vector2(-7, -7), Vector2(11 if id == "halberds" else 14, 15)), ink)
			for x in ([11.0] if id == "halberds" else [-13.0, 13.0]):
				draw_line(c + Vector2(x, 8), c + Vector2(x, -10), red, 3.0, true)
		"steady", "camarada":    # плече до плеча
			for x in [-9.0, 0.0, 9.0]:
				draw_circle(c + Vector2(x, -6), 3.6, ink)
				draw_rect(Rect2(c + Vector2(x - 3.6, -1), Vector2(7.2, 12)), ink)
			draw_line(c + Vector2(-13, 3), c + Vector2(13, 3), red, 3.0, true)
		"march":                 # подвійний крок
			for y in [6.0, -4.0]:
				draw_polyline(PackedVector2Array([c + Vector2(-9, y + 6), c + Vector2(0, y - 3), c + Vector2(9, y + 6)]), red if y < 0.0 else ink, 3.5, true)
		"trench":                # тури
			for x in [-10.0, 0.0, 10.0]:
				draw_rect(Rect2(c + Vector2(x - 4, -4), Vector2(8, 13)), ink)
			draw_line(c + Vector2(-14, -8), c + Vector2(14, -8), red, 2.5, true)
		"line", "salvo":         # тонка шеренга, над сальвою — вогонь
			for x in 5:
				draw_rect(Rect2(c + Vector2(-14 + x * 6, 0), Vector2(4, 7)), ink)
				draw_line(c + Vector2(-12 + x * 6, -4), c + Vector2(-12 + x * 6, -12 if id == "salvo" else -7), red, 2.0, true)
		"wall":                  # стіна пік
			for x in 6:
				draw_line(c + Vector2(-13 + x * 5, 10), c + Vector2(-13 + x * 5, -11), ink, 2.0, true)
			draw_line(c + Vector2(-15, 2), c + Vector2(14, 2), red, 3.0, true)
		"gun":
			draw_line(c + Vector2(-10, 4), c + Vector2(12, -7), ink, 5.0, true)
			draw_arc(c + Vector2(-3, 6), 6.0, 0.0, TAU, 18, red, 2.5, true)
		"shelter":               # стрілець під схрещеними піками
			for s in [-1.0, 1.0]:
				draw_line(c + Vector2(-13 * s, 10), c + Vector2(9 * s, -12), ink, 2.0, true)
			draw_circle(c + Vector2(0, 8), 4.0, red)
		"countermarch":          # ряд іде назад
			for x in [-9.0, -2.0]:
				for y in [-8.0, 0.0, 8.0]:
					draw_circle(c + Vector2(x, y), 2.3, ink)
			draw_arc(c + Vector2(5, 0), 8.0, -PI * 0.5, PI * 0.5, 14, red, 2.2, true)
			draw_line(c + Vector2(5, 8), c + Vector2(9, 5), red, 2.2, true)
			draw_line(c + Vector2(5, 8), c + Vector2(9, 12), red, 2.2, true)
		"hedgehog":
			draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), ink, false, 4.0)
			for i in 8:
				var d := Vector2.from_angle(i * PI / 4.0)
				draw_line(c + d * 9.0, c + d * 15.0, red, 2.0, true)
		"sleeves", "forlorn":    # загони вперед від основи
			draw_rect(Rect2(c + Vector2(-6, 3), Vector2(12, 9)), ink)
			for x in ([-10.0, 10.0] if id == "sleeves" else [0.0]):
				draw_line(c + Vector2(x, 2), c + Vector2(x, -11), red, 2.5, true)
				for s in [-4.0, 4.0]:
					draw_line(c + Vector2(x, -12), c + Vector2(x + s, -7), red, 2.5, true)
		"doppel":                # довгий меч
			draw_line(c + Vector2(-11, 11), c + Vector2(11, -11), ink, 3.5, true)
			draw_line(c + Vector2(-9, 1), c + Vector2(-1, 9), red, 3.0, true)
