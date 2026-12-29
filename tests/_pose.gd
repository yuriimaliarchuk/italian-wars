extends Node3D
## Студія поз. --what=duel|fall|cav
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
var hm: ImageTexture
var what_n := ""
func mk(kind, name, buf: PackedFloat32Array, sh := "soldier", tint := Color("#a8262c"), nw := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/%s.gdshader" % sh)
	m.set_shader_parameter("kind", kind); m.set_shader_parameter("hmap", hm); m.set_shader_parameter("tint", tint); RenderingServer.global_shader_parameter_set("war_now", nw)
	m.set_shader_parameter("horse_anim", load("res://assets/anim/horse.res")); m.set_shader_parameter("anim", load("res://assets/anim/men.res")); m.set_shader_parameter("mocap", not "--old" in OS.get_cmdline_user_args())
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = Sculpt.make(name, 0)
	mm.instance_count = buf.size() / 16; mm.buffer = buf; mm.custom_aabb = AABB(Vector3(-200, -10, -200), Vector3(400, 40, 400))
	m.set_shader_parameter("lowered", 1.0)
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = m; add_child(n)
	if name == "pike" and sh == "soldier":
		var p := ShaderMaterial.new(); p.shader = load("res://shaders/pike3d.gdshader"); p.set_shader_parameter("hmap", hm); p.set_shader_parameter("lowered", 1.0)
		var pm := MultiMesh.new(); pm.transform_format = MultiMesh.TRANSFORM_3D; pm.use_custom_data = true; pm.mesh = QuadMesh.new(); pm.instance_count = mm.instance_count; pm.buffer = buf; pm.custom_aabb = mm.custom_aabb
		var pn := MultiMeshInstance3D.new(); pn.multimesh = pm; pn.material_override = p; add_child(pn)
	return m
func man(x, z, ang, act, how, s): return PackedFloat32Array([x, x, 1, x, ang, how, 0, 0, z, z, 1, z, ang, act, 0.0, s])
func gait(x, z, ang, act, d, ph, rank := 0.0):
	var v: Vector2 = Vector2.from_angle(ang) * d
	return PackedFloat32Array([x, x - v.x, 1, x + v.x, ang, 0, ph, 8.0 * 65.0 * roundf(clampf(d * 20.0, 0.0, 1.0) * 32.0), z, z - v.y, 1, z + v.y, ang, act, rank, 0.5 if what_n != "sit" else [0.017, 0.033, 0.05, 0.066, 0.082, 0.099][int(absf(x) * 2.0) % 6]])
func fal(x, z, t0, way, s, fw, vx := 0.0): return PackedFloat32Array([t0, 0, way, x, vx, 0.0, s, 0.05, 0, fw, 0, z, 0.66, 0.15, 0.17, 1])
func _ready():
	var im := Image.create(4, 4, false, Image.FORMAT_RF); hm = ImageTexture.create_from_image(im)
	var what := "duel"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--what="): what = a.trim_prefix("--what="); what_n = what
	var l := DirectionalLight3D.new(); l.rotation = Vector3(-0.8, 0.5, 0); l.shadow_enabled = true; add_child(l)
	var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color("#9fb3c2"); e.environment.ambient_light_source = 2; e.environment.ambient_light_color = Color.WHITE; e.environment.ambient_light_energy = 0.6; add_child(e)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(200, 200); var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#74803f"); pm.material = gm; g.mesh = pm; add_child(g)
	var cam := Camera3D.new(); add_child(cam); cam.fov = 40
	var A := PackedFloat32Array(); var B := PackedFloat32Array()
	if what == "duel" or what == "halb":
		var ph := [0.2, 0.42, 0.5, 0.58, 0.75]
		for how in 5:
			for i in 5:
				var x: float = (i - 2) * 3.4; var z: float = (how - 2) * 3.2
				A.append_array(man(x - 0.72, z, 0.0, 3.0 + ph[i], how, 0.5))
				B.append_array(man(x + 0.72, z, PI, 11.4 if how == 4 else 5.0 + clampf((ph[i] - 0.3) * 1.9, 0.01, 0.9), how, 0.52))
		mk(3 if what == "halb" else 2, "halberd" if what == "halb" else "sword", A); mk(2, "sword", B, "soldier", Color("#33489a"))
		cam.position = Vector3(0, 9.5, 17); cam.look_at(Vector3(0, 0.3, 0.6))
	elif what == "act":
		# рядки: стоїть, крок, біг, захист, поранення, збитий; стовпці — час
		for row in 6:
			for i in 8:
				var x: float = (i - 3.5) * 2.0; var z: float = (row - 2.5) * 2.4; var act: float = [0.0, 1.0, 1.0, 5.0, 6.0, 7.0][row]
				if row > 2: act += 0.05 + i * 0.12
				A.append_array(gait(x - 8.4, z, PI / 2, act, [0.0, 0.075, 0.33, 0.0, 0.0, 0.0][row], i * 0.7854))
				B.append_array(gait(x + 8.4, z, PI / 2, act, [0.0, 0.075, 0.33, 0.0, 0.0, 0.0][row], i * 0.7854))
		mk(2, "sword", A); mk(3, "halberd", B, "soldier", Color("#33489a"))
		cam.position = Vector3(0, 9, 19); cam.look_at(Vector3(0, 0.3, 0.3)); cam.fov = 52
	elif what == "gun":
		for row in 4:
			for i in 8: A.append_array(gait((i - 3.5) * 1.8 - 8.0, (row - 1.5) * 2.6, 0.6, [0.0, 0.0, 1.0, 1.0][row], [0.0, 0.0, 0.075, 0.33][row], i * 0.7854, 0.0 if row == 0 else 1.0))
			for i in 8: B.append_array(gait((i - 3.5) * 1.8 + 8.0, (row - 1.5) * 2.6, 0.6, [0.0, 0.0, 1.0, 1.0][row], [0.0, 0.0, 0.075, 0.33][row], i * 0.7854, 0.0 if row == 0 else 1.0))
		var sh := mk(1, "shot", A); sh.set_shader_parameter("aim", 1.0); sh.set_shader_parameter("shot_t", -0.18); mk(0, "pike", B, "soldier", Color("#33489a"))
		cam.position = Vector3(0, 7, 17); cam.look_at(Vector3(0, 0.6, 0.0)); cam.fov = 52
	elif what == "stab":
		# укол алебардою і пікою, стовпці — час
		for i in 8:
			var x: float = (i - 3.5) * 2.4
			var a: PackedFloat32Array = man(x, -2.2, PI / 2 - 0.9, 3.01 + i * 0.13, 2, 0.5); A.append_array(a)
			B.append_array(man(x, 1.4, PI / 2 - 0.9, 4.01 + i * 0.13, 0, 0.5))
		mk(3, "halberd", A); mk(0, "pike", B, "soldier", Color("#33489a"))
		cam.position = Vector3(0, 4.5, 13); cam.look_at(Vector3(0, 0.7, 0.0)); cam.fov = 45
	elif what == "new":
		# рядки: прикладом (алебарда), вартові, пікінер напереваги, стрілець з аркебузою в руках
		for i in 8:
			var x: float = (i - 3.5) * 2.0
			A.append_array(man(x, -4.5, 0.7, 3.01 + i * 0.13, 3, 0.4))
			A.append_array(gait(x, -2.0, 1.2, 0.0, 0.0, 0.0)); A[-1] = 0.3 + i * 0.09; A[-6] = 0.0; A[-14] = 0.0
			B.append_array(gait(x, 0.6, 0.6, 1.0, 0.06, i * 0.7854))
		mk(3, "halberd", A); mk(0, "pike", B, "soldier", Color("#33489a"))
		var C := PackedFloat32Array()
		for i in 8:
			var gg: PackedFloat32Array = gait((i - 3.5) * 2.0, 3.4, 0.9, 1.0 if i < 5 else 0.0, 0.07 if i < 5 else 0.0, i * 1.25, 1.0)
			gg[2] = 1.0; gg[10] = 1.0; C.append_array(gg)
		mk(1, "shot", C)
		cam.position = Vector3(0, 6.5, 13); cam.look_at(Vector3(0, 0.5, 0.0)); cam.fov = 48
	elif what == "sit":
		for i in 12:
			var g3: PackedFloat32Array = gait((i % 6 - 2.5) * 1.9, -1.0 + 2.2 * (i / 6), 0.9, 0.0, 0.0, 0.0); g3[2] = 0.0; g3[10] = 0.0
			var m1 := mk(3, "halberd", g3); m1.set_shader_parameter("repose", 1.0)
		cam.position = Vector3(0, 3.5, 9); cam.look_at(Vector3(0, 0.4, 0)); cam.fov = 46
	elif what == "mood":
		# рядки: тріумф, пригнулись, сидять, прапороносець і дрібні рухи
		var C := PackedFloat32Array(); var F := PackedFloat32Array(); var K := PackedFloat32Array()
		for i in 8:
			var x: float = (i - 3.5) * 1.9
			var q: Array = [[-5.5, 13.0 + 0.1 + i * 0.11], [-2.6, 15.0 + 0.05 + i * 0.12], [0.4, 0.0], [3.4, 0.0]]
			for r in 4:
				var g2: PackedFloat32Array = gait(x, q[r][0], 1.3, q[r][1], 0.0, 0.0); g2[15] = 0.03 + i * 0.12; g2[2] = 0.0; g2[10] = 0.0
				if r == 2: g2[15] = [0.0, 0.017, 0.033, 0.05, 0.066, 0.082, 0.099, 0.115][i]
				if r == 3 and i == 7: F.append_array(g2)
				elif i % 4 == 0: A.append_array(g2)
				elif i % 4 == 1: B.append_array(g2)
				elif i % 4 == 2: C.append_array(g2)
				elif r != 2: K.append_array(g2)
		for m0 in [mk(2, "sword", A), mk(3, "halberd", B, "soldier", Color("#33489a")), mk(1, "shot", C, "soldier", Color("#c08a2e")), mk(0, "pike", K, "soldier", Color("#3a7a4a"))]: m0.set_shader_parameter("repose", 1.0); RenderingServer.global_shader_parameter_set("war_now", 3.3); m0.set_shader_parameter("lowered", 0.0)
		var fm := mk(2, "ensign", F); fm.set_shader_parameter("duty", 2)
		cam.position = Vector3(0, 6.5, 13); cam.look_at(Vector3(0, 0.7, -0.6)); cam.fov = 46
	elif what == "horse":
		# рядки: стоїть, крок, рись, галоп, дибки; стовпці — час
		var only := -1
		for a in OS.get_cmdline_user_args(): if a.begins_with("--row="): only = int(a.trim_prefix("--row="))
		var osp := -1.0      # --sp=7: інша швидкість замість рядкової
		for a in OS.get_cmdline_user_args(): if a.begins_with("--sp="): osp = float(a.trim_prefix("--sp="))
		for row in 5:
			if only >= 0 and row != only: continue
			for i in 8:
				var x: float = (i - 3.5) * 3.1; var z: float = (row - 2) * 3.6; var sp: float = [0.0, 1.6, 4.5, 10.8, 0.0][row] if osp < 0.0 else osp
				var a: PackedFloat32Array = gait(x, z, 0.25, 8.05 + i * 0.12 if row == 4 else (0.0 if row == 0 else 1.0), sp / 20.0, i * 0.7854)
				if row == 0: a[15] = 0.05 + i * 0.121
				if i < 4: A.append_array(a)
				else: B.append_array(a)
		mk(5, "gendarme", A, "soldier", Color("#a8262c"), 14.0); mk(6, "reiter", B, "soldier", Color("#33489a"), 14.0)
		cam.position = Vector3(0, 8, 25); cam.look_at(Vector3(0, 0.4, 0.8)); cam.fov = 36
		if only >= 0: var z := (only - 2) * 3.6; cam.position = Vector3(0, 1.8, z + 19.0); cam.look_at(Vector3(0, 1.2, z)); cam.fov = 22
	elif what == "kick":
		# хвицає; внизу — вершник без коня б'ється пішки
		for i in 8: A.append_array(gait((i - 3.5) * 3.1, -2.0, 0.25, 16.02 + i * 0.12, 0.0, 0.0)); B.append_array(man((i - 3.5) * 3.1, 2.0, 0.4, 3.02 + i * 0.12, i % 4, 0.1 + i * 0.1))
		mk(6, "reiter", A, "soldier", Color("#33489a"), 14.0); mk(2, "afoot@gendarme", B)
		cam.position = Vector3(0, 3.5, 21); cam.look_at(Vector3(0, 0.8, 0)); cam.fov = 30
	elif what == "walk":
		# чи ковзає ступня: --kind=halberd|sword|shot|pike; рядки — швидкості, стовпці — мить за миттю. Біла смужка стоїть на землі: нога, що на опорі, не має від неї відставати
		var kn := "halberd"
		for a in OS.get_cmdline_user_args(): if a.begins_with("--kind="): kn = a.trim_prefix("--kind=")
		var step: Callable = func(sp): return load("res://scripts/sim/battle_men.gd").step_of(sp) if not "--was" in OS.get_cmdline_user_args() else 0.45 + 0.15 * sp
		for row in 5:
			var sp: float = [0.6, 2.0, 4.0, 5.5, 8.0][row]; var z := (row - 2) * 2.7
			for i in 9:
				var go: float = i / 8.0 * step.call(sp)      # за рядок — рівно один крок
				var x0 := (i - 4) * 2.1
				A.append_array(gait(x0 + go - 0.5, z, 0.0, 1.0, sp / 20.0, PI * i / 8.0 + 0.9))
				var w := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.05, 0.02, 1.2); w.mesh = bm; w.position = Vector3(x0, 0.01, z); add_child(w)
		var wm := mk({"pike": 0, "shot": 1, "sword": 2, "halberd": 3}[kn], kn, A); wm.set_shader_parameter("lowered", 0.0); wm.set_shader_parameter("loose", 0.0)
		cam.position = Vector3(0, 8.0, 27); cam.look_at(Vector3(0, 0.6, 0.0)); cam.fov = 32
	elif what == "nag":
		for i in 3: A.append_array(gait((i - 1) * 3.0, 0, [0.0, 0.9, 2.2][i], 0.0, 0.0, 0.0)); A[i * 16 + 15] = [0.5, 0.06, 0.18][i]
		var k := "gendarme" if "--bard" in OS.get_cmdline_user_args() else "reiter"
		mk(6 if k == "reiter" else 5, k, A, "soldier", Color("#a8262c"), 3.0); cam.position = Vector3(0, 2.2, 8.5); cam.look_at(Vector3(0, 1.15, 0)); cam.fov = 40
	elif what == "fall":
		for way in 5:
			for i in 8:
				A.append_array(fal((i - 3.5) * 2.3, (way - 2) * 3.0, 100.0 - i * 0.28, way, [0.05, 0.1, 0.3, 0.02, 0.17][way], 1.0))
		mk(2, "sword", A, "fallen", Color.WHITE, 100.0)
		cam.position = Vector3(0, 10, 17); cam.look_at(Vector3(0, 0.3, 0.6))
	else:
		for k in 3:
			for i in 7:
				A.append_array(fal((i - 3.6) * 3.7, (k - 1) * 5.0, 100.0 - i * 0.24, [0, 6, 7][k], 0.3, 1.0))
		mk(5, "gendarme", A, "fallen", Color.WHITE, 100.0)
		cam.position = Vector3(0, 13, 24); cam.look_at(Vector3(0, 0.6, 0.6))
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/pose_%s.png" % what); get_tree().quit()
