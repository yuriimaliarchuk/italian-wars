class_name ViewFort
extends ViewPart
## Мури на картинці: цегляне лице з зубцями, земляний насип за ним, рів попереду, вежі, завал у проломі.
## Форму землі дає симуляція (war.fort.height), тут вона лише дрібніше розрізана: рельєф поля під насипом притоплено (relief.terrain_arrays).
## Мур поділено на клапті по CHUNK метрів: обвалився — переробляємо лише той, де пролом.

const Gfx := preload("res://scripts/view/gfx.gd")
const Houses := preload("res://scripts/view/houses.gd")
const CHUNK := 36.0
const TOP := 1.15            # м: бруствер над насипом
const TOOTH := 0.95         # зубець над бруствером
const THICK := 0.9
const BRICK := Color(0.92, 0.95, 0.93)
var _flats: Array = []
var _bits: Array = []           # {wall, a, z, nodes}


func build_fort() -> void:
	for q in _bits:
		for n in q["nodes"]:
			n.queue_free()
	_bits = []
	if not sim.fort.on:
		return
	for w in sim.fort.walls.size():
		var l := _length(w)
		var n := maxi(1, int(l / CHUNK))
		for i in n:
			var q := {"wall": w, "a": l * i / n, "z": l * (i + 1) / n, "nodes": []}
			_bits.append(q)
			_make(q)
		_towers(w)
	_floors()


func _floors() -> void:
	for n in _flats:
		n.queue_free()
	_flats = []
	for w in sim.fort.walls.size():
		_plateau(w)


## Мур обвалився в точці p: картинка й карта висот під ногами бійців.
func fell(p: Vector2, wide: float) -> void:
	for q in _bits:
		var a := _along(q["wall"], q["a"])
		var z := _along(q["wall"], q["z"])
		if sim.seg_dist(p, a[0], z[0]) < wide * 0.5 + 24.0:
			for n in q["nodes"]:
				n.queue_free()
			q["nodes"] = []
			_make(q)
	_floors()
	var hm: int = relief.hm
	var r := wide * 0.5 + 34.0
	var lo := ((p - Vector2(r, r) + Vector2(EXT, EXT)) / (EXT * 2.0) * hm).floor()
	var hi := ((p + Vector2(r, r) + Vector2(EXT, EXT)) / (EXT * 2.0) * hm).ceil()
	for j in range(maxi(0, int(lo.y)), mini(hm, int(hi.y))):
		for i in range(maxi(0, int(lo.x)), mini(hm, int(hi.x))):
			relief.hi_map.set_pixel(i, j, Color(ground(Vector2((i + 0.5) / hm, (j + 0.5) / hm) * EXT * 2.0 - Vector2(EXT, EXT)), 0, 0))
	relief.hmap.update(relief.hi_map)


func _length(w: int) -> float:
	var s := 0.0
	var pts: PackedVector2Array = sim.fort.walls[w]["pts"]
	for i in pts.size() - 1:
		s += pts[i].distance_to(pts[i + 1])
	return s


## Точка на лиці за відстанню від початку: [точка, напрям усередину, зрізаний на розі].
func _along(w: int, at: float) -> Array:
	var q: Dictionary = sim.fort.walls[w]
	var pts: PackedVector2Array = q["pts"]
	var ins: PackedVector2Array = q["in"]
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		if at <= l + 0.001 or i == pts.size() - 2:
			var n: Vector2 = ins[i]
			if at < 0.01 and i > 0:
				n = (ins[i - 1] + ins[i]).normalized()
			elif at > l - 0.01 and i < ins.size() - 1:
				n = (ins[i + 1] + ins[i]).normalized()
			return [pts[i].lerp(pts[i + 1], clampf(at / l, 0.0, 1.0)), n, ins[i]]
		at -= l
	return [pts[-1], ins[-1], ins[-1]]


## Поперечники клаптя: кожні півтора метра й на кожному розі.
func _rows(q: Dictionary) -> Array:
	var stops: Array = []
	var n := maxi(1, int((q["z"] - q["a"]) / 1.5))
	for i in n + 1:
		stops.append(lerpf(q["a"], q["z"], float(i) / n))
	var s := 0.0
	var pts: PackedVector2Array = sim.fort.walls[q["wall"]]["pts"]
	for i in pts.size():
		if s > q["a"] + 0.2 and s < q["z"] - 0.2:
			stops.append(s)
		if i < pts.size() - 1:
			s += pts[i].distance_to(pts[i + 1])
	stops.sort()
	return stops


func _make(q: Dictionary) -> void:
	_earth(q)
	_face(q)


## Земля: рів, насип, завал. Смуга із запасом по краях, щоб сховати притоплений рельєф.
func _earth(q: Dictionary) -> void:
	var w: Dictionary = sim.fort.walls[q["wall"]]
	var mw := float(w["moat"][0])
	var deep: float = float(w["w"]) + sim.fort.RAMP
	var cut: Array = [-mw - 7.0, -mw - 4.0, -mw - 1.5, -mw, -mw + 1.3, -mw + 2.6, -4.5, -3.0, -1.6, -0.7, -0.05, 0.06, 0.5, 1.5, 3.0, 5.0, 7.0, float(w["w"]), deep - 8.0, deep - 5.0, deep - 2.0, deep, deep + 3.0, deep + 7.0]
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 0.09
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := _rows(q)
	for at in rows:
		var e := _along(q["wall"], at)
		for d: float in cut:
			var p: Vector2 = e[0] + e[1] * d
			var k: float = sim.fort.open_at(w, e[0])
			var edge := smoothstep(-mw - 7.0, -mw - 3.0, d) * smoothstep(deep + 7.0, deep + 1.0, d)
			var v := nz.get_noise_2dv(p * 2.0)
			st.set_color(_soil(w, p, d if d < 0.0 else _depth(w, p), k, v, edge if d < 0.0 else smoothstep(deep + 7.0, deep + 1.0, _depth(w, p))))
			st.set_uv(p / 26.0)
			st.add_vertex(Vector3(p.x, ground(p) + 0.02 + 0.03 * edge + (v * 0.25 * k if absf(d) < 9.0 else 0.0), p.y))
	var c := cut.size()
	# на розі бастіону смуги сходяться й лізуть одна в одну: малюємо лише те, що справді найближче до свого лиця
	var ok := PackedByteArray()
	for at in rows:
		var e := _along(q["wall"], at)
		for d: float in cut:
			ok.append(int(absf(absf(float(sim.fort.face_at(w, e[0] + e[1] * d)[0])) - absf(d)) < 1.0 and not (d > 1.0 and w["fills"].any(func(f): return (e[0] + e[1] * d).distance_to(Vector2(f.x, f.y)) < f.z - 2.5))))
	for i in rows.size() - 1:
		for j in c - 1:
			var a := i * c + j
			if ok[a] + ok[a + 1] + ok[a + c] + ok[a + c + 1] < 4:
				continue
			var flip: bool = Vector2(1, 0).cross(Vector2(0, 1)) * (_along(q["wall"], rows[i + 1])[0] - _along(q["wall"], rows[i])[0]).cross(_along(q["wall"], rows[i])[2]) > 0.0
			for z in ([a, a + c, a + c + 1, a, a + c + 1, a + 1] if flip else [a, a + c + 1, a + c, a, a + 1, a + c + 1]):
				st.add_index(z)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = nature.ground_mat(true) if Gfx.full else _plain()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	q["nodes"].append(mi)


## Барва землі: рів темний, насип утоптаний, спина дерниста (там просвічує трава поля), у проломі цегляна потерть.
func _soil(w: Dictionary, _p: Vector2, d: float, k: float, v: float, edge: float) -> Color:
	var mw := float(w["moat"][0])
	var deep: float = float(w["w"]) + sim.fort.RAMP
	var col := Color("#6b5838")
	var on := 0.75
	if d < 0.0:
		col = col.lerp(Color("#33291b"), smoothstep(-mw - 1.0, -mw + 3.0, d) * (1.0 - k))
	elif d < float(w["w"]):
		col = Color("#75643f")
		on = 0.8
	else:
		col = Color("#75643f").lerp(Color("#5c6632"), smoothstep(0.0, 3.0, d - float(w["w"])))      # тло густе: інакше на схилі проступає щебінь
		on = lerpf(0.92, 0.3, smoothstep(deep - 3.0, deep + 3.0, d))
	on = lerpf(on, 0.9, k * smoothstep(-11.0, -4.0, d) * smoothstep(deep, 6.0, d))
	col = col.lerp(Color("#6d4b36"), k * smoothstep(-11.0, -4.0, d) * smoothstep(deep, 6.0, d))
	return Color(col.darkened(clampf(0.08 - v * 0.25, 0.0, 0.3)), edge * clampf(on + v * 0.6, 0.1, 1.0))


## Наскільки глибоко за лицем ця точка, рахуючи суцільний насип бастіону за мур: барва мусить залежати лише від місця, інакше видно шви.
func _depth(w: Dictionary, p: Vector2) -> float:
	var d: float = maxf(0.0, sim.fort.face_at(w, p)[0])
	for f: Vector3 in w["fills"]:
		d = minf(d, maxf(0.0, p.distance_to(Vector2(f.x, f.y)) - f.z) + float(w["w"]) - 0.1)
	return d


## Суцільний насип бастіону: сітка поверх усього кола.
func _plateau(w: int) -> void:
	var q: Dictionary = sim.fort.walls[w]
	for f: Vector3 in q["fills"]:
		var r: float = f.z + sim.fort.RAMP + 5.0
		var n := int(r * 2.0 / 1.3)
		var nz := FastNoiseLite.new()
		nz.seed = 5
		nz.frequency = 0.09
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ok := PackedByteArray()
		for j in n + 1:
			for i in n + 1:
				var p := Vector2(f.x - r + i * 1.3, f.y - r + j * 1.3)
				var e: Array = sim.fort.face_at(q, p)
				var d: float = e[0]
				var far: float = p.distance_to(Vector2(f.x, f.y))
				# смуга звичайного насипу сама малює своє: тут лише те, чого їй бракує
				ok.append(int(d > 0.3 and far < r))
				var inner := _depth(q, p)
				var edge := smoothstep(float(q["w"]) + sim.fort.RAMP + 7.0, float(q["w"]) + sim.fort.RAMP + 1.0, inner)
				var v := nz.get_noise_2dv(p * 2.0)
				st.set_color(_soil(q, p, inner, sim.fort.open_at(q, e[1]), v, edge))
				st.set_uv(p / 26.0)
				st.add_vertex(Vector3(p.x, ground(p) + 0.05 + 0.03 * edge, p.y))
		for j in n:
			for i in n:
				var a := j * (n + 1) + i
				if ok[a] + ok[a + 1] + ok[a + n + 1] + ok[a + n + 2] == 4:
					for z in [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]:
						st.add_index(z)
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = nature.ground_mat(true) if Gfx.full else _plain()
		add_child(mi)
		_flats.append(mi)


func _plain() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## На скільки мур тут цілий заввишки: у проломі нема, край обламаний сходинками, побитий — нижчий.
func _stands(w: Dictionary, p: Vector2, rng: float) -> float:
	var full: float = w["h"] + TOP
	for g in w["gaps"]:
		var d: float = p.distance_to(g["p"])
		var half: float = g["w"] * 0.5
		if g["hp"] <= 0.0:
			if d < half:
				return 0.5 + rng * 0.9
			full = minf(full, lerpf(1.2, full, clampf((d - half) / 5.0 + (rng - 0.5) * 0.35, 0.0, 1.0)))
		elif d < half:
			full -= (1.0 - g["hp"] / g["hp0"]) * 1.3 * (1.0 - d / half) + rng * 0.25
	return full


## Цегла: лице, бруствер із зубцями, внутрішній бік. Знизу лице йде в рів.
func _face(q: Dictionary) -> void:
	var w: Dictionary = sim.fort.walls[q["wall"]]
	var made := Houses.new("italy", 31 + int(q["a"]))
	made.o = Vector3.ZERO
	made.b = Basis.IDENTITY
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + int(q["a"])
	var rows := _rows(q)
	var rubble: Array = []
	for i in rows.size() - 1:
		var l: float = rows[i + 1] - rows[i]
		if l < 0.05:
			continue
		var ea := _along(q["wall"], rows[i])
		var ez := _along(q["wall"], rows[i + 1])
		var a: Vector2 = ea[0]
		var z: Vector2 = ez[0]
		var inn := THICK
		var mid := a.lerp(z, 0.5)
		var base: float = sim.height_exact(mid - ea[2] * 1.4) - 0.6
		var flat: float = sim.height_exact(mid - ea[2] * (float(w["moat"][0]) + 3.0))
		var full: float = w["h"] + TOP
		var hs := _stands(w, mid, rng.randf())
		var whole := hs > full - 0.3
		var top := flat + hs + (TOOTH if whole and int(rows[i] / 1.5) % 2 == 0 else 0.0)
		var col := BRICK.darkened(rng.randf() * 0.06 + (0.12 if not whole else 0.0))
		# лицем назовні: a→z, якщо так праворуч, інакше навпаки
		if (z - a).cross(ea[2]) > 0.0:
			var t := a
			a = z
			z = t
			var t2 := ea
			ea = ez
			ez = t2
		var oa := Vector3(a.x, 0, a.y)
		var oz := Vector3(z.x, 0, z.y)
		var ia := oa + Vector3(ea[1].x, 0, ea[1].y) * inn
		var iz := oz + Vector3(ez[1].x, 0, ez[1].y) * inn
		var up := func(v: Vector3, y: float) -> Vector3: return Vector3(v.x, y, v.z)
		var u := Vector2(rows[i], 0)
		var y0 := base
		var slope := Vector3(-ea[2].x, 0, -ea[2].y) * 0.55      # низ лиця трохи виступає
		made.quad("brick", [up.call(oa, top), up.call(oz, top), up.call(oz, flat + 1.2) if top > flat + 1.3 else up.call(oz, y0) + slope, up.call(oa, flat + 1.2) if top > flat + 1.3 else up.call(oa, y0) + slope], col, u)
		if top > flat + 1.3:
			made.quad("brick", [up.call(oa, flat + 1.2), up.call(oz, flat + 1.2), up.call(oz, y0) + slope, up.call(oa, y0) + slope], col.darkened(0.05), u + Vector2(0, top - flat - 1.2))
		made.quad("brick", [up.call(ia, top), up.call(iz, top), up.call(oz, top), up.call(oa, top)], col.darkened(0.08), u)
		made.quad("brick", [up.call(iz, top), up.call(ia, top), up.call(ia, minf(top - 0.2, flat + w["h"] - 0.3)), up.call(iz, minf(top - 0.2, flat + w["h"] - 0.3))] if hs > 2.5 else [up.call(iz, top), up.call(ia, top), up.call(ia, y0), up.call(iz, y0)], col.darkened(0.08), u)
		# торці зубців і обламаних сходинок
		made.quad("brick", [up.call(ia, top), up.call(oa, top), up.call(oa, top - 2.2), up.call(ia, top - 2.2)], col.darkened(0.1), u)
		made.quad("brick", [up.call(oz, top), up.call(iz, top), up.call(iz, top - 2.2), up.call(oz, top - 2.2)], col.darkened(0.1), u)
		# камінний поясок під бруствером
		if whole:
			var band := Vector3(-ea[2].x, 0, -ea[2].y) * 0.14
			var y1: float = flat + w["h"] - 0.25
			made.quad("stone", [up.call(oa, y1 + 0.26) + band, up.call(oz, y1 + 0.26) + band, up.call(oz, y1) + band, up.call(oa, y1) + band], Color(0.95, 0.92, 0.86), u)
			made.quad("stone", [up.call(oa, y1 + 0.26), up.call(oz, y1 + 0.26), up.call(oz, y1 + 0.26) + band, up.call(oa, y1 + 0.26) + band], Color(0.95, 0.92, 0.86), u)
		if hs < 2.0:
			for k in 7:
				rubble.append([mid, ea[2]])
	var deep := float(w["w"])
	for r in rubble:
		var d := rng.randf_range(-sim.fort.TALUS - 2.0, deep)
		var p: Vector2 = r[0] + r[1] * d + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		var s := rng.randf_range(0.22, 0.75) * (1.35 if rng.randf() < 0.14 else 1.0)
		var turn := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		made.box("brick", Vector3(p.x, ground(p) + s * 0.12, p.y), Vector3(s * 1.3, s * 0.7, s), BRICK.darkened(rng.randf() * 0.3), turn)
	for n in made.nodes():
		add_child(n)
		q["nodes"].append(n)


## Вежі на мурі: квадратні, під черепицею; брама в них замурована.
func _towers(w: int) -> void:
	var made := Houses.new("italy", 91)
	made.o = Vector3.ZERO
	made.b = Basis.IDENTITY
	for t in sim.fort.walls[w].get("towers", []):
		var p := Vector2(t[0], t[1])
		var gate: bool = t.size() > 2
		var half := 4.6 if gate else 3.4
		var high := 15.0 if gate else 11.5
		var f: Array = sim.fort.face_at(sim.fort.walls[w], p)
		var n: Vector2 = f[2]
		var r := Vector2(-n.y, n.x)
		var low: float = sim.height_exact(f[1] - n * 2.0) - 0.8
		var flat: float = sim.height_exact(f[1] - n * 14.0)
		var c: Vector2 = f[1] + n * (half - 2.2)
		var at := func(x: float, y: float, h: float) -> Vector3:
			var q := c + r * x - n * y
			return Vector3(q.x, h, q.y)
		var top := flat + high
		for k in 4:
			var q0: Vector2 = [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)][k]
			var q1: Vector2 = [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)][k]
			var l0: Vector3 = at.call(q0.x * half, q0.y * half, 0.0)
			var l1: Vector3 = at.call(q1.x * half, q1.y * half, 0.0)
			var cm := Vector3(c.x, 0, c.y)
			var out := ((l0 + l1) * 0.5 - cm).normalized()
			if (l1 - l0).cross(Vector3.DOWN).dot(out) < 0.0:
				var s := l0
				l0 = l1
				l1 = s
			var lift := func(v: Vector3, h: float) -> Vector3: return Vector3(v.x, h, v.z)
			made.quad("brick", [lift.call(l0, top), lift.call(l1, top), lift.call(l1, low), lift.call(l0, low)], BRICK.darkened(0.03 * k))
			# бійниці, поясок і піддашшя
			var side := (l1 - l0).normalized()
			for x: float in ([-0.5, 0.5] if gate else [0.0]):
				for h: float in ([6.5, 11.0] if gate else [8.2]):
					var m := (l0 + l1) * 0.5 + side * x * half + out * 0.02
					made.quad("stone", [lift.call(m - side * 0.32, flat + h + 1.1), lift.call(m + side * 0.32, flat + h + 1.1), lift.call(m + side * 0.32, flat + h), lift.call(m - side * 0.32, flat + h)], Color(0.10, 0.09, 0.09))
			made.quad("stone", [lift.call(l0 + out * 0.15, flat + sim.fort.walls[w]["h"] + 0.1), lift.call(l1 + out * 0.15, flat + sim.fort.walls[w]["h"] + 0.1), lift.call(l1 + out * 0.15, flat + sim.fort.walls[w]["h"] - 0.25), lift.call(l0 + out * 0.15, flat + sim.fort.walls[w]["h"] - 0.25)], Color(0.95, 0.92, 0.86))
			var e0: Vector3 = lift.call(l0, top - 0.1) + (l0 - cm) * Vector3(0.14, 0, 0.14)
			var e1: Vector3 = lift.call(l1, top - 0.1) + (l1 - cm) * Vector3(0.14, 0, 0.14)
			made.tri("tiles_it", Vector3(c.x, top + half * 0.62, c.y), e1, e0, Color.WHITE)
			made.tri("tiles_it", Vector3(c.x, top + half * 0.55, c.y), e0, e1, Color(0.3, 0.26, 0.22))
		if gate:             # брама: камінна арка, замурована цеглою
			var g := c - n * (half + 0.06)
			for q in [[1.9, 4.6, "stone", Color(0.92, 0.88, 0.80), 0.0], [1.45, 4.1, "brick", BRICK.darkened(0.25), 0.03]]:
				var b := g - n * float(q[4])
				made.quad(q[2], [Vector3((b - r * q[0]).x, flat + q[1], (b - r * q[0]).y), Vector3((b + r * q[0]).x, flat + q[1], (b + r * q[0]).y), Vector3((b + r * q[0]).x, low, (b + r * q[0]).y), Vector3((b - r * q[0]).x, low, (b - r * q[0]).y)] if r.cross(n) < 0.0 else [Vector3((b + r * q[0]).x, flat + q[1], (b + r * q[0]).y), Vector3((b - r * q[0]).x, flat + q[1], (b - r * q[0]).y), Vector3((b - r * q[0]).x, low, (b - r * q[0]).y), Vector3((b + r * q[0]).x, low, (b + r * q[0]).y)], q[3])
	for n in made.nodes():
		add_child(n)
