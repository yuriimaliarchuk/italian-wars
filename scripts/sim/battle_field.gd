extends "res://scripts/sim/battle_staff.gd"
## Усе, що довкола зіткнення: хто кого бачить, полководці, погода, укриття, мета битви, досвід і полонені.

var _look_t := 0.0
var _slow_t := 0.0
var _opened := false


## Викликають щотику наприкінці ходу.
func _field(dt: float) -> void:
	if not _opened:
		_opened = true
		for s in 2:
			if ai_sides[s] and spec.has("works%d" % s):
				_ai_works(s)
		if forms.any(func(f): return f.own_work):
			place_works()
		events.append({"k": "works"})
	_weather(dt)
	_cross_works()
	_goal(dt)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.4
		_spot()
	_slow_t -= dt
	if _slow_t <= 0.0:
		_generals(0.5)
		_veterans()
		_slow_t = 0.5


# ---------- Видимість ----------

## Ворога видно, доки його бачить хоч один загін. Ліс ховає того, хто не рухається з нього й не стріляє; пагорби затуляють.
func _spot() -> void:
	for o in forms:
		if not o.active():
			o.seen_t = t
			continue
		var r := sight(o)
		for v in forms:
			if v.side == o.side or not v.active():
				continue
			var d: float = v.c.distance_to(o.c) - o.body * 0.7 - v.body * 0.5
			if o.engaged or (d < r and (d < 40.0 or _open_line(v.c, o.c))):
				o.seen_t = t
				break


## З якої відстані помітять цей загін.
func sight(o) -> float:
	var r: float = lerpf(float(B["SIGHT"]), float(B["SIGHT_FOG"]), fog) * (1.0 - 0.3 * rain) * lerpf(1.0, float(B["SIGHT_NIGHT"]), night)
	if in_forest(o.c):
		var shot := -99.0
		for b in o.blocks:
			shot = maxf(shot, b.last_fire)
		r = minf(r, 150.0 if t - shot < 6.0 else (75.0 if o.moved > 0.5 else float(B["SIGHT_WOOD"])))
	return r


func _open_line(a: Vector2, z: Vector2) -> bool:
	if not houses.is_empty() and house_between(a, z):
		return false
	var ha := height(a) + 3.2
	var hz := height(z) + 2.6
	for k in [0.2, 0.35, 0.5, 0.65, 0.8]:
		if height(a.lerp(z, k)) > lerpf(ha, hz, k):
			return false
	return true


## Удар чи залп від того, кого не бачили.
func _ambush(vict, by) -> void:      # override
	if t < 3.0 or known(by) or vict == null or by == null or t - vict.ambush_t < 60.0 or not vict.active():
		return
	vict.ambush_t = t
	vict.morale -= float(B["AMBUSH"])
	for b in vict.blocks:
		b.shake = minf(0.7, b.shake + 0.22)
	by.seen_t = t
	say(vict.side, "%s: засідка!" % vict.name)
	events.append({"k": "ping", "p": vict.c, "side": vict.side, "why": "waver"})


# ---------- Полководець ----------

func general_of(side: int):
	for f in forms:
		if f.side == side and f.is_gen and f.active():
			return f
	return null


func _generals(dt: float) -> void:
	for f in forms:
		f.led = false
	for s in 2:
		var g = general_of(s)
		if g == null:
			continue
		for f in forms:
			if f.side == s and f != g and f.active() and f.c.distance_to(g.c) < float(B["GENERAL_R"]) + f.body * 0.5:
				f.led = true
				f.morale = minf(f.morale0, f.morale + float(B["GENERAL_UP"]) * dt)


## Чи поруч живий полководець, щоб спинити втікачів.
func _near_general(side: int, p: Vector2) -> bool:      # override
	var g = general_of(side)
	return g != null and g.c.distance_to(p) < float(B["GENERAL_R"]) * 1.2


## how: "dead", "taken", "fled"
func _lose_general(f, how: String) -> void:      # override
	if not f.is_gen or f.gen_lost:
		return
	f.gen_lost = true
	var hit: float = float(B["GENERAL_LOST"]) * (0.6 if how == "fled" else 1.0)
	for o in forms:
		if o.side == f.side and o != f and o.active():
			o.morale -= hit * (1.5 if o.c.distance_to(f.c) < float(B["GENERAL_R"]) else 1.0)
			o.rallied = true          # більше нікому їх зібрати
		elif o.side != f.side and o.active():
			o.morale = minf(o.morale0, o.morale + 8.0)
	say(f.side, "%s %s" % [f.name, {"dead": "загинув! Військо приголомшене", "taken": "у полоні! Військо приголомшене", "fled": "покидає поле"}[how]])
	events.append({"k": "general", "p": f.c, "side": f.side, "how": how})


## Полководець комп'ютера: тримається за своїми, підходить до тих, хто хитається, і тікає від небезпеки.
func _ai_general(f) -> void:
	var foe = nearest_foe(f)
	var mid := Vector2.ZERO
	var n := 0
	var weak = null
	for o in forms:
		if o.side != f.side or o == f or o.is_guns() or o.is_cav():
			continue
		if o.active():
			mid += o.c
			n += 1
			if o.engaged and o.morale < o.morale0 * 0.6 and (weak == null or o.morale < weak.morale):
				weak = o
		elif o.routed and not o.gone and not o.rallied and o.men() > 0 and weak == null and o.blocks[0].c.distance_to(f.c) < 150.0:
			weak = o
	if n == 0:
		return
	mid /= n
	var back := Vector2(0, 1.0 if f.side == 0 else -1.0)
	var to: Vector2 = mid + back * 48.0
	if weak != null:
		to = weak.blocks[0].c + back * 38.0
	for o in forms:
		# від кінноти — за свої піки, заздалегідь
		if o.side != f.side and o.active() and known(o) and o.c.distance_to(f.c) < (120.0 if o.is_cav() else 55.0) + o.body:
			var far: Vector2 = f.c + (f.c - o.c).normalized() * 55.0
			to = far if o.is_cav() == false else mid + (mid - o.c).normalized() * 42.0
			foe = o
			break
	to = to.clamp(Vector2(-270, -270), Vector2(270, 270))
	if f.c.distance_to(to) > (3.0 if f.order == "move" else 20.0):
		_go(f, to, -back, foe != null and foe.c.distance_to(f.c) < 60.0)
	elif f.order != "idle":
		_halt(f, -back)


# ---------- Погода ----------

func _weather(dt: float) -> void:
	var w: Array = weather
	if not w.is_empty():
		var i := 0
		while i + 1 < w.size() and float(w[i + 1][0]) <= t:
			i += 1
		var a: Array = w[i]
		var z: Array = w[mini(i + 1, w.size() - 1)]
		var k := clampf((t - float(a[0])) / maxf(1.0, float(z[0]) - float(a[0])), 0.0, 1.0)
		var r0 := rain
		var f0 := fog
		rain = lerpf(float(a[1]), float(z[1]), k)
		fog = lerpf(float(a[2]), float(z[2]), k)
		var n0 := night
		night = lerpf(_nt(a), _nt(z), k)
		if n0 < 0.5 and night >= 0.5 and t > 1.0:
			say(-1, "Стемніло: б'ються при смолоскипах")
		if r0 < 0.3 and rain >= 0.3 and t > 1.0:
			say(-1, "Пішов дощ: ґноти мокнуть, земля розкисає")
		if f0 > 0.35 and fog <= 0.35:
			say(-1, "Туман розходиться")
	mud = clampf(mud + (rain * 0.012 - 0.0015) * dt, 0.0, 1.0)


# ---------- Укриття ----------

## Хто йде крізь мур, живопліт чи кілки, той сповільнюється й ламає стрій; кіннота на кілках гине.
func _cross_works() -> void:
	for w in works:
		var a: Vector2 = w["a"]
		var z: Vector2 = w["b"]
		for f in forms:
			if not f.active() or f.moved < 0.2 and not f.engaged:
				continue
			if seg_dist(f.c, a, z) > f.body + 6.0:
				continue
			for b in f.blocks:
				if b.n == 0 or seg_dist(b.c, a, z) > b.hw + b.hd + 3.0:
					continue
				if b.role != "cav":
					if w["kind"] != "stakes" and f.moved > 0.3 and seg_dist(b.c, a, z) < b.hd + 1.5:
						b.shake = minf(0.6, b.shake + 0.10 * TICK * (1.0 - b.shake) * 4.0)
					continue
				if w["kind"] == "stakes" and int(w["side"]) == f.side:
					continue
				for i in range(b.n - 1, -1, -1):
					if b.vel[i].length_squared() < 6.0 or b.pk[i] == 8:
						continue
					if Geometry2D.segment_intersects_segment(b.pos[i], b.prev[i] - b.vel[i] * 0.05, a, z) == null:
						continue
					if w["kind"] == "stakes":
						if Dice.r.randf() < 0.4:
							_kill(b, i, "stakes", 1.0, null, Vector3(b.vel[i].x, 3.0, b.vel[i].y) * 0.4)
							continue
						b.vel[i] *= -0.15
						b.strike_pose(i, 8)
					else:
						b.vel[i] *= 0.4


## Укриття, що їх ставлять перед боєм: перед строєм завширшки з нього.
func place_works() -> void:
	works = works.filter(func(w): return not w.has("of"))
	for f in forms:
		if f.work == "" or not f.active():
			continue
		var w: float = 17.0 if f.is_guns() else f.width(f.shape()) / 2.0 + 1.0
		var front := 0.0
		for b in f.blocks:
			front = maxf(front, b.off.y + b.hd)
		var m: Vector2 = f.c + f.face * (front + (3.5 if f.work == "stakes" else 2.6 if not f.is_guns() else 1.6))
		works.append({"kind": f.work, "a": m - f.right() * w, "b": m + f.right() * w, "side": f.side, "of": f.id})


func work_kinds(f) -> Array:
	if f.is_cav():
		return []
	if f.is_guns():
		return ["gabions"]
	return ["stakes", "gabions"] if f.has_shot() else ["stakes"]


func works_left(side: int) -> int:
	return int(spec.get("works%d" % side, 2)) - forms.filter(func(f): return f.side == side and f.work != "" and not f.own_work).size()


## Кнопка «укриття» на розстановці: нема → кілки → тури → нема.
func cycle_work(f) -> void:
	var ks: Array = [""] + work_kinds(f)
	if ks.size() < 2:
		return
	var i := ks.find(f.work)
	var nx: String = ks[(i + 1) % ks.size()]
	if f.work == "" and works_left(f.side) <= 0:
		say(f.side, "укриттів більше нема")
		return
	f.work = nx
	place_works()


func _ai_works(side: int) -> void:
	# спершу гармати й самі стрільці: вони найбеззахисніші
	var list: Array = side_forms(side).filter(func(f): return f.stance == "hold" and not f.is_cav())
	list.sort_custom(func(a, b): return a.men() < b.men())
	for f in list:
		if works_left(side) > 0:
			f.work = "gabions" if f.is_guns() else "stakes"
	place_works()


# ---------- Мета битви ----------

func _goal(dt: float) -> void:
	if goal.is_empty() or done:
		return
	var p := Vector2(goal["x"], goal["y"])
	var n := [0, 0]
	for f in forms:
		if f.active() and not f.is_gen and f.c.distance_to(p) < f.radius + float(goal["r"]):
			for b in f.blocks:
				if b.n > 0 and b.c.distance_to(p) < float(goal["r"]) + minf(b.hw, 8.0):
					n[f.side] += b.n * (3 if b.role == "cav" else 1)
	var s := -1
	if n[0] >= 60 and n[1] < n[0] * 0.35:
		s = 0
	elif n[1] >= 60 and n[0] < n[1] * 0.35:
		s = 1
	goal["by"] = s
	var own: int = goal["now"]
	if s >= 0 and s != own:
		goal["p"] = minf(1.0, float(goal["p"]) + dt / float(B["GOAL_TAKE"]))
		if float(goal["p"]) >= 1.0:
			goal["now"] = s
			goal["p"] = 0.0
			say(s, "%s: %s!" % [spec["sides"][s], goal["took"] if goal.has("took") else "взяли «%s»" % goal["name"]])
			events.append({"k": "goal", "p": p, "side": s})
			for f in forms:
				if f.active():
					f.morale = clampf(f.morale + (8.0 if f.side == s else -8.0), 1.0, f.morale0)
					if f.side != s and f.stance == "hold" and not f.is_guns():
						f.stance = "advance"        # відбити!
	else:
		goal["p"] = maxf(0.0, float(goal["p"]) - dt / float(B["GOAL_TAKE"]))
	if own >= 0 and own != int(goal["owner"]):
		goal["score"] = float(goal["score"]) + (dt if s != 1 - own else 0.0)
		if float(goal["score"]) >= float(B["GOAL_WIN"]) * (3.5 if int(goal["owner"]) < 0 else 1.0):
			_finish(own, "goal")
	else:
		goal["score"] = maxf(0.0, float(goal["score"]) - dt)
	if not done and goal.has("limit") and t > float(goal["limit"]):
		_finish(own, "time")


func _finish(who: int, why: String) -> void:
	done = true
	winner = who
	why_end = why


# ---------- Досвід і полонені ----------

func _veterans() -> void:
	for f in forms:
		if f.active() and f.xp < 3 and f.kills > f.n0 * 0.45 * (f.xp_up + 1):
			f.xp += 1
			f.xp_up += 1
			f.morale0 += 5.0
			f.morale = minf(f.morale0, f.morale + 10.0)
			say(f.side, "%s: загартувались у бою" % f.name)


## Швейцарці й ландскнехти одне одного не милували — «погана війна».
func quarter(vict, by) -> bool:
	var a: String = vict.pike_school
	var b: String = by.pike_school
	if a in ["swiss", "landsknecht"] and b in ["swiss", "landsknecht"] and a != b:
		return false
	return Dice.r.randf() < (0.75 if vict.is_cav() else 0.4)


func _capture(b, i: int, by) -> void:
	var f = b.f
	events.append({"k": "prisoner", "p": b.pos[i], "role": b.role, "f": f.id, "who": [b.st[i].x, b.seeds[i], b.slot_dep[i]]})
	if f.is_gen and not f.gen_lost and b.n <= 10:
		_lose_general(f, "taken")
		ransom[by.side] += 2000
	b.kill_at(i)
	f.losses["taken"] = int(f.losses.get("taken", 0)) + 1
	by.taken += 1
	ransom[by.side] += 40 if b.role == "cav" else 2
