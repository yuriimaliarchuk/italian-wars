extends RefCounted
## Частина формації: піки, рукав стрільців, мечники, гармати чи кіннота.
## Тримає справжні позиції бійців у щільних масивах. Лад (order) рахується з того, наскільки
## бійці відхилились від своїх місць, тому повороти, рів і втрати псують стрій самі собою.

const SPACING := {"pike": 1.05, "shot": 1.15, "musket": 1.15, "sword": 1.1, "halberd": 1.1, "cav": 2.1, "gun": 1.9, "lightgun": 1.4}
const STRIDE := 16        # чисел на бійця в буфері MultiMesh: матриця 12 + custom 4

var f                      # формація-власник
var id := ""
var role := "pike"
var n0 := 0
var n := 0
var sp := 1.05
var c := Vector2.ZERO      # справжній центр частини
var drift := Vector2.ZERO  # швидкість самої частини
var off := Vector2.ZERO    # місце у формації: x праворуч, y вперед
var face := Vector2(0, -1)  # зазвичай як у формації; частина, що діє сама, дивиться на свого ворога
var aim := Vector2.ZERO     # куди цілимось; нуль — ніде
var react := ""            # "", melee, shelter — див. battle_react.gd
var foe                    # ворожа частина (melee) або кіннота (shelter)
var flank := 0.0           # з якого боку ворога заходимо
var layout := {}           # опис із formations.json → modes → at
var allround := false
var cols := 1
var hw := 1.0              # пів ширини
var hd := 1.0              # пів глибини

var pos := PackedVector2Array()
var prev := PackedVector2Array()
var vel := PackedVector2Array()        # швидкість кожного: інерція й поштовхи
var cd := PackedFloat32Array()         # за скільки боєць ударить знову
var uid := PackedInt32Array()          # незмінний номер бійця на весь бій
var duel := PackedInt32Array()         # номер супротивника в поєдинку або −1
var hot := PackedByteArray()           # 1 — бачить ворога поруч
var seeds := PackedFloat32Array()
var slots := PackedVector2Array()
var slot_ang := PackedFloat32Array()     # куди дивиться боєць відносно формації
var slot_dep := PackedFloat32Array()     # котрий він від краю (0 — перший)
var buf := PackedFloat32Array()
var _slots_n := 0

var dev := 0.0             # середнє відхилення від місця, м
var shake := 0.0           # струс від тиску, ядер, залпів
var order := 1.0
var near := false          # ворог поруч: бійці думають самі (tick_fight)
var gbase := 0             # де починаються наші бійці у спільних масивах бою
var gid := 0
var mean := Vector2.ZERO
var rag := 0.0             # наскільки на бігу рветься лінія, м
var hits: Array = []       # [кого, поштовх] — убиті цього тику (кого < 0 — сам себе)
var shoves: Array = []
var asks: Array = []       # [я, кого викликаю] — пари складає battle_men
var wide := 1.0            # розтягнення строю вшир (глибина — навпаки)
var rng := RandomNumberGenerator.new()
var lock_t := 0.0          # скільки піки вже впираються в піки
var contact := false
var front_contact := false
var lowered := 0.0         # піки: 0 — вгору, 1 — опущені
var fire_t := 0.0
var ammo := 0
var last_fire := -99.0
var target                 # частина, по якій стріляємо
var target_t := 0.0
var in_ditch := false


func setup(owner, d: Dictionary) -> void:
	f = owner
	id = d["id"]
	role = d["role"]
	n0 = int(d["n"])
	n = n0
	sp = SPACING[role]
	pos.resize(n)
	prev.resize(n)
	seeds.resize(n)
	vel.resize(n)
	cd.resize(n)
	hot.resize(n)
	uid.resize(n)
	duel.resize(n)
	duel.fill(-1)
	rng.seed = randi()
	buf.resize(n * STRIDE)
	for i in n:
		seeds[i] = randf()


## Б'ється поєдинками: усі, крім пікінерів і гармашів.
func is_single() -> bool:
	return role in ["sword", "halberd", "shot", "musket", "cav"]


func cav_role() -> bool:
	return role == "cav"


func is_shooter() -> bool:
	return role in ["shot", "musket", "gun", "lightgun"]


func set_layout(d: Dictionary, w := 1.0) -> void:
	layout = d
	wide = w
	off = Vector2(float(d["x"]) * w, float(d["y"]) / w)
	allround = bool(d.get("allround", false))
	rebuild()


## Перерахувати місця бійців під теперішню чисельність.
func rebuild() -> void:
	_slots_n = n
	slots.resize(n)
	slot_ang.resize(n)
	slot_dep.resize(n)
	if n == 0:
		return
	if layout.has("hollow"):
		_slots_hollow(int(round(float(layout["hollow"]) / sp)))
	elif layout.has("wedge"):
		_slots_wedge()
	else:
		cols = clampi(int(round(float(layout["cols"]) * wide)), 1, n)
		var rk := ceili(float(n) / cols)
		for i in n:
			var r := i / cols
			var row := mini(cols, n - r * cols)
			slots[i] = Vector2((i % cols - (row - 1) / 2.0) * sp, ((rk - 1) / 2.0 - r) * sp)
			slot_dep[i] = r
			slot_ang[i] = 0.0
		hw = cols * sp / 2.0
		hd = rk * sp / 2.0


## Квадрат із порожнечею k×k усередині: кільця ззовні досередини, крайні — перші.
func _slots_hollow(k: int) -> void:
	var s := k + 2
	while s * s - k * k < n:
		s += 2
	cols = s
	var i := 0
	var ring := 0
	while i < n and ring * 2 < s:
		var side := s - ring * 2
		var h := (side - 1) / 2.0
		for e in 4:
			for j in maxi(1, side - 1):
				if i >= n:
					break
				var a := j - h
				var p := Vector2(a, h)
				match e:
					1: p = Vector2(h, -a)
					2: p = Vector2(-a, -h)
					3: p = Vector2(-h, a)
				slots[i] = p * sp
				slot_dep[i] = ring if allround else (s - 1) / 2.0 - p.y
				slot_ang[i] = e * PI / 2.0 if allround else 0.0
				i += 1
		ring += 1
	hw = s * sp / 2.0
	hd = hw


func _slots_wedge() -> void:
	var i := 0
	var r := 0
	while i < n:
		var row := mini(2 + r * 3, n - i)
		for j in row:
			slots[i] = Vector2((j - (row - 1) / 2.0) * sp, -r * sp)
			slot_dep[i] = r
			slot_ang[i] = 0.0
			i += 1
		r += 1
	cols = 2 + (r - 1) * 3
	for j in n:
		slots[j].y += (r - 1) * sp / 2.0
	hw = cols * sp / 2.0 * 0.7
	hd = r * sp / 2.0


## Поставити всіх на місця одразу (розстановка).
func snap() -> void:
	face = f.face
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	c = f.c + rt * off.x + fw * off.y
	for i in n:
		pos[i] = c + rt * slots[i].x + fw * slots[i].y
		prev[i] = pos[i]


func depth() -> float:
	return float(n) / maxf(1.0, cols)


## Один боєць падає; його місце заступає задній (він справді йде туди пішки).
func kill_at(i: int) -> Vector2:
	var p := pos[i]
	n -= 1
	pos[i] = pos[n]
	prev[i] = prev[n]
	seeds[i] = seeds[n]
	vel[i] = vel[n]
	cd[i] = cd[n]
	hot[i] = hot[n]
	uid[i] = uid[n]
	duel[i] = duel[n]
	if _slots_n - n > maxi(4, _slots_n / 20):
		rebuild()
	return p


## Контрмарш: перший ряд відстрілявся й іде назад перезаряджати.
func countermarch() -> void:
	var k := mini(cols, n)
	if k <= 0 or n <= k:
		return
	pos = pos.slice(k, n) + pos.slice(0, k) + pos.slice(n)
	prev = prev.slice(k, n) + prev.slice(0, k) + prev.slice(n)
	vel = vel.slice(k, n) + vel.slice(0, k) + vel.slice(n)


## Поштовх довкола точки: ядро, кінь, вибух. Людей відкидає, і стрій розходиться сам собою.
func knock(p: Vector2, r: float, dir: Vector2, power: float) -> void:
	var r2 := r * r
	for i in n:
		var d := pos[i] - p
		var l2 := d.length_squared()
		if l2 < r2:
			var k := 1.0 - sqrt(l2) / r
			vel[i] += (dir + d.normalized() * 0.8) * power * k


## Крок усіх бійців. Викликається з потоків: чіпає лише дані цієї частини.
func tick_men(dt: float, routed: bool, away: Vector2, speed: float, ditch: Array) -> void:
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	var base := atan2(fw.y, fw.x)
	if aim != Vector2.ZERO:
		base = aim.angle()          # люди дивляться на ціль, хоч би як стояв ряд
	var stepv := speed * dt
	var sum := 0.0
	var k := 0
	var cx := c.x
	var cy := c.y
	var near_ditch := not ditch.is_empty()
	var da := Vector2.ZERO
	var dab := Vector2.ZERO
	var dl2 := 1.0
	var dw := 0.0
	if near_ditch:
		da = ditch[0]
		dab = Vector2(ditch[1]) - da
		dl2 = dab.length_squared()
		dw = ditch[2] * ditch[2]
	for i in n:
		var p := pos[i]
		var q := p
		var mv := 0.0
		var u0 := vel[i]
		var ang := base
		if routed:
			var s := seeds[i]
			var dir := away.rotated((s - 0.5) * 1.6)
			u0 = u0.lerp(dir * speed * (0.7 + s * 0.6), 0.18)
			q = p + u0 * dt
			mv = 1.0
			ang = dir.angle()
		else:
			var sl := slots[i]
			var ahead := sl.y + rag * (seeds[i] - 0.5) * 2.0
			var goal := Vector2(cx + rt.x * sl.x + fw.x * ahead, cy + rt.y * sl.x + fw.y * ahead)
			var d := goal - p
			var l := d.length()
			sum += minf(l, 8.0)
			var lim := speed
			if near_ditch:
				var u := clampf((p - da).dot(dab) / dl2, 0.0, 1.0)
				if (da + dab * u).distance_squared_to(p) < dw:
					lim *= 0.3 + seeds[i] * 0.35
			# тримається свого місця, але важить: розганяється й спиняється не вмить, кожен по-своєму
			var want := drift + d * 3.2
			var wl := want.length()
			if wl > lim:
				want *= lim / wl
			u0 += (want - u0) * (0.2 + seeds[i] * 0.22)
			if l < 0.05 and u0.length_squared() < 0.04:
				u0 = Vector2.ZERO
			q = p + u0 * dt
			mv = 1.0 if u0.length_squared() > 0.35 else 0.0
			ang = base + slot_ang[i]
		vel[i] = u0
		prev[i] = p
		pos[i] = q
		buf[k] = p.x
		buf[k + 3] = q.x
		buf[k + 8] = p.y
		buf[k + 11] = q.y
		buf[k + 12] = ang
		buf[k + 13] = mv
		buf[k + 14] = slot_dep[i]
		buf[k + 15] = seeds[i]
		k += STRIDE
	dev = sum / maxf(1.0, n)


const DUEL := 1.8       # у парі б'ється лише один на одного, тож удари важать більше
const REACH := {"pike": 3.0, "halberd": 1.9, "sword": 1.5, "shot": 1.4, "musket": 1.4, "cav": 2.3, "gun": 1.3, "lightgun": 1.3}
const LEASH := {"pike": 0.9, "halberd": 4.5, "sword": 5.0, "shot": 3.0, "musket": 3.0, "cav": 11.0, "gun": 0.5, "lightgun": 0.5}


## Крок бійців, біля яких є ворог: кожен сам знаходить противника, штовхається, б'є й ухиляється.
## Працює в потоці. Спільні масиви (sim.gp…) лише читає; убитих і поштовхи складає в hits і shoves.
func tick_fight(dt: float, sim, speed: float) -> void:
	hits.clear()
	asks.clear()
	shoves.clear()
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	var base := atan2(fw.y, fw.x)
	if aim != Vector2.ZERO:
		base = aim.angle()          # люди дивляться на ціль, хоч би як стояв ряд
	var gp: PackedVector2Array = sim.gp
	var gb: PackedInt32Array = sim.gb
	var gcav: PackedByteArray = sim.gcav
	var eh: PackedInt32Array = sim.ehead[1 - f.side]
	var en: PackedInt32Array = sim.enext
	var fh: PackedInt32Array = sim.fhead
	var fnx: PackedInt32Array = sim.fnext
	var blist: Array = sim.glist
	var gduel: PackedInt32Array = sim.gduel
	var where: PackedInt32Array = sim.where
	var single := is_single()
	var tgid: int = f.tpart.gid if f.tpart != null and f.tpart.near else -1
	var arm := 2.3 if cav_role() else 1.45     # відстань поєдинку
	var tick: int = sim.tick_no
	var cav := role == "cav"
	var reach: float = REACH[role]
	var leash: float = LEASH[role]
	var charging: bool = cav and f.charge_t > 0.0
	var power := {}
	var sum := 0.0
	var tot := Vector2.ZERO
	var k := 0
	var lim0 := speed * (0.45 if in_ditch else 1.0)
	var rself := 1.7 if cav else 0.8
	for i in n:
		var p := gp[gbase + i]
		var u0 := vel[i]
		var sl := slots[i]
		var ahead := sl.y + rag * (seeds[i] - 0.5) * 2.0
		var d := c + rt * sl.x + fw * ahead - p
		var l := d.length()
		var ang := base + slot_ang[i]
		var act := 0.0
		cd[i] -= dt
		# --- найближчий ворог ---
		var e := -1
		var el := 36.0
		var paired := false
		if duel[i] >= 0:
			var j := where[duel[i]]
			if j >= 0 and gduel[j] == uid[i] and p.distance_squared_to(gp[j]) < 49.0 and not charging:
				e = j
				el = p.distance_squared_to(gp[j])
				paired = true
			else:
				duel[i] = -1
		if paired:
			hot[i] = 1
		elif hot[i] == 1 or ((i + tick) & 3) == 0:
			var best := 36.0 if not single else 70.0
			var gx := clampi(int((p.x + 300.0) / 3.0), 1, 198)
			var gy := clampi(int((p.y + 300.0) / 3.0), 1, 198)
			for yy in range(gy - 1, gy + 2):
				for xx in range(gx - 1, gx + 2):
					var j := eh[yy * 200 + xx]
					while j >= 0:
						var q2 := p.distance_squared_to(gp[j])
						# вільний супротивник кращий за зайнятого
						var score := q2 if not single or gduel[j] < 0 else q2 + 30.0
						if gb[j] == tgid:
							score -= 14.0        # наказано бити саме цих
						if q2 < 36.0 and score < best:
							best = score
							el = q2
							e = j
						j = en[j]
			hot[i] = 1 if e >= 0 else 0
		var want := drift + d * 3.2
		var grip := 0.2 + seeds[i] * 0.22
		if e >= 0:
			var to := gp[e] - p
			el = sqrt(el)
			var dir := to / maxf(el, 0.01)
			var vb = blist[gb[e]]
			var va: float = vb.face.angle() + vb.slot_ang[e - vb.gbase]
			var facing := -dir.dot(Vector2(cos(va), sin(va)))      # 1 — дивиться на мене, −1 — спиною
			var sp := u0.length()
			ang = dir.angle()
			if el < reach + 0.8:
				act = 4.0 if role == "pike" else (3.0 if cd[i] < 0.22 else 2.0)
			# один на один: вільний викликає вільного; зайнятого чекають осторонь
			var busy := false
			if single and not paired and vb.is_single() and not charging:
				if gduel[e] >= 0:
					busy = true
				elif el < 4.5:
					asks.append([gbase + i, e])
			if cav and sp > 4.0 and el < 2.1 and u0.dot(dir) > 0.0:
				# кінь на повному ходу
				if vb.role in ["pike", "halberd"] and facing > 0.3 and vb.order > 0.3 + rng.randf() * 0.25:
					if rng.randf() < 0.32:
						hits.append([-1 - i, Vector3(u0.x, 2.5, u0.y) * 0.5])
					u0 = -u0 * 0.12
				elif cd[i] <= 0.0:
					cd[i] = 0.2
					var pk: float = {"cav": 0.22, "pike": 0.4, "sword": 0.4, "halberd": 0.35}.get(vb.role, 0.5)
					if rng.randf() < pk:
						hits.append([e, Vector3(u0.x * 0.5, rng.randf_range(1.5, 4.0), u0.y * 0.5)])
					else:
						shoves.append([e, u0 * 0.9 + Vector2(-dir.y, dir.x) * rng.randf_range(-5, 5)])
					u0 *= 0.45 if vb.role == "cav" else 0.78
			elif el <= reach:
				if cd[i] <= 0.0 and busy:
					cd[i] = rng.randf_range(1.0, 2.0)
				elif cd[i] <= 0.0:
					cd[i] = rng.randf_range(0.6, 1.3)
					var sv := 0 if facing > 0.25 else (2 if facing < -0.45 else 1)
					var key: int = vb.gid * 3 + sv
					var pw: float
					if power.has(key):
						pw = power[key]
					else:
						pw = sim.strike_power(self, vb, sv)
						power[key] = pw
					if rng.randf() < pw * (DUEL if paired else 1.0):
						hits.append([e, Vector3(dir.x, 0, dir.y) * rng.randf_range(0.5, 2.0)])
					else:
						shoves.append([e, dir * rng.randf_range(0.4, 1.8)])
					u0 += dir * rng.randf_range(0.8, 2.2)          # випад
				if not charging:
					want = drift + d * (1.6 if l < leash else 3.2)
			if paired:
				# кружляють один довкола одного, тримаючи відстань меча
				var turn := 0.55 if (mini(uid[i], duel[i]) & 1) == 0 else -0.55
				want = dir * (el - arm) * 2.6 + Vector2(-dir.y, dir.x) * turn + d * 0.08
			elif busy and el < 5.0:
				want = drift + dir * (el - 2.8) * 1.5
			elif charging:
				want = (fw * 0.75 + dir * 0.5) * lim0
				grip *= 0.5
			elif el > reach * 0.8 and l < leash:
				want = drift + dir * minf(lim0 * 0.7, (el - reach * 0.7) * 2.6)
			# --- тіла не проходять одне крізь одного ---
			var sx := clampi(int((p.x + 300.0) / 1.5), 1, 398)
			var sy := clampi(int((p.y + 300.0) / 1.5), 1, 398)
			var me := gbase + i
			var push := Vector2.ZERO
			for yy in range(sy - 1, sy + 2):
				for xx in range(sx - 1, sx + 2):
					var j := fh[yy * 400 + xx]
					while j >= 0:
						if j != me:
							var a := p - gp[j]
							var r := rself
							if gcav[j] == 1:
								r = 1.7 if cav else 1.35
							elif cav:
								r = 1.2
							elif paired and j != e:
								r = 1.2          # парі треба місце
							var a2 := a.length_squared()
							if a2 < r * r:
								a2 = sqrt(a2) + 0.001
								push += a / a2 * (r - a2) * (0.35 if cav and gcav[j] == 0 else (2.0 if gcav[j] == 1 else 1.0))
						j = fnx[j]
			u0 += push * 3.0
		elif charging:
			want = fw * lim0
			grip *= 0.5
		var wl := want.length()
		if wl > lim0:
			want *= lim0 / wl
		u0 += (want - u0) * grip
		var ul := u0.length()
		if ul > 16.0:
			u0 *= 16.0 / ul
		elif ul < 0.15 and l < 0.05:
			u0 = Vector2.ZERO
		var q := p + u0 * dt
		sum += minf(l, 8.0) if role == "pike" else minf(l, 4.0) * 0.5
		tot += q
		vel[i] = u0
		prev[i] = p
		pos[i] = q
		buf[k] = p.x
		buf[k + 3] = q.x
		buf[k + 8] = p.y
		buf[k + 11] = q.y
		buf[k + 12] = ang
		buf[k + 13] = 1.0 if ul > (2.6 if act > 0.0 else 0.6) else act
		buf[k + 14] = slot_dep[i]
		buf[k + 15] = seeds[i]
		k += STRIDE
	dev = sum / maxf(1.0, n)
	mean = tot / maxf(1.0, n)
