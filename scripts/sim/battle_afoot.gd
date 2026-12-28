class_name WarAfoot
extends WarSystem
## Вершник без коня. Кого стягнули гаком чи під ким упав кінь, той не конче мертвий: підводиться й б'ється пішки.
## Це не загін, а окремі люди (частина staff == "afoot" у кожного кінного загону). Стихло довкола — ловить коня й вертається в стрій.

const AFOOT := 24
const RISE := {"pike": 0.28, "blade": 0.45, "cav": 0.32, "stakes": 0.3, "shot": 0.18, "cannon": 0.0, "hunt": 0.0, "own": 0.2}


func muster_afoot() -> void:
	for f in war.forms:
		if f.is_cav():
			var h = f.blocks[0]
			var s = h.get_script().new()
			s.staff = "afoot"
			s.host = h
			s.look = "afoot"
			s.setup(f, {"id": "afoot", "role": "sword", "n": AFOOT, "pistol": false})
			s.set_layout({"x": 0, "y": 0, "cols": 6})
			s.n = 0
			s.c = Vector2.ZERO
			s.face = Vector2(1, 0)
			var who: Array = []
			who.resize(AFOOT)
			s.set_meta("prey", who)          # за ким іде: [частина, номер]
			var calm := PackedFloat32Array()
			calm.resize(AFOOT)
			s.set_meta("calm", calm)
			f.set_meta("afoot", s)
			war.crew.staff.append(s)


## Чи вижив вершник: тоді він стає на ноги там, де впав. Кличе _kill, поки тіло ще на місці.
func _unhorse(b, i: int, cause: String, push: Vector3) -> bool:
	if b.role != "cav" or b.staff != "" or not b.f.has_meta("afoot") or b.f.routed:
		return false
	var s = b.f.get_meta("afoot")
	if s.n >= AFOOT or Dice.r.randf() > float(RISE.get(cause, 0.0)):
		return false
	for a in ["slots", "slot_ang", "slot_dep"]:
		if s.get(a).size() < AFOOT:
			var q = s.get(a)
			q.resize(AFOOT)
			s.set(a, q)
	var k: int = s.n
	var p: Vector2 = b.pos[i]
	var side := Vector2(-sin(b.st[i].x), cos(b.st[i].x)) * (1.0 if Dice.r.randf() < 0.5 else -1.0)
	p += side * 0.9
	s.pos[k] = p
	s.prev[k] = p
	s.pp[k] = p
	s.vel[k] = Vector2(push.x, push.z) * 0.4
	s.seeds[k] = b.seeds[i]
	s.st[k] = Vector4(b.st[i].x, 0.0, 0.0, 0.0)
	s.slots[k] = p
	s.slot_ang[k] = b.st[i].x
	s.slot_dep[k] = 0.0
	s.pk[k] = 7
	s.pt[k] = s.DUR[7]
	s.cd[k] = Dice.r.randf_range(0.8, 1.6)
	s.uid[k] = 0
	s.get_meta("prey")[k] = null
	s.get_meta("calm")[k] = 0.0
	s.n += 1
	s.show_at(k, 7.0)
	return true


func _afoot_step(dt: float) -> void:
	for f in war.forms:
		if not f.has_meta("afoot"):
			continue
		var s = f.get_meta("afoot")
		if s.n > 0:
			_afoot_men(f, s, dt)


func _afoot_men(f, s, dt: float) -> void:
	var prey: Array = s.get_meta("prey")
	var calm: PackedFloat32Array = s.get_meta("calm")
	var dead: Array = []
	var gone: Array = []
	for i in s.n:
		if s.pk[i] == 7:
			s.slots[i] = s.pos[i]
			continue
		var p: Vector2 = s.pos[i]
		# не лізуть один на одного
		for k in s.n:
			var e: Vector2 = p - s.pos[k]
			var q2 := e.length_squared()
			if k != i and q2 < 1.0:
				s.vel[i] += (e / sqrt(q2) if q2 > 0.0001 else Vector2.from_angle(i * 2.4)) * (1.0 - sqrt(q2)) * 0.5
		var foe = prey[i]
		if (war.crowd.sh.tick + i * 3) % 10 == 0:
			foe = _foe_for(f, p)
			prey[i] = foe
		if foe != null and (foe[0].n <= foe[1] or not foe[0].f.active()):
			foe = null
			prey[i] = null
		if foe == null or f.routed:
			calm[i] += dt
			# до своїх; довго тихо й свої поруч — спіймав коня
			var home: Vector2 = f.blocks[0].c if f.blocks[0].n > 0 and not f.routed else p + f.flee * 20.0
			s.slots[i] = p + (home - p).limit_length(4.0) if p.distance_to(home) > 3.0 else p
			s.slot_ang[i] = (home - p).angle()
			if f.active() and not f.engaged and calm[i] > 6.0 and p.distance_to(f.blocks[0].c) < 22.0:
				gone.append([i, true])
			elif calm[i] > 45.0:
				gone.append([i, false])
			continue
		calm[i] = 0.0
		var q: Vector2 = foe[0].pos[foe[1]]
		var d := q - p
		var l := maxf(0.05, d.length())
		s.slot_ang[i] = d.angle()
		s.slots[i] = p + d / l * (l - 1.35) if l > 1.6 else (p - d / l * 0.5 if l < 1.0 else p)
		s.cd[i] -= dt
		if l < 1.9 and s.cd[i] <= 0.0 and s.pk[i] == 0:
			s.cd[i] = Dice.r.randf_range(1.1, 1.9)
			s.mo[i] = Dice.r.randi() % 4
			s.rx[i] = s.mo[i]
			s.pk[i] = 3
			s.pt[i] = s.DUR[3]
			var v = foe[0]
			if v.staff == "afoot":
				if Dice.r.randf() < 0.16 and foe[1] < v.n:
					_fell_afoot(v, foe[1])
					prey[i] = null
				else:
					v.strike_pose(foe[1], 5, 1.0, s.mo[i])
			elif v.role != "cav" and Dice.r.randf() < 0.13 * war.crowd._down(v, foe[1]):
				war.combat._kill(v, foe[1], "blade", 1.0, f, Vector3(d.x / l, 0, d.y / l), 2)
				prey[i] = null
			else:
				war.crowd._jolt(v, foe[1], d / l * Dice.r.randf_range(0.6, 1.4), s, false, s.mo[i])
		if l < 2.2 and Dice.r.randf() < 0.055 * dt * (1.6 if foe[0].role in ["halberd", "sword"] else 1.0):
			dead.append(i)
	s.set_meta("calm", calm)
	dead.reverse()
	for i in dead:
		if i < s.n:
			_fell_afoot(s, i)
	gone = gone.filter(func(g): return not g[0] in dead)
	gone.reverse()
	for g in gone:
		if g[0] < s.n:
			if g[1]:
				_remount(f, s, g[0])
			_drop_afoot(s, g[0])


func _fell_afoot(s, i: int) -> void:
	war.events.append({"k": "dead", "p": s.pos[i], "v": Vector3.ZERO, "role": "afoot", "f": s.f.id, "who": [s.st[i].x, s.seeds[i], 0.0, Dice.r.randi() % 4]})
	_drop_afoot(s, i)


func _drop_afoot(s, i: int) -> void:
	var last: int = s.n - 1
	if i < last:
		s._move_man(last, i)
		s.slots[i] = s.slots[last]
		s.slot_ang[i] = s.slot_ang[last]
		var prey: Array = s.get_meta("prey")
		prey[i] = prey[last]
		var calm: PackedFloat32Array = s.get_meta("calm")
		calm[i] = calm[last]
		s.set_meta("calm", calm)
	s.n -= 1


func _remount(f, s, i: int) -> void:
	var b = f.blocks[0]
	if b.n >= b.pos.size():
		return
	var k: int = b.n
	b.pos[k] = s.pos[i]
	b.prev[k] = s.pos[i]
	b.pp[k] = s.pos[i]
	b.vel[k] = Vector2.ZERO
	b.seeds[k] = s.seeds[i]
	b.st[k] = s.st[i]
	b.cd[k] = 1.0
	b.hot[k] = 0
	b.pk[k] = 0
	b.pt[k] = 0.0
	b.mo[k] = 0
	b.rx[k] = 0
	b.luck[k] = 1.0
	b.duel[k] = -1
	# номер бійця мусить бути вільний: беремо новий
	b.uid[k] = war.crowd.sh.where.size()
	war.crowd.sh.where.append(-1)
	b.n += 1
	b.rebuild()
	for c in ["blade", "pike", "cav", "shot", "stakes"]:
		if int(f.losses.get(c, 0)) > 0:
			f.losses[c] = int(f.losses[c]) - 1
			break


func _foe_for(f, p: Vector2):
	var best = null
	var bd := 11.0
	for o in war.forms:
		if o.side == f.side or not o.active():
			continue
		var l: Array = o.blocks if o.c.distance_to(p) < o.radius + 24.0 else []
		if o.has_meta("afoot"):
			l = l + [o.get_meta("afoot")]
		for b in l:
			if b.n == 0 or b.staff != "afoot" and b.c.distance_to(p) > b.hw + b.hd + 12.0:
				continue
			var i: int = war.nat.nearest(b.pos, b.pk, b.n, p, bd + 1.0)
			if i < 0:
				continue
			var d: float = b.pos[i].distance_to(p)
			if b.role == "pike" and b.lowered > 0.5:
				d = sqrt(d * d + 9.0)          # на вістря без потреби не лізуть
			if d < bd:
				bd = d
				best = [b, i]
	return best
