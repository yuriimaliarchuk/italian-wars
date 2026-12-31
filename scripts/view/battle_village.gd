class_name ViewVillage
extends ViewPart
## Село на полі бою: хати під черепицею чи соломою, церква, тини, копиці, криниця. Де стоять хати — вирішує симуляція (houses).

const Houses := preload("res://scripts/view/houses.gd")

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
	var made := Houses.new("italy" if south() else "north")
	var wood := _mat("#ffffff")
	wood.vertex_color_use_as_albedo = true
	wood.vertex_color_is_srgb = true
	var beams: Array = []
	for h in sim.houses:
		var low := INF
		for q in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			low = minf(low, ground(h["p"] + Vector2(q.x * h["l"], q.y * h["w"]).rotated(h["a"])))
		made.place(h, low)
		if h["kind"] == "church":
			made.church(h)
		else:
			made.house(h)
	# тини довкола дворів, копиці, криниця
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
				var at: Vector2 = h["p"] + nr * (h["w"] / 2.0 + 3.6) + u * rng.randf_range(-2, 2)
				made.stack(at, ground(at), rng.randf_range(1.2, 1.7))
		var w := _well_at(c)
		if w != Vector2.INF:
			made.well(w, ground(w))
	_many(BoxMesh.new(), wood, beams)
	for n in made.nodes():
		add_child(n)


## Битви Італії — у кого вкладка italy; решта — північ, під фахверком.
func south() -> bool:
	return str(sim.spec.get("tab", "italy")) in ["italy", "own"]


## Де в селі місце на криницю: поруч із серединою, але не на вулиці й не під стіною.
func _well_at(c: Vector2) -> Vector2:
	for i in 24:
		var p := c + Vector2.from_angle(i * 2.4) * (4.0 + i * 0.5)
		if sim.houses.all(func(h): return h["p"].distance_to(p) > h["l"] * 0.5 + 2.5) and not sim.houses.is_empty():
			return p
	return Vector2.INF
