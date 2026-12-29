extends Node
## Кадри стратегічної карти: xvfb-run … res://tests/_campaign_shot.tscn. Пише /tmp/c_*.png
func snap(n: String) -> void:
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/c_%s.png" % n)

func _ready() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await snap("menu")
	m.campaign(0)
	var v = m.map
	await snap("start")
	v.war.rng.seed = 3
	v.click("milan")
	v.map.over = "paviia"
	await snap("army")
	v.war.s["gold"][0] = 0
	v._end()
	for i in 900:
		await get_tree().process_frame
		if v.my_turn() or not v.war.s["fight"].is_empty(): break
	v.click("milan")
	await snap("turn2")
	# битва під Міланом: імперці стоять у Лоді
	v.war.s["fight"] = {}
	v.war.s["side"] = 0
	var foe = v.war.armies(1)[0]
	for x in v.war.armies(1).slice(1): x["at"] = "trento"
	foe["at"] = "lodi"; foe["shut"] = false
	v.war.army(2)["at"] = "milan"; v.war.army(2)["moves"] = 3
	v.war._sweep()
	v.refresh(); v.click("milan")
	await snap("reach")
	v.map._zoom = 1.9; v.map._mid = Vector2(720, 330); v.war.s["turn"] = 8; v.refresh(); v.map._winter = 1.0; v.map._place()
	await snap("winter")
	v.map._zoom = 1.0; v.war.s["turn"] = 0; v.map._winter = 0.0
	v.click("lodi", true)
	await snap("ask")
	print("бій: ", v.war.s["fight"])
	if not v.war.s["fight"].is_empty():
		v.fight.emit()
		if "--map" in OS.get_cmdline_user_args(): get_tree().quit(); return
		await snap("field")
		var sim = m.view.sim
		m.view.begin()
		m.view.set_process(false)
		sim.ai_sides = [true, true]
		while not sim.done: sim.tick(); sim.events.clear()
		m.view.set_process(true)
		for i in 5: await get_tree().process_frame
		m.view.ended.emit()
		await snap("result")
		m.from_battle()
		await snap("back")
		v.war.s["fight"] = {}; v.war.army(2)["moves"] = 3; v.war.army(2)["at"] = "milan"; v.war.s["towns"]["paviia"]["siege"] = 3
		foe["at"] = "paviia"; v.refresh(); v.map._mid = CampaignMap.VIEW.get_center(); v.map._place(); v.click("milan"); v.click("novara")
		for i in 30:
			if not v.map.moving(): break
			await get_tree().process_frame
			if i == 1: await snap("march")
		print("доїхав: ", not v.map.moving(), " ", v.war.army(2)["at"])
		await snap("town")
		print(v.war.s["log"].slice(-3), v.war.s["armies"])
	get_tree().quit()
