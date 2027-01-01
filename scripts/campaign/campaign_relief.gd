class_name CampaignRelief
extends TextureRect
## Об'ємна земля під картою кампанії: рельєф, сонце з тінями, вода, ліси, серпанок. Живе у власному вікні (SubViewport), тож бою не заважає.
## Міста, армії й назви малює поверх campaign_map.gd: де вони на екрані, питає в to_screen(). Нічого не вирішує.
## Одиниця тут — десять точок світу карти. Дані — tools/campaign_relief.py, шейдери — campaign_relief, campaign_tree, campaign_mist.

const Gfx := preload("res://scripts/view/gfx.gd")
static var WORLD: Rect2:
	get: return CampaignMap.WORLD
const TALL := 9.5                 # найвища гора; те саме, вдесятеро більше, — у tools/campaign_relief.py
const FOV := 24.0
static var STEP: float:              # крок сітки: дві клітинки relief.png
	get: return 0.4 / CampaignMap.SCALE
static var TILE: Vector2i:
	get: return CampaignMap.TILE
const HAZE := [Color("#b9c7cf"), Color("#d9c39c"), Color("#c3ccd6")]        # літо, осінь, зима

var world := SubViewport.new()
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var land: ShaderMaterial
var tree: ShaderMaterial
var mist: ShaderMaterial
var _high: Image                  # висота, щоб ставити фігурки на схил
var _mid := Vector2.ZERO
var _spot := Vector2.ZERO         # де на екрані середина
var _far := 1.0                   # відстань до середини
var _f := 1.0                     # фокус у точках екрана
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _back := Vector3.BACK
var _eye := Vector3.ZERO
var _stir := 1.0                  # скільки ще малювати кожен кадр: камера щойно рухалась
var _grade := 0                   # 0 — повна картинка, далі дешевше
var _slow := 0.0
var dry := true                   # погоди ще не показано


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	expand_mode = EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	world.own_world_3d = true
	world.msaa_3d = Viewport.MSAA_4X
	world.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	world.positional_shadow_atlas_size = 0
	world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(world)
	texture = world.get_texture()
	_high = _raw("relief")
	land = ShaderMaterial.new()
	land.shader = preload("res://shaders/campaign_relief.gdshader")
	land.set_shader_parameter("tall", TALL)
	land.set_shader_parameter("relief", ImageTexture.create_from_image(_high))
	land.set_shader_parameter("zones", CampaignMap.ZONES)
	land.set_shader_parameter("pitch", CampaignMap.PITCH)
	for n in ["slope", "ground", "cover"]:
		var i := _raw(n)
		i.generate_mipmaps()
		land.set_shader_parameter(n, ImageTexture.create_from_image(i))
	_ground()
	_woods()
	_air()
	for m in [land, tree, mist]:
		m.set_shader_parameter("WIDE", WORLD.size)
		m.set_shader_parameter("FROM", WORLD.position)
	resized.connect(_fit)
	Gfx.load_settings()
	_grade = 2 if Gfx.quality == "fast" else 0
	_ease()
	visibility_changed.connect(_fit)
	_fit()


## Камера стоїть — рельєф малюємо кожен третій кадр: хвилям і хмарам досить, а комп'ютер не гріється.
## Кадрів замало дві секунди поспіль — сходинка дешевше.
func _process(dt: float) -> void:
	_stir -= dt
	if _stir > 0.0 or Engine.get_process_frames() % 3 == 0:
		world.render_target_update_mode = SubViewport.UPDATE_ONCE
	if Gfx.quality == "auto" and _grade < 3 and _stir > 0.0 and DisplayServer.get_name() != "headless":
		_slow = _slow + dt if dt > 1.0 / 40.0 and dt < 0.2 else maxf(0.0, _slow - dt * 0.5)
		if _slow > 2.0:
			_slow = 0.0
			_grade += 1
			_ease()


func _ease() -> void:
	world.scaling_3d_scale = [1.0, 0.8, 0.7, 0.55][_grade]
	world.msaa_3d = [Viewport.MSAA_4X, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED][_grade]


static func _raw(n: String) -> Image:
	var i: Image = load(CampaignMap.ART + "%s.%s" % [n, "webp" if n == "ground" else "png"]).get_image()
	if i.is_compressed():
		i.decompress()
	i.clear_mipmaps()
	return i


## Вікно рельєфу — у справжніх точках екрана, а не в точках інтерфейсу: на 4K лишається чітким.
func _fit() -> void:
	var on := is_visible_in_tree()
	_soft(on)
	_stir = 1.0
	set_process(on)
	if not on: world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if on and size.x > 8.0:
		var k := get_viewport().get_screen_transform().get_scale().x
		world.size = Vector2i((size * k).round())


## М'якші тіні — лише поки карта на екрані: у бою своя якість.
func _soft(on: bool) -> void:
	var usual: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if on else usual)


func _exit_tree() -> void:
	_soft(false)


func _ground() -> void:
	var n := Vector2(WORLD.size.x / 10.0 / TILE.x, WORLD.size.y / 10.0 / TILE.y)
	var q := PlaneMesh.new()
	q.size = n
	q.subdivide_width = roundi(n.x / STEP) - 1
	q.subdivide_depth = roundi(n.y / STEP) - 1
	q.custom_aabb = AABB(Vector3(-n.x / 2.0, 0, -n.y / 2.0), Vector3(n.x, TALL, n.y))
	for y in TILE.y:
		for x in TILE.x:
			_put(q, land, Vector3(WORLD.position.x / 10.0 + (x + 0.5) * n.x, 0, WORLD.position.y / 10.0 + (y + 0.5) * n.y))
	# навколо — чистий аркуш: край світу губиться в ньому
	var paper := PlaneMesh.new()
	paper.size = Vector2(900, 700)
	land.set_shader_parameter("WIDE", WORLD.size)
	land.set_shader_parameter("FROM", WORLD.position)
	var flat: ShaderMaterial = land.duplicate()
	flat.set_shader_parameter("tall", 0.0)
	var under := _put(paper, flat, Vector3(WORLD.get_center().x / 10.0, -0.1, WORLD.get_center().y / 10.0))
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _put(m: Mesh, mat: Material, p: Vector3) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	i.position = p
	world.add_child(i)
	return i


## Ліси: крони й ялинки там, де cover.png червоний. Дерево — кілька трикутників, тож їх тисячі.
func _woods() -> void:
	tree = ShaderMaterial.new()
	tree.shader = preload("res://shaders/campaign_tree.gdshader")
	var m := _crown()
	var cov := _raw("cover")
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var k := cov.get_width() / WORLD.size.x
	var cells := {}
	for i in roundi(90000 * WORLD.get_area() / 2040000.0):
		var p := Vector2(r.randf() * WORLD.size.x, r.randf() * WORLD.size.y)
		if cov.get_pixel(mini(int(p.x * k), cov.get_width() - 1), mini(int(p.y * k), cov.get_height() - 1)).r < 0.25 + r.randf() * 0.6:
			continue
		p += WORLD.position
		var h := high(p)
		var fir := clampf((h / TALL - 0.13) * 9.0 + r.randf_range(-0.6, 0.6), 0.0, 1.0)
		var s := r.randf_range(0.20, 0.34)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s * (1.0 - fir * 0.35), s * (1.0 + fir * 0.55), s * (1.0 - fir * 0.35)))
		var c := Vector2i(((p - WORLD.position) / 170.0).floor())
		if not cells.has(c):
			cells[c] = []
		cells[c].append([Transform3D(b, Vector3(p.x / 10.0, h - 0.03, p.y / 10.0)), fir])
	for c in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = m
		mm.instance_count = cells[c].size()
		for i in cells[c].size():
			mm.set_instance_transform(i, cells[c][i][0])
			mm.set_instance_custom_data(i, Color(cells[c][i][1], 0, 0, 0))
		var q := MultiMeshInstance3D.new()
		q.multimesh = mm
		q.material_override = tree
		world.add_child(q)


## Крона: шестигранник, звужений угорі й унизу.
func _crown() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[0.0, 0.55], [0.55, 1.0], [1.15, 0.62]]
	var at := func(j: int, i: int) -> Vector3:
		return Vector3(cos(i * TAU / 6.0) * rings[j][1], rings[j][0], sin(i * TAU / 6.0) * rings[j][1])
	for i in 6:
		for j in 2:
			for v in [at.call(j, i), at.call(j, i + 1), at.call(j + 1, i), at.call(j, i + 1), at.call(j + 1, i + 1), at.call(j + 1, i)]:
				st.add_vertex(v)
		for v in [at.call(2, i), at.call(2, i + 1), Vector3(0, 1.6, 0)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _air() -> void:
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	world.add_child(sun)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#cbb484")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.12
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_sky_affect = 0.0
	cam.environment = env
	cam.current = true
	world.add_child(cam)
	mist = ShaderMaterial.new()
	mist.shader = preload("res://shaders/campaign_mist.gdshader")
	var p := PlaneMesh.new()
	p.size = WORLD.size / 10.0 + Vector2(356, 300)
	_put(p, mist, Vector3(WORLD.get_center().x / 10.0, TALL + 4.0, WORLD.get_center().y / 10.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Пора року: барва сонця, повітря й землі.
func season(winter: float, autumn: float) -> void:
	_stir = 0.4
	for m in [land, tree, mist]:
		m.set_shader_parameter("winter", winter)
		m.set_shader_parameter("autumn", autumn)
	var dry := autumn * (1.0 - winter)
	var tone := func(a: Color, b: Color, c: Color) -> Color: return a.lerp(b, dry).lerp(c, winter)
	# сонце з північного заходу, як на старих картах; узимку нижче — тіні довші
	sun.rotation = Vector3(-deg_to_rad(lerpf(lerpf(38.0, 30.0, dry), 26.0, winter)), deg_to_rad(-128.0), 0)
	sun.light_color = tone.call(Color("#fff0d2"), Color("#ffdca6"), Color("#ffe9d6"))
	sun.light_energy = lerpf(2.1, 1.9, winter)
	env.ambient_light_color = tone.call(Color("#a9bed6"), Color("#b3b4c4"), Color("#a9bbdc"))
	env.ambient_light_energy = 0.62
	env.fog_light_color = tone.call(HAZE[0], HAZE[1], HAZE[2])


func dress(owner: PackedColorArray) -> void:
	_stir = 0.4
	land.set_shader_parameter("owner", owner)


func eyes(l: PackedVector3Array) -> void:
	_stir = 0.4
	for m in [land, tree, mist]:
		m.set_shader_parameter("eyes", l)


## Рани війни: облоги й згарища (Vector4: місце, облога, вогонь) та недавні поля битв (Vector3: місце, свіжість).
func wounds(l: PackedVector4Array, fields: PackedVector3Array, big := PackedFloat32Array()) -> void:
	_stir = 0.4
	var n := mini(l.size(), 12)
	l.resize(12)
	big.resize(12)
	fields.resize(8)
	for m in [land, tree]:
		m.set_shader_parameter("hurt", l)
		m.set_shader_parameter("hurts", n)
		m.set_shader_parameter("big", big)
		m.set_shader_parameter("fields", fields)


## Погода країв: Vector4 — місце, дощ, туман.
func skies(l: PackedVector4Array) -> void:
	_stir = 0.4
	var n := l.size()
	l.resize(16)
	for m in [land, mist]:
		m.set_shader_parameter("lands", l)
		m.set_shader_parameter("many", n)


# ---------- Око ----------

## Поставити камеру: mid — точка світу, що видно в точці екрана spot; k — точок екрана на точку світу там. close 0…1 — здалеку чи зблизька.
func look(mid: Vector2, spot: Vector2, k: float, close: float) -> void:
	_stir = 0.4
	_mid = mid
	_spot = spot
	_f = size.y / 2.0 / tan(deg_to_rad(FOV) / 2.0)
	_far = _f / (k * 10.0)
	var pitch := deg_to_rad(lerpf(57.0, 39.0, smoothstep(0.0, 1.0, close)))
	_back = Vector3(0, sin(pitch), cos(pitch))
	_up = Vector3(0, cos(pitch), -sin(pitch))
	_eye = Vector3(mid.x / 10.0, 0, mid.y / 10.0) + _back * _far
	cam.transform = Transform3D(Basis(_right, _up, _back), _eye)
	# середина не посеред вікна, бо низ закрито дошками: зсуваємо саму рамку камери
	var near := maxf(1.0, _far * 0.45)
	var per := near / _f                      # точка екрана на ближній площині
	cam.set_frustum(size.y * per, Vector2((size.x / 2.0 - spot.x) * per, (spot.y - size.y / 2.0) * per), near, _far * 3.0 + 60.0)
	sun.directional_shadow_max_distance = _far * 1.6
	env.fog_depth_begin = _far * 1.0
	env.fog_depth_end = _far * 2.2
	env.fog_density = 0.24
	land.set_shader_parameter("near", maxf(1.0, k))
	mist.set_shader_parameter("close", close)


func high(p: Vector2) -> float:
	var q := ((p - WORLD.position) / WORLD.size * Vector2(_high.get_size())).floor()
	var c := _high.get_pixel(clampi(int(q.x), 0, _high.get_width() - 1), clampi(int(q.y), 0, _high.get_height() - 1))
	return (c.r8 * 256.0 + c.g8) / 65535.0 * TALL


## Точка світу → точка екрана (x, y) і масштаб там (z): скільки точок екрана в точці світу.
func to_screen(p: Vector2) -> Vector3:
	var d := Vector3(p.x / 10.0, high(p), p.y / 10.0) - _eye
	var z := maxf(0.5, -d.dot(_back))
	return Vector3(_spot.x + d.dot(_right) / z * _f, _spot.y - d.dot(_up) / z * _f, _f / z / 10.0)


## Точка екрана → точка світу на рівнині. Вище за обрій не буває: камера завжди дивиться вниз.
func from_screen(p: Vector2) -> Vector2:
	var d := (_right * (p.x - _spot.x) - _up * (p.y - _spot.y) - _back * _f).normalized()
	var t := -_eye.y / minf(d.y, -0.05)
	return Vector2(_eye.x + d.x * t, _eye.z + d.z * t) * 10.0


## Наскільки земля «лежить»: 1 — дивимось згори, менше — збоку.
func lie() -> float:
	return _back.y
