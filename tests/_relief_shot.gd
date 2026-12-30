extends Node
## Кадри об'ємної карти: xvfb-run … res://tests/_relief_shot.tscn. Пише /tmp/r_*.png. Дані — справжній початок війни.
var v
func snap(n: String, wait := 70) -> void:
	RenderingServer.render_loop_enabled = false
	for i in wait: await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/r_%s.png" % n)

func go(p: Vector2, z: float) -> void:
	v.map._zoom = z; v.map._mid = p; v.map._place()

func _ready() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.campaign(0)
	v = m.map
	print("дерев: ", 0 if v.map.relief == null else v.map.relief.world.get_children().filter(func(q): return q is MultiMeshInstance3D).reduce(func(s, q): return s + q.multimesh.instance_count, 0), ", вікно рельєфу ", Vector2i.ZERO if v.map.relief == null else v.map.relief.world.size)
	if "--big" in OS.get_cmdline_user_args():
		get_window().size = Vector2i(2880, 1620)
		for i in 3: await get_tree().process_frame
		print("на Retina вікно рельєфу ", v.map.relief.world.size)
	var only := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7)
	for q in [["whole", v.map._rest(), 1.0], ["mid", Vector2(700, 330), 1.8], ["center", Vector2(750, 345), 3.4], ["alps", Vector2(560, 230), 3.0], ["coast", Vector2(640, 560), 3.0]]:
		if only == "" or q[0] in only.split(","):
			go(q[1], q[2])
			await snap(q[0])
	if only == "" or "war" in only:          # облога, згарища, поля битв
		var w = v.war
		var foe: Dictionary = w.armies(1)[0]
		foe["at"] = "piachentsa"; w.s["towns"]["piachentsa"]["siege"] = 3
		if not foe["squads"].any(func(q): return w.troop(q)["type"] == "battery"): foe["squads"].append(w.squad("puhy"))
		w.s["towns"]["asti"]["siege"] = 1
		w.s["towns"]["kremona"]["looted"] = 3; w.s["towns"]["lodi"]["looted"] = 1
		w.s["sites"] = [{"at": "paviia", "turn": 0}, {"at": "parma", "turn": 0}]
		w.look(); v.refresh(); v.map._sites_key = -1; v.map._hurt.clear()
		for q in [["war_near", Vector2(790, 370), 3.0], ["war_far", v.map._rest(), 1.0]]:
			go(q[1], q[2])
			await snap(q[0])
	if v.map.relief == null:                 # -- --flat: ті самі місця на пласкій
		get_tree().quit()
		return
	if only == "" or "winter" in only:
		v.war.s["turn"] = 4
		v.map._winter = 1.0; v.map._fall = 0.5; v.map.set_process(false); v.map.relief.season(1.0, 0.5)
		go(Vector2(620, 300), 1.8)
		await snap("winter", 5)
	if only == "" or "autumn" in only:
		v.map._winter = 0.0; v.map._fall = 1.0; v.map.set_process(false); v.map.relief.season(0.0, 1.0)
		go(Vector2(620, 300), 1.8)
		await snap("autumn", 5)
	get_tree().quit()
