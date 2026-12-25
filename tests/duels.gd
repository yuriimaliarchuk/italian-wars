extends Node
## Чи справді б'ються бійці в сутичці: хто завдає ударів, хто стоїть, хто кружляє. godot --headless --path . res://tests/duels.tscn
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	for q in [["battaglia", "landsknecht"], ["colunela", "colunela"], ["arquebus", "arquebus"], ["gendarmes", "gendarmes"], ["colunela", "battaglia"]]:
		seed(3)
		Battle.BATTLES["_d"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": q[0], "x": 0, "y": 0}], "army1": [{"type": q[1], "x": 0, "y": 60}]}
		var s = Battle.new(); s.ai_sides = [false, false]; s.setup("_d")
		var f = s.forms[0]; var g = s.forms[1]
		f.auto = false; f.alert = false; g.auto = false; g.alert = false
		s.order_attack(f, g, true); s.order_attack(g, f, true)
		while s.t < 60.0 and not f.engaged and not s.done: s.tick()
		var t0: float = s.t
		while s.t < t0 + 6.0 and not s.done: s.tick()
		var last := {}; var pair := {}; var idle := 0; var n := 0; var duel := 0; var dull := 0; var far := 0; var circ := 0; var strikes := 0; var still := 0; var wait := 0
		var d0: int = f.n0 + g.n0 - f.men() - g.men()
		while s.t < t0 + 26.0 and not s.done:
			s.tick(); s.events.clear()
			var where := {}
			for b in s.crowd.glist: for i in b.n: where[b.uid[i]] = b.pos[i]
			var grid := [{}, {}]
			for b in s.crowd.glist:
				for i in b.n:
					var ck0 := Vector2i((b.pos[i] / 3.0).floor())
					if not grid[b.f.side].has(ck0): grid[b.f.side][ck0] = []
					grid[b.f.side][ck0].append(b.pos[i])
			for b in s.crowd.glist:
				if not b.near: continue
				for i in b.n:
					var u: int = b.uid[i]
					if b.pk[i] in [3, 4] and b.pt[i] > b.DUR[3] - 0.051: last[u] = s.t; strikes += 1
					if b.duel[i] < 0: pair.erase(u)
					elif not pair.has(u): pair[u] = s.t
					if b.pk[i] in [7, 9, 10, 11]: continue
					# чи є ворог на відстані зброї
					var mind := 99.0
					if b.duel[i] >= 0 and where.has(b.duel[i]): mind = b.pos[i].distance_to(where[b.duel[i]])
					else:
						var ck := Vector2i((b.pos[i] / 3.0).floor())
						for yy in 3: for xx in 3: for o in grid[1 - b.f.side].get(ck + Vector2i(xx - 1, yy - 1), []): mind = minf(mind, b.pos[i].distance_to(o))
					if mind > 3.0: continue
					n += 1
					var quiet: float = s.t - float(last.get(u, t0))
					if quiet > 3.0: idle += 1
					if b.duel[i] >= 0:
						duel += 1
						if s.t - pair[u] > 3.0 and s.t - float(last.get(u, 0.0)) > 3.0 and s.t - float(last.get(b.duel[i], 0.0)) > 3.0:
							dull += 1
							if mind > 1.9: far += 1
						if b.vel[i].length() > 0.5 and b.pk[i] == 0: circ += 1
					else:
						if quiet > 3.0: wait += 1
		var m := maxf(1, n)
		print("%-10s × %-11s біля ворога %4.0f · у парі %3.0f%% · понад 3 с без удару %3.0f%% · з них вільні %3.0f%% · пара мовчить %3.0f%% (задалеко %3.0f%%) · кружляє %3.0f%% · ударів на бійця %.2f/с · полягло %d" % [q[0], q[1], n / 400.0, 100 * duel / m, 100 * idle / m, 100 * wait / m, 100.0 * dull / maxf(1, duel), 100.0 * far / maxf(1, duel), 100.0 * circ / maxf(1, duel), strikes * 20.0 / m, f.n0 + g.n0 - f.men() - g.men() - d0])
	get_tree().quit()
