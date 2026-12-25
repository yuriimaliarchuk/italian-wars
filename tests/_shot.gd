extends Node
# --shots=name:t:dist:pitch:yaw:x:y,...
func _ready():
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	var spec := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): spec = a.trim_prefix("--shots=")
	await get_tree().process_frame
	if m.view == null:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--tab="): m.get_node("%Menu").open_tab(a.trim_prefix("--tab="))
		for i in 6: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/menu.png"); get_tree().quit(); return
	var v = m.view
	v.sim.ai_sides = [true, true]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pick="):          # --pick=2: вибрати загін за номером
			v.hand.selected = [v.sim.forms[int(a.trim_prefix("--pick="))]]
	v.set_process(false)
	if "--works" in OS.get_cmdline_user_args():
		for f in v.hand.my_forms():
			v.sim.land.cycle_work(f)
		v.changed.emit()
	if not "--deploy" in OS.get_cmdline_user_args():
		v.begin()
	if "--charge" in OS.get_cmdline_user_args():
		v.sim.ai_sides = [false, false]
		var cavf = v.sim.forms.filter(func(f): return f.is_cav() and f.side == 1)[0]
		v.sim.forms[0].free = false
		cavf.c = v.sim.forms[0].c + Vector2(0, -90); cavf.blocks[0].snap()
		v.sim.order_attack(cavf, v.sim.forms[0], true)
	if "--gallop" in OS.get_cmdline_user_args():         # чардж у бік стрільцям, як за правою кнопкою гравця
		v.sim.ai_sides = [false, false]
		var hc = v.hand.my_forms().filter(func(f): return f.is_cav())[0]
		var vic = v.sim.forms.filter(func(f): return f.side == 1 and not f.is_cav())[0]
		hc.c = vic.c + Vector2(110, 0); hc.face = Vector2(-1, 0)
		for b in hc.blocks: b.face = hc.face; b.snap()
		v.sim.order_attack(hc, vic, false); hc.run = false
		v.hand.selected = [hc]
	if "--split" in OS.get_cmdline_user_args():
		v.sim.ai_sides = [false, true]
		var br = v.hand.my_forms()[0]
		v.hand.select_part(br.orig[4]); v.hand.select_part(br.orig[2], true); v.hand.commit()
		v.sim.order_move(v.hand.selected[0], br.c + Vector2(45, -30), Vector2(-0.3, -1))
		v.sim.order_move(v.hand.selected[1], br.c + Vector2(62, 5), Vector2(0, -1))
	if "--mark" in OS.get_cmdline_user_args():
		v.sim.ai_sides = [false, false]
		var cv = v.hand.my_forms().filter(func(f): return f.is_cav())[0]
		var tr = v.sim.forms.filter(func(f): return f.side == 1 and f.blocks.size() > 1)[0]
		cv.c = tr.c + Vector2(-20, 75); cv.blocks[0].snap()
		v.hand.selected = [cv]
		v.sim.order_attack(cv, tr, true, tr.blocks[1])
	if "--caracole" in OS.get_cmdline_user_args():
		v.sim.ai_sides = [false, false]
		var cv2 = v.hand.my_forms().filter(func(f): return f.is_cav())[0]
		var tr2 = v.sim.forms.filter(func(f): return f.side == 1 and f.blocks.size() > 1)[0]
		tr2.fire = false
		cv2.c = tr2.c + Vector2(0, 55); cv2.blocks[0].snap()
		v.hand.selected = [cv2]
		v.sim.order_attack(cv2, tr2, false)
	if "--ghost" in OS.get_cmdline_user_args():
		v.sim.ai_sides = [false, false]
		v.hand.selected = [v.hand.my_forms()[0]]
		v.sim.order_wide(v.hand.selected[0], 1.4)
		v.sim.order_move(v.hand.selected[0], v.hand.selected[0].c + Vector2(20, -38), Vector2(0.2, -1))
	for s in spec.split(","):
		var q := s.split(":")
		while v.sim.t < float(q[1]) and not v.sim.done:
			v.sim.tick(); v.clock += v.sim.TICK
			v.fx.consume()
		if "--kneel" in OS.get_cmdline_user_args():
			for i in 12:
				v.units.kneel(Vector2(i * 1.3 - 7, 100 + (i % 3) * 1.4), ["cav", "pike", "shot"][i % 3], v.sim.forms[i % 5].id)
			v.clock += 3.0
		v.units.upload()
		v.lens.dist = float(q[2]); v.lens.pitch = float(q[3]); v.lens.yaw += float(q[4])
		if q.size() > 5 and q[5] == "gen":
			v.lens.target = v.sim.land.general_of(0).c; v.hand.selected = [v.sim.land.general_of(0)]; v.changed.emit()
		elif q.size() > 5 and q[5] == "guns":
			v.lens.target = v.sim.forms.filter(func(f): return f.is_guns())[0].c
		elif q.size() > 5 and q[5] in ["cav", "sword", "pike"]:
			# сутичка, де є такий рід військ
			for ct in v.sim.contacts:
				if ct[0].role == q[5] or ct[1].role == q[5]:
					var best := INF
					for i in ct[0].n:
						for j in range(0, ct[1].n, 3):
							var dd: float = ct[0].pos[i].distance_squared_to(ct[1].pos[j])
							if dd < best:
								best = dd
								v.lens.target = (ct[0].pos[i] + ct[1].pos[j]) / 2.0
		elif q.size() > 6: v.lens.target = Vector2(float(q[5]), float(q[6]))
		elif q.size() > 5:
			v.lens.target = v.sim.forms[int(q[5])].c
		if "--tip" in OS.get_cmdline_user_args():
			v.hand.selected = [v.hand.my_forms()[0]]; v.changed.emit()
			await get_tree().process_frame
			var btn = m.find_child("Auto", true, false)
			Input.warp_mouse(btn.get_global_rect().get_center())
			var ev := InputEventMouseMotion.new(); ev.position = btn.get_global_rect().get_center(); ev.global_position = ev.position
			get_viewport().push_input(ev)
			for i in 90: await get_tree().process_frame
		if q.size() > 7:
			v.sim.ai_sides = [false, false]
			v.sim.order_mode(v.sim.forms[int(q[7])], q[8])
			for i in 200: v.sim.tick()
			v.fx.consume(); v.units.upload()
		v._acc = 0.025
		v.paused = true
		v._process(0.0)
		m.get_node("%Hud").refresh()
		if "--mark" in OS.get_cmdline_user_args():
			var tf = v.sim.forms.filter(func(f): return f.side == 1 and f.blocks.size() > 1)[0]
			var ev := InputEventMouseMotion.new()
			ev.position = v.lens.on_screen(tf.blocks[3].c)
			ev.global_position = ev.position
			get_viewport().warp_mouse(ev.position)
			Input.parse_input_event(ev)
			for i in 3: await get_tree().process_frame
			v._process(0.0)
			print("hover ", v.hand.hover.id if v.hand.hover != null else "нема", " чекали ", tf.blocks[3].id)
		m.get_node("%Hud").visible = not "--noui" in OS.get_cmdline_user_args()
		m.get_node("%Hud").get_node("%Help").visible = "--helpwin" in OS.get_cmdline_user_args()
		if v.sim.done: m.get_node("%Hud")._show_result()
		for i in 12: v.units.frame_units(0.5); await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/%s.png" % q[0])
	get_tree().quit()
