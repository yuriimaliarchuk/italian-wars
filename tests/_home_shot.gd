extends Node
## Кадри справ удома: місто з радою, вікно ради, аркуш «Справи», доручення, чутки. /tmp/hm_*.png.
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/hm_%s.png" % n)
	RenderingServer.render_loop_enabled = false
func _ready() -> void:
	preload("res://scripts/sim/battle.gd").load_data()
	CampaignMap.keep = false
	var w := Campaign.new()
	w.start("italy", 0, 5, {})
	w.s["quiet"] = true
	w.s["ask"].clear()
	w.s["turn"] = 3
	w.begin(0)
	w.s["ask"].clear()
	w.s["towns"]["henuia"]["built"] = ["walls"]
	w.s["towns"]["henuia"]["work"] = ["market", 3]
	w.Staff.send(w, 0, "purse", "count")
	for b in w.armies(1): w.s["rumor"][0][str(b["id"])] = {"at": w.Hunt._near(w, b["at"]), "turn": 2, "big": b["squads"].size()}
	var v := CampaignView.new(w)
	add_child(v)
	RenderingServer.render_loop_enabled = false
	for i in 30: await get_tree().process_frame
	v.click("milan"); v.picked = -1; v.town = "milan"; v.refresh()
	v._turn_page("lists")
	for i in 30: await get_tree().process_frame
	await snap("duties")
	v._turn_page("lists")
	v._council("milan")
	for i in 6: await get_tree().process_frame
	await snap("council")
	v._errand("spy")
	for i in 6: await get_tree().process_frame
	await snap("errand")
	v._ask.hide()
	v.click("milan")
	v.map._zoom = 1.0; v.map._mid = v.map._rest(); v.map._place()
	for i in 30: await get_tree().process_frame
	await snap("rumors")
	v._mode(w.armies(0)[0], "camp")
	for i in 6: await get_tree().process_frame
	await snap("camp")
	get_tree().quit()
