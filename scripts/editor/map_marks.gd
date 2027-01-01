extends Control
## Контури поверх поля в редакторі: межа, смуги розстановки, пагорби, мета, вибране й ручки, за які тягнуть.

const Style := preload("res://scripts/ui/style.gd")
const WHITE := Color(1, 1, 1, 0.95)
var ed: MapEditor
var _font: Font


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_font = ed.theme.default_font if ed.theme.default_font != null else ThemeDB.fallback_font


func _at(p: Vector2, up := 0.0) -> Vector2:
	return ed.field.lens.on_screen(p, up)


## Ручки вибраного: [[назва, місце на екрані], …]. «h» — висота, стирчить угору над пагорбом.
func knobs() -> Array:
	var out: Array = []
	if ed.sel.is_empty() or ed.doc.of(ed.sel) == null:
		return out
	for h in ed.doc.handles(ed.sel):
		out.append([h[0], _at(h[1], 0.5)])
	if ed.sel[0] == "hill":
		out.append(["h", _at(ed.doc.at(ed.sel), 0.5) - Vector2(0, 46)])
	return out


func _line(pts: Array, col: Color, w: float, closed := false) -> void:
	var s := PackedVector2Array()
	for i in pts.size() + (1 if closed else 0):
		var q := _at(pts[i % pts.size()], 0.3)
		if q.x < -9000.0:
			if s.size() > 1:
				draw_polyline(s, col, w, true)
			s = PackedVector2Array()
			continue
		s.append(q)
	if s.size() > 1:
		draw_polyline(s, Color(0, 0, 0, col.a * 0.45), w + 2.0, true)
		draw_polyline(s, col, w, true)


func _circle(c: Vector2, r: float, col: Color, w: float) -> void:
	var l: Array = []
	for i in 48:
		l.append(c + Vector2.from_angle(TAU * i / 48.0) * r)
	_line(l, col, w, true)


func _long(a: Vector2, b: Vector2, step := 12.0) -> Array:
	var n := maxi(1, int(a.distance_to(b) / step))
	return range(n + 1).map(func(i): return a.lerp(b, float(i) / n))


func _box(r: Rect2, col: Color, w: float) -> void:
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var l: Array = []
	for i in 4:
		l += _long(c[i], c[(i + 1) % 4], 20.0).slice(0, -1)
	_line(l, col, w, true)


func _outline(r: Array, col: Color, w: float) -> void:
	var o = ed.doc.of(r)
	if o == null:
		return
	var c: Vector2 = ed.doc.at(r)
	match r[0]:
		"unit":
			if r[2] < ed.field.boxes[r[1]].size():
				var b: Rect2 = ed.field.boxes[r[1]][r[2]]
				_box(Rect2(b.position + c, b.size), col, w)
				var f := Vector2(0, -1 if r[1] == 0 else 1)      # куди дивиться
				var tip := c + f * (b.size.y / 2.0 + 9.0)
				_line([tip + Vector2(-5, 0) - f * 5.0, tip, tip + Vector2(5, 0) - f * 5.0], col, w)
		"house":
			_circle(c, 7.0, col, w)
		"prop":
			_circle(c, 2.5, col, w)
		"work", "ditch":
			_line(_long(Vector2(o["ax"], o["ay"]), Vector2(o["bx"], o["by"])), col, w)
		"ravine", "river":
			var l: Array = []
			for i in o["pts"].size() - 1:
				l += _long(ed.doc._v(o["pts"][i]), ed.doc._v(o["pts"][i + 1]))
			_line(l, col, w)
		"sea":
			_line(_long(Vector2(c.x, -300), Vector2(c.x, 300)), col, w)
		"hill":
			if o.has("x2"):
				var a := Vector2(o["x"], o["y"])
				var b := Vector2(o["x2"], o["y2"])
				var u := (b - a).angle()
				var l: Array = []
				for i in 21:
					l.append(b + Vector2.from_angle(u - PI / 2.0 + PI * i / 20.0) * float(o["r"]))
				l += _long(b + Vector2.from_angle(u + PI / 2.0) * float(o["r"]), a + Vector2.from_angle(u + PI / 2.0) * float(o["r"]))
				for i in 21:
					l.append(a + Vector2.from_angle(u + PI / 2.0 + PI * i / 20.0) * float(o["r"]))
				l += _long(a + Vector2.from_angle(u - PI / 2.0) * float(o["r"]), b + Vector2.from_angle(u - PI / 2.0) * float(o["r"]))
				_line(l, col, w, true)
			else:
				_circle(c, o["r"], col, w)
		_:
			_circle(c, o["r"], col, w)


func _tag(p: Vector2, text: String, col: Color, size_ := 14) -> void:
	if p.x < -9000.0:
		return
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var o := p - Vector2(w / 2.0, 0)
	draw_string_outline(_font, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 5, Color(0, 0, 0, 0.8))
	draw_string(_font, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)


func _draw() -> void:
	if ed == null or ed.field == null or ed.field.lens.cam == null:
		return
	var doc = ed.doc
	_box(Rect2(-300, -300, 600, 600), Color(1, 1, 1, 0.35), 1.5)
	for s in 2:
		var z: Rect2 = ed.field.sim.phase.deploy_zone(s)
		_box(z, Color(0.62, 0.86, 0.5, 0.45) if s == 0 else Color(1.0, 0.62, 0.5, 0.45), 1.5)
	# чого на око не видно: горби й мета
	for r in doc.all():
		if r[0] == "hill" and r != ed.sel:
			_outline(r, Color(1, 0.95, 0.75, 0.28), 1.2)
		elif r[0] in ["goal", "aim"]:
			_outline(r, Color(1, 0.85, 0.35, 0.8), 2.0)
			_tag(_at(doc.at(r), 1.0), str(doc.of(r)["name"]), Color("#ffe08a"), 16)
		elif r[0] == "unit" and r[2] < ed.field.boxes[r[1]].size():
			var b: Rect2 = ed.field.boxes[r[1]][r[2]]
			var back := Vector2(0, b.end.y + 5.0 if r[1] == 0 else b.position.y - 5.0)
			_tag(_at(doc.at(r) + back, 0.5) + Vector2(0, 5), doc.title(r, ed.Battle.FORMS), Color("#d9f0c8") if r[1] == 0 else Color("#ffd2c4"))
	if not ed.hot.is_empty() and ed.hot != ed.sel and ed._drag == "":
		_outline(ed.hot, Color(1, 1, 1, 0.55), 1.5)
	if ed.sel.is_empty() or doc.of(ed.sel) == null:
		return
	_outline(ed.sel, Color("#ffd95a"), 2.4)
	for h in knobs():
		if h[1].x < -9000.0:
			continue
		var on: bool = h[0] == (ed.hot_h if ed._drag == "" else ed._drag)
		var tall: bool = h[0] == "h"
		if tall:
			draw_line(h[1] + Vector2(0, 46), h[1], Color("#ffd95a"), 2.0, true)
			_tag(h[1] + Vector2(34, 5), "%s м" % str(doc.of(ed.sel)["h"]).trim_suffix(".0"), WHITE)
		var rr := (4.0 if h[0][0] == "m" else 6.5) + (2.0 if on else 0.0)
		draw_circle(h[1], rr + 1.6, Style.INK, true, -1, true)
		draw_circle(h[1], rr, Color("#ffd95a") if tall else WHITE, true, -1, true)
