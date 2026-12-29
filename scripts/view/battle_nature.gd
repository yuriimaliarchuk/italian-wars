class_name ViewNature
extends ViewPart
## Природа для повної картинки: небо, сонце з тінями, земля, жива трава, дерева й далекі гори.

const Gfx := preload("res://scripts/view/gfx.gd")
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
const GROUND := preload("res://assets/battle/ground.png")
const GROUND_N := preload("res://assets/battle/ground_n.png")
const LEAVES := preload("res://assets/battle/leaves.png")
var mac := 600
var sun: DirectionalLight3D
var macro: ImageTexture
var _grass: Array = []
const WEAR := 600
var wear := PackedByteArray()    # витоптане й кров (battle_scars.gd)
var wear_new := false
var wear_tex: ImageTexture


func build_world() -> void:
	Gfx.load_settings()
	if not Gfx.full:
		relief.build_world()
		return
	_light()
	var k := get_child_count()
	_heights()
	_paint_macro()
	_land()
	_lay = get_children().slice(k)
	_grass_ring(0.5, 24.0, 0.0, 0.30)
	_grass_ring(1.35, 44.0, 20.0, 0.36)
	_grass_ring(1.35, 80.0, 44.0, 0.36, 5, 2.3)      # далі травинок менше, зате ширші: ока не обдурить, а трикутників утричі менше
	_grass_ring(1.5, 46.0, 0.0, 0.40, 3, 0.8, true)      # квіти
	k = get_child_count()
	_woods()
	_lay += get_children().slice(k)


func _heights() -> void:
	_draw_heights()
	_show_heights()


func _draw_heights() -> void:
	var hm: int = relief.hm
	relief.hi_map = Image.create(hm, hm, false, Image.FORMAT_RF)
	for j in hm:
		if stop:
			return
		for i in hm:
			relief.hi_map.set_pixel(i, j, Color(ground(Vector2((i + 0.5) / hm, (j + 0.5) / hm) * EXT * 2.0 - Vector2(EXT, EXT)), 0, 0))


func _show_heights() -> void:
	if relief.hmap == null:
		relief.hmap = ImageTexture.create_from_image(relief.hi_map)
	else:
		relief.hmap.set_image(relief.hi_map)        # текстура та сама: її вже тримають матеріали бійців і трави


# ---------- Переробка на льоту (редактор карт) ----------

var _lay: Array = []             # усе, що залежить від рельєфу: земля, рів, обрій, дерева
var _macro_im: Image
var _terrain: Array = []         # готові точки рельєфу з фонового потоку
var stop := false                # фонова робота вже нікому не потрібна

## k — докладність: 1 як у бою, 0,2 — начерк, доки тягнеш.
func set_detail(k: float) -> void:
	relief.hm = int(480 * k)
	relief.hn = int(286 * minf(1.0, k * 1.25))
	mac = int(600 * k)


## Найдовше — порахувати числа й кольори. Іде в окремому потоці, тому жодних вузлів, сіток і текстур: рушій від цього падає.
func bake() -> void:
	_draw_heights()
	if not stop:
		_draw_macro()
	if not stop:
		_terrain = relief.terrain_arrays()


func remake() -> void:
	_heights()
	_paint_macro()
	_relay([])


## Забрати пораховане у фоні. Ліс і обрій швидкі — їх ставимо тут.
func adopt(from: ViewNature) -> void:
	relief.hi_map = from.relief.hi_map
	_show_heights()
	_macro_im = from._macro_im
	_show_macro()
	_relay(from._terrain)


func _relay(ready: Array) -> void:
	for n in _lay:
		n.free()
	var k := get_child_count()
	_land(ready)
	_woods()
	_lay = get_children().slice(k)


func relight() -> void:
	for n in get_children():
		if n is WorldEnvironment or n is DirectionalLight3D:
			n.free()
	if quality != null and get_viewport() is Window and (get_viewport() as Window).size_changed.is_connected(quality.apply):
		(get_viewport() as Window).size_changed.disconnect(quality.apply)
	_light()


## Погода й година дня: у кожної битви своя (ключ mood у battles.json). Без ключа — похмурий день.
## sun: [висота, напрям, сила, колір]; fog: [колір, густина, над землею]; over — скільки неба затягнуто; clouds — тіні хмар на полі.
const MOODS := {
	"overcast": {"sun": [-34.0, -52.0, 1.40, "#f1ead9"], "sky": 0.86, "low": "#a2a8ab", "tint": "#c6ccd4", "fog": ["#50585f", 0.00095, 0.0], "amb": 0.89, "sat": 0.89, "con": 1.12, "exp": 1.30, "clouds": 0.51},
	"morning": {"sun": [-15.0, -64.0, 1.65, "#ffdcb0"], "sky": 0.45, "low": "#d8c3a2", "tint": "#eee9e6", "fog": ["#7d796f", 0.0012, 0.03], "amb": 0.94, "sat": 0.91, "con": 1.10, "exp": 1.43, "clouds": 0.27},
	"evening": {"sun": [-13.0, 58.0, 1.77, "#ffc68c"], "sky": 0.35, "low": "#dfb283", "tint": "#eee2d8", "fog": ["#6f655b", 0.0010, 0.015], "amb": 0.80, "sat": 0.95, "con": 1.12, "exp": 1.21, "clouds": 0.33},
	"dusk": {"sun": [-16.0, 62.0, 1.89, "#ffc492"], "sky": 0.45, "low": "#dfb283", "tint": "#f0e4da", "fog": ["#6f665f", 0.0009, 0.0], "amb": 1.11, "sat": 0.86, "con": 1.06, "exp": 1.89, "clouds": 0.21},
	"clear": {"sun": [-38.0, -52.0, 1.83, "#ffeed6"], "sky": 0.0, "low": "#bdb094", "tint": "#ffffff", "fog": ["#69737b", 0.0008, 0.0], "amb": 1.00, "sat": 0.91, "con": 1.12, "exp": 1.14, "clouds": 0.42},
}


static var _sky_noise: NoiseTexture2D

func _light() -> void:
	var mo: Dictionary = MOODS.get(str(sim.spec.get("mood", "overcast")), MOODS["overcast"])
	RenderingServer.global_shader_parameter_set("war_clouds", float(mo["clouds"]))
	var env := Environment.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	if _sky_noise == null:       # один на всі бої: інакше щоразу мить без хмар
		_sky_noise = NoiseTexture2D.new()
		_sky_noise.seamless = true
		_sky_noise.width = 512
		_sky_noise.height = 512
		var nz := FastNoiseLite.new()
		nz.seed = 11
		nz.frequency = 0.008
		nz.fractal_octaves = 5
		_sky_noise.noise = nz
	sm.set_shader_parameter("noise", _sky_noise)
	sm.set_shader_parameter("over", mo["sky"])
	for k: String in ["low", "tint"]:
		var kc := Color(mo[k]).srgb_to_linear()
		sm.set_shader_parameter(k, Vector3(kc.r, kc.g, kc.b))
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = mo["amb"]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = mo["exp"]
	env.tonemap_white = 5.0
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color(mo["fog"][0])
	env.fog_sun_scatter = 0.08
	env.fog_density = mo["fog"][1]
	if float(mo["fog"][2]) > 0.0:      # туман лежить у низинах
		env.fog_height = -1.0
		env.fog_height_density = mo["fog"][2]
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = mo["sat"]
	env.adjustment_contrast = mo["con"]
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(mo["sun"][0]), deg_to_rad(mo["sun"][1]), 0)
	sun.light_energy = mo["sun"][2]
	sun.light_color = Color(mo["sun"][3])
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
	quality = Quality.new(get_viewport(), sun, env)
	if get_viewport() is Window:
		(get_viewport() as Window).size_changed.connect(quality.apply)


## Карта кольорів поля: луки, витоптане, лани по краях, рів. a — скільки тут трави.
func _paint_macro() -> void:
	_draw_macro()
	_show_macro()


func _show_macro() -> void:
	if macro == null:
		macro = ImageTexture.create_from_image(_macro_im)
	else:
		macro.set_image(_macro_im)


func _draw_macro() -> void:
	var im := Image.create(mac, mac, false, Image.FORMAT_RGBA8)
	var a := FastNoiseLite.new()
	a.seed = 7
	a.frequency = 0.010
	var b := FastNoiseLite.new()
	b.seed = 21
	b.frequency = 0.045
	var d := FastNoiseLite.new()
	d.seed = 43
	d.frequency = 0.085
	d.fractal_octaves = 4
	# дві польові дороги, кожна зі своїм вигином: колії видно, поле перестає бути килимом
	var turn := float(int(sim.spec.get("lanes", hash(sim.key) % 628))) / 100.0      # карта пам'ятає свої дороги під ключем lanes
	var lanes := [[turn, -70.0, 26.0, 0.017], [turn - 1.5, 95.0, 34.0, 0.012]] if sim.sea.is_empty() else []
	for j in mac:
		if stop:
			return
		for i in mac:
			var p := Vector2((i + 0.5) / mac, (j + 0.5) / mac) * EXT * 2.0 - Vector2(EXT, EXT)
			var v := a.get_noise_2d(p.x, p.y)
			var w := b.get_noise_2d(p.x, p.y)
			var u := d.get_noise_2d(p.x, p.y)
			var c := Color("#39432a").lerp(Color("#595b38"), clampf(0.42 + v * 0.9 + w * 0.5, 0.0, 1.0))
			c = c.lerp(Color("#2c351f"), clampf(u * 1.5 - 0.10, 0.0, 0.34))            # темні куртини густої трави
			c = c.lerp(Color("#6b6743"), clampf(-w * 1.3 - u * 1.1 - 0.46, 0.0, 0.45))      # суха, вигоріла
			var g := clampf(0.90 + v * 0.35 + w * 0.40 + u * 0.25, 0.0, 1.0)
			if maxf(absf(p.x), absf(p.y)) > 300.0:
				var cell := Vector2(floorf(p.x / 70.0 + v), floorf(p.y / 55.0))
				var hsh := fposmod(sin(cell.dot(Vector2(12.9, 78.2))) * 43758.5, 1.0)
				c = c.lerp([Color("#77704a"), Color("#414c30"), Color("#54483a"), Color("#5f6340")][int(hsh * 4.0) % 4], 0.6)
				g = [0.75, 0.9, 0.12, 0.8][int(hsh * 4.0) % 4]
			for ln in lanes:
				var q := p.rotated(float(ln[0]))
				var off := absf(q.y - float(ln[1]) - sin(q.x * float(ln[3])) * float(ln[2]) - v * 14.0)
				var trk := (1.0 - smoothstep(1.2, 3.4, off + w * 1.6)) * clampf(0.75 + u * 1.2, 0.0, 1.0)
				c = c.lerp(Color("#574b36"), trk * 0.8)
				g *= 1.0 - trk * 0.85
			if not sim.sea.is_empty():
				# мокрий пісок біля води, сухий на пляжі, у дюнах — жмути очерету
				var sx: float = p.x - float(sim.sea[1])
				c = Color("#51493a").lerp(Color("#756a50"), clampf(0.55 + v * 0.8 + sx * 0.012, 0.0, 1.0))
				var reed := clampf((sx - 45.0) / 50.0, 0.0, 1.0) * clampf(0.30 + w * 1.5 + v * 0.9, 0.0, 1.0)
				c = c.lerp(Color("#575b39"), reed * 0.8)
				g = reed
			if not sim.ditch.is_empty():
				var dd: float = sim.seg_dist(p, sim.ditch[0], sim.ditch[1]) / float(sim.ditch[2])
				g *= clampf(dd - 1.7, 0.0, 1.0)
			if sim.in_forest(p):
				c = c.lerp(Color("#2f3820"), 0.75)
			# схили світліші згори й темніші знизу: пагорб видно й здалеку
			var z: float = sim.height_exact(p)
			c = c.lerp(Color("#66663f"), clampf(z / 16.0, 0.0, 0.5))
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
	_macro_im = im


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


func _land(ready: Array = []) -> void:
	var t := relief.terrain() if ready.is_empty() else relief.terrain_node(ready)
	t.material_override = _ground_mat()
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t)
	if not sim.ditch.is_empty():
		var d := relief.ditch_strip()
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
			var c := Color("#5b6440").lerp(Color("#3c4830"), clampf(0.5 + hz.get_noise_2d(p.x * 5.0, p.y * 5.0) * 1.6, 0.0, 1.0)).lerp(Color("#6d7478"), smoothstep(110.0, 230.0, h))
			if not sim.sea.is_empty():
				c = c.lerp(Color("#7a7052"), 0.6 * (1.0 - far))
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
## Кільце порізане на вісім скибок: ті, що за спиною камери, не малюються.
const SLICES := 8


func _grass_ring(cell: float, radius: float, inner: float, tall: float, blades := 13, wide := 1.0, flower := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in blades:
		var a := TAU * i / float(blades) + rng.randf() * 0.6
		var o := Vector2(cos(a), sin(a)) * rng.randf_range(0.03, 0.42)
		var side := Vector2(cos(a * 3.1 + 1.0), sin(a * 3.1 + 1.0)) * rng.randf_range(0.013, 0.024) * wide
		var lean := Vector2(cos(a), sin(a)) * rng.randf_range(0.10, 0.28)
		var h := rng.randf_range(0.55, 1.0)
		var pts := [[o - side, 0.0], [o + side, 0.0], [o - side * 0.7 + lean * 0.35, h * 0.55], [o + side * 0.7 + lean * 0.35, h * 0.55], [o + lean, h]]
		for t in [[0, 1, 2], [1, 3, 2], [2, 3, 4]]:
			for q in t:
				st.add_vertex(Vector3(pts[q][0].x, pts[q][1], pts[q][0].y) * (Vector3(1, 0.88 / h, 1) if flower else Vector3.ONE))
		if flower:          # голівка: шість пелюсток, трохи ввігнутих
			for q in 6:
				st.add_vertex(Vector3(o.x + lean.x, 0.93, o.y + lean.y))
				for w in [q, q + 1]:
					st.add_vertex(Vector3(o.x + lean.x + cos(TAU * w / 6.0) * 0.040 / (cell / 0.8), 0.98 + 0.03 * (q % 2), o.y + lean.y + sin(TAU * w / 6.0) * 0.040 / (cell / 0.8)))
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grass.gdshader")
	for k in {"hmap": relief.hmap, "macro": macro, "cell": cell, "radius": radius, "inner": inner, "tall": tall}:
		m.set_shader_parameter(k, {"hmap": relief.hmap, "macro": macro, "cell": cell, "radius": radius, "inner": inner, "tall": tall}[k])
	m.set_shader_parameter("wear", _wear())
	m.set_shader_parameter("flower", 1.0 if flower else 0.0)
	mesh.surface_set_material(0, m)
	var n := int(ceil(radius / cell))
	var cut: Array = []
	for i in SLICES:
		cut.append([])
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var l := Vector2(i, j).length() * cell
			if l < radius + cell and l > inner * 0.68 - cell * 2.0:
				cut[posmod(floori(Vector2(i, j).angle() / TAU * SLICES), SLICES)].append(Vector2(i, j))
	var ring := Node3D.new()
	add_child(ring)
	var boxes: Array = []
	for spots: Array in cut:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = spots.size()
		var box := Rect2(spots[0] * cell, Vector2.ZERO)
		for i in spots.size():
			box = box.expand(spots[i] * cell)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(spots[i].x, 0, spots[i].y)))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(node)
		boxes.append([mm, box.grow(cell * 2.0 + 1.0)])
	_grass.append([ring, m, boxes, Vector2.INF])


## Дерево: стовбур із гілками й крона з карток листя, нормалі дивляться від середини крони — світло лягає м'яко.
func _tree_mesh(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31 + kind
	var s = Sculpt.new()
	# 3 — береза: висока, з білим стовбуром і рідкою кроною вгорі
	s.brush(0, Color("#c9c5b6") if kind == 3 else Color("#4a3b2c"), 0.0, 0.0, 1.0)
	var top := 9.0 if kind == 1 else (11.5 if kind == 3 else 4.6)
	s.lathe(Vector3(0, -0.4, 0), Vector3(rng.randf_range(-0.2, 0.2), top, 0.1), [[0, 0.42], [0.12, 0.27], [0.6, 0.19], [1, 0.06]] if kind != 3 else [[0, 0.24], [0.1, 0.17], [0.6, 0.12], [1, 0.03]], 9 if kind < 2 else 4)
	var puffs: Array = []
	if kind == 3:
		for i in 8:
			var a := i * 2.4
			puffs.append([Vector3(cos(a) * (1.35 - i * 0.12), 5.2 + i * 0.92, sin(a) * (1.35 - i * 0.12)), 1.35 - absf(i - 2.5) * 0.09])
	elif kind != 1:
		for i in (9 if kind == 0 else 6):
			var a := i * 2.4
			var tip := Vector3(cos(a) * rng.randf_range(1.2, 2.5), rng.randf_range(4.0, 6.9), sin(a) * rng.randf_range(1.2, 2.5))
			var root := rng.randf_range(2.2, 3.8)
			if kind == 0:
				s.tube(Vector3(0, root, 0), tip, 0.10, 0.03, 5)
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
	var mid := Vector3(0, 5.2 if kind != 3 else 8.4, 0)
	for p in puffs:
		for i in ([7, 6, 3, 3][kind]):
			var dir := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
			var c: Vector3 = p[0] + dir * float(p[1]) * rng.randf_range(0.25, 0.75)
			var b := Basis.looking_at(Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()).normalized(), Vector3(0.1, 1, 0).normalized())
			var sz: float = p[1] * rng.randf_range(0.75, 1.05) * (1.35 if kind == 2 else (0.95 if kind == 3 else 1.0))
			var qs := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			for t in [0, 1, 2, 0, 2, 3]:
				var q: Vector2 = qs[t]
				var v: Vector3 = c + b * Vector3(q.x, q.y, 0) * sz
				st.set_normal(((v - mid) * Vector3(1, 0.7, 1) + Vector3(0, 1.2, 0)).normalized())
				st.set_uv(Vector2((q.x * 0.5 + 0.5 + kind % 2) * 0.5, 0.5 - q.y * 0.5))
				var ao := clampf(0.45 + (v - mid).length() * 0.16 + (v.y - 4.0) * 0.05, 0.35, 1.15)
				st.set_color(Color(ao, ao, ao))
				st.add_vertex(v)
	st.commit(me)
	var lm := ShaderMaterial.new()
	lm.shader = load("res://shaders/leaves.gdshader")
	lm.set_shader_parameter("tex", LEAVES)
	lm.set_shader_parameter("tone", [Color("#4f5b3a"), Color("#3e5038"), Color("#3f4b31"), Color("#5a6644")][kind])
	me.surface_set_material(1, lm)
	return me


func _woods() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var kinds: Array = [[], [], [], []]
	for q in sim.trees:
		kinds[3 if fposmod(float(q["p"].x) * 7.31 + float(q["p"].y) * 3.17, 1.0) < 0.45 else 0].append(Transform3D(Basis(Vector3.UP, float(q["p"].x)).scaled(Vector3.ONE * float(q["s"])), to3(q["p"], -0.1)))
	for g in 34:
		var a := rng.randf() * TAU
		var c := Vector2(cos(a), sin(a)) * rng.randf_range(320, 425)
		var row := rng.randf() < 0.4
		var d := Vector2.RIGHT.rotated(rng.randf() * TAU)
		for i in rng.randi_range(4, 11):
			var p: Vector2 = c + (d * i * 7.0 if row else Vector2(rng.randfn(), rng.randfn()) * 13.0)
			if maxf(absf(p.x), absf(p.y)) > 440.0 or maxf(absf(p.x), absf(p.y)) < 304.0 or relief.shore(p):
				continue
			kinds[1 if row else 0].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.4)), to3(p, -0.1)))
	for k in [0, 1, 3]:
		if not kinds[k].is_empty():
			_scatter_mm(_tree_mesh(k), kinds[k])
	_belts(rng)
	# кущі на полі: дрібні крони без стовбура
	var bush: Array = []
	for i in 46:
		var p := Vector2(rng.randf_range(-300, 300), rng.randf_range(-300, 300))
		if not sim.over_ditch(p, 6.0) and absf(p.x) > 60.0 and not relief.shore(p):
			bush.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.28, 0.17, 0.28) * rng.randf_range(0.8, 1.6)), to3(p, -0.55)))
	var low := _tree_mesh(0)
	(low.surface_get_material(1) as ShaderMaterial).set_shader_parameter("tone", Color("#3f4a2c"))
	_scatter_mm(low, bush)
	_stones(rng)
	_farms(rng)


## Каміння на полі, гніздами й поодинці: наполовину в землі й не вище коліна, тож ходити не заважає.
func _stones(rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring := func(n: int, r: float, y: float) -> Array:
		var a: Array = []
		for i in n:
			var t := TAU * i / n + y
			a.append(Vector3(cos(t) * r * (0.82 + 0.36 * fposmod(i * 0.618 + y, 1.0)), y + 0.10 * sin(i * 2.4), sin(t) * r * (0.80 + 0.30 * fposmod(i * 0.37 + y, 1.0))))
		return a
	var lay: Array = [ring.call(7, 0.62, -0.3), ring.call(7, 0.58, 0.18), ring.call(7, 0.30, 0.46)]
	for k in 2:
		for i in 7:
			var q := [lay[k][i], lay[k][(i + 1) % 7], lay[k + 1][(i + 1) % 7], lay[k + 1][i]]
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.add_vertex(v)
	for i in 7:
		for v in [lay[2][i], lay[2][(i + 1) % 7], Vector3(0.03, 0.52, -0.02)]:
			st.add_vertex(v)
	st.generate_normals()
	var m := _mat("#6d675a")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	var items: Array = []
	for g in 260:
		var c := Vector2(rng.randf_range(-295, 295), rng.randf_range(-295, 295))
		for i in (1 if rng.randf() < 0.5 else rng.randi_range(3, 9)):
			var p := c + Vector2(rng.randfn(), rng.randfn()) * 2.2
			if relief.shore(p) or sim.over_ditch(p, 4.0):
				continue
			var s := 0.34 + 0.50 * pow(rng.randf(), 2.5)
			items.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.8, 1.5), s * rng.randf_range(0.6, 0.95), s)), to3(p, 0.0)))
	if not items.is_empty():
		_scatter_mm(st.commit(), items)


## Узлісся за межею поля: густі пояси простих дерев, різних на зріст, щоб обрій закривав ліс, а не поодинокі кульки.
func _belts(rng: RandomNumberGenerator) -> void:
	var items: Array = []
	var birch: Array = []
	var nz := FastNoiseLite.new()
	nz.seed = 77
	nz.frequency = 0.006
	for i in 4200:
		var a := rng.randf() * TAU
		var dir := Vector2(cos(a), sin(a))
		var p := dir * (rng.randf_range(318.0, 436.0) / maxf(absf(dir.x), absf(dir.y)))
		if nz.get_noise_2d(p.x, p.y) < 0.02 or relief.shore(p):
			continue
		var s := rng.randf_range(0.75, 1.55)
		(birch if rng.randf() < 0.42 else items).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.8, 1.25), s * rng.randf_range(0.85, 1.35), s * rng.randf_range(0.8, 1.25))), to3(p, -0.4)))
	for q in [[2, items], [3, birch]]:
		_scatter_mm(_tree_mesh(q[0]), q[1])
		(get_child(get_child_count() - 1) as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # тіні з-за краю поля ніхто не бачить


func _farms(rng: RandomNumberGenerator) -> void:
	var wall := BoxMesh.new()
	wall.size = Vector3(9, 5, 7)
	wall.material = _mat("#a99a7c")
	var roof := PrismMesh.new()
	roof.size = Vector3(10, 2.8, 8)
	roof.material = _mat("#74503c")
	var ws: Array = []
	var rs: Array = []
	for g in 9:
		var a := rng.randf() * TAU
		var c := Vector2(cos(a), sin(a)) * rng.randf_range(325, 390)
		for i in rng.randi_range(2, 4):
			var p := c + Vector2(rng.randf_range(-18, 18), rng.randf_range(-18, 18))
			if relief.shore(p):
				continue
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			ws.append(Transform3D(b, to3(p, 2.2)))
			rs.append(Transform3D(b, to3(p, 6.0)))
	_scatter_mm(wall, ws)
	_scatter_mm(roof, rs)


const Quality := preload("res://scripts/view/quality.gd")
var quality                      # під скільки кадрів тягне комп'ютер (quality.gd)


func adapt(delta: float) -> void:
	if quality == null:
		return
	# згорнуте чи неактивне вікно система сама пригальмовує — це не привід псувати картинку
	var w := get_window()
	quality.frame(delta, _look_dist, DisplayServer.get_name() == "headless" or not w.has_focus() or w.mode == Window.MODE_MINIMIZED)


var _look_dist := 100.0


func frame_nature(cam: Camera3D, look: Vector2, dist: float, _now: float) -> void:
	_look_dist = dist
	if _grass.is_empty():
		return
	# трава густа там, де око: ближче до камери, ніж до точки погляду
	var c := Vector2(cam.position.x, cam.position.z).lerp(look, 0.55 if dist < 60.0 else 0.8)
	for i in _grass.size():
		# здалеку травинка тонша за точку екрана: дрібне кільце зникає першим, велике — згодом, поволі присідаючи
		var g: Array = _grass[i]
		var far := 62.0 if i == 0 else 105.0
		g[0].visible = dist < far
		if dist < far and g[3].distance_to(c) > 0.7:
			g[3] = c
			for x in g[2]:
				var r: Rect2 = x[1]
				x[0].custom_aabb = AABB(Vector3(c.x + r.position.x, -30, c.y + r.position.y), Vector3(r.size.x, 110, r.size.y))
		g[1].set_shader_parameter("tall", (0.30 if i == 0 else 0.36) * (1.0 - smoothstep(far * 0.75, far, dist)))
		g[1].set_shader_parameter("centre", c)
	sun.directional_shadow_max_distance = clampf(dist * 1.9 + 45.0, 70.0, 420.0)
