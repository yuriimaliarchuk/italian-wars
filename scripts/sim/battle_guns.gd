class_name WarBattery
extends WarSystem
## Гармати. Кожна живе окремо: стоїть на місці, наводиться, стріляє, відкочується, заряджає.
## Наказ «стріляти туди» гармат не зрушує: обслуга лише повертає ствол. Далеко — кажуть, що не дістають.
## Їдуть вони тільки за прямим наказом іти: спершу чіпляються (PACK_TIME), на місці розгортаються.

const GAP := 8.0          # між гарматами батареї, м
const LAID := 0.03        # наведено: похибка в радіанах


func _pieces(b) -> void:
	if not b.guns.is_empty():
		return
	for i in (4 if b.role == "gun" else 1):
		b.guns.append({"yaw": b.face.angle(), "load": Dice.r.randf_range(0.5, 3.0), "tg": null, "look_t": Dice.r.randf(), "fired": -99.0, "ranged": 0, "at": Vector2.ZERO})


func gun_pos(b, i: int) -> Vector2:
	return b.c + b.face * 1.8 + Vector2(-b.face.y, b.face.x) * (i - (b.guns.size() - 1) / 2.0) * GAP


func _battery(b, dt: float) -> void:
	_pieces(b)
	var f = b.f
	var light: bool = b.role == "lightgun"
	var own: bool = f.is_guns()
	var going: bool = f.pack > 0.0 if own else (f.moved > 0.3 and b.react != "post")
	var ready: bool = f.fire and not going and not b.contact and b.ammo > 0 and (b.react == "" or b.react == "post") and not (own and f.pack_goal > 0.0)
	var lay: float = float(war.B["LAY_LIGHT"] if light else war.B["LAY_GUN"])
	var idle := true
	var busy := false
	var note := ""
	for i in b.guns.size():
		var g: Dictionary = b.guns[i]
		var crew := 0
		for j in range(i, b.n, b.guns.size()):
			crew += 1
		if crew == 0:
			continue
		var work: float = crew * b.guns.size() / float(b.n0)      # меншій обслузі довше
		if not b.contact:
			g["load"] = maxf(0.0, float(g["load"]) - dt * maxf(0.3, work))
		var p := gun_pos(b, i)
		var want: float = b.face.angle()
		if going and own:
			want += PI            # везуть стволом назад
		elif ready:
			g["look_t"] = float(g["look_t"]) - dt
			if float(g["look_t"]) <= 0.0 or g["tg"] == null or g["tg"].n == 0 or not g["tg"].f.active():
				g["look_t"] = Dice.r.randf_range(0.8, 1.4)
				var pick: Array = _gun_target(b, p, g["tg"])
				if pick[0] != g["tg"]:
					g["ranged"] = 0
				g["tg"] = pick[0]
				g["why"] = pick[1]
			g["wall"] = war.fort.mark(b, p, war.fire._range(b)) if war.fort.on and not (f.order == "attack" and f.target != null) else {}
			if not g["wall"].is_empty() and war.fire._clear_line(b, p, p.move_toward(g["wall"]["p"], p.distance_to(g["wall"]["p"]) - 12.0)):
				want = (g["wall"]["p"] - p).angle()      # спершу мур: без пролому піхоті нема куди йти
				idle = false
				note = "б'ють мур"
			else:
				g["wall"] = {}
			if str(g.get("why", "")) != "" and g["wall"].is_empty():
				note = g["why"]
			if g["tg"] != null and g["wall"].is_empty():
				want = (g["tg"].c - p).angle()
				idle = false
		var off := wrapf(want - float(g["yaw"]), -PI, PI)
		var rate := lay * maxf(0.35, work) * (2.5 if going else 1.0) * dt
		g["yaw"] = float(g["yaw"]) + clampf(off, -rate, rate)
		if ready and not g.get("wall", {}).is_empty():
			if absf(off) > LAID:
				busy = true
			elif float(g["load"]) <= 0.0:
				_batter(b, i, g, p, light)
		elif ready and g["tg"] != null:
			if absf(off) > LAID:
				busy = true
			elif float(g["load"]) <= 0.0:
				_one_gun(b, i, g, p, light)
	b.crew_places()
	if own:
		f.gun_note = "розгортають" if f.pack > 0.0 and f.pack_goal == 0.0 else ("чіпляють" if f.pack < 1.0 and f.pack_goal > 0.0 else ("набоїв нема" if b.ammo <= 0 else (note if note != "" and idle else ("наводять" if busy else ("чекають цілі" if idle else "стріляють")))))
		if f.order == "attack" and note != "" and idle:
			war.refuse(f, "ціль " + note if note == "задалеко" else note)


## Ціль однієї гармати: спершу та, на яку вказано. [частина ворога або null, чому вказаної не дістати]
func _gun_target(b, p: Vector2, was) -> Array:
	var f = b.f
	var rng := war.fire._range(b)
	var why := ""
	if f.order == "attack" and f.target != null and f.target.active():
		var best = null
		var bd := INF
		for e in ([f.tpart] if f.tpart != null else f.target.blocks):
			if e.n == 0:
				continue
			var d: float = p.distance_to(e.c)
			if not war.known(f.target):
				why = "не видно"
			elif d > rng:
				why = "задалеко"
			elif not _gun_line(b, p, e):
				why = "свої на лінії вогню"
			elif f.is_guns() or (e.c - p).normalized().dot(b.face) > 0.55:
				d -= minf(20.0, e.depth()) * 3.0 + (12.0 if e == was else 0.0)
				if d < bd:
					bd = d
					best = e
		if best != null:
			return [best, ""]
	var pick = null
	var bs := INF
	for o in war.forms:
		if o.side == f.side or not o.active() or not war.known(o) or p.distance_to(o.c) > rng + o.radius:
			continue
		for e in o.blocks:
			var v: Vector2 = e.c - p
			var l := v.length()
			if e.n == 0 or l > rng or (not f.is_guns() and v.dot(b.face) < l * 0.55):
				continue
			# глибокий стрій вигідніший; довго крутити ствол — ні
			var s: float = l * 0.4 - minf(20.0, e.depth()) * 8.0 + absf(wrapf(v.angle() - b.face.angle(), -PI, PI)) * 40.0
			if e == was:
				s -= 30.0
			if s < bs and _gun_line(b, p, e):
				bs = s
				pick = e
	return [pick, why]


func _gun_line(b, p: Vector2, e) -> bool:
	return war.fire._clear_line(b, p, e.c, e)


func _one_gun(b, i: int, g: Dictionary, from: Vector2, light: bool) -> void:
	var tg = g["tg"]
	war.skirmish._spend(b)
	g["load"] = float(war.B["RELOAD_LIGHT"] if light else war.B["RELOAD_GUN"]) * Dice.r.randf_range(0.9, 1.15) * (1.0 + float(war.B["RELOAD_GUN_RAIN"]) * war.rain)
	g["fired"] = war.t
	b.last_fire = war.t
	# пристрілка: перше ядро навздогад, далі дедалі точніше, доки ціль на місці
	if tg.c.distance_to(g["at"]) > 14.0:
		g["ranged"] = 0
	g["at"] = tg.c
	var miss: float = [1.7, 1.15, 0.8, 0.6][mini(int(g["ranged"]), 3)]
	g["ranged"] = int(g["ranged"]) + 1
	var aim: Vector2 = tg.pos[Dice.r.randi() % int(tg.n)]
	var d := from.distance_to(aim)
	aim += tg.drift * (d / 165.0)
	aim += Vector2(Dice.r.randfn(0.0, 0.6), Dice.r.randfn(0.0, 0.6)) * d * (0.02 + 0.05 * war.smoke_between(from, aim)) * miss
	var dir := (aim - from).normalized()
	war.events.append({"k": "recoil", "b": b, "i": i})
	if b.f.shell == 2 or b.f.shell == 0 and d < float(war.B["CANISTER_LIGHT"] if light else war.B["CANISTER"]):
		war.fire._canister(b, tg, from, dir, d, light)
	else:
		war.fire._ball(b, from, aim, dir, d, light, war.serry.ball(tg))


## Постріл у мур: ціль велика й стоїть, тож пристрілюватись довго не треба.
func _batter(b, i: int, g: Dictionary, from: Vector2, light: bool) -> void:
	war.skirmish._spend(b)
	g["load"] = float(war.B["RELOAD_LIGHT"] if light else war.B["RELOAD_GUN"]) * Dice.r.randf_range(0.9, 1.15) * (1.0 + float(war.B["RELOAD_GUN_RAIN"]) * war.rain)
	g["fired"] = war.t
	var w: Dictionary = g["wall"]
	var aim: Vector2 = w["p"] + Vector2(Dice.r.randf_range(-0.45, 0.45) * float(w["w"]), 0.0)
	war.events.append({"k": "recoil", "b": b, "i": i})
	war.fire._ball(b, from, aim, (aim - from).normalized(), from.distance_to(aim), light, 1.0, 2.6)


## Чи батарею справді везуть: заради кількох кроків гармат не чіпляють.
func _hauls(f) -> bool:
	return f.is_guns() and f.order == "move" and f.c.distance_to(f.dest) > (0.7 if f.pack > 0.0 else 3.0)


## Чіпляють, везуть, розгортають. Повертає true, доки їхати ще не можна.
func _packing(f, wants: bool, dt: float) -> bool:
	f.pack_goal = 1.0 if wants else 0.0
	f.pack = move_toward(f.pack, f.pack_goal, dt / float(war.B["PACK_TIME"]))
	return f.pack < 1.0
