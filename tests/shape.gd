extends Node
## Чи видно стрій здалеку: яка частка людей далі ніж за 2,5 м від свого місця й чому. godot --headless --path . res://tests/shape.tscn [-- --battle=ceresole --t=240]
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	var a := {}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("="); a[kv[0]] = kv[1] if kv.size() > 1 else ""
	for id in str(a.get("battle", "ceresole,breitenfeld")).split(","):
		seed(4)
		var s = Battle.new(); s.ai_sides = [true, true]; s.setup(id); s.begin() if s.has_method("begin") else null
		var acc := {}          # стан → [людей, розсипаних]
		var rallied := {}
		var fought := {}
		while s.t < float(a.get("t", "240")) and not s.done:
			s.tick(); s.events.clear()
			for f in s.forms:
				if f.routed: rallied[f.id] = s.t
				if f.engaged: fought[f.id] = s.t
			if s.sh.tick % 20 != 0: continue
			for f in s.forms:
				if f.gone or f.routed or f.is_guns(): continue
				var why := "бій" if f.engaged else ("зібрались після втечі" if s.t - float(rallied.get(f.id, -999)) < 40.0 else ("після бою" if s.t - float(fought.get(f.id, -999)) < 25.0 else ("похід" if f.moved > 0.3 else "стоїть")))
				for b in f.blocks:
					if b.n == 0: continue
					var kind: String = ("піки " if b.role == "pike" else ("коні " if b.role == "cav" else "інші ")) + why
					if not acc.has(kind): acc[kind] = [0, 0, 0.0]
					var rt := Vector2(-b.face.y, b.face.x)
					for i in b.n:
						var d: float = (b.c + rt * b.slots[i].x + b.face * b.slots[i].y).distance_to(b.pos[i])
						acc[kind][0] += 1; acc[kind][2] += minf(d, 30.0)
						if d > 2.5: acc[kind][1] += 1
		print("— ", id)
		var ks := acc.keys(); ks.sort()
		for k in ks: print("%-32s розсипано %5.1f%% · у середньому %4.1f м від місця · %d" % [k, 100.0 * acc[k][1] / acc[k][0], acc[k][2] / acc[k][0], acc[k][0]])
	get_tree().quit()
