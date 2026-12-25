extends Node
## Стрічка кадрів одного місця бою: --battle=… --t=… --dist= --pitch= --yaw= --at=sword|pike|cav|x:y --n=8 --step=0.1 --out=/tmp/strip
func _ready():
	var a := {}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("="); a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var m = load("res://scenes/main.tscn").instantiate(); add_child(m)
	await get_tree().process_frame
	var v = m.view; v.sim.ai_sides = [true, true]; v.set_process(false); v.begin()
	if a.has("charge"):
		v.sim.ai_sides = [false, false]
		var cf = v.sim.forms.filter(func(f): return f.type == "gendarmes" and f.side == 0)[0]
		var tf = v.sim.forms.filter(func(f): return f.type == "arquebus")[0] if v.sim.forms.any(func(f): return f.type == "arquebus") else v.sim.forms[0]
		if a["charge"] == "gap": cf.c = tf.c + Vector2(0, 75)      # --charge=gap: зняти сам розсип, до удару
		tf.side = 1; tf.fire = false; tf.skirmish = false; tf.stance = "hold"; tf.order = "hold"
		cf.c = tf.c + Vector2(0, 75); cf.face = Vector2(0, -1); cf.blocks[0].snap(); tf.face = Vector2(0, 1); tf.blocks[0].snap(); v.sim.order_attack(cf, tf, true)
		while not cf.engaged and not (a["charge"] == "gap" and tf.blocks.any(func(b): return b.scat > 0.0)): v.sim.tick(); v.clock += 0.1; v.fx.consume()
	m.get_node("%Hud").hide()
	while v.sim.t < float(a.get("t", "45")): v.sim.tick(); v.clock += 0.1; v.fx.consume(); v.scars.frame_scars(0.1, true)
	if a.has("rout"):      # --rout=сторона: перший загін цієї сторони, що б'ється, тікає просто зараз
		for f in v.sim.forms:
			if f.side == int(a["rout"]) and f.engaged and f.active():
				v.lens.target = f.blocks[0].c + f.face * f.blocks[0].hd; v.sim.combat.rout(f); break
		for q in int(float(a.get("after", "1.5")) * 20): v.sim.tick(); v.clock += 0.1; v.fx.consume(); v.scars.frame_scars(0.1, true)
	if a.has("reform"):      # --reform=0.6: кіннота першої сторони стає вужче чи ширше просто зараз
		v.sim.ai_sides = [false, false]
		for f in v.sim.forms: if f.type in ["gendarmes", "reiters"] and f.side == 0: f.set_wide(f.wide * float(a["reform"])); break
		for q in int(float(a.get("after", "0.5")) * 20): v.sim.tick(); v.clock += 0.1; v.fx.consume()
	v.hand.selected = []
	if a.has("volley"):      # --volley: перші аркебузири гравця б'ють залпом трьох рядів, знімаємо за мить до нього
		var sh = v.sim.forms.filter(func(f): return f.type == "arquebus" and f.side == 0)[0]
		v.sim.ai_sides = [false, true]; sh.perks = []; sh.counter = false; sh.skirmish = false; sh.auto = false; sh.alert = false
		v.sim.order_hold(sh)
		var g = sh.blocks[0]
		while v.sim.t < 200.0 and not (g.last_fire > 0.0 and g.fire_t < 1.3 and v.sim.t - g.last_fire > 4.0): v.sim.tick(); v.clock += 0.1; v.fx.consume()
		v.lens.target = g.pos[g.cols / 2]; a["at"] = "rout"
	var at: String = a.get("at", "pike")
	if at == "rout": pass
	elif at.begins_with("unit:"):      # unit:shot:0 — перший загін цього роду на цьому боці
		for f in v.sim.forms:
			if f.side == int(at.split(":")[2]):
				for b in f.blocks:
					if b.role == at.split(":")[1] and b.n > 40: v.lens.target = b.pos[0]
	elif ":" in at: v.lens.target = Vector2(float(at.split(":")[0]), float(at.split(":")[1]))
	else:
		for ct in v.sim.contacts:
			if ct[0].role == at or ct[1].role == at:
				var best := INF
				for i in ct[0].n:
					for j in range(0, ct[1].n, 3):
						var dd: float = ct[0].pos[i].distance_squared_to(ct[1].pos[j])
						if dd < best: best = dd; v.lens.target = (ct[0].pos[i] + ct[1].pos[j]) / 2.0
	v.lens.dist = float(a.get("dist", "9")); v.lens.pitch = float(a.get("pitch", "0.2")); v.lens.yaw = float(a.get("yaw", "0.6"))
	var acc := 0.0
	for k in int(a.get("n", "8")):
		var d := float(a.get("step", "0.1"))
		v.clock += d; acc += d * 0.5
		while acc >= 0.05: acc -= 0.05; v.sim.tick(); v.fx.consume()
		v.scars.frame_scars(d, true); v.units.upload();
		v.units.frame_units(acc / 0.05); v.lens.shake = 0.0; v.lens.place_cam(); v.nature.frame_nature(v.lens.cam, v.lens.target, v.lens.dist, v.clock); v.night.frame_weather()
		await get_tree().process_frame; await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%02d.png" % [a.get("out", "/tmp/strip"), k])
	get_tree().quit()
