extends Node3D
## Примірочна: як твоя модель із теки models сидить на бійцях. Відкрий сцену tools/fitting.tscn у Godot і натисни F6.
## Ряди: піка, аркебуза, меч, алебарда. Стовпці: стоїть, іде, біжить, стійка, б'є, відбиває.
## Стрілки — покрутити й наблизити, 1…5 — формація, R — перечитати файли. З консолі: --shot=/tmp/a.png --folk=landsknecht --turn=0.5
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
const Own := preload("res://scripts/view/own_model.gd")
const FOLK := ["", "landsknecht", "tercio", "battaglia", "arquebus"]
const KINDS := ["pike", "shot", "sword", "halberd"]
const POSES := [[0.0, 0.0], [1.0, 0.07], [1.0, 0.30], [2.0, 0.0], [3.0, 0.0], [5.0, 0.0]]      # [дія, метрів за тик]
var folk := ""
var turn := 0.4
var dist := 11.0
var clock := 5.0
var mats: Array = []
var bufs: Array = []
var ground: ImageTexture
var cam := Camera3D.new()
var note := Label.new()


func _ready() -> void:
	ground = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RF))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8d9aa3")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	add_child(cam)
	cam.fov = 38
	var ui := CanvasLayer.new()
	ui.add_child(note)
	note.position = Vector2(16, 12)
	add_child(ui)
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): shot = a.trim_prefix("--shot=")
		if a.begins_with("--folk="): folk = a.trim_prefix("--folk=")
		if a.begins_with("--turn="): turn = float(a.trim_prefix("--turn="))
		if a.begins_with("--dist="): dist = float(a.trim_prefix("--dist="))
	_dress()
	if shot != "":
		for i in 6:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()


func _dress() -> void:
	for n in get_children():
		if n is MultiMeshInstance3D:
			n.free()
	mats.clear()
	bufs.clear()
	for r in KINDS.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Sculpt.make(KINDS[r], 0, folk)
		mm.instance_count = POSES.size()
		mm.custom_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 10, 40))
		var parts := ["soldier"] + (["pike3d"] if r == 0 else [])
		for p: String in parts:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/%s.gdshader" % p)
			m.set_shader_parameter("kind", r)
			m.set_shader_parameter("hmap", ground)
			m.set_shader_parameter("tint", Color("#c08a2e"))
			m.set_shader_parameter("mocap", true)
			m.set_shader_parameter("anim", load("res://assets/anim/men.res"))
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			if p == "pike3d":
				var q := mm.duplicate() as MultiMesh
				q.mesh = QuadMesh.new()
				n.multimesh = q
			n.material_override = m
			add_child(n)
			mats.append(m)
			bufs.append([n.multimesh, r])
	var mine: Array = []
	for f in DirAccess.get_files_at("res://models"):
		if f.ends_with(".glb") and Own.worn(f.get_basename()) and f != "mannequin.glb":
			mine.append(f.get_basename())
	note.text = "Формація: %s   (1…5 змінити, стрілки — покрутити й наблизити, R — перечитати)\nТвої моделі: %s" % [folk if folk != "" else "будь-яка", ", ".join(mine) if not mine.is_empty() else "поки нема"]


func _process(dt: float) -> void:
	clock += dt
	RenderingServer.global_shader_parameter_set("war_now", clock)
	RenderingServer.global_shader_parameter_set("war_alpha", 1.0)
	turn += dt * 1.5 * (float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)))
	dist = clampf(dist + dt * 8.0 * (float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))), 3.0, 25.0)
	cam.position = Vector3(0, 1.6 + dist * 0.28, dist)
	cam.look_at(Vector3(0, 0.95, 0))
	for e in bufs:
		var buf := PackedFloat32Array()
		for c in POSES.size():
			var act: float = POSES[c][0]
			if act >= 3.0:
				act += fposmod(clock * 0.6 + c * 0.3, 0.97)
			if act >= 3.0 and act < 4.0 and e[1] == 0:
				act += 1.0
			var ang := PI / 2.0 - turn
			var at := Vector2((c - 2.5) * 1.5, (e[1] - 1.5) * 2.0)
			var step := Vector2.from_angle(ang) * float(POSES[c][1])
			var ph := clock * float(POSES[c][1]) * 45.0
			buf.append_array([at.x, at.x - step.x, 1.0 if act >= 2.0 else 0.0, at.x + step.x, ang, 0.0, ph, 0.0, at.y, at.y - step.y, 1.0 if act >= 2.0 else 0.0, at.y + step.y, ang, act, 0.0, fposmod(0.13 + c * 0.17 + e[1] * 0.07, 1.0)])
		(e[0] as MultiMesh).buffer = buf


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if not k.pressed or k.echo:
		return
	if k.keycode >= KEY_1 and k.keycode < KEY_1 + FOLK.size():
		folk = FOLK[k.keycode - KEY_1]
		_dress()
	elif k.keycode == KEY_R:
		Own.forget()
		Sculpt._cache.clear()
		Sculpt._sliced.clear()
		_dress()
