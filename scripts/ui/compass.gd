extends Control
## Кружало руху, як в Empire: крок уперед і назад, поворот ліворуч і праворуч, посередині — стій.
## Те саме, що клавіші ' / L ; і Backspace. Ширини строю тут нема навмисно: її задають мишею.

const S := preload("res://scripts/ui/style.gd")
const ROUND := preload("res://assets/campaign/ui_round.png")
const INK := Color("#f0dfb4")
const RED := Color("#ff7a5c")
const TIPS := {"fwd": "Крок уперед  [']", "back": "Крок назад, лицем до ворога  [/]", "left": "Повернути ліворуч  [L]", "right": "Повернути праворуч  [;]", "halt": "Стій: скасувати наказ  [Backspace]"}

signal go(what: String)

var _over := ""
var _down := ""


func _init() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_exited.connect(func(): _over = ""; _down = ""; queue_redraw())


## Що під цим місцем: порожньо — поза кружалом.
func at(p: Vector2) -> String:
	var d := p - size / 2.0
	var r := minf(size.x, size.y) / 2.0
	if d.length() > r:
		return ""
	if d.length() < r * 0.34:
		return "halt"
	if absf(d.y) > absf(d.x):
		return "fwd" if d.y < 0.0 else "back"
	return "left" if d.x < 0.0 else "right"


func _get_tooltip(p: Vector2) -> String:
	return TIPS.get(at(p), "")


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var w := at(ev.position)
		if w != _over:
			_over = w
			queue_redraw()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		var w := at(ev.position)
		if ev.pressed:
			_down = w
		else:
			if w != "" and w == _down:
				go.emit(w)
			_down = ""
		accept_event()
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	draw_texture_rect_region(ROUND, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Rect2(0, 0, 128, 128))
	for i in 4:
		var d := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
		draw_line(c + d * r * 0.40, c + d * r * 0.74, Color(INK, 0.25), 1.2, true)
	for w in ["fwd", "back"]:
		var up := -1.0 if w == "fwd" else 1.0
		var t := c + Vector2(0, up * r * (0.70 if _down != w else 0.66))
		draw_colored_polygon(PackedVector2Array([t, t + Vector2(r * 0.24, -up * r * 0.27), t + Vector2(-r * 0.24, -up * r * 0.27)]), _ink(w))
	for w in ["left", "right"]:
		var s := -1.0 if w == "left" else 1.0
		var m := c + Vector2(s * r * 0.44, 0)
		var a := PackedVector2Array()
		for i in 11:
			var u := lerpf(0.95, -0.55, i / 10.0)
			a.append(m + Vector2(s * cos(u), sin(u)) * r * 0.22)
		draw_polyline(a, _ink(w), 3.0, true)
		var e := a[-1]
		draw_colored_polygon(PackedVector2Array([e + Vector2(-s * r * 0.15, -r * 0.05), e + Vector2(s * r * 0.10, -r * 0.13), e + Vector2(s * r * 0.05, r * 0.13)]), _ink(w))
	draw_rect(Rect2(c - Vector2(r, r) * 0.15, Vector2(r, r) * 0.30), RED if _over == "halt" else S.RED.lightened(0.1))


func _ink(w: String) -> Color:
	return RED if _over == w else INK
