extends Node
## Скільки тик забирає з кадру: з потоком і без. Потрібне вікно: xvfb-run godot --path . res://tests/smoothframe.tscn [-- --battle=rocroi --sec=20]
const Pump := preload("res://scripts/view/pump.gd")
func _ready() -> void:
	var a := {"battle": "rocroi", "sec": "20"}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var ends: Array = []
	for th in [true, false]:
		Pump.threaded = th
		seed(5)
		var m = load("res://scenes/main.tscn").instantiate()
		add_child(m)
		await get_tree().process_frame
		seed(5)
		m.start(a["battle"], 0)
		var v = m.view
		v.begin()
		v.speed = 2.0
		var n := 0
		while v.sim.t < float(a["sec"]):
			await get_tree().process_frame
			n += 1
		var p = v.pump
		print("%s: кадрів %d, тик у середньому %.1f мс, найгірший %.1f; у кадрі %d, поза кадром %d, чекали до %.1f мс" % ["окремий потік" if th else "в кадрі", n, p.avg_ms, p.worst_ms, p.inline, p.ahead, p.wait_ms])
		v.set_process(false)
		p.finish()
		while v.sim.ticks < int(float(a["sec"]) * 20) + 40: v.sim.tick(); v.sim.events.clear()
		ends.append(JSON.stringify(v.sim.Tape.state(v.sim)))
		m.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	print("бій той самий: ", ends[0] == ends[1])
	get_tree().quit()
