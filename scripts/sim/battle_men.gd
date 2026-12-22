extends "res://scripts/sim/battle_react.gd"
## Рух і бій окремих бійців. Хто далеко від ворога — тримає стрій (block.tick_men).
## Хто поруч — діє сам (block.tick_fight): тут для них будуються сітки сусідів, а потім рахуються вбиті.

var threads := true
var tick_no := 0
# спільні масиви тих, хто поруч із ворогом
var gp := PackedVector2Array()
var gb := PackedInt32Array()       # чия це частина (індекс у glist)
var gcav := PackedByteArray()
var glist: Array = []
var ehead: Array = [PackedInt32Array(), PackedInt32Array()]     # клітинки 3 м, окремо кожна сторона
var enext := PackedInt32Array()
var gduel := PackedInt32Array()    # з ким б'ється кожен (номер бійця) або −1
var where := PackedInt32Array()    # номер бійця → індекс у спільних масивах або −1
var fhead := PackedInt32Array()    # клітинки 1,5 м, усі разом
var fnext := PackedInt32Array()


func _men_step() -> void:
	tick_no += 1
	var jobs: Array = []
	glist = []
	for f in forms:
		if f.gone:
			continue
		for b in f.blocks:
			if b.n > 0:
				jobs.append(b)
				if b.near and f.active() and not done:
					b.gid = glist.size()
					glist.append(b)
				else:
					b.near = false
					b.duel.fill(-1)
	if not glist.is_empty():
		_grids()
	if threads and jobs.size() > 3:
		var g := WorkerThreadPool.add_group_task(func(i: int): _men_job(jobs[i]), jobs.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(g)
	else:
		for b in jobs:
			_men_job(b)
	_pair_up()
	_apply_hits()


func _grids() -> void:
	gp = PackedVector2Array()
	for b in glist:
		b.gbase = gp.size()
		gp.append_array(b.pos.slice(0, b.n))
	var m := gp.size()
	gb.resize(m)
	gduel.resize(m)
	where.fill(-1)
	gcav.resize(m)
	enext.resize(m)
	fnext.resize(m)
	for s in 2:
		ehead[s].resize(200 * 200)
		ehead[s].fill(-1)
	fhead.resize(400 * 400)
	fhead.fill(-1)
	for gi in glist.size():
		var b = glist[gi]
		var h: PackedInt32Array = ehead[b.f.side]
		var cv := 1 if b.role == "cav" else 0
		for i in range(b.gbase, b.gbase + b.n):
			var p := gp[i]
			gb[i] = gi
			gcav[i] = cv
			gduel[i] = b.duel[i - b.gbase]
			where[b.uid[i - b.gbase]] = i
			var x := p.x + 300.0
			var y := p.y + 300.0
			var ec := clampi(int(y / 3.0), 0, 199) * 200 + clampi(int(x / 3.0), 0, 199)
			enext[i] = h[ec]
			h[ec] = i
			var fc := clampi(int(y / 1.5), 0, 399) * 400 + clampi(int(x / 1.5), 0, 399)
			fnext[i] = fhead[fc]
			fhead[fc] = i
		ehead[b.f.side] = h


func _men_job(b) -> void:
	var f = b.f
	var spd: float = base_speed(f) * (float(B["RUN"]) * float(f.md()["speed"]) * 1.35 if f.run and not f.routed else 1.45) + 0.8
	if b.near:
		b.tick_fight(TICK, self, spd)
		return
	var away := Vector2(0, 1.0 if f.side == 0 else -1.0)
	var nd: bool = not ditch.is_empty() and seg_dist(b.c, ditch[0], ditch[1]) < b.hw + b.hd + 12.0
	b.tick_men(TICK, f.routed, away, spd * (1.15 if f.routed else 1.0), ditch if nd and not f.routed else [])


## Хто кого викликав і чи той іще вільний. Пара тримається, доки обидва живі й поруч.
func _pair_up() -> void:
	for b in glist:
		for a in b.asks:
			var me: int = a[0]
			var he: int = a[1]
			if gduel[me] >= 0 or gduel[he] >= 0:
				continue
			var v = glist[gb[he]]
			var um: int = b.uid[me - b.gbase]
			var uh: int = v.uid[he - v.gbase]
			gduel[me] = uh
			gduel[he] = um
			b.duel[me - b.gbase] = uh
			v.duel[he - v.gbase] = um


func number_men() -> void:
	var k := 0
	for f in forms:
		for b in f.blocks:
			for i in b.n:
				b.uid[i] = k
				k += 1
	where.resize(k)


## Убиті й відкинуті за цей тик. Індекси дійсні лише зараз, тож у кожній частині йдемо з кінця.
func _apply_hits() -> void:
	var dead := {}          # спільний індекс → [хто вбив, поштовх]
	for b in glist:
		for s in b.shoves:
			var v = glist[gb[s[0]]]
			v.vel[s[0] - v.gbase] += s[1]
		for h in b.hits:
			if h[0] < 0:
				dead[b.gbase - h[0] - 1] = [null, h[1]]
			elif not dead.has(h[0]):
				dead[h[0]] = [b, h[1]]
	if dead.is_empty():
		return
	var ids := dead.keys()
	ids.sort()
	ids.reverse()
	for g in ids:
		var v = glist[gb[g]]
		var by = dead[g][0]
		_kill(v, g - v.gbase, CAUSE[by.role] if by != null else "pike", 1.0, by.f if by != null else null, dead[g][1])


func base_speed(f) -> float:
	return float(B["SPEED_HORSE"] if f.is_cav() else (B["SPEED_GUN"] if f.is_guns() else B["SPEED_FOOT"]))
