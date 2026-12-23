extends Node
## Наскільки плавно рухаються бійці: ривки, смикання голови, човгання на місці, стрибки кроку. godot --headless --path . res://tests/motion.tscn
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	for k in ["push", "cerignola"]:
		seed(5)
		var s = Battle.new()
		s.ai_sides = [true, true]
		s.setup(k)
		var was := {}
		for zone in [["марш", 8.0, 14.0], ["сутичка", 45.0, 55.0] if k == "push" else ["сутичка", 110.0, 118.0]]:
			while s.t < zone[1] and not s.done: s.tick()
			was.clear()
			var n := 0; var acc := 0.0; var hard := 0; var rev := 0; var turn := 0.0; var spin := 0; var shuf := 0; var flips := 0
			while s.t < zone[2] and not s.done:
				s.tick(); s.events.clear()
				for f in s.forms:
					if not f.active() or f.is_guns(): continue
					for b in f.blocks:
						if zone[0] == "сутичка" and not b.near: continue
						if zone[0] == "марш" and b.near: continue
						var bf: PackedFloat32Array = b.buf
						for i in range(0, b.n, 5):
							var u: int = b.uid[i]
							var v: Vector2 = (b.pos[i] - b.prev[i]) / 0.05
							var a: float = bf[i * 16 + 12]
							var c := int(bf[i * 16 + 13] + 0.004)
							if was.has(u):
								var w: Array = was[u]
								var dv: float = (v - w[0]).length()
								n += 1; acc += dv / 0.05
								if dv > 1.0: hard += 1
								if v.length() > 0.3 and w[0].length() > 0.3 and v.dot(w[0]) < 0.0: rev += 1
								var da := absf(wrapf(a - w[1], -PI, PI)); turn += da
								if da * w[3] != 0.0 and signf(wrapf(a - w[1], -PI, PI)) != w[3] and da > 0.03: spin += 1
								if v.length() > 0.08 and v.length() < 0.7: shuf += 1
								if c != w[2]: flips += 1
								was[u] = [v, a, c, signf(wrapf(a - w[1], -PI, PI)) if da > 0.03 else w[3]]
							else: was[u] = [v, a, c, 0.0]
			var q := 20.0 / maxf(1, n)
			print("%-10s %-8s прискорення %5.1f м/с² · ривків %4.2f/с · розворотів руху %4.2f/с · крутить %3.0f°/с · смикає головою %4.2f/с · човгає %2.0f%% часу · змін пози %4.2f/с" % [k, zone[0], acc / maxf(1, n), hard * q, rev * q, rad_to_deg(turn) * q, spin * q, 100.0 * shuf / maxf(1, n), flips * q])
	get_tree().quit()
