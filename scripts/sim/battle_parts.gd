class_name WarParts
extends WarSystem
## Роз'єднання формацій: частина стає окремим загоном зі своїм духом, наказами й шикуваннями, а потім може вернутися в стрій.
## Загін — така сама Formation, лише з однією частиною й посиланням parent.


## Опис самостійного загону з однієї частини: шикування з "_parts", місце — рівно в центрі.
func _solo_def(b) -> Dictionary:
	var d: Dictionary = war.FORMS["_parts"][b.role].duplicate(true)
	if not b.f.knows("hedgehog"):
		d["modes"].erase("hedgehog")
	for m in d["modes"]:
		var at: Dictionary = d["modes"][m]["at"]
		at["x"] = 0
		at["y"] = 0
		if not at.has("cols") and not at.has("hollow"):
			at["cols"] = b.cols if not b.layout.has("hollow") else ceili(sqrt(b.n) * 1.3)
		d["modes"][m]["at"] = {b.id: at}
	return d


## У строю поменшало частин. Лишилась одна — вона теж воює як окремий загін, але під корогвою формації.
func _shrink(f) -> void:
	if f.blocks.size() == 1 and f.full.is_empty() and f.orig.size() > 1:
		var b = f.blocks[0]
		f.recenter()
		f.full = f.def
		f.full_wide = f.wide
		f.def = f.def.duplicate()
		f.def["modes"] = _solo_def(b)["modes"]
		f.wide = 1.0
		f.mode = "battle"
		f.pivot = Vector2.ZERO
		f.set_mode("battle", false, true)
	else:
		f.recenter()


## Стрільців, яких не вчили діяти окремо, від пік не відірвеш.
func may_split(b) -> bool:
	return not b.role in ["shot", "musket"] or b.f.knows("sleeves")


## Відокремити частину. Повертає новий загін (або саму формацію, якщо ділити нічого).
func split_part(b):
	var f = b.f
	if not f.active() or b.n == 0 or f.blocks.size() < 2 or not may_split(b):
		return f
	var d := _solo_def(b)
	var keep := float(d["morale"])
	if b.crew.has("captain") and b.crew["captain"].n > 0:
		keep = minf(1.0, keep * float(f.culture.get("part", 1.05)))
	d["color"] = f.def["color"]
	d["flag"] = f.def["flag"]
	d["nation"] = f.name
	d["file"] = f.def.get("file", 1)      # відокремлений рукав стріляє так, як його вчили
	var g := Formation.new()
	war.next_id += 1
	g.id = war.next_id
	g.side = f.side
	g.type = "part"
	g.unit = "part"
	g.def = d
	g.name = d["name"]
	g.parent = f
	g.home = f.orig.find(b)
	g.stance = f.stance
	g.quality = f.quality
	g.disc = f.disc
	g.fatigue = f.fatigue
	g.fire = f.fire
	g.skirmish = f.skirmish
	g.shell = f.shell
	g.tongue = f.tongue
	g.auto = f.auto
	g.serry = f.serry
	g.alert = f.alert
	g.culture = f.culture
	g.doctrine = f.doctrine
	g.perks = null if f.perks == null else f.perks.filter(func(p): return p in ["countermarch", "shelter"])
	g.counter = f.counter
	if f.perks != null:
		g.xp = f.xp
	g.morale0 = f.morale0 * keep
	g.morale = f.morale * keep
	f.blocks.erase(b)
	f.n0 -= b.n0
	g.n0 = b.n0
	g.blocks = [b]
	g.orig = [b]
	g.c = b.c
	g.face = b.face
	g.dest = b.c
	b.tuck = 0.0
	b.tuck_y = 0.0
	b.f = g
	g.set_mode("battle", false, true)
	_shrink(f)
	war.forms.append(g)
	war.by_id[g.id] = g
	return g


func can_rejoin(g) -> bool:
	return g.parent != null and not g.lost and g.active() and g.parent.active() and not g.engaged


## Вернути загін у стрій: люди самі дійдуть до своїх місць.
func rejoin(g):
	if not can_rejoin(g):
		return g
	var f = g.parent
	var b = g.blocks[0]
	var a := float(f.men())
	var k := float(b.n)
	var back: float = g.morale / maxf(1.0, g.morale0) * f.morale0
	f.morale = (f.morale * a + back * k) / maxf(1.0, a + k)
	f.fatigue = (f.fatigue * a + g.fatigue * k) / maxf(1.0, a + k)
	f.n0 += b.n0
	f.kills += g.kills
	for c in g.losses:
		f.losses[c] = int(f.losses.get(c, 0)) + int(g.losses[c])
	b.f = f
	var at: int = f.blocks.size()
	for i in f.blocks.size():
		if f.orig.find(f.blocks[i]) > g.home:
			at = i
			break
	f.blocks.insert(at, b)
	g.blocks = []
	g.gone = true
	war.forms.erase(g)
	for o in war.forms:
		if o.target == g:
			o.target = f
	if not f.full.is_empty():
		f.def = f.full
		f.full = {}
		f.wide = f.full_wide
		if not f.def["modes"].has(f.mode):
			f.mode = "battle"
	f.recenter()
	return f


## Загони, що колись були частинами формації f і ще живі.
func children(f) -> Array:
	return war.forms.filter(func(g): return g.parent == f and g.active())
