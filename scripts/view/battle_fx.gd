class_name ViewFx
extends ViewPart

# ---------- Події ----------

func _gain(p: Vector2) -> float:
	return -clampf((lens.cam.position.distance_to(to3(p)) - 40.0) * 0.045, 0.0, 16.0)


func consume() -> void:
	for e in sim.events:
		match e["k"]:
			"dead":
				units.corpse(e["p"], e["role"], e["f"], e["v"], e["who"])
				scars.bleed(e["p"], e["role"])
				if e["role"] == "pike" and randf() < 0.75:
					scars.drop_pike(e["p"], float(e["who"][0]) + randf_range(-0.8, 0.8))
			"volley":
				_fx_volley(e)
			"cannon":
				_fx_cannon(e)
			"clash":
				view.alert.emit(e["p"], player_side, "clash")
				Snd.play("clash", _gain(e["p"]))
				_yell(e["p"], 2.0)
				for i in 6:
					units.puff(to3(e["p"] + Vector2(randf_range(-9, 9), randf_range(-5, 5)), 0.5), 4.0, 3.0, 2)
			"impact":
				_impact(e)
			"scatter":
				Snd.play("panic", _gain(e["p"]) - 4.0)
				view.alert.emit(e["p"], e["side"], "waver")
			"breach":
				_yell(e["p"], 4.0)
				Snd.play("clash", _gain(e["p"]) + 4.0, 0.85)
				for i in 10:
					units.puff(to3(e["p"] + Vector2(randf_range(-4, 4), randf_range(-4, 4)), 0.4), 3.0, 2.0, 2)
				lens.shake = maxf(lens.shake, 0.6 * clampf(1.0 - lens.cam.position.distance_to(to3(e["p"])) / 90.0, 0.0, 1.0))
				view.alert.emit(e["p"], e["side"], "clash")
			"charge":
				Snd.play("neigh", _gain(e["p"]) + 2.0)
				_yell(e["p"], 3.0)
				view.alert.emit(e["p"], e["side"], "clash")
			"horn":
				Snd.play("horn", _gain(e["p"]) + 3.0)
			"surge":
				_yell(e["p"], -2.0 + minf(3.0, float(e["n"]) / 80.0))
				Snd.play("clash", _gain(e["p"]) - 2.0)
			"groan":
				Snd.play("groan", _gain(e["p"]) + minf(4.0, float(e["n"]) * 0.3))
			"rout":
				Snd.play("panic", _gain(e["p"]))
				if e["side"] != player_side:
					Snd.play("cheer", _gain(e["p"]) - 3.0)
				view.alert.emit(e["p"], e["side"], "rout")
			"rally":
				Snd.play("cheer", _gain(e["p"]))
				view.alert.emit(e["p"], e["side"], "rally")
			"fresh":
				Snd.play("horn", _gain(e["p"]) + 3.0)
				Snd.play("cheer", _gain(e["p"]) + 1.0)
				view.alert.emit(e["p"], e["side"], "rally")
			"works":
				scene.draw_works()
			"prisoner":
				units.kneel(e["p"], e["role"], e["f"], e["who"])
			"general":
				Snd.play("panic", _gain(e["p"]) + 3.0)
				view.alert.emit(e["p"], e["side"], "rout")
			"goal":
				Snd.play("cheer", _gain(e["p"]) + 2.0)
				view.alert.emit(e["p"], player_side, "clash")
			"recoil":
				units.recoil(e["b"], e["i"])
			"rear":
				Snd.play("neigh", _gain(e["p"]))
			"ping":
				view.alert.emit(e["p"], e["side"], e["why"])
			"canister":
				_fx_canister(e)
			"breach":
				fort.fell(e["p"], e["w"])
				_fx_blast(e["p"])
				for i in 10:
					units.puff(to3(e["p"] + Vector2(randf_range(-9, 9), randf_range(-6, 6)), 1.0), randf_range(7.0, 12.0), randf_range(6.0, 10.0), 2, randf() * 0.5)
				view.alert.emit(e["p"], e["side"], "clash")
			"crater":
				fort.fell(e["p"], e["w"])
			"chip":
				for i in 3:
					units.puff(to3(e["p"], randf_range(1.0, 4.0)), randf_range(2.0, 4.0), randf_range(1.5, 3.0), 2, randf() * 0.1)
			"blast":
				_fx_blast(e["p"])
			"plow":
				_fx_plow(e)
			"ground", "tree":
				_fx_hit(e)
	sim.events.clear()
	# гул рукопашної й пил з-під копит
	if randf() < 0.02 * sim.contacts.size():
		var ct: Array = sim.contacts.pick_random()
		Snd.play("clash", _gain(ct[0].c) - 4.0)
	for f in sim.forms:
		if f.is_cav() and f.active() and f.moved > 0.5 and (f.gallop or randf() < 0.35):
			var b = f.blocks[0]
			if f.gallop:         # земля двигтить, коли лава скаче повз камеру
				lens.shake = maxf(lens.shake, 0.55 * clampf(b.n / 60.0, 0.3, 1.0) * clampf(1.0 - lens.cam.position.distance_to(to3(f.c)) / 70.0, 0.0, 1.0))
			for i in (4 if f.gallop else 1):
				units.puff(to3(b.pos[randi() % int(b.n)], 0.3), 3.2, 2.6, 2)
			if f.gallop and lens.cam.position.distance_to(to3(f.c)) < 110.0:
				for i in 5:
					units.puff(to3(b.pos[randi() % int(b.n)], 0.15), randf_range(0.10, 0.26), 1.5, 4, randf() * 0.1)


## Маса спинилась об масу: земля летить уздовж усього фронту, камеру підкидає, а крізь ряди котиться поштовх.
func _impact(e: Dictionary) -> void:
	var k: float = e.get("k2", 1.0)
	var horse: bool = e.get("horse", true)
	var far := lens.cam.position.distance_to(to3(e["p"]))
	for i in int((40 if horse else 22) * k) + 6:
		var q: Vector2 = e["p"] + e["side"] * randf_range(-e["w"], e["w"]) - e["dir"] * randf_range(-1.0, 3.0)
		units.puff(to3(q, randf_range(0.2, 1.0)), randf_range(2.0, 4.6) * (1.0 if horse else 0.7), randf_range(1.4, 3.2), 2, randf() * 0.5)
	if far < 140.0:
		for i in int((110 if horse else 30) * k):
			units.puff(to3(e["p"] + e["side"] * randf_range(-e["w"], e["w"]) - e["dir"] * randf_range(-0.5, 3.5), 0.15), randf_range(0.14, 0.36), 1.7, 4, randf() * 0.45)
	for b in [e.get("by"), e.get("to")]:
		if b != null:
			units.jolt(b, k)
	lens.shake = maxf(lens.shake, (1.35 if horse else 0.7) * k * clampf(1.0 - far / 160.0, 0.0, 1.0))
	lens.hit(e["p"], (6.0 if horse else 3.0) * k, 150.0)
	_crash(e["p"], k, horse)


## Удар лави — не один звук, а кілька внапуск: глухий низ, тоді залізо вздовж фронту.
func _crash(p: Vector2, k: float, horse: bool) -> void:
	var g := _gain(p)
	if horse:
		Snd.low("cannon", g - 2.0 + 4.0 * k, 0.45)
	Snd.play("clash", g + 3.0 + 4.0 * k, 0.8)
	for i in (4 if horse else 2):
		get_tree().create_timer(0.07 + i * 0.09 + randf() * 0.04).timeout.connect(func():
			Snd.play("clash", g + 4.0 - i * 1.5, randf_range(0.62, 0.95))
			Snd.low("clash", g + 6.0 - i, 0.5))


var _dropped := -9.0


## Тіло вдарилось об землю: пил і глухе «гуп». Кінь — важче. Далеко від камери — нічого.
func drop(p: Vector2, horse: bool, delay: float) -> void:
	var far := lens.cam.position.distance_to(to3(p))
	if far > 75.0:
		return
	units.puff(to3(p, 0.15), 2.6 if horse else 1.3, 1.6 if horse else 1.0, 2, delay)
	if horse:
		for i in 5:
			units.puff(to3(p, 0.1), randf_range(0.12, 0.28), 1.4, 4, delay)
	if clock - _dropped < (0.05 if horse else 0.12) or far > 45.0:
		return
	_dropped = clock
	get_tree().create_timer(delay).timeout.connect(func():
		Snd.low("clash", _gain(p) + (8.0 if horse else 1.0), 0.42 if horse else 0.6)
		if horse: lens.hit(p, 1.1, 40.0))


var _yelled := -9.0


## Клич натовпу; два загони поруч не кричать в ту саму мить.
func _yell(p: Vector2, loud: float) -> void:
	if clock - _yelled < 0.7:
		return
	_yelled = clock
	Snd.play("shout", _gain(p) + loud)


## Постріл. Поблизу — сухий тріск і поштовх низу в груди; здалеку тріск губиться, лишається глухий гуркіт, і приходить він пізніше за спалах.
const SOUND := 340.0            # м/с

func _bang(n: String, p: Vector2, loud: float, pitch: float) -> void:
	var d := lens.cam.position.distance_to(to3(p))
	var far := clampf((d - 70.0) / 230.0, 0.0, 1.0)
	var big := n == "cannon"
	var g := _gain(p) + loud
	var hear := func():
		Snd.play(n, g - 9.0 * far, pitch)
		if big or n == "salvo" and far > 0.2:
			Snd.low(n, g + (3.0 if big else -1.0) + 7.0 * far, pitch * lerpf(0.62, 0.74, far))
	if d < 50.0:
		hear.call()
	else:
		get_tree().create_timer(d / SOUND).timeout.connect(hear)
	if big and far > 0.35:      # відлуння від горбів
		get_tree().create_timer(d / SOUND + randf_range(0.55, 0.85)).timeout.connect(func(): Snd.low(n, g - 4.0 + 5.0 * far, pitch * 0.5))


## Ядро врізалось у стрій: борозна землі туди, куди летіло, а люди обабіч сахаються від неї.
func _fx_plow(e: Dictionary) -> void:
	var b = e["b"]
	var p: Vector2 = e["p"]
	var dir: Vector2 = e["dir"]
	units.blow(b, p, dir)
	var far := lens.cam.position.distance_to(to3(p))
	if far > 260.0:
		return
	for i in 6:
		units.puff(to3(p + dir * i * 0.9, 0.25), randf_range(0.6, 1.2), randf_range(0.7, 1.2), 6, i * 0.02)
	for i in 3:
		units.puff(to3(p + dir * i * 2.0, 0.6), randf_range(1.8, 3.0), randf_range(1.8, 3.0), 2, i * 0.03)
	if far < 110.0:
		for i in 14:
			units.puff(to3(p + dir * randf() * 5.0, 0.3), randf_range(0.08, 0.24), 1.5, 4, i * 0.008)
	lens.hit(p, 1.8, 90.0)
	Snd.low("clash", _gain(p) + 7.0, 0.5)


## Кулі й ядра, що зараз у повітрі: короткі риски за рухом.
var _shot_mesh := ImmediateMesh.new()
var _shot_node: MeshInstance3D
var _balls: Array = []


func frame_shots() -> void:
	if _shot_node == null:
		_shot_node = MeshInstance3D.new()
		_shot_node.mesh = _shot_mesh
		_shot_node.material_override = _flat_mat()
		_shot_node.custom_aabb = AABB(Vector3(-460, -20, -460), Vector3(920, 80, 920))
		add_child(_shot_node)
	_shot_mesh.clear_surfaces()
	var s: PackedFloat32Array = sim.nat.shots_buffer() if not film.replaying else film.rec.shots(film.r_tick)
	var used := 0
	var lead: float = view._acc - sim.TICK
	if not s.is_empty():
		_shot_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, s.size(), 7):
		var v := Vector3(s[i + 3], s[i + 4], s[i + 5])
		var p := Vector3(s[i], s[i + 1], s[i + 2]) + Vector3(0, _roll(Vector2(s[i], s[i + 2])), 0) + v * lead
		if s[i + 6] == 1.0:
			if used >= _balls.size():
				var ball := MeshInstance3D.new()
				var sp := SphereMesh.new()
				sp.radius = 0.17
				sp.height = 0.34
				sp.material = _mat("#1c1a18")
				ball.mesh = sp
				add_child(ball)
				_balls.append(ball)
			_balls[used].position = p
			_balls[used].show()
			used += 1
		var tail := p - v.normalized() * (3.2 if s[i + 6] == 1.0 else 2.2)
		var w := (lens.cam.position - p).cross(v).normalized() * maxf(0.02, lens.cam.position.distance_to(p) * 0.0007)
		# куля біля самої камери розтягується на пів екрана білою дошкою: зблизька слід тане
		var c := Color(1.0, 0.93, 0.75, 0.55 * smoothstep(5.0, 18.0, lens.cam.position.distance_to(p)))
		if s[i + 6] != 1.0 and v.length_squared() < 95.0 * 95.0:          # арбалетний болт: темний, видно, як летить
			c = Color(0.16, 0.11, 0.07, 0.9 * smoothstep(5.0, 18.0, lens.cam.position.distance_to(p)))
			tail = p - v.normalized() * 1.5
		for q in [[p - w, c], [p + w, c], [tail, Color(c, 0.0)]]:
			_shot_mesh.surface_set_color(q[1])
			_shot_mesh.surface_add_vertex(q[0])
	if not s.is_empty():
		_shot_mesh.surface_end()
	for i in range(used, _balls.size()):
		_balls[i].hide()


## Куди влучило повз людей: фонтанчик землі або тріски.
func _fx_hit(e: Dictionary) -> void:
	var p: Vector3 = e["p"]
	if e["kind"] == 1 and e["k"] == "tree":
		for i in 3:
			units.puff(p + Vector3(randf_range(-0.6, 0.6), 0.3 + i * 0.7, randf_range(-0.6, 0.6)), 2.4, 2.4, 2, i * 0.04)
	elif e["kind"] == 1:        # ядро: стовп землі, грудки врізнобіч і пил, що сповзає за вітром
		for i in 7:
			units.puff(p + Vector3(randf_range(-0.3, 0.3), 0.2, randf_range(-0.3, 0.3)), randf_range(0.7, 1.5), randf_range(0.9, 1.5), 6)
		for i in 14:
			units.puff(p + Vector3(0, 0.2, 0), randf_range(0.10, 0.30), 1.6, 4)
		for i in 3:
			units.puff(p + Vector3(randf_range(-0.8, 0.8), 0.4, randf_range(-0.8, 0.8)), randf_range(2.0, 3.4), randf_range(2.6, 4.2), 2)
	elif randf() < 0.35:
		units.puff(p + Vector3(0, 0.15, 0), 0.8, 1.1, 2)


func _fx_volley(e: Dictionary) -> void:
	var b = e["b"]
	var dir: Vector2 = e["dir"]
	var salvo: bool = e["salvo"]
	for v in units.vis:
		if v["b"] == b:
			v["mats"][1].set_shader_parameter("shot_t", clock)
			break
	var fw: Vector2 = b.face
	var rt := Vector2(-fw.y, fw.x)
	if b.xbow or b.dart:          # ні спалаху, ні диму: лише тятиви, а болти малює frame_shots
		_bang("bow", b.c, 0.0, 1.0)
		return
	_bang("salvo" if salvo else "shot", b.c, 0.0, 1.0)
	# широкий ряд світиться весь, а не посередині
	var lamps := clampi(int(b.hw / 7.0), 1, 3) if salvo else 1
	for i in lamps:
		night.flash(b.c + dir * (b.hd + 1.0) + rt * b.hw * ((i * 2.0 + 1.0) / lamps - 1.0 if lamps > 1 else randf_range(-0.6, 0.6)), 1.6 if salvo else 0.8)
	var cnt := mini(int(e["count"]), 40)
	var who: Array = e["who"]
	for i in cnt:
		# спалах — у того, хто справді стріляв
		var m: int = who[randi() % who.size()] if cnt < who.size() else who[i]
		var p: Vector2 = b.pos[m] + dir * 1.3 if m < b.n else b.c + rt * randf_range(-b.hw, b.hw) + fw * b.hd
		var dl := randf() * (0.12 if salvo else 0.22)
		var up := 2.5 if b.pistol else 1.75
		units.puff(to3(p, up), 0.9, 0.09, 1, dl)
		if i % 3 < 2:
			units.puff(to3(p + dir * randf_range(0.4, 3.2), up - 0.35), randf_range(2.6, 4.6), randf_range(12.0, 24.0) * (1.2 if salvo else 1.0), 0, dl)
	# по хвилі над рядом лишається пелена: залп за залпом вона густішає й поволі сповзає за вітром
	for i in cnt / 9 + 1:
		units.puff(to3(b.c + rt * randf_range(-b.hw, b.hw) + fw * (b.hd + randf_range(0.5, 5.0)), 1.2), randf_range(7.0, 11.0), randf_range(34.0, 62.0), 5, 0.6 + randf())


## Язик полум'я з дула: від широкого до гострого, кінчик гасне першим.
func _tongue(p: Vector2, dir: Vector2, k: float) -> void:
	for i in 5:
		units.puff(to3(p + dir * (0.9 + i * 0.75) * k, 1.5 + i * 0.07), (3.0 - i * 0.42) * k, 0.17 - i * 0.018, 1)


func _fx_cannon(e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	var to: Vector2 = e["to"]
	var dir := (to - p).normalized()
	var k := 0.55 if e["light"] else 1.0
	night.flash(p + dir * 2.4, 2.4 * k)
	_bang("cannon", p, 0.0 if k == 1.0 else -5.0, 1.0 if k == 1.0 else 1.4)
	_tongue(p, dir, k)
	for i in int(9 * k) + 2:
		units.puff(to3(p + dir * (1.0 + i * 1.1) + Vector2(randf() - 0.5, randf() - 0.5) * 2.0, 1.5 + randf()), randf_range(4.5, 7.5) * k, randf_range(10, 20), 0, i * 0.02)
	lens.shake = maxf(lens.shake, 0.25 * k * clampf(1.0 - lens.cam.position.distance_to(to3(p)) / 120.0, 0.0, 1.0))
	if e.has("real"):
		return              # ядро летить саме, його малює frame_shots
	# ядро: летить і підстрибує, здіймаючи землю
	var ball := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.22 * k + 0.06
	sp.height = sp.radius * 2.0
	sp.material = _mat("#1c1a18")
	ball.mesh = sp
	add_child(ball)
	var L := p.distance_to(to)
	var tw := create_tween()
	tw.tween_method(func(u: float): ball.position = to3(p.lerp(to, u), 0.5 + 2.6 * absf(cos(u * PI * 1.5)) * (1.0 - u)), 0.0, 1.0, L / 260.0)
	tw.tween_callback(ball.queue_free)
	for i in 3:
		units.puff(to3(p.lerp(to, 0.7 + i * 0.13), 0.4), 2.6 * k, 2.2, 2, L / 260.0 * (0.7 + i * 0.13))


func _fx_canister(e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	var dir: Vector2 = e["dir"]
	var k := 0.55 if e["light"] else 1.0
	night.flash(p + dir * 2.4, 2.4 * k)
	_bang("cannon", p, -5.0 if e["light"] else 0.0, 1.2)
	_tongue(p, dir, k * 1.2)
	for i in int(12 * k) + 3:
		units.puff(to3(p + dir.rotated(randf_range(-0.35, 0.35)) * randf_range(1.0, 13.0), 1.2 + randf()), randf_range(4.0, 7.0) * k, randf_range(9, 17), 0, i * 0.015)


var _mood := ""          # яка музика пасує зараз і відколи
var _mood_t := 0.0

## Музика за ходом бою: розстановка, марш, сутичка. Міняється не частіше ніж раз на 20 секунд, а до сутички — одразу.
func _tune(delta: float) -> void:
	_mood_t += delta
	if sim.done:
		Snd.music("")          # далі — звук перемоги чи поразки
		_mood = ""
		return
	var want := "field"
	if not sim.phase.deploying:
		var hot := 0
		var all := 0
		for f in sim.forms:
			if f.active() and not f.is_gen:
				all += 1
				hot += 1 if f.engaged else 0
		want = "fight" if hot * 4 >= all and hot > 1 else "march"
	if want != _mood and (_mood in ["", "field"] or want == "fight" or _mood_t > 20.0):
		_mood = want
		_mood_t = 0.0
	Snd.music(_mood)


## Фон: барабани на марші, гул натовпу поблизу рукопашної.
func ambience(delta: float) -> void:
	var quiet: bool = view.paused or sim.done
	var drums := -60.0
	var roar := -60.0
	var hum := -60.0
	var ride := -60.0
	var trot := -60.0
	var feet := -60.0
	if not quiet:
		for f in sim.forms:
			if not f.active():
				continue
			var g := _gain(f.c)
			if f.moved > 0.4 and not f.is_cav() and not f.engaged and f.blocks.size() > 1:
				drums = maxf(drums, -13.0 + g * 0.8)
			if f.moved > 0.4 and not f.is_cav() and not f.engaged:
				feet = maxf(feet, -12.0 + g * 1.2)
			if not f.is_cav() and not f.is_guns():
				hum = maxf(hum, -17.0 + g * 1.3 + (3.0 if f.engaged else 0.0))
			elif f.is_cav() and f.moved > 0.4:
				if f.run:
					ride = maxf(ride, -6.0 + g * 0.9)
				else:
					trot = maxf(trot, -11.0 + g * 0.9)
			if f.engaged:
				roar = maxf(roar, -11.0 + g)
		if sim.phase.deploying:
			drums = maxf(drums, -21.0)
	_tune(delta)
	Snd.loop("drums", drums - (7.0 if Snd.has_music() else 0.0), delta)
	Snd.loop("melee", roar, delta)
	Snd.loop("crowd", hum, delta)
	Snd.loop("hooves", ride, delta)
	Snd.loop("trot", trot, delta)
	Snd.loop("march", feet, delta)
	Snd.loop("rain", -60.0 if quiet or sim.rain < 0.05 else -26.0 + 14.0 * sim.rain, delta)
	Snd.loop("field", -60.0 if view.paused else -20.0, delta)


func _fx_blast(p: Vector2) -> void:
	Snd.play("cannon", 4.0, 0.55)
	Snd.play("cannon", 2.0, 0.8)
	lens.shake = 1.5
	for i in 6:
		units.puff(to3(p + Vector2(randf_range(-4, 4), randf_range(-4, 4)), 2.0 + i), 14.0, 0.25 + i * 0.04, 1, i * 0.03)
	for i in 60:
		var a := randf() * TAU
		units.puff(to3(p + Vector2(cos(a), sin(a)) * randf() * 11.0, randf() * 18.0), randf_range(9, 18), randf_range(12, 26), 3 if i % 3 else 0, randf() * 0.5)
	var l := OmniLight3D.new()
	l.light_color = Color("#ffb45a")
	l.light_energy = 14.0
	l.omni_range = 110.0
	l.position = to3(p, 9.0)
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 1.3)
	tw.tween_callback(l.queue_free)
