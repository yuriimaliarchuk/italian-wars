class_name ViewField
extends ViewPart
## Позначки на землі: межа розстановки й сектори вогню вибраних стрільців.

var _zone: MeshInstance3D
var _arcs: MeshInstance3D
var _arc_mesh := ImmediateMesh.new()
var _arc_t := 0.0
var _arc_key: Array = []        # що вже намальовано: загін стоїть — сектор не перебудовуємо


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
	var ready: Array = []
	var key: Array = []
	for f in list:
		if not f.active() or not f.fire or str(f.md()["fire"]) == "hold":
			continue
		var rng := 0.0
		for b in f.blocks:
			if (b.is_shooter() or b.pistol) and b.n > 0 and b.ammo > 0:
				rng = maxf(rng, sim.fire._range(b) * (0.68 if f.md()["fire"] == "salvo" else 1.0))
		if rng <= 0.0:
			continue
		ready.append([f, rng])
		key.append([f.id, (f.c as Vector2).snapped(Vector2(0.25, 0.25)), snappedf(f.face.angle(), 0.01), snappedf(rng, 0.5), snappedf(f.width(f.shape()), 0.5)])
	if key == _arc_key:
		return
	_arc_key = key
	_arc_mesh.clear_surfaces()
	if ready.is_empty():
		return
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for e2 in ready:
		var f = e2[0]
		var rng: float = e2[1]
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
		var col := Color(0.50, 0.20, 0.05, 0.55)
		var pale := Color(0.50, 0.20, 0.05, 0.0)
		for i in pts.size() - 1:
			var inn: float = -1.0 if (pts[i + 1] - pts[i]).orthogonal().dot(f.c - pts[i]) < 0.0 else 1.0
			# мазок: густий посередині, до країв розходиться
			_strip(_arc_mesh, pts[i], pts[i + 1], inn * 1.3, col, pale)
			_strip(_arc_mesh, pts[i], pts[i + 1], inn * -0.7, col, pale)
		if not round:
			for e in [[f.c - f.right() * w, pts[0]], [f.c + f.right() * w, pts[-1]]]:
				var from: Vector2 = (e[0] as Vector2).lerp(e[1], 0.45)
				_strip(_arc_mesh, from, e[1], 1.0, col, pale)
				_strip(_arc_mesh, from, e[1], -1.0, col, pale)
	_arc_mesh.surface_end()


## Стрічка наказу на траві: зелена — іти, руда — бити. Щойно наказали — видно добре, далі ледь-ледь.
var _way: MeshInstance3D
var _way_mesh := ImmediateMesh.new()

func show_ways(list: Array) -> void:
	if _way == null:
		_way = MeshInstance3D.new()
		_way.mesh = _way_mesh
		_way.material_override = _flat_mat()
		add_child(_way)
	_way_mesh.clear_surfaces()
	var open := false
	var a: float = 0.55 if hand.show_all() else 0.10 + 0.50 * hand.fresh
	for f in list:
		if not f.active() or f.engaged:
			continue
		var pts: Array = []
		var col := Color(0.10, 0.42, 0.08, a)
		if f.order == "move":
			pts = [f.c] + f.route + [f.dest]
			for w in f.path:
				pts.append(w[0])
		elif f.order == "attack" and f.target != null and f.target.active() and shown(f.target):
			pts = [f.c] + f.route + [f.target.c if f.tpart == null else f.tpart.c]
			col = Color(0.55, 0.20, 0.04, a)
		if pts.size() < 2 or (pts[0] as Vector2).distance_to(pts[-1]) < 8.0:
			continue
		if not open:
			_way_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			open = true
		for i in pts.size() - 1:
			var p: Vector2 = pts[i]
			var q: Vector2 = pts[i + 1]
			if i == 0:
				p += (q - p).limit_length(f.blocks[0].hd + 2.0)      # від першої шеренги, а не з середини строю
			for s: float in [-1.1, 1.1]:
				_strip(_way_mesh, p, q, s, col, Color(col, 0.0))
		var z: Vector2 = pts[-1]
		var d: Vector2 = (z - pts[-2]).normalized()
		for s: float in [-1.0, 1.0]:
			_strip(_way_mesh, z, z - d * 5.0 + d.orthogonal() * s * 4.0, 1.2 * s, col, Color(col, 0.0))
	if open:
		_way_mesh.surface_end()


func frame_ground(delta: float, list: Array) -> void:
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.1
		# вибраних стрільців видно завжди, доки не в рукопашній; пробіл показує всіх своїх
		show_arcs(list.filter(func(f): return not f.engaged).slice(0, 12))
		show_ways(sim.side_forms(view.player_side) if hand.show_all() else hand.selected)
