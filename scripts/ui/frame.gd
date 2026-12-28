extends PanelContainer
## Рамка нижньої панелі, як на друкованих мапах того часу: темна кромка, золота лінія з утиснутими кутами, ромби.
## Малюється поверх паперу; кольори — Style, відступи — нижче.

const Style := preload("res://scripts/ui/style.gd")
const IN := 3.0           # відступ золотої лінії від краю: кнопки стоять за п'ять точок
const NOTCH := 7.0        # виступ у кутах
const RULE := 27.0        # на якій висоті риска під назвою


func _draw() -> void:
	var s := size
	var gold := Style.GOLD.darkened(0.15)
	# папір темніший до країв: лист, а не заливка
	for i in 6:
		draw_rect(Rect2(Vector2(2 + i, 2 + i), s - Vector2(4 + i * 2, 4 + i * 2)), Color(0.35, 0.22, 0.08, 0.10 - i * 0.016), false, 1.0)
	# одна лінія довкола, кути втиснуто всередину, як на друкованій рамці
	var a := IN
	var n := NOTCH
	var l := PackedVector2Array([Vector2(n, a), Vector2(s.x - n, a), Vector2(s.x - n, n), Vector2(s.x - a, n), Vector2(s.x - a, s.y - n),
		Vector2(s.x - n, s.y - n), Vector2(s.x - n, s.y - a), Vector2(n, s.y - a), Vector2(n, s.y - n), Vector2(a, s.y - n), Vector2(a, n), Vector2(n, n), Vector2(n, a)])
	draw_polyline(l, gold, 1.0)
	for c in [Vector2(a + 1.0, a + 1.0), Vector2(s.x - a - 1.0, a + 1.0), Vector2(a + 1.0, s.y - a - 1.0), Vector2(s.x - a - 1.0, s.y - a - 1.0)]:
		_gem(c, 2.2, Style.RED)
	# риска під назвою сходить нанівець до країв, посередині ромб
	var m := s.x / 2.0
	for d in [-1.0, 1.0]:
		var x: float = m + d * (m - 13.0)
		draw_polyline_colors(PackedVector2Array([Vector2(m + d * 7.0, RULE), Vector2(lerpf(m, x, 0.5), RULE), Vector2(x, RULE)]), PackedColorArray([Color(gold, 0.85), Color(gold, 0.6), Color(gold, 0.0)]), 1.0)
	_gem(Vector2(m, RULE), 2.8, gold)


func _gem(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 1.25, 0), p + Vector2(0, r), p + Vector2(-r * 1.25, 0)]), col)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
