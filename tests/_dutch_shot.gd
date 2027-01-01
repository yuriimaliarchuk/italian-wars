extends Node
## Кадри Нідерландів: /tmp/nl_*.png
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/nl_%s.png" % n)
	RenderingServer.render_loop_enabled = false
func _ready() -> void:
	CampaignMap.keep = false
	preload("res://scripts/sim/battle.gd").load_data()
	Campaign.Chronicle.BOOK = "user://test_chronicle.json"
	var w := Campaign.new()
	w.start("revolt", 0, 5, {})
	w.s["quiet"] = true
	var v := CampaignView.new(w)
	add_child(v)
	RenderingServer.render_loop_enabled = false
	for i in 30: await get_tree().process_frame
	while not w.s["ask"].is_empty() and w.s["ask"][0]["kind"] != "lore": w.s["ask"].pop_front()
	v.refresh()
	await snap("lore")
	w.s["ask"].clear()
	w.s["spy"][0] = 99
	v.refresh()
	v.click("dordreht")
	v.map.center(Vector2(760, 820), true)
	for i in 30: await get_tree().process_frame
	await snap("start")
	v.map._zoom = 1.0; v.map._mid = v.map._rest(); v.map._place()
	await snap("whole")
	get_tree().quit()
