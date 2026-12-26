class_name ViewVillage
extends ViewPart
## Село на полі бою: хати під черепицею чи соломою, церква, тини, копиці, криниця. Де стоять хати — вирішує симуляція (houses).

func _tex(cols: Array, w: int, h: int, pick: Callable) -> ImageTexture:
	var im := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			im.set_pixel(x, y, (cols[0] as Color).lerp(cols[1], pick.call(x, y)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _tmat(tex: Texture2D, k: Vector3) -> StandardMaterial3D:
	var m := _mat("#ffffff")
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = k
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	return m


func _many(mesh: Mesh, mat: Material, items: Array) -> void:
	if items.is_empty():
		return
	mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	add_child(n)


const Own := preload("res://scripts/view/own_model.gd")

## Речі, зліплені руками: "props" у битві — [назва з models/, x, y, поворот°, розмір]. Лише краса: кулі й люди їх не помічають.
func _props() -> void:
	for p in sim.spec.get("props", []):
		var me := Own.prop(str(p[0]))
		if me == null:
			continue
		var mat := _mat("#ffffff")
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		me.surface_set_material(0, mat)
		var n := MeshInstance3D.new()
		n.mesh = me
		n.position = to3(Vector2(p[1], p[2]))
		n.rotation.y = -deg_to_rad(float(p[3]) if p.size() > 3 else 0.0)
		n.scale = Vector3.ONE * (float(p[4]) if p.size() > 4 else 1.0)
		add_child(n)


func build_village() -> void:
	_props()
	if sim.houses.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var plaster := _tmat(_tex([Color("#d9c9a4"), Color("#b39e78")], 64, 64, func(_x, _y): return rng.randf() * 0.5 + (0.4 if rng.randf() < 0.06 else 0.0)), Vector3.ONE * 0.35)
	var tiles := _tmat(_tex([Color("#b06a44"), Color("#6d3b27")], 64, 64, func(x, y): return 0.75 if y % 8 < 2 else (0.55 if (x + (4 if (y / 8) % 2 == 0 else 0)) % 8 == 0 else rng.randf() * 0.35)), Vector3.ONE * 0.45)
	var straw := _tmat(_tex([Color("#b79a5a"), Color("#7b6234")], 64, 64, func(x, _y): return rng.randf() * 0.6 + (0.3 if x % 5 == 0 else 0.0)), Vector3.ONE * 0.6)
	var wood := _mat("#ffffff")
	wood.vertex_color_use_as_albedo = true
	wood.vertex_color_is_srgb = true
	var walls: Array = []
	var roofs: Array = []
	var thatch: Array = []
	var beams: Array = []
	var dark := Color("#4a3422")
	for h in sim.houses:
		var b := Basis(Vector3.UP, -float(h["a"]))
		var l: float = h["l"]
		var w: float = h["w"]
		var z: float = h["h"]
		var low := INF
		for q in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			low = minf(low, ground(h["p"] + Vector2(q.x * l, q.y * w).rotated(h["a"])))
		var o := Vector3(h["p"].x, low - 0.4, h["p"].y)
		var part := func(list: Array, at: Vector3, size: Vector3, col: Color, turn := Basis.IDENTITY) -> void:
			list.append([Transform3D(b * turn * Basis.from_scale(size), o + b * at), col])
		var tone := Color.WHITE.lerp(Color("#e8d6b4"), float(h["s"])).darkened(float(h["s"]) * 0.18)
		part.call(walls, Vector3(0, (z + 0.4) / 2.0, 0), Vector3(l, z + 0.4, w), tone)
		var rh: float = w * (0.75 if h["kind"] == "church" else 0.52)
		var tile: bool = h["kind"] == "church" or h["s"] < 0.6
		# дах: призма вздовж хати
		(roofs if tile else thatch).append([Transform3D(b * Basis(Vector3.UP, PI / 2.0) * Basis.from_scale(Vector3(w + 1.3, rh, l + 1.0)), o + Vector3(0, z + 0.4 + rh / 2.0 - 0.12, 0)), Color.WHITE.darkened(rng.randf() * 0.2)])
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				part.call(beams, Vector3(sx * (l / 2.0 - 0.08), (z + 0.4) / 2.0, sz * (w / 2.0 - 0.08)), Vector3(0.28, z + 0.4, 0.28), dark)
		for sz in [-1.0, 1.0]:
			part.call(beams, Vector3(0, z + 0.25, sz * (w / 2.0 + 0.01)), Vector3(l, 0.24, 0.12), dark)
			if h["kind"] != "church":
				part.call(beams, Vector3(0, z * 0.5 + 0.4, sz * (w / 2.0 + 0.01)), Vector3(l, 0.16, 0.08), dark)
			var n := int(l / 2.8)
			for i in n:
				var x := (i - (n - 1) / 2.0) * 2.7
				if i == n / 2 and sz > 0.0:
					part.call(beams, Vector3(x, 1.35, sz * (w / 2.0 + 0.03)), Vector3(1.05, 2.0, 0.10), Color("#3b2614"))
				else:
					part.call(beams, Vector3(x, z * 0.62 + 0.4, sz * (w / 2.0 + 0.02)), Vector3(0.75, 0.85 if h["kind"] != "church" else 2.4, 0.08), Color("#1d1a18"))
					part.call(beams, Vector3(x, z * 0.62 - 0.08, sz * (w / 2.0 + 0.05)), Vector3(0.95, 0.10, 0.16), dark)
		if h["kind"] == "church":
			var t := Vector3(-l / 2.0 - 1.6, 0, 0)
			part.call(walls, t + Vector3(0, 6.5, 0), Vector3(4.0, 13.0, 4.0), tone)
			for q in [0.0, PI / 2.0]:
				part.call(beams, t + Vector3(0, 11.2, 0), Vector3(4.12, 1.7, 1.0), Color("#1d1a18"), Basis(Vector3.UP, q))
			var sp := CylinderMesh.new()
			sp.top_radius = 0.0
			sp.bottom_radius = 3.1
			sp.height = 5.6
			sp.radial_segments = 4
			sp.rings = 0
			_many(sp, tiles, [[Transform3D(b * Basis(Vector3.UP, PI / 4.0), o + b * (t + Vector3(0, 15.8, 0))), Color("#c9b8a8")]])
		else:
			part.call(walls, Vector3(l * 0.28, z + rh + 0.3, w * 0.12), Vector3(0.8, 1.8, 0.8), Color("#a58d74"))
	# тини довкола дворів, копиці, криниця
	var hay: Array = []
	for v in sim.spec.get("villages", []):
		var c := Vector2(v["x"], v["y"])
		for h in sim.houses:
			if h["p"].distance_to(c) > float(v["r"]) + 6.0 or h["kind"] == "church":
				continue
			var u := Vector2.from_angle(h["a"])
			var nr := u.orthogonal() * (1.0 if u.orthogonal().dot(h["p"] - c) > 0.0 else -1.0)
			var a: Vector2 = h["p"] + nr * (h["w"] / 2.0) - u * (h["l"] / 2.0)
			var pts := [a, a + nr * 6.5, a + nr * 6.5 + u * h["l"], a + u * h["l"]]
			for k in 3:
				var s0: Vector2 = pts[k]
				var s1: Vector2 = pts[k + 1]
				var len := s0.distance_to(s1)
				for i in int(len / 1.2):
					if rng.randf() < 0.12:
						continue
					var p := s0.lerp(s1, (i + 0.5) * 1.2 / len)
					var tb := Basis(Vector3.UP, -(s1 - s0).angle())
					beams.append([Transform3D(tb * Basis.from_scale(Vector3(1.2, 0.09, 0.06)), to3(p, 0.85)), Color("#6b5337")])
					beams.append([Transform3D(tb * Basis.from_scale(Vector3(1.2, 0.09, 0.06)), to3(p, 0.45)), Color("#6b5337")])
					beams.append([Transform3D(tb * Basis.from_scale(Vector3(0.12, 1.15, 0.12)), to3(p, 0.5)), Color("#54402a")])
			if rng.randf() < 0.6:
				hay.append([Transform3D(Basis.from_scale(Vector3(1.5, 1.7, 1.5) * rng.randf_range(0.8, 1.15)), to3(h["p"] + nr * (h["w"] / 2.0 + 3.6) + u * rng.randf_range(-2, 2), 0.6)), Color.WHITE])
	_many(BoxMesh.new(), plaster, walls)
	_many(BoxMesh.new(), wood, beams)
	_many(PrismMesh.new(), tiles, roofs)
	_many(PrismMesh.new(), straw, thatch)
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	dome.radial_segments = 10
	dome.rings = 6
	_many(dome, straw, hay)
