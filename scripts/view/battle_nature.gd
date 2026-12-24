extends "res://scripts/view/battle_world.gd"
## Природа для повної картинки: небо, сонце з тінями, земля, жива трава, дерева й далекі гори.

const Gfx := preload("res://scripts/view/gfx.gd")
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
const GROUND := preload("res://assets/battle/ground.png")
const GROUND_N := preload("res://assets/battle/ground_n.png")
const LEAVES := preload("res://assets/battle/leaves.png")
const MAC := 600

var sun: DirectionalLight3D
var macro: ImageTexture
var _grass: Array = []
const WEAR := 600
var wear := PackedByteArray()    # витоптане й кров (battle_scars.gd)
var wear_new := false
var wear_tex: ImageTexture
var _wind: Array = []            # матеріали, яким треба час


func _build_world() -> void:      # override
	Gfx.load_settings()
	if not Gfx.full:
		super()
		return
	_hi = Image.create(HM, HM, false, Image.FORMAT_RF)
	for j in HM:
		for i in HM:
			_hi.set_pixel(i, j, Color(ground(Vector2((i + 0.5) / HM, (j + 0.5) / HM) * EXT * 2.0 - Vector2(EXT, EXT)), 0, 0))
	hmap = ImageTexture.create_from_image(_hi)
	_paint_macro()
	_light()
	_land()
	_grass_ring(0.5, 24.0, 0.0, 0.30)
	_grass_ring(1.35, 80.0, 20.0, 0.36)
	_woods()


func _light() -> void:
	var env := Environment.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	var nz := FastNoiseLite.new()
	nz.seed = 11
	nz.frequency = 0.008
	nz.fractal_octaves = 5
	nt.noise = nz
	sm.set_shader_parameter("noise", nt)
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.15
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color("#a9b8c6")
	env.fog_sun_scatter = 0.08
	env.fog_density = 0.00045
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.98
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-36), deg_to_rad(-52), 0)
	sun.light_energy = 1.75
	sun.light_color = Color("#ffe7c2")
	sun.light_angular_distance = 0.0
	sun.shadow_enabled = true
	sun.shadow_blur = 0.8
	sun.shadow_normal_bias = 1.6
	sun.shadow_bias = 0.08
	# два шари тіней замість чотирьох: на око те саме, а малювати вдвічі менше
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.28
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)


## Карта кольорів поля: луки, витоптане, лани по краях, рів. a — скільки тут трави.
func _paint_macro() -> void:
	var im := Image.create(MAC, MAC, false, Image.FORMAT_RGBA8)
	var a := FastNoiseLite.new()
	a.seed = 7
	a.frequency = 0.010
	var b := FastNoiseLite.new()
	b.seed = 21
	b.frequency = 0.045
	for j in MAC:
		for i in MAC:
			var p := Vector2((i + 0.5) / MAC, (j + 0.5) / MAC) * EXT * 2.0 - Vector2(EXT, EXT)
			var v := a.get_noise_2d(p.x, p.y)
			var w := b.get_noise_2d(p.x, p.y)
			var c := Color("#4a5a26").lerp(Color("#7a7a3e"), clampf(0.42 + v * 1.3 + w * 0.35, 0.0, 1.0))
			var g := clampf(0.80 + v * 0.5 + w * 0.55, 0.0, 1.0)
			if maxf(absf(p.x), absf(p.y)) > 300.0:
				var cell := Vector2(floorf(p.x / 70.0 + v), floorf(p.y / 55.0))
				var hsh := fposmod(sin(cell.dot(Vector2(12.9, 78.2))) * 43758.5, 1.0)
				c = c.lerp([Color("#b39a4c"), Color("#56682f"), Color("#7d6238"), Color("#8f9148")][int(hsh * 4.0) % 4], 0.6)
				g = [0.75, 0.9, 0.12, 0.8][int(hsh * 4.0) % 4]
			if not sim.sea.is_empty():
				# мокрий пісок біля води, сухий на пляжі, у дюнах — жмути очерету
				var sx: float = p.x - float(sim.sea[1])
				c = Color("#75684c").lerp(Color("#a39168"), clampf(0.55 + v * 0.8 + sx * 0.012, 0.0, 1.0))
				var reed := clampf((sx - 45.0) / 50.0, 0.0, 1.0) * clampf(0.30 + w * 1.5 + v * 0.9, 0.0, 1.0)
				c = c.lerp(Color("#7f8250"), reed * 0.75)
				g = reed
			if not sim.ditch.is_empty():
				var dd: float = sim.seg_dist(p, sim.ditch[0], sim.ditch[1]) / float(sim.ditch[2])
				g *= clampf(dd - 1.7, 0.0, 1.0)
			if sim.in_forest(p):
				c = c.lerp(Color("#46502a"), 0.7)
			# схили світліші згори й темніші знизу: пагорб видно й здалеку
			var z: float = sim.height_exact(p)
			c = c.lerp(Color("#a59a56"), clampf(z / 16.0, 0.0, 0.55))
			if z < -0.3 and not sim.over_ditch(p, 8.0):
				# яр: осока на дні, глинисті боки
				c = c.lerp(Color("#3f4322"), clampf(-z / 3.0, 0.0, 0.75))
			var sl: float = z - sim.height_exact(p + Vector2(-3.0, -3.0))
			c = c.lightened(clampf(sl * 0.30, 0.0, 0.22)) if sl > 0.0 else c.darkened(clampf(-sl * 0.45, 0.0, 0.38))
			var steep := clampf((absf(sl) - 0.75) * 1.4, 0.0, 0.8)
			c = c.lerp(Color("#7a5f3c"), steep)
			g *= 1.0 - steep
			for vl in sim.spec.get("villages", []):
				# витоптаний майдан і вулиці
				var vd: float = p.distance_to(Vector2(vl["x"], vl["y"])) / float(vl["r"])
				var road := 0.0
				for rd in vl.get("roads", []):
					road = maxf(road, 1.0 - smoothstep(1.6, 3.6, absf((p - Vector2(vl["x"], vl["y"])).cross(Vector2.from_angle(deg_to_rad(float(rd))))) + absf(w) * 2.0))
				road *= clampf(5.0 - vd, 0.0, 1.0)
				var dirt := maxf((1.0 - smoothstep(0.45, 1.05, vd + w * 0.35)) * 0.8, road * 0.9)
				c = c.lerp(Color("#8a6f47"), dirt)
				g *= 1.0 - dirt
			im.set_pixel(i, j, Color(c, g))
	macro = ImageTexture.create_from_image(im)


func _wear() -> ImageTexture:
	if wear_tex == null:
		wear.resize(WEAR * WEAR * 2)
		wear_tex = ImageTexture.create_from_image(Image.create_from_data(WEAR, WEAR, false, Image.FORMAT_RG8, wear))
	return wear_tex


func _ground_mat(strip := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	m.set_shader_parameter("macro", macro)
	m.set_shader_parameter("detail", GROUND)
	m.set_shader_parameter("detail_n", GROUND_N)
	m.set_shader_parameter("strip", strip)
	m.set_shader_parameter("wear", _wear())
	return m


func _land() -> void:
	var t := _terrain()
	t.material_override = _ground_mat()
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t)
	if not sim.ditch.is_empty():
		var d := _ditch_strip()
		var dm := _ground_mat(true)
		d.material_override = dm
		d.sorting_offset = 0
		add_child(d)
	# далекі пагорби й гори за краєм поля
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := FastNoiseLite.new()
	hz.seed = 3
	hz.frequency = 0.0016
	hz.fractal_octaves = 5
	var na := 260
	var radii := [430.0, 470.0, 540.0, 640.0, 780.0, 960.0, 1200.0, 1500.0, 1900.0, 2400.0, 3000.0]
	for r in radii.size():
		for k in na + 1:
			var an := TAU * k / na
			var dir := Vector2(cos(an), sin(an))
			var sq: float = 1.0 / maxf(absf(dir.x), absf(dir.y))
			var p: Vector2 = dir * float(radii[r]) * lerpf(sq, 1.0, clampf(r / 4.0, 0.0, 1.0))
			var edge := ground(p.clamp(Vector2(-440, -440), Vector2(440, 440)))
			var far := clampf((float(radii[r]) - 470.0) / 1500.0, 0.0, 1.0)
			var h := edge * (1.0 - far) - (3.0 if r == 0 else 0.0) + far * (40.0 + 330.0 * maxf(0.0, hz.get_noise_2d(p.x, p.y) + 0.35)) + absf(hz.get_noise_2d(p.y * 3.0, p.x * 3.0)) * 34.0 * minf(1.0, far * 5.0)
			var c := Color("#6f7a3c").lerp(Color("#4c5b34"), clampf(0.5 + hz.get_noise_2d(p.x * 5.0, p.y * 5.0) * 1.6, 0.0, 1.0)).lerp(Color("#6d7478"), smoothstep(110.0, 230.0, h))
			if not sim.sea.is_empty():
				c = c.lerp(Color("#a89c70"), 0.6 * (1.0 - far))
				if p.x < float(sim.sea[1]):
					h = -30.0 * clampf((float(sim.sea[1]) - p.x) / 200.0, 0.0, 1.0)
			st.set_color(c)
			st.add_vertex(Vector3(p.x, h, p.y))
	for r in radii.size() - 1:
		for k in na:
			var o := r * (na + 1) + k
			for x in [o, o + na + 1, o + 1, o + 1, o + na + 1, o + na + 2]:
				st.add_index(x)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hills.gdshader")
	m.set_shader_parameter("detail", GROUND)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Кільце трави довкола точки, куди дивимось.
func _grass_ring(cell: float, radius: float, inner: float, tall: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 13:
		var a := TAU * i / 13.0 + rng.randf() * 0.6
		var o := Vector2(cos(a), sin(a)) * rng.randf_range(0.03, 0.42)
		var side := Vector2(cos(a * 3.1 + 1.0), sin(a * 3.1 + 1.0)) * rng.randf_range(0.013, 0.024)
		var lean := Vector2(cos(a), sin(a)) * rng.randf_range(0.10, 0.28)
		var h := rng.randf_range(0.55, 1.0)
		var pts := [[o - side, 0.0], [o + side, 0.0], [o - side * 0.7 + lean * 0.35, h * 0.55], [o + side * 0.7 + lean * 0.35, h * 0.55], [o + lean, h]]
		for t in [[0, 1, 2], [1, 3, 2], [2, 3, 4]]:
			for q in t:
				st.add_vertex(Vector3(pts[q][0].x, pts[q][1], pts[q][0].y))
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grass.gdshader")
	for k in {"hmap": hmap, "macro": macro, "cell": cell, "radius": radius, "inner": inner, "tall": tall}:
		m.set_shader_parameter(k, {"hmap": hmap, "macro": macro, "cell": cell, "radius": radius, "inner": inner, "tall": tall}[k])
	m.set_shader_parameter("wear", _wear())
	mesh.surface_set_material(0, m)
	var n := int(ceil(radius / cell))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var spots: Array = []
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var l := Vector2(i, j).length() * cell
			if l < radius + cell and l > inner * 0.68 - cell * 2.0:
				spots.append(Vector2(i, j))
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(spots[i].x, 0, spots[i].y)))
	mm.custom_aabb = AABB(Vector3(-460, -20, -460), Vector3(920, 80, 920))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_grass.append([node, m])
	_wind.append(m)


## Дерево: стовбур із гілками й крона з карток листя, нормалі дивляться від середини крони — світло лягає м'яко.
func _tree_mesh(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31 + kind
	var s = Sculpt.new()
	s.brush(0, Color("#54402c"), 0.0, 0.0, 1.0)
	var top := 4.6 if kind == 0 else 9.0
	s.lathe(Vector3(0, -0.4, 0), Vector3(rng.randf_range(-0.2, 0.2), top, 0.1), [[0, 0.42], [0.12, 0.27], [0.6, 0.19], [1, 0.06]], 9)
	var puffs: Array = []
	if kind == 0:
		for i in 9:
			var a := i * 2.4
			var tip := Vector3(cos(a) * rng.randf_range(1.2, 2.5), rng.randf_range(4.0, 6.9), sin(a) * rng.randf_range(1.2, 2.5))
			s.tube(Vector3(0, rng.randf_range(2.2, 3.8), 0), tip, 0.10, 0.03, 5)
			puffs.append([tip, rng.randf_range(1.3, 1.9)])
		puffs.append([Vector3(0, 7.3, 0), 1.9])
		puffs.append([Vector3(0, 5.4, 0), 2.1])
	else:
		for i in 9:
			puffs.append([Vector3(rng.randf_range(-0.2, 0.2), 1.6 + i * 1.02, rng.randf_range(-0.2, 0.2)), 1.05 - absf(i - 3.0) * 0.11])
	var me: ArrayMesh = s.commit()
	var bark := _mat("#ffffff")
	bark.vertex_color_use_as_albedo = true
	bark.vertex_color_is_srgb = true
	me.surface_set_material(0, bark)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := Vector3(0, 5.2, 0)
	for p in puffs:
		for i in (7 if kind == 0 else 6):
			var dir := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
			var c: Vector3 = p[0] + dir * float(p[1]) * rng.randf_range(0.25, 0.75)
			var b := Basis.looking_at(Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()).normalized(), Vector3(0.1, 1, 0).normalized())
			var sz: float = p[1] * rng.randf_range(0.75, 1.05)
			var qs := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			for t in [0, 1, 2, 0, 2, 3]:
				var q: Vector2 = qs[t]
				var v: Vector3 = c + b * Vector3(q.x, q.y, 0) * sz
				st.set_normal(((v - mid) * Vector3(1, 0.7, 1) + Vector3(0, 1.2, 0)).normalized())
				st.set_uv(Vector2((q.x * 0.5 + 0.5 + kind) * 0.5, 0.5 - q.y * 0.5))
				var ao := clampf(0.45 + (v - mid).length() * 0.16 + (v.y - 4.0) * 0.05, 0.35, 1.15)
				st.set_color(Color(ao, ao, ao))
				st.add_vertex(v)
	st.commit(me)
	var lm := ShaderMaterial.new()
	lm.shader = load("res://shaders/leaves.gdshader")
	lm.set_shader_parameter("tex", LEAVES)
	lm.set_shader_parameter("tone", Color("#87955f") if kind == 0 else Color("#58704c"))
	me.surface_set_material(1, lm)
	_wind.append(lm)
	return me


func _woods() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var kinds: Array = [[], []]
	for q in sim.trees:
		kinds[0].append(Transform3D(Basis(Vector3.UP, float(q["p"].x)).scaled(Vector3.ONE * float(q["s"])), to3(q["p"], -0.1)))
	for g in 34:
		var a := rng.randf() * TAU
		var c := Vector2(cos(a), sin(a)) * rng.randf_range(320, 425)
		var row := rng.randf() < 0.4
		var d := Vector2.RIGHT.rotated(rng.randf() * TAU)
		for i in rng.randi_range(4, 11):
			var p: Vector2 = c + (d * i * 7.0 if row else Vector2(rng.randfn(), rng.randfn()) * 13.0)
			if maxf(absf(p.x), absf(p.y)) > 440.0 or maxf(absf(p.x), absf(p.y)) < 304.0 or _shore(p):
				continue
			kinds[1 if row else 0].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.4)), to3(p, -0.1)))
	for k in 2:
		_scatter_mm(_tree_mesh(k), kinds[k])
	# кущі на полі: дрібні крони без стовбура
	var bush: Array = []
	for i in 46:
		var p := Vector2(rng.randf_range(-300, 300), rng.randf_range(-300, 300))
		if not sim.over_ditch(p, 6.0) and absf(p.x) > 60.0 and not _shore(p):
			bush.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.28, 0.17, 0.28) * rng.randf_range(0.8, 1.6)), to3(p, -0.55)))
	_scatter_mm(_tree_mesh(0), bush)
	_farms(rng)


func _farms(rng: RandomNumberGenerator) -> void:
	var wall := BoxMesh.new()
	wall.size = Vector3(9, 5, 7)
	wall.material = _mat("#cbb58c")
	var roof := PrismMesh.new()
	roof.size = Vector3(10, 2.8, 8)
	roof.material = _mat("#9c5636")
	var ws: Array = []
	var rs: Array = []
	for g in 9:
		var a := rng.randf() * TAU
		var c := Vector2(cos(a), sin(a)) * rng.randf_range(325, 390)
		for i in rng.randi_range(2, 4):
			var p := c + Vector2(rng.randf_range(-18, 18), rng.randf_range(-18, 18))
			if _shore(p):
				continue
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			ws.append(Transform3D(b, to3(p, 2.2)))
			rs.append(Transform3D(b, to3(p, 6.0)))
	_scatter_mm(wall, ws)
	_scatter_mm(roof, rs)


## Якщо кадрів замало, малюємо сцену трохи дрібнішою й розтягуємо: інтерфейс лишається чітким. Полегшало — вертаємо якість.
## Спершу жертвуємо тінями, а роздільність нижче SCALE_MIN не опускаємо: далі картинка сиплеться на квадрати.
const SCALE_MIN := 0.7

var _slow := 0.0
var _fast := 0.0
var _warm := 0.0
var _hold := 0.0            # підняли якість, а кадри знову впали: стільки секунд більше не пробуємо
var _raised := -99.0

func _adapt(delta: float) -> void:
	_warm += delta
	_hold = maxf(0.0, _hold - delta)
	if _warm < 4.0 or DisplayServer.get_name() == "headless":
		return
	# згорнуте чи неактивне вікно система сама пригальмовує — це не привід псувати картинку
	if not get_window().has_focus() or get_window().mode == Window.MODE_MINIMIZED or delta > 0.5:
		_slow = 0.0
		return
	var vp := get_viewport()
	var fps := Engine.get_frames_per_second()
	_slow = _slow + delta if fps < 42.0 else maxf(0.0, _slow - delta * 0.5)
	_fast = _fast + delta if fps > 54.0 else 0.0
	var soft: bool = sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL
	if _slow > 2.5:
		_slow = 0.0
		_fast = 0.0
		if _warm - _raised < 15.0:
			_hold = 60.0
		if not soft:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		elif vp.scaling_3d_scale > SCALE_MIN + 0.01:
			_set_scale(vp.scaling_3d_scale - 0.1)
	elif _fast > 6.0 and _hold <= 0.0 and (soft or vp.scaling_3d_scale < 0.99):
		_fast = 0.0
		_raised = _warm
		if vp.scaling_3d_scale < 0.99:
			_set_scale(vp.scaling_3d_scale + 0.1)
		else:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## Дрібнішу картинку збільшує FSR: краї лишаються чіткими, а не мильними.
func _set_scale(k: float) -> void:
	var vp := get_viewport()
	k = clampf(k, SCALE_MIN, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if k < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = k


func _frame_nature(cam: Camera3D, look: Vector2, dist: float, now: float) -> void:
	for m in _wind:
		m.set_shader_parameter("now", now)
	if _grass.is_empty():
		return
	# трава густа там, де око: ближче до камери, ніж до точки погляду
	var c := Vector2(cam.position.x, cam.position.z).lerp(look, 0.55 if dist < 60.0 else 0.8)
	for i in _grass.size():
		# здалеку травинка тонша за точку екрана: дрібне кільце зникає першим, велике — згодом, поволі присідаючи
		var g: Array = _grass[i]
		var far := 62.0 if i == 0 else 105.0
		g[0].visible = dist < far
		g[1].set_shader_parameter("tall", (0.30 if i == 0 else 0.36) * (1.0 - smoothstep(far * 0.75, far, dist)))
		g[1].set_shader_parameter("centre", c)
	sun.directional_shadow_max_distance = clampf(dist * 1.9 + 45.0, 70.0, 420.0)
