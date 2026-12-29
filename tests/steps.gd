extends "res://tests/bones.gd"
## Стенд ходи: люди йдуть рівно, з різною швидкістю в різні боки, а сцена міряє, скільки їде ступня, що стоїть на землі.
## xvfb-run godot --path . --fixed-fps 20 res://tests/steps.tscn. Добре — до 20 % від одного метра на секунду; у дужках — частка часу з опорою.
func _ready():
	seed(5)
	var m = load("res://scenes/main.tscn").instantiate(); add_child(m); await get_tree().process_frame
	for i in 3: await get_tree().process_frame
	m.start("marignano", 0); for i in 3: await get_tree().process_frame
	get_viewport().disable_3d = true; m.process_mode = Node.PROCESS_MODE_DISABLED
	var src: Shader = load("res://shaders/soldier.gdshader"); var sh := _shader(src.code)
	var SP := [0.3, 0.6, 1.0, 1.5, 2.0, 3.0, 4.2, 4.8, 5.4, 6.0, 7.0, 8.5]; var DR := [0.0, 45.0, 90.0, -90.0, 135.0, 180.0]
	var KN := [[0, 0.0, "піка в поході"], [0, 1.0, "піка вниз"], [1, 0.0, "аркебуза"], [2, 0.0, "меч"], [3, 0.0, "алебарда"]]
	var reps := 6; var n: int = SP.size() * DR.size() * reps
	svp = SubViewport.new(); svp.own_world_3d = true; svp.use_hdr_2d = true; svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(svp)
	var cam := Camera3D.new(); svp.add_child(cam); cam.current = true
	var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.background_mode = Environment.BG_COLOR; we.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR; svp.add_child(we)
	svp.size = Vector2i(W, MARKS.size() * KN.size())
	var mms := []
	for q in KN.size():
		var mt := ShaderMaterial.new(); mt.shader = sh; 
		for x in src.get_shader_uniform_list():
			var y = m.view.units.vis[0]["mats"][1].get_shader_parameter(x.name)
			if y != null: mt.set_shader_parameter(x.name, y)
		for x in ["aim", "couch", "fear", "dread", "prayer", "repose", "brace", "loose", "limp", "tossed"]: mt.set_shader_parameter(x, 0.0)
		mt.set_shader_parameter("drill", Vector4()); mt.set_shader_parameter("gaze", Vector2()); mt.set_shader_parameter("duty", 0); mt.set_shader_parameter("shot_t", -99.0)
		mt.set_shader_parameter("mocap", true); mt.set_shader_parameter("kind", KN[q][0]); mt.set_shader_parameter("lowered", KN[q][1]); mt.set_shader_parameter("o_row", float(q * MARKS.size())); mt.set_shader_parameter("o_size", Vector2(svp.size))
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = _mesh(MARKS); mm.instance_count = n; mm.custom_aabb = AABB(Vector3(-900, -90, -900), Vector3(1800, 180, 1800))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mt; mi.ignore_occlusion_culling = true; svp.add_child(mi); mms.append(mm)
	var res := {}; var was := []; was.resize(KN.size())
	var bf := PackedFloat32Array(); bf.resize(n * 16); var Men = load("res://scripts/sim/battle_men.gd")
	var g := PackedFloat32Array(); g.resize(n); var tick := 0
	for fr in 240:
		var al: float = [0.0, 0.5][fr % 2]
		if fr % 2 == 0:
			tick += 1
			for i in n:
				var sp: float = SP[i / (DR.size() * reps)]; var dg: float = DR[(i / reps) % DR.size()]; var rp := i % reps
				var d := Vector2.from_angle(deg_to_rad(dg)) * sp * 0.05
				var dph: float = PI * sp * 0.05 / Men.step_of(sp); if cos(deg_to_rad(dg)) < -0.7: dph = -dph
				g[i] += dph
				var k := roundf(clampf(sp, 0, 1) * 32); var j := i * 16; var p := d * tick
				bf[j] = p.x; bf[j + 8] = p.y; bf[j + 1] = p.x - d.x; bf[j + 9] = p.y - d.y; bf[j + 3] = p.x + d.x; bf[j + 11] = p.y + d.y
				bf[j + 4] = 0.0; bf[j + 12] = 0.0; bf[j + 13] = 0.0; bf[j + 14] = 3.0; bf[j + 15] = 0.13 + 0.12 * rp + 0.0001 * i; bf[j + 5] = 0.0; bf[j + 6] = g[i] + rp; bf[j + 7] = dph + 8.0 * (k + 64.0 * k); bf[j + 2] = 0.0; bf[j + 10] = 0.0
			for mm in mms: mm.buffer = bf
		RenderingServer.global_shader_parameter_set("war_alpha", al)
		await RenderingServer.frame_post_draw
		var im := svp.get_texture().get_image()
		for q in KN.size():
			var now := []
			for i in n:
				var sp: float = SP[i / (DR.size() * reps)]; var dg: float = DR[(i / reps) % DR.size()]
				var p := Vector2.from_angle(deg_to_rad(dg)) * sp * 0.05 * (tick + al)
				var ft := []
				for k in [1, 2]:
					var c := im.get_pixel(i, q * MARKS.size() + k); ft.append((Vector3(c.r, c.g, c.b) - Vector3(0.5, 0.5, 0.5)) * 8.0)
				now.append([p, ft])
				if was[q] != null and fr > 8:
					var o = was[q][i]; var ky := "%d|%s|%s" % [q, sp, dg]; var e: Array = res.get_or_add(ky, [0.0, 0.0, 0, 0])
					e[3] += 1
					var k := 0 if ft[0].y + o[1][0].y < ft[1].y + o[1][1].y else 1
					if ft[k].y < 0.11 and o[1][k].y < 0.11:
						e[0] += (_world(ft[k], p, 0.0) - _world(o[1][k], o[0], 0.0)).length(); e[1] += (p - o[0]).length(); e[2] += 1
			was[q] = now
	for q in KN.size():
		print("", KN[q][2], " — ступня на землі їде, % шляху (частка часу з опорою)")
		print(" м/с   " + "  ".join(DR.map(func(x): return "%9s" % ("%d°" % x))))
		for sp in SP: print("%5.1f  " % sp + "  ".join(DR.map(func(x): var e = res["%d|%s|%s" % [q, sp, x]]; return "%4.0f (%2.0f)" % [100 * e[0] / maxf(e[1], .001), 100.0 * e[2] / e[3]])))
	get_tree().quit()
