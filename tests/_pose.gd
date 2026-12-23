extends Node3D
## Студія поз. --what=duel|fall|cav
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
var hm: ImageTexture
func mk(kind, name, buf: PackedFloat32Array, sh := "soldier", tint := Color("#a8262c"), nw := 0.0):
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/%s.gdshader" % sh)
	m.set_shader_parameter("kind", kind); m.set_shader_parameter("hmap", hm); m.set_shader_parameter("tint", tint); m.set_shader_parameter("now", nw)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = Sculpt.make(name, 0)
	mm.instance_count = buf.size() / 16; mm.buffer = buf; mm.custom_aabb = AABB(Vector3(-200, -10, -200), Vector3(400, 40, 400))
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = m; add_child(n)
func man(x, z, ang, act, how, s): return PackedFloat32Array([x, x, 1, x, ang, how, 0, 0, z, z, 1, z, ang, act, 0.0, s])
func fal(x, z, t0, way, s, fw, vx := 0.0): return PackedFloat32Array([t0, 0, way, x, vx, 0.0, s, 0.05, 0, fw, 0, z, 0.66, 0.15, 0.17, 1])
func _ready():
	var im := Image.create(4, 4, false, Image.FORMAT_RF); hm = ImageTexture.create_from_image(im)
	var what := "duel"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--what="): what = a.trim_prefix("--what=")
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
	elif what == "fall":
		for way in 5:
			for i in 8:
				A.append_array(fal((i - 3.5) * 2.3, (way - 2) * 3.0, 100.0 - i * 0.28, way, 0.1 + way * 0.17, 1.0))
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
