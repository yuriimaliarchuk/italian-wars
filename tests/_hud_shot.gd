extends Node
## Кадри бойової панелі в різних станах → /tmp/h_*.png. -- --battle=назва
func _snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/h_%s.png" % n)

func _ready() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var v = m.view
	var hud = m.get_node("%Hud")
	v.hand.select(v.hand.my_forms())
	await _snap("deploy")
	v.begin()
	v.set_process(false)
	RenderingServer.render_loop_enabled = false
	for i in 240: v._process(0.05)
	v.units.upload()
	v.hand.select(v.hand.my_forms())
	print("картки %s, дошка %s, місця %s" % [hud.cards.get_combined_minimum_size(), hud.get_node("Bottom").size, hud.size])
	await _snap("all")
	print("накази ", hud.get_node("%Paper").size, " ліворуч ", hud.get_node("%Left").size)
	v.hand.toggle_group()
	hud.refresh()
	hud.get_node("%Help").show()
	await _snap("help")
	hud.get_node("%Help").hide()
	hud._show_result()
	await _snap("result")
	hud.result.hide()
	v.film.start_replay()
	await _snap("replay")
	get_tree().quit()
