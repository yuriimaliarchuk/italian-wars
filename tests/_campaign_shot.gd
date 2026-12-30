extends Node
## Кадри стратегічної карти: xvfb-run … res://tests/_campaign_shot.tscn. Пише /tmp/c_*.png
func snap(n: String) -> void:
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/c_%s.png" % n)

func _ready() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.campaign(0)
	var v = m.map
	var w = v.war
	await snap("start"); v.click("milan"); v._tab = "town"; v.refresh(); await snap("town"); v._tab = "army"; v._chosen = w.army(2)["squads"][0]["id"]; v.refresh(); await snap("card"); v.click("")
	v.click("milan")
	v.map.over = "kremona"
	await snap("army")
	# серед війни: облога, пожежа, старі поля битв, вдача, режими
	var me: Dictionary = w.army(2)
	var foe: Dictionary = w.armies(1)[0]
	foe["at"] = "piachentsa"; w.s["towns"]["piachentsa"]["siege"] = 4
	w.s["towns"]["bolonia"]["looted"] = 3; w.s["towns"]["lodi"]["looted"] = 2
	w.s["sites"] = [{"at": "kremona", "turn": 0}, {"at": "paviia", "turn": 0}]
	w.s["lead"] = {"Лотрек": {"got": ["payer", "victor"]}, "Лескен": {"got": []}, "Просперо Колонна": {"got": []}, "Маркіз Пескара": {"got": []}}
	w.armies(0)[1]["mode"] = "camp"
	me["squads"][1]["part"] = 0.45; me["squads"][0]["owed"] = 1; me["squads"][0]["ask"] = true
	w.s["turn"] = 4
	w.look(); v.refresh()
	for i in 90: await get_tree().process_frame
	await snap("war")
	v.map._zoom = 1.9; v.map._mid = Vector2(745, 370); v.map._place()
	await snap("near")
	v.map._zoom = 1.0; v.map._mid = CampaignMap.VIEW.get_center(); v.map._place()
	me["at"] = "lodi"; me["moves"] = 3; w.look(); v.refresh(); v.click("lodi"); v.click("piachentsa", true)
	await snap("ask")
	print("бій: ", w.s["fight"])
	if "--field" in OS.get_cmdline_user_args():
		v.fight.emit()
		await snap("field")
		var sim = m.view.sim
		m.view.begin(); m.view.set_process(false)
		sim.ai_sides = [true, true]
		while not sim.done: sim.tick(); sim.events.clear()
		m.view.set_process(true)
		m.from_battle()
	else:
		preload("res://scripts/campaign/campaign_battle.gd").auto(w, 1)
	v.refresh()
	await snap("after")
	w.s["report"] = {}
	w.s["ask"] = [{"kind": "spoils", "side": 0, "army": 2, "foe": foe["id"], "worth": 17, "at": "piachentsa"}]
	v.refresh()
	await snap("spoils")
	w.s["ask"] = [{"kind": "town", "side": 0, "army": 2, "at": "bolonia"}]
	v.refresh()
	await snap("fall")
	w.s["ask"] = []; w.s["turn"] = 9; v.refresh(); v._end()
	await snap("pay")
	v._ask.hide()
	get_window().size = Vector2i(1440, 932)
	for i in 3: w.army(2)["squads"].append(w.squad("lands"))
	v.picked = 2; v._tab = "army"; w.s["hold"][0] = 3; v.refresh()
	await snap("full")
	w.s["hold"][0] = 0
	v._end_now()
	for i in 400:
		await get_tree().process_frame
		if v.my_turn() or not w.s["fight"].is_empty(): break
	w.s["fight"] = {}; w.s["side"] = 1; w.news = [{"at": "bresha", "kind": "fight"}]
	print("камера летить: ", v._watch())
	for i in 300:
		await get_tree().process_frame
		if not v.map.moving(): break
	await snap("fly")
	w.s["side"] = 0; v._was = false; v._process(0.0)
	for i in 300:
		await get_tree().process_frame
		if not v.map.moving(): break
	print("камера вернулась: ", v.map._zoom)
	v.map._winter = 0.9
	await snap("winter")
	get_tree().quit()
