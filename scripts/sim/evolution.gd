extends RefCounted
## Перебудова, як на муштрі: хто лишається, хто йде, коли рушає і якою дорогою. Рахується раз, на команду;
## далі план (block.ev, по EV чисел на місце) веде кожного модуль (men.cpp).
##   ширше — задні ряди розходяться в боки своєю шеренгою, крайні перші, і виходять у лінію;
##   глибше — крайні ряди відступають назад і заходять за спини;
##   квадрат, клин — кожен на найближче вільне місце, хвилею.
## Решта стоїть. Ціна — час: поки шикуються, піки вгору й ніхто не стріляє (battle_evolve.gd).

const EV := 6            # крок: 0 — на місці, 1 — чекає команди, 2 — до повороту, 3 — до місця, 5 — чекає, щоб іти крізь піки, 4 — іде поміж рядами; скільки чекати; поворот x, y; звідки x, y


## old_hd — пів глибини до перебудови: перша шеренга лишається, де стояла.
static func plan(b, quick := false) -> void:
	b.ev_far = false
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
		# місця стоять рівно посередині клітинок, тож два можуть заокруглитись в одну: тримаємо списком
		cell.get_or_add(Vector2i((slots[i] / sp).round()), []).append(i)
	var near: Array = []
	for i in b.n:
		var k := Vector2i((men[i] / sp).round())
		for y in range(-1, 2):
			for x in range(-1, 2):
				for s: int in cell.get(k + Vector2i(x, y), []):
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


## Частина переходить на інший бік основи (кругом: мечники були ззаду — мають бути ззаду й тепер). b.c і b.face — уже нові.
## Кожен іде сам, просто й своєю дорогою: крізь піки — поміж їхніми рядами, по одному ряду в проміжок.
static func cross(b, core) -> void:
	b.ev = PackedFloat32Array()
	b.ev_left = 0
	b.ev_n = 0
	if b.n == 0:
		return
	var fw: Vector2 = b.face
	var rt := Vector2(-fw.y, fw.x)
	var men := PackedVector2Array()
	var mean := Vector2.ZERO
	var home := Vector2.ZERO
	for i in b.n:
		var d: Vector2 = b.pos[i] - b.c
		men.append(Vector2(d.dot(rt), d.dot(fw)))
		mean += men[i] / b.n
		home += b.slots[i] / b.n
	# хто в якому кутку частини стояв, той там і стане: дороги рівнобіжні
	var p := PackedVector2Array()
	var q := PackedVector2Array()
	for i in b.n:
		p.append(men[i] - mean)
		q.append(b.slots[i] - home)
	var pick: PackedInt32Array = ClassDB.instantiate("BattleNative").assign(p, q)
	var way := (home - mean).normalized()
	var lead := -INF
	for i in b.n:
		lead = maxf(lead, men[i].dot(way))
	# квадрат основи в наших осях
	var o := Vector2((core.c - b.c).dot(rt), (core.c - b.c).dot(fw))
	var turn: float = fw.angle_to(core.face)
	var along: bool = absf(sin(turn)) < 0.2       # ряди основи дивляться туди ж, куди й ми
	var half := Vector2(core.hw, core.hd) if absf(sin(turn)) < 0.7 else Vector2(core.hd, core.hw)
	var box := Rect2(o - half, half * 2.0).grow(0.4)
	var lanes := {}
	if along and absf(way.y) > 0.9 and not core.layout.has("hollow"):
		var files := {}
		for i in b.n:
			files[roundi(men[i].x / b.sp * 2.0)] = true
		var xs: Array = files.keys()
		xs.sort()
		var last := -999
		var was := -999
		for x: int in xs:
			if x - was >= 2:           # менше — це той самий ряд, лише трохи збитий
				last = maxi(last + 1, roundi((x * b.sp * 0.5 - o.x) / core.sp + core.cols * 0.5))
				was = x
			lanes[x] = o.x + (last - core.cols * 0.5) * core.sp
	var ev := PackedFloat32Array()
	ev.resize(b.n * EV)
	var who := PackedInt32Array()
	who.resize(b.n)
	var lag: float = 1.0 / b.f.drill(1.0)
	for i in b.n:
		var s: int = pick[i]
		who[s] = i
		var a: Vector2 = men[i]
		var z: Vector2 = b.slots[s]
		var via := z
		var step := 1.0
		if not lanes.is_empty() and _meets(a, z, box):
			step = 5.0
			via = Vector2(lanes[roundi(a.x / b.sp * 2.0)], o.y + signf(way.y) * (half.y + 0.9))
		elif lanes.is_empty() and _meets(a, z, box):
			via = _corner(a, z, box.grow(0.5 + b.seeds[i] * 0.8))      # декому з крайніх дорога зачіпає ріг
		var e := s * EV
		ev[e] = step
		# навскіс стрій на ходу ще й повертається й тіснішає посередині: розтягуємо його в дорозі
		ev[e + 1] = 0.3 + ((lead - a.dot(way)) * (0.2 if lanes.is_empty() and absf(way.x) > 0.3 else 0.09) + b.seeds[i] * 0.15) * lag
		ev[e + 2] = via.x
		ev[e + 3] = via.y
		ev[e + 4] = a.x
		ev[e + 5] = a.y
	b._permute(who)
	b.ev_far = true
	b.ev = ev
	b.ev_left = b.n
	b.ev_n = b.n
	b.ev_t = 0.0


static func _meets(a: Vector2, z: Vector2, box: Rect2) -> bool:
	if box.has_point(a) or box.has_point(z):
		return false
	var c := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for k in 4:
		if Geometry2D.segment_intersects_segment(a, z, c[k], c[(k + 1) % 4]) != null:
			return true
	return false


static func _corner(a: Vector2, z: Vector2, box: Rect2) -> Vector2:
	var best := z
	var least := INF
	for c: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
		var l := a.distance_to(c) + c.distance_to(z)
		if l < least:
			least = l
			best = c
	return best


## Чи є частині куди перейти навпростець: просто крізь ряди основи (кругом) або повз неї. Інакше — дугою, як у battle._toward.
static func straight(b, core, to: Vector2) -> bool:
	if absf((b.c - core.c).angle_to(to - core.c)) > 2.6:
		return not core.layout.has("hollow")
	var o := Transform2D(core.face.angle() + PI / 2.0, core.c).affine_inverse()
	return not _meets(o * b.c, o * to, Rect2(-core.hw, -core.hd, core.hw * 2.0, core.hd * 2.0))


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
