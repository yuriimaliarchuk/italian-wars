extends Node
## Чи не смикаються пози й чи не їдуть ступні. Справжній шейдер бійця пише в картинку, де в кожного голова, руки, ступні й зброя.
## xvfb-run godot --path . --fixed-fps 20 res://tests/bones.tscn -- --battle=pavia --from=20 --till=60
const MARKS := [["голова", 1, Vector3(0, 1.65, 0)], ["ступня Л", 3, Vector3(-0.105, 0.06, 0.02)], ["ступня П", 5, Vector3(0.105, 0.06, 0.02)], ["рука Л", 7, Vector3(0, -0.27, 0)], ["рука П", 9, Vector3(0, -0.27, 0)], ["зброя", 10, Vector3(0, 0.5, 0)], ["груди", 0, Vector3(0, 1.3, 0)]]
## Кінь із вершником: копита 32…35, морда 31, круп 20
const HORSE := [["голова", 1, Vector3(0, 1.65, 0)], ["копито ЛП", 32, Vector3(-0.15, 0.06, 0.53)], ["копито ПП", 33, Vector3(0.15, 0.06, 0.53)], ["копито ЛЗ", 34, Vector3(-0.15, 0.06, -0.70)], ["копито ПЗ", 35, Vector3(0.15, 0.06, -0.70)], ["рука П", 9, Vector3(0, -0.27, 0)], ["зброя", 10, Vector3(0, 0.5, 0)], ["груди", 0, Vector3(0, 1.3, 0)], ["морда", 31, Vector3(0, 1.75, 1.25)], ["круп", 20, Vector3(0, 1.35, -0.6)]]
const LIM := {"голова": 0.10, "ступня Л": 0.20, "ступня П": 0.20, "рука Л": 0.26, "рука П": 0.26, "зброя": 0.34, "груди": 0.09, "копито ЛП": 0.30, "копито ПП": 0.30, "копито ЛЗ": 0.30, "копито ПЗ": 0.30, "морда": 0.16, "круп": 0.10}
const W := 640
var rigs: Array = []
var svp: SubViewport

func _shader(code: String) -> Shader:
	var s := Shader.new()
	code = code.replace("#include \"", "#include \"res://shaders/")
	code = code.replace("render_mode skip_vertex_transform, cull_front;", "render_mode skip_vertex_transform, cull_disabled, unshaded, fog_disabled, depth_test_disabled;")
	code = code.replace("void vertex() {", "varying vec3 o_at;\nuniform float o_row = 0.0;\nuniform vec2 o_size = vec2(640.0, 64.0);\nvoid vertex() {")
	code = code.replace("	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;", "	o_at = vec3(w.x, w.y, w.z);\n	VERTEX = vec3(0.0);\n	POSITION = vec4((vec2(float(INSTANCE_ID), o_row + UV2.y) + COLOR.xy) / o_size * 2.0 - 1.0, 0.5, 1.0);")
	var i := code.find("void fragment() {")
	code = code.substr(0, i) + "void fragment() { ALBEDO = o_at / 8.0 + 0.5; }\n"
	s.code = code
	return s

func _mesh(marks: Array) -> ArrayMesh:
	var a := []; a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array(); var u := PackedVector2Array(); var u2 := PackedVector2Array(); var n := PackedVector3Array(); var c := PackedColorArray()
	for k in marks.size():
		for q in [Vector2(-.5, -.5), Vector2(.5, -.5), Vector2(.5, .5), Vector2(-.5, -.5), Vector2(.5, .5), Vector2(-.5, .5)]:
			v.append(marks[k][2]); u.append(Vector2(marks[k][1], 0)); u2.append(Vector2(0, k)); n.append(Vector3.UP); c.append(Color(q.x + .5, q.y + .5, 1))
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m

func _ready():
	var a := {}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("="); a[kv[0]] = kv[1] if kv.size() > 1 else ""
	seed(5)
	var m = load("res://scenes/main.tscn").instantiate(); add_child(m)
	await get_tree().process_frame
	var v = m.view; var s = v.sim
	get_viewport().disable_3d = true
	v.nature.quality.frozen = true
	s.ai_sides = [true, true]; v.set_process(false); v.begin(); m.get_node("%Hud").process_mode = Node.PROCESS_MODE_DISABLED
	var src: Shader = load("res://shaders/soldier.gdshader"); var sh := _shader(src.code)
	var names: Array = src.get_shader_uniform_list().map(func(x): return x.name)
	var foot := _mesh(MARKS); var ride := _mesh(HORSE); var row := 0
	svp = SubViewport.new(); svp.own_world_3d = true; svp.positional_shadow_atlas_size = 0; svp.use_hdr_2d = true; svp.transparent_bg = false; svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; svp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(svp)
	var cam := Camera3D.new(); svp.add_child(cam); cam.current = true
	var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.background_mode = Environment.BG_COLOR; we.environment.background_color = Color(0.0, 0.0, 0.5); we.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR; svp.add_child(we)
	for o in v.units.vis:
		var b = o["b"]
		if (a.has("gun") != (b.role == "gun")) or (a.has("cav") and b.role != "cav") or (not a.has("cav") and b.role == "cav") or b.n < 12 or b.n > W: continue
		var mt := ShaderMaterial.new(); mt.shader = sh
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = ride if b.role == "cav" else foot; mm.instance_count = b.buf.size() / 16; mm.custom_aabb = AABB(Vector3(-900, -90, -900), Vector3(1800, 180, 1800))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mt; mi.ignore_occlusion_culling = true; svp.add_child(mi)
		rigs.append({"o": o, "b": b, "mt": mt, "mm": mm, "row": row, "was": {}, "marks": HORSE if b.role == "cav" else MARKS}); row += rigs[-1]["marks"].size()
	svp.size = Vector2i(W, row)
	for r in rigs: r["mt"].set_shader_parameter("o_row", float(r["row"])); r["mt"].set_shader_parameter("o_size", Vector2(W, row))
	while s.t < float(a.get("from", "10")): s.tick(); v.clock += 0.1; v.fx.consume()
	var acc := 0.0; var fr := 0; var snaps := {}; var tot := {}; var ex := {}; var slide := {}; var time := 0.0
	while s.t < float(a.get("till", "40")) and not s.done:
		v.clock += 0.05; acc += 0.025
		while acc >= 0.0499: acc -= 0.05; s.tick(); v.fx.consume()
		var al := clampf(acc / 0.05, 0.0, 1.0)
		for r in rigs: r["o"]["lod"] = 2
		v.units.upload()
		for r in rigs: r["o"]["lod"] = 2
		v.units.frame_units(al)
		v.nature.frame_nature(v.lens.cam, v.lens.target, v.lens.dist, v.clock)
		for r in rigs:
			if r["b"].n == 0: r["mm"].visible_instance_count = 0; continue
			r["mm"].buffer = r["b"].buf; r["mm"].visible_instance_count = r["b"].n
			for k in names:
				var x = r["o"]["mats"][1].get_shader_parameter(k)
				if x != null: r["mt"].set_shader_parameter(k, x)
		await RenderingServer.frame_post_draw
		var im := svp.get_texture().get_image()
		fr += 1
		for r in rigs:
			var b = r["b"]; var M: Array = r["marks"]; var w: Dictionary = r["was"]; var now := {}; var bf: PackedFloat32Array = b.buf
			time += b.n * 0.05
			for i in b.n:
				var pts := []
				for k in M.size():
					var c := im.get_pixel(i, r["row"] + k); pts.append((Vector3(c.r, c.g, c.b) - Vector3(0.5, 0.5, 0.5)) * 8.0)
				var j: int = i * 16
				var p0 := Vector2(bf[j + 1], bf[j + 9]); var p1 := Vector2(bf[j], bf[j + 8]); var p2 := Vector2(bf[j + 3], bf[j + 11])
				var p := p0 * 0.5 * (1 - al) * (1 - al) + p1 * (0.5 + al - al * al) + p2 * 0.5 * al * al
				var ang: float = lerpf(bf[j + 4], bf[j + 12], al); var act: float = bf[j + 13]
				var u: int = int(bf[j + 15] * 1e7); var o = w.get(u)
				if a.has("dbg") and str(u) in a["dbg"].split(",") and s.t >= float(a.get("dt", "0")):
					print("BN дбг %d т %.2f/%.1f шв %.2f/%.2f кут %.2f дія %.2f хода %.2f %s" % [u, s.t, al, (p1 - p0).length() * 20, (p2 - p1).length() * 20, ang, act, bf[j + 7], " ".join(range(M.size()).map(func(k): return M[k][0] + str(pts[k].snapped(Vector3(.01, .01, .01)))))])
				# крок за кадр кожної точки відносно тіла; ривок — коли він куди більший за сусідні
				var step := PackedFloat32Array(); step.resize(M.size())
				var rec := {"p": pts, "at": p, "ang": ang, "act": act, "d": step, "d0": null, "act0": act}
				if o != null:
					for k in M.size(): step[k] = (pts[k] - o["p"][k]).length()
					rec["d0"] = o["d"]; rec["act0"] = o["act"]; rec["fr"] = fr
					if o["d0"] != null and fr > 6:
						for k in M.size():
							var mid: float = o["d"][k]; var lim: float = LIM[M[k][0]]
							if mid > lim and mid > 2.6 * maxf(step[k], o["d0"][k]) :
								var why := "%s %s %d→%d" % [M[k][0], b.role + ("/" + b.staff if b.staff != "" else ""), int(o["act0"] + 0.004), int(o["act"] + 0.004)]
								snaps[why] = snaps.get(why, 0) + 1; tot[M[k][0]] = tot.get(M[k][0], 0) + 1
								if not ex.has(why): ex[why] = "t %.1f u %d: %.2f, %.2f, %.2f м; дія %.2f→%.2f" % [s.t, u, o["d0"][k], mid, step[k], o["act0"], o["act"]]
					# ступня опори: нижча з двох
					var go: Vector2 = p - o["at"]; var sp := go.length() * 40.0
					if b.role == "cav":
						# у коня опора — кожне копито, що лишилось на землі
						for k in range(1, 5):
							if sp > 0.5 and int(act + 0.004) in [0, 1, 2] and pts[k].y < 0.10 and o["p"][k].y < 0.10:
								var fwd := go.normalized().dot(Vector2.from_angle(ang)); var spin: float = absf(angle_difference(o["ang"], ang)) * 40.0
								var bin := "кінь %s%s" % ["до 1 м/с" if sp < 1 else ("крок" if sp < 2 else ("рись" if sp < 5.5 else ("легкий галоп" if sp < 9 else "галоп"))), ", крутиться" if spin > 0.5 else (", боком" if absf(fwd) < 0.8 else (", задом" if fwd < 0 else ""))]
								var e: Array = slide.get_or_add(bin, [0.0, 0.0]); e[0] += (_world(pts[k], p, ang) - _world(o["p"][k], o["at"], o["ang"])).length(); e[1] += go.length()
					elif sp > 0.5 and int(act + 0.004) in [0, 1, 2]:
						var k: int = 1 if pts[1].y + o["p"][1].y < pts[2].y + o["p"][2].y else 2
						var f0 := _world(o["p"][k], o["at"], o["ang"]); var f1 := _world(pts[k], p, ang)
						var dirn: float = go.normalized().dot(Vector2.from_angle(ang))
						var bin := "%s %s%s" % [b.f.unit + "/" + b.role, ("" if dirn > 0.8 else ("боком " if dirn > -0.6 else "задом ")), "до 1 м/с" if sp < 1 else ("1–2,5" if sp < 2.5 else ("2,5–4,5" if sp < 4.5 else "біг"))]
						var e: Array = slide.get_or_add(bin, [0.0, 0.0]); e[0] += (f1 - f0).length(); e[1] += go.length()
				now[u] = rec
			r["was"] = now
	print("BN %s %.0f–%.0f с, кадрів %d, бійцесекунд %.0f" % [a.get("battle", ""), float(a.get("from", "10")), s.t, fr, time])
	var ks: Array = snaps.keys(); ks.sort_custom(func(x, y): return snaps[x] > snaps[y])
	print("BN ривків на 1000 бійцесекунд: ", ", ".join(tot.keys().map(func(k): return "%s %.1f" % [k, 1000.0 * tot[k] / time])))
	for k in ks.slice(0, 30): print("BN  %5d  %-30s %s" % [snaps[k], k, ex[k]])
	var sk: Array = slide.keys(); sk.sort()
	for k in sk: print("BN ступня опори їде: %-44s %3.0f%% шляху (%.0f м)" % [k, 100.0 * slide[k][0] / maxf(0.01, slide[k][1]), slide[k][1]])
	get_tree().quit()

func _world(q: Vector3, at: Vector2, ang: float) -> Vector2:
	var f := Vector2.from_angle(ang)
	return at + Vector2(-f.y, f.x) * q.x + f * q.z
