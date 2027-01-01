extends Node
## Кадри Тридцятилітньої війни: /tmp/de_*.png. Без відеокарти кадр — секунди, тож поза знімками картинку не малюємо.
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/de_%s.png" % n)
	RenderingServer.render_loop_enabled = false
func _ready() -> void:
	CampaignMap.keep = false
	preload("res://scripts/sim/battle.gd").load_data()
	var w := Campaign.new()
	w.start("germany", 0, 5)
	w.s["quiet"] = true
	w.s["ask"].clear()
	var v := CampaignView.new(w)
	add_child(v)
	RenderingServer.render_loop_enabled = false
	for i in 30: await get_tree().process_frame
	w.s["spy"][0] = 99
	v.click("shtettin")
	v.map.center(Vector2(1650, 560), true)
	for i in 30: await get_tree().process_frame
	await snap("start")
	v.map._zoom = 1.0; v.map._mid = v.map._rest(); v.map._place()
	await snap("whole")
	for k in w.towns: if w.owner(k) == 1: w.s["towns"][k]["owner"] = 0
	for k in ["niurnberh", "viurtsburh", "bamberh"]: w.s["towns"][k]["store"] = {"niurnberh": 300, "viurtsburh": 90, "bamberh": 600}[k]
	w.s["towns"]["niurnberh"]["owner"] = 0
	w.armies(0)[0]["at"] = "niurnberh"
	w.s["turn"] = 35
	w.look(); v.map.refresh(); v.refresh()
	v.click("niurnberh")
	v.map.center(Vector2(1080, 1620), true)
	for i in 60: await get_tree().process_frame
	await snap("franconia")
	get_tree().quit()
