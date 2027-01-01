class_name WarMerge
extends WarSystem
## Злиття розбитих загонів: два поріділі стають одним повним. Досвідченіші йдуть у перші ряди,
## дух і втома — середні за людьми, а новий стрій ще й підбадьорює.

const MERGE_FRAC := 0.8        # зливати є сенс, коли бодай один утратив п'яту частину


## Чи можна влити f у g.
func can_merge(f, g) -> bool:
	if f == g or f.side != g.side or not f.active() or not g.active() or f.engaged or g.engaged or f.is_gen or g.is_gen or f.is_guns() or g.is_guns():
		return false
	if f.is_cav() != g.is_cav() or f.is_cav() and (f.orig[0].pistol != g.orig[0].pistol or f.orig[0].carbine != g.orig[0].carbine or f.orig[0].heft != g.orig[0].heft) or f.orig[0].xbow != g.orig[0].xbow:
		return false
	if f.type == "part" and f.orig[0].role != g.orig[0].role and g.blocks.size() == 1:
		return false
	return _room(f, g) >= mini(8, f.men()) and (f.men() < f.n0 * MERGE_FRAC or g.men() < g.n0 * MERGE_FRAC)


## Скільки людей f знайдуть місце в g.
func _room(f, g) -> int:
	var s := 0
	for r in ["pike", "shot", "musket", "sword", "halberd", "cav"]:
		var have := 0
		var free := 0
		for b in f.blocks:
			if b.role == r:
				have += b.n
		for b in g.blocks:
			if b.role == r:
				free += b.n0 - b.n
		s += mini(have, free)
	return s


## Найкраща пара серед вибраних: [хто йде, до кого]. Порожньо — зливати нема чого.
func merge_pair(list: Array) -> Array:
	var best: Array = []
	var bs := -INF
	for f in list:
		for g in list:
			if can_merge(f, g):
				var s: float = _room(f, g) + g.morale - f.c.distance_to(g.c) * 0.5
				if s > bs:
					bs = s
					best = [f, g]
	return best


## Наказ: сходитись і злитись. Скільки пар знайшлось.
func order_merge(list: Array) -> int:
	var left := list.duplicate()
	var k := 0
	while true:
		var p := merge_pair(left)
		if p.is_empty():
			return k
		left.erase(p[0])
		left.erase(p[1])
		k += 1
		war.order_move(p[0], p[1].c - p[1].face * (p[1].body * 0.6), p[1].face)
		p[0].merge_to = p[1]
		if p[1].order == "move":
			war.order_halt(p[1])
		war.tell(p[0], "%s: ідуть злитися з «%s»" % [p[0].name, p[1].name])
	return k


func _merging() -> void:
	for f in war.forms:
		var g = f.merge_to
		if g == null:
			continue
		if not can_merge(f, g):
			f.merge_to = null
			continue
		if f.c.distance_to(g.c) < f.body + g.body + 4.0:
			merge(f, g)
		elif f.order == "move" and f.dest.distance_to(g.c) > g.body + 12.0:
			f.dest = g.c - g.face * (g.body * 0.6)


## Влити f у g негайно.
func merge(f, g) -> void:
	var a := float(g.men())
	var moved := 0
	var best = f if f.xp > g.xp or f.xp == g.xp and f.morale0 > g.morale0 + 2.0 else g
	var vets := {}
	for b in best.blocks:
		for i in b.n:
			vets[b.uid[i]] = true
	for b in f.blocks:
		# спершу в таку саму частину, тоді в будь-яку того самого роду
		var to: Array = g.blocks.filter(func(x): return x.role == b.role)
		to.sort_custom(func(x, y): return x.id == b.id and y.id != b.id or (x.id == b.id) == (y.id == b.id) and x.n < y.n)
		for x in to:
			var k := mini(b.n, x.n0 - x.n)
			if k > 0:
				x.ammo = roundi(float(x.ammo * x.n + b.ammo * k) / (x.n + k))
				x.take(b, k)
				moved += k
		if b.n > 0:
			b.rebuild()
			b.reslot()
	if moved == 0:
		f.merge_to = null
		return
	var q := moved / (a + moved)
	g.morale0 = lerpf(g.morale0, f.morale0, q)
	g.morale = minf(g.morale0, lerpf(g.morale, f.morale, q) + 8.0)
	g.fatigue = lerpf(g.fatigue, f.fatigue, q)
	g.xp = roundi(lerpf(g.xp, f.xp, q))
	g.disc = lerpf(g.disc, f.disc, q)
	g.rallied = g.rallied and f.rallied
	g.rested = false
	g.set_mode(g.mode, false, true)
	for b in g.blocks:
		b.lead(vets)
	f.merge_to = null
	war.tell(g, "%s: злились, тепер їх %d" % [g.name, g.men()])
	war.events.append({"k": "rally", "p": g.c, "side": g.side})
	if f.men() == 0:
		f.gone = true
		f.merged = true
		f.engaged = false
		for o in war.forms:
			if o.target == f:
				o.target = g
	else:
		f.set_mode(f.mode, false, true)


## Комп'ютер зливає те, що від загонів лишилось, коли поруч тихо.
func _plan(side: int) -> void:
	war.plan._plan(side)
	var weak: Array = war.forms.filter(func(f): return f.side == side and f.active() and not f.engaged and f.merge_to == null and f.type != "part" and f.men() < f.n0 * 0.55 and not war.plan._foe_near(f, 70.0))
	if weak.size() < 2:
		return
	var p := merge_pair(weak)
	if not p.is_empty() and p[0].c.distance_to(p[1].c) < 130.0:
		order_merge(p)
