extends Control
## Смуга переваги сил: ліворуч свої, праворуч ворог. Рахує людей разом із духом.

const Style := preload("res://scripts/ui/style.gd")
var view: BattleView
var _v := 0.5


func _process(d: float) -> void:
	if view != null and view.sim != null:
		_v = lerpf(_v, view.sim.phase.power(view.player_side), minf(1.0, d * 2.0))
		queue_redraw()


func _draw() -> void:
	var h := 12.0
	var y := (size.y - h) / 2.0
	draw_rect(Rect2(0, y, size.x, h), Color("#a8281e"))
	draw_rect(Rect2(0, y, size.x * _v, h), Color("#4f8a42"))
	draw_line(Vector2(size.x / 2.0, y - 3), Vector2(size.x / 2.0, y + h + 3), Style.INK, 1.5)
	draw_line(Vector2(size.x * _v, y), Vector2(size.x * _v, y + h), Style.PAPER, 3.0)
	draw_rect(Rect2(0, y, size.x, h), Style.INK, false, 1.5)
