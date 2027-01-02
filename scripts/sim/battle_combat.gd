class_name WarCombat
extends WarSystem
## Рукопашна й тиск пік, утрати, дух, втеча.

## Хто кого (рядок б'є стовпчик) — у чистому полі, стрій проти строю.
const M := {
	"pike": {"pike": 0.6, "sword": 0.8, "halberd": 0.8, "shot": 1.4, "musket": 1.4, "cav": 2.4, "gun": 1.5, "lightgun": 1.5},
	"sword": {"pike": 0.7, "sword": 1.0, "halberd": 1.0, "shot": 2.0, "musket": 1.8, "cav": 0.8, "gun": 2.0, "lightgun": 2.0},
	"halberd": {"pike": 0.8, "sword": 1.2, "halberd": 1.0, "shot": 2.0, "musket": 1.9, "cav": 1.5, "gun": 2.0, "lightgun": 2.0},
	"shot": {"pike": 0.25, "sword": 0.4, "halberd": 0.35, "shot": 0.6, "musket": 0.5, "cav": 0.4, "gun": 1.0, "lightgun": 1.0},
	"musket": {"pike": 0.3, "sword": 0.5, "halberd": 0.4, "shot": 0.8, "musket": 0.7, "cav": 0.5, "gun": 1.0, "lightgun": 1.0},
	"cav": {"pike": 0.5, "sword": 2.0, "halberd": 1.5, "shot": 5.5, "musket": 5.2, "cav": 1.1, "gun": 3.0, "lightgun": 3.0},
	"gun": {"pike": 0.1, "sword": 0.2, "halberd": 0.2, "shot": 0.3, "musket": 0.3, "cav": 0.2, "gun": 0.3, "lightgun": 0.3},
	"lightgun": {"pike": 0.1, "sword": 0.2, "halberd": 0.2, "shot": 0.3, "musket": 0.3, "cav": 0.2, "gun": 0.3, "lightgun": 0.3},
}
const CAUSE := {"pike": "pike", "sword": "blade", "halberd": "blade", "shot": "blade", "musket": "blade", "cav": "cav", "gun": "blade", "lightgun": "blade"}

var bodies := PackedByteArray()       # де лежать полеглі, клітинки 1,5 м
var _pairs := {}         # пара формацій → коли востаннє торкались


## Скільки секунд зчеплений загін і ті, хто його тримає, не втрачають жодної людини.
func idle_for(f) -> float:
	if war.t - f.blow_at < 0.5:
		return war.t - f.blow_t
	var n: int = f.men()
	for ct in war.contacts:
		if ct[0].f == f:
			n += ct[1].n
		elif ct[1].f == f:
			n += ct[0].n
	if n != f.blow_n or war.t - f.blow_at > 1.0:        # падають або щойно зчепились
		f.blow_t = war.t
	f.blow_n = n
	f.blow_at = war.t
	return war.t - f.blow_t


func _find_contacts() -> void:
	war.contacts = []
	for f in war.forms:
		f.engaged = false
		f.flanked = 0.0
		f.on_part = false
		for b in f.blocks:
			b.contact = false
			b.front_contact = false
			b.near = false
	for a in war.forms:
		if a.side != 0 or not a.active():
			continue
		for b in war.forms:
			if b.side != 1 or not b.active():
				continue
			var r: float = a.radius + b.radius + 10.0
			if a.c.distance_squared_to(b.c) > r * r:
				continue
			for x in a.blocks:
				if x.n == 0:
					continue
				for y in b.blocks:
					if y.n == 0 or war.fort.on and war.fort.between(x.c, y.c):
						continue
					var o := war.overlap(x, y, 9.0)
					if o.is_empty():
						continue
					x.near = true
					y.near = true
					o[1] -= 6.6
					if o[1] <= 0.0:
						continue
					war.contacts.append([x, y, o[0], o[1]])
					x.contact = true
					y.contact = true
					if a.tpart == y:
						a.on_part = true
					if b.tpart == x:
						b.on_part = true
			if x_contact(a, b):
				a.engaged = true
				b.engaged = true
				var k: int = a.id * 100 + b.id
				# нове зіткнення, а не дрібне тремтіння старого
				if war.t - float(_pairs.get(k, -99.0)) > 5.0:
					_clash(a, b)
					_clash(b, a)
				_pairs[k] = war.t
				# пройшли повз сусідів і врізались саме в замовлену частину
				for q in [[a, b], [b, a]]:
					var kp: int = -(q[0].id * 100 + q[1].id) - 1
					if q[0].is_cav() and q[0].on_part and q[0].charge_t <= 0.0 and war.t - float(_pairs.get(kp, -99.0)) > 8.0:
						_pairs[kp] = war.t
						_clash(q[0], q[1])
	for f in war.forms:
		if f.engaged:
			f.eng_last = war.t
		elif f.active() and war.t - f.eng_last < 0.4 and f.eng_last > 0.0:
			f.engaged = true


func x_contact(a, b) -> bool:
	for i in range(war.contacts.size() - 1, -1, -1):
		var ct: Array = war.contacts[i]
		if ct[0].f == a and ct[1].f == b:
			return true
	return false


## Перша мить зіткнення: удар з розгону, піки проти кінноти, фланг і тил.
func _clash(att, vict) -> void:
	war.events.append({"k": "clash", "p": (att.c + vict.c) / 2.0})
	war.land._ambush(vict, att)
	war.crew._horn(att, vict)
	var spd: float = att.moved
	var order: Array = war.contacts
	if att.tpart != null:
		# цілили в певну частину — вона й приймає удар першою
		order = war.contacts.filter(func(q): return q[0] == att.tpart or q[1] == att.tpart) + war.contacts
	for ct in order:
		var x = ct[0] if ct[0].f == att else ct[1]
		var y = ct[1] if ct[0].f == att else ct[0]
		if x.f != att or y.f != vict:
			continue
		var sh := war.side_hit(y, x)
		# цілимось у певну частину й лише черкаємо сусідні піки — це ще не удар у піки
		if att.is_cav() and att.tpart != null and y != att.tpart and y.role == "pike":
			var lat: float = absf((y.c - x.c).cross(att.face))
			if lat > y.hw * 0.55 + x.hw * 0.3:
				continue
		if att.is_cav() and spd > 1.2 and not war.in_forest(y.c):
			if y.role == "pike" and sh == "front" and y.order > 0.45 and y.lowered > 0.55 and y.serr > 0.5:
				att.unnerve(22.0 + 6.0 * y.brace, "pikes")          # уперту піку кінь не відіб'є
				x.shake = minf(0.8, x.shake + 0.45)
				att.moved = 0.0
				att.bounced = true
				war.tell(att, "%s: напоролись на піки!" % att.name)
				war.events.append({"k": "rear", "p": x.c})
				_crash(x, y, 0.85)
				return
			var fm: float = war.steady.formed(att)
			var rush: float = war.soil.rush(att)      # у багні не розженешся
			att.formed_k = fm
			x.j_mass = (1.15 if not x.pistol else 0.92) * lerpf(0.55, 1.0, fm) * x.heft
			att.charge_t = float(war.B["CHARGE_TIME"]) * lerpf(0.45, 1.0, fm) * rush
			att.clash_t = war.t
			_crash(x, y, (0.6 + 0.6 * fm) * rush)
			_shock(x, y, lerpf(0.55, 1.12, fm) * (3.4 if y.role != "pike" else 2.2) * clampf(att.pace / 13.0, 0.6, 1.1) * rush * x.heft)
			y.shake = minf(0.9, y.shake + (0.5 if y.role != "pike" else 0.3) * lerpf(0.6, 1.08, fm) * float(att.md()["push"]) * rush * x.heft)
			vict.unnerve(9.0 * lerpf(0.5, 1.1, fm) * rush * x.heft, "charge")
			war.tell(att, ("%s: зімкнений удар по %s" if fm > 0.72 else "%s: врізались урозсип, удар по %s слабкий") % [att.name, _part_name(y)])
		elif not att.is_cav() and spd > 1.2 and x.role == "pike":
			att.charge_t = 3.0
			_crash(x, y, 0.55 if att.run else 0.35)
			_shock(x, y, (2.3 if att.run else 1.5) * float(att.md()["push"]) * war.soil.rush(att))
			_shock(y, x, 0.9)
		elif not att.is_cav() and spd > 1.2:
			_crash(x, y, 0.45 if att.run else 0.25)
			_shock(x, y, (1.7 if att.run else 1.1) * war.soil.rush(att))
			y.shake = minf(0.8, y.shake + 0.10 * float(att.md()["push"]) * (1.5 if att.run else 1.0) * x.order)
		if sh == "rear":
			vict.unnerve(14.0 * x.heft, "rear")
			war.tell(vict, "%s: удар у тил!" % vict.name)
		elif sh == "flank" and y.role == "pike":
			vict.unnerve(8.0 * x.heft, "flank")
			war.tell(vict, "%s: удар у фланг!" % vict.name)
		return


## Удар для картинки й звуку: x налетів на y. Стається щоразу, коли маса спиняється об масу, хоч би хто переміг; на бій не впливає.
func _crash(x, y, power: float) -> void:
	war.events.append({"k": "impact", "p": y.c + (x.c - y.c).normalized() * minf(y.hd, y.hw), "side": x.face.orthogonal(), "w": minf(x.hw, y.hw + y.hd), "dir": x.f.face, "k2": power, "horse": x.role == "cav", "by": x, "to": y})


## Удар загону котиться крізь ряди: перші падають, другі задкують, треті підпирають їх плечима.
var _shocks: Array = []

func _shock(x, y, power: float) -> void:
	if x.n == 0 or y.n == 0:
		return
	var dir: Vector2 = y.face * (-1.0 if y.face.dot(y.c - x.c) < 0.0 else 1.0)
	if absf(y.face.dot((y.c - x.c).normalized())) < 0.6:
		dir = (y.c - x.c).normalized()
	# де починається стрій навпроти того, хто б'є
	var from := INF
	for i in range(0, y.n):
		var d: Vector2 = y.pos[i] - x.c
		if absf(d.cross(dir)) < x.hw + 1.0:
			from = minf(from, d.dot(dir))
	if from < INF:
		_shocks.append([y, x.c, dir, x.hw + 1.0, from, power, 0.0])


func _shock_step(dt: float) -> void:
	for s in _shocks:
		var b = s[0]
		var a0: float = s[6]
		s[6] = a0 + 7.0 * dt
		var k: float = float(s[5]) * exp(-a0 / 3.2)
		if b.n == 0 or not b.f.active() or k < 0.3:
			s[5] = 0.0
			continue
		var dir: Vector2 = s[2]
		var near: float = float(s[4]) + a0
		for i in b.n:
			var d: Vector2 = b.pos[i] - s[1]
			var al := d.dot(dir)
			if al < near or al >= near + 7.0 * dt or absf(d.cross(dir)) > float(s[3]):
				continue
			b.vel[i] += dir * k * Dice.r.randf_range(0.5, 1.0)
			if k > 1.9 and Dice.r.randf() < 0.3:
				b.strike_pose(i, 7, Dice.r.randf_range(0.7, 0.95))
			elif k > 1.0:
				b.strike_pose(i, 6)
			else:
				b.strike_pose(i, 12)
	_shocks = _shocks.filter(func(s): return float(s[5]) > 0.0)


func _part_name(b) -> String:
	return {"pike": "піках", "shot": "стрільцях", "musket": "мушкетерах", "sword": "мечниках", "halberd": "алебардниках", "cav": "кінноті"}.get(b.role, "гармашах")


## Натиск і передих. Довго рубатись без упину ніхто не може: лінії розходяться на кілька кроків, а тоді знову сходяться.
var _waves := {}         # пара частин → [передих?, до якої миті]

func _breathe() -> void:
	for ct in war.contacts:
		ct[0].press_goal = 1
		ct[1].press_goal = 1
	for ct in war.contacts:
		var a = ct[0]
		var b = ct[1]
		var k := Vector2i(a.bid, b.bid)
		var w: Array = _waves.get(k, [])
		if w.is_empty() or war.t - float(w[1]) > 6.0:
			w = [false, war.t + Dice.r.randf_range(float(war.B["PRESS_MIN"]), float(war.B["PRESS_MAX"]))]
		elif war.t > float(w[1]):
			w[0] = not w[0]
			var tired: float = 1.0 + (a.f.fatigue + b.f.fatigue) * 0.004
			w[1] = war.t + (Dice.r.randf_range(float(war.B["LULL_MIN"]), float(war.B["LULL_MAX"])) * tired if w[0] else Dice.r.randf_range(float(war.B["PRESS_MIN"]), float(war.B["PRESS_MAX"])))
			if not w[0]:
				war.events.append({"k": "surge", "p": (a.c + b.c) / 2.0, "n": mini(a.n, b.n)})
		_waves[k] = w
		if not w[0] or a.f.is_cav() or b.f.is_cav() or a.f.charge_t > 0.0 or b.f.charge_t > 0.0:
			a.press_goal = 0
			b.press_goal = 0


func _fight(dt: float) -> void:
	_breathe()
	for ct in war.contacts:
		var a = ct[0]
		var b = ct[1]
		if a.n == 0 or b.n == 0:
			continue
		var sa := war.side_hit(a, b)       # куди б'ють a
		var sb := war.side_hit(b, a)
		if sa == "front":
			a.front_contact = true
		if sb == "front":
			b.front_contact = true
		_strike(a, b, sa, sb, dt)
		_strike(b, a, sb, sa, dt)
		war.steady._dent_step(a, b, ct[2])
		if a.f.is_cav() or b.f.is_cav():
			continue       # коней і людей розводять самі тіла
		if a.react != "" or b.react != "":
			# рукави б'ються самі, всієї формації не тягнуть
			var pa := _force(a, sa)
			var pb := _force(b, sb)
			var weak = b if pa > pb else a
			weak.shake = minf(0.9, weak.shake + absf(pa - pb) / maxf(0.01, pa + pb) * 0.12 * dt)
			# кого рубають збоку, той не втримає ряду, хоч би як тиснув спереду
			if sa != "front" and a.role == "pike":
				a.shake += float(war.B["SIDE_SHAKE"]) * (1.0 - a.shake) * dt
			if sb != "front" and b.role == "pike":
				b.shake += float(war.B["SIDE_SHAKE"]) * (1.0 - b.shake) * dt
			continue
		_push(a, b, ct[2], ct[3], sa, sb, dt)


## Чим закінчиться удар у бік: фланг лякає й розхитує всю формацію.
func _strike(att, vict, _sa: String, sv: String, _dt: float) -> void:
	if sv == "flank" and vict.role == "pike":
		# скільки їх збоку, стільки й страху: жменька алебардників великого квадрата не зламає
		vict.f.flanked = maxf(vict.f.flanked, clampf(float(att.n) / maxf(1.0, vict.n) * 1.5, 0.15, 0.35 if att.is_shooter() else 1.0))
	elif sv == "rear":
		vict.f.flanked = 1.0


## Шанс, що один удар бійця att уб'є бійця vict. sv: 0 — в лице, 1 — збоку, 2 — у спину. Викликають потоки: лише читає.
func strike_power(att, vict, sv: int) -> float:
	var fa = att.f
	var m: float = M[att.role][vict.role]
	if att.role == "pike":
		m *= 0.25 + 0.75 * att.order
	elif att.role in ["sword", "halberd"] and vict.role == "pike":
		m *= att.edge
		if vict.lock_t > float(war.B["LOCK_TIME"]) or vict.order < 0.45 or sv != 0:
			m *= float(war.B["LOCK_BONUS"])    # пірнули під піки
	elif att.is_shooter() and vict.role == "pike" and sv != 0:
		m *= float(war.B["SWORD_FLANK"])       # меч проти піки, яку не розвернеш
	elif att.role == "cav" and vict.role == "pike" and (sv != 0 or vict.order < 0.45):
		m *= 4.0
	if att.role != "pike" or vict.role != "cav":       # проти піки кінь однаково великий з усіх боків
		m *= [1.0, float(war.B["FLANK"]), float(war.B["REAR"])][sv]
	m *= att.hit / vict.guard
	if att.side_k != 1.0 and vict.role != "cav" and (sv != 0 and vict.role != "pike" or vict.is_shooter() or vict.order < 0.45):
		m *= att.side_k          # легкі страшні там, де стрій не дивиться або де його нема
	if fa.charge_t > 0.0 and not fa.is_cav():
		m *= 1.4 * float(fa.md()["push"])
	if att.role == "cav" and war.in_forest(vict.c):
		m *= 0.45           # у гаю ні розгону, ні списа не розвернеш
	if vict.in_ditch:
		m *= 1.5
	if att.in_ditch:
		m *= 0.6
	m *= clampf(fa.morale / 70.0, 0.6, 1.15) * (1.0 - fa.fatigue * 0.004)
	m *= clampf(1.0 + (war.height(att.c) - war.height(vict.c)) * 0.05, 0.75, 1.3)
	return m * float(war.B["KILL"]) / (0.45 + 0.95 * vict.order)


## Тиск пік: глибина, лад, дух і розгін тиснуть; слабшого відсувають і стрясають.
func _push(a, b, ax: Vector2, pen: float, sa: String, sb: String, dt: float) -> void:
	if a.press > 0.5 and b.press > 0.5:
		return          # перевели подих: ніхто не тисне
	var hill := clampf((war.height(a.c) - war.height(b.c)) * 0.09, -0.3, 0.3)      # згори тиснути легше
	var pa := _force(a, sa) * (1.0 + hill)
	var pb := _force(b, sb) * (1.0 - hill)
	var net := (pa - pb) / maxf(0.01, pa + pb)
	if a.role == "pike" and b.role == "pike" and (sa == "front" or sb == "front"):
		a.lock_t += dt
		b.lock_t += dt
		var loser = b if net > 0.0 else a
		# тиск виснажує обох: хто прийшов утомленим, посиплеться першим
		for x in [a, b]:
			x.shake += (0.045 + x.f.fatigue * 0.0022) * (1.0 - x.shake) * dt
		loser.shake += absf(net) * float(war.B["PUSH_SHAKE"]) * (1.0 - loser.shake) * dt
	else:
		var weak = b if net > 0.0 else a
		weak.shake = minf(0.9, weak.shake + absf(net) * 0.15 * dt)
	# стрій гнеться: у переможця середина випинається, у того, кого тиснуть, — западає
	a.bow_to = clampf(net * 3.0, -1.0, 1.0) * 1.5
	b.bow_to = clampf(-net * 3.0, -1.0, 1.0) * 1.5
	# Лінія стоїть. Задкує лише той, чий стрій уже зламано, і повільно; хто тримає місце — не задкує взагалі.
	var back = b if net > 0.0 else a
	var give := clampf((float(war.B["GIVE_ORDER"]) - back.order) / float(war.B["GIVE_ORDER"]), 0.0, 1.0)
	if give > 0.0 and back.f.order != "hold":
		var mv: Vector2 = ax * signf(net) * give * float(war.B["PUSH_SPEED"]) * dt
		back.f.nudge += mv
		var on = a if back == b else b
		if on.f.order != "hold" and on.f.order != "give":
			on.f.nudge += mv            # переможець іде слідом; хто тримає місце — лишається
	_separate(a, b, ax, pen)


## Кілька сутичок разом тягнуть загін у різні боки: складаємо все й посуваємо центр один раз, з розгоном, а не ривком.
func _ease_apart() -> void:
	for f in war.forms:
		if f.nudge == Vector2.ZERO and f.nudge_v == Vector2.ZERO:
			continue
		f.nudge_v = f.nudge_v.lerp(f.nudge, 0.3).limit_length(0.3 if f.charge_t > 0.0 else 0.11)
		if f.nudge_v.length_squared() < 0.000001:
			f.nudge_v = Vector2.ZERO
		f.c += f.nudge_v
		f.nudge = Vector2.ZERO


func _separate(a, b, ax: Vector2, pen: float) -> void:
	# піки тримають ворога на відстані, доки стрій цілий
	var gap: float = 1.1 * minf(a.order, b.order) if a.role == "pike" and b.role == "pike" else 0.2
	var over := pen - 2.4 + gap
	if over > 0.0:
		# місце звільняє той, хто вліз: оборонець стоїть, де стояв
		var ga: bool = a.f.order in ["attack", "move"]
		var gb: bool = b.f.order in ["attack", "move"]
		var k := 0.5 if ga == gb or a.role == "cav" or b.role == "cav" else (1.0 if ga else 0.0)
		var s := minf(over, 0.02 if a.f.breaking or b.f.breaking else 0.35)     # хто відривається, того не виштовхує
		a.f.nudge -= ax * s * k
		b.f.nudge += ax * s * (1.0 - k)


## Хто кого тисне: 1 — a жене b, −1 — навпаки, біля нуля — стоять. Для позначок на полі; кінноту тут не міряємо.
func sway(a, b) -> float:
	var pa := _force(a, war.side_hit(a, b))
	var pb := _force(b, war.side_hit(b, a))
	return clampf((pa - pb) / maxf(0.01, pa + pb) * 3.0, -1.0, 1.0)


func _force(b, sd: String) -> float:
	var k: float = {"pike": 1.0, "halberd": 0.6, "sword": 0.5}.get(b.role, 0.25)
	var dp := minf(float(war.B["DEPTH_MAX"]), b.depth())
	if b.allround:
		dp *= 0.6
	var v: float = k * (1.0 + 0.06 * dp) * (0.55 + 0.45 * b.order) * clampf(b.f.morale / 70.0, 0.5, 1.15) * float(b.f.md()["push"]) * b.f.quality * war.serry.press(b)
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
		var i := Dice.r.randi() % int(b.n)
		var d: float = b.pos[i].distance_squared_to(from)
		if d < bd:
			bd = d
			best = i
	return best


## Як падає: 0 підламались ноги, 1 на коліна й долілиць, 2 крутнуло вбік, 3 схопивсь за живіт і осів назад, 4 добитий на коліні;
## вершник: 0 разом із конем, 6 зсунувся з сідла, а кінь помчав, 7 кінь запоров передніми й перекинув через голову.
func _way(b, cause: String, push: Vector3, way: int) -> int:
	if b.role == "cav":
		if way == 6:
			return 6
		return [0, 6, 6, 7][Dice.r.randi() % 4] if cause != "pike" and cause != "stakes" else [0, 7, 7][Dice.r.randi() % 3]
	if push.y >= 1.0:
		return 0
	if way >= 0:
		return way
	return [0, 1, 2, 3, 0, 3][Dice.r.randi() % 6]


const GRUDGE := 0.67       # «погана війна»: страху від утрат на третину менше, бо пощади однаково не буде

## push — куди й як сильно відкидає тіло (y — вгору), м/с.
func _kill(b, i: int, cause: String, fear: float, by, push := Vector3.ZERO, way := -1) -> void:
	# полководець падає не першим: доки є охорона, його заступають
	if b.f.is_gen and not b.f.gen_lost and b.n <= 12 and Dice.r.randf() < 1.0 / b.n:
		war.land._lose_general(b.f, "dead")
	var who := [b.st[i].x, b.seeds[i], b.slot_dep[i] if i < b.slot_dep.size() else 9.0, _way(b, cause, push, way)]
	if war.afoot._unhorse(b, i, cause, push):
		who[3] = 8          # кінь тікає, а вершник уже на ногах
	war.steady._coh_loss(b, fear)
	var p: Vector2 = b.kill_at(i)
	var cell := clampi(int((p.y + 300.0) / 1.5), 0, 399) * 400 + clampi(int((p.x + 300.0) / 1.5), 0, 399)
	if bodies.is_empty():
		bodies.resize(400 * 400)
	bodies[cell] = 1
	war.events.append({"k": "dead", "p": p, "v": push, "role": b.role, "f": b.f.id, "who": who})
	if b.staff == "":          # капітани й музика в силі загону не рахуються
		b.f.losses[cause] = int(b.f.losses.get(cause, 0)) + 1
	# товариш упав від удару ззаду чи збоку — це страшніше, ніж у чесному бою лицем до лиця
	if by != null and war.land.bad_war(b.f, by):
		fear *= GRUDGE
	# кінна сутичка: рубаються довше, ніж тримався б стрій піхоти за таких утрат
	if b.role == "cav" and by != null and by.is_cav() and not cause in ["shot", "hunt"]:
		fear *= float(war.B["RIDERS"])
	b.f.unnerve(float(war.B["LOSS"]) / b.f.n0 * fear * (1.0 + float(war.B["BEHIND"]) * b.f.behind), {"shot": "shot", "cannon": "cannon", "own": "own", "stakes": "pikes"}.get(cause, "melee"))
	if by != null:
		by.kills += 1


# ---------- Дух ----------

func _morale(f, dt: float) -> void:
	f.behind = maxf(f.flanked, f.behind - dt / 6.0)
	for b in f.blocks:
		b.shake = maxf(0.0, b.shake - float(war.B["SHAKE_DECAY"]) * (0.55 + 0.6 * b.coh) * b.f.drill(1.6) * dt)
		var slop: float = float(war.B["SLOP"]) * (6.0 if b.role == "cav" else (3.0 if b.role != "pike" else 1.0))
		b.order = clampf(1.0 - maxf(0.0, b.dev - slop) / float(war.B["BREAK_DEV"]) - b.shake, 0.0, 1.0)
		if not b.contact:
			b.lock_t = maxf(0.0, b.lock_t - dt * 2.0)
		if b.contact and b.role in ["pike", "cav"] and b.order < 0.6:
			f.unnerve((0.6 - b.order) / 0.6 * float(war.B["DISORDER"]) * float(b.n) / f.men() * dt * 3.0, "loose")
	if f.engaged:
		f.fatigue = minf(100.0, f.fatigue + dt * 0.5)
	if f.flanked > 0.0:
		f.unnerve(float(war.B["FLANKED"]) * f.flanked * dt, "flank")
	elif f.engaged and f.fatigue > 50.0:
		f.unnerve((f.fatigue - 50.0) * 0.012 * dt, "tired")
	if not f.engaged:
		f.morale = minf(f.morale0, f.morale + float(war.B["RECOVER"]) * f.staff_rec * dt)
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
	war.events.append({"k": "rout", "p": f.c, "side": f.side})
	if f.is_gen:
		war.land._lose_general(f, "fled")
	else:
		# що зламало саме зараз; втрати за весь бій (reason) кажуть «розбили ядрами», коли гармати давно мовчать
		var broke: String = f.woes()
		war.tell(f, "%s: втеча з поля (%s)" % [f.name, broke if broke != "" else reason(f)])
	for o in war.forms:
		if o == f or not o.active():
			continue
		var d: float = o.c.distance_to(f.c)
		if o.side == f.side and d < 110.0:
			# страх доходить хвилею: хто далі, той побачить пізніше
			o.dread.append([war.t + d / 28.0, float(war.B["ROUT_NEAR"]) * (0.4 if f.is_guns() else 1.0)])
			o.dread.sort_custom(func(p, q): return p[0] < q[0])
		elif o.side != f.side and d < 60.0:
			o.morale = minf(o.morale0, o.morale + 6.0)
	war.mood._on_rout(f)


const REASONS := {
	"shot": "розстріляли вогнем", "cannon": "розбили ядрами", "pike": "зламали в тиску пік",
	"blade": "порубали мечники й алебарди", "cav": "потоптала кіннота", "hunt": "добили в погоні", "own": "постріляли свої", "stakes": "розбились об кілки",
}


## Головна причина втрат — для журналу й підсумку «чому програв».
func reason(f) -> String:
	var best := ""
	var m := 0
	for k in f.losses:
		if not k in ["hunt", "fled", "taken"] and int(f.losses[k]) > m:
			m = int(f.losses[k])
			best = k
	if best == "pike" and f.is_cav():
		return "полягли на піках"
	return REASONS.get(best, "забракло духу")
