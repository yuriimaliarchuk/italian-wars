extends Control
## Накладка на полі: контури вибраних формацій, значки над корогвами, накази, рамка вибору, примара шикування.

const Style := preload("res://scripts/ui/style.gd")
var view


func _process(_d: float) -> void:
	queue_redraw()


func _poly(center: Vector2, face: Vector2, hw: float, hd: float, off: Vector2, col: Color, w := 2.0) -> void:
	var rt := Vector2(-face.y, face.x)
	var c := center + rt * off.x + face * off.y
	var pts := PackedVector2Array()
	for k in [[-1, -1], [1, -1], [1, 1], [-1, 1], [-1, -1]]:
		var s: Vector2 = view.on_screen(c + rt * hw * k[0] + face * hd * k[1], 0.3)
		if s.x < -5000:
			return
		pts.append(s)
	draw_polyline(pts, col, w, true)


func _draw() -> void:
	if view == null or view.sim == null:
		return
	for b in view.parts:
		_poly(b.c, b.face, b.hw, b.hd, Vector2.ZERO, Color(0.6, 1.0, 0.7, 0.95), 2.6)
	for f in view.selected:
		for b in f.blocks:
			if b.n > 0:
				_poly(b.c, b.face, b.hw, b.hd, Vector2.ZERO, Color(1.0, 0.93, 0.62, clampf(view.dist / 90.0, 0.25, 0.8)), 1.6)
		if f.order == "move" or (f.order == "attack" and f.target != null and not f.engaged):
			var to: Vector2 = f.dest if f.order == "move" else f.target.c
			var a: Vector2 = view.on_screen(f.c, 0.5)
			var z: Vector2 = view.on_screen(to, 0.5)
			if a.x > -5000 and z.x > -5000:
				var col := Color(1.0, 0.93, 0.62, 0.7) if f.order == "move" else Color(0.9, 0.3, 0.2, 0.8)
				draw_dashed_line(a, z, col, 2.0, 9.0)
				draw_circle(z, 5.0, col)
	if view.drag_from != Vector2.INF and view.drag_from.distance_to(view.drag_to) > view.DRAG:
		for p in view.line_plan(view.pick(view.drag_from), view.pick(view.drag_to)):
			for r in p[0].rects(p[3] if not p[0].rigid() else 1.0):
				_poly(p[1], p[2], r[1], r[2], r[0], Color(0.75, 0.95, 0.6, 0.9), 2.5)
	for m in view.marks:
		var s: Vector2 = view.on_screen(m["p"], 0.3)
		draw_arc(s, 8.0 + m["t"] * 26.0, 0, TAU, 28, Color(Style.RED if m["foe"] else Style.PAPER, 1.0 - m["t"] / 0.9), 3.0, true)
	if view.box_from != Vector2.INF and view.box_from.distance_to(view.box_to) > view.DRAG:
		var r := Rect2(view.box_from, Vector2.ZERO).expand(view.box_to)
		draw_rect(r, Color(1, 0.95, 0.7, 0.12))
		draw_rect(r, Color(1, 0.95, 0.7, 0.8), false, 1.5)
	var font := get_theme_font("font", "Label")
	for f in view.sim.forms:
		if not f.active():
			continue
		var s: Vector2 = view.on_screen(f.blocks[0].c, 10.5)
		if s.x < -5000 or s.x < -60 or s.x > size.x + 60 or s.y < 40 or s.y > size.y - 150:
			continue
		var mine: bool = f.side == view.player_side
		var w := 108.0 if f.parent == null else 82.0
		var r := Rect2(s - Vector2(w / 2, 26), Vector2(w, 26))
		draw_rect(r, Color(Style.PAPER if mine else Color("#4a2620"), 0.88))
		draw_rect(r, Style.GOLD if f in view.selected else Style.INK, false, 2.0 if f in view.selected else 1.0)
		draw_string(font, r.position + Vector2(5, 14), "%s  %d" % [f.def["short"], f.men()], HORIZONTAL_ALIGNMENT_LEFT, w - 8, 12, Style.INK if mine else Style.PAPER)
		var v := clampf(f.morale / f.morale0, 0.0, 1.0)
		draw_rect(Rect2(r.position + Vector2(5, 18), Vector2((w - 10) * v, 4)), Style.bar_color(v))
