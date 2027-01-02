class_name WarLand
extends WarSystem
## Усе, що довкола зіткнення: хто кого бачить, полководці, погода, укриття, мета битви, досвід і полонені.

var _look_t := 0.0
var _slow_t := 0.0
var _opened := false


## Викликають щотику наприкінці ходу.
func _field(dt: float) -> void:
	if not _opened:
		_opened = true
		for s in 2:
			if war.ai_sides[s] and war.spec.has("works%d" % s):
				_ai_works(s)
		if war.forms.any(func(f): return f.own_work):
			place_works()
		war.events.append({"k": "works"})
	_weather(dt)
	if not war.houses.is_empty():
		_burning(dt)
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
	for o in war.forms:
		if not o.active():
			o.seen_t = war.t
			continue
		var r := sight(o)
		for v in war.forms:
			if v.side == o.side or not v.active():
				continue
			var d: float = v.c.distance_to(o.c) - o.body * 0.7 - v.body * 0.5
			if o.engaged or (d < r and (d < 40.0 or _open_line(v.c, o.c))):
				o.seen_t = war.t
				break


## З якої відстані помітять цей загін.
func sight(o) -> float:
	var r: float = lerpf(float(war.B["SIGHT"]), float(war.B["SIGHT_FOG"]), war.fog) * (1.0 - 0.3 * war.rain) * lerpf(1.0, float(war.B["SIGHT_NIGHT"]), war.night)
	if war.in_forest(o.c):
		var shot := -99.0
		for b in o.blocks:
			shot = maxf(shot, b.last_fire)
		r = minf(r, 150.0 if war.t - shot < 6.0 else (75.0 if o.moved > 0.5 else float(war.B["SIGHT_WOOD"])))
	return r


func _open_line(a: Vector2, z: Vector2) -> bool:
	if not war.houses.is_empty() and war.house_between(a, z):
		return false
	var ha := war.height(a) + 3.2
	var hz := war.height(z) + 2.6
	for k in [0.2, 0.35, 0.5, 0.65, 0.8]:
		if war.height(a.lerp(z, k)) > lerpf(ha, hz, k):
			return false
	return true


## Удар чи залп від того, кого не бачили.
func _ambush(vict, by) -> void:
	if war.t < 3.0 or war.known(by) or vict == null or by == null or war.t - vict.ambush_t < 60.0 or not vict.active():
		return
	vict.ambush_t = war.t
	vict.unnerve(float(war.B["AMBUSH"]), "ambush")
	for b in vict.blocks:
		b.shake = minf(0.7, b.shake + 0.22)
	by.seen_t = war.t
	war.tell(vict, "%s: засідка!" % vict.name)
	war.events.append({"k": "ping", "p": vict.c, "side": vict.side, "why": "waver"})


# ---------- Полководець ----------

func general_of(side: int):
	for f in war.forms:
		if f.side == side and f.is_gen and f.active():
			return f
	return null


func _generals(dt: float) -> void:
	for f in war.forms:
		f.led = false
	for s in 2:
		var g = general_of(s)
		if g == null:
			continue
		for f in war.forms:
			if f.side == s and f != g and f.active() and f.c.distance_to(g.c) < float(war.B["GENERAL_R"]) + f.body * 0.5:
				f.led = true
				f.morale = minf(f.morale0, f.morale + float(war.B["GENERAL_UP"]) * dt)


## Чи поруч живий полководець, щоб спинити втікачів.
func _near_general(side: int, p: Vector2) -> bool:
	var g = general_of(side)
	return g != null and g.c.distance_to(p) < float(war.B["GENERAL_R"]) * 1.2


## how: "dead", "taken", "fled"
func _lose_general(f, how: String) -> void:
	if not f.is_gen or f.gen_lost:
		return
	f.gen_lost = true
	var hit: float = float(war.B["GENERAL_LOST"]) * (0.6 if how == "fled" else 1.0)
	for o in war.forms:
		if o.side == f.side and o != f and o.active():
			o.unnerve(hit * (1.5 if o.c.distance_to(f.c) < float(war.B["GENERAL_R"]) else 1.0), "general")
			o.rallied = true          # більше нікому їх зібрати
		elif o.side != f.side and o.active():
			o.morale = minf(o.morale0, o.morale + 8.0)
	war.tell(f, "%s %s" % [f.name, {"dead": "загинув! Військо приголомшене", "taken": "у полоні! Військо приголомшене", "fled": "покидає поле"}[how]])
	war.events.append({"k": "general", "p": f.c, "side": f.side, "how": how})


## Полководець комп'ютера: тримається за своїми, підходить до тих, хто хитається, і тікає від небезпеки.
func _ai_general(f) -> void:
	var foe = war.ai.nearest_foe(f)
	var mid := Vector2.ZERO
	var n := 0
	var weak = null
	for o in war.forms:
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
	# до кого поїхав підбадьорити, з тим і лишається, доки той не оговтається: інакше їздить маятником
	var was = f.tend
	if was != null and was != weak and was.active() and was.morale < was.morale0 * 0.75 and (weak == null or weak.active() and weak.morale > was.morale - was.morale0 * 0.15):
		weak = was
	f.tend = weak
	var back := Vector2(0, 1.0 if f.side == 0 else -1.0)
	var to: Vector2 = mid + back * 48.0
	if weak != null:
		to = weak.blocks[0].c + back * 38.0
	var danger := false
	var tight := 1.0
	for o in war.forms:
		# тікає від найближчої загрози, а не від першої-ліпшої; від кінноти — за свої піки, заздалегідь
		if o.side != f.side and o.active() and war.known(o):
			var q: float = o.c.distance_to(f.c) / ((120.0 if o.is_cav() else 55.0) + o.body)
			# від кого вже тікає, той і головний, доки інший не стане помітно ближчим: інакше між двома їздить туди-сюди
			var qq: float = q * (0.65 if o == f.scare else 1.0)
			if q < 1.0 and qq < tight:
				tight = qq
				foe = o
				danger = true
	f.scare = foe if danger else null
	var around := false
	if danger and not foe.is_cav():
		to = f.c + (f.c - foe.c).normalized() * 55.0
	else:
		if danger:
			to = mid + (mid - foe.c).normalized() * 42.0
		# не ставати там, звідки за мить доведеться тікати від піхоти: інакше їздить маятником і щоразу розвертається
		for k in 3:
			for o in war.forms:
				if o.side != f.side and o.active() and not o.is_cav() and war.known(o):
					var need: float = 70.0 + o.body
					if o.c.distance_to(to) < need:
						to = o.c + (to - o.c + back * 20.0).normalized() * need
		# дорога повз ворожу піхоту — в обхід: навпростець він щоразу лякався б на півдорозі й вертався
		if not danger:
			for o in war.forms:
				if around or o.side == f.side or not o.active() or o.is_cav() or not war.known(o):
					continue
				var safe: float = 60.0 + o.body
				if o.c.distance_to(f.c) > safe and Geometry2D.get_closest_point_to_segment(o.c, f.c, to).distance_to(o.c) < safe:
					var off: Vector2 = (to - f.c).normalized().orthogonal() * (safe + 12.0)
					to = o.c + off if (o.c + off).distance_to(f.c) + (o.c + off).distance_to(to) < (o.c - off).distance_to(f.c) + (o.c - off).distance_to(to) else o.c - off
					around = true
	# тікає — то вже тікає: два вороги з різних боків не смикають його щомиті, хіба що котрийсь зовсім поруч
	if danger and f.order == "move" and war.t - f.plan_t < 2.5 and tight > 0.5:
		return
	# вирішив — їде кілька секунд, хіба що дорога веде просто на ворога
	if f.order == "move" and war.t - f.plan_t < 5.0 and (not danger or (f.dest - f.c).normalized().dot((foe.c - f.c).normalized()) < 0.4):
		return
	# утік від небезпеки — перечікує там, а не вертається тієї ж миті туди, звідки втікав
	if not danger and f.auto_rest > 0.0:
		return
	if danger:
		f.auto_rest = 7.0
	# з почтом — за строєм, а не всередині нього
	for k in 0 if around else 3:
		for o in war.forms:
			if o.side == f.side and o != f and o.active() and not o.is_guns() and o.c.distance_to(to) < o.body + f.body:
				to += back * (o.body + f.body - o.c.distance_to(to) + 3.0)
	to = to.clamp(Vector2(-270, -270), Vector2(270, 270))
	if f.order == "move" and f.dest.distance_to(to) < 9.0:
		return              # місце майже те саме: їде, куди їхав, а не довертає щомиті
	# стоїть за строєм і нікому не потрібен — за дрібницю не рушає: хіба що стрій пішов далеко вперед чи вбік
	var off: Vector2 = to - f.c
	if f.order != "move" and not danger and weak == null and absf(off.dot(back)) < 25.0 and absf(off.x) < 45.0:
		return
	# двадцять метрів туди й назад — це два розвороти почту ні за чим: рушає, коли є куди
	if f.c.distance_to(to) > (3.0 if f.order == "move" else 34.0):
		f.plan_t = war.t
		war.ai._go(f, to, -back, foe != null and foe.c.distance_to(f.c) < 60.0)
	elif f.order != "idle":
		war.ai._halt(f, -back)


# ---------- Погода ----------

const SKY := {"gather": "Хмариться: за хвилину піде дощ. Стрільцям краще відстрілятись зараз", "ease": "Дощ слабшає", "sink": "Тягне туманом"}

func _weather(dt: float) -> void:
	if not war.weather.is_empty():
		var r0 := war.rain
		var f0 := war.fog
		var n0 := war.night
		var q: Array = war.weather_at(war.t)
		war.rain = q[0]
		war.fog = q[1]
		war.night = q[2]
		var turn: String = war.weather_turn()
		if turn != war.sky_said:
			war.sky_said = turn
			if war.t > 1.0 and SKY.has(turn):
				war.say(-1, SKY[turn])
		if n0 < 0.5 and war.night >= 0.5 and war.t > 1.0:
			war.say(-1, "Стемніло: б'ються при смолоскипах")
		if r0 < 0.3 and war.rain >= 0.3 and war.t > 1.0:
			war.say(-1, "Пішов дощ: ґноти мокнуть, земля розкисає")
		if r0 >= 0.3 and war.rain < 0.3:
			war.say(-1, "Дощ ущух: ґноти знову тліють, а земля ще розкисла")
		if f0 > 0.35 and war.fog <= 0.35:
			war.say(-1, "Туман розходиться")
		if f0 <= 0.35 and war.fog > 0.35 and war.t > 1.0:
			war.say(-1, "Сів туман: далеко не видно")
	war.mud = clampf(war.mud + (war.rain * 0.012 - 0.0015) * dt, 0.0, 1.0)


# ---------- Укриття ----------

## Хто йде крізь мур, живопліт чи кілки, той сповільнюється й ламає стрій; кіннота на кілках гине.
func _cross_works() -> void:
	for w in war.works:
		var a: Vector2 = w["a"]
		var z: Vector2 = w["b"]
		for f in war.forms:
			if not f.active() or f.moved < 0.2 and not f.engaged:
				continue
			if war.seg_dist(f.c, a, z) > f.body + 6.0:
				continue
			for b in f.blocks:
				if b.n == 0 or war.seg_dist(b.c, a, z) > b.hw + b.hd + 3.0:
					continue
				if b.role != "cav":
					if w["kind"] != "stakes" and f.moved > 0.3 and war.seg_dist(b.c, a, z) < b.hd + 1.5:
						b.shake = minf(0.6, b.shake + 0.10 * war.TICK * (1.0 - b.shake) * 4.0)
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
							war.combat._kill(b, i, "stakes", 1.0, null, Vector3(b.vel[i].x, 3.0, b.vel[i].y) * 0.4)
							continue
						b.vel[i] *= -0.15
						b.strike_pose(i, 8)
					else:
						b.vel[i] *= 0.4


## Укриття, що їх ставлять перед боєм: перед строєм завширшки з нього.
func place_works() -> void:
	war.works = war.works.filter(func(w): return not w.has("of"))
	for f in war.forms:
		if f.work == "" or not f.active():
			continue
		var w: float = 17.0 if f.is_guns() else f.width(f.shape()) / 2.0 + 1.0
		var front := 0.0
		for b in f.blocks:
			front = maxf(front, b.off.y + b.hd)
		var m: Vector2 = f.c + f.face * (front + (3.5 if f.work == "stakes" else 2.6 if not f.is_guns() else 1.6))
		war.works.append({"kind": f.work, "a": m - f.right() * w, "b": m + f.right() * w, "side": f.side, "of": f.id})


func work_kinds(f) -> Array:
	if f.is_cav():
		return []
	if f.is_guns():
		return ["gabions"]
	return ["stakes", "gabions"] if f.has_shot() else ["stakes"]


func works_left(side: int) -> int:
	return int(war.spec.get("works%d" % side, 2)) - war.forms.filter(func(f): return f.side == side and f.work != "" and not f.own_work).size()


## Кнопка «укриття» на розстановці: нема → кілки → тури → нема.
func cycle_work(f) -> void:
	var ks: Array = [""] + work_kinds(f)
	if ks.size() < 2:
		return
	var i := ks.find(f.work)
	var nx: String = ks[(i + 1) % ks.size()]
	if f.work == "" and works_left(f.side) <= 0:
		war.tell(f, "укриттів більше нема")
		return
	f.work = nx
	place_works()


func _ai_works(side: int) -> void:
	# спершу гармати й самі стрільці: вони найбеззахисніші
	var list: Array = war.side_forms(side).filter(func(f): return f.stance == "hold" and not f.is_cav())
	list.sort_custom(func(a, b): return a.men() < b.men())
	for f in list:
		if works_left(side) > 0:
			f.work = "gabions" if f.is_guns() else "stakes"
	place_works()


# ---------- Мета битви ----------

func _goal(dt: float) -> void:
	if war.goal.is_empty() or war.done:
		return
	for g in war.goals:
		_hold_goal(g, dt)
	for s in 2:
		if goal_share(s) >= 1.0:
			_finish(s, "goal")
			return
	if war.goal.has("limit") and war.t > float(war.goal["limit"]):
		_finish(_most_held(), "time")


## Скільки з потрібного сторона вже втримала: 1 — перемога. Кілька мет додаються, кожна зі своєю вагою.
func goal_share(side: int) -> float:
	var sum := 0.0
	for g in war.goals:
		if int(g["now"]) == side and int(g["owner"]) != side:
			sum += float(g["w"]) * float(g["score"]) / goal_need(g)
	return sum


func goal_need(g: Dictionary) -> float:
	return float(war.B["GOAL_WIN"]) * (3.5 if int(g["owner"]) < 0 else 1.0)


## Строк вийшов: виграє, хто тримає більше ваги; порівну — чия головна.
func _most_held() -> int:
	var w := [0.0, 0.0]
	for g in war.goals:
		if int(g["now"]) >= 0:
			w[int(g["now"])] += float(g["w"])
	return int(war.goal["now"]) if is_equal_approx(w[0], w[1]) else (0 if w[0] > w[1] else 1)


func _hold_goal(goal: Dictionary, dt: float) -> void:
	var p := Vector2(goal["x"], goal["y"])
	var n := [0, 0]
	for f in war.forms:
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
		goal["p"] = minf(1.0, float(goal["p"]) + dt / float(war.B["GOAL_TAKE"]))
		if float(goal["p"]) >= 1.0:
			goal["now"] = s
			goal["p"] = 0.0
			war.say(s, "%s: %s!" % [war.spec["sides"][s], goal["took"] if goal.has("took") else "взяли «%s»" % goal["name"]])
			war.events.append({"k": "goal", "p": p, "side": s})
			for f in war.forms:
				if f.active():
					f.morale = clampf(f.morale + (8.0 if f.side == s else -8.0), 1.0, f.morale0)
					if f.side != s and f.stance == "hold" and not f.is_guns():
						f.stance = "advance"        # відбити!
	else:
		goal["p"] = maxf(0.0, float(goal["p"]) - dt / float(war.B["GOAL_TAKE"]))
	# доки на меті рубаються, строк стоїть: виграє той, хто її втримає, а не хто першим добіг
	goal["hot"] = own >= 0 and n[1 - own] >= 60 and s != own
	if own >= 0 and own != int(goal["owner"]):
		goal["score"] = float(goal["score"]) + (dt if not goal["hot"] else 0.0)
	else:
		goal["score"] = maxf(0.0, float(goal["score"]) - dt)


const SPARK := 0.10        # з якою ймовірністю хата займається від одного ядра; у дощ ні

## Ядро влучило в хату: розвернуло піч чи сволок, і дах міг зайнятись.
func ignite(p: Vector2) -> void:
	for h in war.houses:
		if h["p"].distance_to(p) < float(h["l"]) * 0.6 + 1.0:
			if not h.has("fire") and Dice.r.randf() < SPARK * (1.0 - war.rain):
				h["fire"] = war.t
				war.say(-1, "Від ядра зайнялась хата")
			return


var _burn_t := 0.0

## Дим пожежі затуляє постріл так само, як пороховий; сусідні хати займаються рідко.
func _burning(dt: float) -> void:
	_burn_t -= dt
	if _burn_t > 0.0:
		return
	_burn_t = 2.0
	for h in war.houses:
		if h.has("fire") and war.t > float(h["fire"]) + 8.0:
			for k in 3:
				war.add_smoke(h["p"] + Vector2(1.1, 0.35) * k * 9.0, 0.16)


func _finish(who: int, why: String) -> void:
	war.done = true
	war.winner = who
	war.why_end = why


# ---------- Досвід і полонені ----------

func _veterans() -> void:
	for f in war.forms:
		if f.active() and f.xp < 3 and f.kills > f.n0 * 0.45 * (f.xp_up + 1):
			f.xp += 1
			f.xp_up += 1
			f.morale0 += 5.0
			f.morale = minf(f.morale0, f.morale + 10.0)
			war.tell(f, "%s: загартувались у бою" % f.name)


## «Погана війна» (ключ битви "bad_war"): швейцарська баталія проти ландскнехтів. Гасконці ходять баталією, та це не їхня сварка.
func bad_war(a, b) -> bool:
	if not war.spec.get("bad_war", false):
		return false
	var x = a.parent if a.parent != null else a
	var y = b.parent if b.parent != null else b
	return x.type == "battaglia" and x.pike_school == "swiss" and y.type == "landsknecht" \
		or y.type == "battaglia" and y.pike_school == "swiss" and x.type == "landsknecht"


## Швейцарці й ландскнехти одне одного не милували й без цього ключа.
func quarter(vict, by) -> bool:
	if bad_war(vict, by):
		return false
	var a: String = vict.pike_school
	var b: String = by.pike_school
	if a in ["swiss", "landsknecht"] and b in ["swiss", "landsknecht"] and a != b:
		return false
	return Dice.r.randf() < (0.75 if vict.is_cav() else 0.4)


func _capture(b, i: int, by) -> void:
	var f = b.f
	war.events.append({"k": "prisoner", "p": b.pos[i], "role": b.role, "f": f.id, "who": [b.st[i].x, b.seeds[i], b.slot_dep[i]]})
	if f.is_gen and not f.gen_lost and b.n <= 10:
		_lose_general(f, "taken")
		war.ransom[by.side] += 2000
	b.kill_at(i)
	f.losses["taken"] = int(f.losses.get("taken", 0)) + 1
	by.taken += 1
	war.ransom[by.side] += 40 if b.role == "cav" else 2
