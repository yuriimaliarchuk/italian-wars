extends Node
## Баланс: бої комп'ютера проти комп'ютера. Запуск: godot --headless --path . res://tests/balance.tscn -- --n=16
const Battle := preload("res://scripts/sim/battle.gd")


func _ready() -> void:
	var n := 10
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.trim_prefix("--n="))
	Battle.load_data()
	for k in Battle.BATTLES:
		if k.begins_with("_") or k == "stress":
			continue
		var w := {0: 0, 1: 0, -1: 0}
		var tm := 0.0
		for r in n:
			seed(r + 1)
			var b := Battle.new()
			b.ai_sides = [true, true]
			b.setup(k)
			while not b.done:
				b.tick()
				b.events.clear()
			w[b.winner] += 1
			tm += b.t / n
		var sd: Array = Battle.BATTLES[k]["sides"]
		print("%-24s %s %d : %d %s, нічиїх %d, у середньому %d с" % [Battle.BATTLES[k]["name"], sd[0], w[0], w[1], sd[1], w[-1], tm])
	get_tree().quit()
