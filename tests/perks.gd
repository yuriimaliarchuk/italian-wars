extends Node
## Чого вартий кожен перк: полігон доктрин комп'ютер проти комп'ютера, обидва загони сторони мають той самий набір.
## godot --headless --path . res://tests/perks.tscn -- --n=8
const Battle := preload("res://scripts/sim/battle.gd")
const D := preload("res://scripts/sim/doctrine.gd")


func _ready() -> void:
	var n := 8
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.trim_prefix("--n="))
	var sets := ""            # --sets=muskets;doppel: лише ці набори
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sets="):
			sets = a.trim_prefix("--sets=")
	var only := -1            # --side=0 чи 1: міряти лише одну сторону
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):
			only = int(a.trim_prefix("--side="))
	Battle.load_data()
	for q in [[0, []], [0, ["muskets"]], [0, ["shelter"]], [0, ["countermarch"]], [0, ["hedgehog"]], [0, ["sleeves"]], [0, ["countermarch", "muskets", "shelter"]],
			[1, []], [1, ["guns"]], [1, ["doppel"]], [1, ["forlorn"]], [1, ["hedgehog"]]]:
		if only >= 0 and q[0] != only:
			continue
		if sets != "" and not ",".join(q[1]) in sets.split(";"):
			continue
		D.picks = {}
		for s in 2:
			for i in 2:
				D.picks[D.key("doctrines", s, i)] = q[1] if s == q[0] else []
		var win := 0
		var mine := 0.0
		var his := 0.0
		for r in n:
			seed(r + 1)
			var b := Battle.new()
			b.ai_sides = [true, true]
			b.setup("doctrines")
			while not b.done:
				b.tick()
				b.events.clear()
			win += 1 if b.winner == q[0] else 0
			var sm: Dictionary = b.summary()
			mine += float(sm["sides"][q[0]]["down"]) / n
			his += float(sm["sides"][1 - q[0]]["down"]) / n
		print("%-12s %-36s перемог %d із %d, утрати свої %d, чужі %d" % [["Терції", "Ландскнехти"][q[0]], ", ".join(q[1]) if q[1] else "без перків", win, n, mine, his])
	get_tree().quit()
