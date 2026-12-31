extends Node
## Кадри звичайної війни очима гравця: за нього ходить комп'ютер. → /tmp/p_*.png. -- --side=0 --seed=5
const Ai := preload("res://scripts/campaign/campaign_ai.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
func snap(n: String) -> void:
	Engine.time_scale = 1.0
	RenderingServer.render_loop_enabled = true
	for i in 6: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/p_%s.png" % n)
	RenderingServer.render_loop_enabled = false
	Engine.time_scale = 30.0

func _ready() -> void:
	preload("res://scripts/sim/battle.gd").load_data()
	var arg := {}
	for a in OS.get_cmdline_user_args(): arg[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	var w := Campaign.new()
	w.start("milan", int(arg.get("side", "0")), int(arg.get("seed", "5")))
	var v := CampaignView.new(w)
	add_child(v)
	RenderingServer.render_loop_enabled = false
	Engine.time_scale = 30.0
	var n := 0
	var shots := 0
	while w.s["over"] == -2 and n < 60:
		for i in 2000:
			await get_tree().process_frame
			if v.my_turn() or v._ask.visible: break
		if v._ask.visible:
			await snap("t%02d_вікно_%d" % [w.s["turn"], shots]); shots += 1
			if not w.s.get("report", {}).is_empty(): w.s["report"] = {}
			elif not w.s["ask"].is_empty() and w.s["ask"][0]["kind"] == "court": w.Court.choose(w, w.s["ask"][0], "win")
			elif not w.s["ask"].is_empty() and w.s["ask"][0]["kind"] == "event": w.Events.choose(w, w.s["ask"][0], w.Events.find(w, w.s["ask"][0]["id"])["options"].size() - 1)
			elif not w.s["ask"].is_empty(): preload("res://scripts/campaign/campaign_deeds.gd").choose(w, w.s["ask"][0], "ransom" if w.s["ask"][0]["kind"] == "spoils" else "tribute")
			elif not w.s["fight"].is_empty(): Bridge.auto(w)
			v._ask.hide(); v._done()
			continue
		n += 1
		if w.s["turn"] % 3 == 1:
			for i in 60: await get_tree().process_frame
			await snap("t%02d_початок" % w.s["turn"])
			if not v._events.is_empty():
				v._read(v._events[0])
				for i in 60: await get_tree().process_frame
				await snap("t%02d_новина" % w.s["turn"])
				v._page = ""
		Ai.money(w, v.me())
		for a in w.armies(v.me()):
			if w.idle(): Ai.act(w, a)
		v.refresh()
		if w.idle(): v._end_now()
	await snap("кінець")
	print("хід ", w.s["turn"], " переміг ", w.s["over"])
	get_tree().quit()
