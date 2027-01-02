extends Node
## слова всіх битв і кадри вступу
const Battle := preload("res://scripts/sim/battle.gd")
func _ready():
	var arg := OS.get_cmdline_user_args()
	if arg[0]=="words":
		Battle.load_data()
		for k in Battle.BATTLES["_order"] if Battle.BATTLES.has("_order") else Battle.BATTLES:
			if Battle.BATTLES[k].get("tab","") in ["italy","thirty"]:
				for s in 2:
					var b := Battle.new(); b.setup(k,5)
					print(k," ",s," ",Speech.tongue(b,s),": ","\n      ".join(Speech.lines(b,s)))
		get_tree().quit(); return
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.start(arg[0], 0)
	m.view.intro.play(m.get_node("%Hud"))
	for i in 4:
		for j in 230: m.view._process(1.0/60)
		for j in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/in_%d.png"%i)
	get_tree().quit()
