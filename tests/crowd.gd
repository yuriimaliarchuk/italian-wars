extends Node
## Чи не проходять бійці одне крізь одного: загін крізь загін, перебудова, втеча крізь резерв, гай.
## godot --headless --path . res://tests/crowd.tscn
const Battle := preload("res://scripts/sim/battle.gd")
const OUT := "/tmp/crowd.json"


func _ready() -> void:
	Battle.load_data()
	var all := {}
	for soft in [false, true]:
		for k in ["крізь своїх", "перебудова", "втеча крізь резерв", "гай"]:
			seed(3)
			var d := {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": "arquebus", "x": 0, "y": 40}, {"type": "landsknecht", "x": 0, "y": 0}], "army1": [{"type": "gendarmes", "x": 280, "y": 280}]}
			match k:
				"перебудова": d["army0"] = [{"type": "brigade", "x": 0, "y": 0}]
				"гай":
					d["army0"] = [{"type": "arquebus", "x": 0, "y": 40}]
					d["forests"] = [{"x": 0, "y": 0, "r": 30}]
			Battle.BATTLES["_c"] = d
			var s = Battle.new()
			s.ai_sides = [false, false]
			s.setup("_c")
			var f = s.forms[0]
			var g = s.forms[1]
			for x in s.forms:
				x.auto = false; x.alert = false
			if not soft:
				s.nat.set_trees(PackedFloat32Array())
			for i in 10:
				s.tick()
			match k:
				"крізь своїх", "гай": s.order_move(f, Vector2(0, -45), Vector2(0, -1))
				"перебудова": s.order_mode(f, f.menu_modes()[1])
				"втеча крізь резерв":
					f = s.forms[1]
					g = s.forms[0]
					f.routed = true
			var hit := 0
			var men := 0
			var trunk := 0
			var low := 1.0
			var fr: Array = []
			for i in 520:
				s.tick()
				if not soft:
					for x in s.forms:
						for b in x.blocks:
							b.j_crowd = false
					s.crowd.sh.tick = 4 * int(s.crowd.sh.tick / 4) + 1
				if g != null:
					low = minf(low, g.cohesion())
				if i % 5:
					continue
				var grid := {}
				var pts: Array = []
				for x in s.forms:
					if x.side == 0:
						for b in x.blocks:
							for m in b.n:
								var p: Vector2 = b.pos[m]
								men += 1
								grid.get_or_add(Vector2i((p / 0.5).floor()), []).append(p)
								if i % 40 == 0:
									pts.append([p.x, p.y, 0 if x == f else 1, b.st[m].x])
								if k == "гай":
									for t in s.trees:
										if p.distance_squared_to(t["p"]) < 0.1:
											trunk += 1
				for c: Vector2i in grid:
					var near: Array = []
					for dx in [0, 1]:
						for dy in [-1, 0, 1]:
							if dx == 0 and dy < 0:
								continue
							if grid.has(c + Vector2i(dx, dy)):
								if dx == 0 and dy == 0:
									var own: Array = grid[c]
									for a in own.size():
										for b2 in range(a + 1, own.size()):
											hit += int(own[a].distance_to(own[b2]) < 0.4)
								else:
									near.append_array(grid[c + Vector2i(dx, dy)])
					for a: Vector2 in grid[c]:
						for b2: Vector2 in near:
							hit += int(a.distance_to(b2) < 0.4)
				if not pts.is_empty():
					fr.append(pts)
			print("%-20s %-10s злиплих пар на 1000 бійців %5.1f · у стовбурах %4.1f · найгірший лад резерву %.2f · до місця %.1f м" % [k, "розминка" if soft else "без неї", 1000.0 * hit / men, 1000.0 * trunk / men, low, f.c.distance_to(f.dest)])
			all[k + (" +" if soft else " -")] = fr
	FileAccess.open(OUT, FileAccess.WRITE).store_string(JSON.stringify(all))
	get_tree().quit()
