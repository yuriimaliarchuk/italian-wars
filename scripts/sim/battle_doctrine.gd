class_name WarDoctrine
extends WarSystem
## Перки доктрини в бою (що вони таке — doctrine.gd і data/doctrines.json). Загін без доктрини (f.perks == null) воює, як раніше.
## Активні не мають перезарядки: їх обмежують час на перешикування, набої та ризик.
## Режими (контрмарш, їжак) загін із самостійністю (U) вмикає сам, і що досвідченіший, то вчасніше. Разові наказує лише гравець.

## З якої відстані (частка звичайної) рекрути … ветерани помічають загрозу.
const ALERT := [0.45, 0.85, 1.0, 1.15]


## Активні перки загону для кнопок: [{id, name, kind, on, can, why, gain, cost}].
func abilities(f) -> Array:
	var out: Array = []
	if f.perks == null or f.doctrine == "":
		return out
	for p in f.perks:
		var q: Dictionary = Doctrine.ALL[f.doctrine]["perks"][p]
		if q["kind"] == "passive":
			continue
		var why := _why_not(f, p)
		out.append({"id": p, "name": q["name"], "kind": q["kind"], "on": ability_on(f, p), "can": why == "", "why": why, "gain": q["gain"], "cost": q["cost"]})
	return out


func ability_on(f, p: String) -> bool:
	match p:
		"countermarch": return f.counter
		"sleeves": return not _sent(f).is_empty()
	return f.mode == p


## Чому зараз не можна. Порожньо — можна.
func _why_not(f, p: String) -> String:
	if not f.active():
		return "загін розбито"
	if war.phase.deploying and p in ["sleeves", "forlorn"]:
		return "спершу почни бій"
	match p:
		"sleeves":
			if _sent(f).is_empty() and _sleeves(f).is_empty():
				return "нема кого вислати"
		"forlorn":
			if f.forlorn:
				return "ватага вже пішла"
			if _dopp(f) == null:
				return "нема кого вислати"
			if _near_foot(f, 400.0) == null:
				return "ворога не видно"
	if _perk_mode(f, p):
		if not f.has_mode(p):
			return "для цього потрібен цілий стрій"
		if f.engaged and f.mode != p and f.def["modes"][p].get("closed", false):
			return "у сутичці так не перешикуватись"
	return ""


## Чи цей перк — окреме шикування.
func _perk_mode(f, p: String) -> bool:
	return Doctrine.ALL[f.doctrine]["perks"][p].has("mode")


func use_ability(f, p: String) -> void:
	if f.perks == null or not p in f.perks:
		return
	var why := _why_not(f, p)
	if why != "":
		war.refuse(f, why)
		return
	match p:
		"countermarch":
			f.counter_hand = true          # гравець вирішив сам: самостійність більше не чіпає
			set_counter(f, not f.counter)
		"sleeves":
			var out := _sent(f)
			if out.is_empty():
				_send_sleeves(f)
			else:
				for g in out:
					war.parts.rejoin(g)
				war.say(f.side, "%s: рукави вертаються до пік" % f.name)
		"forlorn":
			_send_forlorn(f)
		_:
			war.order_mode(f, "battle" if f.mode == p else p)


## Котити вогонь рядами чи дати залп. Передні ряди заряджені не всі, тому залп після контрмаршу не миттєвий.
func set_counter(f, on: bool) -> void:
	if f.counter == on:
		return
	f.counter = on
	for b in f.blocks:
		if b.role in ["shot", "musket"] and not on and b.n > 0:
			b.fire_t = maxf(b.fire_t, war.fire._reload_foot(b) * float(war.fire.VOLLEY_RANKS - 1) / b.rank_count())
	for g in war.parts.children(f):
		g.counter = on


func _sleeves(f) -> Array:
	var a: Array = f.blocks.filter(func(b): return b.role in ["shot", "musket"] and b.n > 8 and not b.contact)
	a.sort_custom(func(x, y): return x.off.y > y.off.y)
	return a.slice(0, 2) if f.blocks.size() > 2 else []


func _sent(f) -> Array:
	return war.parts.children(f).filter(func(g): return g.has_shot() or war.skirmish.lone_shooters(g))


func _send_sleeves(f) -> void:
	var look: Vector2 = f.face
	for b in _sleeves(f):
		var g = war.parts.split_part(b)
		if g != f:
			war.order_move(g, g.c + look * 28.0, look)
	war.say(f.side, "%s: рукави пішли вперед" % f.name)


func _dopp(f):
	if f.blocks.size() < 2:
		return null
	for b in f.blocks:
		if b.role == "halberd" and b.n > 8 and not b.contact:
			return b
	return null


## Найближча видима ворожа піхота.
func _near_foot(f, far: float):
	var best = null
	var bd := far
	for o in war.forms:
		if o.side != f.side and o.active() and war.known(o) and not o.is_cav() and not o.is_guns():
			var d: float = f.c.distance_to(o.c)
			if d < bd:
				bd = d
				best = o
	return best


func _send_forlorn(f) -> void:
	var foe = _near_foot(f, 400.0)
	var g = war.parts.split_part(_dopp(f))
	if foe == null or g == f:
		return
	f.forlorn = true
	g.lost = true
	g.name = "Пропаща ватага"
	g.job = "hunt"
	g.morale0 = f.morale0 * 1.05
	g.morale = g.morale0
	war.order_attack(g, foe, true)
	g.run = true
	war.say(f.side, "%s: пропаща ватага пішла вперед!" % f.name)


func _react_all(dt: float) -> void:
	for f in war.forms:
		if f.perks != null and f.active() and f.think_t - dt <= 0.0 and not war.phase.deploying:
			_drill(f)
	war.auto._react_all(dt)


func _drill(f) -> void:
	for b in f.blocks:
		# удар застав рукав посеред ротації: задні ще заряджають, передні йдуть назад
		if b.contact and not b.was_hit and f.counter and war.t - b.rot_t < 4.0:
			b.shake = minf(0.9, b.shake + 0.3)
		b.was_hit = b.contact
	if not (f.auto or war.ai_sides[f.side]):
		return
	if "countermarch" in f.perks and not f.counter_hand and f.parent == null and f.xp > 0:
		# бувалі зупиняють ротацію й зустрічають піхоту залпом, рекрути захоплюються
		var foe = war.auto._threat(f, false, (34.0 if not f.counter else 26.0) * ALERT[f.xp])
		set_counter(f, foe == null)
	if war.ai_sides[f.side] and "forlorn" in f.perks and not f.forlorn and not f.engaged and _dopp(f) != null:
		var foe2 = _near_foot(f, 95.0)
		if foe2 != null and foe2.type != "part":
			_send_forlorn(f)


func _alert(f) -> float:
	return 1.0 if f.perks == null else ALERT[clampi(f.xp, 0, 3)]
