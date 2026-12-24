extends Node
## Відтворити бій із «чорної скриньки»: godot --headless --path . res://tests/tape.tscn -- --file=/шлях/бій.json [--till=секунда] [--say]
const Battle := preload("res://scripts/sim/battle.gd")
const Tape := preload("res://scripts/sim/tape.gd")

func _ready() -> void:
	var a := {}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var tp = Tape.read(a.get("file", ""))
	if tp == null:
		print("не читається: ", a.get("file", ""))
		get_tree().quit(1)
		return
	print("бій %s, сторона %d, зерно %d, записано %s на %s, наказів %d" % [tp.head["battle"], tp.head["side"], tp.head["seed"], tp.head.get("at", "?"), tp.head.get("os", "?"), tp.cmds.size()])
	var s = tp.open(Battle)
	var till := float(a.get("till", "99999"))
	while s.t < till and tp.step(s):
		s.events.clear()
	if a.has("say"):
		for l in s.log:
			print("  %.1f  %s" % [l["t"], l["text"]])
	if tp.drift_at < 0:
		print("збіглося до кінця: %.1f с" % s.t)
	else:
		print("РОЗІЙШЛОСЯ на %.1f с: %s" % [tp.drift_at * Battle.TICK, tp.drift_why])
	get_tree().quit()
