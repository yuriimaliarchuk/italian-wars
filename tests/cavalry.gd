extends Node
## Кіннота так, як нею керує гравець: права кнопка по ворогу й наказ іти крізь ворожий стрій.
## Чи є розгін, удар, чи грузне в рукопашній і скільки вершників проходить наскрізь. godot --headless --path . res://tests/cavalry.tscn [-- --trace]
const Battle := preload("res://scripts/sim/battle.gd")


func _ready() -> void:
	Battle.load_data()
	var trace := "--trace" in OS.get_cmdline_user_args()
	for what in ["атака", "марш крізь"]:
		for foe in ["arquebus", "tercio", "landsknecht", "battaglia", "dutch", "gendarmes"]:
			for side in ["чоло", "бік"]:
				var r := run(what, foe, side, trace)
				print("%-10s %-11s %-5s швидкість при ударі %4.1f м/с · удар %s · за 4 с на екрані впало %d · без діла вершників %d%% → %d%% · у рукопашній %4.1f с · наскрізь %3d%% · ворог −%d, коні −%d%s" % [what, foe, side, r["v"], "так" if r["charge"] else "НІ ", r["quick"], r["idle0"], r["idle1"], r["eng"], r["through"], r["foe"], r["own"], r["end"]])
	get_tree().quit()


static func run(what: String, foe: String, side: String, trace := false) -> Dictionary:
	seed(5)
	Battle.BATTLES["_c"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": "gendarmes", "x": 0, "y": 120}, {"type": "gendarmes", "x": -280, "y": 280}], "army1": [{"type": foe, "x": 0, "y": 0}, {"type": "gendarmes", "x": 280, "y": 280}]}
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_c")
	var c = s.forms[0]
	var f = s.forms[2]
	c.quality = 1.0
	f.quality = 1.0
	if side == "бік":
		f.face = Vector2(1, 0)
		f.dest_face = f.face
		for b in f.blocks:
			b.face = f.face
			b.c = f.c + f.right() * b.off.x + f.face * b.off.y
			b.snap()
	s.order_hold(f)
	f.auto = false; f.alert = false
	if what == "атака":
		s.order_attack(c, f, false)
		c.run = c.hurry
	else:
		s.order_move(c, Vector2(0, -120), Vector2(0, -1), false)
	var out := {"v": 0.0, "charge": false, "eng": 0.0, "through": 0, "foe": 0, "own": 0, "end": "", "quick": 0, "idle0": 0, "idle1": 0}
	var hit := -1.0
	var was: Vector2 = c.blocks[0].mean
	while s.t < 60.0 and not s.done and c.active() and f.active():
		s.tick()
		s.events.clear()
		if c.engaged:
			out["eng"] += 0.05
			if hit < 0.0:
				hit = s.t
				var v := 0.0
				for u in c.blocks[0].vel:
					v += u.length() / c.blocks[0].n
				out["v"] = v
		out["charge"] = out["charge"] or c.clash_t > 0.0
		if trace and fmod(s.t, 1.0) < 0.05:
			print("   %4.1f y %6.1f наказ %-6s біг %s розгін %.1f удар %.1f рукопашна %s лад %.2f ворог %d коні %d" % [s.t, c.c.y, c.order, c.run, c.moved, c.charge_t, c.engaged, c.cohesion(), f.men(), c.men()])
		# темп на екрані вдвічі повільніший за розрахунок
		if hit > 0.0 and absf(s.t - hit - 2.0) < 0.026:
			out["quick"] = f.n0 - f.men()
			out["idle0"] = idle(c, f)
		if hit > 0.0 and absf(s.t - hit - 5.0) < 0.026:
			out["idle1"] = idle(c, f)
		if hit > 0.0 and s.t > hit + 8.0:
			break
	var b = c.blocks[0]
	for i in b.n:
		if b.pos[i].y < f.c.y - (f.blocks[0].hd if side == "чоло" else f.blocks[0].hw) - 4.0:
			out["through"] += 1
	out["through"] = 100 * out["through"] / maxi(1, b.n)
	out["foe"] = f.n0 - f.men()
	out["own"] = c.n0 - c.men()
	out["end"] = "" if c.active() and f.active() else (" · ворог утік" if c.active() else " · кіннота втекла")
	return out


## Частка вершників, що стоять, і ворога поруч нема.
static func idle(c, f) -> int:
	var b = c.blocks[0]
	var k := 0
	for i in b.n:
		var near := false
		for e in f.blocks:
			for j in e.n:
				if e.pos[j].distance_squared_to(b.pos[i]) < 16.0:
					near = true
					break
			if near:
				break
		if not near and b.vel[i].length() < 1.5:
			k += 1
	return 100 * k / maxi(1, b.n)
