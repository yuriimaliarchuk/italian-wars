extends Control
## Накладка на полі: значки над корогвами, накази, рамка вибору, підпис ворожої частини під курсором.

const Style := preload("res://scripts/ui/style.gd")
var view


func _process(_d: float) -> void:
	queue_redraw()


func _last(n: String) -> String:
	var w := n.split(" ")
	return w[-1] if w[-1].length() > 2 or w.size() < 2 else w[-2] + " " + w[-1]


func _draw() -> void:
	if view == null or view.sim == null:
		return
	for f in view.selected:
		if f.order == "move" or (f.order == "attack" and f.target != null and not f.engaged):
			var to: Vector2 = f.dest if f.order == "move" else (f.target.c if f.tpart == null else f.tpart.c)
			var a: Vector2 = view.on_screen(f.c, 0.5)
			var z: Vector2 = view.on_screen(to, 0.5)
			if a.x > -5000 and z.x > -5000:
				var col := Color(1.0, 0.93, 0.62, 0.7) if f.order == "move" else Color(0.9, 0.3, 0.2, 0.8)
				draw_dashed_line(a, z, col, 2.0, 9.0)
				draw_circle(z, 5.0, col)
	for m in view.marks:
		var s: Vector2 = view.on_screen(m["p"], 0.3)
		draw_arc(s, 8.0 + m["t"] * 26.0, 0, TAU, 28, Color(Style.RED if m["foe"] else Style.PAPER, 1.0 - m["t"] / 0.9), 3.0, true)
	if view.box_from != Vector2.INF and view.box_from.distance_to(view.box_to) > view.DRAG:
		var r := Rect2(view.box_from, Vector2.ZERO).expand(view.box_to)
		draw_rect(r, Color(1, 0.95, 0.7, 0.12))
		draw_rect(r, Color(1, 0.95, 0.7, 0.8), false, 1.5)
	var font := get_theme_font("font", "Label")
	for f in view.sim.forms:
		if not f.active() or not view.shown(f):
			continue
		var s: Vector2 = view.on_screen(f.blocks[0].c, 10.5)
		if s.x < -5000 or s.x < -60 or s.x > size.x + 60 or s.y < 40 or s.y > size.y - 150:
			continue
		var mine: bool = f.side == view.player_side
		var w := 108.0 if f.parent == null else 82.0
		var r := Rect2(s - Vector2(w / 2, 26), Vector2(w, 26))
		# хитаються — табличка блимає білим, як прапор у Total War
		var blink: bool = f.shaky and int(Time.get_ticks_msec() / 260) % 2 == 0
		draw_rect(r, Color.WHITE if blink else Color(Style.PAPER if mine else Color("#4a2620"), 0.88))
		draw_rect(r, Style.GOLD if f in view.selected else Style.INK, false, 2.0 if f in view.selected else 1.0)
		draw_string(font, r.position + Vector2(5, 14), ("%s  %d" % [f.def["short"], f.men()]) if not f.is_gen else "★ " + _last(f.name), HORIZONTAL_ALIGNMENT_LEFT, w - 8, 12, Style.INK if mine or blink else Style.PAPER)
		var v := clampf(f.morale / f.morale0, 0.0, 1.0)
		draw_rect(Rect2(r.position + Vector2(5, 18), Vector2((w - 10) * v, 4)), Style.bar_color(v))
	if not view.sim.goal.is_empty():
		var g: Dictionary = view.sim.goal
		var gs: Vector2 = view.on_screen(Vector2(g["x"], g["y"]), 2.0)
		if gs.x > -5000 and gs.y > 60 and gs.y < size.y - 150:
			var gt := str(g["name"]) + ("  %d%%" % int(float(g["p"]) * 100.0) if float(g["p"]) > 0.01 else "")
			var gw := font.get_string_size(gt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_rect(Rect2(gs - Vector2(gw / 2 + 7, 13), Vector2(gw + 14, 20)), Color(0.08, 0.055, 0.035, 0.7))
			draw_string(font, gs + Vector2(-gw / 2, 2), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE if int(g["now"]) < 0 else (Color("#a5ef9a") if int(g["now"]) == view.player_side else Color("#ff9c8a")))
	if view.hover != null and view.hover.n > 0:
		# у кого саме влучить наказ
		var at := get_local_mouse_position() + Vector2(18, 26)
		var h = view.hover
		var txt := "%s · %s, %d" % [h.f.name, str(view.sim.FORMS["_parts"][h.role]["name"]).to_lower(), h.n] if view.sim.FORMS["_parts"].has(h.role) and h.f.blocks.size() > 1 else "%s, %d" % [h.f.name, h.n]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_rect(Rect2(at - Vector2(6, 15), Vector2(tw + 12, 21)), Color(0.29, 0.13, 0.1, 0.92))
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.PAPER)
