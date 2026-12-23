extends "res://scripts/view/battle_camera.gd"
## Позначки на землі: межа розстановки й сектори вогню вибраних стрільців.

var _zone: MeshInstance3D
var _arcs: MeshInstance3D
var _arc_mesh := ImmediateMesh.new()
var _arc_t := 0.0


func _flat_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = -1
	return m


## Смуга на землі вздовж відрізка.
func _strip(im: ImmediateMesh, a: Vector2, b: Vector2, w: float, col: Color, col2: Color) -> void:
	var nrm := (b - a).normalized().orthogonal() * w
	var n := maxi(1, int(a.distance_to(b) / 5.0))
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, float(i + 1) / n)
		for v in [[p, col], [q, col], [q + nrm, col2], [p, col], [q + nrm, col2], [p + nrm, col2]]:
			im.surface_set_color(v[1])
			im.surface_add_vertex(to3(v[0], 0.16))


func show_zone(z: Rect2) -> void:
	hide_zone()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [z.position, Vector2(z.end.x, z.position.y), z.end, Vector2(z.position.x, z.end.y)]
	for i in 4:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % 4]
		_strip(im, a, b, 0.7, Color(1.0, 0.9, 0.5, 0.95), Color(1.0, 0.9, 0.5, 0.95))
		_strip(im, a, b, 9.0, Color(1.0, 0.85, 0.4, 0.34), Color(1.0, 0.85, 0.4, 0.0))
	im.surface_end()
	_zone = MeshInstance3D.new()
	_zone.mesh = im
	_zone.material_override = _flat_mat()
	add_child(_zone)


func hide_zone() -> void:
	if _zone != null:
		_zone.queue_free()
		_zone = null


## Сектор вогню: куди й на скільки дістає вибрана формація. Рейтари розвертаються самі, тож у них — коло.
func show_arcs(list: Array) -> void:
	if _arcs == null:
		_arcs = MeshInstance3D.new()
		_arcs.mesh = _arc_mesh
		_arcs.material_override = _flat_mat()
		add_child(_arcs)
	_arc_mesh.clear_surfaces()
	var any := false
	for f in list:
		if not f.active() or not f.fire or str(f.md()["fire"]) == "hold":
			continue
		var rng := 0.0
		for b in f.blocks:
			if (b.is_shooter() or b.pistol) and b.n > 0 and b.ammo > 0:
				rng = maxf(rng, sim._range(b) * (0.68 if f.md()["fire"] == "salvo" else 1.0))
		if rng <= 0.0:
			continue
		if not any:
			_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			any = true
		var round: bool = f.is_cav() or f.is_guns()
		var half := PI if round else 0.873
		var w: float = 0.0 if round else f.width(f.shape()) / 2.0
		var out: float = rng + f.blocks[0].hd
		var a0: float = f.face.angle()
		var pts: Array = []
		if round:
			for i in 65:
				pts.append(f.c + Vector2.from_angle(a0 + i / 64.0 * TAU) * out)
		else:
			# фронт має ширину: боки сектора йдуть від країв строю
			for i in 13:
				pts.append(f.c - f.right() * w + Vector2.from_angle(a0 - half + i / 12.0 * half) * out)
			for i in 13:
				pts.append(f.c + f.right() * w + Vector2.from_angle(a0 + i / 12.0 * half) * out)
		var col := Color(1.0, 0.82, 0.45, 0.6)
		var pale := Color(1.0, 0.82, 0.45, 0.0)
		for i in pts.size() - 1:
			var inn: float = -1.0 if (pts[i + 1] - pts[i]).orthogonal().dot(f.c - pts[i]) < 0.0 else 1.0
			_strip(_arc_mesh, pts[i], pts[i + 1], inn * 0.5, col, col)
			_strip(_arc_mesh, pts[i], pts[i + 1], inn * 8.0, Color(col, 0.2), pale)
		if not round:
			for e in [[f.c - f.right() * w, pts[0]], [f.c + f.right() * w, pts[-1]]]:
				_strip(_arc_mesh, e[0], e[1], 0.35, Color(col, 0.0), Color(col, 0.45))
	if any:
		_arc_mesh.surface_end()


func _frame_ground(delta: float, list: Array) -> void:
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.1
		# дальність потрібна, коли розставляєш або сам питаєш (пробіл): у бою вона лише заважає дивитись
		show_arcs([] if not sim.deploying and not call("show_all") else list.filter(func(f): return not f.engaged).slice(0, 12))
