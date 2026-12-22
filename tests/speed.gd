extends Node
## Скільки коштує один тик великої битви: з модулем і без. godot --headless --path . res://tests/speed.tscn
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	for nat in [true, false]:
		Battle.use_native = nat
		for k in ["stress", "grand"]:
			seed(1)
			var s = Battle.new()
			s.ai_sides = [true, true]
			s.setup(k)
			var men: int = s.forms.reduce(func(a, f): return a + f.men(), 0)
			var worst := 0
			var sum := 0
			var n := 0
			while s.t < 60.0 and not s.done:
				var t0 := Time.get_ticks_usec()
				s.tick()
				var d := Time.get_ticks_usec() - t0
				s.events.clear()
				if s.t > 25.0:
					sum += d; n += 1; worst = maxi(worst, d)
			print("%s, %s, %d бійців: у розпалі %.1f мс на тик, найгірший %.1f" % ["C++" if nat else "GDScript", k, men, sum / 1000.0 / n, worst / 1000.0])
	get_tree().quit()
