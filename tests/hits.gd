extends Node
## Звірка: скільки виводить з бою один залп за старою формулою й справжніми кулями. godot --headless --path . res://tests/hits.tscn
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	var foes := [["battaglia", 0], ["tercio", 0], ["brigade", 0]]
	for who in [["tercio", 1, "аркебуза"], ["brigade", 3, "мушкет"], ["battery", 0, "ядро"]]:
		for foe in foes:
			var line := "%s → %s: " % [who[2], foe[0]]
			for d in ([60, 150, 250] if who[0] == "battery" else [20, 40, 60, 80]):
				var got := []
				for nat in [false, true]:
					Battle.use_native = nat
					seed(3)
					var sum := 0
					var shots := 0
					for r in 6:
						Battle.BATTLES["_h"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": who[0], "x": 0, "y": 200}], "army1": [{"type": foe[0], "x": 0, "y": -200}]}
						var s = Battle.new()
						s.ai_sides = [false, false]
						s.setup("_h")
						var b = s.forms[0].blocks[who[1]]
						var v = s.forms[1].blocks[foe[1]]
						b.f.c += Vector2(v.c.x - b.c.x, v.c.y + v.hd + b.hd + d - b.c.y)
						for x in b.f.blocks: x.snap()
						s.t = 1.0
						s._men_step()
						var n0: int = s.forms[1].men()
						for k in 10:
							if who[0] == "battery":
								s._gun(b); shots += 1
							else:
								s._volley(b, v, range(mini(b.cols, b.n)), s._edge(b, v), 1.0); shots += b.cols
							s.smoke.fill(0.0)
							for q in 40: s._men_step()
						sum += n0 - s.forms[1].men()
					got.append(float(sum) / shots)
				line += " %d м %.3f/%.3f " % [d, got[0], got[1]]
			print(line)
	get_tree().quit()
