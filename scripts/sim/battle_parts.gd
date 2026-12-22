extends "res://scripts/sim/battle_men.gd"
## Роз'єднання формацій: частина стає окремим загоном зі своїм духом, наказами й шикуваннями, а потім може вернутися в стрій.
## Загін — така сама Formation, лише з однією частиною й посиланням parent.


## Відокремити частину. Повертає новий загін (або саму формацію, якщо ділити нічого).
func split_part(b):
	var f = b.f
	if not f.active() or b.n == 0 or f.blocks.size() < 2:
		return f
	var tpl: Dictionary = FORMS["_parts"][b.role]
	var d := tpl.duplicate(true)
	for m in d["modes"]:
		var at: Dictionary = d["modes"][m]["at"]
		at["x"] = 0
		at["y"] = 0
		if not at.has("cols") and not at.has("hollow"):
			at["cols"] = b.cols if not b.layout.has("hollow") else ceili(sqrt(b.n) * 1.3)
		d["modes"][m]["at"] = {b.id: at}
	d["color"] = f.def["color"]
	d["flag"] = f.def["flag"]
	d["nation"] = f.name
	var g := Formation.new()
	next_id += 1
	g.id = next_id
	g.side = f.side
	g.type = "part"
	g.def = d
	g.name = d["name"]
	g.parent = f
	g.home = f.orig.find(b)
	g.stance = f.stance
	g.quality = f.quality
	g.fatigue = f.fatigue
	g.fire = f.fire
	g.morale0 = f.morale0 * float(tpl["morale"])
	g.morale = f.morale * float(tpl["morale"])
	f.blocks.erase(b)
	f.n0 -= b.n0
	g.n0 = b.n0
	g.blocks = [b]
	g.orig = [b]
	g.c = b.c
	g.face = b.face
	g.dest = b.c
	b.f = g
	g.set_mode("battle")
	f.refresh_radius()
	forms.append(g)
	by_id[g.id] = g
	return g


func can_rejoin(g) -> bool:
	return g.parent != null and g.active() and g.parent.active() and not g.engaged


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
	forms.erase(g)
	for o in forms:
		if o.target == g:
			o.target = f
	f.set_mode(f.mode)
	return f


## Загони, що колись були частинами формації f і ще живі.
func children(f) -> Array:
	return forms.filter(func(g): return g.parent == f and g.active())
