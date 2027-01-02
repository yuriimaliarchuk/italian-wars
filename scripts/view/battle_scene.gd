class_name ViewScene
extends ViewPart
## Довкілля бою на картинці: туман і дощ, укриття, мета битви, коло полководця, хто захований від очей.

const Gfx := preload("res://scripts/view/gfx.gd")
var _works: Node3D
var _rain: MultiMeshInstance3D
var _rain_mat: ShaderMaterial
var _gloom := -1.0                # наскільки затягло небо; −1 — ще не рахували
var _gloom0 := 0.0
var _wet := -1.0
var env: Environment
var day := {}
var _goal: MeshInstance3D
var _goal_mesh := ImmediateMesh.new()
var _goal_key: Array = []        # що вже намальовано
var _goal_t := 0.0


func build_scene() -> void:
	village.build_village()
	fort.build_fort()
	take_light()
	if Gfx.full and not Gfx.ink:
		_birds()
		_vignette()
	_goal = MeshInstance3D.new()
	_goal.mesh = _goal_mesh
	_goal.material_override = _flat_mat()
	add_child(_goal)
	draw_works()
	remake_sea()
	frame_weather()


## Запам'ятати, яким світло було на початку: погода й ніч міняють його щокадру.
func take_light() -> void:
	day = {}
	for n in relief.get_children() + nature.get_children():
		if n is WorldEnvironment:
			env = n.environment
		if n is DirectionalLight3D and not day.has("sun"):
			day["sun"] = n
			day["power"] = n.light_energy
	day["fog"] = env.fog_density
	day["col"] = env.fog_light_color
	day["sky"] = env.fog_sky_affect
	day["amb"] = env.ambient_light_energy
	day["sat"] = env.adjustment_saturation if env.adjustment_enabled else 1.0


func remake_sea() -> void:
	if _sea != null:
		_sea.free()
		_sea = null
	if not sim.sea.is_empty():
		_build_sea()
	for n in _rivers: n.queue_free()
	_rivers = []
	for r in sim.spec.get("rivers", []): _build_river(r)


var _sea: MeshInstance3D
var _sea_mat: ShaderMaterial


var _rivers: Array = []

## Річка: стрічка вздовж русла, трохи нижча за берег. UV.x — уздовж течії в метрах, UV.y — упоперек 0…1, фарба — чи тут брід.
func _build_river(r: Dictionary) -> void:
	var c := Curve2D.new()
	var pts: Array = r["pts"].map(func(q): return Vector2(q[0], q[1]))
	for i in pts.size():
		var t: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) * 0.16
		c.add_point(pts[i], -t, t)
	var w := float(r["w"])
	var long := c.get_baked_length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(long / 5.0)
	const ACROSS := 8
	for i in n + 1:
		var at := long * i / n
		var p := c.sample_baked(at)
		var side := (c.sample_baked(minf(long, at + 1.0)) - c.sample_baked(maxf(0.0, at - 1.0))).normalized().orthogonal()
		var bank: float = minf(sim.height_exact(p + side * w * 1.8), sim.height_exact(p - side * w * 1.8))
		for k in ACROSS + 1:
			var q := p + side * w * 1.25 * (k / float(ACROSS) * 2.0 - 1.0)
			var ford := 0.0
			for f in r.get("fords", []): ford = maxf(ford, 1.0 - smoothstep(float(f[2]) * 0.6, float(f[2]) * 1.1, q.distance_to(Vector2(f[0], f[1]))))
			st.set_color(Color(ford, 0, 0))
			st.set_uv(Vector2(at, k / float(ACROSS)))
			st.add_vertex(Vector3(q.x, bank - 0.5, q.y))
	for i in n:
		for k in ACROSS:
			var a := i * (ACROSS + 1) + k
			for z in [a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1]: st.add_index(z)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _shader_mat("river")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	_rivers.append(m)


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


## Дві зграї вороння: поле бою без них не буває.
func _birds() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in [[0.0, -0.35], [0.0, 0.30], [0.62, 0.02], [0.0, -0.35], [-0.62, 0.02], [0.0, 0.30], [0.62, 0.02], [0.0, 0.30], [1.15, -0.22], [-0.62, 0.02], [-1.15, -0.22], [0.0, 0.30]]:
		st.add_vertex(Vector3(q[0], 0.0, q[1]))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/bird.gdshader")
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 26
	for i in 26:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(float(i % 2), randf_range(14.0, 46.0), randf_range(34.0, 62.0), randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.custom_aabb = AABB(Vector3(-300, 0, -300), Vector3(600, 120, 600))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _vignette() -> void:
	var lay := CanvasLayer.new()
	lay.layer = 0
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vignette.gdshader")
	r.material = m
	lay.add_child(r)
	add_child(lay)


func frame_weather() -> void:
	_frame_sea()
	var fg: float = sim.fog
	var rn: float = sim.rain
	var gray := Color("#8c959b").lerp(Color("#7a838b"), rn)
	# здалеку туман рідший, інакше полководець не бачив би й своїх
	var far := clampf(lens.dist / 60.0, 1.0, 4.5)
	env.fog_density = lerpf(day["fog"], 0.0055 / far, pow(fg, 1.6)) + rn * 0.0022 / far
	if Gfx.ink and Gfx.full:
		env.fog_density *= 0.45        # гравер не розмиває далечінь
	# згори, звідки ведуть бій, серпанок ховав цілі війська (Мариньяно, Павія): що вище камера, то він прозоріший
	if not day.has("haze"):
		day["haze"] = env.volumetric_fog_density
		day["low_fog"] = env.fog_height_density
	var high := smoothstep(45.0, 150.0, lens.cam.position.y - ground(lens.target)) if lens.cam != null else 0.0
	env.volumetric_fog_density = float(day["haze"]) * lerpf(1.0, 0.18, high)
	env.fog_height_density = float(day["low_fog"]) * lerpf(1.0, 0.3, high)
	env.fog_density *= lerpf(1.0, 0.6, high * (1.0 - fg))
	env.fog_light_color = (day["col"] as Color).lerp(gray, clampf(fg * 1.4 + rn, 0.0, 1.0))
	env.fog_sky_affect = lerpf(day["sky"], 1.0, clampf(fg * 1.2 + rn * 0.9, 0.0, 1.0))
	env.ambient_light_energy = day["amb"] * (1.0 - 0.25 * rn)
	if env.adjustment_enabled:
		env.adjustment_saturation = day["sat"] * (1.0 - 0.3 * rn - 0.2 * fg)
	# хмари збираються ще до дощу; земля мокне й сохне поволі, разом із багном
	_gloom = move_toward(_gloom, maxf(rn, 0.55 if sim.weather_turn() == "gather" else 0.0), get_process_delta_time() * 0.05) if _gloom >= 0.0 else rn
	(day["sun"] as DirectionalLight3D).light_energy = day["power"] * (1.0 - 0.72 * maxf(maxf(rn, fg * 0.85), _gloom * 0.55))
	if env.sky != null and env.sky.sky_material is ShaderMaterial and absf(_gloom - _gloom0) > 0.004:
		_gloom0 = _gloom
		if not day.has("over"):
			day["over"] = env.sky.sky_material.get_shader_parameter("over")
		env.sky.sky_material.set_shader_parameter("over", lerpf(float(day["over"]) if day["over"] != null else 0.0, 1.0, _gloom))
	var wet := clampf(maxf(rn * 0.8, sim.mud * 1.2), 0.0, 1.0)
	if absf(wet - _wet) > 0.01:
		_wet = wet
		RenderingServer.global_shader_parameter_set("war_wet", wet)
	if rn > 0.02 and _rain == null:
		var q := QuadMesh.new()
		_rain_mat = _shader_mat("rain")
		q.material = _rain_mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = 12000
		_rain = MultiMeshInstance3D.new()
		_rain.multimesh = mm
		_rain.custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 400, 1200))
		_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_rain)
	if _rain != null:
		_rain.visible = rn > 0.02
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
	for q in [[box, stones], [pole, posts], [tub, tubs], [dirt, fill], [_hedge_mesh(), bush]]:
		if q[1].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = q[0]
		if q[0] is PrimitiveMesh:
			q[0].material.vertex_color_use_as_albedo = true
		mm.instance_count = q[1].size()
		for i in q[1].size():
			mm.set_instance_transform(i, q[1][i])
			mm.set_instance_color(i, Color.WHITE.darkened(rng.randf() * 0.28))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		_works.add_child(n)


## Клапоть живоплоту: темна середина й листя картками довкола, як у дерев. Гладкі кулі зблизька скидались на пластик.
func _hedge_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var core := SphereMesh.new()
	core.radius = 0.5
	core.height = 0.95
	core.radial_segments = 7
	core.rings = 4
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, core.get_mesh_arrays())
	me.surface_set_material(0, _mat("#232b18"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a := i * 2.4
		var up := 1.0 - 1.5 * (i + 0.5) / 16.0
		var out := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
		var b := Basis.looking_at((out + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.45).normalized(), Vector3(0.1, 1, 0.1).normalized())
		var sz := rng.randf_range(0.34, 0.48)
		var lit := clampf(0.75 + up * 0.35, 0.4, 1.1)
		for t in [0, 1, 2, 0, 2, 3]:
			var q: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][t]
			st.set_normal((out + Vector3.UP * 0.4).normalized())
			st.set_uv(Vector2((q.x * 0.5 + 0.5 + i % 2) * 0.5, 0.5 - q.y * 0.5))
			st.set_color(Color(lit, lit, lit))
			st.add_vertex(out * Vector3(0.52, 0.50, 0.52) + b * Vector3(q.x, q.y, 0) * sz)
	st.commit(me)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/leaves.gdshader")
	m.set_shader_parameter("tex", load("res://assets/battle/leaves.png"))
	m.set_shader_parameter("tone", Color("#46552f"))
	me.surface_set_material(1, m)
	return me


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
	var pale := Color(col, 0.0)
	var n := 72
	for i in int(n * part):
		for s: float in [-1.0, 1.0]:
			_strip(im, c + Vector2.from_angle(i * TAU / n - PI / 2.0) * r, c + Vector2.from_angle((i + 1) * TAU / n - PI / 2.0) * r, w * s * 0.8, col, pale)


## На час вступного слова позначок на землі не видно.
func show_goal(on: bool) -> void:
	_goal.visible = on


## Коло мети (колір — чия зараз, дуга — скільки вже захопили) й коло, де чути полководця.
func frame_goal(delta: float) -> void:
	_goal_t -= delta
	if _goal_t > 0.0:
		return
	_goal_t = 0.15
	var gens: Array = []
	for f in hand.selected:
		if f.is_gen and f.active():
			gens.append(f)
	# коло лежить на рельєфі, тож будувати його дорого (4–7 мс): лише коли щось змінилось
	var key: Array = [sim.get_instance_id(), player_side] + gens.map(func(f): return (f.c as Vector2).snapped(Vector2(0.5, 0.5)))
	for g in sim.goals:
		key += [g["x"], g["y"], g["r"], int(g["now"]), int(g["by"]), int(float(g["p"]) * 72.0)]
	if key == _goal_key:
		return
	_goal_key = key
	_goal_mesh.clear_surfaces()
	if sim.goal.is_empty() and gens.is_empty():
		return
	_goal_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in sim.goals:
		var c := Vector2(g["x"], g["y"])
		var tint := func(s: int) -> Color: return Color(0.46, 0.45, 0.38, 0.5) if s < 0 else (Color(0.17, 0.42, 0.13, 0.6) if s == player_side else Color(0.50, 0.13, 0.08, 0.6))
		_ring(_goal_mesh, c, float(g["r"]), 0.7, tint.call(int(g["now"])))
		if float(g["p"]) > 0.01 and int(g["by"]) >= 0:
			_ring(_goal_mesh, c, float(g["r"]) - 1.4, 1.3, tint.call(int(g["by"])), float(g["p"]))
	for f in gens:
		_ring(_goal_mesh, f.c, float(sim.B["GENERAL_R"]), 0.5, Color(1.0, 0.86, 0.4, 0.55))
	_goal_mesh.surface_end()
