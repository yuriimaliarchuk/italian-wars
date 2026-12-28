extends Node
## Чи не смикаються стрільці: як часто частина міняє зброю в руках і рішення. godot --headless --path . res://tests/dither.tscn [-- --battle=ravenna,pavia]
const Battle := preload("res://scripts/sim/battle.gd")
func _ready() -> void:
	Battle.load_data()
	var ids := "ravenna,ceresole,cerignola,doc_dutch,rocroi"
	for q in OS.get_cmdline_user_args(): if q.begins_with("--battle="): ids = q.trim_prefix("--battle=")
	for id in ids.split(","): print(run(id, 200.0))
	get_tree().quit()

static func run(id: String, till: float, sd := 4) -> Dictionary:
	seed(sd)
	var s = Battle.new(); s.ai_sides = [true, true]; s.setup(id)
	var was := {}; var quick := 0; var arms := 0; var minds := 0; var mquick := 0; var why := {}
	while s.t < till and not s.done:
		s.tick(); s.events.clear()
		for f in s.forms:
			if not f.active(): continue
			for b in f.blocks:
				if b.n == 0 or not b.role in ["shot", "musket"]: continue
				var sword: bool = b.blade if "blade" in b else (b.react == "melee" or b.contact)
				var w: Array = was.get(b, [sword, -99.0, b.react, -99.0])
				if w[0] != sword:
					arms += 1
					if s.t - w[1] < 3.0: quick += 1
					w[0] = sword; w[1] = s.t
				if w[2] != b.react:
					minds += 1
					if s.t - w[3] < 2.0:
						mquick += 1
						var k := "%s→%s" % [w[2], b.react]; why[k] = int(why.get(k, 0)) + 1
					w[2] = b.react; w[3] = s.t
				was[b] = w
	return {"битва": id, "частин": was.size(), "змін зброї": arms, "з них скоріше 3 с": quick, "змін рішення": minds, "скоріше 2 с": mquick, "які": why}
