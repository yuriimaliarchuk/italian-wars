extends "res://scripts/sim/battle_state.gd"
## Рукопашна й тиск пік, утрати, дух, втеча.

## Хто кого (рядок б'є стовпчик) — у чистому полі, стрій проти строю.
const M := {
	"pike": {"pike": 0.6, "sword": 0.8, "halberd": 0.8, "shot": 1.4, "musket": 1.4, "cav": 2.4, "gun": 1.5, "lightgun": 1.5},
	"sword": {"pike": 0.7, "sword": 1.0, "halberd": 1.0, "shot": 2.0, "musket": 1.8, "cav": 0.8, "gun": 2.0, "lightgun": 2.0},
	"halberd": {"pike": 0.8, "sword": 1.2, "halberd": 1.0, "shot": 2.0, "musket": 1.9, "cav": 1.5, "gun": 2.0, "lightgun": 2.0},
	"shot": {"pike": 0.25, "sword": 0.4, "halberd": 0.35, "shot": 0.6, "musket": 0.5, "cav": 0.4, "gun": 1.0, "lightgun": 1.0},
	"musket": {"pike": 0.3, "sword": 0.5, "halberd": 0.4, "shot": 0.8, "musket": 0.7, "cav": 0.5, "gun": 1.0, "lightgun": 1.0},
	"cav": {"pike": 0.5, "sword": 2.0, "halberd": 1.5, "shot": 5.5, "musket": 5.2, "cav": 1.5, "gun": 3.0, "lightgun": 3.0},
	"gun": {"pike": 0.1, "sword": 0.2, "halberd": 0.2, "shot": 0.3, "musket": 0.3, "cav": 0.2, "gun": 0.3, "lightgun": 0.3},
	"lightgun": {"pike": 0.1, "sword": 0.2, "halberd": 0.2, "shot": 0.3, "musket": 0.3, "cav": 0.2, "gun": 0.3, "lightgun": 0.3},
}
const CAUSE := {"pike": "pike", "sword": "blade", "halberd": "blade", "shot": "blade", "musket": "blade", "cav": "cav", "gun": "blade", "lightgun": "blade"}

var _pairs := {}         # пара формацій → коли востаннє торкались


func _find_contacts() -> void:
	contacts = []
	for f in forms:
		f.engaged = false
		f.flanked = 0.0
		for b in f.blocks:
			b.contact = false
			b.front_contact = false
	for a in forms:
		if a.side != 0 or not a.active():
			continue
		for b in forms:
			if b.side != 1 or not b.active():
				continue
			var r: float = a.radius + b.radius + 3.0
			if a.c.distance_squared_to(b.c) > r * r:
				continue
			for x in a.blocks:
				if x.n == 0:
					continue
				for y in b.blocks:
					if y.n == 0:
						continue
					var o := overlap(x, y, 2.4)
					if o.is_empty():
						continue
					contacts.append([x, y, o[0], o[1]])
					x.contact = true
					y.contact = true
			if x_contact(a, b):
				a.engaged = true
				b.engaged = true
				var k: int = a.id * 100 + b.id
				# нове зіткнення, а не дрібне тремтіння старого
				if t - float(_pairs.get(k, -99.0)) > 5.0:
					_clash(a, b)
					_clash(b, a)
				_pairs[k] = t


func x_contact(a, b) -> bool:
	for i in range(contacts.size() - 1, -1, -1):
		var ct: Array = contacts[i]
		if ct[0].f == a and ct[1].f == b:
			return true
	return false


## Перша мить зіткнення: удар з розгону, піки проти кінноти, фланг і тил.
func _clash(att, vict) -> void:
	events.append({"k": "clash", "p": (att.c + vict.c) / 2.0})
	var spd: float = att.moved
	for ct in contacts:
		var x = ct[0] if ct[0].f == att else ct[1]
		var y = ct[1] if ct[0].f == att else ct[0]
		if x.f != att or y.f != vict:
			continue
		var sh := side_hit(y, x)
		if att.is_cav() and spd > 1.2:
			if y.role == "pike" and sh == "front" and y.order > 0.45:
				att.morale -= 22.0
				x.shake = minf(0.8, x.shake + 0.45)
				att.moved = 0.0
				say(att.side, "%s: напоролись на піки!" % att.name)
				return
			att.charge_t = float(B["CHARGE_TIME"])
			y.shake = minf(0.9, y.shake + (0.5 if y.role != "pike" else 0.3) * float(att.md()["push"]))
			vict.morale -= 9.0
			say(att.side, "%s: удар з розгону по %s" % [att.name, _part_name(y)])
		elif not att.is_cav() and spd > 1.2 and x.role == "pike":
			att.charge_t = 3.0
			y.shake = minf(0.8, y.shake + 0.10 * float(att.md()["push"]) * (1.5 if att.run else 1.0) * x.order)
		if sh == "rear":
			vict.morale -= 14.0
			say(vict.side, "%s: удар у тил!" % vict.name)
		elif sh == "flank" and y.role == "pike":
			vict.morale -= 8.0
			say(vict.side, "%s: удар у фланг!" % vict.name)
		return


func _part_name(b) -> String:
	return {"pike": "піках", "shot": "стрільцях", "musket": "мушкетерах", "sword": "мечниках", "halberd": "алебардниках", "cav": "кінноті"}.get(b.role, "гармашах")


func _fight(dt: float) -> void:
	for ct in contacts:
		var a = ct[0]
		var b = ct[1]
		if a.n == 0 or b.n == 0:
			continue
		var sa := side_hit(a, b)       # куди б'ють a
		var sb := side_hit(b, a)
		if sa == "front":
			a.front_contact = true
		if sb == "front":
			b.front_contact = true
		_strike(a, b, sa, sb, dt)
		_strike(b, a, sb, sa, dt)
		if a.f.is_cav() or b.f.is_cav():
			_separate(a, b, ct[2], ct[3])
			continue
		if a.react != "" or b.react != "":
			# рукави б'ються самі, всієї формації не тягнуть
			var pa := _force(a, sa)
			var pb := _force(b, sb)
			var weak = b if pa > pb else a
			weak.shake = minf(0.9, weak.shake + absf(pa - pb) / maxf(0.01, pa + pb) * 0.12 * dt)
			# кого рубають збоку, той не втримає ряду, хоч би як тиснув спереду
			if sa != "front" and a.role == "pike":
				a.shake += float(B["SIDE_SHAKE"]) * (1.0 - a.shake) * dt
			if sb != "front" and b.role == "pike":
				b.shake += float(B["SIDE_SHAKE"]) * (1.0 - b.shake) * dt
			continue
		_push(a, b, ct[2], ct[3], sa, sb, dt)


## Скільки бійців дістає до ворога вздовж спільного фронту.
func _front(att, vict, side_att: String, side_vict: String) -> float:
	var la: float = att.hw if side_att != "flank" else att.hd
	var lv: float = vict.hw if side_vict != "flank" else vict.hd
	return minf(la * 2.0, lv * 2.0 + 3.0) / att.sp


## att б'є vict. sa — яким боком att до ворога, sv — куди приймає удар vict.
func _strike(att, vict, sa: String, sv: String, dt: float) -> void:
	var fa = att.f
	var fv = vict.f
	var m: float = M[att.role][vict.role]
	var ord: float = att.order
	if att.role == "pike":
		m *= 0.25 + 0.75 * ord
		if sa != "front":
			m *= 0.3                       # піку вбік швидко не повернеш
	elif att.role in ["sword", "halberd"] and vict.role == "pike":
		if vict.lock_t > float(B["LOCK_TIME"]) or vict.order < 0.45 or sv != "front":
			m *= float(B["LOCK_BONUS"])    # пірнули під піки
	elif att.is_shooter() and vict.role == "pike" and sv != "front":
		m *= float(B["SWORD_FLANK"])       # меч проти піки, яку не розвернеш
	elif att.role == "cav" and vict.role == "pike" and (sv != "front" or vict.order < 0.45):
		m *= 4.0
	if sv == "flank":
		m *= float(B["FLANK"])
		if vict.role == "pike":
			fv.flanked = maxf(fv.flanked, 0.35 if att.is_shooter() else 1.0)
	elif sv == "rear":
		m *= float(B["REAR"])
		fv.flanked = 1.0
	if fa.charge_t > 0.0:
		m *= (float(B["CHARGE_MULT"]) if fa.is_cav() else 1.4) * float(fa.md()["push"])
	if vict.in_ditch:
		m *= 1.5
	if att.in_ditch:
		m *= 0.6
	m *= clampf(fa.morale / 70.0, 0.6, 1.15) * (1.0 - fa.fatigue * 0.004)
	m *= clampf(1.0 + (height(att.c) - height(vict.c)) * 0.05, 0.75, 1.3)
	var defence: float = 0.45 + 0.95 * vict.order
	vict.kill_acc += _front(att, vict, sa, sv) * m * float(B["KILL"]) / defence * dt
	while vict.kill_acc >= 1.0 and vict.n > 0:
		vict.kill_acc -= 1.0
		var push := Vector3.ZERO
		if fa.is_cav() and fa.charge_t > 0.0:
			push = Vector3(att.face.x, 0, att.face.y) * randf_range(3.0, 7.0) + Vector3.UP * randf_range(1.5, 4.0)
		_kill(vict, _pick(vict, att.c), CAUSE[att.role], 1.0, fa, push)
	if randf() < 0.5:
		_jolt(att, vict)


## Поштовхи в місці зіткнення: кінь збиває людей, піки й плечі штовхають передніх.
func _jolt(att, vict) -> void:
	if vict.n == 0 or att.n == 0:
		return
	var i := _pick(vict, att.c)
	if att.f.is_cav() and att.f.charge_t > 0.0:
		vict.knock(vict.pos[i], 3.2, att.face, float(B["JOLT_HORSE"]))
	else:
		vict.vel[i] += (vict.pos[i] - att.c).normalized() * randf_range(0.5, 1.0) * float(B["JOLT"])


## Тиск пік: глибина, лад, дух і розгін тиснуть; слабшого відсувають і стрясають.
func _push(a, b, ax: Vector2, pen: float, sa: String, sb: String, dt: float) -> void:
	var pa := _force(a, sa)
	var pb := _force(b, sb)
	var net := (pa - pb) / maxf(0.01, pa + pb)
	if a.role == "pike" and b.role == "pike" and (sa == "front" or sb == "front"):
		a.lock_t += dt
		b.lock_t += dt
		var loser = b if net > 0.0 else a
		# тиск виснажує обох: хто прийшов утомленим, посиплеться першим
		for x in [a, b]:
			x.shake += (0.045 + x.f.fatigue * 0.0022) * (1.0 - x.shake) * dt
		loser.shake += absf(net) * float(B["PUSH_SHAKE"]) * (1.0 - loser.shake) * dt
	else:
		var weak = b if net > 0.0 else a
		weak.shake = minf(0.9, weak.shake + absf(net) * 0.15 * dt)
	var mv := ax * net * float(B["PUSH_SPEED"]) * dt
	if net > 0.0 or a.f.order != "hold":
		b.f.c += mv if net > 0.0 or b.f.order != "hold" else mv * 0.3
	if net < 0.0 or a.f.order != "hold":
		a.f.c += mv
	_separate(a, b, ax, pen)


func _separate(a, b, ax: Vector2, pen: float) -> void:
	var over := pen - 2.4 - 0.3
	if over > 0.0:
		var ma: float = a.f.men()
		var mb: float = b.f.men()
		var k := mb / maxf(1.0, ma + mb)
		var s := minf(over, 0.35)
		a.f.c -= ax * s * k
		b.f.c += ax * s * (1.0 - k)


func _force(b, sd: String) -> float:
	var k: float = {"pike": 1.0, "halberd": 0.6, "sword": 0.5}.get(b.role, 0.25)
	var dp := minf(float(B["DEPTH_MAX"]), b.depth())
	if b.allround:
		dp *= 0.6
	var v: float = k * (1.0 + 0.06 * dp) * (0.55 + 0.45 * b.order) * clampf(b.f.morale / 70.0, 0.5, 1.15) * float(b.f.md()["push"]) * b.f.quality
	if b.f.charge_t > 0.0:
		v *= 1.35
	if sd != "front":
		v *= 0.55
	return v * (1.0 - b.f.fatigue * 0.003)


## Кого саме: найближчий до удару з кількох навмання.
func _pick(b, from: Vector2) -> int:
	var best := 0
	var bd := INF
	for k in 6:
		var i := randi() % int(b.n)
		var d: float = b.pos[i].distance_squared_to(from)
		if d < bd:
			bd = d
			best = i
	return best


## push — куди й як сильно відкидає тіло (y — вгору), м/с.
func _kill(b, i: int, cause: String, fear: float, by, push := Vector3.ZERO) -> void:
	var p: Vector2 = b.kill_at(i)
	events.append({"k": "dead", "p": p, "v": push, "role": b.role, "f": b.f.id})
	b.f.losses[cause] = int(b.f.losses.get(cause, 0)) + 1
	b.f.morale -= float(B["LOSS"]) / b.f.n0 * fear
	if by != null:
		by.kills += 1


# ---------- Дух ----------

func _morale(f, dt: float) -> void:
	for b in f.blocks:
		b.shake = maxf(0.0, b.shake - float(B["SHAKE_DECAY"]) * dt)
		var slop: float = float(B["SLOP"]) * (6.0 if b.role == "cav" else (3.0 if b.is_shooter() else 1.0))
		b.order = clampf(1.0 - maxf(0.0, b.dev - slop) / float(B["BREAK_DEV"]) - b.shake, 0.0, 1.0)
		if not b.contact:
			b.lock_t = maxf(0.0, b.lock_t - dt * 2.0)
		if b.contact and b.role in ["pike", "cav"] and b.order < 0.6:
			f.morale -= (0.6 - b.order) / 0.6 * float(B["DISORDER"]) * float(b.n) / f.men() * dt * 3.0
	if f.engaged:
		f.fatigue = minf(100.0, f.fatigue + dt * 0.5)
	if f.flanked > 0.0:
		f.morale -= float(B["FLANKED"]) * f.flanked * dt
	elif f.engaged and f.fatigue > 50.0:
		f.morale -= (f.fatigue - 50.0) * 0.012 * dt
	if not f.engaged:
		f.morale = minf(f.morale0, f.morale + float(B["RECOVER"]) * dt)
		if f.order in ["idle", "hold"]:
			f.fatigue = maxf(0.0, f.fatigue - dt * 1.2)
	if f.morale <= 0.0 or f.men() < f.n0 * 0.22:
		rout(f)


func rout(f) -> void:
	if f.routed:
		return
	f.routed = true
	f.engaged = false
	f.morale = 0.0
	events.append({"k": "rout", "p": f.c, "side": f.side})
	say(f.side, "%s: втеча з поля (%s)" % [f.name, reason(f)])
	for o in forms:
		if o == f or not o.active():
			continue
		var d: float = o.c.distance_to(f.c)
		if o.side == f.side and d < 110.0:
			o.morale -= float(B["ROUT_NEAR"]) * (0.4 if f.is_guns() else 1.0)
		elif o.side != f.side and d < 60.0:
			o.morale = minf(o.morale0, o.morale + 6.0)


const REASONS := {
	"shot": "розстріляли вогнем", "cannon": "розбили ядрами", "pike": "зламали в тиску пік",
	"blade": "порубали мечники й алебарди", "cav": "потоптала кіннота", "hunt": "добили в погоні",
}


## Головна причина втрат — для журналу й підсумку «чому програв».
func reason(f) -> String:
	var best := ""
	var m := 0
	for k in f.losses:
		if k != "hunt" and int(f.losses[k]) > m:
			m = int(f.losses[k])
			best = k
	if best == "pike" and f.is_cav():
		return "полягли на піках"
	return REASONS.get(best, "забракло духу")
