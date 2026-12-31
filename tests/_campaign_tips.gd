extends Node
## Кадри перших ходів: підказки, підсумок, клавіші. /tmp/t_*.png
func snap(n: String) -> void:
	for i in 4: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/t_%s.png" % n)


func key(k: int) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.pressed = p
		Input.parse_input_event(ev)
	for i in 2: await get_tree().process_frame


func _ready() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.campaign(0)
	var v = m.map
	var w = v.war
	await snap("pick")
	await key(KEY_TAB)
	print("Tab вибрав: ", w.army(v.picked).get("lead", "—"))
	await snap("go")
	await key(KEY_2)
	print("2 — режим: ", w.army(v.picked)["mode"])
	await key(KEY_SPACE)
	for i in 80: await get_tree().process_frame
	print("пробіл наблизив: ", v.map._zoom)
	await key(KEY_SPACE)
	for i in 80: await get_tree().process_frame
	print("пробіл віддалив: ", v.map._zoom)
	await key(KEY_T)
	print("T — місто: ", v.town)
	await key(KEY_ESCAPE)
	for turn in 4:
		await key(KEY_ENTER)
		if v._ask.visible: v._ask.hide(); v._end_now()
		for i in 3000:
			await get_tree().process_frame
			if not w.s["fight"].is_empty(): v.Bridge.auto(w); v._done()
			while not w.s["ask"].is_empty():
				if w.s["ask"][0]["kind"] == "court": w.Court.choose(w, w.s["ask"][0], "win")
				elif w.s["ask"][0]["kind"] == "event": w.Events.choose(w, w.s["ask"][0], w.Events.find(w, w.s["ask"][0]["id"])["options"].size() - 1)
				else: v.Deeds.choose(w, w.s["ask"][0], "ransom" if w.s["ask"][0]["kind"] == "spoils" else "tribute")
			if v.my_turn(): break
		for i in 40: await get_tree().process_frame
		await snap("news%d" % turn)
		if turn == 1:
			v._read(v._events[0])
			for i in 60: await get_tree().process_frame
			await snap("event")
			await key(KEY_L)
			await snap("lists")
			await key(KEY_R)
			await snap("report")
			await key(KEY_ESCAPE)
			v.map.whole()
			await key(KEY_G)
			await snap("goal")
			await key(KEY_ESCAPE)
	print("підказки прочитано: ", w.s["tips"])
	m.to_menu()
	m.campaign(1)
	v = m.map
	for i in 1500:
		await get_tree().process_frame
		if v.my_turn() or not v.war.s["fight"].is_empty(): break
	await snap("empire")
	print("за Імперію: мій хід ", v.my_turn(), ", хід ", v.war.s["turn"])
	get_tree().quit()
