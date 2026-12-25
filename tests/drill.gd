extends Node
## Як піхота й кіннота виконують накази: чи не ходять задом і боком, скільки зайвого шляху, коли стрій знову рівний.
## godot --headless --path . res://tests/drill.tscn
const Battle := preload("res://scripts/sim/battle.gd")
const WHAT := ["уперед 60", "убік 25", "убік 70, фронт той самий", "назад 25", "назад 70, фронт той самий", "назад 70", "навскіс 60", "поворот 40°", "поворот 90°", "кругом", "далеко 150, фронт убік", "ширше", "вужче"]


func _ready() -> void:
	Battle.load_data()
	var tot := Vector4.ZERO
	var cnt := 0
	for ty in ["tercio", "brigade", "battaglia", "arquebus", "gendarmes"]:
		for q in (WHAT.filter(func(w): return w.begins_with("пов") or w == "кругом" or "150" in w) if "--turns" in OS.get_cmdline_user_args() else WHAT):
			seed(3)
			Battle.BATTLES["_d"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": ty, "x": 0, "y": 0}], "army1": [{"type": "gendarmes", "x": 285, "y": 285}]}
			var s = Battle.new()
			s.ai_sides = [false, false]
			s.setup("_d")
			var f = s.forms[0]
			f.auto = false; f.alert = false
			for i in 20:
				s.tick()
			var fw: Vector2 = f.face
			var rt: Vector2 = f.right()
			match q:
				"уперед 60": s.order_move(f, f.c + fw * 60.0)
				"убік 25": s.order_move(f, f.c + rt * 25.0, fw)
				"убік 70, фронт той самий": s.order_move(f, f.c + rt * 70.0, fw)
				"назад 25": s.order_move(f, f.c - fw * 25.0, fw)
				"назад 70, фронт той самий": s.order_move(f, f.c - fw * 70.0, fw)
				"назад 70": s.order_move(f, f.c - fw * 70.0)
				"навскіс 60": s.order_move(f, f.c + (fw + rt).normalized() * 60.0, fw)
				"поворот 40°": s.order_move(f, f.c, fw.rotated(0.7))
				"поворот 90°": s.order_move(f, f.c, rt)
				"кругом": s.order_move(f, f.c, -fw)
				"далеко 150, фронт убік": s.order_move(f, f.c + rt * 150.0, fw)
				"ширше": s.order_wide(f, f.wide * 1.5)
				"вужче": s.order_wide(f, f.wide * 0.65)
			var p0 := {}
			var walk := {}
			for b in f.blocks:
				for i in b.n:
					p0[b.uid[i]] = b.pos[i]
					walk[b.uid[i]] = 0.0
			var n := 0
			var side := 0
			var back := 0
			var t1: float = s.t
			var still := 0.0
			while s.t < t1 + 110.0 and s.t - t1 - still < 8.0:
				s.tick()
				s.events.clear()
				var mv := 0
				var men := 0
				for b in f.blocks:
					for i in b.n:
						men += 1
						var v: Vector2 = (b.pos[i] - b.prev[i]) / 0.05
						walk[b.uid[i]] = float(walk.get(b.uid[i], 0.0)) + v.length() * 0.05
						if v.length() < 0.8:
							continue
						mv += 1
						n += 1
						var a := absf(wrapf(v.angle() - b.st[i].x, -PI, PI))
						if a > 0.9 and a < 2.2:
							side += 1
						elif a >= 2.2:
							back += 1
				if mv > men * 0.03 or f.order == "move":
					still = s.t - t1
			var extra := 0.0
			var men2 := 0
			for b in f.blocks:
				for i in b.n:
					if p0.has(b.uid[i]):
						extra += float(walk[b.uid[i]]) - p0[b.uid[i]].distance_to(b.pos[i])
						men2 += 1
			var r := Vector4(100.0 * back / maxf(1, n), 100.0 * side / maxf(1, n), extra / maxf(1, men2), still)
			tot += r
			cnt += 1
			print("%-10s %-26s задом %4.1f%% · боком %4.1f%% · зайвий шлях %5.1f м · рівно за %5.1f с" % [ty, q, r.x, r.y, r.z, r.w])
	print("РАЗОМ задом %.1f%% · боком %.1f%% · зайвий шлях %.1f м · рівно за %.1f с" % [tot.x / cnt, tot.y / cnt, tot.z / cnt, tot.w / cnt])
	get_tree().quit()
