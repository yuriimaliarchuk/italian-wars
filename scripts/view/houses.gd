extends RefCounted
## Хати й церква, складені з балок, каменю й черепиці. style: "north" — фахверк під стрімким дахом (Німеччина, Чехія, Фландрія),
## "italy" — тиньк, кам'яні роги, пологий жолобчастий дах. Усе село — по одній сітці на матеріал. Місце й розмір хат вирішує симуляція.

const Gfx := preload("res://scripts/view/gfx.gd")
const MATS := {          # фактура, рельєф, шорсткість, бруд
	"plaster": ["plaster", 0.02, 0.95, 1.0],
	"stone": ["stone", 0.05, 0.95, 0.7],
	"brick": ["brick", 0.03, 0.95, 0.5],
	"wood": ["planks", 0.03, 0.9, 0.5],
	"tiles": ["tiles", 0.05, 0.85, 0.0],
	"tiles_it": ["tiles_it", 0.09, 0.85, 0.0],
	"thatch": ["thatch", 0.025, 1.0, 0.0],
}
const DARK := Color(0.13, 0.12, 0.12)
const OAK := Color(1.02, 0.98, 0.94)          # множиться на дошки: сіріше й світліше за свіже дерево

var st := {}
var rng := RandomNumberGenerator.new()
var o := Vector3.ZERO            # де стоїть теперішня хата і як повернута
var b := Basis.IDENTITY
var style := "north"
var plain := false               # здалеку: без віконниць, крокв і дрібниць


func _init(s: String, sd := 23) -> void:
	style = s
	rng.seed = sd


func _st(m: String) -> SurfaceTool:
	if not st.has(m):
		st[m] = SurfaceTool.new()
		st[m].begin(Mesh.PRIMITIVE_TRIANGLES)
	return st[m]


## Чотирикутник за годинниковою стрілкою, як на нього дивитись; uv у метрах: x уздовж a→b, y вниз a→d.
func quad(m: String, p: Array, col: Color, off := Vector2.ZERO) -> void:
	var s := _st(m)
	var n: Vector3 = (b * (p[2] - p[0]).cross(p[1] - p[0])).normalized()
	var u: Vector3 = (p[1] - p[0]).normalized()
	var w: Vector3 = (p[3] - p[0])
	w = (w - u * w.dot(u)).normalized()
	for i in ([0, 1, 2, 0, 2, 3] if p.size() > 3 else [0, 1, 2]):
		var v: Vector3 = p[i]
		s.set_normal(n)
		s.set_uv(Vector2((v - p[0]).dot(u), (v - p[0]).dot(w)) + off)
		s.set_uv2(Vector2(v.y - 0.4, 0))
		s.set_color(col)
		s.add_vertex(o + b * v)


func tri(m: String, p0: Vector3, p1: Vector3, p2: Vector3, col: Color) -> void:
	# третя точка дає напрям «вниз» для фактури
	var s := _st(m)
	var n: Vector3 = (b * (p2 - p0).cross(p1 - p0)).normalized()
	for v: Vector3 in [p0, p1, p2]:
		s.set_normal(n)
		s.set_uv(Vector2(v.x + v.z, -v.y))
		s.set_uv2(Vector2(v.y - 0.4, 0))
		s.set_color(col)
		s.add_vertex(o + b * v)


## Брус: середина, розмір, поворот. Волокно йде вздовж найдовшого боку.
func box(m: String, c: Vector3, s: Vector3, col: Color, turn := Basis.IDENTITY) -> void:
	var off := Vector2(rng.randf(), rng.randf()) * 2.0
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var up := Vector3.ZERO
			var long := (ax + 1) % 3 if s[(ax + 1) % 3] > s[(ax + 2) % 3] else (ax + 2) % 3
			up[long] = 1.0
			var rt := up.cross(n)
			var hu := absf(up.dot(s)) / 2.0
			var hr := absf(rt.dot(s)) / 2.0
			var at := n * absf(n.dot(s)) / 2.0
			quad(m, [c + turn * (at - rt * hr + up * hu), c + turn * (at + rt * hr + up * hu), c + turn * (at + rt * hr - up * hu), c + turn * (at - rt * hr - up * hu)], col, off)


## Балка від точки до точки у площині стіни, що дивиться в бік n.
func beam(p0: Vector3, p1: Vector3, wide: float, deep: float, n: Vector3, col: Color) -> void:
	var d := p1 - p0
	var y := d.normalized()
	var x := y.cross(n).normalized()
	box("wood", (p0 + p1) / 2.0, Vector3(wide, d.length(), deep), col, Basis(x, y, x.cross(y)))


func rod(m: String, p0: Vector3, p1: Vector3, r0: float, r1: float, seg: int, col: Color, caps := true) -> void:
	var y := (p1 - p0).normalized()
	var x := y.cross(Vector3(0.3, 0.2, 1.0)).normalized()
	var z := x.cross(y)
	for i in seg:
		var a := TAU * i / seg
		var c := TAU * (i + 1) / seg
		var d0 := x * cos(a) + z * sin(a)
		var d1 := x * cos(c) + z * sin(c)
		quad(m, [p1 + d1 * r1, p1 + d0 * r1, p0 + d0 * r0, p0 + d1 * r0], col, Vector2(a, 0))
		if caps:
			tri(m, p1, p1 + d0 * r1, p1 + d1 * r1, col.lightened(0.25))
			tri(m, p0, p0 + d1 * r0, p0 + d0 * r0, col.lightened(0.25))


func place(h: Dictionary, low: float) -> void:
	b = Basis(Vector3.UP, -float(h["a"]))
	o = Vector3(h["p"].x, low - 0.4, h["p"].y)


func house(h: Dictionary) -> void:
	var l: float = h["l"]
	var w: float = h["w"]
	var z: float = h["h"] + 0.4
	var s: float = h["s"]
	var north := style == "north"
	var straw := s >= 0.6
	var roof := "thatch" if straw else ("tiles" if north else "tiles_it")
	var rise: float = w * (0.62 if north else (0.52 if straw else 0.30))
	var washes: Array = [Color(0.90, 0.86, 0.78), Color(0.90, 0.80, 0.62), Color(0.84, 0.83, 0.79)] if north else [Color(1.0, 0.88, 0.68), Color(0.96, 0.78, 0.62), Color(0.95, 0.92, 0.84), Color(1.0, 0.94, 0.78)]
	var wash: Color = washes[int(s * 97.0) % washes.size()]
	var oak := OAK.darkened(rng.randf_range(0.15, 0.5)) if north else OAK
	box("stone", Vector3(0, 0.42, 0), Vector3(l + 0.22, 0.84, w + 0.22), Color.WHITE)
	_walls(l, w, z, rise, wash)
	if north:
		_frame(l, w, z, rise, oak)
	elif not plain:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var i := 0
				var y := 1.0
				while y < z - 0.2:
					box("stone", Vector3(sx * (l / 2.0 - (0.20 if i % 2 else 0.12)), y, sz * (w / 2.0 - (0.12 if i % 2 else 0.20))), Vector3(0.52 if i % 2 else 0.32, 0.34, 0.32 if i % 2 else 0.52), Color(1.12, 1.08, 1.0))
					y += 0.36
					i += 1
	_openings(l, w, z, rise, oak)
	_roof(roof, l, w, z, rise, 0.55 if not straw else 0.45)
	# комин
	var cx := l * rng.randf_range(0.18, 0.32) * (1.0 if s > 0.3 else -1.0)
	var top := z + rise + 0.75
	box("stone", Vector3(cx, (z + top) / 2.0, w * 0.10), Vector3(0.72, top - z, 0.62), Color(0.95, 0.90, 0.84))
	box("stone", Vector3(cx, top, w * 0.10), Vector3(0.90, 0.14, 0.80), Color(0.85, 0.80, 0.74))
	box("wood", Vector3(cx, top + 0.075, w * 0.10), Vector3(0.44, 0.02, 0.36), DARK * 0.4)
	if not plain:
		_clutter(l, w)


func _walls(l: float, w: float, z: float, rise: float, col: Color) -> void:
	var x := l / 2.0
	var y := w / 2.0
	for sg: float in [-1.0, 1.0]:
		quad("plaster", [Vector3(-x * sg, z, y * sg), Vector3(x * sg, z, y * sg), Vector3(x * sg, 0, y * sg), Vector3(-x * sg, 0, y * sg)], col, Vector2(rng.randf() * 2.0, 0))
		quad("plaster", [Vector3(x * sg, z, y * sg), Vector3(x * sg, z, -y * sg), Vector3(x * sg, 0, -y * sg), Vector3(x * sg, 0, y * sg)], col, Vector2(rng.randf() * 2.0, 0))
		tri("plaster", Vector3(x * sg, z + rise, 0), Vector3(x * sg, z, -y * sg), Vector3(x * sg, z, y * sg), col)


## Фахверк: стояки, лежні, розкоси по кутах і хрести на фронтоні.
func _frame(l: float, w: float, z: float, rise: float, col: Color) -> void:
	var y0 := 0.92
	var mid := lerpf(y0, z, 0.54)
	for sg: float in [-1.0, 1.0]:
		for side in 2:
			var n := Vector3(0, 0, sg) if side == 0 else Vector3(sg, 0, 0)
			var u := Vector3(1, 0, 0) if side == 0 else Vector3(0, 0, 1)
			var half := (l if side == 0 else w) / 2.0
			var at := n * ((w if side == 0 else l) / 2.0 + 0.02)
			for yy: float in ([y0, mid, z - 0.10] if not plain else [y0, z - 0.10]):
				beam(at - u * half + Vector3(0, yy, 0), at + u * half + Vector3(0, yy, 0), 0.22 if yy != mid else 0.16, 0.12, n, col)
			var k := maxi(2, roundi(half * 2.0 / (1.75 if not plain else 3.5)))
			for i in k + 1:
				var x := lerpf(-half + 0.10, half - 0.10, float(i) / k)
				beam(at + u * x + Vector3(0, y0, 0), at + u * x + Vector3(0, z, 0), 0.22 if i in [0, k] else 0.17, 0.13, n, col)
			if plain:
				continue
			var step := (half * 2.0 - 0.2) / k
			for e: float in [-1.0, 1.0]:
				beam(at + u * e * (half - 0.15) + Vector3(0, z - 0.25, 0), at + u * e * (half - 0.10 - step) + Vector3(0, y0 + 0.1, 0), 0.15, 0.09, n, col)
		# фронтон
		var gx := Vector3(sg * (l / 2.0 + 0.02), z, 0)
		var gn := Vector3(sg, 0, 0)
		beam(gx, gx + Vector3(0, rise - 0.1, 0), 0.18, 0.12, gn, col)
		if not plain:
			var hh := rise * 0.46
			var hw := w / 2.0 * (1.0 - 0.46)
			beam(gx + Vector3(0, hh, -hw), gx + Vector3(0, hh, hw), 0.16, 0.10, gn, col)
			for e: float in [-1.0, 1.0]:
				beam(gx + Vector3(0, 0.1, e * w * 0.25), gx + Vector3(0, hh, e * w * 0.25), 0.15, 0.10, gn, col)
				beam(gx + Vector3(0, 0.1, e * w * 0.24), gx + Vector3(0, hh, 0), 0.13, 0.08, gn, col)


## Вікно з рамою, хрестом і віконницями; at — середина на стіні, n — куди дивиться.
func window(at: Vector3, n: Vector3, ww: float, hh: float, col: Color, shut: Color) -> void:
	var u := Vector3.UP.cross(n)
	var turn := Basis(u, Vector3.UP, n)
	box("wood", at + n * 0.03, Vector3(ww, hh, 0.08), DARK, turn)
	if plain:
		return
	for e: float in [-1.0, 1.0]:
		box("wood", at + u * e * ww / 2.0 + n * 0.07, Vector3(0.09, hh + 0.12, 0.14), col, turn)
		box("wood", at + Vector3.UP * e * hh / 2.0 + n * 0.07, Vector3(ww + 0.18, 0.09, 0.16 if e > 0.0 else 0.26), col, turn)
		if shut.a > 0.0:
			var ajar := turn * Basis(Vector3.UP, -e * rng.randf_range(0.10, 0.45))
			box("wood", at + u * e * (ww * 0.78 + 0.04) + n * 0.13, Vector3(ww * 0.50, hh + 0.04, 0.045), Color(shut, 1.0), ajar)
	box("wood", at + n * 0.08, Vector3(0.05, hh, 0.05), col, turn)
	box("wood", at + n * 0.08, Vector3(ww, 0.05, 0.05), col, turn)


func door(at: Vector3, n: Vector3, ww: float, hh: float, col: Color, frame := "wood") -> void:
	var u := Vector3.UP.cross(n)
	var turn := Basis(u, Vector3.UP, n)
	box("wood", at + Vector3.UP * hh / 2.0 + n * 0.05, Vector3(ww, hh, 0.10), col, turn)
	for e: float in [-1.0, 1.0]:
		box(frame, at + u * e * (ww / 2.0 + 0.09) + Vector3.UP * hh / 2.0 + n * 0.08, Vector3(0.20, hh, 0.22), Color(0.9, 0.86, 0.8) if frame == "stone" else OAK * 0.8, turn)
	box(frame, at + Vector3.UP * (hh + 0.10) + n * 0.08, Vector3(ww + 0.42, 0.22, 0.24), Color(0.9, 0.86, 0.8) if frame == "stone" else OAK * 0.8, turn)
	box("stone", at + n * 0.40 + Vector3.UP * 0.02, Vector3(ww + 0.5, 0.20, 0.7), Color(0.9, 0.88, 0.84), turn)
	if not plain:
		for y: float in [0.35, 0.75]:
			box("wood", at + Vector3.UP * hh * y + n * 0.115, Vector3(ww * 0.9, 0.08, 0.02), DARK, turn)
		box("wood", at + Vector3.UP * hh * 0.52 + u * ww * 0.34 + n * 0.13, Vector3(0.05, 0.16, 0.05), DARK, turn)


func _openings(l: float, w: float, z: float, rise: float, oak: Color) -> void:
	var north := style == "north"
	var paint: Color = [Color(0.42, 0.52, 0.40), Color(0.60, 0.36, 0.28), Color(0.55, 0.50, 0.42), Color(0.38, 0.46, 0.52)][rng.randi() % 4]
	var wy := lerpf(0.92, z, 0.60) + (0.05 if north else 0.0)
	var n := int(l / 2.8)
	for sg: float in [-1.0, 1.0]:
		for i in n:
			var x := (i - (n - 1) / 2.0) * 2.7
			var at := Vector3(x, 0, sg * w / 2.0)
			if i == n / 2 and sg > 0.0:
				door(at + Vector3.UP * 0.42, Vector3(0, 0, sg), 1.05, 2.0, Color(0.72, 0.60, 0.50), "wood" if north else "stone")
			else:
				window(at + Vector3.UP * wy, Vector3(0, 0, sg), 0.72, 0.88, oak, paint)
		window(Vector3(sg * l / 2.0, wy, w * 0.02), Vector3(sg, 0, 0), 0.72, 0.88, oak, paint)
		window(Vector3(sg * l / 2.0, z + rise * (0.24 if north else 0.35), 0.0 if not north else w * 0.12), Vector3(sg, 0, 0), 0.50, 0.55, oak, Color(0, 0, 0, 0))


## Двосхилий дах: товстий край, прогин гребеня, карниз із кроквами. eave — виліт над стіною.
func _roof(m: String, l: float, w: float, z: float, rise: float, eave: float, col := Color.WHITE) -> void:
	var straw := m == "thatch"
	var thick := 0.34 if straw else 0.13
	var over := 0.45 if not straw else 0.35          # виліт над фронтоном
	var half := l / 2.0 + over
	var k := rise / (w / 2.0)
	var tint := col.darkened(rng.randf() * 0.18)
	var n := 1 if plain else 8
	var off := Vector2(rng.randf() * 2.0, 0)
	var y0 := z + 0.10
	var pt := func(i: int, sg: float, t: float, up: float) -> Vector3:
		var x := lerpf(-half, half, float(i) / n)
		var sag := -0.10 * sin(PI * float(i) / n) * (1.0 - t * 0.5) if n > 1 else 0.0
		var side := (w / 2.0 + eave) * t
		return Vector3(x * sg, y0 + rise - side * k + sag + up, side * sg)
	for sg: float in [-1.0, 1.0]:
		for i in n:
			var a: Vector3 = pt.call(i, sg, 0.0, thick)
			var c: Vector3 = pt.call(i + 1, sg, 0.0, thick)
			var x0: float = a.x * sg + half
			if straw and not plain:          # солома на гребені й на краю заокруглена
				var h0: Vector3 = pt.call(i, sg, 0.93, thick * 0.92)
				var h1: Vector3 = pt.call(i + 1, sg, 0.93, thick * 0.92)
				quad(m, [a, c, h1, h0], tint, off + Vector2(x0, 0))
				quad(m, [h0, h1, pt.call(i + 1, sg, 1.0, thick * 0.35), pt.call(i, sg, 1.0, thick * 0.35)], tint.darkened(0.1), off + Vector2(x0, 0.3))
				quad(m, [pt.call(i, sg, 1.0, thick * 0.35), pt.call(i + 1, sg, 1.0, thick * 0.35), pt.call(i + 1, sg, 0.95, -0.12), pt.call(i, sg, 0.95, -0.12)], tint.darkened(0.45), off + Vector2(x0, 0.6))
			else:
				quad(m, [a, c, pt.call(i + 1, sg, 1.0, thick), pt.call(i, sg, 1.0, thick)], tint, off + Vector2(x0, 0))
				quad(m, [pt.call(i, sg, 1.0, thick), pt.call(i + 1, sg, 1.0, thick), pt.call(i + 1, sg, 1.0, 0.0), pt.call(i, sg, 1.0, 0.0)], tint.darkened(0.35), off + Vector2(x0, 0))
			quad("wood", [pt.call(i + 1, sg, 0.0, 0.0), pt.call(i, sg, 0.0, 0.0), pt.call(i, sg, 1.0, -0.02), pt.call(i + 1, sg, 1.0, -0.02)], OAK * 0.5)
		# край над фронтоном: торець даху й дошка
		for e in [0, n]:
			var g := [pt.call(e, sg, 0.0, thick), pt.call(e, sg, 1.0, thick * (0.35 if straw else 1.0)), pt.call(e, sg, 1.0, -0.02), pt.call(e, sg, 0.0, 0.0)]
			for back in 2:          # торець видно з обох боків: зі споду теж
				quad(m if straw else "wood", g if back == 0 else [g[1], g[0], g[3], g[2]], tint.darkened(0.3) if straw else OAK * 0.7)
	if plain:
		return
	for i in n:
		var p0: Vector3 = pt.call(i, 1.0, 0.0, thick + (0.02 if not straw else 0.0))
		var p1: Vector3 = pt.call(i + 1, 1.0, 0.0, thick + (0.02 if not straw else 0.0))
		rod(m, p0, p1, 0.13 if not straw else 0.17, 0.13 if not straw else 0.17, 8, tint.darkened(0.12 if not straw else 0.04), i in [0, n - 1])
	var m0 := int(l / 0.95)
	for sg: float in [-1.0, 1.0]:
		for i in m0 + 1:
			var x := lerpf(-l / 2.0 + 0.1, l / 2.0 - 0.1, float(i) / m0)
			var e0 := Vector3(x, y0 + rise - w / 2.0 * k - 0.14, sg * (w / 2.0 - 0.05))
			var e1 := Vector3(x, y0 + rise - (w / 2.0 + eave - 0.06) * k - 0.10, sg * (w / 2.0 + eave - 0.06))
			beam(e0, e1, 0.11, 0.13, Vector3.UP, OAK * 0.75)


## Під стіною: дрова, бочка, лава, драбина — у кожної хати щось своє.
func _clutter(l: float, w: float) -> void:
	var back := -w / 2.0 - 0.45
	var pick := rng.randi() % 3
	if pick != 1:
		var x0 := -l * 0.36
		for row in 4:
			for i in 9 - row % 2:
				var r := rng.randf_range(0.085, 0.115)
				var p := Vector3(x0 + i * 0.22 + (row % 2) * 0.11, 0.52 + row * 0.19, back)
				rod("wood", p + Vector3(0, 0, -0.32), p + Vector3(0, 0, 0.32), r, r, 6, Color(1.0, 0.86, 0.66).darkened(rng.randf() * 0.35))
	if pick != 0:
		var p := Vector3(l * 0.40, 0.40, w / 2.0 + 0.50)
		rod("wood", p, p + Vector3.UP * 0.42, 0.27, 0.34, 10, OAK, false)
		rod("wood", p + Vector3.UP * 0.42, p + Vector3.UP * 0.84, 0.34, 0.27, 10, OAK)
		for y: float in [0.16, 0.66]:
			rod("wood", p + Vector3.UP * y, p + Vector3.UP * (y + 0.05), 0.325, 0.33, 10, DARK * 1.5, false)
	if pick == 2:
		var q := Vector3(-l * 0.30, 0.40, w / 2.0 + 0.45)
		box("wood", q + Vector3(0, 0.44, 0), Vector3(1.6, 0.07, 0.34), OAK)
		for e: float in [-0.6, 0.6]:
			box("wood", q + Vector3(e, 0.2, 0), Vector3(0.09, 0.44, 0.28), OAK * 0.8)
	elif pick == 1:
		var p0 := Vector3(l * 0.12, 0.40, back - 0.35)
		var p1 := Vector3(l * 0.12, 3.5, back + 0.35)
		for e: float in [-0.22, 0.22]:
			beam(p0 + Vector3(e, 0, 0), p1 + Vector3(e, 0, 0), 0.06, 0.06, Vector3(0, 0, -1), OAK)
		for i in 9:
			box("wood", p0.lerp(p1, (i + 0.7) / 9.4), Vector3(0.44, 0.045, 0.045), OAK)


## Стрілчасте чи кругле вікно: темне скло в кам'яній оправі.
func arch(at: Vector3, n: Vector3, ww: float, hh: float, deep := 0.10) -> void:
	var u := Vector3.UP.cross(n)
	var pts: Array = [Vector2(-ww / 2.0, 0), Vector2(-ww / 2.0, hh - ww / 2.0)]
	var peak := 1.35 if style == "north" else 1.0
	for i in range(1, 8):
		var a := PI * (1.0 - i / 8.0)
		pts.append(Vector2(cos(a) * ww / 2.0, hh - ww / 2.0 + sin(a) * ww / 2.0 * peak))
	pts.append(Vector2(ww / 2.0, hh - ww / 2.0))
	pts.append(Vector2(ww / 2.0, 0))
	var c := at + Vector3.UP * hh * 0.5 + n * 0.03
	for i in pts.size():
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[(i + 1) % pts.size()]
		tri("wood", c, at + u * p.x + Vector3.UP * p.y + n * 0.03, at + u * q.x + Vector3.UP * q.y + n * 0.03, DARK)
		var d := (q - p).normalized()
		var x := u * d.x + Vector3.UP * d.y
		box("stone", at + u * (p.x + q.x) / 2.0 + Vector3.UP * (p.y + q.y) / 2.0 + n * deep / 2.0, Vector3(p.distance_to(q) + 0.10, 0.22, deep + 0.06), Color(1.08, 1.04, 0.96), Basis(x, n.cross(x), n))


func church(h: Dictionary) -> void:
	var l: float = h["l"]
	var w: float = h["w"]
	var z: float = h["h"] + 0.4
	var north := style == "north"
	var roof := "tiles" if north else "tiles_it"
	var rise := w * (0.80 if north else 0.36)
	var wash := Color(0.90, 0.88, 0.82) if north else Color(0.95, 0.86, 0.72)
	box("stone", Vector3(0, 0.6, 0), Vector3(l + 0.3, 1.2, w + 0.3), Color.WHITE)
	_walls(l, w, z, rise, wash)
	_roof(roof, l, w, z, rise, 0.45)
	var n := 4
	for sg: float in [-1.0, 1.0]:
		for i in n + 1:          # контрфорси
			var x := lerpf(-l / 2.0 + 0.3, l / 2.0 - 0.3, float(i) / n)
			box("stone", Vector3(x, z * 0.36, sg * (w / 2.0 + 0.28)), Vector3(0.55, z * 0.72, 0.60), Color(1.02, 1.0, 0.95))
			box("stone", Vector3(x, z * 0.74, sg * (w / 2.0 + 0.24)), Vector3(0.65, 0.16, 0.78), Color(0.88, 0.85, 0.80), Basis(Vector3.RIGHT, sg * 0.5))
		for i in n:
			if i == 1 and sg > 0.0:
				continue
			arch(Vector3(lerpf(-l / 2.0 + 0.3, l / 2.0 - 0.3, (i + 0.5) / n), 2.6, sg * w / 2.0), Vector3(0, 0, sg), 0.95, 3.0)
		box("stone", Vector3(0, z - 0.12, sg * (w / 2.0 + 0.06)), Vector3(l, 0.26, 0.24), Color(1.05, 1.02, 0.96))
	var dx := lerpf(-l / 2.0 + 0.3, l / 2.0 - 0.3, 1.5 / n)
	arch(Vector3(dx, 0.5, w / 2.0), Vector3(0, 0, 1), 1.75, 3.1, 0.30)
	box("wood", Vector3(dx, 1.75, w / 2.0 + 0.08), Vector3(1.6, 2.4, 0.08), Color(0.62, 0.46, 0.36))
	box("wood", Vector3(dx, 1.75, w / 2.0 + 0.13), Vector3(0.05, 2.4, 0.04), DARK)
	box("stone", Vector3(dx, 0.42, w / 2.0 + 0.7), Vector3(2.6, 0.22, 1.2), Color(0.92, 0.9, 0.86))
	# вівтар: гранчаста прибудова зі сходу
	var ax := l / 2.0
	var ring: Array = []
	for i in 6:
		var a := -PI / 2.0 + PI * i / 5.0
		ring.append(Vector3(ax + cos(a) * 2.3, 0, sin(a) * w * 0.36))
	var az := z * 0.78
	for i in 5:
		var p: Vector3 = ring[i]
		var q: Vector3 = ring[i + 1]
		quad("plaster", [q + Vector3.UP * az, p + Vector3.UP * az, p, q], wash)
		var out := ((p + q) / 2.0 - Vector3(ax, 0, 0)).normalized()
		var tip := Vector3(ax - 0.05, az + w * 0.30, 0)
		quad(roof, [tip + (q - p) * 0.01, tip, Vector3(ax, 0, 0) + (p - Vector3(ax, 0, 0)) * 1.15 + Vector3.UP * (az - 0.05), Vector3(ax, 0, 0) + (q - Vector3(ax, 0, 0)) * 1.15 + Vector3.UP * (az - 0.05)], Color.WHITE)
		if i in [1, 3]:
			arch((p + q) / 2.0 + Vector3.UP * 2.2, out, 0.7, 2.2)
	# дзвіниця
	var t := Vector3(-l / 2.0 - 1.6, 0, 0)
	var th := 13.0
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI / 2.0)
		var f := turn * Vector3(0, 0, 2.0)
		var r := turn * Vector3(2.0, 0, 0)
		quad("plaster" if north else "stone", [t + f - r + Vector3.UP * th, t + f + r + Vector3.UP * th, t + f + r, t + f - r], wash if north else Color(1.12, 1.04, 0.92))
		arch(t + f + Vector3.UP * 9.6, turn * Vector3(0, 0, 1), 1.25, 2.4, 0.16)
		for k in 3:          # жалюзі дзвонів
			box("wood", t + f * 1.02 + Vector3.UP * (9.95 + k * 0.5), Vector3(1.15, 0.07, 0.22), OAK * 0.7, turn * Basis(Vector3.RIGHT, 0.6))
		if i % 2 == 0:
			arch(t + f + Vector3.UP * 5.2, turn * Vector3(0, 0, 1), 0.45, 1.3)
		var y := 0.6
		var j := 0
		while y < th and north:
			for e: float in [-1.0, 1.0]:
				box("stone", t + f * 1.0 + r * e * 0.92 + Vector3.UP * y, Vector3(0.62 if j % 2 else 0.36, 0.40, 0.10), Color(1.04, 1.0, 0.94), turn)
			y += 0.44
			j += 1
	for y: float in [4.6, 9.0, 12.95]:
		box("stone", t + Vector3.UP * y, Vector3(4.3, 0.24, 4.3), Color(1.05, 1.02, 0.96))
	box("stone", t + Vector3.UP * 0.6, Vector3(4.3, 1.2, 4.3), Color.WHITE)
	var top := th + (7.2 if north else 2.6)
	for i in 8:
		var a0 := TAU * (i + 0.5) / 8.0
		var a1 := TAU * (i + 1.5) / 8.0
		var sq := func(a: float) -> Vector3: return Vector3(clampf(cos(a) * 1.5, -1.0, 1.0), 0, clampf(sin(a) * 1.5, -1.0, 1.0)) * 2.35
		var p0: Vector3 = t + sq.call(a0) + Vector3.UP * (th + 0.05)
		var p1: Vector3 = t + sq.call(a1) + Vector3.UP * (th + 0.05)
		var tip := t + Vector3.UP * top
		quad(roof, [tip, tip + (p0 - p1) * 0.01, p0, p1], Color(0.86, 0.84, 0.84) if north else Color.WHITE)
	box("wood", t + Vector3.UP * (top + 0.75), Vector3(0.09, 1.6, 0.09), DARK)
	box("wood", t + Vector3.UP * (top + 1.05), Vector3(0.75, 0.09, 0.09), DARK)


## Криниця під дашком.
func well(p: Vector2, low: float) -> void:
	b = Basis(Vector3.UP, 0.6)
	o = Vector3(p.x, low, p.y)
	rod("stone", Vector3(0, -0.3, 0), Vector3(0, 0.85, 0), 0.82, 0.80, 12, Color.WHITE)
	rod("wood", Vector3(0, 0.86, 0), Vector3(0, 0.87, 0), 0.60, 0.60, 12, DARK * 0.3)
	for e: float in [-1.0, 1.0]:
		box("wood", Vector3(e * 0.86, 1.15, 0), Vector3(0.14, 2.3, 0.14), OAK)
	rod("wood", Vector3(-0.9, 1.75, 0), Vector3(0.9, 1.75, 0), 0.09, 0.09, 7, OAK)
	rod("wood", Vector3(0, 1.72, 0), Vector3(0, 1.15, 0), 0.015, 0.015, 4, DARK)
	rod("wood", Vector3(0, 0.90, 0), Vector3(0, 1.18, 0), 0.12, 0.15, 8, OAK)
	for sg: float in [-1.0, 1.0]:
		box("wood", Vector3(0, 2.42, sg * 0.42), Vector3(2.3, 0.06, 1.05), OAK * 0.9, Basis(Vector3.RIGHT, sg * 0.62))


## Копиця: пузата, на жердині, а не куля.
func stack(p: Vector2, low: float, r: float) -> void:
	b = Basis(Vector3.UP, rng.randf() * TAU)
	o = Vector3(p.x, low - 0.1, p.y)
	var prof := [[0.0, 0.90], [0.3, 1.03], [0.65, 1.07], [1.0, 1.0], [1.35, 0.80], [1.7, 0.50], [2.0, 0.22], [2.15, 0.05]]
	var t := _st("thatch")
	for i in prof.size() - 1:
		for j in 18:
			for q in [[0, 1], [1, 1], [1, 0], [0, 1], [1, 0], [0, 0]]:
				var g: Array = prof[i + q[1]]
				var a: float = -TAU * (j + q[0]) / 18.0
				var lump: float = 1.0 + 0.05 * sin(float((j + q[0]) % 18) * 2.1 + i + q[1])
				t.set_normal(b * Vector3(cos(a), lerpf(-0.1, 1.2, float(i + q[1]) / prof.size()), sin(a)).normalized())
				t.set_uv(Vector2((j + q[0]) / 18.0 * 8.0, -float(g[0]) * r * 0.22))
				t.set_uv2(Vector2(float(g[0]) * r, 0))
				t.set_color(Color(1.25, 1.14, 0.86))
				t.add_vertex(o + b * Vector3(cos(a) * g[1] * lump, g[0], sin(a) * g[1] * lump) * r)
	box("wood", Vector3.UP * 2.2 * r, Vector3(0.07, 0.8, 0.07), OAK)


## Готові сітки: по одному вузлу на матеріал.
func nodes() -> Array:
	var out: Array = []
	for m in st:
		var s: SurfaceTool = st[m]
		s.index()
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/wall.gdshader")
		mat.set_shader_parameter("tex", Gfx.soft(load("res://assets/battle/%s.png" % MATS[m][0])))
		mat.set_shader_parameter("bump", MATS[m][1])
		mat.set_shader_parameter("rough", MATS[m][2])
		mat.set_shader_parameter("grime", MATS[m][3])
		s.set_material(mat)
		var n := MeshInstance3D.new()
		n.mesh = s.commit()
		out.append(n)
	return out
