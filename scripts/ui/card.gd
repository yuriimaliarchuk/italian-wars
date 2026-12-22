extends Button
## Картка формації внизу екрана: назва, люди, дух і лад.

const Style := preload("res://scripts/ui/style.gd")
var form
var num := 0
var picked := false


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if form == null:
		return
	var f := get_theme_font("font", "Label")
	var dead: bool = not form.active()
	draw_rect(Rect2(Vector2.ZERO, size), Style.PAPER if not dead else Color("#a89c84"))
	draw_rect(Rect2(0, 0, 7, size.y), Color(form.def["color"]))
	draw_rect(Rect2(Vector2.ZERO, size), Style.GOLD if picked else Style.INK, false, 4.0 if picked else 1.5)
	draw_string(f, Vector2(15, 20), "%d. %s" % [num, form.name], HORIZONTAL_ALIGNMENT_LEFT, size.x - 22, 14, Style.INK)
	draw_string(f, Vector2(15, 37), "%d із %d" % [form.men(), form.n0], HORIZONTAL_ALIGNMENT_LEFT, 90, 12, Color(Style.INK, 0.75))
	draw_string(f, Vector2(72, 37), form.state_label(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 82, 12, Style.RED if form.engaged or dead else Color(Style.INK, 0.75))
	_bar(f, 46, "дух", clampf(form.morale / form.morale0, 0.0, 1.0))
	_bar(f, 61, "стрій", form.cohesion() if not dead else 0.0)


func _bar(f: Font, y: float, label: String, v: float) -> void:
	draw_string(f, Vector2(15, y + 9), label, HORIZONTAL_ALIGNMENT_LEFT, 40, 11, Style.INK)
	var r := Rect2(52, y + 1, size.x - 64, 8)
	draw_rect(r, Color(Style.INK, 0.2))
	draw_rect(Rect2(r.position, Vector2(r.size.x * v, 8)), Style.bar_color(v))
