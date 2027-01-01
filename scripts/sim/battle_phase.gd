class_name WarPhase
extends WarSystem
## Перебіг бою: розстановка, хитання, збір утікачів, перевага сил.

var deploying := false          # гравець розставляє військо, час стоїть


## Зона розстановки сторони: прямокутник поля. Можна задати в data/battles.json → deploy: [ближній край, дальній край].
func deploy_zone(side: int) -> Rect2:
	var d: Array = war.spec.get("deploy%d" % side, [62.0, 235.0])
	var y0 := float(d[0])
	var y1 := float(d[1])
	return Rect2(-235.0, y0, 470.0, y1 - y0) if side == 0 else Rect2(-235.0, -y1, 470.0, y1 - y0)


## На розстановці накази виконуються миттєво: загін одразу стає на місце у своїй зоні.
func settle(side: int) -> void:
	var z := deploy_zone(side)
	for f in war.side_forms(side):
		if f.late:                     # підмога ще тільки підходить: її місце — край поля
			f.c = f.late_at
			f.face = Vector2(0, -1.0 if side == 0 else 1.0)
		elif f.order == "move":
			f.c = f.dest
			if f.dest_face != Vector2.ZERO:
				f.face = f.dest_face.normalized()
		# уся формація має лишитися в зоні
		var m := Vector2.ONE * 6.0
		for r in f.rects(f.shape()):
			var o: Vector2 = f.right() * r[0].x + f.face * r[0].y
			var ex: float = absf(f.face.y) * r[1] + absf(f.face.x) * r[2]
			var ey: float = absf(f.face.y) * r[2] + absf(f.face.x) * r[1]
			m = m.max(o.abs() + Vector2(ex, ey))
		for b in f.blocks:      # піки в похідному строю ширші за креслення
			var o: Vector2 = f.right() * (b.off.x + b.tuck) + f.face * (b.off.y + b.tuck_y)
			m = m.max(o.abs() + Vector2(absf(f.face.y) * b.hw + absf(f.face.x) * b.hd, absf(f.face.y) * b.hd + absf(f.face.x) * b.hw))
		m = m.min(z.size / 2.0 - Vector2.ONE)
		if not f.late:
			f.c = f.c.clamp(z.position + m, z.end - m)
		f.order = "hold" if f.order == "hold" or f.stance == "hold" else "idle"
		f.dest = f.c
		f.dest_face = f.face
		f.target = null
		f.tpart = null
		for b in f.blocks:
			b.rebuild()
			b.snap()
			b.drift = Vector2.ZERO
	for s in war.crew.staff:      # капітани й музиканти — разом зі своїми, а не навздогін через усе поле
		if s.f.side == side and s.n > 0:
			war.crew._station(s)
			s.snap_here()
	war.land.place_works()
	war.crowd._men_step()


func begin() -> void:
	deploying = false
	war.land.place_works()
	war.route.warm_routes()
	war.land._spot()
	for s in 2:
		war.say(s, "Ворог поруч! Розставлятись нема коли." if int(war.spec.get("surprise", -1)) == s else "До бою!")


## Хитаються: ще тримаються, але от-от побіжать.
func wavers(f) -> bool:
	return f.active() and f.morale < f.morale0 * float(war.B["WAVER"])


func _phase(_dt: float) -> void:
	for f in war.forms:
		if f.active():
			var w := wavers(f)
			if w and not f.shaky:
				war.tell(f, "%s: хитаються!" % f.name)
				war.events.append({"k": "ping", "p": f.c, "side": f.side, "why": "waver"})
			# щоб напис не мигтів на межі
			f.shaky = w or (f.shaky and f.morale < f.morale0 * (float(war.B["WAVER"]) + 0.08))
		elif f.routed and not f.gone:
			_try_rally(f)


## Скільки людей треба, щоб утікачі могли зібратись.
func _rally_need(f) -> float:
	return f.n0 * (0.28 if f.is_cav() else 0.35)


## Уже не вернуться: полягли, злились з іншими, пішли з поля або зібратись не зможуть.
func lost_for_good(f) -> bool:
	if f.gone or f.men() == 0:
		return true
	return f.routed and (f.is_gen or f.is_guns() or f.rallies >= 2 or f.men() < _rally_need(f))


## Утікачі можуть зібратися один раз: якщо їх не женуть і людей ще вистачає.
func _try_rally(f) -> void:
	if f.rout_t < 0.0:
		f.rout_t = war.t
	if f.is_gen:
		return
	var here: bool = f.men() > 0 and war.land._near_general(f.side, f.blocks[0].c)
	if (f.rallied and not (here and f.rallies < 2)) or war.done or war.t - f.rout_t < float(war.B["RALLY_TIME"]) * (0.5 if here else 1.0) or f.men() < _rally_need(f) or f.is_guns():
		return
	var mid := Vector2.ZERO
	for b in f.blocks:
		mid += b.c * b.n / float(f.men())
	if absf(mid.y) > war.HALF - 35.0:
		return
	for o in war.forms:
		if o.side != f.side and o.active() and o.c.distance_to(mid) < (38.0 if here else 75.0) + o.radius * 0.5:
			return
	f.rallied = true
	f.rallies += 1
	f.routed = false
	f.rout_t = -1.0
	f.morale0 *= 0.75
	f.morale = f.morale0 * (0.75 if here else 0.55)
	f.c = mid
	var foe = war.ai.nearest_foe(f)
	if foe != null:
		f.face = (foe.c - mid).normalized()
	f.order = "idle"
	f.dest = mid
	f.dest_face = f.face
	f.target = null
	f.run = false
	f.moved = 0.0
	f.ai_state = ""
	f.job = "home" if f.type == "part" else ""
	f.set_mode("battle")
	f.gather_t = 16.0
	f.reform_t = war.t + 30.0
	f.regroup_t = 0.0
	if f.blocks.size() == 1:
		war.steady._home_here(f)
	for b in f.blocks:
		b.face = f.face
		b.lock_t = 0.0
		b.shake = 0.3
	war.tell(f, ("%s: полководець зібрав їх, вертаються в бій!" if here else "%s: зібрались і вертаються в бій!") % f.name)
	war.events.append({"k": "rally", "p": f.c, "side": f.side})


## Перевага сил від 0 до 1: частка сторони side.
func power(side: int) -> float:
	var s := [0.01, 0.01]
	for f in war.forms:
		if not f.active():
			continue
		var v := 0.0
		for b in f.blocks:
			v += b.n * float({"cav": 3.0, "gun": 3.0, "lightgun": 4.0}.get(b.role, 1.0))
		s[f.side] += v * (0.35 + 0.65 * clampf(f.morale / 95.0, 0.0, 1.1))
	return s[side] / (s[0] + s[1])
