extends Node
## Удар кінноти по кожному роду військ: чоло, бік, тил. Скільки коней і ворогів полягло. godot --headless --path . res://tests/charge.tscn
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	for q in [["arquebus", "hold"], ["colunela", "hold"], ["tercio", "hold"], ["battaglia", "hold"], ["landsknecht", "hold"], ["battaglia", "move"], ["brigade", "hold"]]:
		for side in ["чоло", "бік", "тил"]:
			var out := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]; var why := {}; var n := 4
			for r in n:
				seed(r + 1)
				Battle.BATTLES["_c"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": q[0], "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}], "army1": [{"type": "gendarmes", "x": 0, "y": 90}, {"type": "gendarmes", "x": 280, "y": 280}]}
				var s = Battle.new(); s.ai_sides = [false, false]; s.setup("_c")
				var f = s.forms[0]; var c = s.forms[2]
				f.quality = 1.0; c.quality = 1.0
				var d: Vector2 = {"чоло": Vector2(0, -90), "бік": Vector2(90, 0), "тил": Vector2(0, 90)}[side]
				c.c = d; c.face = -d.normalized()
				for b in c.blocks: b.face = c.face; b.snap()
				f.auto = false; f.alert = false; c.auto = false; c.alert = false
				if q[1] == "hold": s.order_hold(f)
				else: s.order_move(f, Vector2(0, -200))
				s.order_attack(c, f, true)
				var t0 := -1.0
				while s.t < 60.0 and not s.done:
					s.tick(); s.events.clear()
					if t0 < 0.0 and c.engaged: t0 = s.t; out[4] += float(c.n0 - c.men()) / n
					if t0 > 0.0 and absf(s.t - t0 - 3.0) < 0.026: out[0] += float(c.n0 - c.men()) / n; out[1] += float(f.n0 - f.men()) / n
					if t0 > 0.0 and s.t - t0 > 14.0: break
				out[2] += float(c.n0 - c.men()) / n; out[3] += float(f.n0 - f.men()) / n; out[5] += (1.0 if f.routed else 0.0) - (1.0 if c.routed else 0.0)
				for k in c.losses: why[k] = int(why.get(k, 0)) + int(c.losses[k])
			print("%-12s %-5s %-5s до удару −%2.0f · 3 с: коней −%2.0f, ворогів −%3.0f · 14 с: коней −%2.0f, ворогів −%3.0f · хто втік %+.0f %s" % [q[0], q[1], side, out[4], out[0], out[1], out[2], out[3], out[5], why])
	get_tree().quit()
