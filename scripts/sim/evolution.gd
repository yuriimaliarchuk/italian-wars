extends RefCounted
## Перебудова, як на муштрі: хто лишається, хто йде, коли рушає і якою дорогою. Рахується раз, на команду;
## далі план (block.ev, по EV чисел на місце) веде кожного модуль (men.cpp).
##   ширше — задні ряди розходяться в боки своєю шеренгою, крайні перші, і виходять у лінію;
##   глибше — крайні ряди відступають назад і заходять за спини;
##   квадрат, клин — кожен на найближче вільне місце, хвилею.
## Решта стоїть. Ціна — час: поки шикуються, піки вгору й ніхто не стріляє (battle_evolve.gd).

const EV := 6            # крок: 0 — на місці, 1 — чекає команди, 2 — до повороту, 3 — до місця; скільки чекати; поворот x, y; звідки x, y


## old_hd — пів глибини до перебудови: перша шеренга лишається, де стояла.
static func plan(b, quick := false) -> void:
	b.ev = PackedFloat32Array()
	b.ev_left = 0
	b.ev_n = 0
	if b.n < 2:
		return
	var fw: Vector2 = b.face
	var rt := Vector2(-fw.y, fw.x)
	# план рахує в рівній сітці, тож глибину стискаємо, а наприкінці розтягуємо назад
	var ky: float = 1.0 if b.layout.has("hollow") else b.sp / b.spy
	var men := PackedVector2Array()
	men.resize(b.n)
	for i in b.n:
		var d: Vector2 = b.pos[i] - b.c
		men[i] = Vector2(d.dot(rt), d.dot(fw) * ky)
	var sp: float = b.sp
	var slots: PackedVector2Array = Transform2D(0.0, Vector2(1.0, ky), 0.0, Vector2.ZERO) * b.slots
	var who := PackedInt32Array()      # місце → хто на ньому стоятиме
	who.resize(b.n)
	who.fill(-1)
	# --- хто вже стоїть, де треба, той не йде нікуди
	var cell := {}
	for i in b.n:
		cell[Vector2i((slots[i] / sp).round())] = i
	var near: Array = []
	for i in b.n:
		var k := Vector2i((men[i] / sp).round())
		for y in range(-1, 2):
			for x in range(-1, 2):
				var s: int = cell.get(k + Vector2i(x, y), -1)
				if s >= 0:
					var d: float = men[i].distance_to(slots[s])
					if d < sp * 0.8:
						near.append([d, i, s])
	near.sort_custom(func(a, c): return a[0] < c[0])
	var used := PackedByteArray()
	used.resize(b.n)
	for q in near:
		if used[q[1]] == 0 and who[q[2]] < 0:
			who[q[2]] = q[1]
			used[q[1]] = 1
	var go: Array = []
	var free: Array = []
	for i in b.n:
		if used[i] == 0:
			go.append(i)
		if who[i] < 0:
			free.append(i)
	if go.is_empty():
		b._permute(who)
		return
	var ev := PackedFloat32Array()
	ev.resize(b.n * EV)
	var lag: float = 1.0 / b.f.drill(1.0)          # вишколені рушають дружніше
	if b.layout.has("cols"):
		_files(men, slots, go, free, who, ev, sp, lag, b)
	else:
		_nearest(men, slots, go, free, who, ev, sp, lag, b)
	b._permute(who)
	if quick:
		return
	if ky != 1.0:
		for i in range(0, ev.size(), EV):
			ev[i + 3] /= ky
			ev[i + 5] /= ky
	b.ev = ev
	b.ev_left = go.size()
	b.ev_n = go.size()
	b.ev_t = 0.0


## Шеренгами й рядами: лівим — ліві місця, правим — праві; у кожній шерензі крайній іде на крайнє, тож ніхто нікого не перетинає.
static func _files(men, slots, go: Array, free: Array, who, ev, sp: float, lag: float, b) -> void:
	var mx := 0.0
	var fx := 0.0
	for i in go:
		mx += absf(men[i].x)
	for i in free:
		fx += absf(slots[i].x)
	var out := fx > mx           # розходяться в боки чи заходять за спини
	go.sort_custom(func(a, c): return men[a].x < men[c].x)
	free.sort_custom(func(a, c): return slots[a].x < slots[c].x)
	var left := 0
	if out:
		for i in free:
			left += 1 if slots[i].x < -0.01 else 0
	else:
		for i in go:
			left += 1 if men[i].x < -0.01 else 0
	for part: Array in [[go.slice(0, left), free.slice(0, left)], [go.slice(left), free.slice(left)]]:
		var g: Array = part[0]
		var s: Array = part[1]
		if g.is_empty():
			continue
		var row := func(v: Vector2) -> int: return roundi(-v.y / sp * 2.0)
		g.sort_custom(func(a, c):
			var ra: int = roundi(-men[a].y / sp)
			var rc: int = roundi(-men[c].y / sp)
			return ra < rc or ra == rc and absf(men[a].x) < absf(men[c].x))
		s.sort_custom(func(a, c): return row.call(slots[a]) < row.call(slots[c]) or row.call(slots[a]) == row.call(slots[c]) and absf(slots[a].x) < absf(slots[c].x))
		var far := 0.0
		var top := -INF
		var low := INF
		for i in g:
			far = maxf(far, absf(men[i].x))
			top = maxf(top, men[i].y)
			low = minf(low, men[i].y)
		for q in g.size():
			var a: Vector2 = men[g[q]]
			var z: Vector2 = slots[s[q]]
			who[s[q]] = g[q]
			var e: int = s[q] * EV
			var wait := 0.0
			var via := Vector2(z.x, a.y)
			if out:
				wait = (far - absf(a.x)) / sp * 0.13 + (top - a.y) / sp * 0.16
			else:
				via = Vector2(a.x, z.y)
				wait = (a.y - low) / sp * 0.18 + absf(a.x) / sp * 0.03
			ev[e] = 1.0
			ev[e + 1] = 0.35 + (minf(wait, 4.5) + b.seeds[g[q]] * 0.25) * lag
			ev[e + 2] = via.x
			ev[e + 3] = via.y
			ev[e + 4] = a.x
			ev[e + 5] = a.y


## Без рядів: найкоротші дороги для всіх разом (вони не перетинаються), рушають хвилею від найближчих до свого місця.
static func _nearest(men, slots, go: Array, free: Array, who, ev, sp: float, lag: float, b) -> void:
	var p := PackedVector2Array()
	var q := PackedVector2Array()
	for i in go:
		p.append(men[i])
	for i in free:
		q.append(slots[i])
	var pick: PackedInt32Array = ClassDB.instantiate("BattleNative").assign(p, q)
	for k in go.size():
		var s: int = free[pick[k]]
		who[s] = go[k]
		var a: Vector2 = p[k]
		var z: Vector2 = slots[s]
		var e := s * EV
		ev[e] = 1.0
		ev[e + 1] = 0.35 + (minf(a.distance_to(z) / sp * 0.12, 3.0) + b.seeds[go[k]] * 0.4) * lag
		ev[e + 2] = z.x
		ev[e + 3] = z.y
		ev[e + 4] = a.x
		ev[e + 5] = a.y
