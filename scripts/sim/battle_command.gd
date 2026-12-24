class_name WarCommand
extends WarSystem
## Ворог теж ділить формації: рукави в обхід із вогнем, алебарди в погоню за чужими окремими стрільцями.
## Відокремлений загін пам'ятає, навіщо пішов (f.job), і вертається, коли справу зроблено або припекло.

const FLANK_GAP := 42.0


## Чи час щось відокремити. Не частіше ніж раз на SPLIT_WAIT секунд.
func _ai_split(f, foe) -> void:
	if f.blocks.size() < 3 or war.t < f.split_t or f.stance == "hold" or f.morale < f.morale0 * 0.45 or f.md().get("closed", false) and f.type != "battaglia":
		return
	if _enemy_cav_near(f, 120.0):
		return
	# чужі стрільці ходять самі — послати на них рубак
	var stray = _stray_shooters(f, 85.0)
	if stray != null:
		for b in f.blocks:
			if b.role in ["halberd", "sword"] and not b.contact:
				_send(f, b, "hunt", stray, 1.0)
				war.say(f.side, "%s: загін пішов на ваших стрільців" % f.name if war.ai_sides[f.side] and not war.ai_sides[1 - f.side] else "%s: загін пішов на стрільців" % f.name)
				return
	var d: float = f.c.distance_to(foe.c)
	if foe.is_cav() or foe.type == "part" or d > 150.0 or d < 45.0:
		return
	var want := 0
	match f.type:
		"brigade": want = 1
		"tercio": want = 2 if not foe.has_shot() else 1
		"colunela": want = 1
	if want == 0 or f.engaged:
		return
	# у обхід ідуть задні рукави: передні лишаються прикривати піки
	var back: Array = f.blocks.filter(func(b): return b.role in ["shot", "musket"] and war.parts.may_split(b) and b.ammo > 0 and b.n > b.n0 / 2)
	if back.size() < 2:
		return
	back.sort_custom(func(a, b): return a.off.y < b.off.y)
	for i in mini(want, back.size() - 1):
		var b = back[i]
		var sd := 1.0 if (b.c - foe.c).dot(foe.right()) >= 0.0 else -1.0
		if i == 1 and want == 2:
			sd = -signf(sd)
		_send(f, b, "flank", foe, sd)
	war.say(f.side, "%s: рукави пішли в обхід" % f.name)


func _send(f, b, job: String, foe, sd: float) -> void:
	var g = war.parts.split_part(b)
	if g == f:
		return
	g.job = job
	g.target = foe
	g.ai_side = sd
	g.ai_wait = 0.0
	g.ai_t = 0.0
	f.split_t = war.t + float(war.B["SPLIT_WAIT"])


func _enemy_cav_near(f, r: float) -> bool:
	for o in war.forms:
		if o.side != f.side and o.active() and o.is_cav() and o.c.distance_to(f.c) < r + f.body:
			return true
	return false


func _stray_shooters(f, r: float):
	for o in war.forms:
		if o.side != f.side and o.active() and o.type == "part" and o.has_shot() and o.c.distance_to(f.c) < r + f.body:
			return o
	return null


## Розум відокремленого загону.
func _ai_part(f) -> void:
	f.ai_wait += war.ai.AI_STEP
	var home_ok: bool = f.parent != null and not f.lost and f.parent.active()
	var foe = f.target if f.target != null and f.target.active() else null
	if f.job != "home":
		var scared: bool = f.morale < f.morale0 * 0.4 or f.men() < f.n0 * 0.45
		if f.has_shot() and _enemy_cav_near(f, 55.0):
			scared = true
		if home_ok and (scared or (war.skirmish.lone_shooters(f) and not f.has_shot()) or foe == null or f.ai_wait > 70.0 or (f.job == "hunt" and f.c.distance_to(f.parent.c) > 130.0)):
			f.job = "home"
	if f.job == "home" and home_ok:
		if f.engaged and f.role() != "shot" and f.role() != "musket":
			war.ai._hit(f, war.ai.nearest_foe(f))
			return
		if f.c.distance_to(f.parent.c) < f.parent.body + 22.0 and war.parts.can_rejoin(f):
			war.parts.rejoin(f)
			return
		war.ai._go(f, f.parent.c - f.parent.face * (f.parent.body * 0.5), f.parent.face, true)
		return
	if foe == null:
		foe = war.ai.nearest_foe(f)
		if foe == null:
			return
	if f.job == "hunt" or not f.has_shot():
		war.ai._hit(f, foe, f.c.distance_to(foe.c) < 60.0 and f.fatigue < 70.0)
		return
	# рукав в обході: стати збоку від ворога на добрий постріл
	var d: float = f.c.distance_to(foe.c) - minf(foe.body, 30.0)
	if d < 16.0 and not f.engaged:
		war.ai._go(f, f.c + (f.c - foe.c).normalized() * 28.0, (foe.c - f.c).normalized(), true)
		return
	var pt: Vector2 = foe.c + foe.right() * f.ai_side * (minf(foe.body, 34.0) + FLANK_GAP) + foe.face * 6.0
	if f.order == "move" and f.c.distance_to(pt) > 14.0 and not (d < 55.0 and f.ai_wait > 14.0):
		war.ai._go(f, pt, (foe.c - pt).normalized())
	elif f.c.distance_to(pt) > 46.0 and f.ai_wait < 22.0:
		war.ai._go(f, pt, (foe.c - pt).normalized())
	else:
		var keep = foe
		war.ai._halt(f, (foe.c - f.c).normalized())
		f.target = keep
