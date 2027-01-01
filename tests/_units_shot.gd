extends Node
## Кадри нових родів: найм у Греноблі й Болоньї, розгорнута картка. /tmp/u_*.png
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/u_%s.png" % n)
	RenderingServer.render_loop_enabled = false
func _ready() -> void:
	CampaignMap.keep = false
	preload("res://scripts/sim/battle.gd").load_data()
	for side in 2:
		var w := Campaign.new()
		w.start("milan", side, 5)
		w.s["quiet"] = true
		w.s["ask"].clear()
		var v := CampaignView.new(w)
		add_child(v)
		RenderingServer.render_loop_enabled = false
		for i in 20: await get_tree().process_frame
		v.click("hrenobl" if side == 0 else "bolonia")
		v._tab = "town"
		v.refresh()
		await snap("hire%d" % side)
		if side == 1:
			w.armies(1)[0]["squads"] = ["colunela", "italiitsi", "arkebuzy", "lehki", "hinety", "puhy"].map(func(k): return w.squad(k, w.d["troops"][k]["name"], 1))
			v._tab = "army"
			v.refresh()
			v._show_info(w.armies(1)[0], w.armies(1)[0]["squads"][1], true, v._row.get_child(1))
			await snap("army")
		v.queue_free()
		await get_tree().process_frame
	get_tree().quit()
