extends Node3D
## Сцена бою: світло, рельєф, рів, гаї, кипариси й хутори на обрії.
## Ланцюжок показу: battle_world → battle_units → battle_camera → battle_view (його й створюють).

const TREES := preload("res://assets/battle/trees.png")
const TUFT := preload("res://assets/battle/tuft.png")
const EXT := 450.0          # рельєф малюємо ширше, ніж поле бою
const HN := 286            # вершин рельєфу вздовж сторони
const HM := 480            # точніша карта висот для бійців

var sim
var hmap: ImageTexture
var _hi: Image


func to3(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, ground(p) + up, p.y)


## Пляж і вода: тут нічого не росте.
func _shore(p: Vector2) -> bool:
	return not sim.sea.is_empty() and p.x < float(sim.sea[1]) + 55.0


func ground(p: Vector2) -> float:
	return sim.height_exact(p) + _roll(p)


## Пологі хвилі за межами поля, щоб обрій не був пласким.
func _roll(p: Vector2) -> float:
	var out := maxf(0.0, maxf(absf(p.x), absf(p.y)) - 290.0) / 160.0
	if not sim.sea.is_empty() and p.x < float(sim.sea[1]) + 60.0:
		out *= clampf((p.x - float(sim.sea[1])) / 60.0, 0.0, 1.0)
	return out * out * (9.0 + 6.0 * sin(p.x * 0.017) + 5.0 * cos(p.y * 0.021 + p.x * 0.006))


func _build_world() -> void:
	_hi = Image.create(HM, HM, false, Image.FORMAT_RH)
	for j in HM:
		for i in HM:
			var p := Vector2((i + 0.5) / HM, (j + 0.5) / HM) * EXT * 2.0 - Vector2(EXT, EXT)
			_hi.set_pixel(i, j, Color(ground(p), 0, 0))
	hmap = ImageTexture.create_from_image(_hi)
	var env := Environment.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#6d94bd")
	sm.sky_horizon_color = Color("#ecdcb4")
	sm.ground_horizon_color = Color("#e2cf9f")
	sm.ground_bottom_color = Color("#a8925a")
	sm.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cfd2d6")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color("#e6d6b0")
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(-50), 0)
	sun.light_energy = 1.15
	sun.light_color = Color("#ffe9c4")
	add_child(sun)
	add_child(_terrain())
	if not sim.ditch.is_empty():
		add_child(_ditch_strip())
	_scatter()


func _terrain() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := HN - 1
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.007
	var fine := FastNoiseLite.new()
	fine.seed = 9
	fine.frequency = 0.05
	for j in HN:
		for i in HN:
			var p := Vector2((i + 0.5) / HN, (j + 0.5) / HN) * EXT * 2.0 - Vector2(EXT, EXT)
			var v := noise.get_noise_2d(p.x, p.y)
			var col := Color("#a59a58").lerp(Color("#74803f"), clampf(0.5 + v * 1.6, 0.0, 1.0))
			col = col.lerp(Color("#c3ae6c"), clampf(sim.height_exact(p) / 14.0, 0.0, 0.5))
			if not sim.sea.is_empty():
				col = Color("#c9b98d").lerp(Color("#a3a068"), clampf((p.x - float(sim.sea[1]) - 45.0) / 60.0, 0.0, 1.0) * clampf(0.4 + v * 1.5, 0.0, 1.0))
			# лани довкола поля
			if maxf(absf(p.x), absf(p.y)) > 300.0:
				var cell := Vector2(floorf(p.x / 70.0 + v), floorf(p.y / 55.0))
				var hsh := fposmod(sin(cell.dot(Vector2(12.9, 78.2))) * 43758.5, 1.0)
				col = col.lerp([Color("#c9ab5a"), Color("#6d7a3a"), Color("#93763f"), Color("#a9a25c")][int(hsh * 4.0) % 4], 0.65)
			if not sim.ditch.is_empty():
				var dd: float = sim.seg_dist(p, sim.ditch[0], sim.ditch[1]) / float(sim.ditch[2])
				col = col.lerp(Color("#86683f"), clampf(2.6 - dd, 0.0, 0.75))
			if sim.in_forest(p):
				col = col.lerp(Color("#4d5a30"), 0.6)
			col = col.lerp(Color("#86683f"), sim.rough(p) * 0.6)
			col = col.darkened(clampf(fine.get_noise_2d(p.x, p.y) * 0.22, 0.0, 0.2))
			st.set_color(col)
			st.set_uv(p / 26.0)
			# під ровом рельєф притоплено: там своя, детальніша смуга
			st.add_vertex(Vector3(p.x, ground(p) - (1.6 if sim.over_ditch(p, 4.5) else 0.0), p.y))
	for j in n:
		for i in n:
			var a := j * HN + i
			for k in [a, a + 1, a + HN + 1, a, a + HN + 1, a + HN]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.05
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.width = 256
	tex.height = 256
	var nz := FastNoiseLite.new()
	nz.frequency = 0.07
	nz.fractal_octaves = 4
	tex.noise = nz
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.70, 0.62))
	ramp.set_color(1, Color(1.08, 1.06, 1.0))
	tex.color_ramp = ramp
	mat.albedo_texture = tex
	mi.material_override = mat
	return mi


## Рів із валом: густа сітка впоперек, темне дно, світла викинута земля.
func _ditch_strip() -> MeshInstance3D:
	var a: Vector2 = sim.ditch[0]
	var b: Vector2 = sim.ditch[1]
	var w: float = sim.ditch[2]
	var dir := (b - a).normalized()
	var nr := dir.orthogonal()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var nx := int(a.distance_to(b) / 2.0) + 12
	var ny := 44
	for i in nx + 1:
		for j in ny + 1:
			var v := (float(j) / ny * 2.0 - 1.0) * (w + 11.0)
			var p := a - dir * 12.0 + dir * (i * 2.0) + nr * v
			var z: float = sim.height_exact(p)
			var edge := smoothstep(w + 11.0, w + 9.0, absf(v)) * smoothstep(0.0, 4.0, float(mini(i, nx - i)))
			var d: float = sim.seg_dist(p, a, b) / w
			var col := Color("#8d7445").lerp(Color("#3f2c1b"), clampf(1.15 - d, 0.0, 1.0))
			col = col.lerp(Color("#b08e58"), clampf(1.0 - absf(d - 1.4) * 3.0, 0.0, 1.0) * 0.8).darkened(rng.randf() * 0.10)
			st.set_color(Color(col, edge))
			st.set_uv(p / 26.0)
			st.add_vertex(Vector3(p.x, z + _roll(p) + 0.05 * edge + 0.01, p.y))
	for i in nx:
		for j in ny:
			var q := i * (ny + 1) + j
			for k in [q, q + 1, q + ny + 2, q, q + ny + 2, q + ny + 1]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	mi.sorting_offset = -60
	return mi


func _mat(c: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.roughness = 1.0
	return m


func _scatter_mm(mesh: Mesh, items: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	add_child(n)


## Картинка, що стоїть і дивиться на камеру (дерева, трава).
func _card(tex: Texture2D, size: Vector2, region := Rect2(0, 0, 1, 1)) -> Mesh:
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0, size.y / 2.0, 0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = Vector3(region.size.x, region.size.y, 1)
	m.uv1_offset = Vector3(region.position.x, region.position.y, 0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.albedo_color = Color(0.92, 0.9, 0.82)
	q.material = m
	return q


func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kinds: Array = [[], []]
	for q in sim.trees:
		kinds[q["kind"]].append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * q["s"]), to3(q["p"], -0.1)))
	for i in 170:
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(330, 440)
		if not _shore(p):
			kinds[rng.randi() % 2].append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.9, 1.5)), to3(p, -0.1)))
	for k in 2:
		_scatter_mm(_card(TREES, Vector2(4.5, 9.0), Rect2(0.5 * k, 0, 0.5, 1)), kinds[k])
	var grass: Array = []
	for i in 7000:
		var p := Vector2(rng.randf_range(-310, 310), rng.randf_range(-310, 310))
		if not sim.over_ditch(p, 2.0):
			grass.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.6, 1.3)), to3(p, -0.05)))
	_scatter_mm(_card(TUFT, Vector2(0.9, 0.8)), grass)
	# кипариси рядами
	var cy := CylinderMesh.new()
	cy.top_radius = 0.0
	cy.bottom_radius = 1.1
	cy.height = 11.0
	cy.radial_segments = 7
	cy.rings = 1
	cy.material = _mat("#3f5230")
	var cyp: Array = []
	for g in 16:
		var a := rng.randf() * TAU
		var c := Vector2(cos(a), sin(a)) * rng.randf_range(315, 400)
		var d := Vector2.RIGHT.rotated(rng.randf() * TAU)
		for i in rng.randi_range(3, 9):
			var s := rng.randf_range(0.7, 1.25)
			cyp.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), to3(c + d * i * 7.0, 5.0 * s)))
	_scatter_mm(cy, cyp)
	# хутори з черепичними дахами
	var wall := BoxMesh.new()
	wall.size = Vector3(9, 5, 7)
	wall.material = _mat("#dcc79c")
	var roof := PrismMesh.new()
	roof.size = Vector3(10, 2.8, 8)
	roof.material = _mat("#b5623c")
	var ws: Array = []
	var rs: Array = []
	for g in 9:
		var a := rng.randf() * TAU
		var c := Vector2(cos(a), sin(a)) * rng.randf_range(325, 390)
		for i in rng.randi_range(2, 4):
			var p := c + Vector2(rng.randf_range(-18, 18), rng.randf_range(-18, 18))
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			ws.append(Transform3D(b, to3(p, 2.2)))
			rs.append(Transform3D(b, to3(p, 6.0)))
	_scatter_mm(wall, ws)
	_scatter_mm(roof, rs)
