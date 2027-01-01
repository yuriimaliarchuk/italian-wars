extends Node
## Кадри хроніки: Неаполь, Чехія, меню й кінець війни. /tmp/ch_*.png. Поза знімками картинку не малюємо: без відеокарти кадр — секунди.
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
	v.map._zoom = 1.0; v.map._mid = v.map._rest(); v.map._place()
	await snap(key + "_2")
	w.s["over"] = side
	w.s["closed"] = true
	v._done()
	for i in 10: await get_tree().process_frame
	await snap(key + "_3")
	v.queue_free()
	for i in 3: await get_tree().process_frame
func _ready() -> void:
	preload("res://scripts/sim/battle.gd").load_data()
	await show_map("naples", 1, "barletta")
	await show_map("bohemia", 0, "praha")
	var m: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(m)
	for i in 10: await get_tree().process_frame
	for b in m.find_children("*", "MenuButton", true, false): b.show_popup()
	for i in 10: await get_tree().process_frame
	await snap("menu")
	get_tree().quit()
