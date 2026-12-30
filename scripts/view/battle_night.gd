class_name ViewNight
extends ViewPart
## Ніч: місяць замість сонця, смолоскипи в рядах, спалахи залпів. І стиль гравюри поверх усієї картинки.

const Gfx := preload("res://scripts/view/gfx.gd")
const LIGHTS := 64
const TORCH := 420
var _flames: MultiMesh
var _sticks: MultiMesh
var _flame_mat: ShaderMaterial
var _lamps: Array = []
var _flash: Array = []
var torch_at := {}                    # частина → згладжені місця смолоскипів
var _sky_n := -1.0
var _ink: MeshInstance3D
var _ink_mat: ShaderMaterial
var _sheet: CanvasLayer
var _sheet_mat: ShaderMaterial


func build_scene() -> void:
	scene.build_scene()
	_build_style()
	_flame_mat = _shader_mat("flame")
	_flames = _mm(QuadMesh.new(), _flame_mat, TORCH, false, 25)
	var stick := CylinderMesh.new()
	stick.top_radius = 0.035
	stick.bottom_radius = 0.022
	stick.height = 0.8
	stick.radial_segments = 5
	stick.rings = 0
	_sticks = _mm(stick, _mat("#4a3220"), TORCH)
	_flames.visible_instance_count = 0
	_sticks.visible_instance_count = 0


# ---------- Гравюра ----------

func _build_style() -> void:
	_ink = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_ink.mesh = q
	_ink_mat = _shader_mat("engrave")
	_ink_mat.render_priority = -120
	_ink.material_override = _ink_mat
	_ink.extra_cull_margin = 16384.0
	_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.cam.add_child(_ink)
	_ink.position.z = -1.0
	_sheet = CanvasLayer.new()
	_sheet.layer = -1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_mat = _shader_mat("paper")
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	var nz := FastNoiseLite.new()
	nz.frequency = 0.035
	nz.fractal_octaves = 5
	nt.noise = nz
	_sheet_mat.set_shader_parameter("grain", nt)
	r.material = _sheet_mat
	_sheet.add_child(r)
	add_child(_sheet)
	apply_style()


func apply_style() -> void:
	var on: bool = Gfx.ink and Gfx.full
	_ink.visible = on
	# із MSAA рушій не віддає шейдерові глибини; контури тоді порожні
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED if on else ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if on else Viewport.SCREEN_SPACE_AA_DISABLED
	_sheet.visible = on and not "--nosheet" in OS.get_cmdline_user_args()


# ---------- Ніч ----------

const MOON := 0.55               # яка частка денного світла лишається від місяця

## Світло поставили наново (редактор карт): небо темнити від початку.
func fresh_sky() -> void:
	_sky_n = -1.0


func frame_weather() -> void:
	scene.frame_weather()
	var nt: float = sim.night
	var sn: DirectionalLight3D = scene.day["sun"]
	if not scene.day.has("suncol"):
		scene.day["suncol"] = sn.light_color
		scene.day["glow"] = scene.env.glow_enabled
		scene.day["exp"] = scene.env.tonemap_exposure
		scene.day["adj"] = scene.env.adjustment_enabled
	sn.light_energy *= lerpf(1.0, MOON, nt)
	sn.light_color = (scene.day["suncol"] as Color).lerp(Color("#ff9a5c"), clampf(1.0 - absf(nt - 0.4) * 3.0, 0.0, 1.0) * 0.6).lerp(Color("#8fa6e6"), smoothstep(0.45, 0.9, nt))
	scene.env.ambient_light_energy *= lerpf(1.0, 0.85, nt)
	if Gfx.full:                 # око звикає до темряви: стрій видно й здалеку
		scene.env.tonemap_exposure = lerpf(scene.day["exp"], 2.15, smoothstep(0.4, 1.0, nt))
	# нічне небо майже чорне й само нічого не освітить: частину світла дає місячна синь, щоб стрій було видно й здалеку
	if Gfx.full:
		scene.env.ambient_light_color = Color("#6d86c4")
		scene.env.ambient_light_sky_contribution = lerpf(1.0, 0.45, smoothstep(0.35, 0.9, nt))
	scene.env.fog_light_color = scene.env.fog_light_color.lerp(Color("#10162a"), nt * 0.95)
	units.puff_mat.set_shader_parameter("lit", 1.0 - nt)
	var sc := sn.light_color.srgb_to_linear() * sn.light_energy
	var am: float = scene.env.ambient_light_energy * lerpf(1.0, 0.12, nt)
	RenderingServer.global_shader_parameter_set("war_sun_c", Vector3(sc.r, sc.g, sc.b) * (0.5 if Gfx.full else 1.0))
	RenderingServer.global_shader_parameter_set("war_sky_c", Vector3(0.52, 0.62, 0.78) * am)
	var dim: float = 1.2 / maxf(0.5, scene.env.tonemap_exposure) * lerpf(1.0, 0.32, nt) if Gfx.full else 1.0
	for w in flat_mats:
		var fm = w.get_ref()
		if fm != null and absf(fm.albedo_color.r - dim) > 0.01:
			fm.albedo_color = Color(dim, dim, dim, 1.0)
	for m in [_ink_mat, _sheet_mat]:
		if m != null:
			m.set_shader_parameter("night", nt)
	# небо перемальовуємо сходинками: кожна зміна коштує кадру
	var step := roundf(nt * 20.0) / 20.0
	if step != _sky_n:
		_sky_n = step
		var sk = scene.env.sky.sky_material
		if sk is ShaderMaterial:
			sk.set_shader_parameter("night", step)
		else:
			sk.sky_energy_multiplier = lerpf(1.0, 0.06, step)
			sk.ground_energy_multiplier = lerpf(1.0, 0.06, step)
		if Gfx.full:
			scene.env.glow_intensity = lerpf(0.22, 0.55, step)
			scene.env.glow_bloom = 0.03 * step
			scene.env.glow_hdr_threshold = lerpf(1.5, 1.1, step)
		else:
			# пласкі бійці світла не ловлять: темніє вся картинка
			scene.env.adjustment_enabled = step > 0.0 or scene.day["adj"]
			scene.env.adjustment_brightness = lerpf(1.0, 0.5, step)
			scene.env.adjustment_saturation = lerpf(1.0, 0.6, step)


## Хто несе вогонь: приблизно кожен чотирнадцятий, рівно по всьому загону.
func _torches(b) -> int:
	if b.n == 0 or b.f.gone or not shown(b.f):
		return 0
	var k := clampi(int(ceilf(b.n / (10.0 if b.role == "cav" else 15.0))), 1, 14)
	return k if b.f.active() else mini(k, 2)


func frame_night(alpha: float) -> void:
	var nt: float = smoothstep(0.12, 0.45, sim.night)
	if nt <= 0.0:
		if _flames.visible_instance_count > 0:
			_flames.visible_instance_count = 0
			_sticks.visible_instance_count = 0
			for l in _lamps:
				l.hide()
		return
	_flame_mat.set_shader_parameter("power", nt * (1.0 if Gfx.full else 1.9))
	var dt := get_process_delta_time()
	var soft := 1.0 - exp(-dt * 9.0)
	var k := 0
	var spots: Array = []
	for v in units.vis:
		if v["b"].staff != "":
			continue
		var b = v["b"]
		var m := _torches(b)
		var was: Array = torch_at.get(b, [])
		var h := (3.35 if b.role == "cav" else 2.35) + (0.0 if Gfx.full else 0.55)
		var rt := Vector2(-b.face.y, b.face.x)
		for j in m:
			if k >= TORCH:
				break
			var i := mini(int((j + 0.5) * b.n / m), b.n - 1)
			var p: Vector2 = b.prev[i].lerp(b.pos[i], alpha) + rt * 0.42 + b.face * 0.1
			if j < was.size() and (was[j] as Vector2).distance_squared_to(p) < 64.0:
				p = (was[j] as Vector2).lerp(p, soft)
			if j < was.size():
				was[j] = p
			else:
				was.append(p)
			var at := to3(p, h)
			_flames.set_instance_transform(k, Transform3D(Basis.IDENTITY, at))
			_flames.set_instance_custom_data(k, Color(fmod(k * 0.618, 1.0), 1.0, 0, 0))
			_sticks.set_instance_transform(k, Transform3D(Basis(Vector3(1, 0, 0), 0.12), at - Vector3(0, 0.36, 0)))
			k += 1
			if j % 4 == (1 if m > 1 else 0) or m < 3:
				spots.append([lens.cam.position.distance_squared_to(at), at, k])
		torch_at[b] = was
	_flames.visible_instance_count = k
	_sticks.visible_instance_count = k
	if not Gfx.full:
		return
	# справжнє світло — найближчим до камери
	if spots.size() > LIGHTS:
		spots.sort_custom(func(a, c): return a[0] < c[0])
	while _lamps.size() < mini(LIGHTS, spots.size()):
		var l := OmniLight3D.new()
		l.light_color = Color("#ff9440")
		l.omni_range = 15.0
		l.omni_attenuation = 1.25
		l.light_specular = 0.25
		l.shadow_enabled = false
		add_child(l)
		_lamps.append(l)
	for i in _lamps.size():
		var l: OmniLight3D = _lamps[i]
		l.visible = i < spots.size()
		if l.visible:
			l.position = (spots[i][1] as Vector3) + Vector3(0, 0.6, 0)
			l.light_energy = 3.4 * nt * (0.88 + 0.12 * sin(clock * 9.0 + float(spots[i][2]) * 2.3))


## Залп освітлює стрільців, землю й дим. Уночі — далеко й надовго, удень — коротким теплим відблиском поруч.
const FLASHES := 12
const DAY_FLASH := 11.0       # сонце сильне: щоб спалах було видно вдень, він мусить бути яскравіший
var _boom := Vector4.ZERO

func flash(p: Vector2, power: float) -> void:
	if not Gfx.full:
		return
	var dark: float = clampf(sim.night, 0.0, 1.0)
	var far := lens.cam.position.distance_to(to3(p))
	if far > (400.0 if dark >= 0.25 else 170.0):
		return
	if power >= _boom.w:
		var c := to3(p, 2.2)
		_boom = Vector4(c.x, c.y, c.z, power)
	var l: OmniLight3D = null
	for q in _flash:
		if not q.visible:
			l = q
	if l == null:
		if _flash.size() >= FLASHES:
			return
		l = OmniLight3D.new()
		l.light_color = Color("#ffca8c")
		l.omni_attenuation = 1.0
		l.light_specular = 0.6
		add_child(l)
		_flash.append(l)
	l.show()
	l.omni_range = lerpf(9.0 + 4.0 * power, 14.0 + 10.0 * power, dark)
	l.position = to3(p, lerpf(1.9, 2.6, dark))
	l.light_energy = power * lerpf(DAY_FLASH, 5.0, dark)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, lerpf(0.16, 0.22, dark))
	tw.tween_callback(l.hide)


## Відблиск у диму гасне за ту саму мить.
func frame_flash(delta: float) -> void:
	if _boom.w <= 0.0:
		return
	_boom.w = maxf(0.0, _boom.w - delta * 14.0)
	RenderingServer.global_shader_parameter_set("war_boom", _boom)
