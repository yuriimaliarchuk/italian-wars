extends "res://scripts/sim/battle_skirmish.gd"
## Рух і бій окремих бійців. Хто далеко від ворога — тримає стрій (block.tick_men).
## Хто поруч — діє сам (block.tick_fight): тут для них будуються сітки сусідів, а потім рахуються вбиті.

const Shared := preload("res://scripts/sim/men_shared.gd")
const DUEL := 1.8       # у парі б'ється лише один на одного, тож удари важать більше

var threads := true
var sh := Shared.new()
var glist: Array = []              # частини, поруч із якими ворог


func _men_step() -> void:
	sh.tick += 1
	var jobs: Array = []
	glist = []
	for f in forms:
		if f.gone:
			continue
		for b in f.blocks:
			if b.n > 0:
				jobs.append(b)
				if b.was_near and not b.near and f.active():
					b.reslot()          # бій скінчився: стаємо до ладу найкоротшою дорогою
				b.was_near = b.near
				if b.near and f.active() and not done:
					b.gid = glist.size()
					glist.append(b)
				else:
					b.near = false
					b.duel.fill(-1)
	for b in jobs:
		_prepare(b)
	if nat != null:
		nat.step(jobs, glist, sh.tick, sh.where.size())
		_apply_native()
		_land(nat.fly_all(jobs, TICK), jobs)
		return
	if not glist.is_empty():
		_grids()
	if threads and jobs.size() > 3:
		var g := WorkerThreadPool.add_group_task(func(i: int) -> void: jobs[i].run_job(), jobs.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(g)
	else:
		for b in jobs:
			b.run_job()
	_pair_up()
	_apply_hits()


## Усе, що потоку треба знати про формацію, — у типізовані поля частини: до самої формації він не звертається.
func _prepare(b) -> void:
	var f = b.f
	var spd: float = base_speed(f) * (float(B["RUN"]) * float(f.md()["speed"]) * 1.35 if f.run and not f.routed else 1.45) + 0.8
	b.sh = sh
	b.j_role = b.CODE[b.role]
	b.j_side = f.side
	b.j_routed = f.routed
	b.j_speed = spd * (1.15 if f.routed else 1.0)
	b.j_charge = f.is_cav() and f.charge_t > 0.0
	b.j_aim_gid = f.tpart.gid if f.tpart != null and f.tpart.near else -1
	b.j_lane = 0
	b.j_flee = f.evading or b.react == "shelter"
	if b.aim != Vector2.ZERO and t - b.last_fire < 9.0 and f.md()["fire"] in ["roll", "caracole"]:
		b.j_lane = 2 if f.is_cav() else 1
	b.j_ditch = not ditch.is_empty() and not f.routed and seg_dist(b.c, ditch[0], ditch[1]) < b.hw + b.hd + 12.0
	if b.j_ditch:
		b.j_da = ditch[0]
		b.j_dab = Vector2(ditch[1]) - Vector2(ditch[0])
		b.j_dw = float(ditch[2]) * float(ditch[2])


func _grids() -> void:
	var gp := PackedVector2Array()
	for b in glist:
		b.gbase = gp.size()
		gp.append_array(b.pos.slice(0, b.n))
	var m := gp.size()
	var blk := PackedInt32Array()
	var ang := PackedFloat32Array()
	var cav := PackedByteArray()
	var gduel := PackedInt32Array()
	var next := PackedInt32Array()
	var fnext := PackedInt32Array()
	blk.resize(m)
	ang.resize(m)
	cav.resize(m)
	gduel.resize(m)
	next.resize(m)
	fnext.resize(m)
	var where: PackedInt32Array = sh.where
	where.fill(-1)
	var heads: Array = [PackedInt32Array(), PackedInt32Array()]
	for s in 2:
		var h0 := PackedInt32Array()
		h0.resize(200 * 200)
		h0.fill(-1)
		heads[s] = h0
	var fhead := PackedInt32Array()
	fhead.resize(400 * 400)
	fhead.fill(-1)
	var role := PackedInt32Array()
	var order := PackedFloat32Array()
	var single := PackedByteArray()
	for gi in glist.size():
		var b = glist[gi]
		role.append(b.j_role)
		order.append(b.order)
		single.append(1 if b.is_single() else 0)
		var h: PackedInt32Array = heads[b.f.side]
		var sa: PackedFloat32Array = b.slot_ang
		var bd: PackedInt32Array = b.duel
		var bu: PackedInt32Array = b.uid
		var fa: float = b.face.angle()
		var cv := 1 if b.role == "cav" else 0
		var g0: int = b.gbase
		for i in range(g0, g0 + int(b.n)):
			var p := gp[i]
			blk[i] = gi
			cav[i] = cv
			ang[i] = fa + sa[i - g0]
			gduel[i] = bd[i - g0]
			where[bu[i - g0]] = i
			var x := p.x + 300.0
			var y := p.y + 300.0
			var ec := clampi(int(y / 3.0), 0, 199) * 200 + clampi(int(x / 3.0), 0, 199)
			next[i] = h[ec]
			h[ec] = i
			var fc := clampi(int(y / 1.5), 0, 399) * 400 + clampi(int(x / 1.5), 0, 399)
			fnext[i] = fhead[fc]
			fhead[fc] = i
		heads[b.f.side] = h
	sh.pos = gp
	sh.blk = blk
	sh.ang = ang
	sh.cav = cav
	sh.duel = gduel
	sh.where = where
	sh.role = role
	sh.order = order
	sh.single = single
	sh.head0 = heads[0]
	sh.head1 = heads[1]
	sh.next = next
	sh.fhead = fhead
	sh.fnext = fnext


## Хто кого викликав і чи той іще вільний. Пара тримається, доки обидва живі й поруч.
func _pair_up() -> void:
	for b in glist:
		for a in b.ask_me.size():
			var me: int = b.ask_me[a]
			var he: int = b.ask_he[a]
			if sh.duel[me] >= 0 or sh.duel[he] >= 0:
				continue
			var v = glist[sh.blk[he]]
			var um: int = b.uid[me - b.gbase]
			var uh: int = v.uid[he - v.gbase]
			sh.duel[me] = uh
			sh.duel[he] = um
			b.duel[me - b.gbase] = uh
			v.duel[he - v.gbase] = um


func number_men() -> void:
	var k := 0
	for f in forms:
		for b in f.blocks:
			for i in b.n:
				b.uid[i] = k
				k += 1
	var w := PackedInt32Array()
	w.resize(k)
	w.fill(-1)
	sh.where = w


func _shove(e: int, v: Vector2) -> void:
	var b = glist[sh.blk[e]]
	b.vel[e - b.gbase] += v


## Убиті й відкинуті за цей тик. Індекси дійсні лише зараз, тож у кожній частині йдемо з кінця.
func _apply_hits() -> void:
	var dead := {}          # спільний індекс → [хто вбив, поштовх]
	for b in glist:
		for i in b.shove_who.size():
			_shove(b.shove_who[i], b.shove_v[i])
		for i in b.hit_who.size():
			var who: int = b.hit_who[i]
			if who < 0:
				dead[b.gbase - who - 1] = [null, b.hit_v[i]]
			elif not dead.has(who):
				dead[who] = [b, b.hit_v[i]]
		var power := {}
		for i in range(0, b.strikes.size(), 3):
			var e: int = b.strikes[i]
			var sv: int = b.strikes[i + 1]
			var key: int = sh.blk[e] * 3 + sv
			if not power.has(key):
				power[key] = strike_power(b, glist[sh.blk[e]], sv)
			var dir: Vector2 = (sh.pos[e] - b.c).normalized()
			if randf() < float(power[key]) * (DUEL if b.strikes[i + 2] == 1 else 1.0):
				if not dead.has(e):
					dead[e] = [b, Vector3(dir.x, 0, dir.y) * randf_range(0.5, 2.0)]
			else:
				_shove(e, dir * randf_range(0.4, 1.8))
	if dead.is_empty():
		return
	var ids := dead.keys()
	ids.sort()
	ids.reverse()
	for g in ids:
		var v = glist[sh.blk[g]]
		var by = dead[g][0]
		_kill(v, g - v.gbase, CAUSE[by.role] if by != null else "pike", 1.0, by.f if by != null else null, dead[g][1])


## Те саме після кроку в native: там удари вже розкладені на [частина, номер у ній].
func _apply_native() -> void:
	var dead := {}          # частина * 100000 + номер → [хто вбив, поштовх]
	for b in glist:
		for i in range(0, b.shove_who.size(), 2):
			glist[b.shove_who[i]].vel[b.shove_who[i + 1]] += b.shove_v[i / 2]
		for i in range(0, b.hit_who.size(), 2):
			var gi: int = b.hit_who[i]
			if gi < 0:
				dead[b.gid * 100000 + b.hit_who[i + 1]] = [null, b.hit_v[i / 2]]
			else:
				var k: int = gi * 100000 + b.hit_who[i + 1]
				if not dead.has(k):
					dead[k] = [b, b.hit_v[i / 2]]
		var power := {}
		for i in range(0, b.strikes.size(), 4):
			var gi: int = b.strikes[i]
			var m: int = b.strikes[i + 1]
			var sv: int = b.strikes[i + 2]
			var v = glist[gi]
			if not power.has(gi * 3 + sv):
				power[gi * 3 + sv] = strike_power(b, v, sv)
			var dir: Vector2 = (v.pos[m] - b.c).normalized()
			if randf() < float(power[gi * 3 + sv]) * (DUEL if b.strikes[i + 3] == 1 else 1.0):
				if not dead.has(gi * 100000 + m):
					dead[gi * 100000 + m] = [b, Vector3(dir.x, 0, dir.y) * randf_range(0.5, 2.0)]
			else:
				v.vel[m] += dir * randf_range(0.4, 1.8)
	var ids := dead.keys()
	ids.sort()
	ids.reverse()
	for k in ids:
		var v = glist[k / 100000]
		var by = dead[k][0]
		_kill(v, k % 100000, CAUSE[by.role] if by != null else "pike", 1.0, by.f if by != null else null, dead[k][1])


## Куди прилетіли кулі й ядра за цей тик: [частина, номер, формація-стрілець, рід, швидкість xyz, модуль, чи насмерть].
func _land(h: PackedFloat32Array, jobs: Array) -> void:
	var dead: Array = []
	for i in range(0, h.size(), 9):
		var kind := int(h[i + 3])
		if h[i] < 0.0:
			events.append({"k": "ground" if h[i] > -1.5 else "tree", "p": Vector3(h[i + 4], h[i + 5], h[i + 6]), "kind": kind})
			continue
		var b = jobs[int(h[i])]
		var by = by_id.get(int(h[i + 2]))
		var v := Vector3(h[i + 4], 0, h[i + 6])
		if kind == 1:
			b.shake = minf(0.7, b.shake + 0.012)
			b.vel[int(h[i + 1])] += Vector2(-v.z, v.x).normalized() * (1.0 if randf() < 0.5 else -1.0) * float(B["JOLT_BALL"]) * randf()
		else:
			b.shake = minf(0.75, b.shake + (1.0 if h[i + 8] > 0.0 else 0.25) / maxf(20.0, b.n) * float(B["SHOT_SHAKE"]) * (float(B["SALVO_FEAR"]) if kind == 3 else 1.0))
		if h[i + 8] > 0.0:
			dead.append([int(h[i]), int(h[i + 1]), by, kind, v])
	# з кінця: убитий міняється місцем з останнім
	dead.sort_custom(func(a, c): return a[1] > c[1])
	for d in dead:
		var b = jobs[d[0]]
		var own: bool = d[2] != null and d[2].side == b.f.side
		var push: Vector3 = d[4].normalized() * randf_range(0.5, 1.8)
		if d[3] == 1:
			push = d[4].normalized() * randf_range(3, 8) + Vector3(randf_range(-2, 2), randf_range(2, 6.5), randf_range(-2, 2))
		_kill(b, d[1], "own" if own else ("shot" if d[3] in [0, 3] else "cannon"), [1.0, 1.6, 1.5, float(B["SALVO_FEAR"])][d[3]], null if own else d[2], push)


func base_speed(f) -> float:
	return float(B["SPEED_HORSE"] if f.is_cav() else (B["SPEED_GUN"] if f.is_guns() else B["SPEED_FOOT"]))
