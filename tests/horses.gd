extends Node
## Чи їде кінь туди, куди дивиться: поворот, відхід, зміна строю. godot --headless --path . res://tests/horses.tscn
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	for q in ["уперед", "розворот", "убік", "відступ на 25 м", "зміна строю", "ширше", "вужче"]:
		seed(3)
		Battle.BATTLES["_h"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": "gendarmes", "x": 0, "y": 0}], "army1": [{"type": "gendarmes", "x": 280, "y": 280}]}
		var s = Battle.new(); s.ai_sides = [false, false]; s.setup("_h"); var f = s.forms[0]; f.auto = false; f.alert = false
		for i in 20: s.tick()
		var fw: Vector2 = f.face; var md: Array = f.def["modes"].keys()
		match q:
			"уперед": s.order_move(f, f.c + fw * 90.0, fw)
			"розворот": s.order_move(f, f.c - fw * 90.0, -fw)
			"убік": s.order_move(f, f.c + f.right() * 70.0, fw)
			"відступ на 25 м": s.order_move(f, f.c - fw * 25.0, fw)
			"зміна строю": f.set_mode(md[1] if md.size() > 1 else md[0])
			"вужче": f.set_wide(f.wide * 0.6)
			"ширше": f.set_wide(f.wide * 1.5)
		var n := 0; var side := 0; var back := 0; var slip := 0.0; var spin := 0.0; var t1: float = s.t; var set_t := 0.0
		while s.t < t1 + 25.0:
			s.tick(); s.events.clear()
			var b = f.blocks[0]; var mv := 0
			for i in b.n:
				var v: Vector2 = (b.pos[i] - b.prev[i]) / 0.05
				if v.length() < 0.4: continue
				mv += 1; n += 1
				var a := absf(wrapf(v.angle() - b.st[i].x, -PI, PI)); slip += a
				if a > 0.7 and a < 2.4: side += 1
				elif a >= 2.4: back += 1
			if mv > 6: set_t = s.t - t1
		print("%-16s боком %4.1f%% · задом %4.1f%% · середній кут між ходом і головою %4.1f° · вгамувались за %.1f с" % [q, 100.0 * side / maxf(1, n), 100.0 * back / maxf(1, n), rad_to_deg(slip / maxf(1, n)), set_t])
	get_tree().quit()
