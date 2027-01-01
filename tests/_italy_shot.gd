extends Node
## Кадри великої карти: /tmp/i_*.png. Без відеокарти кадр — секунди, тож поза знімками картинку не малюємо.
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/i_%s.png" % n)
	RenderingServer.render_loop_enabled = false
func _ready() -> void:
	CampaignMap.keep = false
	preload("res://scripts/sim/battle.gd").load_data()
	var w := Campaign.new()
	w.start("italy", 0, 5)
	w.s["quiet"] = true
	w.s["ask"].clear()
	var v := CampaignView.new(w)
	add_child(v)
	RenderingServer.render_loop_enabled = false
	for i in 30: await get_tree().process_frame
	v.click("milan")
	v.map.center(Vector2(760, 420), true)
	await snap("reach")
	v.map.whole()
	for i in 40: await get_tree().process_frame
	v.map._zoom = 1.0; v.map._mid = v.map._rest(); v.map._place()
	await snap("whole")
	w.s["spy"][0] = 99
	for k in w.towns: if w.owner(k) == 1: w.s["towns"][k]["owner"] = 0
	w.look(); v.map.refresh()
	v.map.center(Vector2(1750, 1500), true); v.map._zoom = 3.0; v.map._place()
	for i in 90: await get_tree().process_frame
	await snap("south")
	v.map.center(Vector2(1600, 1270), true); v.map._zoom = 6.0; v.map._place()
	await snap("naples")
	get_tree().quit()
