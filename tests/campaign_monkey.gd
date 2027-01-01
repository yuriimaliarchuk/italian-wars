extends Node
## «Мавпа» на карті: випадковий гравець тисне все підряд у справжньому екрані кампанії, а після кожного кліку перевіряємо, чи цілий світ.
## godot --headless --path . res://tests/campaign_monkey.tscn -- --n=6 --seed=1
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
var bad := {}
var last := ""

func _bad(what: String) -> void:
	if not bad.has(what):
		bad[what] = [0, last]
	bad[what][0] += 1

func _world(w: Campaign) -> void:
	var ids := {}
	var leads := {}
	for a in w.s["armies"]:
		if a["squads"].is_empty(): _bad("порожня армія")
		if a["squads"].size() > int(w.d["most_squads"]): _bad("загонів більше, ніж можна")
		if not w.towns.has(a["at"]) and not w.nodes.has(a["at"]): _bad("армія ніде")
		if a["moves"] < 0: _bad("від'ємні кроки")
		if a["lead"] != "":
			if leads.has(a["lead"]): _bad("один полководець у двох арміях")
			leads[a["lead"]] = 1
		var foe := w.field_foe(a["at"], a["side"])
		if a["shut"] and foe.is_empty(): _bad("зачинені, а облоги нема")
		if a["shut"] and w.owner(a["at"]) != a["side"]: _bad("зачинені в чужому місті")
		if not a["shut"] and not foe.is_empty() and w.s["fight"].is_empty(): _bad("дві ворожі армії стоять поруч у полі")
		if not w.may_enter(a["at"], a["side"]): _bad("армія там, куди не можна: %s, бік %d" % [a["at"], a["side"]])
		for q in a["squads"]:
			if ids.has(q["id"]): _bad("один загін у двох арміях")
			ids[q["id"]] = 1
			if float(q["part"]) <= 0.0 or float(q["part"]) > 1.0001: _bad("частка людей %.2f" % q["part"])
			if q["owed"] < 0 or q["xp"] > 3: _bad("борг чи досвід поза межами")
	for side in 2:
		if w.s["gold"][side] < 0: _bad("скарбниця в мінусі")
		if w.crowd(side) > int(w.d["most_armies"]): _bad("армій більше, ніж можна")
	for k in w.towns:
		var t: Dictionary = w.s["towns"][k]
		if t["siege"] > 0 and not w.s["armies"].any(func(a): return a["at"] == k and not a["shut"] and w.prey(k, a["side"])): _bad("облога без облоги")
		if t["looted"] < 0 or t["stock"].any(func(x): return x < 0): _bad("від'ємне в місті")
	for id in w.s["lands"]:
		var l: Dictionary = w.s["lands"][id]
		if l["stock"] < 0 or l["wait"].min() < 0 or l["mood"].min() < 0 or l["mood"].max() > 100: _bad("земля %s поза межами" % id)
	for x in w.s["court"]:
		if x["trust"] < 0 or x["trust"] > 100 or not x["first"] and int(x["due"]) < int(w.s["turn"]): _bad("двір: довіра чи строк поза межами")
	for a in w.s["armies"]:
		for q in a["squads"]:
			if q.has("ally") and not w.States.ally(w, q["ally"], a["side"]): _bad("союзні вояки без союзу")
	for id in w.s["bands"]:
		var b: Dictionary = w.s["bands"][id]
		for x in w.Bands.squads(w, id):
			if x[0]["side"] != b["side"] or b["wait"]: _bad("ватага %s не в свого наймача" % id)
		if b["men"].size() != 2 or b["side"] >= 0 and int(b["till"]) <= int(w.s["turn"]): _bad("контракт %s прострочено" % id)
	for q in w.s["ask"]:
		if not q["kind"] in ["court", "story", "fell", "lore", "world"] and w.army(q["army"]).is_empty(): _bad("питання про армію, якої нема: " + q["kind"])

func _buttons(c: Node, out: Array) -> void:
	for x in c.get_children():
		if x is CanvasItem and not x.visible: continue
		if x is Button and not x.disabled: out.append(x)
		_buttons(x, out)

func _name(b: Button) -> String:
	if b.text != "": return b.text
	if b is CampaignUi.Round: return "(%s)" % b.sign_name
	for l in b.find_children("*", "Label", true, false): return l.text
	return b.tooltip_text.get_slice("\n", 0)

func _screen(v: CampaignView) -> void:
	if v._ask.visible:
		var l: Array = []
		_buttons(v._ask, l)
		if l.is_empty(): _bad("вікно без жодної кнопки")
		if not v.get_global_rect().grow(1).encloses(v._ask.get_global_rect()): _bad("вікно вилазить за екран: %s %s" % [v._ask.find_children("*", "Label", true, false)[0].text, v._ask.size])
	elif not v.war.idle() and v.war.s["side"] == v.me(): _bad("гра чекає на рішення, а вікна нема")
	if v._deck.visible and v._deck.size.x > v.size.x - v.RADAR_W - v.DESK_W + 20.0: _bad("дошка ширша за місце: %d" % v._deck.size.x)
	for q in [["підказка", v._tip], ["картка", v._info], ["аркуш", v._paper]]:
		if q[1].visible and not v.get_global_rect().grow(1).encloses(q[1].get_global_rect()): _bad("%s за екраном %s" % [q[0], q[1].get_global_rect()])

func _ready() -> void:
	CampaignMap.keep = false
	Campaign.Chronicle.BOOK = "user://test_chronicle.json"
	var arg := {}
	for a in OS.get_cmdline_user_args():
		arg[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	preload("res://scripts/sim/battle.gd").load_data()
	Engine.time_scale = 40.0
	AudioServer.set_bus_mute(0, true)
	var root := Control.new()
	root.size = Vector2(1440, 810)
	add_child(root)
	for g in int(arg.get("n", "6")):
		var dice := int(arg.get("seed", "1")) + g
		var r := RandomNumberGenerator.new()
		r.seed = dice
		var w := Campaign.new()
		var heir := {}
		if arg.has("heir"):                  # --heir: попередній розділ спершу грає сам комп'ютер, а мавпа дістає світ після нього
			var was: Dictionary = Campaign.Chronicle.beside(arg["map"], -1)
			var old := Campaign.new()
			old.start(was["key"], -1, dice, {})
			while old.s["over"] == -2:
				if old.s["fight"].is_empty(): old.step()
				else: preload("res://scripts/campaign/campaign_battle.gd").auto(old)
			heir = Campaign.Chronicle.dress(Campaign.Chronicle.sum_up(old, g % 2), was)
		w.start(arg.get("map", "milan"), g % 2, dice, heir)
		var v := CampaignView.new(w)
		root.add_child(v)
		v.leave.connect(func(): pass)
		v.fight.connect(func():
			if r.randf() < 0.3: w.s["fight"]["left"] = true; w.save()          # вийшов посеред бою
			else: Bridge.auto(w); w.save()
			v.refresh())
		var clicks := 0
		var stuck := 0
		while w.s["over"] == -2 and clicks < 2500 and stuck < 400:
			await get_tree().process_frame
			if not v.my_turn() and not v._ask.visible:
				stuck += 1
				continue
			stuck = 0
			clicks += 1
			var l: Array = []
			if v._ask.visible: _buttons(v._ask, l)
			else:
				_buttons(v, l)
				l = l.filter(func(b): return not (b is CampaignUi.Round and b.sign_name == "menu") and b != v._next)
			var dice2 := r.randf()
			if v._ask.visible or dice2 < 0.35 and not l.is_empty():
				if l.is_empty(): break
				var b: Button = l[r.randi() % l.size()]
				last = _name(b)
				b.pressed.emit()
			elif dice2 < 0.80:
				var goes: Array = v._way.keys()
				var k: String = goes[r.randi() % goes.size()] if not goes.is_empty() and r.randf() < 0.6 else w.towns.keys()[r.randi() % w.towns.size()]
				last = "клік " + w.title(k)
				v.click(k, r.randf() < 0.5)
			elif dice2 < 0.90:
				var ev := InputEventKey.new()
				ev.pressed = true
				ev.keycode = [KEY_TAB, KEY_T, KEY_1, KEY_2, KEY_3, KEY_SPACE, KEY_R, KEY_L, KEY_G, KEY_ESCAPE, KEY_P, KEY_C][r.randi() % 12]
				last = "клавіша " + OS.get_keycode_string(ev.keycode)
				v._unhandled_key_input(ev)
			else:
				last = "кінець ходу"
				v._end()
			_world(w)
			if clicks % 7 == 0:
				for i in 3: await get_tree().process_frame
				_screen(v)
			if clicks % 25 == 0:                  # записати й прочитати — те саме
				w.save()
				var w2 := Campaign.new()
				if not w2.restore(): _bad("запис не читається")
				else:
					var now: Dictionary = preload("res://scripts/data_util.gd").whole(w.s.duplicate(true))        # 1.0 і 1 — те саме
					for q in w.s:
						if JSON.stringify(w2.s[q]) != JSON.stringify(now[q]): _bad("після читання інше: %s" % q); if not bad.has("зразок " + q): _bad("зразок " + q); print(q, "\n  ", JSON.stringify(w.s[q]).left(400), "\n  ", JSON.stringify(w2.s[q]).left(400))
		if stuck >= 400: _bad("гра зависла: сторона %s, бій %s, питання %s" % [w.s["side"], w.s["fight"], w.s["ask"]])
		print("війна %d (кості %d): кліків %d, хід %d, кінець %s" % [g, dice, clicks, w.s["turn"], w.s["over"]])
		v.queue_free()
		await get_tree().process_frame
	for k in bad: print("ПОГАНО %d× %s   (уперше після: %s)" % [bad[k][0], k, bad[k][1]])
	print("МАВПА: видів негараздів %d" % bad.size())
	get_tree().quit()
