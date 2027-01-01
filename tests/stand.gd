extends Node3D
## Стенд бійців: --what=men — усі роди зблизька (спереду й ззаду), --what=face — обличчя, --what=faces — чотирнадцять різних, --what=crowd --n=500 — юрба й ціна кадру.
## --out=/tmp/a.png — знімок і вихід; --lod=0…3 — котра докладність.
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
const KINDS := {"pike": 0, "shot": 1, "sword": 2, "halberd": 3, "gendarme": 5, "reiter": 6, "stradiot@reiter": 5, "carbine@reiter": 6, "ginete@reiter": 5, "lancer@reiter": 5, "croat@reiter": 6, "bow@shot": 1, "cuirass@reiter": 6, "swede@reiter": 6, "dopp@halberd": 3, "led@reiter": 6}
var a := {"what": "men", "n": "500", "lod": "0", "out": "", "tint": "#a8262c", "side": "#2c4a86"}
var hm: ImageTexture


func men(name: String, spots: Array, tint: Color) -> void:
	var buf := PackedFloat32Array()
	for s: Array in spots:          # x, z, куди дивиться, вдача, ряд
		buf.append_array(PackedFloat32Array([s[0], s[0], 1, s[0], s[2], 0, 0, 0, s[1], s[1], 1, s[1], s[2], 0.0, s[4], s[3]]))
	var kind: int = KINDS[name]
	for part in (["soldier", "pike3d"] if name == "pike" else ["soldier"]):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % part)
		for k: String in {"kind": 0, "hmap": 0, "tint": 0, "side_c": 0, "horse_anim": 0, "anim": 0, "mocap": 0}:
			m.set_shader_parameter(k, {"kind": kind, "hmap": hm, "tint": tint, "side_c": Color(a["side"]), "horse_anim": load("res://assets/anim/horse.res"), "anim": load("res://assets/anim/men.res"), "mocap": true}[k])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Sculpt.make(name, int(a["lod"])) if part == "soldier" else QuadMesh.new()
		mm.instance_count = spots.size()
		mm.buffer = buf
		mm.custom_aabb = AABB(Vector3(-200, -10, -200), Vector3(400, 40, 400))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # тінь, як і в грі, кидає груба модель
		add_child(node)
		if part == "soldier":
			var sh: MultiMeshInstance3D = node.duplicate()
			sh.multimesh = mm.duplicate()
			sh.multimesh.mesh = Sculpt.make(name, 3)
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			add_child(sh)


func _ready() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	hm = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RF))
	RenderingServer.global_shader_parameter_set("war_cloth", load("res://scripts/view/gfx.gd").soft(load("res://assets/battle/cloth.png")))
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.72, 0.55, 0)
	sun.light_color = Color("#ffe9cb")
	sun.light_energy = 2.4
	sun.shadow_enabled = a.get("shadow", "1") == "1"
	sun.shadow_bias = 0.10
	sun.shadow_normal_bias = 4.0
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("#6b86a6")
	sky.sky_horizon_color = Color("#c9cdc9")
	sky.ground_bottom_color = Color("#3c3a24")
	sky.ground_horizon_color = Color("#8b8a6a")
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.ssao_enabled = true
	we.environment = e
	add_child(we)
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(300, 300)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#4a4f28")
	g.material_override = gm
	add_child(g)
	var cam := Camera3D.new()
	add_child(cam)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	if a["what"] == "crowd":
		var spots: Array = []
		var n := int(a["n"])
		var w := ceili(sqrt(n * 1.6))
		for i in n:
			spots.append([(i % w - w * 0.5) * 0.95, -(i / w) * 1.05, PI / 2.0, fposmod(i * 0.61803, 1.0), float(i / w)])
		men("pike", spots, Color(a["tint"]))
		cam.fov = 45
		cam.position = Vector3(3.5, 2.5, 5.0)
		cam.look_at(Vector3(-1.5, 1.2, -4.0))
	else:
		var x := -4.6
		for k in ["pike", "shot", "halberd", "sword"] if not a["what"] in ["new", "late"] else []:
			men(k, [[x, 0.0, PI / 2.0, 0.13, 0.0], [x + 0.9, 0.0, PI / 2.0 + 0.5, 0.77, 0.0], [x + 0.45, -1.6, -PI / 2.0 + 0.3, 0.41, 5.0]], Color(a["tint"]))
			x += 2.0
		if not a["what"] in ["light", "new", "late"]: men("gendarme", [[x + 0.8, -0.6, PI / 2.0 + 0.9, 0.3, 0.0]], Color(a["tint"]))
		if a["what"] == "late":
			men("cuirass@reiter", [[x + 1.5, -0.6, PI / 2.0 + 0.9, 0.3, 0.0]], Color(a["tint"]))
			men("swede@reiter", [[x + 4.6, -0.6, PI / 2.0 + 0.9, 0.52, 0.0]], Color(a["tint"]))
			men("led@reiter", [[x + 7.6, -0.6, PI / 2.0 + 0.9, 0.72, 0.0]], Color(a["tint"]))
			men("cuirass@reiter", [[x + 10.2, -0.6, -PI / 2.0 + 0.5, 0.9, 0.0]], Color(a["tint"]))
			men("dopp@halberd", range(7).map(func(i): return [x + 1.0 + i * 1.5, 2.2, PI / 2.0 + 0.2 * sin(i), 0.07 + i * 0.137, 0.0]), Color(a["tint"]))
		elif a["what"] == "new":
			men("ginete@reiter", [[x + 1.5, -0.6, PI / 2.0 + 0.9, 0.3, 0.0]], Color(a["tint"]))
			men("lancer@reiter", [[x + 4.6, -0.6, PI / 2.0 + 0.9, 0.52, 0.0]], Color(a["tint"]))
			men("croat@reiter", [[x + 7.6, -0.6, PI / 2.0 + 0.9, 0.72, 0.0]], Color(a["tint"]))
			men("ginete@reiter", [[x + 10.2, -0.6, -PI / 2.0 + 0.5, 0.3, 0.0]], Color(a["tint"]))
			men("bow@shot", [[x + 3.2, 2.2, PI / 2.0 + 0.4, 0.13, 0.0], [x + 8.2, 2.2, PI / 2.0 - 0.4, 0.57, 0.0]], Color(a["tint"]))
		elif a["what"] == "light":
			men("stradiot@reiter", [[x + 0.8, -0.6, PI / 2.0 + 0.9, 0.3, 0.0]], Color(a["tint"]))
			men("carbine@reiter", [[x + 3.6, -0.6, PI / 2.0 + 0.9, 0.62, 0.0]], Color(a["tint"]))
		else: men("reiter", [[x + 3.6, -0.6, PI / 2.0 + 0.9, 0.62, 0.0]], Color(a["tint"]))
		cam.fov = 34
		cam.position = Vector3(0.6, 1.9, 9.6)
		cam.look_at(Vector3(0.6, 1.05, 0.0))
		if a["what"] == "faces":
			for i in 14:
				men("pike" if i % 2 else "shot", [[20.0 + (i % 7) * 0.62, -float(i / 7) * 0.9, PI / 2.0 + 0.25 * sin(i * 2.0), fmod(0.037 + i * float(a.get("step", "0.0713")), 1.0), 5.0]], Color(a["tint"]))
			cam.fov = 26
			cam.position = Vector3(21.86, 2.35, 5.6)
			cam.look_at(Vector3(21.86, 1.62, 0.0))
			if a.get("at", "") != "":          # упритул до одного: --at=20.62
				cam.fov = 16
				cam.position = Vector3(float(a["at"]) + 0.31, 1.70, 2.4)
				cam.look_at(Vector3(float(a["at"]) + 0.31, 1.66, 0.0))
		elif a["what"] == "face":
			cam.fov = 26
			cam.position = Vector3(-4.0, 1.62, 3.3)
			cam.look_at(Vector3(-4.0, 1.32, 0.0))
		elif a["what"] == "foot":
			cam.fov = 26
			cam.position = Vector3(-0.8 if a.get("at", "") == "" else float(a["at"]), 1.3, 5.6)
			cam.look_at(Vector3(cam.position.x, 0.95, 0.0))
		elif a["what"] in ["horse", "light", "new", "late"]:
			cam.fov = 34
			cam.position = Vector3(5.4, 2.0, 6.2)
			cam.look_at(Vector3(5.4, 1.35, -0.6))
			if a["what"] in ["new", "late"]:
				cam.fov = 40
				cam.position = Vector3(3.0, 2.2, 11.0)
				cam.look_at(Vector3(3.0, 1.2, -0.6))
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if a["out"] != "":
		get_viewport().get_texture().get_image().save_png(a["out"])
		print("STAND готово")
		get_tree().quit()
		return
	# без --out — замір: 200 кадрів без обмеження
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var gpu := 0.0
	for i in 200:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	print("STAND %s ×%s, докладність %s: відеокарта %.2f мс, трикутників %d" % [a["what"], a["n"], a["lod"], gpu / 200.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
