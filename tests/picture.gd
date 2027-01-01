extends Node
## Полігон для картинки: справжній показ бою, кадр за кадром. Міряє, що на екрані скаче чи блимає, нічого не лагодить.
## godot --headless --fixed-fps 30 --path . res://tests/picture.tscn [-- --battles=pavia,rocroi --from=20 --to=130]
## Камера стоїть, бій веде комп'ютер. Час — екранний.
const SKIP := {"великий прапор": 14.0, "прапор у руках": 1.2, "гармата": 0.8, "почет": 2.2}      # за кадр: прапор — точок екрана, решта — метрів. Більше — вже стрибок
const BLINK := 0.7               # с: зник і вернувся швидше — блимнув
var res := {}                    # "що | стан" → {стрибків, блимань, хвилин, найбільший, де}
var mem := {}
var now := 0.0
var name_of := ""


func _ready() -> void:
	var a := {"battles": "pavia,rocroi,cerignola", "from": "20", "to": "130"}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	for k: String in str(a["battles"]).split(","):
		await run(k, float(a["from"]), float(a["to"]))
	var rows: Array = res.keys()
	rows.sort_custom(func(x, y): return res[x]["jump"] / maxf(0.01, res[x]["min"]) > res[y]["jump"] / maxf(0.01, res[y]["min"]))
	print("%-32s %10s %10s %10s  %s" % ["що | стан", "стрибків", "блимань", "найбільший", "де (на штуку за хвилину)"])
	for k in rows:
		var r: Dictionary = res[k]
		if r["min"] > 0.2:
			print("%-32s %10.2f %10.2f %10.1f  %s" % [k, r["jump"] / r["min"], r["blink"] / r["min"], r["top"], r["at"]])
	get_tree().quit()


func run(k: String, from: float, to: float) -> void:
	seed(3)
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	seed(3)
	m.start(k, 0)
	var v = m.view
	v.sim.ai_sides = [true, true]
	v.begin()
	v.paused = false          # заскочені починають на паузі (Ландріано)
	v.set_process(false)
	v.pump.finish()
	while v.sim.t < from and not v.sim.done:
		v.sim.tick()
		v.sim.events.clear()
	v.units.upload()
	v.lens.target = Vector2.ZERO
	v.lens.dist = 230.0
	v.lens.pitch = 0.9
	v.set_process(true)
	mem.clear()
	name_of = k
	for i in 20: await get_tree().process_frame
	while v.sim.t < to and not v.sim.done:
		await get_tree().process_frame
		now += get_process_delta_time()
		look(v)
	m.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func look(v) -> void:
	var cam: Camera3D = v.lens.cam
	for f in v.sim.forms:
		var how := "тікає" if f.routed else ("б'ється" if f.engaged else "у строю")
		if v.signs._of.has(f.id):
			var n: Node3D = v.signs._of[f.id]["root"]
			var p := cam.unproject_position(n.global_position)
			see("великий прапор", how, "S%d" % f.id, Vector3(p.x, p.y, 0), n.visible, f)
		if v.units.flags.has(f.id) and f.colors.is_empty():
			see("прапор у руках", how, "H%d" % f.id, v.units.flags[f.id].position, v.units.flags[f.id].visible, f)
		for s in f.colors:
			if v.units.standards.has(s):
				var fl: Node3D = v.units.standards[s]
				see("прапор у руках", how if s.flag_s == 0 else "упав", "C%d" % s.get_instance_id(), fl.position, fl.visible, f)
	for b in v.units.guns:
		for i in v.units.guns[b].size():
			var g: Node3D = v.units.guns[b][i]
			see("гармата", "тікає" if b.f.routed else "у строю", "G%d_%d" % [b.get_instance_id(), i], g.position, g.visible, b.f)
	for s in v.sim.crew.staff:
		if s.buf.size() > 11:
			see("почет", "тікає" if s.f.routed else ("б'ється" if s.f.engaged else "у строю"), "P%d" % s.get_instance_id(), Vector3(s.buf[3], 0, s.buf[11]), s.n > 0, s.f)


func see(what: String, how: String, id: String, p: Vector3, on: bool, f) -> void:
	var r: Dictionary = res.get_or_add(what + " | " + how, {"jump": 0.0, "blink": 0.0, "min": 0.0, "top": 0.0, "at": ""})
	var o: Dictionary = mem.get_or_add(id, {"p": p, "on": on, "off": -99.0})
	if on:
		r["min"] += get_process_delta_time() / 60.0
		if o["on"]:
			var d: float = p.distance_to(o["p"])
			if d > SKIP[what]: r["jump"] += 1.0
			if d > r["top"]:
				r["top"] = d
				r["at"] = "%s, %s, %.0f с" % [name_of, f.name, now]
		elif now - o["off"] < BLINK: r["blink"] += 1.0
	elif o["on"]: o["off"] = now
	o["on"] = on
	o["p"] = p
