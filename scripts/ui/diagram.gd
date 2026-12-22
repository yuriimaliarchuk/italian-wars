extends Control
## Жива схема формації згори: кожна крапка — справжній боєць. Видно, де стрій розсипався.

const Style := preload("res://scripts/ui/style.gd")
var form


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.PAPER_D, 0.6))
	if form == null:
		return
	var fw: Vector2 = form.face
	var rt := Vector2(-fw.y, fw.x)
	var ext: float = maxf(16.0, form.radius) * 1.12
	var k := minf(size.x, size.y * 1.6) / (ext * 2.0)
	var mid := size / 2.0
	for b in form.blocks:
		var col: Color = Style.ROLE[b.role]
		var c := mid + Vector2(b.off.x, -b.off.y) * k
		var r := Rect2(c - Vector2(b.hw, b.hd) * k, Vector2(b.hw, b.hd) * 2.0 * k)
		draw_rect(r, Color(col, 0.16))
		draw_rect(r, Color(col, 0.55), false, 1.0)
		var s := maxf(1.4, k * 0.62)
		for i in b.n:
			var d: Vector2 = b.pos[i] - form.c
			var q := mid + Vector2(d.dot(rt), -d.dot(fw)) * k
			if q.x > 0 and q.y > 0 and q.x < size.x and q.y < size.y:
				draw_rect(Rect2(q - Vector2(s, s) / 2.0, Vector2(s, s)), col)
	draw_colored_polygon([Vector2(mid.x, 3), Vector2(mid.x + 6, 11), Vector2(mid.x - 6, 11)], Style.INK)
	draw_rect(Rect2(Vector2.ZERO, size), Style.INK, false, 1.5)
