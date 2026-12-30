extends Control
## Смуга переваги сил: знизу свої, згори ворог. Рахує людей разом із духом.

const Style := preload("res://scripts/ui/style.gd")
var view: BattleView
var _v := 0.5


func _process(d: float) -> void:
	if view != null and view.sim != null:
		_v = lerpf(_v, view.sim.phase.power(view.player_side), minf(1.0, d * 2.0))
		queue_redraw()


func _draw() -> void:
	var y := size.y * (1.0 - _v)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#a8281e"))
	draw_rect(Rect2(0, y, size.x, size.y - y), Color("#4f8a42"))
	draw_line(Vector2(-2, size.y / 2.0), Vector2(size.x + 2, size.y / 2.0), Style.INK, 1.5)
	draw_line(Vector2(0, y), Vector2(size.x, y), Style.PAPER, 3.0)
	draw_rect(Rect2(Vector2.ZERO, size), Style.INK, false, 1.5)
