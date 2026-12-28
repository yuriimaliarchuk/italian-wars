extends Node
## Хто воює в кожній битві — для таблиці балансу (tools/balance_sheet.py). Рахує сама гра, тож доби й поправки загонів уже враховано.
## godot --headless --path . res://tools/armies_dump.tscn -- шлях.json

func _ready() -> void:
	var Battle = load("res://scripts/sim/battle.gd")
	var out := {}
	var s0 = Battle.new()
	s0.load_data()
	for key: String in Battle.BATTLES:
		if key.begins_with("_") or not Battle.BATTLES[key].has("spirit"):
			continue
		var spec: Dictionary = Battle.BATTLES[key]
		var s = Battle.new()
		s.setup(key, 1)
		var rows: Array = []
		for f in s.forms:
			var own: float = f.morale0 - float(spec["spirit"][f.side])
			rows.append({"side": f.side, "type": f.type, "name": f.name, "n": f.n0, "xp": f.xp, "morale": own})
		out[key] = {"name": spec["name"], "sides": spec["sides"], "spirit": spec["spirit"], "forms": rows}
		s.close()
	s0.close()
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	get_tree().quit()
