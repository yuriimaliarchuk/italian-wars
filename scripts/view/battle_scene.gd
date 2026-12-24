extends "res://scripts/view/battle_village.gd"
## Довкілля бою на картинці: туман і дощ, укриття, мета битви, коло полководця, хто захований від очей.

var _works: Node3D
var _rain: MultiMeshInstance3D
var _rain_mat: ShaderMaterial
var _envr: Environment
var _env0 := {}
var _goal: MeshInstance3D
var _goal_mesh := ImmediateMesh.new()
var _goal_t := 0.0


## Чи бачить гравець цей загін.
func shown(f) -> bool:
	return f.side == player_side or f.routed or not f.active() or sim.known(f) or sim.done or bool(get("replaying"))


func build_scene() -> void:
	build_village()
	for n in get_children():
		if n is WorldEnvironment:
			_envr = n.environment
		if n is DirectionalLight3D and not _env0.has("sun"):
			_env0["sun"] = n
			_env0["power"] = n.light_energy
	_env0["fog"] = _envr.fog_density
	_env0["col"] = _envr.fog_light_color
	_env0["sky"] = _envr.fog_sky_affect
	_env0["amb"] = _envr.ambient_light_energy
	_env0["sat"] = _envr.adjustment_saturation if _envr.adjustment_enabled else 1.0
	_goal = MeshInstance3D.new()
	_goal.mesh = _goal_mesh
	_goal.material_override = _flat_mat()
	add_child(_goal)
	draw_works()
	if not sim.sea.is_empty():
		_build_sea()
	_frame_weather()


var _sea: MeshInstance3D
var _sea_mat: ShaderMaterial

## Вода лежить на висоті берега там, де зараз край припливу.
func _build_sea() -> void:
	_sea = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(3200, 6000)
	q.subdivide_width = 40
	q.subdivide_depth = 40
	_sea_mat = _shader_mat("sea")
	q.material = _sea_mat
	_sea.mesh = q
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.extra_cull_margin = 500.0
	add_child(_sea)


func _frame_sea() -> void:
	if _sea == null:
		return
	var x: float = sim.route.sea_x()
	_sea.position = Vector3(x - 1590.0, sim.height_exact(Vector2(x, 0.0)) + 0.05, 0.0)
	_sea_mat.set_shader_parameter("edge", x)
	_sea_mat.set_shader_parameter("tm", Time.get_ticks_msec() * 0.001)


func _frame_weather() -> void:
	_frame_sea()
	var fg: float = sim.fog
	var rn: float = sim.rain
	var gray := Color("#b9bfc4").lerp(Color("#8f979f"), rn)
	# здалеку туман рідший, інакше полководець не бачив би й своїх
	var far := clampf(dist / 60.0, 1.0, 4.5)
	_envr.fog_density = lerpf(_env0["fog"], 0.0105 / far, pow(fg, 1.6)) + rn * 0.0022 / far
	if Gfx.ink and Gfx.full:
		_envr.fog_density *= 0.45        # гравер не розмиває далечінь
	_envr.fog_light_color = (_env0["col"] as Color).lerp(gray, clampf(fg * 1.4 + rn, 0.0, 1.0))
	_envr.fog_sky_affect = lerpf(_env0["sky"], 1.0, clampf(fg * 1.2 + rn * 0.9, 0.0, 1.0))
	_envr.ambient_light_energy = _env0["amb"] * (1.0 - 0.25 * rn)
	if _envr.adjustment_enabled:
		_envr.adjustment_saturation = _env0["sat"] * (1.0 - 0.3 * rn - 0.2 * fg)
	(_env0["sun"] as DirectionalLight3D).light_energy = _env0["power"] * (1.0 - 0.72 * maxf(rn, fg * 0.85))
	if rn > 0.02 and _rain == null:
		var q := QuadMesh.new()
		_rain_mat = _shader_mat("rain")
		q.material = _rain_mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = 3600
		_rain = MultiMeshInstance3D.new()
		_rain.multimesh = mm
		_rain.custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 400, 1200))
		_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_rain)
	if _rain != null:
		_rain.visible = rn > 0.02
		_rain_mat.set_shader_parameter("now", fmod(clock, 1000.0))
		_rain_mat.set_shader_parameter("power", rn)


## Мури, живоплоти, кілки й тури.
func draw_works() -> void:
	if _works != null:
		_works.queue_free()
	_works = Node3D.new()
	add_child(_works)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var stones: Array = []
	var posts: Array = []
	var tubs: Array = []
	var fill: Array = []
	var bush: Array = []
	for w in sim.works:
		if int(w["side"]) == 1 - player_side and sim.phase.deploying:
			continue
		var a: Vector2 = w["a"]
		var b: Vector2 = w["b"]
		var u := (b - a).normalized()
		var L := a.distance_to(b)
		var turn := Basis(Vector3.UP, -u.angle())
		var nrm := u.orthogonal()
		match w["kind"]:
			"wall":
				var x := 0.0
				while x < L:
					var l := rng.randf_range(0.7, 1.3)
					for r in 3:
						var p := a + u * minf(x + l * 0.5 + (0.35 if r == 1 else 0.0), L) + nrm * rng.randf_range(-0.05, 0.05)
						stones.append(Transform3D(turn.scaled(Vector3.ONE) * Basis.from_scale(Vector3(l, 0.42, 0.55 - r * 0.05)), to3(p, 0.18 + r * 0.40)))
					x += l
			"hedge":
				for i in int(L / 0.8):
					bush.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.75, 1.15)), to3(a + u * (i * 0.8) + nrm * rng.randf_range(-0.2, 0.2), 0.55)))
			"stakes":
				# вістрям до ворога, навскоси
				var out := nrm if nrm.dot(Vector2(0, -1.0 if int(w["side"]) == 0 else 1.0)) > 0.0 else -nrm
				for i in int(L / 0.75):
					for r in 2:
						var p := a + u * (i * 0.75 + r * 0.37) - out * r * 1.1
						var d := Vector3(out.x, 0.85 + rng.randf_range(-0.12, 0.12), out.y).normalized()
						var side := d.cross(Vector3.UP).normalized()
						posts.append(Transform3D(Basis(side, d, side.cross(d)), to3(p, 0.55)))
			"gabions":
				for i in int(L / 1.25) + 1:
					# проміжки для гармат
					if w.has("of") and sim.by_id[w["of"]].is_guns() and fposmod(i * 1.25 - L / 2.0 + 16.0, 8.0) > 3.2 and fposmod(i * 1.25 - L / 2.0 + 16.0, 8.0) < 4.8:
						continue
					var s := rng.randf_range(0.92, 1.08)
					tubs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), to3(a + u * minf(i * 1.25, L), 0.62)))
					fill.append(Transform3D(Basis.from_scale(Vector3(s, s, s)), to3(a + u * minf(i * 1.25, L), 1.28)))
	var box := BoxMesh.new()
	box.material = _mat("#8f8878")
	var pole := CylinderMesh.new()
	pole.top_radius = 0.012
	pole.bottom_radius = 0.075
	pole.height = 2.0
	pole.radial_segments = 6
	pole.rings = 0
	pole.material = _mat("#7a5b38")
	var tub := CylinderMesh.new()
	tub.top_radius = 0.60
	tub.bottom_radius = 0.54
	tub.height = 1.3
	tub.radial_segments = 12
	tub.rings = 0
	tub.material = _wicker()
	var dirt := SphereMesh.new()
	dirt.radius = 0.55
	dirt.height = 0.36
	dirt.radial_segments = 10
	dirt.rings = 4
	dirt.material = _mat("#5d452b")
	var leaf := SphereMesh.new()
	leaf.radius = 0.75
	leaf.height = 1.35
	leaf.radial_segments = 8
	leaf.rings = 5
	leaf.material = _mat("#3f5228")
	for q in [[box, stones], [pole, posts], [tub, tubs], [dirt, fill], [leaf, bush]]:
		if q[1].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = q[0]
		q[0].material.vertex_color_use_as_albedo = true
		mm.instance_count = q[1].size()
		for i in q[1].size():
			mm.set_instance_transform(i, q[1][i])
			mm.set_instance_color(i, Color.WHITE.darkened(rng.randf() * 0.28))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		_works.add_child(n)


## Плетені боки тури.
func _wicker() -> StandardMaterial3D:
	var im := Image.create(32, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			var on := (x / 4 + y / 2) % 2 == 0
			im.set_pixel(x, y, Color("#a5835a") if on else Color("#6d5233"))
	im.generate_mipmaps()
	var m := _mat("#ffffff")
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.uv1_scale = Vector3(4, 2, 1)
	return m


func _ring(im: ImmediateMesh, c: Vector2, r: float, w: float, col: Color, part := 1.0) -> void:
	var n := 72
	for i in int(n * part):
		_strip(im, c + Vector2.from_angle(i * TAU / n - PI / 2.0) * r, c + Vector2.from_angle((i + 1) * TAU / n - PI / 2.0) * r, w, col, col)


## Коло мети (колір — чия зараз, дуга — скільки вже захопили) й коло, де чути полководця.
func _frame_goal(delta: float) -> void:
	_goal_t -= delta
	if _goal_t > 0.0:
		return
	_goal_t = 0.15
	_goal_mesh.clear_surfaces()
	var gens: Array = []
	for f in selected_list():
		if f.is_gen and f.active():
			gens.append(f)
	if sim.goal.is_empty() and gens.is_empty():
		return
	_goal_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if not sim.goal.is_empty():
		var g: Dictionary = sim.goal
		var c := Vector2(g["x"], g["y"])
		var tint := func(s: int) -> Color: return Color(0.9, 0.88, 0.8, 0.75) if s < 0 else (Color(0.45, 0.85, 0.4, 0.8) if s == player_side else Color(0.95, 0.35, 0.25, 0.8))
		_ring(_goal_mesh, c, float(g["r"]), 0.7, tint.call(int(g["now"])))
		if float(g["p"]) > 0.01 and int(g["by"]) >= 0:
			_ring(_goal_mesh, c, float(g["r"]) - 1.4, 1.3, tint.call(int(g["by"])), float(g["p"]))
	for f in gens:
		_ring(_goal_mesh, f.c, float(sim.B["GENERAL_R"]), 0.5, Color(1.0, 0.86, 0.4, 0.55))
	_goal_mesh.surface_end()


func selected_list() -> Array:
	return []
