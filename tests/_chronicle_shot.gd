extends Node
## Кадри хроніки: розділи, меню й кінець війни. /tmp/ch_*.png. Поза знімками картинку не малюємо: без відеокарти кадр — секунди.
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/ch_%s.png" % n)
	RenderingServer.render_loop_enabled = false
func show_map(key: String, side: int, at: String) -> void:
	CampaignMap.keep = false
	var w := Campaign.new()
	w.start(key, side, 5)
	w.s["quiet"] = true
	var v := CampaignView.new(w)
	add_child(v)
	RenderingServer.render_loop_enabled = false
	for i in 30: await get_tree().process_frame
	await snap(key + "_0")
	w.s["ask"].clear()
	v._ask.hide()
	w.s["spy"][side] = 99
	v.click(at)
	w.look(); v.map.refresh(); v.refresh()
	for i in 30: await get_tree().process_frame
	await snap(key + "_1")
	w.s["over"] = side
	w.s["closed"] = true
	v._done()
	for i in 10: await get_tree().process_frame
	await snap(key + "_3")
	v.queue_free()
	for i in 3: await get_tree().process_frame
func _ready() -> void:
	preload("res://scripts/sim/battle.gd").load_data()
	Campaign.Chronicle.BOOK = "user://test_chronicle.json"
	var end := Campaign.new()
	end.start("charles", 0, 5, {})
	for k in ["barletta", "neapol", "kozentsa", "bari", "milan", "paviia"]: end.s["towns"][k]["owner"] = 0
	end.s["towns"]["asti"]["owner"] = 1
	end.s["lost"] = ["Гонсало де Кордова", "Франческо Гонзага"]
	end.s["over"] = 0
	Campaign.Chronicle.close(end)
	await show_map("naples", 0, "barletta")          # світ після минулої війни
	await show_map("charles", 0, "asti")
	await show_map("league", 0, "milan")
	await show_map("rhine", 0, "shtrasburh")
	var m: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(m)
	for i in 10: await get_tree().process_frame
	for b in m.find_children("*", "MenuButton", true, false): b.show_popup()
	for i in 10: await get_tree().process_frame
	await snap("menu")
	get_tree().quit()
