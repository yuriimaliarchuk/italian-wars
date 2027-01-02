extends Node
## Перевірки: godot --headless --path . res://tests/test_runner.tscn
const Battle := preload("res://scripts/sim/battle.gd")
const F := preload("res://scripts/sim/formation.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
const View := preload("res://scripts/view/battle_view.gd")
var bad := 0


var _fail := {}                 # перевірка → скільки разів не пройшла в цій групі

func ok(c: bool, what: String) -> void:
	print(("OK    " if c else "мимо  ") + what)
	if not c:
		bad += 1
		var k := what.split("(")[0].split(":")[0]
		_fail[k] = [int(_fail.get(k, [0])[0]) + 1, what]


## Бій — це кості. Групу, де щось не вийшло, граємо ще двічі з іншою вдачею: помилка — те, що не вийшло двічі з трьох.
func _group(fn: Callable) -> void:
	var was := bad
	var d0 := dice
	_fail = {}
	await fn.call()
	if bad > was:
		var sum := {}
		for turn in 2:
			for k in _fail:
				sum[k] = [int(sum.get(k, [0])[0]) + 1, _fail[k][1]]
			_fail = {}
			dice += 1
			print("--- ще раз: %s" % fn.get_method())
			await fn.call()
		for k in _fail:
			sum[k] = [int(sum.get(k, [0])[0]) + 1, _fail[k][1]]
		bad = was
		for k in sum:
			if sum[k][0] > 1:
				bad += 1
				print("FAIL  " + sum[k][1])
	dice = d0


var dice := 7                    # --dice=8: ті самі перевірки з іншою вдачею

## Самі піки й алебарди — мішень для перевірок, де розсип стрільців перед квадратом стояв би вже серед ворогів.
func bare() -> String:
	var d: Dictionary = Battle.FORMS["battaglia"].duplicate(true)
	d["blocks"] = d["blocks"].filter(func(b): return b["role"] != "shot")
	for m in d["modes"]:
		for k in ["l", "r"]: d["modes"][m]["at"].erase(k)
	d["kin"] = "battaglia"
	Battle.FORMS["_bare"] = d
	return "_bare"


func duel(a: Dictionary, b: Dictionary, sec: float, prep := Callable()) -> Object:
	seed(dice)
	var s = Battle.new()
	s.ai_sides = [false, false]
	Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [a, {"type": "gendarmes", "x": -280, "y": 280}], "army1": [b, {"type": "gendarmes", "x": 280, "y": 280}]}
	s.setup("_t")
	for f in s.forms:
		f.quality = 1.0
		f.auto = false; f.alert = false      # самостійність перевіряємо окремо
	if prep.is_valid():
		prep.call(s)
	while s.t < sec and not s.done:
		s.tick()
	return s


func _ready() -> void:
	Battle.load_data()
	for q in OS.get_cmdline_user_args():
		if q.begins_with("--dice="): dice = int(q.trim_prefix("--dice="))
	if "--tape" in OS.get_cmdline_user_args():
		await _tape()
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--run" in OS.get_cmdline_user_args():
		await _group(_run_apart)
		await _group(_about)
		await _group(_horses_apart)
		await _group(_horses_calm)
		await _group(_riders_strike)
		await _group(_helpers_strike)
		await _group(_steady_mind)
		await _group(_rout_centre)
		await _group(_reform_apart)
		await _group(_melee_apart)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit(1 if bad else 0)
		return
	if "--campaign" in OS.get_cmdline_user_args():
		await _group(_campaign)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit(1 if bad else 0)
		return
	if "--maps" in OS.get_cmdline_user_args():
		await _group(_data)
		await _group(_library)
		await _group(_map_editor)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit(1 if bad else 0)
		return
	if "--gunners" in OS.get_cmdline_user_args():
		await _group(_overhead)
		await _group(_behind)
		await _group(_ranks)
		await _group(_facing)
		await _group(_calm)
		await _group(_ride_off)
		await _group(_serry)
		await _group(_halts)
		await _group(_swords)
		await _group(_gunners)
		await _group(_wave)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--orders" in OS.get_cmdline_user_args():
		await _group(_orders)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--watched" in OS.get_cmdline_user_args():
		await _group(_watched)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--evolve" in OS.get_cmdline_user_args():
		await _group(_evolve)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--obey" in OS.get_cmdline_user_args():
		for fn in [_autonomy, _near_attack, _obey, _cavalry, _mouse, _picture, _tape]: await _group(fn)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--seen" in OS.get_cmdline_user_args():
		await _group(_field_look)
		await _group(_bodies)
		await _group(_hooves)
		await _group(_told)
		await _group(_panel)
		await _group(_smart_line)
		await _group(_recalls)
		await _group(_steps)
		await _group(_omens)
		for fn in [_rain_numbers, _low_mud, _omens_told, _marsh, _true_ranks, _wings_fair, _fine_men, _fine_land, _no_tops, _light_horse, _bad_war, _more_units, _riders_last, _own_field, _school, _one_flag, _sound_box, _river, _fornovo, _caught, _more_wars, _riders_fire, _bolts, _dragoons, _new_kinds, _clean_break, _keeps_choice, _walls, _reserves, _design, _speech, _on_fire, _pump_parts, _blast_feel, _leave_field, _arrays, _many_goals]: await _group(fn)
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	if "--mouse" in OS.get_cmdline_user_args():
		_mark_part()
		await _mouse()
		_staff_men()
		_colors()
		print("ПОМИЛОК: %d" % bad)
		get_tree().quit()
		return
	var all: Array[Callable] = [
		_campaign, _data, _data_forms, _field_look, _bodies, _hooves, _panel, _smart_line, _recalls, _steps, _omens,
		_rain_numbers, _low_mud, _omens_told, _marsh, _true_ranks, _wings_fair, _fine_men, _fine_land, _no_tops, _light_horse, _bad_war, _more_units, _riders_last, _own_field, _school, _one_flag, _sound_box, _river, _fornovo, _caught, _more_wars, _riders_fire, _bolts, _dragoons, _new_kinds, _clean_break, _keeps_choice, _walls, _reserves, _design, _speech, _on_fire, _pump_parts, _blast_feel,
		_leave_field, _arrays, _many_goals, _told, _side_colors, _watched, _orders, _budget, _shape, _rules, _battles,
		_horses, _routes, _cavalry, _weight, _near_attack, _obey, _evolve, _overhead, _behind, _ranks, _facing, _calm,
		_ride_off, _serry, _halts, _swords, _gunners, _wave, _picture, _mark_part, _mouse, _own_fire, _jitter,
		_staff_men, _colors, _view, _menu_path, _squads, _depth, _run_apart, _about, _horses_apart, _horses_calm,
		_riders_strike, _helpers_strike, _steady_mind, _rout_centre, _reform_apart, _melee_apart, _own_models,
		_card_figures, _library, _map_editor, _walking, _crowded, _mood_men, _tape,
	]
	var part := [0, 1]           # --part=2/4: друга чверть усіх перевірок, щоб GitHub ганяв їх поруч
	for q in OS.get_cmdline_user_args():
		if q.begins_with("--part="):
			var x := q.trim_prefix("--part=").split("/")
			part = [int(x[0]) - 1, int(x[1])]
	for i in all.size():
		if i % part[1] == part[0]:
			var t0 := Time.get_ticks_msec()
			await _group(all[i])
			print("час %s: %d с" % [all[i].get_method(), (Time.get_ticks_msec() - t0) / 1000])
	print("ПОМИЛОК: %d" % bad)
	get_tree().quit(1 if bad else 0)


const DataCheck := preload("res://scripts/sim/data_check.gd")

func _data() -> void:
	var wrong := DataCheck.run()
	ok(wrong.is_empty(), "дані без помилок: %s" % "; ".join(wrong))
	# навмисне псуємо копії: кожен одрук має дати своє повідомлення
	var broken := func(path: String, text: String) -> Array:
		DirAccess.make_dir_recursive_absolute(("user://bad/" + path).get_base_dir())
		FileAccess.open("user://bad/" + path, FileAccess.WRITE).store_string(text)
		var out: Array = DataCheck.run("user://bad/")
		DirAccess.remove_absolute("user://bad/" + path)
		return out
	_wipe_lib("user://bad/")
	DirAccess.remove_absolute("user://bad/balance.json")
	var push := FileAccess.get_file_as_string("res://data/battles/push.json")
	for q in [
		["battles/push.json", push.replace("\"tercio\"", "\"tertio\""), "«tercio»", "одрук у назві роду війська"],
		["battles/push.json", push.replace("\"stance\"", "\"stanse\""), "«stance»", "одрук у ключі загону"],
		["battles/push.json", push.replace("\"map\": \"push\"", "\"map\": \"pushh\""), "нема поля «pushh». Може, «push»?", "битва на полі, якого нема"],
		["battles/new.json", "{\"base\": \"bicoca\"}", "«bicocca»", "основа битви, якої нема"],
		["battles/new.json", "{\"base\": \"push\", \"balance\": {\"PAACE\": 1}}", "«PACE»", "одрук у числі балансу"],
		["battles/new.json", "{\"base\": \"push\", \"army0\": [{\"type\": \"tercio\", \"x\": 0, \"y\": 90, \"set\": {\"blocks\": [{\"id\": \"pikes\", \"n\": 100}]}}]}", "«pike»", "поправка частини, якої нема"],
		["maps/new.json", "{\"name\": \"Х\", \"hills\": [{\"x\": 0, \"y\": 0, \"r\": 40}]}", "«h»", "пагорб без висоти"],
		["units/new.json", "{\"base\": \"new\"}", "по колу", "рід, що спирається сам на себе"],
		["balance.json", "{\n\"a\": {\n\"X\": 1,,\n}}", "рядок 3", "зайва кома, з номером рядка"],
	]:
		wrong = broken.call(q[0], q[1])
		ok(wrong.any(func(l): return q[2] in l), "перевірка даних: %s: %s" % [q[3], wrong.slice(0, 2)])
	ok(DataCheck.run().is_empty(), "перевірка даних: після псування все на місці")


## Бібліотека: успадкування, поля окремо від битв, поправки загонові, свої роди військ.
func _library() -> void:
	const Lib := preload("res://scripts/sim/library.gd")
	ok(Lib.patch({"a": 1, "b": {"c": 2, "d": 3}, "l": [1]}, {"a": null, "b": {"c": 5}, "l+": [2]}) == {"b": {"c": 5, "d": 3}, "l": [1, 2]}, "злиття: null прибирає, словники вглиб, плюс дописує")
	ok(Lib.patch([{"id": "x", "n": 1}, {"id": "y", "n": 2}], [{"id": "y", "n": 9}]) == [{"id": "x", "n": 1}, {"id": "y", "n": 9}], "злиття: частини — за id")
	for k in Lib.raw["battles"]:
		var full := Lib.battle(k)
		ok(Lib.same(Lib.patch(Lib.under(full, ""), Lib.slim(full)), full) and Lib.slim(full).size() <= Lib.raw["battles"][k].size() + 1, "%s: у файл іде лише своє, і збирається назад такою самою" % k)
	_wipe_lib("user://test_lib/")
	Lib.home = "user://test_lib/"
	Lib.save("units", "old_guard", {"base": "tercio", "name": "Стара гвардія", "morale": 170, "blocks": [{"id": "pike", "n": 400}]})
	Lib.save("maps", "bald", {"name": "Гола рівнина", "hills": []})
	Lib.save("battles", "moved", {"base": "bicocca", "map": "bald", "name": "Бікокка в полі", "ditch": {"ax": -20, "ay": 0, "bx": 20, "by": 0, "w": 4}})
	Lib.save("battles", "moved2", {"base": "bicocca", "ditch": null, "army0+": [{"type": "old_guard", "x": 200, "y": 200, "set": {"disc": 0.9}}], "balance": {"PACE": 0.25}})
	Battle.load_data()
	ok(DataCheck.run().is_empty(), "свої сутності проходять перевірку: %s" % [DataCheck.run().slice(0, 2)])
	var a: Dictionary = Battle.BATTLES["bicocca"]
	var b: Dictionary = Battle.BATTLES["moved"]
	ok(b["map"] == "bald" and b["hills"].is_empty() and not b.has("villages") and b["ditch"]["w"] == 4 and Lib.same({"q": a["army0"]}, {"q": b["army0"]}), "інше поле одним словом: земля нова, війська ті самі, свій рів поверх")
	ok(b["tab"] == "own" and a["tab"] == "italy", "похідна битва — серед своїх")
	var c: Dictionary = Battle.BATTLES["moved2"]
	ok(not c.has("ditch") and c.has("villages") and c["army0"].size() == a["army0"].size() + 1, "null прибрав рів, а загін додався")
	for y in [1520, 1643]:
		var u := Battle.era("old_guard", y)
		var t := Battle.era("tercio", y)
		ok(u["blocks"][0]["n"] == 400 and u["blocks"][1]["n"] == t["blocks"][1]["n"] and u["blocks"][1]["role"] == t["blocks"][1]["role"] and u["kin"] == "tercio", "свій рід у %d: піки свої, рукави — як у терції того року" % y)
	var s = Battle.new()
	s.launch("moved2", 0, 5)
	var g = s.forms.filter(func(f): return f.unit == "old_guard")[0]
	ok(g.type == "tercio" and g.name == "Стара гвардія" and g.blocks[0].n == 400 and g.disc >= 0.9 and g.morale0 >= 170.0, "свій рід і поправка дійшли до бою")
	ok(is_equal_approx(float(s.B["PACE"]), 0.25), "число балансу лише для цієї битви")
	s.cmd("begin")
	for i in 100: s.tick()
	s.close()
	var s2 = Battle.new()
	s2.setup("push", 5)
	ok(is_equal_approx(float(s2.B["PACE"]), float(Battle.B0["PACE"])), "в іншій битві воно звичайне")
	s2.close()
	Lib.save("units", "loop_a", {"base": "loop_b"})
	Lib.save("units", "loop_b", {"base": "loop_a"})
	Lib.save("battles", "loop", {"base": "loop"})
	Battle.load_data()
	ok(not Battle.FORMS.has("loop_a") and Battle.FORMS.has("tercio"), "коло в основах не валить гру")
	_wipe_lib("user://test_lib/")
	Lib.home = ""
	Battle.load_data()
	ok(not Battle.BATTLES.has("moved"), "прибрано")


func _wipe_lib(root: String) -> void:
	for k in ["units", "maps", "battles"]:
		for f in DirAccess.get_files_at(root + k) if DirAccess.dir_exists_absolute(root + k) else PackedStringArray():
			DirAccess.remove_absolute(root + k + "/" + f)


## Межа часу: тик великої битви мусить вкладатись. Міряємо відносно швидкості самої машини, щоб повільний сервер не лаявся дарма.
func _budget() -> void:
	var a := Time.get_ticks_usec()
	var x := 0.0
	for i in 2000000: x += sin(i)
	var unit := (Time.get_ticks_usec() - a) / 1000.0
	seed(4 + dice - 7)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("rocroi")
	var ms: Array = []
	while s.t < 70.0 and not s.done:
		var t0 := Time.get_ticks_usec()
		s.tick()
		s.events.clear()
		if s.t > 30.0: ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	ms.sort()
	var mid: float = ms[ms.size() / 2]
	var top: float = ms[int(ms.size() * 0.99)]
	ok(mid < unit * 0.16 and top < unit * 0.45, "тик Рокруа вкладається в межу: звичайний %.1f мс, важкий %.1f мс (міра машини %.0f мс)" % [mid, top, unit])


## Барва війська іде за прапором полководця, і сторони завжди різні.
func _side_colors() -> void:
	for q in [["pavia", true], ["rocroi", false], ["whitemountain", false], ["marignano", false], ["poligon_kin_kin", true]]:
		var s = Battle.new()
		s.setup(q[0])
		var r: Array = ViewUnits.reds(s.forms)
		ok(r[0] == q[1] and r[1] != q[1], "%s: червоні шарфи з того боку, що й червоний прапор" % q[0])


func _data_forms() -> void:
	for k in Battle.FORMS:
		if k.begins_with("_"):
			continue
		var d: Dictionary = Battle.FORMS[k]
		for m in d["modes"]:
			var at: Dictionary = d["modes"][m]["at"]
			ok(d["blocks"].all(func(b): return at.has(b["id"])), "%s/%s: у всіх частин є місце" % [k, m])
	for k in Battle.BATTLES:
		if not k.begins_with("_"):
			ok((Battle.BATTLES[k]["army0"] + Battle.BATTLES[k]["army1"]).all(func(a): return Battle.FORMS.has(a["type"])), "%s: усі формації відомі" % k)


func _shape() -> void:
	for k in Battle.FORMS:
		if k.begins_with("_"):
			continue
		_shape_of(k, Battle.FORMS[k], k)
		for e in Battle.FORMS[k].get("eras", []):
			_shape_of(k, Battle.era(k, int(e["from"])), "%s %d" % [k, e["from"]])


func _shape_of(k: String, d: Dictionary, title: String) -> void:
	var f := F.new()
	f.setup(0, 0, {"type": k, "x": 0, "y": 0}, d)
	for m in f.def["modes"]:
		f.set_mode(m)
		var good := true
		for b in f.blocks:
			var seen := {}
			for i in b.n:
				seen[(b.slots[i] * 10.0).round()] = true
			good = good and seen.size() == b.n
		ok(good, "%s/%s: кожен боєць має своє місце" % [title, m])
		# різні частини не стоять одна на одній (крім стрільців усередині їжака)
		var clash := false
		for i in f.blocks.size():
			for j in range(i + 1, f.blocks.size()):
				var a = f.blocks[i]
				var b = f.blocks[j]
				var gap := Vector2(absf(a.off.x - b.off.x) - a.hw - b.hw, absf(a.off.y - b.off.y) - a.hd - b.hd)
				if not d.get("mount", false) and not a.layout.has("hollow") and not b.layout.has("hollow") and maxf(gap.x, gap.y) < -1.0:
					clash = true
		ok(not clash, "%s/%s: частини не перетинаються" % [title, m])


func _rules() -> void:
	var pike := {"type": "tercio", "x": 0, "y": 60}
	var cav := {"type": "gendarmes", "x": 0, "y": 60}
	var charge := func(s): s.order_attack(s.forms[2], s.forms[0], true)
	var a = duel(pike, cav, 30.0, charge)
	ok(a.forms[2].morale < 60.0, "кіннота розбивається об піки спереду (дух %d)" % a.forms[2].morale)
	var quiet := func(s):
		s.forms[0].fire = false
		s.forms[0].set_mode("front")
		s.forms[2].c = Vector2(26, -60)
		s.forms[2].blocks[0].snap()
		charge.call(s)
	var b = duel(pike, cav, 22.0, quiet)
	ok(int(b.forms[0].losses.get("cav", 0)) > 25, "кіннота топче стрільців без пік (%d)" % int(b.forms[0].losses.get("cav", 0)))
	var h = duel(pike, cav, 22.0, func(s):
		s.forms[0].fire = false
		s.forms[0].set_mode("hedgehog")
		for x in s.forms[0].blocks: x.snap()
		charge.call(s))
	ok(int(h.forms[0].losses.get("cav", 0)) < int(b.forms[0].losses.get("cav", 0)) / 3, "їжак рятує від кінноти (%d)" % int(h.forms[0].losses.get("cav", 0)))
	_initiative(pike)
	_shooters(pike)
	_drill(pike)
	_stand(pike)
	_ground()
	_support()
	_autonomy()
	_field()
	_artillery()
	_posts()
	_alive()
	_bound(pike)
	_scenes()
	_newer()
	var gal = duel({"type": "gendarmes", "x": 0, "y": 200}, {"type": "gendarmes", "x": 0, "y": 200}, 1.0)
	gal.order_move(gal.forms[0], Vector2(0, 40), Vector2.ZERO, true)
	for i in 100: gal.tick()
	ok(gal.forms[0].cohesion() > 0.6, "кіннота чвалом тримає лаву (%.2f)" % gal.forms[0].cohesion())
	# глибина строю
	for ty in ["gendarmes", "tercio", "brigade", "colunela"]:
		var g := F.new()
		g.setup(0, 0, {"type": ty, "x": 0, "y": 0}, Battle.FORMS[ty])
		var r0 := g.ranks()
		g.set_wide(0.5)
		var r1 := g.ranks()
		g.set_wide(1.6 if g.blocks.size() > 1 else 2.0)
		var hit := false
		for i in g.blocks.size():
			for j in range(i + 1, g.blocks.size()):
				var x = g.blocks[i]
				var y = g.blocks[j]
				if maxf(absf(x.off.x - y.off.x) - x.hw - y.hw, absf(x.off.y - y.off.y) - x.hd - y.hd) < -1.3:
					hit = true
		ok(r1 > r0 and g.ranks() < r0 and not hit, "%s: глибина міняється %d → %d → %d рядів, частини не налазять" % [ty, r0, r1, g.ranks()])
	# стрільці дивляться на ціль
	var sh = duel(pike, {"type": "battaglia", "x": -45, "y": 5}, 14.0, func(q): q.forms[2].stance = "hold")
	var aimed := 0
	var good := true
	for b0 in sh.forms[0].blocks:
		if b0.is_shooter() and b0.aim != Vector2.ZERO:
			aimed += 1
			good = good and b0.aim.dot((sh.forms[2].c - b0.c).normalized()) > 0.9 and absf(angle_difference(b0.buf[12], b0.aim.angle())) < 0.15
	ok(aimed > 0 and good, "стрільці розвернуті до ворога (%d рукавів)" % aimed)
	# удар у певну частину: жандарми б'ють саме мушкетерів, а не пік
	for want in ["s1", "s2"]:
		var lost := {}          # п'ять боїв разом: один удар — це ще й щастя
		var narrow := 0.0
		for d in 5:
			dice += 1
			var hitp = duel({"type": "brigade", "x": 0, "y": 40}, {"type": "gendarmes", "x": 10, "y": 60}, 0.5)
			hitp.order_attack(hitp.forms[2], hitp.forms[0], true, hitp.forms[0].blocks.filter(func(q): return q.id == want)[0])
			narrow = maxf(narrow, hitp.forms[2].width(hitp.forms[2].wide))
			while hitp.t < 16.0: hitp.tick()
			for q in hitp.forms[0].orig: lost[q.id] = lost.get(q.id, 0) + q.n0 - q.n
		dice -= 5
		ok(narrow < 50.0 and lost[want] >= 60 and lost[want] > lost["p1"] * 1.25 and lost[want] == lost.values().max(), "наказ бити частину %s: за п'ять боїв втратила %d (усі: %s)" % [want, lost[want], lost])
	# ворог ділить формації
	seed(5 + dice - 7)
	var ai := Battle.new()
	ai.ai_sides = [true, true]
	ai.setup("breitenfeld")
	var sent := 0
	var back := 0
	var was := 0
	while not ai.done:
		ai.tick()
		var now: int = ai.forms.filter(func(q): return q.type == "part").size()
		sent += maxi(0, now - was)
		back += maxi(0, was - now)
		was = now
	ok(sent > 0, "ворог відокремлює загони (%d) і вертає їх (%d)" % [sent, back])
	# караколь: рейтари розстрілюють піки з місця, ряди міняються
	var cr = duel({"type": "tercio", "x": 0, "y": 40}, {"type": "reiters", "x": 0, "y": 40, "mode": "caracole"}, 1.0, func(q):
		q.forms[0].fire = false
		q.order_attack(q.forms[2], q.forms[0], false))
	var rt0 = cr.forms[2].blocks[0]
	var vol := 0
	var last := -99.0
	while cr.t < 32.0:
		cr.tick()
		if rt0.last_fire != last:
			last = rt0.last_fire
			vol += 1
	ok(vol >= 5 and not cr.forms[2].engaged and int(cr.forms[0].losses.get("shot", 0)) > 8, "караколь: %d залпів, терція втратила %d, до рукопашної не дійшло" % [vol, int(cr.forms[0].losses.get("shot", 0))])
	ok(cr.forms[2].cohesion() > 0.4, "караколь не розвалює лад рейтарів (%.2f)" % cr.forms[2].cohesion())
	# картеч, збір утікачів
	var cn = duel({"type": "battery", "x": 0, "y": 20}, {"type": "battaglia", "x": 0, "y": 22}, 9.0)
	ok(int(cn.forms[2].losses.get("cannon", 0)) > 15, "картеч зблизька косить (%d за 9 с)" % int(cn.forms[2].losses.get("cannon", 0)))
	var ra = duel({"type": "tercio", "x": 0, "y": 60}, {"type": "gendarmes", "x": 250, "y": 270}, 1.0)
	ra.combat.rout(ra.forms[0])
	for i in 60: ra.tick()
	ok(ra.forms[0].routed, "утікачі спершу біжать")
	for i in 260: ra.tick()
	var fr = ra.forms[0]
	ok(fr.active() and fr.rallied and fr.cohesion() > 0.9 and fr.blocks[0].c.distance_to(fr.c) < 1.0, "кого не женуть — збираються (лад %.2f)" % fr.cohesion())
	ra.combat.rout(fr)
	for i in 300: ra.tick()
	ok(fr.routed, "вдруге вже не збираються")
	# поєдинки
	var du = duel({"type": "colunela", "x": 0, "y": 20, "mode": "swords"}, {"type": "colunela", "x": 0, "y": 20, "mode": "swords"}, 1.0, func(q):
		q.order_attack(q.forms[0], q.forms[2], true)
		q.order_attack(q.forms[2], q.forms[0], true))
	var most := 0
	var fair := true
	for i in 300:
		du.tick()
		var who := {}
		for f in [du.forms[0], du.forms[2]]:
			for bl in f.blocks:
				for m in bl.n:
					if bl.duel[m] >= 0:
						who[bl.uid[m]] = bl.duel[m]
		var seen := {}
		for u in who:
			fair = fair and not seen.has(who[u])
			seen[who[u]] = true
		most = maxi(most, who.size() / 2)
	ok(most >= 10 and fair, "мечники б'ються парами, і ніхто не в двох парах (%d пар)" % most)
	# лава не йде стіною: хто глибше, хто загруз
	var ch = duel({"type": "brigade", "x": 0, "y": 40}, {"type": "gendarmes", "x": 0, "y": 40}, 1.0, func(q):
		q.forms[0].free = false
		q.order_attack(q.forms[2], q.forms[0], true))
	while not ch.forms[2].engaged and ch.t < 20.0: ch.tick()
	for i in 14: ch.tick()
	var cb = ch.forms[2].blocks[0]
	var lo := INF
	var hi := -INF
	for i in cb.n:
		lo = minf(lo, cb.pos[i].y)
		hi = maxf(hi, cb.pos[i].y)
	ok(cb.n > 10 and hi - lo > 7.5, "кіннота врізається поодинці, а не полосою (розкид %.0f м)" % (hi - lo))
	# ядра: глибокий стрій утрачає більше за тонкий
	var gun := {"type": "battery", "x": 0, "y": 120}
	var deep = duel(gun, {"type": "battaglia", "x": 0, "y": 60, "mode": "ram"}, 60.0)
	var thin = duel(gun, {"type": "brigade", "x": 0, "y": 60, "mode": "salvo"}, 60.0)
	ok(int(deep.forms[2].losses.get("cannon", 0)) > int(thin.forms[2].losses.get("cannon", 0)), "ядра страшніші глибокому строю (%d проти %d)" % [int(deep.forms[2].losses.get("cannon", 0)), int(thin.forms[2].losses.get("cannon", 0))])
	var kn = duel(pike, {"type": "gendarmes", "x": 200, "y": 270}, 1.0)
	var pk = kn.forms[0].blocks[0]
	pk.knock(pk.c, 6.0, Vector2(0, 1), 14.0)
	for i in 8: kn.tick()
	var d1: float = pk.dev
	for i in 120: kn.tick()
	ok(d1 > 0.3 and pk.dev < 0.2, "поштовх розкидає людей, і вони вертаються (%.2f → %.2f)" % [d1, pk.dev])
	# перешикування псує стрій на час
	var s = duel(pike, {"type": "battery", "x": 200, "y": 270}, 1.0)
	s.order_mode(s.forms[0], "hedgehog")
	for i in 20: s.tick()
	var mid: float = s.forms[0].cohesion()
	for i in 300: s.tick()
	ok(mid < 0.9 and s.forms[0].cohesion() > 0.9, "перешикування розладнує стрій, потім він відновлюється (%.2f → %.2f)" % [mid, s.forms[0].cohesion()])
	s.add_smoke(Vector2.ZERO, 1.0)
	ok(s.smoke_between(Vector2(0, 20), Vector2(0, -20)) > 0.2, "дим заступає ціль")


## Перестрілка, набої, стрільба впритул, атака основою.
func _shooters(pike: Dictionary) -> void:
	var foe := {"type": bare(), "x": 0, "y": -10}
	var gap := {}
	for on in [true, false]:
		var s = duel(pike, foe, 0.5, func(q): q.forms[2].rallied = true)
		var g = s.parts.split_part(s.forms[0].blocks[1])
		s.forms[0].c = Vector2(-200, 200)
		for b in s.forms[0].blocks:
			b.c = s.forms[0].c
			b.snap()
		g.c = Vector2(0, 40)
		g.face = Vector2(0, -1)
		g.order = "idle"
		g.skirmish = on
		g.blocks[0].c = g.c
		g.blocks[0].face = g.face
		g.blocks[0].snap()
		s.forms[2].c = Vector2(0, -25)
		s.forms[2].blocks[0].c = s.forms[2].c
		s.forms[2].blocks[0].snap()
		s.forms[2].morale0 = 900.0
		s.forms[2].morale = 900.0
		s.order_attack(s.forms[2], g, true)
		var near := INF
		var late := false
		var shots := 0
		for i in 440:
			s.tick()
			if g.active():
				near = minf(near, s.fire._edge(g.blocks[0], s.forms[2].blocks[0]))
			for e in s.events:
				if e["k"] == "volley" and e["b"].role == "shot":
					shots += 1
					# рахуємо від тих, хто стріляв, а не від краю загону
					for w in e["who"]:
						if w < e["b"].n:
							late = late or s.ai._gap(s.forms[2].blocks[0], e["b"].pos[w]) < float(s.B["MIN_RANGE"]) - 1.5
			s.events.clear()
		gap[on] = [near, g.active(), shots]
		ok(not late and shots > 0, "впритул не стріляють (перестрілка %s, залпів %d)" % [on, shots])
	ok(gap[true][0] > 4.0 and gap[true][1] and gap[false][0] < 3.0, "у перестрілці загін відходить (%.0f м), без неї стоїть до кінця (%.0f м)" % [gap[true][0], gap[false][0]])
	# набої
	var a = duel(pike, {"type": "battaglia", "x": 0, "y": 40}, 0.5)
	for b in a.forms[0].blocks: b.ammo = mini(b.ammo, 1)
	a.forms[2].morale0 = 9000.0
	a.forms[2].morale = 9000.0
	a.order_hold(a.forms[2])
	for i in 1600: a.tick()
	ok(a.forms[0].blocks[1].ammo == 0 and a.forms[0].blocks.all(func(b): return b.ammo >= 0) and a.log.any(func(l): return "без набоїв" in l["text"]), "набої кінчаються, і про це сказано")
	# атака основою: до цілі доходять піки, хоч попереду стрільці
	for m in ["battle", "front"]:
		for ty in ["colunela", "tercio"]:
			var c = duel({"type": ty, "x": 0, "y": 30, "mode": m}, {"type": "brigade", "x": 0, "y": 30}, 0.5, func(q): q.order_attack(q.forms[0], q.forms[2], false))
			var hit := false
			for i in 700:
				c.tick()
				for ct in c.contacts:
					hit = hit or ct[0] == c.forms[0].core()
				if hit: break
			ok(hit, "%s/%s: в атаці піки доходять до цілі" % [ty, m])
	var u = duel(pike, {"type": "brigade", "x": 0, "y": 30}, 0.5)
	var lone = u.parts.split_part(u.forms[2].blocks[4])
	lone.skirmish = false
	lone.c = Vector2(78, -30)         # крило бригади сягає 47 м: повз нього має бути де пройти
	u.order_hold(lone)
	u.order_attack(u.forms[0], lone, false)
	var got := false
	for i in 900:
		u.tick()
		for ct in u.contacts:
			got = got or (ct[0] == u.forms[0].core() and ct[1].f == lone)
		if got: break
	ok(got, "терція б'є піками саме того, на кого вказали")


## Рух як у Total War: хто вже дістає — стріляє з місця, відхід без дуг, бійці не бігають крізь стрій.
func _drill(pike: Dictionary) -> void:
	for d in [40.0, 80.0, 150.0]:
		var s = duel({"type": "brigade", "x": -200, "y": 200}, {"type": "tercio", "x": 0, "y": 0}, 0.5, func(q): q.order_hold(q.forms[2]))
		var g = s.parts.split_part(s.forms[0].blocks[3])
		for b in s.forms[2].blocks: b.ammo = 0
		g.c = Vector2(3, d + s.forms[2].blocks[0].hd + 4.0)
		g.face = Vector2(0, -1)
		g.blocks[0].snap()
		var from: Vector2 = g.c
		s.order_attack(g, s.forms[2], false)
		var first := -1.0
		var n := 0
		for i in 900:
			s.tick()
			for e in s.events:
				if e["k"] == "volley" and e["b"] == g.blocks[0]:
					n += 1
					if first < 0.0: first = s.t
			s.events.clear()
		var walked := from.distance_to(g.c)
		ok(first > 0.0 and first < (7.0 if d < 85.0 else 32.0) and n >= 3 and (walked < 2.0 if d < 85.0 else s.fire._edge(g.blocks[0], s.forms[2].blocks[0]) > 60.0),
			"мушкети за %d м від цілі: перший залп на %.0f с, пройшли %.0f м, залпів %d" % [d, first, walked, n])
	var a = duel({"type": "tercio", "x": 0, "y": 20}, {"type": "tercio", "x": 0, "y": 40}, 0.5, func(q): q.order_hold(q.forms[2]))
	for i in 300: a.tick()
	ok(a.forms[0].blocks.filter(func(b): return a.t - b.last_fire < 18.0).size() == 4, "терція, що стоїть, стріляє всіма чотирма рукавами")
	var m = duel({"type": "gendarmes", "x": 0, "y": 0}, {"type": "gendarmes", "x": 250, "y": 270}, 0.5)
	var b0 = m.forms[0].blocks[0]
	var at := {}
	for i in b0.n: at[b0.uid[i]] = b0.pos[i]
	var far := 0.0
	var walk := {}
	m.order_move(m.forms[0], m.forms[0].c + Vector2(0, 60))
	for i in 400:
		m.tick()
		for k in b0.n:
			walk[b0.uid[k]] = float(walk.get(b0.uid[k], 0.0)) + b0.pos[k].distance_to(b0.prev[k])
	for u in walk: far = maxf(far, walk[u])
	ok(far < 80.0, "відхід на 60 м: ніхто не біжить більше за %.0f м" % far)
	# контрмарш не міняє людей місцями з чужим обличчям
	var c = duel(pike, {"type": "gendarmes", "x": 250, "y": 270}, 0.5)
	var sl = c.forms[0].blocks[1]
	var who := {}
	for i in sl.n: who[sl.uid[i]] = [sl.pos[i], sl.seeds[i]]
	sl.countermarch()
	var same := true
	for i in sl.n: same = same and who[sl.uid[i]] == [sl.pos[i], sl.seeds[i]]
	ok(same, "контрмарш: кожен лишається собою")


## Зчеплений боєм загін не бігає й не перешиковується; відірватись можна, але поволі.
func _bound(pike: Dictionary) -> void:
	var s = duel({"type": "colunela", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": 40, "mode": "ram"}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], false))
	var f = s.forms[0]
	while not f.engaged and s.t < 60.0: s.tick()
	for i in 60: s.tick()
	var w: float = f.wide
	s.order_wide(f, w * 1.4)
	ok(f.wide == w, "у сутичці ширина строю не міняється")
	var pk = f.core()
	var at: Vector2 = pk.c
	s.order_mode(f, "swords")
	for i in 60: s.tick()
	ok(pk.c.distance_to(at) < 1.0 and f.mode == "swords", "у сутичці піки лишаються, переходять вільні частини (%.1f м)" % pk.c.distance_to(at))
	ok(f.face.dot(Vector2(0, -1)) > 0.97 or f.face.dot(Vector2(0, 1)) > 0.97, "зчеплена формація не крутиться")
	s.forms[2].order = "idle"
	at = f.c
	var fc: Vector2 = f.face
	s.order_move(f, f.c - f.face * 60.0, Vector2.ZERO, true)
	for i in 20: s.tick()
	ok(f.breaking and f.c.distance_to(at) < 2.6 and f.face.dot(fc) > 0.99, "відриваються поволі й обличчям до ворога (%.1f м за секунду)" % f.c.distance_to(at))
	for i in 700: s.tick()
	ok(not f.engaged and f.c.distance_to(at) > 25.0, "відірвались і пішли")


## Парні удари, хвиля від удару кінноти, рельєф, задум ШІ.
func _scenes() -> void:
	var s = duel({"type": "colunela", "x": 0, "y": 0}, {"type": "colunela", "x": 0, "y": 40}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], true); q.order_attack(q.forms[0], q.forms[2], true))
	var knee := 0
	var fin := 0
	var ways := {}
	for i in 1300:
		s.tick()
		for f in s.forms:
			for b in f.blocks:
				for k in b.n:
					if b.pk[k] == 11: knee += 1
		for e in s.events:
			if e["k"] == "dead":
				ways[e["who"][3]] = int(ways.get(e["who"][3], 0)) + 1
				if e["who"][3] == 4: fin += 1
		s.events.clear()
	ok(knee > 0 and fin > 0 and ways.size() >= 4, "поранених добивають на коліні (%d), смерті різні %s" % [fin, ways])
	var c = duel({"type": "arquebus", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 80}, 0.5, func(q): q.forms[0].skirmish = false; q.forms[0].fire = false; q.forms[0].blocks[0].coh0 = 1.0; q.forms[0].blocks[0].coh = 1.0; q.order_attack(q.forms[2], q.forms[0], true))
	var most := [0, 0, 0]
	for i in 260:
		c.tick()
		var now := [0, 0, 0]
		var b = c.forms[0].blocks[0]
		for k in b.n:
			if b.pk[k] == 7: now[0] += 1
			elif b.pk[k] == 6: now[1] += 1
			elif b.pk[k] == 12: now[2] += 1
		for j in 3: most[j] = maxi(most[j], now[j])
	ok(most[0] > 4 and most[1] > 2 and most[2] > 2, "удар кінноти котиться крізь ряди: лежать %d, задкують %d, підпирають %d" % most)
	# хати обтікають, яр і гора є
	var v = Battle.new()
	v.ai_sides = [false, false]
	v.setup("breitenfeld")
	ok(v.height(Vector2(0, -162)) > 9.0 and v.height(Vector2(-190, -40)) < -2.0, "гряда %.0f м, яр %.1f м" % [v.height(Vector2(0, -162)), v.height(Vector2(-190, -40))])
	var g = v.forms[0]
	g.c = Vector2(15, 60)
	for b in g.blocks: b.snap()
	v.order_move(g, Vector2(15, -50))
	var inside := 0
	for i in 900:
		v.tick()
		for h in v.houses:
			for b in g.blocks:
				for k in b.n:
					var d: Vector2 = (b.pos[k] - h["p"]).rotated(-h["a"])
					if absf(d.x) < h["l"] / 2.0 - 0.8 and absf(d.y) < h["w"] / 2.0 - 0.8: inside += 1
	ok(inside < 60 and g.c.y < -30.0, "крізь село йдуть вулицями, а не крізь стіни (%d)" % inside)
	ok(v.house_between(v.houses[1]["p"] + Vector2(0, 12), v.houses[1]["p"] - Vector2(0, 12)), "хата затуляє постріл")
	# задум: резерв, крило, фланг
	var seen := {}
	for q in ["marignano", "breitenfeld", "cerignola", "rocroi"]:
		var w = Battle.new()
		seed(3 + dice - 7)
		w.ai_sides = [true, true]
		w.setup(q)
		while not w.done and w.t < 260.0 and not (seen.has("reserve") and seen.has("wing") and (seen.has("flank") or seen.has("relief"))):
			w.tick()
			w.events.clear()
			for f in w.forms: seen[f.duty] = true
	ok(seen.has("reserve") and seen.has("wing") and (seen.has("flank") or seen.has("relief")), "ШІ має задум: %s" % [seen.keys()])


## Злиття загонів, ніч, повтор.
func _newer() -> void:
	var a := {"type": "colunela", "x": 0, "y": 0, "xp": 1}
	var s = duel(a, {"type": "battaglia", "x": 200, "y": 250}, 0.5)
	var f = s.forms[0]
	var g = s.forms[1].get_script().new()
	g.setup(77, 0, {"type": "colunela", "x": 45, "y": 0, "xp": 3}, Battle.FORMS["colunela"])
	s.forms.append(g)
	s.by_id[77] = g
	s.crowd.number_men()
	ok(not s.merge.can_merge(f, g), "цілі загони не зливаються")
	for q in [f, g]:
		for b in q.blocks:
			while b.n > b.n0 * 0.45: b.kill_at(randi() % int(b.n))
	var vets := {}
	for b in g.blocks:
		for i in b.n: vets[b.uid[i]] = true
	var total: int = f.men() + g.men()
	ok(s.merge.order_merge([f, g]) == 1, "два поріділі загони можна злити")
	var i0 := 0
	while f.merge_to != null or g.merge_to != null:
		s.tick()
		i0 += 1
		if i0 > 800: break
	var left = f if not f.merged else g
	ok(f.merged != g.merged and left.men() == total, "злились без утрат: %d із %d" % [left.men(), total])
	var front := 0
	var pk = left.core()
	for i in pk.cols: front += 1 if vets.has(pk.uid[i]) else 0
	ok(front > pk.cols * 0.9, "ветерани в першому ряду: %d із %d" % [front, pk.cols])
	for i in 300: s.tick()
	ok(left.cohesion() > 0.9 and not s.done, "злитий загін стає до ладу (%.2f)" % left.cohesion())
	# ніч
	var n = Battle.new()
	Battle.weather_pick = "night"
	n.setup("push")
	Battle.weather_pick = ""
	var day = Battle.new()
	day.setup("push")
	ok(n.night > 0.9 and n.land.sight(n.forms[0]) < day.land.sight(day.forms[0]) * 0.6, "уночі видно ближче: %.0f м проти %.0f м" % [n.land.sight(n.forms[0]), day.land.sight(day.forms[0])])
	# повтор
	if day.nat != null:
		var rec = load("res://scripts/view/replay.gd").new(day)
		day.ai_sides = [true, true]
		var keep: Array = []
		var men := 0
		for i in 1000:
			day.tick()
			rec.add()
			day.events.clear()
			if i == 599:
				keep = rec.blocks.map(func(b): return _seen(b))
				men = day.forms[0].men()
		var end: Array = rec.blocks.map(func(b): return _seen(b))
		rec.show_tick(600)
		var far := 0.0
		for q in rec.blocks.size():
			var now := _seen(rec.blocks[q])
			for i in keep[q].size(): far = maxf(far, keep[q][i].distance_to(now[i]))
		ok(far < 0.03 and day.forms[0].men() == men, "повтор показує той самий бій (похибка %.3f м)" % far)
		rec.show_tick(1000)
		far = 0.0
		for q in rec.blocks.size():
			var now := _seen(rec.blocks[q])
			for i in end[q].size(): far = maxf(far, end[q][i].distance_to(now[i]))
		ok(far < 0.03, "перемотка вперед і назад сходиться (%.3f)" % far)


## Де бійців бачить гравець.
func _seen(b) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in b.n: out.append(Vector2(b.buf[i * 16 + 3], b.buf[i * 16 + 11]))
	return out


## Поле бою: видимість, засідка, полководець, укриття, мета, повільний відступ, погода, полонені.
func _field() -> void:
	# ліс ховає, постріл видає
	Battle.BATTLES["_f"] = {"name": "", "sides": ["А", "Б"], "hints": ["", ""], "forests": [{"x": 0, "y": 40, "r": 34}],
		"army0": [{"type": "arquebus", "x": 0, "y": 40, "stance": "hold"}], "army1": [{"type": "battaglia", "x": 0, "y": 150}]}
	seed(3 + dice - 7)
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_f")
	for i in 20: s.tick()
	ok(not s.known(s.forms[0]) and s.known(s.forms[1]), "у гаю не видно, у полі видно")
	s.order_move(s.forms[1], Vector2(0, -40))
	var m0: float = s.forms[1].morale
	while s.t < 60.0 and s.forms[1].ambush_t < 0.0: s.tick()
	ok(s.forms[1].ambush_t > 0.0 and s.forms[1].morale < m0 - 8.0, "залп із гаю — засідка (дух %d → %d)" % [m0, s.forms[1].morale])
	for i in 10: s.tick()
	ok(s.known(s.forms[0]), "постріл видав стрільців")
	# туман
	s.fog = 1.0
	s.rain = 0.0
	var far: float = s.land.sight(s.forms[1])
	s.fog = 0.0
	ok(far < 100.0 and s.land.sight(s.forms[1]) > 300.0, "у тумані видно на %.0f м" % far)
	# полководець
	Battle.BATTLES["_f"] = {"name": "", "sides": ["А", "Б"], "hints": ["", ""],
		"army0": [{"type": "tercio", "x": 0, "y": 60}, {"type": "tercio", "x": 200, "y": 60}, {"type": "general", "name": "Г", "x": 0, "y": 110}], "army1": [{"type": "battaglia", "x": 0, "y": 270}]}
	s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_f")
	s.forms[0].morale = 50.0
	s.forms[1].morale = 50.0
	for i in 200: s.tick()
	ok(s.forms[0].led and not s.forms[1].led and s.forms[0].morale > s.forms[1].morale + 3.0, "поруч із полководцем дух росте швидше (%d проти %d)" % [s.forms[0].morale, s.forms[1].morale])
	s.combat.rout(s.forms[0])
	for i in 300: s.tick()
	ok(s.forms[0].active(), "полководець зібрав утікачів")
	var g = s.forms[2]
	var before: float = s.forms[1].morale
	while g.men() > 0 and not g.gen_lost: s.combat._kill(g.blocks[0], 0, "pike", 1.0, null)
	ok(g.gen_lost and s.forms[1].morale < before - 10.0, "загинув полководець — дух упав (охорони лишилось %d)" % g.men())
	# кілки проти кінноти, тури проти куль
	var res := {}
	for w in ["", "stakes"]:
		s = duel({"type": "arquebus", "x": 0, "y": 40}, {"type": "gendarmes", "x": 0, "y": 60}, 0.1, func(q):
			q.forms[0].work = w
			q.forms[0].skirmish = false
			q.land.place_works()
			q.order_attack(q.forms[2], q.forms[0], true))
		while s.t < 17.0: s.tick()
		res[w] = [s.forms[0].men(), int(s.forms[2].losses.get("stakes", 0))]
	ok(res["stakes"][1] > 5 and res["stakes"][0] > res[""][0], "кілки спиняють кінноту (%d на кілках, стрільців лишилось %d проти %d)" % [res["stakes"][1], res["stakes"][0], res[""][0]])
	res = {}
	for w in ["", "gabions"]:
		s = duel({"type": "arquebus", "x": 0, "y": 30}, {"type": "arquebus", "x": 0, "y": 25}, 0.1, func(q):
			q.forms[2].work = w
			q.land.place_works())
		while s.t < 60.0: s.tick()
		res[w] = int(s.forms[2].losses.get("shot", 0))
	ok(res["gabions"] < res[""] * 0.7, "тури спиняють кулі (%d проти %d)" % [res["gabions"], res[""]])
	# мета
	Battle.BATTLES["_f"] = {"name": "", "sides": ["А", "Б"], "hints": ["", ""], "goal": {"x": 0, "y": 0, "r": 26, "name": "Міст", "owner": 1, "limit": 400},
		"army0": [{"type": "tercio", "x": 0, "y": 5}], "army1": [{"type": "battaglia", "x": 250, "y": 250}]}
	s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_f")
	while s.t < 200.0 and not s.done: s.tick()
	ok(s.done and s.winner == 0 and s.why_end == "goal", "утримали ціль — перемога (%.0f с)" % s.t)
	# повільний відступ
	s = duel({"type": "colunela", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": 40, "mode": "ram"}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], false))
	var f = s.forms[0]
	while not f.engaged and s.t < 60.0: s.tick()
	var at: Vector2 = f.c
	var fc: Vector2 = f.face
	s.order_give(f)
	for i in 200: s.tick()
	ok(f.active() and f.c.distance_to(at) > 3.0 and f.c.distance_to(at) < 14.0 and f.face.dot(fc) > 0.99, "поволі відступають лицем до ворога (%.1f м за 10 с, %s)" % [f.c.distance_to(at), f.state_label()])
	# дощ: три бої разом, бо один надто залежить від удачі
	res = {}
	for r in [0.0, 1.0]:
		res[r] = 0
		var d0 := dice
		for k in 3:
			dice = d0 + k * 31
			s = duel({"type": "arquebus", "x": 0, "y": 30}, {"type": "battaglia", "x": 0, "y": 25}, 0.1, func(q):
				q.weather = [[0, r, 0]]
				q.order_hold(q.forms[2]))
			while s.t < 50.0: s.tick()
			res[r] += int(s.forms[2].losses.get("shot", 0))
		dice = d0
	ok(res[1.0] < res[0.0] * 0.88, "у дощ аркебузи слабшають (%d проти %d)" % [res[1.0], res[0.0]])
	# полонені
	s = duel({"type": "gendarmes", "x": 0, "y": 40}, {"type": "colunela", "x": 0, "y": 20}, 0.2)
	s.combat.rout(s.forms[2])
	s.forms[2].rallied = true
	s.order_move(s.forms[0], Vector2(0, -230), Vector2.ZERO, true)
	for i in 300: s.tick()
	ok(int(s.forms[2].losses.get("taken", 0)) > 5 and s.ransom[0] > 0, "утікачів беруть у полон (%d, викуп %d)" % [int(s.forms[2].losses.get("taken", 0)), s.ransom[0]])
	Battle.BATTLES.erase("_f")


## Гармати стоять, куди б не наказали стріляти; їдуть лише за наказом іти.
func _artillery() -> void:
	var s = duel({"type": "battery", "x": 0, "y": 120}, {"type": "battaglia", "x": 90, "y": 60}, 1.0)
	var f = s.forms[0]
	var b = f.blocks[0]
	var at: Vector2 = f.c
	var fc: Vector2 = f.face
	s.order_attack(f, s.forms[2], true)
	for i in 600: s.tick()
	var to: Vector2 = s.forms[2].c - s.battery.gun_pos(b, 0)
	ok(f.c.distance_to(at) < 0.1 and f.face.dot(fc) > 0.999, "гармати стріляють з місця (%.1f м)" % f.c.distance_to(at))
	ok(absf(wrapf(float(b.guns[0]["yaw"]) - to.angle(), -PI, PI)) < 0.1 and b.ammo < 26, "кожна наводиться сама (лишилось набоїв %d)" % b.ammo)
	ok(int(s.forms[2].losses.get("cannon", 0)) > 5, "влучають у вказану ціль (%d)" % int(s.forms[2].losses.get("cannon", 0)))
	# задалеко
	s = duel({"type": "battery", "x": -270, "y": 270}, {"type": "battaglia", "x": 270, "y": 270}, 1.0)
	f = s.forms[0]
	at = f.c
	s.order_attack(f, s.forms[2], false)
	for i in 200: s.tick()
	ok(f.c.distance_to(at) < 0.1 and s.log.any(func(l): return "задалеко" in l["text"] or "не видно" in l["text"]), "ціль задалеко — кажуть, а не їдуть")
	# наказ іти
	s.order_move(f, at + Vector2(0, -40))
	for i in 100: s.tick()
	ok(f.c.distance_to(at) < 0.1, "спершу чіпляють (%s)" % f.state_label())
	for i in 1200: s.tick()
	ok(f.c.distance_to(at) > 36.0 and f.pack == 0.0 and f.order == "idle", "доїхали й розгорнулись (%.0f м, %s)" % [f.c.distance_to(at), f.state_label()])


## Наказ атакувати: піки йдуть до ворога, стрільці стають на рубежі й стріляють.
func _posts() -> void:
	for ty in ["tercio", "colunela", "landsknecht", "brigade"]:
		var s = duel({"type": ty, "x": 0, "y": 90}, {"type": "battaglia", "x": 0, "y": 30}, 0.5, func(q):
			q.order_hold(q.forms[2])
			q.order_attack(q.forms[0], q.forms[2], false))
		var f = s.forms[0]
		var n := 0
		var early := 0
		while s.t < 60.0 and not f.engaged:
			s.events.clear()
			s.tick()
			early += s.events.filter(func(e): return e["k"] == "volley" and e["b"].f == f).size()
		# хто відстав далі 50 м, ще кілька секунд підтягується й стає на новому рубежі
		for i in 240:
			s.tick()
			if i >= 60 and f.blocks.filter(func(b): return b.is_shooter() and b.react == "post").size() >= 2:
				break
		var gap := INF
		for b in f.blocks:
			if b.is_shooter() and b.n > 0:
				n += 1 if b.react == "post" else 0
				gap = minf(gap, b.c.distance_to(f.core().c))
		ok(f.engaged and early >= 3 and n >= 2, "%s: піки дійшли, стрільці лишились на рубежі (%d частин, %d залпів до сутички, %.0f м позаду)" % [ty, n, early, gap])
		s.order_move(f, f.c + Vector2(0, 30))
		for i in 12: s.tick()
		ok(not f.blocks.any(func(b): return b.react == "post"), "%s: новий наказ знімає з рубежу" % ty)


## Живі люди: хвиля наказу, натиск і передих, одинаки-втікачі, збиті з ніг, уперта піка.
func _alive() -> void:
	# наказ доходить до задніх рядів пізніше
	var s = duel({"type": "battaglia", "x": 0, "y": 80, "mode": "ram"}, {"type": "gendarmes", "x": 0, "y": 230}, 0.5)
	var b = s.forms[0].core()
	s.order_move(s.forms[0], s.forms[0].c + s.forms[0].face * 60.0)
	for i in 14: s.tick()
	var front := 0.0
	var rear := 0.0
	for i in b.cols:
		front += b.vel[i].length()
		rear += b.vel[b.n - 1 - i].length()
	ok(front > rear * 1.4 and front > 0.5, "наказ іде хвилею: перші вже йдуть, задні ще рушають (%.1f проти %.1f)" % [front / b.cols, rear / b.cols])
	# лінії сходяться й розходяться
	s = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": 40, "mode": "ram"}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], false))
	var a = s.forms[0].core()
	var hi := -1.0
	var lo := 9.0
	var surges := 0
	var downs := 0
	while s.t < 55.0 and s.forms[0].active() and s.forms[2].active():
		s.events.clear()
		s.tick()
		surges += s.events.filter(func(e): return e["k"] == "surge").size()
		if s.forms[0].engaged:
			hi = maxf(hi, a.press)
			lo = minf(lo, a.press)
	ok(hi > 0.65 and lo < 0.0 and surges > 0, "натиск змінюється передихом (%.1f…%.1f, натисків %d)" % [lo, hi, surges])
	# налякані тікають поодинці, а дух вернувся — лишаються
	s = duel({"type": "tercio", "x": 0, "y": 60}, {"type": "gendarmes", "x": 200, "y": 260}, 0.5)
	var f = s.forms[0]
	for i in 160:
		f.morale = f.morale0 * 0.32
		s.tick()
	ok(f.active() and f.fled > 2, "одинаки тікають раніше за загін (%d)" % f.fled)
	# кінь збиває з ніг, люди підводяться
	s = duel({"type": "colunela", "x": 0, "y": 40, "mode": "front"}, {"type": "gendarmes", "x": 0, "y": 40}, 0.5, func(q):
		q.forms[0].skirmish = false
		q.order_attack(q.forms[2], q.forms[0], true))
	while s.t < 20.0:
		s.tick()
		for x in s.forms[0].blocks:
			downs = maxi(downs, Array(x.pk.slice(0, x.n)).count(7))
	ok(downs > 2, "кіннота збиває людей з ніг (%d лежало водночас)" % downs)
	# проти кінноти їжак впирає піки в землю, проти піхоти — ні
	s = duel({"type": "tercio", "x": 0, "y": 40, "mode": "hedgehog"}, {"type": "gendarmes", "x": 0, "y": 40}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], true))
	var br := 0.0
	while s.t < 14.0:
		s.tick()
		br = maxf(br, s.forms[0].core().brace)
	ok(br > 0.8 and a.brace < 0.1, "проти кінноти піки вперті в землю, проти піхоти — ні (%.1f, %.1f)" % [br, a.brace])


## Наказ аркебузирам терції: стріляють по вказаному, а за мечі беруться лише без набоїв.
func _gunners() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	for how in ["права", "подвійна", "F", "без набоїв"]:
		m.start("rocroi", 0)
		var v = m.view
		v.begin()
		v.set_process(false)
		v.sim.ai_sides = [false, false]
		var foe = v.sim.forms.filter(func(q): return q.side == 1 and q.core_role() == "pike")[0]
		var f = v.sim.forms.filter(func(q): return q.side == 0 and q.core_role() == "pike" and q.has_shot())[0]
		for q in v.sim.forms: if q != foe and q != f: q.c = Vector2(280, 280 if q.side == 0 else -280)
		for q in v.sim.forms: for b in q.blocks: b.snap()
		f.c = foe.c + foe.face * 75.0
		f.face = -foe.face
		for b in f.blocks: b.snap()
		f.auto = false; foe.auto = false; foe.fire = false
		v.sim.order_hold(foe)
		var g = f.blocks.filter(func(b): return b.role in ["shot", "musket"])[0]
		if how == "без набоїв": g.ammo = 0
		v.hand.selected = []
		v.hand.parts = [g]
		if how == "F" or how == "без набоїв": v.hand.order_charge()
		else: v.hand.order_at(foe.core().c, how == "подвійна")
		var melee := false
		var shots: int = g.ammo
		for i in 500:
			v.sim.tick()
			v.sim.events.clear()
			melee = melee or g.react == "melee" or g.f.close_in and g.f.core_role() == ""
		if how == "без набоїв": ok(melee, "аркебузири без набоїв за наказом ідуть у рукопашну")
		else: ok(not melee and g.ammo < shots and not g.contact, "аркебузири, наказ «%s»: стріляють (набоїв %d → %d), у рукопашну не йдуть" % [how, shots, g.ammo])
	m.queue_free()


## Кіннота загрузла в колунелі збоку — мечники з резерву йдуть її стягувати, а не дивляться.
func _swords() -> void:
	var went := 0
	var struck := 0
	for d in 4:
		dice += 1
		var s = duel({"type": "colunela", "x": 0, "y": 0}, {"type": "gendarmes", "x": -90, "y": 0}, 0.0)
		var f = s.forms[0]
		var h = s.forms[2]
		h.face = Vector2(-signf(h.c.x), 0)
		h.blocks[0].snap()
		s.order_attack(h, f, true)
		var b = f.blocks.filter(func(q): return q.role == "sword")[0]
		var t0 := -1.0
		var ran := false
		var hit := false
		while s.t < 34.0:
			s.tick()
			s.events.clear()
			if t0 < 0.0 and s.react._bogged(f): t0 = s.t
			ran = ran or t0 >= 0.0 and s.t - t0 < 3.5 and (b.react == "melee" or b.contact)
			hit = hit or b.near and b.hot.count(1) > 8
		went += int(ran)
		struck += int(hit)
	dice -= 4
	ok(went >= 3 and struck >= 2, "мечники колунели кидаються на загрузлу кінноту (%d із 4), дістались до неї %d" % [went, struck])


## Зімкнений стрій: сам устигає проти далекої кінноти, наказ і заборона слухаються, рукави підходять слідом.
## Стрій, який видно: шеренги окремо, на марші рукави не лізуть у піки, після втрат діра стоїть мить і змикається.
func _ranks() -> void:
	seed(dice)
	var c = duel({"type": "tercio", "x": 0, "y": 100}, {"type": "battaglia", "x": 200, "y": -250}, 0.0)
	var f = c.forms[0]
	f.auto = false
	var b = f.blocks[0]
	ok(b.spy > b.sp * 1.2, "від ряду до ряду далі, ніж від сусіда до сусіда: %.2f проти %.2f м" % [b.spy, b.sp])
	c.order_move(f, f.c + Vector2(20, -70), Vector2(0.4, -1).normalized())
	var mixed := 0
	var worst := 0.0
	for i in 500:
		c.tick()
		c.events.clear()
		if i < 160 or i % 20 != 0:
			continue
		var off := 0.0
		for k in int(b.n):
			off += b.pos[k].distance_to(b.c - b.face.orthogonal() * b.slots[k].x + b.face * b.slots[k].y)
		worst = maxf(worst, off / b.n)
		for q in f.blocks:
			if q == b:
				continue
			for m in q.pos.slice(0, q.n):
				var d: Vector2 = m - b.c
				mixed += 1 if absf(d.dot(b.face)) < b.hd - 1.0 and absf(d.cross(b.face)) < b.hw - 1.0 else 0
	ok(mixed == 0, "на марші рукави не серед пік: %d" % mixed)
	ok(worst < 0.6, "на марші стрій рівний: люди за %.2f м від своїх місць" % worst)
	for i in 120:
		c.tick()
		c.events.clear()
	var spots: Array = []
	for k in [14, 11, 8, 5]:
		spots.append(b.pos[k])
		b.kill_at(k)
	var empty := func() -> int: return spots.filter(func(s): return not Array(b.pos.slice(0, b.n)).any(func(m): return m.distance_to(s) < 0.6)).size()
	for i in 14:
		c.tick()
		c.events.clear()
	var hole: int = empty.call()
	for i in 130:
		c.tick()
		c.events.clear()
	ok(hole >= 3 and empty.call() <= 1, "після втрат діру в шерензі видно (%d із 4), а за кілька секунд її закрито (лишилось %d)" % [hole, empty.call()])
	c.close()


## Поворот, як на муштрі: піки лишаються строєм, рукави йдуть довкола них. Двоє на одного стають поруч. Хто слабший у лоб, стоїть і стріляє.
func _facing() -> void:
	seed(dice)
	var c = duel({"type": "tercio", "x": 0, "y": 100}, {"type": "battaglia", "x": 230, "y": -260}, 0.0)
	var f = c.forms[0]
	f.auto = false
	var b = f.blocks[0]
	for i in 40:
		c.tick()
	c.order_move(f, f.c + Vector2(80, 0))
	var worst := 0.0
	var mixed := 0
	for i in 210:
		c.tick()
		c.events.clear()
		if i % 10 == 0:
			var off := 0.0
			for k in int(b.n):
				off += b.pos[k].distance_to(b.c - b.face.orthogonal() * b.slots[k].x + b.face * b.slots[k].y)
			worst = maxf(worst, off / b.n)
			for q in f.blocks.slice(1):
				for m in q.pos.slice(0, q.n):
					var d: Vector2 = m - b.c
					mixed += 1 if absf(d.dot(b.face)) < b.hd - 1.0 and absf(d.cross(b.face)) < b.hw - 1.0 else 0
	ok(worst < 2.6, "поворот на чверть: піки лишаються квадратом, люди не далі %.1f м від місць" % worst)
	ok(mixed == 0, "рукави обходять піки, а не йдуть крізь них: %d" % mixed)
	ok(absf(b.face.angle_to(f.face)) < 0.15 and f.lag() < 2.0, "за десять секунд стрій зібрано (кут %.2f, рукав за %.1f м)" % [absf(b.face.angle_to(f.face)), f.lag()])
	c.close()
	# довертаючись, люди ступають лицем за ходом, а не ковзають боком: і вільно, і з опущеними піками перед ворогом
	for near in [false, true]:
		var w = duel({"type": "battaglia", "x": 0, "y": 0, "mode": "ram"}, {"type": "battaglia", "x": 0, "y": 0}, 0.0)
		var h = w.forms[0]
		h.auto = false
		w.forms[2].auto = false
		w.forms[2].c = h.c + h.face * (h.blocks[0].off.y + h.blocks[0].hd + w.forms[2].blocks[0].hd + 6.0 if near else 200.0)
		for x in w.forms[2].blocks:
			x.snap()
		w.order_hold(w.forms[2])
		for i in 200:
			w.tick()
		if near:      # обидва вже зімкнулись: тепер підвести впритул
			var e = w.forms[2]
			e.c = h.c + h.face * (h.blocks[0].off.y + h.blocks[0].hd + e.blocks[0].hd + 6.0)
			e.dest = e.c
			for x in e.blocks:
				x.snap()
		if not near:
			w.order_move(h, h.c, h.face.rotated(0.7))
		w.tick()
		ok(h.blocks[0].near == near, "ворог %s" % ("поруч" if near else "далеко"))
		var side := 0
		var moved := 0
		for i in 80:
			if near:      # квадрат зносить убік, а піки вже опущені — так було перед Мариньяно
				h.c += h.right() * 0.08
				h.dest = h.c
				h.blocks[0].lowered = 1.0
			w.tick()
			w.events.clear()
			for x in h.blocks:
				for m in int(x.n):
					if absf(x.slots[m].x) > 3.0:
						continue      # середина шеренг: саме її при повороті зносило боком
					var step: Vector2 = x.pos[m] - x.prev[m]
					if step.length() * 20.0 > 0.5 and not x.contact:
						moved += 1
						side += 1 if absf(Vector2.from_angle(x.buf[m * 16 + 12]).cross(step.normalized())) > 0.7 else 0
		ok(moved > 100 and side < moved * 0.3, "баталія довертається %s: ступають, а не ковзають боком (%d%%)" % ["з опущеними піками" if near else "вільно", 100 * side / maxi(1, moved)])
		w.close()
	# контрмарш порідлого рукава: ніхто не стріляє двічі поспіль
	for left in [60, 40, 28]:
		Battle.BATTLES["_t4"] = Battle.BATTLES["rocroi"].duplicate(true)
		Battle.BATTLES["_t4"]["army1"] = [{"type": "tercio", "x": 0, "y": 30}]
		Battle.BATTLES["_t4"]["army0"] = [{"type": bare(), "x": 0, "y": 30}]
		var r = Battle.new()
		r.ai_sides = [false, false]
		r.setup("_t4")
		var g = r.forms[1]
		var q = g.blocks[1]
		while q.n > left:
			q.kill_at(q.n - 1)
		var last := {}
		var twice := 0
		var shots := 0
		while r.t < 60.0:
			r.tick()
			for e in r.events:
				if e["k"] == "volley" and e["b"] == q:
					var now := {}
					for m in e["who"]:
						now[q.uid[m]] = true
						twice += 1 if last.has(q.uid[m]) else 0
					last = now
					shots += 1
			r.events.clear()
		ok(shots > 2 and twice == 0, "контрмарш, %d у рукаві (%d ряди): залпів %d, двічі поспіль ніхто (%d)" % [left, q.rank_count(), shots, twice])
		r.close()
	Battle.BATTLES.erase("_t4")
	# компетентний захист: комп'ютерна терція не йде на більший квадрат
	var s = duel({"type": "tercio", "x": 0, "y": 60}, {"type": bare(), "x": 0, "y": -40}, 0.0)
	s.ai_sides = [true, true]
	var ran := false
	while s.t < 40.0 and not s.done:
		s.tick()
		s.events.clear()
		ran = ran or s.t > 3.0 and s.forms[0].order == "attack" and s.forms[0].close_in
	ok(not ran and int(s.forms[2].losses.get("shot", 0)) > 15, "терція проти баталії стоїть і стріляє (від куль полягло %d)" % int(s.forms[2].losses.get("shot", 0)))
	s.close()


## Кіннота перед піками: відходячи далеко, розвертає коней і скаче, а не задкує кроком; доїхавши, стає фронтом до ворога.
func _ride_off() -> void:
	var s = duel({"type": "gendarmes", "x": 0, "y": 30}, {"type": "battaglia", "x": 0, "y": 0}, 0.2, func(q):
		q.order_move(q.forms[0], Vector2(0, 110), Vector2(0, -1)))
	var f = s.forms[0]
	var y0: float = f.c.y
	for i in 100: s.tick()
	ok(f.face.y > 0.7, "відходять мордами до дороги, а не задом (%.2f)" % f.face.y)
	ok(f.c.y - y0 > 22.0, "за п'ять секунд від'їхали: %.0f м" % (f.c.y - y0))
	for i in 400: s.tick()
	ok(f.c.distance_to(Vector2(0, 110)) < 6.0 and f.face.y < -0.8, "доїхали й стали до ворога (%.0f м, %.2f)" % [f.c.distance_to(Vector2(0, 110)), f.face.y])


## Мисливець за смиканням: у справжньому бою загони не міняють наказ і напрям туди-сюди, сутичка не їздить полем, рукави не літають.
func _calm() -> void:
	var flips := 0
	var spins := 0
	var fast := 0
	var glide := 0
	for q in [["pavia", 110.0], ["rocroi", 90.0]]:
		seed(dice)
		var s = Battle.new()
		s.ai_sides = [true, true]
		s.setup(q[0])
		var M := {}
		while s.t < float(q[1]) and not s.done:
			s.tick()
			s.events.clear()
			for f in s.forms:
				if not f.active():
					M.erase(f)
					continue
				if not M.has(f):
					M[f] = [f.order, f.face, 0.0, [], [], f.c, f.engaged]
				var m: Array = M[f]
				if f.order != m[0]:
					m[3].append(s.t)
				var da: float = (m[1] as Vector2).angle_to(f.face)
				if absf(da) > 0.004:
					if signf(da) != signf(m[2]) and m[2] != 0.0:
						if absf(m[2]) > 0.035: m[4].append(s.t)      # менше двох градусів оком не видно
						m[2] = da
					else: m[2] += da
				for k in [3, 4]:
					m[k] = m[k].filter(func(x): return s.t - x < (10.0 if k == 3 else 6.0))
					if m[k].size() > 6:
						flips += 1 if k == 3 else 0
						spins += 1 if k == 4 else 0
						m[k] = []
				if f.engaged and m[6] and not f.is_cav() and not f.is_guns() and f.charge_t <= 0.0 and f.order == "attack" and m[0] == "attack" and f.c.distance_to(m[5]) > 0.075:
					fast += 1
				for b in f.blocks:
					if b.n > 0 and not f.is_cav() and b.drift.length() > maxf(8.0, f.pace * 1.35 + 1.5):
						glide += 1
				m[0] = f.order
				m[1] = f.face
				m[5] = f.c
				m[6] = f.engaged
		s.close()
	ok(flips == 0, "накази не смикаються: %d" % flips)
	ok(spins <= 3, "загони не крутяться туди-сюди: %d" % spins)
	ok(fast < 40, "сутичка не їздить полем: %d тиків" % fast)
	ok(glide < 20, "рукави не літають: %d тиків швидше, ніж біжать люди" % glide)


func _halts() -> void:
	## піки на марші спиняються перед кіннотою, відбиваються й ідуть далі, куди наказано
	var lost := {}
	var went := true
	var stood := true
	for ty in ["tercio", "dutch", "landsknecht"]:
		seed(dice)
		var s = duel({"type": ty, "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 200}, 0.0)
		var f = s.forms.filter(func(q): return q.unit == ty)[0]
		var h = s.forms.filter(func(q): return q.side == 1)[0]
		f.c = Vector2(0, 150); h.c = Vector2(0, -20); h.face = Vector2(0, 1)
		for b in f.blocks + h.blocks: b.snap()
		s.order_move(f, Vector2(0, -60), Vector2(0, -1))
		s.order_attack(h, f, true)
		h.run = true
		var seen := false
		while s.t < 45.0 and not s.done:
			s.tick(); s.events.clear()
			seen = seen or f.halted.size() == 3 and f.order == "hold"
		stood = stood and seen
		lost[ty] = snappedf(1.0 - float(f.men()) / f.n0, 0.01)
		# коней не стало — ідуть далі самі
		s.order_move(h, Vector2(250, -250)) if h.active() else null
		h.c = Vector2(250, -250)
		for b in h.blocks: b.snap()
		s.order_halt(h)
		for i in 160:
			s.tick(); s.events.clear()
		went = went and f.halted.is_empty() and f.order == "move" and f.dest.distance_to(Vector2(0, -60)) < 1.0
		s.close()
	ok(stood and lost.values().max() < 0.15, "піки на марші зустріли жандармів стоячи, втрати %s" % str(lost))
	ok(went, "коней нема — ідуть далі туди, куди наказано")
	seed(dice)
	var s2 = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 200}, 0.0)
	var g = s2.forms[0]
	var e = s2.forms.filter(func(q): return q.side == 1)[0]
	g.c = Vector2(0, 150); e.c = Vector2(0, -20); e.face = Vector2(0, 1)
	for b in g.blocks + e.blocks: b.snap()
	s2.order_move(g, Vector2(0, -60), Vector2(0, -1), true)
	s2.order_attack(e, g, true)
	for i in 60: s2.tick()
	ok(g.order == "move" and g.halted.is_empty(), "наказано бігом — ідуть попри коней")
	g.run = false
	for i in 60:
		if g.halted.is_empty(): s2.tick()
	var was: bool = not g.halted.is_empty()
	s2.order_hold(g)
	ok(was and g.halted.is_empty(), "«тримати місце» знімає відкладений марш")
	s2.close()


func _serry() -> void:
	seed(dice)
	var c = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 200}, 0.0)
	var f = c.forms[0]
	var b = f.blocks[0]
	f.auto = false
	c.order_hold(f)
	for i in 40:
		c.tick()
		c.events.clear()
	var wide: float = b.hw
	var long: float = b.hd
	ok(b.serr == 0.0, "без ворога поруч піки в похідному строю")
	c.cmd("order_serry", [f, 1])
	for i in 60:
		c.tick()
		c.events.clear()
	ok(b.serr > 0.2 and b.serr < 0.8, "за 3 с змикаються лише наполовину: %.2f" % b.serr)
	for i in 160:
		c.tick()
		c.events.clear()
	ok(b.serr == 1.0 and b.hw < wide * 0.92 and b.hd < long * 0.75, "зімкнулись: фронт %.1f → %.1f м, глибина %.1f → %.1f м" % [wide * 2.0, b.hw * 2.0, long * 2.0, b.hd * 2.0])
	var side = f.blocks[1]
	ok(absf(side.off.x + side.tuck) - side.hw - b.hw < 3.0, "рукав підійшов до пік: щілина %.1f м" % (absf(side.off.x + side.tuck) - side.hw - b.hw))
	ok(c.serry.pace(f) < 0.9 and c.serry.press(b) > float(c.B["OPEN_PUSH"]) and c.serry.ball(b) > 1.0, "зімкнені: крок %.2f, тиск %.2f, ядра %.2f" % [c.serry.pace(f), c.serry.press(b), c.serry.ball(b)])
	c.cmd("order_serry", [f, -1])
	for i in 260:
		c.tick()
		c.events.clear()
	ok(b.serr == 0.0, "заборонено — розімкнулись")
	c.close()
	var lost := [0, 0]
	for k in 2:
		for d in 2:
			seed(dice + d)
			var s = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 200}, 0.0)
			var g = s.forms[0]
			var h = s.forms[2]
			g.auto = false
			g.serry = -k
			s.order_hold(g)
			h.face = (g.c - h.c).normalized()
			s.order_attack(h, g, true)
			while s.t < 35.0 and not s.done:
				s.tick()
				s.events.clear()
			lost[k] += g.n0 - g.men()
			s.close()
	ok(lost[1] > lost[0] * 1.5, "кіннота в чоло: зімкнулись самі — %d, заборонено — %d" % lost)


## Удар кінноти в тил ламає квадрат раніше, ніж той втратить половину; спереду він стоїть.
func _behind() -> void:
	for from in [-120, 120]:
		seed(dice)
		var c = duel({"type": "battaglia", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": from}, 0.0)
		var f = c.forms[0]
		var h = c.forms[2]
		f.auto = false
		h.face = (f.c - h.c).normalized()
		for b in h.blocks:
			b.snap()
		c.order_attack(h, f, true)
		var at := -1.0
		while c.t < 30.0:
			c.tick()
			c.events.clear()
			if f.routed and at < 0.0:
				at = 1.0 - float(f.men()) / f.n0
		if from < 0:
			ok(at > 0.15 and at < 0.45, "удар у тил: тікають на %d%% втрат" % roundi(at * 100.0))
		else:
			ok(at < 0.0, "удар у піки спереду: стоять")
		c.close()


## Рельєф і вогонь: з пагорба б'ють понад своїми, рядів більше, дальність — від різниці висот.
func _overhead() -> void:
	var hits := []
	var said := false
	for hills in [[], [{"x": 0, "y": 62, "r": 60, "h": 14}]]:
		seed(dice)
		Battle.BATTLES["_h"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": hills, "army0": [{"type": "arquebus", "x": 0, "y": 30}, {"type": "battaglia", "x": 0, "y": 0}], "army1": [{"type": "battaglia", "x": 0, "y": 45}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_h")
		for f in s.forms:
			f.auto = false; f.alert = false; f.skirmish = false
			s.order_hold(f)
		var b = s.forms[0].blocks[0]
		b.ammo = 40
		var n0: int = s.forms[2].n0
		var own: int = s.forms[1].n0
		for i in 700:
			s.tick()
			s.events.clear()
		hits.append(n0 - s.forms[2].men())
		if not hills.is_empty():
			said = b.over_said
			ok(own - s.forms[1].men() < hits[1] * 0.5, "понад своїми: своїх зачепили %d, ворога %d" % [own - s.forms[1].men(), hits[1]])
			ok(s.fire.tiers(b, s.forms[2].blocks[0]) > 0, "на схилі стріляє більше рядів: +%d" % s.fire.tiers(b, s.forms[2].blocks[0]))
			ok(s.fire._range(b) > s.fire._range_flat(b) * 1.08, "згори б'ють далі: %.0f м проти %.0f" % [s.fire._range(b), s.fire._range_flat(b)])
			b.face = -b.face
			ok(s.fire._range(b) < s.fire._range_flat(b) * 1.03, "а вгору чи рівно — ні: %.0f м" % s.fire._range(b))
		else:
			ok(s.fire.tiers(b, s.forms[2].blocks[0]) == 0, "на рівному рядів стільки ж")
	ok(hits[1] > hits[0] * 2 and said, "за своїми піками: на рівному влучили %d, з пагорба %d" % hits)


## Перебудова: перша шеренга стоїть, решта йде рядами; коштує часу; поки йдуть, не стріляють; застали — кепсько.
func _evolve() -> void:
	for q in [["arquebus", 0.5], ["arquebus", 1.8], ["tercio", 1.5], ["tercio", 0.66]]:
		var s = duel({"type": q[0], "x": 0, "y": 40}, {"type": "battery", "x": 250, "y": 280}, 1.0)
		var f = s.forms[0]
		f.auto = false; f.alert = false
		var b = f.blocks[0]
		var top := func() -> float:
			var y := -INF
			for i in b.n: y = maxf(y, b.pos[i].dot(f.face))
			return y
		var y0: float = top.call()
		s.cmd("order_wide", [f, q[1]])
		var going: int = b.ev_left
		var t0: float = s.t
		var up := 0.0
		var close := 0
		while b.ev_left > 0 and s.t - t0 < 30.0:
			s.tick()
			s.events.clear()
			up = maxf(up, top.call() - y0)
			if s.ticks % 10 == 0:
				for i in b.n:
					if b.vel[i].length() < 1.0: continue
					for j in range(i + 1, b.n):
						if b.pos[i].distance_squared_to(b.pos[j]) < 0.09: close += 1
		var took: float = s.t - t0
		for i in 60: s.tick()
		ok(going > b.n * 0.2 and going < b.n * 0.75 and took > 2.5 and took < 16.0, "%s ×%.2f: рушило %d із %d, стали за %.1f с" % [q[0], q[1], going, b.n, took])
		ok(up < 1.6 and absf(top.call() - y0) < 1.2 and b.dev < 0.35, "%s ×%.2f: перша шеренга на місці (%.1f м), стрій рівний (%.2f)" % [q[0], q[1], top.call() - y0, b.dev])
		ok(close < b.n * 0.8, "%s ×%.2f: крізь своїх не йдуть (%d)" % [q[0], q[1], close])
	# каре: кожному одне місце, і ніхто не загубився
	var h = duel({"type": "battaglia", "x": 0, "y": 40, "mode": "ram"}, {"type": "battery", "x": 250, "y": 280}, 1.0)
	h.forms[0].auto = false
	var ids := {}
	h.cmd("order_mode", [h.forms[0], "hedgehog"])
	ok(h.forms[0].state_label().begins_with("стають"), "картка каже: %s" % h.forms[0].state_label())
	while h.t < 16.0: h.tick()
	for i in h.forms[0].blocks[0].n: ids[h.forms[0].blocks[0].uid[i]] = true
	ok(ids.size() == h.forms[0].blocks[0].n and h.forms[0].cohesion() > 0.95 and h.forms[0].evolving() < 0.0, "каре стало: лад %.2f" % h.forms[0].cohesion())
	# стрільці мовчать, доки шикуються
	var g = duel({"type": "arquebus", "x": 0, "y": 40}, {"type": "battaglia", "x": 0, "y": 20}, 12.0, func(q): q.order_hold(q.forms[2]); q.forms[0].skirmish = false)
	g.forms[0].auto = false
	g.cmd("order_wide", [g.forms[0], 0.5])
	var am: int = g.forms[0].blocks[0].ammo
	var shots := 0
	g.events.clear()
	while g.forms[0].blocks[0].ev_left > 0:
		g.tick()
		for e in g.events: shots += 1 if e["k"] == "volley" and e["b"].f == g.forms[0] else 0
		g.events.clear()
	ok(shots == 0 and g.forms[0].blocks[0].ammo == am, "поки шикуються, залпів нема (%d)" % shots)
	# застали зненацька: та сама атака по готовому каре і по тому, що щойно почало
	var res := []
	for late in [false, true]:
		var lost := 0
		var caught := 0
		for d in 5:
			dice += 1
			var c = duel({"type": "tercio", "x": 0, "y": 0, "mode": "battle" if late else "hedgehog"}, {"type": "gendarmes", "x": 0, "y": 80}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], true))
			c.forms[0].auto = false
			var done: bool = not late
			while c.t < 22.0:
				if not done and c.forms[0].c.distance_to(c.forms[2].c) < 34.0:
					done = true
					c.cmd("order_mode", [c.forms[0], "hedgehog"])
				c.tick()
				c.events.clear()
			if c.log.any(func(l): return "застали" in l["text"]): caught += 1
			lost += c.forms[0].n0 - c.forms[0].men()
		dice -= 5
		res.append(lost)
		if late: ok(caught >= 3, "кіннота застає каре недобудованим (%d разів із 5)" % caught)
	ok(res[1] > res[0] * 1.5 and res[1] < 1300, "запізніле каре коштує людей: %d проти %d" % [res[1], res[0]])


## Самостійність: їжак від кінноти, крила від піхоти, поворот до ворога, поміч сусідам. І нічого, коли вимкнено.
func _autonomy() -> void:
	for on in [true, false]:
		var s = duel({"type": "colunela", "x": 0, "y": 0, "mode": "front"}, {"type": "gendarmes", "x": 0, "y": 150}, 0.5)
		var f = s.forms[0]
		f.auto = on; f.alert = on
		s.order_attack(s.forms[2], f, true)
		s.forms[2].target = f
		var turned := false
		for i in 500:
			s.tick()
			turned = turned or f.md().get("closed", false)
		ok(not turned, "колунела без їжака кінноти їжаком не стає")
		s = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 150}, 0.5)
		f = s.forms[0]
		f.auto = on; f.alert = on
		s.order_attack(s.forms[2], f, true)
		for i in 500:
			s.tick()
			turned = turned or f.mode == "hedgehog"
		ok(turned == on, "самостійність %s: від кінноти %s" % [on, "їжак" if turned else "без змін"])
		s.forms[2].c = Vector2(250, -250)
		s.order_hold(s.forms[2])
		for i in 700: s.tick()
		ok(f.mode == "battle", "кіннота відійшла — шикування вернулось")
		# ворог у зоні, але за спиною
		s = duel({"type": "tercio", "x": 0, "y": 0}, {"type": bare(), "x": 0, "y": 65}, 0.5, func(q): q.order_hold(q.forms[2]))
		f = s.forms[0]
		f.auto = on; f.alert = on
		f.face = Vector2(0, 1)
		for b in f.blocks:
			b.face = f.face
			b.snap()
		var fired := 0
		for i in 500:
			s.tick()
			for e in s.events:
				if e["k"] == "volley": fired += 1
			s.events.clear()
		ok((fired > 0) == on, "самостійність %s: ворог за спиною, залпів %d" % [on, fired])
	var h = duel({"type": "colunela", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": 60, "mode": "ram"}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], false))
	var sw = h.parts.split_part(h.forms[0].blocks.filter(func(b): return b.role == "sword")[0])
	h.order_halt(sw)
	sw.auto = true
	var went := false
	for i in 900:
		h.tick()
		went = went or (sw.order == "attack" and sw.engaged)
	ok(went, "окремі мечники самі помагають пікам")


## Поки піки б'ються, стрільці не простоюють — і не стріляють крізь своїх.
func _support() -> void:
	for p in [["colunela", "battle"], ["colunela", "swords"], ["tercio", "battle"]]:
		var s = duel({"type": p[0], "x": 0, "y": 0, "mode": p[1]}, {"type": "battaglia", "x": 0, "y": 60, "mode": "ram"}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], false))
		var d = s.forms[0]
		s.order_hold(d)
		d.free = false
		for f in [d, s.forms[2]]:
			f.morale0 = 9000.0
			f.morale = 9000.0
		var n := 0
		var bad := 0
		var t0 := -1.0
		for i in 1600:
			s.tick()
			if t0 < 0.0 and d.engaged: t0 = s.t
			for e in s.events:
				if e["k"] == "volley" and e["b"].f == d and t0 > 0.0:
					n += e["who"].size()
					for m in e["who"]:
						if e["b"].seen.all(func(x): return not s.fire.can_hit(e["b"], e["b"].pos[m], x, s.fire._range(e["b"]) + 2.0)): bad += 1
			s.events.clear()
			if t0 > 0.0 and s.t > t0 + 40.0: break
		ok(n >= 50 and bad < n / 10 and int(d.losses.get("own", 0)) <= n / 20 + 1, "%s/%s: у сутичці стрільці стріляють (%d пострілів за 40 с, від своїх куль %d)" % [p[0], p[1], n, int(d.losses.get("own", 0))])


## У сутичці лінія стоїть: ніхто не сповзає назад, доки стрій цілий.
func _ground() -> void:
	for p in [["tercio", "battaglia"], ["colunela", "battaglia"], ["brigade", "tercio"]]:
		for how in ["hold", "idle"]:
			var s = duel({"type": p[0], "x": 0, "y": 0}, {"type": p[1], "x": 0, "y": 60}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], false))
			var d = s.forms[0]
			if how == "hold": s.order_hold(d)
			var at: Vector2 = d.c
			var slid := 0.0
			for i in 900:
				s.tick()
				if not d.active() or not s.forms[2].active(): break
				if how == "hold" or d.blocks.all(func(b): return b.role != "pike" or b.order > 0.5): slid = maxf(slid, d.c.distance_to(at))
				else: break
			ok(slid < 0.8, "%s (%s) під ударом: стоїть на місці (%.1f м)" % [p[0], how, slid])


## Стрільці тримають строй, який дано, а стріляє лише той, хто дістає.
func _stand(pike: Dictionary) -> void:
	var s = duel({"type": "brigade", "x": -200, "y": 200}, {"type": "tercio", "x": 0, "y": 0}, 0.5, func(q): q.order_hold(q.forms[2]))
	var g = s.parts.split_part(s.forms[0].blocks[3])
	for b in s.forms[2].blocks: b.ammo = 0
	s.order_wide(g, 1.5)
	var b = g.blocks[0]
	# лівий край у зоні, правий — ні
	g.c = Vector2(s.forms[2].radius + 82.0, 30.0)
	g.c.x = 60.0
	while s.forms[2].blocks.map(func(x): return s.ai._gap(x, g.c)).min() < s.fire._range(b):
		g.c.x += 0.5
	g.face = Vector2(-1, -0.35).normalized()
	b.snap()
	g.order = "idle"
	var at := {}
	for i in b.n: at[b.uid[i]] = b.pos[i]
	var wide: int = b.cols
	var face: Vector2 = g.face
	var shot := {}
	var bad := 0
	for i in 900:
		s.tick()
		for e in s.events:
			if e["k"] == "volley" and e["b"] == b:
				for m in e["who"]:
					shot[b.uid[m]] = true
					var near := INF
					for x in s.forms[2].blocks: near = minf(near, s.ai._gap(x, b.pos[m]))
					if near > s.fire._range(b) + 1.0: bad += 1
		s.events.clear()
	var far := 0.0
	for i in b.n: far = maxf(far, at[b.uid[i]].distance_to(b.pos[i]))
	ok(shot.size() > 3 and shot.size() < b.n and bad == 0, "стріляють лише ті, хто дістає: %d із %d" % [shot.size(), b.n])
	ok(far < 1.6 and b.cols == wide and g.face.dot(face) > 0.999, "стрільці не рушають із місця й не міняють строю (%.1f м)" % far)
	s.order_attack(g, s.forms[2], false)
	for i in 500: s.tick()
	ok(b.cols == wide, "наказ стріляти не міняє ширини строю")
	s.order_move(g, Vector2(0, 220))
	g.path = [[Vector2(60, 220), Vector2.ZERO, false]]
	for i in 1600: s.tick()
	ok(g.c.distance_to(Vector2(60, 220)) < 3.0, "шлях із двох точок пройдено")


## Рукави самі йдуть у рукопашну; у їжаку й без ініціативи стоять; від кінноти ховаються.
func _initiative(pike: Dictionary) -> void:
	var swiss := {"type": bare(), "x": 0, "y": -20, "mode": "ram"}
	var res := {}
	for how in ["free", "stay", "hedgehog"]:
		var s = duel(pike, swiss, 18.0, func(q):
			q.forms[0].free = how != "stay"
			q.forms[0].rallied = true
			q.forms[2].rallied = true
			if how == "hedgehog":
				q.forms[0].set_mode("hedgehog")
				for x in q.forms[0].blocks: x.snap()
			q.order_attack(q.forms[2], q.forms[0], true))
		res[how] = s.forms[0].blocks.filter(func(b): return b.react == "melee").size()
		if how == "free":
			var hit: int = s.forms[0].blocks.filter(func(b): return b.react == "melee" and b.contact or b.role == "shot" and b.last_fire > 0.0).size()
			ok(hit >= 2, "рукави терції не стоять без діла: рубаються чи стріляють (%d)" % hit)
			ok(s.log.any(func(l): return "алебарди б'ють у бік" in l["text"]), "алебарди баталії самі вийшли з-за пік")
			while s.t < 400.0 and s.forms[0].active() and s.forms[2].active():
				s.tick()
			for i in 300: s.tick()
			var win = s.forms[0] if s.forms[0].active() else s.forms[2]
			ok(win.blocks.all(func(b): return b.react == "" and b.c.distance_to(win.c + win.right() * (b.off.x + b.tuck) + win.face * (b.off.y + b.tuck_y)) < 1.0), "після бою всі вернулись на місця")
	ok(res["stay"] == 0 and res["hedgehog"] == 0, "без ініціативи і в їжаку стрільці стоять")
	var c = duel(pike, {"type": "gendarmes", "x": 0, "y": 40}, 4.0, func(q): q.order_attack(q.forms[2], q.forms[0], true))
	var hid := 0
	for i in 100:
		c.tick()
		hid = maxi(hid, c.forms[0].blocks.filter(func(b): return b.react == "shelter").size())
	ok(hid >= 2, "від кінноти стрільці тікають за піки (%d)" % hid)


## Рукави терції б'ють однією хвилею й разом заряджають, голландці — рівно, без пауз; рейтари стріляють здаля.
func _wave() -> void:
	var hush := {}
	for ty in ["tercio", "dutch"]:
		seed(3 + dice - 7)
		var s = duel({"type": ty, "x": 0, "y": 45}, {"type": "tercio", "x": 0, "y": 45}, 0.0, func(q):
			q.forms[2].fire = false
			q.forms[0].counter = ty == "dutch"
			q.order_attack(q.forms[0], q.forms[2], false, null, true))
		var at: Array = []
		for i in 1400:
			s.tick()
			for e in s.events:
				if e["k"] == "volley" and e["b"].f == s.forms[0]: at.append(s.t)
			s.events.clear()
		hush[ty] = 0.0
		for i in range(1, at.size()): hush[ty] = maxf(hush[ty], at[i] - at[i - 1])
		ok(at.size() > 20, "%s: стріляє (%d залпів)" % [ty, at.size()])
	ok(hush["tercio"] > 8.0 and hush["dutch"] < 5.0, "терція гримить і мовчить %.1f с, голландці без пауз (%.1f с)" % [hush["tercio"], hush["dutch"]])
	var ro := Battle.new()
	ro.setup("rocroi")
	ok(ro.forms.all(func(f): return f.counter == (f.type in ["dutch", "brigade", "tercio"])), "Рокруа: контрмарш і в голландської муштри, і в терцій")
	ro.close()
	# терція росте з епохою: пік менше, стрільців більше, у Рокруа вже самі мушкети
	var men := {}
	for y in [1544, 1600, 1643]:
		var d: Dictionary = Battle.era("tercio", y)
		men[y] = [d["blocks"].reduce(func(a, x): return a + (x["n"] if x["role"] == "pike" else 0), 0), d["blocks"].reduce(func(a, x): return a + (x["n"] if x["role"] != "pike" else 0), 0)]
	ok(men[1544][0] > men[1600][0] and men[1600][0] > men[1643][0] and men[1643][1] > men[1544][1], "терція міняється: %s" % men)
	ok(Battle.era("tercio", 1643)["blocks"].filter(func(x): return x["role"] == "musket").size() == 2 and Battle.FORMS["tercio"]["blocks"][0]["n"] == 320, "пізня терція з мушкетами, а спільний опис не зіпсовано")
	Battle.BATTLES["_t3"] = {"name": "", "year": 1643, "sides": ["", ""], "hints": ["", ""], "army0": [{"type": "tercio", "x": 0, "y": 45}], "army1": [{"type": "battaglia", "x": 0, "y": 45}]}
	var la := Battle.new()
	la.ai_sides = [false, false]
	la.setup("_t3")
	la.order_attack(la.forms[0], la.forms[1], false, null, true)
	var big := 0
	var few := 0
	var swap := false
	for i in 900:
		la.tick()
		for e in la.events:
			if e["k"] == "volley" and e["b"].f == la.forms[0]:
				big = maxi(big, int(e["count"])); few += 1
				swap = swap or e["b"].rot_t > 0.0
		la.events.clear()
	ok(big > 18 and few > 6 and swap, "пізня терція б'є по три ряди й контрмаршем іде назад (залпів %d, найбільший %d)" % [few, big])
	la.close()
	Battle.BATTLES.erase("_t3")
	var ce := Battle.new()
	ce.setup("cerignola")
	ok(not ce.forms.any(func(f): return f.counter), "Чериньйола: контрмаршу ще не знають")
	ce.close()
	var c = duel({"type": "tercio", "x": 0, "y": 40}, {"type": "reiters", "x": 0, "y": 40, "mode": "caracole"}, 0.0, func(q):
		q.forms[0].fire = false
		q.order_attack(q.forms[2], q.forms[0], false))
	var fired := 0
	while c.t < 25.0:
		c.tick()
		fired += c.events.filter(func(e): return e["k"] == "volley").size()
		c.events.clear()
	var gap: float = c.fire._edge(c.forms[2].blocks[0], c.forms[0].blocks[0])
	ok(gap > 20.0 and fired >= 8, "караколь б'є з %.0f м, залпів за 25 с: %d" % [gap, fired])


func _battles() -> void:
	for k in ["push", "cerignola", "breitenfeld"]:
		seed(3 + dice - 7)
		var b := Battle.new()
		b.ai_sides = [true, true]
		b.setup(k)
		while not b.done:
			b.tick()
		ok(b.t < 899.0, "%s: бій доходить кінця (%d с)" % [k, b.t])
		var good := true
		for f in b.forms:
			var down := 0
			for c in f.losses.values(): down += c
			good = good and down <= f.n0 and f.men() >= 0
		ok(good and b.lesson(0) != "", "%s: втрати сходяться, підсумок є" % k)
		if k == "cerignola":
			ok(b.blast_done, "cerignola: порох вибухнув")


## Після роз'єднання центр загону — там, де його люди, і йде він рівно туди, куди послали.
func _loners() -> void:
	for ty in ["tercio", "brigade", "colunela", "battaglia"]:
		for left in Battle.FORMS[ty]["blocks"].size():
			seed(3 + dice - 7)
			var s = duel({"type": ty, "x": 0, "y": 60}, {"type": "gendarmes", "x": -270, "y": 280}, 0.5)
			var f = s.forms[0]
			var before := {}
			for b in f.orig: before[b] = b.c
			for b in f.orig:
				if b != f.orig[left]: s.parts.split_part(b)
			var jump := 0.0
			s.tick()
			for b in f.orig: jump = maxf(jump, b.c.distance_to(before[b]))
			var b0 = f.blocks[0]
			var off0: float = b0.c.distance_to(f.c)
			s.order_move(f, f.c + Vector2(60, -25), Vector2(1, 0))
			var worst := 0.0
			for i in 1100:
				s.tick()
				worst = maxf(worst, b0.c.distance_to(f.c))
			var sp: PackedVector2Array = f.spots(f.shape())
			var mid := Vector2.ZERO
			for q in sp: mid += q / sp.size()
			ok(jump < 1.0 and off0 < 0.5 and worst < 1.0 and b0.c.distance_to(f.dest) < 1.5 and mid.length() < 1.5, "%s, лишився %s: центр на місці (стрибок %.1f, відхил %.1f, до цілі %.1f)" % [ty, b0.id, jump, worst, b0.c.distance_to(f.dest)])
		# одну частину відпустили й вернули — решта не зсунулась
		var r = duel({"type": ty, "x": 0, "y": 60}, {"type": "gendarmes", "x": -270, "y": 280}, 0.5)
		var g = r.forms[0]
		var at: Array = g.orig.map(func(b): return b.c)
		var last = g.orig[-1]
		r.order_hold(g)
		var kid = r.parts.split_part(last)
		for i in 60: r.tick()
		var c1: Vector2 = g.orig[0].c
		r.parts.rejoin(kid)
		for i in 300: r.tick()
		ok(c1.distance_to(at[0]) < 0.6 and g.orig[-1].c.distance_to(at[-1]) < 1.0 and g.blocks.size() == g.orig.size(), "%s: частина пішла й вернулась, решта стояла на місці" % ty)


func _key(v, k: Key, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.ctrl_pressed = ctrl
	e.physical_keycode = k
	e.pressed = true
	v.hand._unhandled_input(e)


func _btn(v, b: MouseButton, p: Vector2, down: bool, dbl := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.position = p
	e.pressed = down
	e.double_click = dbl
	v.hand._unhandled_input(e)


## Тіла рухаються плавно: крок такий, як у записі; нахил, ряд і хода міняються поступово; пам'ять тіла йде з людиною, а не лишається на її місці в строю.
func _bodies() -> void:
	var im: Image = load("res://assets/anim/men.res").get_image()
	var ankle := func(row: int, n: int, u: float, sd: int) -> Vector3:
		var x := fposmod(u, 1.0) * n
		var id := 3 if sd < 0 else 5
		var piv := Vector3(0.105 * sd, 0.52, 0)
		var out: Array = []
		for r: int in [row + int(x), row + (int(x) + 1) % n]:
			var q := im.get_pixel(id * 2, r)
			var s := im.get_pixel(id * 2 + 1, r)
			out.append(Quaternion(q.r, q.g, q.b, q.a).normalized() * (Vector3(0.105 * sd, 0.08, 0) - piv) + Vector3(s.r, s.g, s.b))
		return (out[0] as Vector3).lerp(out[1], x - int(x))
	var slip := func(row: int, n: int, way: float, step: float) -> float:
		var sum := 0.0
		for i in 160:
			var a := [ankle.call(row, n, way * i / 160.0, -1), ankle.call(row, n, way * i / 160.0, 1)]
			var k := 0 if a[0].y < a[1].y else 1
			var b: Vector3 = ankle.call(row, n, way * (i + 1) / 160.0, [-1, 1][k])
			sum += absf(b.z - a[k].z + step / 80.0) / (step / 80.0)
		return sum / 160.0
	var men = load("res://scripts/sim/battle_men.gd")
	var worst := 0.0
	for sp in [1.0, 2.0, 3.0, 4.0]:
		worst = maxf(worst, maxf(slip.call(1451, 41, 1.0, men.step_of(sp)), slip.call(544, 41, 1.0, men.step_of(sp))))
	ok(worst < 0.25, "ступня опори не їде по землі на кроці (%.0f%% шляху)" % (worst * 100.0))
	ok(slip.call(585, 22, -1.0, men.step_of(8.0)) < slip.call(585, 22, 1.0, men.step_of(8.0)) * 0.6, "дворучний біг — запис бігу спиною: вперед його треба крутити назад")
	seed(5)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("marignano")
	var was := {}
	var jumps := 0
	var ranks := 0
	var all := 0
	while s.t < 62.0:
		s.tick()
		s.events.clear()
		if s.t < 50.0:
			continue
		for f in s.forms:
			for b in f.blocks:
				var bf: PackedFloat32Array = b.buf
				for i in b.n:
					var o: int = i * 16
					var code := floorf(bf[o + 2] * 0.5)
					var roll := floorf((code + 128.0) / 256.0)
					var now := Vector3(code - 256.0 * roll, roll, bf[o + 14])
					var p = was.get(b.uid[i])
					if p != null:
						all += 1
						if absf(now.x - p.x) > 16.5 or absf(now.y - p.y) > 6.5:
							jumps += 1
						if absf(now.z - p.z) > 0.55:
							ranks += 1
					was[b.uid[i]] = now
	ok(jumps < all / 5000, "тіло хилиться плавно, і чужого нахилу ніхто не бере (стрибків %d на %d)" % [jumps, all])
	ok(ranks < all / 5000, "у новий ряд зброя переходить поступово (стрибків %d)" % ranks)
	# бій скінчився — пам'ять вільна: ні самого бою, ні жодної системи чи частини
	var weak := [weakref(s), weakref(s.forms[0]), weakref(s.forms[0].blocks[0]), weakref(s.crowd), weakref(s.serry)]
	s.close()
	s = null
	ok(weak.all(func(w): return w.get_ref() == null), "після бою пам'ять звільняється вся (лишилось: %d)" % weak.filter(func(w): return w.get_ref() != null).size())


## Панель за загоном, картеч на вибір, перестрілка рейтарів, гармата бригади, відгуки.
func _panel() -> void:
	seed(5)
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	# Брайтенфельд, де замість шведської кінноти — рейтари в караколі
	var spec: Dictionary = Battle.BATTLES["breitenfeld"].duplicate(true)
	for q in spec["army0"]:
		if q["type"] == "swedes": q.merge({"type": "reiters", "mode": "caracole"}, true)
	Battle.BATTLES["_p"] = spec
	m.start("_p", 0)
	var v = m.view
	var s = v.sim
	v.begin()
	v.set_process(false)
	var hud = m.get_node("%Hud")
	var one := func(kind: String): return s.forms.filter(func(f): return f.side == 0 and f.unit == kind)[0]
	var seen := func(list: Array) -> Array:
		v.hand.select(list)
		hud.refresh()
		return ["Give", "Charge", "Fire", "Shell", "Skirm", "Auto", "Free", "Split"].filter(func(k): return hud.get_node("%" + k).visible)
	var guns: Array = seen.call([one.call("battery")])
	var horse: Array = seen.call([one.call("reiters")])
	var foot: Array = seen.call([one.call("brigade")])
	ok(guns == ["Fire", "Shell"], "у батареї лише її кнопки (%s)" % str(guns))
	ok(horse == ["Charge", "Fire", "Skirm"], "у рейтарів нема кнопок піхоти (%s)" % str(horse))
	ok(foot.size() == 8, "у бригади є все (%s)" % str(foot))
	ok(seen.call([one.call("battery"), one.call("reiters")]) == ["Charge", "Fire", "Shell", "Skirm"], "вибрано кількох — видно, що вміє хоч один")
	var r = one.call("reiters")
	v.hand.select([r])
	hud.refresh()
	var stood: bool = hud.get_node("%Run").horse and not hud.get_node("%Run").busy
	v.hand.toggle_run()
	hud.refresh()
	ok(stood and hud.get_node("%Run").busy and not hud.get_node("%Run").off, "іконка бігу: кінь стояв, тепер скаче, не перекреслений")
	# лава вимикає перестрілку, караколь вмикає
	ok(r.skirmish, "караколь одразу з перестрілкою")
	s.cmd("order_mode", [r, "battle"])
	var blade: bool = r.skirmish
	s.cmd("order_mode", [r, "caracole"])
	ok(not blade and r.skirmish, "лава вимикає перестрілку, караколь вмикає")
	# відгуки: своєю мовою, найчисельніший, не щомиті
	var b = one.call("battery")
	ok(Voices.names(s, r, "select")[0] == "de_reiters_select" and Voices.names(s, b, "attack") == ["sv_battery_attack", "sv_guns_attack"], "рейтари гукають німецькою, гармаші — мовою війська (%s)" % str(Voices.names(s, b, "attack")))
	for q in ["sv_foot_select", "sv_foot_move"]:
		Snd._voices[q] = [AudioStreamWAV.new()]
	Voices.hush()
	var br = one.call("brigade")
	var said := [Voices.hail(s, [b, br], "select"), Voices.hail(s, [br], "select"), Voices.hail(s, [br], "move"), Voices.hail(s, [b], "attack")]
	ok(said == ["sv_foot_select", "", "sv_foot_move", ""], "гукає найчисельніший; двічі поспіль мовчать, наказ перебиває, без запису тиша (%s)" % str(said))
	Snd._voices.clear()
	Voices.hush()
	# Tab веде по загонах без діла, End — камера за загоном
	for f in s.side_forms(0):
		s.cmd("order_halt", [f])
	r.engaged = true
	v.hand.select([])
	var met := []
	for i in 2:
		v.hand.next_idle()
		met.append(v.hand.selected[0])
	ok(met[0] != met[1] and not r in v.hand.idle_forms() and v.lens.target.distance_to(met[1].c) < 1.0, "Tab: наступний загін без діла, а хто б'ється — ні")
	r.engaged = false
	v.lens.follow = met[1]
	v.lens.target = Vector2(200, 200)
	for i in 200:
		v.lens.glide(Vector2.ZERO, 0.0, 0.05)
	var near: bool = v.lens.target.distance_to(met[1].c) < 2.0
	v.lens.glide(Vector2(1, 0), 0.0, 0.05)
	ok(near and v.lens.follow == null, "End: камера йде за загоном, доки гравець не рушить її сам")
	# порожня батарея: «вогонь» і «картеч» сірі, але на місці
	v.hand.select([b])
	hud.refresh()
	var full: bool = not hud.get_node("%Fire").disabled and not hud.get_node("%Shell").disabled
	for x in b.blocks:
		x.ammo = 0
	hud.refresh()
	ok(full and hud.get_node("%Fire").disabled and hud.get_node("%Shell").disabled and hud.get_node("%Fire").visible, "ядра скінчились — кнопки вогню сірі")
	# скільки ще тримати село — видно, хоч верхній рядок і короткий
	s.goal["now"] = 0
	hud._process(0.05)
	var top: String = hud.get_node("%Info").text
	ok("ще" in top and top.find("ще") < top.find("бійців") and top.find("бійців") < top.find("FPS"), "лічба мети — на початку рядка, FPS — у кінці (%s)" % top)
	# гармата бригади не попереду всіх, а в проміжку на рівні мушкетів
	var gun = br.blocks.filter(func(x): return x.role == "lightgun")[0]
	var lead: float = br.blocks.filter(func(x): return x.role == "pike").map(func(x): return x.off.y + x.hd).max()
	ok(gun.off.y + gun.hd < lead and br.blocks.all(func(x): return x == gun or absf(x.off.x - gun.off.x) > x.hw + gun.hw - 0.6 or absf(x.off.y - gun.off.y) > x.hd + gun.hd - 0.6), "гармата бригади стоїть у проміжку, за чолом пік")
	m.queue_free()
	await get_tree().process_frame
	_shells()
	_riders()
	_yields()
	_retakes()


## Ворог тримає село, а навпроти стоїть інший: комп'ютер мусить когось послати відбити.
func _retakes() -> void:
	seed(3)
	Battle.BATTLES["_q"] = {"name": "", "sides": ["А", "Б"], "hints": ["", ""], "hills": [], "goal": {"x": 150, "y": 0, "r": 28, "name": "Село", "owner": -1, "limit": 900},
		"army0": [{"type": "battaglia", "x": 150, "y": 10}, {"type": "battaglia", "x": -120, "y": 60}],
		"army1": [{"type": "tercio", "x": -150, "y": 140}, {"type": "tercio", "x": -80, "y": 140}, {"type": "tercio", "x": -40, "y": 200}]}
	var s = Battle.new()
	s.ai_sides = [false, true]
	s.setup("_q")
	s.order_hold(s.forms[0])
	s.order_hold(s.forms[1])
	s.goal["now"] = 0
	s.goal["score"] = 70.0
	var sent := false
	while s.t < 100.0 and not s.done:
		s.tick()
		s.events.clear()
		sent = sent or s.forms.any(func(f): return f.side == 1 and f.active() and f.target == s.forms[0])
	ok(sent, "комп'ютер іде відбивати мету, яку тримає ворог")


## Безнадійний бій кінчається сам; рівний — ні; хто ще рубається, дограє.
func _yields() -> void:
	var got := []
	for q in [[0.3, false], [0.3, true], [1.0, false]]:
		seed(3)
		Battle.BATTLES["_q"] = {"name": "", "sides": ["А", "Б"], "hints": ["", ""], "hills": [],
			"army0": [{"type": "battaglia", "x": -100, "y": 200}, {"type": "battaglia", "x": 0, "y": 200}, {"type": "battaglia", "x": 100, "y": 200}],
			"army1": [{"type": "tercio", "x": -100, "y": 200}, {"type": "tercio", "x": 0, "y": 200}, {"type": "tercio", "x": 100, "y": 200}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_q")
		if q[0] < 1.0:
			for f in s.forms.slice(0, 2):
				s.combat.rout(f)
				f.gone = true
			s.forms[2].morale = 20.0
		if q[1]:
			s.forms[2].engaged = true
			for i in 40:
				s._hopeless()
		while not q[1] and s.t < 40.0 and not s.done:
			s.tick()
			s.events.clear()
			if not s.forms[2].routed and q[0] < 1.0:
				s.forms[2].morale = 20.0
		got.append([s.done, s.why_end, s.winner, snappedf(s.t, 1.0)])
	ok(got[0].slice(0, 3) == [true, "yield", 1] and got[0][3] < 25.0, "розбите військо поступається саме (%s)" % str(got[0]))
	ok(not got[2][0], "рівні війська не спиняються (%s)" % str(got[2]))
	ok(got[1][1] != "yield", "хто рубається, дограє (%s)" % str(got[1]))


## Лінія різних родів: піки посередині, стрільці на крилах, кіннота скраю, гармати й полководець позаду.
func _smart_line() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("bicocca", 0)
	var v = m.view
	var s = v.sim
	v.set_process(false)
	v.hand.select(s.side_forms(0))
	var a := Vector2(-190, 120)
	var b := Vector2(190, 120)
	var kinds := func(plan: Array) -> String:
		return "".join(plan.map(func(p): return {"foot": "П", "shot": "С", "horse": "К", "guns": "Г", "gen": "*"}[v.hand._line_kind(p[0])]))
	var plan: Array = v.hand.line_plan(a, b)
	var got: String = kinds.call(plan)
	ok(got in ["СПППССКГ*", "ССПППСКГ*"], "лінія шикується за родами (%s)" % got)
	var back: Vector2 = -plan[0][2]
	ok(plan.slice(7).all(func(p): return (p[1] - a).dot(back) > 15.0) and plan.slice(0, 7).all(func(p): return absf((p[1] - a).dot(back)) < 0.1), "гармати й полководець — за лінією")
	var apart := true
	for i in range(1, 6):
		apart = apart and plan[i][1].x - plan[i - 1][1].x >= (plan[i][0].width(plan[i][3]) + plan[i - 1][0].width(plan[i - 1][3])) / 2.0
	var tight: Array = v.hand.line_plan(Vector2(-30, 120), Vector2(30, 120))
	for i in range(1, 6):
		apart = apart and tight[i][1].x - tight[i - 1][1].x >= (tight[i][0].width(tight[i][3]) + tight[i - 1][0].width(tight[i - 1][3])) / 2.0
	ok(apart, "загони не налазять один на одного й на короткій лінії")
	var plain: Array = v.hand.line_plan(a, b, true)
	ok(range(1, plain.size()).all(func(i): return plain[i][0].c.x >= plain[i - 1][0].c.x), "з Alt кожен лишається там, де стояв (%s)" % kinds.call(plain))
	# лівіший лишається лівіше: без навхрест
	var foot: Array = plan.filter(func(p): return v.hand._line_kind(p[0]) == "foot")
	ok(foot[0][0].c.x < foot[1][0].c.x, "загони одного роду не міняються місцями")
	# у бою гармати стоять, і місця в лінії для них нема
	v.begin()
	ok(not v.hand.line_plan(a, b).any(func(p): return p[0].is_guns()), "у бою батарею лінія не зрушує")
	m.queue_free()
	await get_tree().process_frame


## Ноги піхоти: у записах, з яких їх беруть, ступня стоїть на землі, а не їде. Міра — та сама, що в tests/steps.tscn, лише без відеокарти.
func _steps() -> void:
	var im: Image = load("res://assets/anim/men.res").get_image()
	var clips := FileAccess.get_file_as_string("res://shaders/anim_clips.gdshaderinc")
	var pose := FileAccess.get_file_as_string("res://shaders/soldier_pose.gdshaderinc")
	var from := pose.find("Pose any_pose(")
	var line := pose.substr(pose.find("Key w = clip_at(", from), 160)
	var used := RegEx.create_from_string("clip_at\\((\\w+)").search_all(line)
	for q in [["хода", used[0].get_string(1), 0.71, 15.0], ["біг", used[1].get_string(1), 1.21, 20.0]]:
		var m := RegEx.create_from_string("const vec4 " + q[1] + " = vec4\\(([\\d.]+), ([\\d.]+)").search(clips)
		var r0 := int(m.get_string(1).to_float()); var n := int(m.get_string(2).to_float())
		var way: float = q[2] * 2.0 / n          # скільки проходить тіло за один рядок запису
		var slid := 0.0; var gone := 0.0
		for i in n:
			var a := [_ankle(im, 3, r0 + i), _ankle(im, 5, r0 + i)]; var b := [_ankle(im, 3, r0 + (i + 1) % n), _ankle(im, 5, r0 + (i + 1) % n)]
			var k := 0 if a[0].y + b[0].y < a[1].y + b[1].y else 1
			if a[k].y < 0.11 and b[k].y < 0.11:
				slid += Vector2(b[k].x - a[k].x, b[k].z - a[k].z + way).length(); gone += way
		ok(gone > 0.0 and 100.0 * slid / gone < q[3], "%s піхоти (%s): ступня на землі їде %.0f%% шляху, а має менш як %d" % [q[0], q[1], 100.0 * slid / maxf(gone, 0.01), q[3]])
	ok(pose.count("heading(gt, run)") == 2 and pose.count("yawk(w, hw.z)") == 2, "ноги повертаються туди, куди людина йде")
	ok("prays(cd.w) * (1.0 - clamp(speed" in pose, "з молитви рушають, уже підвівшись")


## Прогноз під курсором, вигляд полководця, погода «як випаде», значок «уперлись».
func _omens() -> void:
	# таблиця поєдинків ціла: порожнє чи зламане число — і прогноз бреше
	var whole := true
	for w in ["front", "side"]:
		for a in Forecast.table()[w]:
			whole = whole and Forecast.table()[w][a].size() == 26 and Forecast.table()[w][a].values().all(func(x): return is_finite(x) and absf(x) <= 1.0)
	ok(whole and Forecast.table()["front"].size() == 25, "таблиця поєдинків ціла")
	var s = duel({"type": "gendarmes", "x": 0, "y": 60}, {"type": "tercio", "x": 0, "y": 60}, 0.2)
	var g: Dictionary = Forecast.look(s, [s.forms[0]], s.forms.filter(func(f): return f.unit == "tercio")[0])
	ok(g["word"] == "не лізьмо" and "піки" in g["why"], "жандармам на піки: «%s: %s»" % [g["word"], g["why"]])
	var t = s.forms.filter(func(f): return f.unit == "tercio")[0]
	t.engaged = true
	s.forms[0].c = t.c - t.face * 60.0
	g = Forecast.look(s, [s.forms[0]], t)
	ok(g["word"] == "беремо" and "спину" in g["why"], "а в спину, поки зайняті: «%s: %s»" % [g["word"], g["why"]])
	# погода: з одного зерна та сама, про дощ попереджають наперед
	Battle.weather_pick = "chance"
	var kinds := {}
	var same := true
	for sd in 40:
		var a = Battle.new()
		a.setup("rocroi", sd)
		var b = Battle.new()
		b.setup("rocroi", sd)
		same = same and a.weather == b.weather
		kinds[a.weather.reduce(func(x, w): return maxf(x, float(w[1])), 0.0) > 0.3] = true
	ok(same and kinds.size() == 2, "погода «як випаде»: з того самого зерна та сама, а зерна різні")
	Battle.weather_pick = "change"
	s = Battle.new()
	s.setup("rocroi", 1)
	s.forms = []
	var warned := -1.0
	while s.t < 100.0 and s.rain < 0.3:
		s.t += 0.5
		s.land._weather(0.5)
		if warned < 0.0 and s.weather_turn() == "gather": warned = s.t
	ok(warned > 0.0 and s.t - warned > 20.0 and s.log.any(func(l): return "Хмариться" in l["text"]), "про дощ кажуть за %.0f с наперед" % (s.t - warned))
	Battle.weather_pick = ""
	# піки вперлись — є значок
	t.blocks.filter(func(b): return b.role == "pike")[0].brace = 1.0
	ok(load("res://scripts/ui/overlay.gd").braced(t) == 1.0, "уперті піки видно значком")
	# 0 — угору й назад, туди ж, де були
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("bicocca", 0)
	var l: ViewLens = m.view.lens
	var was := [l.target, l.dist, l.pitch]
	l.general_view()
	for i in 200: l.glide(Vector2.ZERO, 0.0, 0.02)
	var up: float = l.height()
	l.general_view()
	for i in 200: l.glide(Vector2.ZERO, 0.0, 0.02)
	ok(up > 0.99 and l.height() < 0.01 and absf(l.dist - was[1]) < 2.0 and absf(l.pitch - was[2]) < 0.05 and l.target.distance_to(was[0]) < 2.0, "вигляд полководця: угору й назад на те саме місце")
	m.queue_free()
	await get_tree().process_frame


## Де ступня в рядку запису: гомілка id, точка коло кісточки.
func _ankle(im: Image, id: int, row: int) -> Vector3:
	var q := im.get_pixel(id * 2, row); var p := im.get_pixel(id * 2 + 1, row)
	var x := -0.105 if id < 4 else 0.105
	return Basis(Quaternion(q.r, q.g, q.b, q.a).normalized()) * (Vector3(x, 0.06, 0.02) - Vector3(x, 0.52, 0.0)) + Vector3(p.r, p.g, p.b)


## Гра пам'ятає, як гравець розставив військо, і показує, кого б'ють просто зараз.
func _recalls() -> void:
	Deploys.path = "user://test_deploys.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deploys.path))
	Deploys.on = true
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("bicocca", 0)
	var plain: Array = Deploys.take(m.view.sim, 0)
	m.view.begin()
	m.start("bicocca", 0)
	ok(not m.view.recalled, "нічого не рухав — нічого й не пам'ятає")
	var s = m.view.sim
	var f = s.side_forms(0).filter(func(q): return q.unit == "landsknecht")[0]
	s.cmd("order_mode", [f, f.menu_modes()[1]])
	s.cmd("order_wide", [f, 1.2])
	s.cmd("order_move", [f, Vector2(-90, 150), Vector2(0.3, -1).normalized()])
	s.cmd("settle", [0])
	for q in s.side_forms(0):
		s.cmd("cycle_work", [q])
	var mine: Array = Deploys.take(s, 0)
	m.view.begin()
	m.start("bicocca", 0)
	var same := true
	var again: Array = Deploys.take(m.view.sim, 0)
	for i in mine.size():
		same = same and Vector2(mine[i][0], mine[i][1]).distance_to(Vector2(again[i][0], again[i][1])) < 0.1 and mine[i].slice(3) == again[i].slice(3) and absf(wrapf(mine[i][2] - again[i][2], -PI, PI)) < 0.01
	ok(m.view.recalled and same and mine != plain, "наступного разу військо стоїть, як поставив гравець")
	ok(m.get_node("%Hud").get_node("%Fresh").visible, "і є кнопка поставити, як задумано")
	m.start("bicocca", 1)
	ok(not m.view.recalled, "за іншу сторону — своя розстановка")
	m.start("bicocca", 0)
	Deploys.forget(m.view.sim, 0)
	m.start("bicocca", 0)
	ok(not m.view.recalled and Deploys.take(m.view.sim, 0) == plain, "забув — стоять, як задумано")
	Deploys.on = false
	# слід на смужці й «−N» на картці
	var v = m.view
	v.begin()
	v.set_process(false)
	s = v.sim
	var hud = m.get_node("%Hud")
	f = s.side_forms(0).filter(func(q): return q.unit == "landsknecht")[0]
	s.t = 10.0
	v.hurt.step(s)
	var full: float = v.hurt.trail(f)
	for i in 12:
		s.combat._kill(f.core(), 0, "shot", 1.0, null)
	f.unnerve(30.0, "shot")
	s.t = 10.5
	v.hurt.step(s)
	hud.refresh()
	var card = hud._cards.filter(func(c): return c.form == f)[0]
	ok(v.hurt.lost(f.core()) == 12 and card.get_node("%Lost").visible and card.get_node("%Lost").text == "−12", "на картці видно щойно втрачених (%s)" % card.get_node("%Lost").text)
	ok(v.hurt.trail(f) > v.hurt.spirit(f) + 0.05 and v.hurt.trail(f) <= full, "щойно втрачений дух ще світиться")
	for i in 40:
		s.t += 0.5
		v.hurt.step(s)
	hud.refresh()
	ok(v.hurt.lost(f.core()) == 0 and not card.get_node("%Lost").visible and is_equal_approx(v.hurt.trail(f), v.hurt.spirit(f)), "за кілька секунд слід гасне")
	m.queue_free()
	await get_tree().process_frame


## Картеч на вибір: лише картеч — далеко мовчать; лише ядра — і впритул ядром.
func _shells() -> void:
	var got := []
	for q in [[0, 150.0], [2, 150.0], [0, 32.0], [1, 32.0]]:
		seed(5)
		Battle.BATTLES["_q"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": "battery", "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}], "army1": [{"type": "battaglia", "x": 0, "y": 0}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_q")
		var f = s.forms[0]
		var o = s.forms[2]
		f.c = Vector2.ZERO
		f.face = Vector2(0, 1)
		o.c = Vector2(0, q[1] + o.blocks[0].hd)
		for b in f.blocks + o.blocks:
			b.face = b.f.face
			b.snap()
		s.cmd("put", [f, "shell", q[0]])
		var ball := 0
		var shot := 0
		while s.t < 25.0 and not s.done:
			s.tick()
			for e in s.events:
				ball += int(e["k"] == "cannon")
				shot += int(e["k"] == "canister")
			s.events.clear()
		got.append([ball, shot, f.blocks[0].ammo0 - f.blocks[0].ammo])
	ok(got[0][2] > 0 and got[1][2] == 0, "лише картеч: на 150 м мовчать, а самі били б ядром (%s)" % str(got))
	ok(got[2][1] > 0 and got[2][0] == 0 and got[3][0] > 0 and got[3][1] == 0, "на 32 м самі б'ють картеччю, а за наказом — ядрами (%s)" % str(got))


## Караколь проти баталії, що йде на неї: з перестрілкою до рубання не доходить.
func _riders() -> void:
	var got := []
	for on in [true, false]:
		seed(4)
		Battle.BATTLES["_q"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": "reiters", "x": 0, "y": 0, "mode": "caracole"}], "army1": [{"type": "battaglia", "x": 0, "y": 110}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_q")
		var f = s.forms[0]
		var n0: int = s.forms[1].men()
		s.cmd("put", [f, "skirmish", on])
		s.order_attack(f, s.forms[1], false)
		s.order_attack(s.forms[1], f, true)
		var hit := 0
		while s.t < 90.0 and not s.done:
			s.tick()
			s.events.clear()
			hit += int(f.engaged)
		got.append([hit, f.n0 - f.men(), n0 - s.forms[1].men()])
	ok(got[0][0] == 0 and got[0][2] > 10 and got[1][0] > 100, "рейтари відскакують від пік і стріляють далі, без перестрілки — рубаються (%s)" % str(got))


## Гравець бачить, котрий саме загін хитається й чому; гармаші справді обслуговують гармату.
func _told() -> void:
	seed(5)
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("cerignola", 0)
	var v = m.view
	var s = v.sim
	v.units.upload()
	v.units.frame_units(1.0)
	var bat = s.forms.filter(func(g): return g.is_guns() and g.side == 0)[0].blocks[0]
	ok(v.units.guns[bat].all(func(g): return g.visible and Vector2(g.position.x, g.position.z).distance_to(bat.c) < 20.0), "гармати видно вже на розстановці")
	v.begin()
	v.set_process(false)
	var hud = m.get_node("%Hud")
	var same: Array = s.forms.filter(func(f): return f.side == 0 and f.name == "Колунела")
	for f in same:
		s.tell(f, "%s: хитаються!" % f.name)
	var said: Array = s.log.filter(func(l): return "хитаються" in l["text"]).map(func(l): return hud._named(l))
	hud._process(0.05)
	hud._process(0.05)
	var lines: int = hud._lines.size()
	s.tell(same[0], "%s: хитаються!" % same[0].name)
	hud._process(0.05)
	ok(hud._lines.size() == lines, "те саме про того самого за мить журнал не повторює")
	ok(same.size() == 3 and said.size() == 3 and said.any(func(q): return q.begins_with("№2 ")) and said[0] != said[1], "у журналі видно, котра з трьох Колунел хитається (%s)" % str(said))
	var f = same[1]
	v.hand.select([f])
	f.unnerve(30.0, "rear")
	f.unnerve(20.0, "shot")
	hud._process(0.05)
	var why: String = hud.get_node("%Why").text
	ok("удар у тил" in why and "куль" in why, "на панелі сказано, що гнітить загін (%s)" % why)
	f.losses = {"cannon": 90, "shot": 5}
	s.combat.rout(f)
	hud._process(0.05)
	hud.refresh()
	var card = hud._cards.filter(func(c): return c.form == f)[0]
	var fled: String = s.log.filter(func(l): return "втеча" in l["text"])[-1]["text"]
	ok("удар у тил" in fled and not "ядрами" in fled and card.get_node("%All").text == str(f.men()), "утекли — сказано, що зламало саме зараз, а на картці видно людей, не «0» (%s, %s)" % [fled, card.get_node("%All").text])
	# кожне падіння духу має причину, яку вміємо назвати
	while s.t < 70.0:
		s.tick()
		s.events.clear()
	var odd := {}
	for g in s.forms:
		for k in g.woe:
			if not g.WOES.has(k):
				odd[k] = true
	ok(odd.is_empty() and s.forms.any(func(g): return g.woe.size() > 1), "кожна причина названа словами (без назви: %s)" % str(odd.keys()))
	var b = s.forms.filter(func(g): return g.is_guns() and g.side == 0)[0].blocks[0]
	b.guns[0]["load"] = 5.5
	v.units._serve(b, true)
	var o: Dictionary = v.units.vis.filter(func(q): return q["b"] == b)[0]
	ok(o["mats"][1].get_shader_parameter("crew_gun") != null and (b.ammo == 0 or absf(o["mats"][1].get_shader_parameter("crew_done").x - 0.5) < 0.2), "гармаші знають, де гармата й наскільки вона заряджена")
	m.queue_free()
	await get_tree().process_frame


## Ноги йдуть рівно стільки, скільки проїхав чи пройшов, а кінь, що завертає на місці, переступає.
func _hooves() -> void:
	seed(5)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("pavia")
	var men = load("res://scripts/sim/battle_men.gd")
	var foot := [0, 0]
	var spin := [0, 0]
	var gait := [0, 0]
	while s.t < 34.0:
		s.tick()
		s.events.clear()
		if s.t < 22.0:
			continue
		for f in s.forms:
			for b in f.blocks:
				if b.role == "gun":
					continue
				var bf: PackedFloat32Array = b.buf
				for i in b.n:
					var o: int = i * 16
					var go := Vector2(bf[o + 3] - bf[o], bf[o + 11] - bf[o + 8])
					var code := floorf(bf[o + 7] / 8.0 + 0.5)
					var step: float = bf[o + 7] - 8.0 * code
					var sp := go.length() * 20.0
					if b.role != "cav":
						if sp > 1.5 and go.normalized().dot(Vector2.from_angle(bf[o + 12])) > 0.9:
							foot[1] += 1
							foot[0] += int(absf(step - PI * go.length() / men.step_of(sp)) > 0.1)
						continue
					if sp < 1.0 and absf(bf[o + 12] - bf[o + 4]) > 0.05:
						spin[1] += 1
						spin[0] += int(absf(step) < 0.15)
					var now := fposmod(code, 64.0) / 4.0
					gait[1] += 1
					gait[0] += int(absf(now - floorf(code / 64.0) / 4.0) > 1.3 or sp > 9.0 and now < 4.0 and floorf(code / 64.0) / 4.0 > 6.0)
	ok(foot[1] > 1000 and foot[0] * 100 < foot[1], "крок піхоти рівно такий, скільки пройшов (не так — %d з %d)" % foot)
	ok(spin[1] > 20 and spin[0] * 20 < spin[1], "кінь на повороті переступає, а не крутиться на прикутих ногах (не так — %d з %d)" % spin)
	ok(gait[1] > 1000 and gait[0] == 0, "алюр міняється поступово (стрибків %d з %d)" % gait)
	ok(float(Snd.SFX["salvo"][0]) > float(Snd.SFX["shot"][0]) + 7.0 and AudioServer.get_bus_effect_count(0) > 0, "залп гучніший за один постріл, а на виході стоїть обмежувач")
	s.close()


## Те, що видно на полі: коло мети й папір перемальовуються, коли є чого, а трава не стирчить крізь вал.
func _field_look() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("cerignola", 0)
	var v = m.view
	v.begin()
	v.set_process(false)
	var hud = m.get_node("%Hud")
	v.hand.select([v.sim.forms[0]])
	hud._process(0.05)
	var had: bool = hud.get_node("%Paper").visible
	v.hand.select([])
	hud._process(0.05)
	ok(had and not hud.get_node("%Paper").visible, "нікого не вибрано — паперу під наказами нема")
	# кружало руху робить те саме, що клавіші, а дошки не налазять одна на одну
	var f0 = v.sim.forms.filter(func(q): return q.side == v.player_side and not q.is_guns())[0]
	v.hand.select([f0])
	hud._process(0.05)
	await get_tree().process_frame
	await get_tree().process_frame
	hud.lay_low(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var wheel: Control = hud.get_node("%Compass")
	var press := func(p: Vector2) -> void:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = p
			wheel._gui_input(ev)
	var mid: Vector2 = wheel.size / 2.0
	press.call(mid + Vector2(0, -mid.y * 0.7))
	var ahead: float = (f0.dest - f0.c).dot(f0.face)
	press.call(mid)
	ok(f0.order != "move" and ahead > 2.0, "кружало: угору — крок уперед, посередині — стій (крок %.1f м)" % ahead)
	var base: Vector2 = f0.face
	press.call(mid + Vector2(mid.x * 0.7, 0))
	ok(base.angle_to(f0.dest_face) > 0.1, "кружало: праворуч — поворот праворуч")
	press.call(mid)
	var rects: Array = ["%Left", "Bottom", "%Paper"].map(func(n): return hud.get_node(n).get_global_rect())
	ok(not rects[0].intersects(rects[1]) and not rects[1].intersects(rects[2]) and rects.all(func(r): return hud.get_global_rect().grow(0.5).encloses(r)), "радар, картки й накази стоять поруч і не вилазять за екран")
	# картинка: фактури зі зменшеними копіями, обрій знає свою висоту, сонце сильніше за небо, найкраща сходинка дає чотири шари тіні
	if v.Gfx.full and v.nature.sun != null:
		var na = v.nature
		var im: Image = v.Gfx.soft(na.GROUND2).get_image()
		ok(im == null or im.has_mipmaps(), "картинка: фактура землі має зменшені копії")
		var gap := 0.0
		for i in range(0, na._rise.size(), 97):
			gap = maxf(gap, absf(na.hill_at(Vector2(na._rise[i].x, na._rise[i].z)) - na._rise[i].y))
		ok(na._rise.size() > 1000 and gap < 1.0, "картинка: ліси й села стоять на пагорбах, а не висять (похибка %.2f м)" % gap)
		ok(na.MOODS.values().all(func(q): return q["sun"][2] > q["amb"] * 2.5), "картинка: сонце сильніше за розсіяне світло в кожної години")
		ok(na.quality.STEPS[0][2] == 4 and na.quality.STEPS[1].size() == 3, "картинка: розкіш лише на найвищій сходинці")
	# мінікарта: горизонталі лежать на своїй висоті, клік переносить камеру
	var mini: MiniMap = hud.get_node("%Mini")
	var rings: Dictionary = MiniMap._Land.contours(v.sim)
	var dots := 0
	var off := 0.0
	for h in rings:
		for ring in rings[h]:
			for q in ring:
				dots += 1
				off = maxf(off, absf(v.sim.height(q) - h))
	ok(v.sim.spec.get("hills", []).is_empty() or dots > 50 and off < 0.8, "мінікарта: горизонталі лежать на своїй висоті (точок %d, похибка до %.2f м)" % [dots, off])
	var looks: Vector2 = v.lens.target
	var tap := func(b: int, at: Vector2) -> void:
		var ev := InputEventMouseButton.new()
		ev.button_index = b
		ev.pressed = true
		ev.position = at
		mini._gui_input(ev)
	tap.call(MOUSE_BUTTON_LEFT, mini.size * 0.25)
	ok(v.lens.target.distance_to(looks) > 1.0, "мінікарта: клік переносить камеру")
	v.lens.target = looks
	# низька панель — проба: нижча, усі накази на місці, і вертається така сама
	var count := func() -> int: return hud.get_node("%Paper").find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()).size()
	var tall: float = hud.get_node("%Paper").size.y
	var had_b: int = count.call()
	hud.lay_low(true)
	await get_tree().process_frame
	await get_tree().process_frame
	ok(hud.get_node("%Paper").size.y < tall - 50.0 and count.call() == had_b, "низька панель: %d замість %d, кнопок стільки ж" % [hud.get_node("%Paper").size.y, tall])
	ok(wheel.is_visible_in_tree() and hud.get_node("%Paper").get_global_rect().encloses(wheel.get_global_rect()) and wheel.at(wheel.size / 2.0 + Vector2(0, -wheel.size.y * 0.35)) == "fwd", "низька панель: кружало руху на місці")
	hud.lay_low(false)
	await get_tree().process_frame
	await get_tree().process_frame
	ok(hud.get_node("%Paper").size.y == tall and count.call() == had_b, "висока панель вертається, як була")
	var hue := func() -> Color:
		v.scene._goal_t = 0.0
		v.scene.frame_goal(0.0)
		return v.scene._goal_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR][0]
	v.sim.goal["now"] = 0
	var mine: Color = hue.call()
	v.sim.goal["now"] = 1
	ok(mine != hue.call(), "мету захопили — коло міняє колір")
	# рельєф під смугою рову всюди нижчий за неї: беремо стовпчик сітки посеред валу
	var w = v.nature.relief
	var pts: PackedVector3Array = w.terrain_arrays()[Mesh.ARRAY_VERTEX]
	var col: int = w.hn / 2
	var above := 0
	for j in w.hn - 1:
		var a: Vector3 = pts[j * w.hn + col]
		var b: Vector3 = pts[(j + 1) * w.hn + col]
		for k in 8:
			var q := a.lerp(b, k / 8.0)
			var g := Vector2(q.x, q.z)
			if v.sim.over_ditch(g, 8.5) and q.y > w.ground(g) + 0.05:
				above += 1
	ok(above == 0, "трава не стирчить крізь вал (місць: %d)" % above)
	m.queue_free()


func _view() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.start("push", 0)
	await get_tree().process_frame
	var v = m.view
	var me = v.sim.forms[0]
	# розстановка
	ok(v.sim.phase.deploying and m.get_node("%Hud").get_node("%Deploy") != null, "бій починається з розстановки")
	v.hand.selected = [me]
	v.hand.order_at(Vector2(-300, -200), false)
	var zn: Rect2 = v.sim.phase.deploy_zone(0)
	ok(me.c.distance_to(me.blocks[0].c) < 1.0 and me.blocks.all(func(b): return zn.grow(1.0).has_point(b.c + Vector2(b.hw, b.hd)) and zn.grow(1.0).has_point(b.c - Vector2(b.hw, b.hd))), "загін стає миттєво й не виходить за зону")
	v.hand.order_at(Vector2(0, 90), false)
	_key(v, KEY_X)
	ok(me.mode == "front" and me.blocks[1].dev < 0.1, "шикування на розстановці — одразу на місцях")
	_key(v, KEY_Z)
	for i in 20: v._process(0.1)
	ok(v.sim.t == 0.0, "час на розстановці стоїть")
	_key(v, KEY_ENTER)
	ok(not v.sim.phase.deploying, "Enter починає бій")
	var foe = v.sim.forms[1]
	v.set_process(false)
	_key(v, KEY_X)
	ok(me.mode == "front", "клавіша X перешиковує")
	_key(v, KEY_1)
	ok(v.hand.selected == [me], "клавіша 1 вибирає формацію")
	var p: Vector2 = v.lens.on_screen(me.c)
	_btn(v, MOUSE_BUTTON_LEFT, p, true)
	_btn(v, MOUSE_BUTTON_LEFT, p, false)
	ok(v.hand.selected == [me], "клік вибирає свою формацію")
	# клавіші, як у Total War
	_key(v, KEY_R)
	ok(me.hurry, "R вмикає біг")
	v.hand.order_at(Vector2(0, 80), false)
	ok(me.run, "з увімкненим бігом наказ виконують бігом")
	_key(v, KEY_R)
	ok(not me.hurry and not me.run, "R ще раз — хода")
	_key(v, KEY_F)
	ok(me.order == "attack" and me.close_in, "F — у рукопашну")
	_key(v, KEY_BACKSPACE)
	ok(me.order == "idle" and me.target == null, "Backspace — стій")
	_key(v, KEY_3, true)
	_key(v, KEY_ENTER)
	ok(v.hand.selected.is_empty(), "Enter знімає вибір")
	_key(v, KEY_3)
	ok(v.hand.selected == [me] and v.hand.group_of(me) == 3, "Ctrl+3 дає групу, 3 — вибирає")
	_key(v, KEY_P)
	var was: bool = v.paused
	_key(v, KEY_P)
	ok(was and not v.paused, "P — пауза")
	_key(v, KEY_C, true)
	ok(not me in v.hand.selected, "Ctrl+C вибирає лише кінноту")
	v.hand.groups = {}
	v.hand.selected = [me]
	var g: Vector2 = v.lens.on_screen(Vector2(40, 60))
	_btn(v, MOUSE_BUTTON_RIGHT, g, true)
	_btn(v, MOUSE_BUTTON_RIGHT, g, false)
	ok(me.order == "move" and me.dest.distance_to(Vector2(40, 60)) < 6.0, "права кнопка веде туди, куди клікнули")
	var q: Vector2 = v.lens.on_screen(foe.blocks[0].c)
	_btn(v, MOUSE_BUTTON_RIGHT, q, true, true)
	_btn(v, MOUSE_BUTTON_RIGHT, q, false)
	ok(me.order == "attack" and me.close_in, "подвійна права по ворогу — у рукопашну")
	var a: Vector2 = v.lens.on_screen(Vector2(-30, 70))
	var z: Vector2 = v.lens.on_screen(Vector2(30, 60))
	_btn(v, MOUSE_BUTTON_RIGHT, a, true)
	_btn(v, MOUSE_BUTTON_RIGHT, z, false)
	ok(me.order == "move" and me.dest_face.y < -0.9, "протягнута лінія ставить обличчям до ворога")
	var wide0: float = me.blocks[0].hw
	_btn(v, MOUSE_BUTTON_RIGHT, v.lens.on_screen(Vector2(-60, 70)), true)
	_btn(v, MOUSE_BUTTON_RIGHT, v.lens.on_screen(Vector2(60, 70)), false)
	ok(me.blocks[0].hw > wide0 * 1.15, "довша лінія — ширший стрій (%.0f → %.0f м)" % [wide0 * 2.0, me.blocks[0].hw * 2.0])
	var rk: int = me.ranks()
	_key(v, KEY_BRACKETLEFT)
	ok(me.ranks() > rk, "клавіша [ робить стрій глибшим")
	_key(v, KEY_H)
	ok(me.order == "hold", "клавіша H — стояти")
	for i in 60:
		v._process(0.05)
	m.start("breitenfeld", 0)
	v = m.view
	v.begin()
	v.set_process(false)
	var br = v.hand.my_forms()[0]
	var men0: int = br.men()
	v.hand.select_part(br.orig[3])
	ok(v.hand.parts.size() == 1 and br.blocks.size() == 8, "вибір частини ще нічого не ділить")
	_btn(v, MOUSE_BUTTON_RIGHT, v.lens.on_screen(Vector2(-140, 90)), true)
	_btn(v, MOUSE_BUTTON_RIGHT, v.lens.on_screen(Vector2(-140, 90)), false)
	var sq = v.hand.selected[0]
	ok(sq.parent == br and br.blocks.size() == 7 and sq.order == "move" and sq.men() + br.men() == men0, "наказ відокремлює частину, люди не губляться")
	for i in 400: v.sim.tick()      # спершу шикується, тоді йде
	v.fx.consume()
	ok(sq.c.distance_to(Vector2(-140, 90)) < 8.0, "загін іде сам, куди послали")
	ok(m.get_node("%Hud").panel.visible, "панель показує загін")
	_key(v, KEY_B)
	ok(br.blocks.size() == 8 and br.men() <= men0 and v.hand.selected == [br] and br.blocks == br.orig, "B вертає загін у стрій на своє місце")
	_key(v, KEY_B)
	ok(v.hand.selected.size() == 8 and v.sim.parts.children(br).size() == 7, "B ділить цілу формацію на загони")
	for i in 40: v._process(0.1)
	v.hand.select([br])
	_key(v, KEY_B)
	ok(br.blocks.size() + v.sim.parts.children(br).size() == 8, "зібрати всіх")
	_loners()
	m.start("stress", 1)
	v = m.view
	v.begin()
	v.set_process(false)
	var t0 := Time.get_ticks_usec()
	for i in 200:
		v._process(0.05)
	print("      стрес-тест, процесор: %.1f мс на тик з усією картинкою" % ((Time.get_ticks_usec() - t0) / 200000.0))
	m.to_menu()
	ok(m.view == null, "повернення в меню")


## Кіннота й піки, парні сутички, хода коней.
func _duel(kind: String, dir: Vector2) -> Array:
	seed(4 + dice - 7)
	Battle.BATTLES["_q"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": kind, "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}], "army1": [{"type": "gendarmes", "x": 0, "y": 90}, {"type": "gendarmes", "x": 280, "y": 280}]}
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_q")
	var f = s.forms[0]
	var c = s.forms[2]
	c.c = dir * 90.0
	c.face = -dir
	for b in c.blocks:
		b.face = c.face
		b.snap()
	f.auto = false; f.alert = false
	s.order_hold(f)
	s.order_attack(c, f, true)
	return [s, f, c]


func _horses() -> void:
	var lost := []
	var hit := []
	for d in [Vector2(0, -1), Vector2(0, 1)]:
		var q := _duel("battaglia", d)
		var s = q[0]
		var t0 := -1.0
		while s.t < 40.0 and (t0 < 0.0 or s.t < t0 + 4.0):
			s.tick()
			if t0 < 0.0 and q[2].engaged:
				t0 = s.t
		lost.append(int(q[2].losses.get("pike", 0)))      # алебарди з серця квадрата рубають з усіх боків, їх не рахуємо
		hit.append(q[1].n0 - q[1].men())
		if d.y < 0.0:
			for i in 200: s.tick()
			ok(not q[2].engaged and q[2].men() > 30, "кіннота, що налетіла на піки, сама відходить на розгін (лишилось %d)" % q[2].men())
	ok(lost[0] > lost[1] * 2 and lost[0] >= 8, "піки вбивають коней лише з чола: чоло −%d, тил −%d" % [lost[0], lost[1]])
	ok(hit[1] > hit[0] * 3, "у тил кіннота топче: чоло −%d, тил −%d" % [hit[0], hit[1]])
	# двоє в парі б'ють по черзі, а не в один тик
	Battle.BATTLES["_q"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "hills": [], "army0": [{"type": "arquebus", "x": 0, "y": 0}], "army1": [{"type": "arquebus", "x": 0, "y": 40}]}
	# одна сутичка надто випадкова: рахуємо чотири
	var full_n := 0
	var act_n := 0
	for sd in [4, 5, 6, 7]:
		seed(sd)
		var s2 = Battle.new()
		s2.ai_sides = [false, false]
		s2.setup("_q")
		s2.order_attack(s2.forms[0], s2.forms[1], true)
		s2.order_attack(s2.forms[1], s2.forms[0], true)
		while s2.t < 40.0 and not s2.forms[0].engaged: s2.tick()
		for i in 100: s2.tick()
		var seen := {}
		var pairs := {}
		for i in 100:
			s2.tick()
			for b in s2.crowd.glist:
				for k in b.n:
					if b.duel[k] >= 0:
						pairs[b.uid[k]] = int(pairs.get(b.uid[k], 0)) + 1
						if b.pk[k] == 3: seen[b.uid[k]] = true
		var full := pairs.keys().filter(func(u): return pairs[u] > 80)
		var act := full.filter(func(u): return seen.has(u))
		full_n += full.size()
		act_n += act.size()
	ok(full_n > 80 and act_n > full_n * 0.72, "у парах справді б'ються: %d з %d" % [act_n, full_n])
	# лава стає клином: коні не ковзають боком
	var q3 := _duel("arquebus", Vector2(0, -1))
	var g = q3[0].forms[1]
	for i in 20: q3[0].tick()
	g.set_mode("wedge")
	var side := 0
	var all := 0
	for i in 100:
		q3[0].tick()
		var b = g.blocks[0]
		for k in b.n:
			var v: Vector2 = (b.pos[k] - b.prev[k]) / 0.05
			if v.length() > 1.6:
				all += 1
				if absf(wrapf(v.angle() - b.st[k].x, -PI, PI)) > 0.8: side += 1
	ok(all > 200 and side < all * 0.15, "коні йдуть туди, куди дивляться: боком %d%%" % (100 * side / maxi(1, all)))


## Обхід перешкод, дисципліна, нідерландці й приплив.
func _routes() -> void:
	for q in [["breitenfeld", 0, Vector2(-10, 90), Vector2(0, -90), "село"], ["marignano", 0, Vector2(-135, 75), Vector2(-135, -60), "село Мариньяно"], ["pavia", 2, Vector2(-95, 85), Vector2(-95, -60), "гай"]]:
		seed(2 + dice - 7)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup(q[0])
		for g in s.forms:
			g.auto = false
			g.alert = false
			if g.side == 1:          # тут перевіряємо дорогу, а не сутичку: піки ворога сягали місця, куди йде бригада
				g.c.y = -270.0
				g.dest = g.c
				for b in g.blocks: b.snap()
		var f = s.forms[q[1]]
		f.c = q[2]
		for b in f.blocks: b.snap()
		s.order_move(f, q[3])
		var bad_t := 0.0
		while s.t < 150.0 and f.order == "move" and not s.done:
			s.tick()
			if s.rough(f.c) > 0.3 or s.in_forest(f.c): bad_t += 0.05
		ok(bad_t < 1.0 and f.c.distance_to(q[3]) < 6.0, "%s обходить: %s (%.1f с у ньому, за %.0f с)" % [f.name, q[4], bad_t, s.t])
	# навпростець, коли перешкод нема; у саме село — теж іде
	seed(2 + dice - 7)
	var v = Battle.new()
	v.ai_sides = [false, false]
	v.setup("breitenfeld")
	for g in v.forms: g.auto = false; g.alert = false
	var m = v.forms[0]
	v.order_move(m, m.c + Vector2(0, -20))
	v.tick()
	ok(m.route.is_empty(), "у чистому полі йде навпростець")
	v.order_move(m, Vector2.ZERO)
	while v.t < 120.0 and m.order == "move": v.tick()
	ok(m.c.length() < 6.0, "наказ зайняти село виконує")
	# дисципліна: той самий загін, різний вишкіл
	var took := []
	for d in [0.4, 0.9]:
		seed(3 + dice - 7)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("nieuwpoort")
		for g in s.forms: g.auto = false; g.alert = false
		var f = s.forms[0]
		f.disc = d
		s.order_hold(f)
		for i in 40: s.tick()
		f.set_mode("line")
		var t0: float = s.t
		while f.lag() > 1.5 and s.t < t0 + 60.0: s.tick()
		var a: float = s.t - t0
		for b in f.blocks: b.shake = 0.6
		t0 = s.t
		while f.blocks[0].shake > 0.2 and s.t < t0 + 60.0: s.tick()
		took.append([a, s.t - t0])
	ok(took[0][0] > took[1][0] * 1.2 and took[0][1] > took[1][1] * 1.5, "дисципліна: подвоюють ряди за %.1f і %.1f с, збираються за %.1f і %.1f с" % [took[0][0], took[1][0], took[0][1], took[1][1]])
	# приплив
	seed(3 + dice - 7)
	var n = Battle.new()
	n.ai_sides = [false, false]
	n.setup("nieuwpoort")
	for g in n.forms: g.auto = false; g.alert = false
	var w = n.forms[0]
	w.c = Vector2(-160, 100)
	for b in w.blocks: b.snap()
	n.order_hold(w)
	var x0: float = n.route.sea_x()
	n.t = 400.0
	for i in 100: n.tick()
	ok(n.route.sea_x() > x0 + 60.0 and w.c.x > n.route.sea_x(), "приплив забирає пляж, загін відходить від води (вода %.0f, загін %.0f)" % [n.route.sea_x(), w.c.x])


## Увесь шлях гравця: меню → бій → «Спочатку» → меню.
func _menu_path() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.get_node("%Menu").play.emit("rocroi", 0)
	await get_tree().process_frame
	ok(m.view != null and m.get_node("%Hud").visible and not m.get_node("%Menu").visible, "з меню — одразу в бій")
	m.view.begin()
	for i in 5:
		await get_tree().process_frame
	m.get_node("%Hud").again.emit()
	await get_tree().process_frame
	ok(m.view.sim.phase.deploying and m.view.sim.key == "rocroi", "«Спочатку» — та сама битва з розстановки")
	m.to_menu()
	ok(m.get_node("%Menu").visible, "повернення з бою в меню")
	m.queue_free()


## Групи гравця: спільна картка, головний — найчисельніший, за рівної сили — досвідченіший, або кого обрав гравець.
func _squads() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.start("rocroi", 0)
	m.view.begin()
	await get_tree().process_frame
	var v = m.view
	v.set_process(false)
	var hud = m.get_node("%Hud")
	var mine: Array = v.hand.my_forms()
	mine[2].xp = 3
	v.hand.select([mine[1], mine[2], mine[5]])
	_key(v, KEY_G)
	ok(v.hand.squad_of(mine[1]) == 2 and v.hand.squad(2).size() == 3, "група бере номер картки першого з загонів")
	ok(v.hand.squad(2)[0] == mine[2], "за майже рівної сили головний — досвідченіший")
	hud.refresh()
	var c = hud._squads.get(2)
	ok(c != null and c.visible and c.form == mine[2] and c.get_node("%Parts").get_child_count() == 2, "картка групи: головний і дві малі")
	ok(not hud._cards[1].visible and not hud._cards[2].visible and hud._cards[0].visible, "свої картки в згрупованих сховано")
	v.hand.lead[2] = mine[5]
	ok(v.hand.squad(2)[0] == mine[5], "головного можна обрати самому")
	v.hand.select([])
	_key(v, KEY_2)
	ok(v.hand.selected.size() == 3, "цифра вибирає всю групу")
	_key(v, KEY_G)
	hud.refresh()
	ok(v.hand.squad_of(mine[1]) == 0 and hud._cards[1].visible and hud._squads.is_empty(), "G ще раз — розпустити, картки вернулись")
	# рукав іде в групу до кінноти, а терція лишається на своїй картці
	v.hand.select([mine[5]])
	v.hand.select_part(mine[0].orig[1], true)
	_key(v, KEY_G)
	hud.refresh()
	var g = mine[0].orig[1].f
	ok(g.parent == mine[0] and v.hand.squad_of(g) > 0 and hud._cards[0].visible and not g in v.hand.whole(mine[0]), "рукав у групі, а його полк — на своїй картці")
	var k: int = v.hand.squad_of(g)
	g.gone = true
	hud.refresh()
	ok(v.hand.squad_of(mine[5]) == 0 and hud._cards[5].visible and not hud._squads.has(k), "лишився один — групи нема")
	m.queue_free()


## Мишею глибину міняє кожен: цілий стрій, порожній квадрат, клин і відокремлені загони. Лише їжак — завжди квадрат.
func _depth() -> void:
	for key in ["rocroi", "marignano", "lutzen", "cerignola"]:
		for split in [false, true]:
			var s = Battle.new()
			s.setup(key)
			for f in s.forms.duplicate():
				if f.is_gen or f.is_guns():
					continue
				if split:
					for b in f.blocks.slice(1): s.cmd("split_part", [b])
				var bad: Array = []
				for md in f.def["modes"]:
					f.set_mode(md)
					var l: Vector2 = f.wide_limits()
					s.cmd("order_wide", [f, 1.0])
					var usual: Vector2i = f.grid(f.wide)
					s.cmd("order_wide", [f, l.x])
					var deep: Vector2i = f.grid(f.wide)
					s.cmd("order_wide", [f, l.y])
					var thin: Vector2i = f.grid(f.wide)
					if f.spots(f.shape()).size() != f.men():
						bad.append("%s: крапок не стільки, як людей" % md)
					if md == "hedgehog":
						if deep != thin: bad.append(md)
					elif deep.y < usual.y or deep.x > usual.x or thin.x <= deep.x * 1.3 or thin.y >= deep.y:
						bad.append("%s %s %s %s" % [md, deep, usual, thin])
				ok(bad.is_empty(), "%s, %s%s: від глибокого до тонкого %s" % [key, f.name, " (сам)" if split else "", bad])
			s.close()


## Силует на картці: прозоре тло дає овал під фігурою, непрозоре — звичайна картинка.
func _card_figures() -> void:
	var Look = load("res://scripts/ui/skin.gd")
	var res: Array = []
	for w in [300, 900]:
		var im := Image.create(1800, 1180, false, Image.FORMAT_RGBA8)
		im.fill_rect(Rect2i(900 - w / 2, 60, w, 1120), Color.BLACK)
		res.append(Look.figure(ImageTexture.create_from_image(im)))
	ok(not res[0].is_empty() and absf(res[0]["c"].x - 0.5) < 0.02, "силует упізнано, овал посередині")
	ok(res[1]["r"].x > res[0]["r"].x * 1.5, "ширша фігура — ширший овал (%.2f проти %.2f)" % [res[1]["r"].x, res[0]["r"].x])
	var full := Image.create(208, 164, false, Image.FORMAT_RGBA8)
	full.fill(Color.BROWN)
	ok(Look.figure(ImageTexture.create_from_image(full)).is_empty(), "картинка без прозорого тла лишається картинкою")


## Модель із Nomad: GLB у теці — і вона в грі. Пурпур стає кольором загону, решта лишає свій колір, здалеку простішає.
func _own_models() -> void:
	var Own = load("res://scripts/view/own_model.gd")
	var Sculpt = load("res://scripts/view/soldier_mesh.gd")
	ok(FileAccess.file_exists("res://models/mannequin.glb"), "манекен на місці")
	DirAccess.make_dir_recursive_absolute("user://models_test")
	beret("user://models_test/head_landsknecht.glb")
	Own.dir = "user://models_test/"
	Own.forget()
	var m: Dictionary = Own.points("head_landsknecht")
	ok(not m.is_empty() and m["c"].size() > 100, "GLB прочитано")
	ok(Array(m["c"]).any(func(c): return c.a > 0.9) and Array(m["c"]).any(func(c): return c.a == 0.0 and c.g > 0.9), "пурпур — колір загону, біле перо — біле")
	var plain: ArrayMesh = Sculpt.make("pike", 0)
	var mine: ArrayMesh = Sculpt.make("pike", 0, "landsknecht")
	ok(mine != plain and Sculpt.make("pike", 0, "tercio") == plain, "берет лише в ландскнехтів")
	var top: float = mine.get_aabb().end.y
	ok(top > 1.8 and top < 2.2, "сидить на голові (верх %.2f м)" % top)
	var near: int = Own.fit(m, 900).size() / 3
	var far: int = Own.fit(m, 40).size() / 3
	ok(near <= 900 and far < near / 3, "здалеку простіший: %d → %d трикутників" % [near, far])
	# ціла фігура: гра ріже її на десять кісток, руки опускає, ліве лишає лівим
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://models/mannequin.glb"), ProjectSettings.globalize_path("user://models_test/body_swordish.glb"))
	Own.forget()
	var body: Array = Sculpt.make("sword", 0, "swordish").surface_get_arrays(0)
	var box := {}
	for i in body[Mesh.ARRAY_VERTEX].size():
		var bn := int(body[Mesh.ARRAY_TEX_UV][i].x)
		if int(body[Mesh.ARRAY_TEX_UV2][i].x * 0.5 + 0.01) == 8:
			box[bn] = (box[bn] as AABB).expand(body[Mesh.ARRAY_VERTEX][i]) if box.has(bn) else AABB(body[Mesh.ARRAY_VERTEX][i], Vector3.ZERO)
	ok(box.size() == 9 and not box.has(Sculpt.HEAD), "фігуру розрізано: тулуб, чотири шматки ніг і чотири рук (є %s)" % [box.keys()])
	for bn in [Sculpt.LUP, Sculpt.RUP, Sculpt.LFORE, Sculpt.RFORE]:
		var a: AABB = box.get(bn, AABB())
		ok(absf(a.get_center().x) < 0.04 and a.position.y < -0.25 and a.end.y < 0.12 and a.size.x < 0.26, "рука %d висить донизу від свого суглоба: %s" % [bn, a])
	ok(box.has(Sculpt.LSHIN) and box[Sculpt.LSHIN].end.x < 0.05 and box[Sculpt.RSHIN].position.x > -0.05, "ліва нога лишилась ліворуч")
	Own.dir = Own.DIR
	Own.forget()
	for k in Sculpt._cache.keys():
		if k.ends_with("landsknecht") or k.ends_with("swordish"): Sculpt._cache.erase(k)


## Пробний берет: пурпурова сплющена куля й біле перо — таким його віддав би Nomad.
static func beret(path: String) -> void:
	var s = load("res://scripts/view/soldier_mesh.gd").new()
	s.brush(1, Color(1, 0, 1))
	s.ball(Vector3(0, 1.80, 0.01), Vector3(0.21, 0.065, 0.20), 40, 24)
	s.brush(1, Color(1, 1, 1))
	s.ball(Vector3(0.12, 1.88, -0.10), Vector3(0.035, 0.05, 0.20), 16, 10)
	var arr: Array = s.commit().surface_get_arrays(0)
	for i in arr[Mesh.ARRAY_COLOR].size():
		var c: Color = arr[Mesh.ARRAY_COLOR][i]
		arr[Mesh.ARRAY_COLOR][i] = Color(c.r, c.g, c.b).srgb_to_linear()
	var bare := []
	bare.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]: bare[k] = arr[k]
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare)
	var root := Node3D.new()
	var q := MeshInstance3D.new()
	q.mesh = me
	root.add_child(q)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_scene(root, st)
	doc.write_to_filesystem(st, path)
	root.free()


const Cavalry := preload("res://tests/cavalry.gd")

## Скарги гравця: «чарджу не видно» і «кіннота проходить крізь загони».
func _cavalry() -> void:
	for foe in ["arquebus", "tercio", "landsknecht", "battaglia", "gendarmes"]:
		var a := Cavalry.run("атака", foe, "бік")
		ok(a["charge"] and a["v"] > 10.5, "%s, бік: права кнопка веде в чардж галопом (%.1f м/с)" % [foe, a["v"]])
		ok(a["idle0"] < 15 and a["idle1"] < 35, "%s: вершники не стоять без діла (%d%%, %d%%)" % [foe, a["idle0"], a["idle1"]])
		var m := Cavalry.run("марш крізь", foe, "бік")
		ok(m["through"] < 25 and m["eng"] > 3.0, "%s: крізь стрій не проїхати (наскрізь %d%%, у рукопашній %.0f с)" % [foe, m["through"], m["eng"]])
	var f := Cavalry.run("атака", "tercio", "чоло")
	ok(f["own"] > f["foe"], "у чоло на піки чардж і далі самогубство (коні −%d, піки −%d)" % [f["own"], f["foe"]])


func _staff_men() -> void:
	var still := func(s): for x in s.forms: x.auto = false; x.alert = false
	var s = duel({"type": "tercio", "x": 0, "y": 100}, {"type": "battaglia", "x": 0, "y": 100}, 3.0, still)
	var f = s.forms[0]
	ok(s.crew.staff.filter(func(q): return q.f == f).size() == 13, "у терції капітан і барабанщик при піках та при кожному рукаві, і три прапороносці")
	var en = f.orig[0].crew["flag"]
	var mf: float = f.morale
	s.combat._kill(en, 0, "shot", 1.0, null)
	s.tick()
	ok(en.n == 0 and f.morale < mf - 1.5, "прапор упав — страшно всім")
	for i in 130:
		s.tick()
	ok(en.n == 1, "прапор підхопив інший")
	var cap = f.orig[0].crew["captain"]
	ok(cap.pos[0].distance_to(f.orig[0].c) < f.orig[0].hd + 5.0 and (cap.pos[0] - f.orig[0].c).dot(f.face) > f.orig[0].hd, "капітан стоїть перед строєм")
	var d0: float = f.drill(1.0)
	s.combat._kill(f.orig[0].crew["music"], 0, "shot", 1.0, null)
	s.tick()
	ok(f.drill(1.0) < d0, "барабан замовк — перешиковуються повільніше")
	for i in 400:
		s.tick()
	ok(f.orig[0].crew["music"].n == 1 and f.drill(1.0) >= d0 - 0.001, "за чверть хвилини барабан підібрали")
	var m0: float = f.morale
	s.combat._kill(cap, 0, "shot", 1.0, null)
	s.tick()
	ok(f.morale < m0 - 5.0, "капітан упав — удар по духу")
	var g = s.parts.split_part(f.orig[1])
	s.tick()
	ok(f.orig[1].crew["captain"].f == g, "рукав пішов — його капітан пішов із ним")
	ok(f.men() == f.n0, "капітани й музика не рахуються в силі загону")
	for k in Battle.FORMS["_staff"]:
		if not k.begins_with("_"):
			ok(Battle.FORMS["_staff"][k]["note"] != "", "культура %s має свою рису" % k)
	for k in Battle.BATTLES:
		if k.begins_with("_"):
			continue
		var b: Dictionary = Battle.BATTLES[k]
		if b.get("tab") != "lesson":          # навчання відкриває своя кнопка
			ok(Battle.BATTLES["_tabs"].any(func(q): return q[0] == b.get("tab", "")), "%s: є у вкладці" % k)


## Ніхто не ходить задом; рукави перебігають за піки врозсип, а не їдуть квадратом; капітани не відстають на розстановці.
func _walking() -> void:
	for ty in ["tercio", "brigade", "arquebus"]:
		for away in [Vector2(0, 25), Vector2(25, 0), Vector2(0, 60)]:
			seed(3 + dice - 7)
			var s = duel({"type": ty, "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}, 0.5)
			var f = s.forms[0]
			f.auto = false; f.alert = false
			s.order_move(f, f.c + away, f.face)
			var steps := 0
			var wrong := 0
			for i in 500:
				s.tick()
				for b in f.blocks:
					for k in range(0, b.n, 3):
						var v: Vector2 = (b.pos[k] - b.prev[k]) / 0.05
						if v.length() > 0.8:
							steps += 1
							wrong += int(absf(wrapf(v.angle() - b.st[k].x, -PI, PI)) > 0.9)
			ok(steps > 0 and wrong < steps * 0.12 and f.c.distance_to(f.dest) < 1.5 and f.face.dot(Vector2(0, -1)) > 0.99, "%s на %s: ідуть лицем уперед, стали фронтом (не так %d%% кроків)" % [ty, away, 100 * wrong / maxi(1, steps)])
	seed(3 + dice - 7)
	var q = duel({"type": "brigade", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 150}, 0.5)
	var g = q.forms[0]
	g.set_mode("salvo")
	for b in g.blocks: b.snap()
	g.auto = true
	q.order_attack(q.forms.filter(func(o): return o.side == 1)[0], g, true)
	var ran := false
	var through := 0
	for i in 170:
		q.tick()
		for b in g.blocks:
			ran = ran or b.loose
	for b in g.blocks:
		through += int(b.loose)
	ok(ran and through == 0 and g.mode == "battle", "бригада в сальві побачила коней: рукави перебігли до пік врозсип і вже стоять")


## Загін іде крізь загін: люди розминаються, а не зливаються. Утікачі розхитують резерв, крізь який біжать.
func _crowded() -> void:
	seed(3 + dice - 7)
	var s = duel({"type": "landsknecht", "x": 0, "y": 0}, {"type": "arquebus", "x": -270, "y": 280}, 0.5)
	var f = s.forms[0]
	var g = s.forms[1]
	g.c = f.c + Vector2(0, 45)
	g.face = f.face
	for b in g.blocks:
		b.snap()
	s.order_move(f, f.c + Vector2(0, 90), f.face)
	var stuck := 0
	var men := 0
	for i in 900:
		s.tick()
		if i % 10:
			continue
		for b in f.blocks:
			for k in range(0, b.n, 4):
				men += 1
				for x in g.blocks:
					for m in x.n:
						stuck += int(b.pos[k].distance_squared_to(x.pos[m]) < 0.12)
	ok(f.c.distance_to(f.dest) < 2.0 and stuck < men * 0.004, "загін пройшов крізь загін, люди розминались (злиплих %d на %d)" % [stuck, men])
	var r = duel({"type": "landsknecht", "x": 0, "y": 0}, {"type": "gendarmes", "x": -270, "y": 280}, 0.5)
	var h = r.forms[1]
	h.c = r.forms[0].c + Vector2(0, 45)
	h.face = r.forms[0].face
	for b in h.blocks:
		b.snap()
	r.combat.rout(r.forms[0])
	var low := 1.0
	for i in 300:
		r.tick()
		low = minf(low, h.cohesion())
	ok(low < 0.8, "утікачі розхитали резерв: лад до %.2f" % low)


## Паніка, втеча й радість: тікають від ворога, а не крізь нього; ламається хвилею; переможці кричать, запальні женуться.
func _mood_men() -> void:
	# ворог у тилу: тікати до свого краю — означало б просто на нього
	var s = duel({"type": "landsknecht", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": -45}, 0.5)
	var f = s.forms[0]
	var foe = s.forms[2]
	foe.c = f.c + Vector2(0, 45)
	for b in foe.blocks:
		b.snap()
	var d0: float = f.blocks[0].c.distance_to(foe.c)
	s.combat.rout(f)
	var ran: Array = []
	for i in 60:
		s.tick()
		if i in [10, 30, 59]:
			var k := 0
			for b in f.blocks:
				for m in b.n:
					k += int(b.vel[m].length() > 1.5)
			ran.append(float(k) / maxi(1, f.men()))
	for i in 140:
		s.tick()
	ok(f.blocks[0].c.distance_to(foe.c) > d0 + 15.0, "оточені тікають від ворога, а не крізь нього (%.0f → %.0f м)" % [d0, f.blocks[0].c.distance_to(foe.c)])
	ok(ran[0] < 0.5 and ran[1] > ran[0] and ran[2] > 0.7, "паніка котиться строєм: за пів секунди біжать %d%%, за півтори %d%%, за три %d%%" % [ran[0] * 100, ran[1] * 100, ran[2] * 100])
	var q = duel({"type": "landsknecht", "x": 0, "y": 0}, {"type": bare(), "x": 0, "y": 0}, 0.5)
	var w = q.forms[2]
	w.c = q.forms[0].c + Vector2(0, -34)
	for b in w.blocks:
		b.snap()
	q.order_attack(w, q.forms[0], true)
	for i in 100:
		q.tick()
	q.combat.rout(q.forms[0])
	var cheer := {}
	var hunt := {}
	var far := 0.0
	for i in 200:
		q.tick()
		for b in w.blocks:
			for m in b.n:
				if b.pk[m] == 13:
					cheer[b.uid[m]] = true
				elif b.pk[m] == 14:
					hunt[b.uid[m]] = true
	for i in 260:
		q.tick()
	for b in w.blocks:
		far = maxf(far, b.dev)
	ok(cheer.size() > w.men() * 0.3, "переможці радіють (%d із %d)" % [cheer.size(), w.men()])
	ok(hunt.size() > 5 and hunt.size() < w.men() * 0.25 and far < 1.5, "запальні погнались (%d) і вернулись у стрій" % hunt.size())


## Вага, згуртованість, збір після бою, прорив, вершник без коня.
func _weight() -> void:
	var horse := {"type": "gendarmes", "x": 0, "y": 90}
	# аркебузири в полі розсипаються ще до удару; камарада й свої піки поруч — ні
	var open = duel({"type": "arquebus", "x": 0, "y": 0}, horse, 0.5, func(q): q.forms[0].skirmish = false; q.forms[0].fire = false; q.forms[0].stance = "hold"; q.order_attack(q.forms[2], q.forms[0], true))
	var before := false
	for i in 400:
		open.tick()
		if open.forms[0].blocks[0].scat_n > 0 and not open.forms[0].engaged and open.forms[0].men() > open.forms[0].n0 * 0.9: before = true
	ok(before, "аркебузири в полі розсипаються перед кіннотою ще до удару")
	var firm = duel({"type": "arquebus", "x": 0, "y": 0}, horse, 0.5, func(q): q.forms[0].skirmish = false; q.forms[0].fire = false; q.forms[0].blocks[0].coh0 = 0.95; q.forms[0].blocks[0].coh = 0.95; q.order_attack(q.forms[2], q.forms[0], true))
	var early := false
	for i in 400:
		firm.tick()
		if firm.forms[0].blocks[0].scat_n > 0 and not firm.forms[0].engaged: early = true
	ok(not early, "згуртовані стрільці стоять до самого удару")
	# дух упав: в атаку не йдуть, але стоять
	var s = duel({"type": "battaglia", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": 75}, 0.5, func(q): q.forms[2].stance = "hold"; q.forms[2].order = "hold"; q.order_attack(q.forms[0], q.forms[2], true))
	var f = s.forms[0]
	f.morale = f.morale0 * 0.2
	var at: Vector2 = f.c
	for i in 60: s.tick()
	ok(f.balk and f.active() and f.c.distance_to(at) < 6.0, "загін без духу в атаку не йде, але стоїть (%.1f м)" % f.c.distance_to(at))
	s.order_move(f, f.c + (f.c - s.forms[2].c).normalized() * 40.0)
	for i in 180: s.tick()
	ok(not f.balk and f.c.distance_to(at) > 3.0, "відійти такий загін може")
	# зімкнений чардж дужчий за розсипаний
	var c = duel({"type": "tercio", "x": 0, "y": -120}, horse, 0.5)
	var g = c.forms[2]
	var tight: float = c.steady.formed(g)
	for i in g.blocks[0].n: g.blocks[0].pos[i] += Vector2(randf_range(-12, 12), randf_range(-12, 12))
	ok(tight > 0.8 and c.steady.formed(g) < tight - 0.2, "зімкнений чардж дужчий за розсипаний (%.2f проти %.2f)" % [tight, c.steady.formed(g)])
	# вершник без коня встає, б'ється й вертається в сідло
	var h = duel({"type": "colunela", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 60}, 0.5, func(q): q.order_attack(q.forms[2], q.forms[0], true))
	var up := 0
	var hits := 0
	for i in 700:
		h.tick()
		for e in h.events:
			if e["k"] == "dead" and e["who"][3] == 8: up += 1
		h.events.clear()
		var a = h.forms[2].get_meta("afoot")
		for k in a.n:
			if a.pk[k] == 3: hits += 1
	ok(up > 1 and hits > 0, "вершники без коней устають (%d) і рубаються пішки" % up)
	var cav = h.forms[2]
	h.afoot._drop_afoot(cav.get_meta("afoot"), 0) if cav.get_meta("afoot").n > 0 else null
	var n0: int = cav.men()
	if n0 < cav.n0 and n0 > 3:
		h.afoot._unhorse(cav.blocks[0], 0, "blade", Vector3.ZERO)
		var a2 = cav.get_meta("afoot")
		if a2.n > 0:
			h.afoot._remount(cav, a2, a2.n - 1)
			ok(cav.men() == n0 + 1, "спіймав коня — знову в строю")
			for i in 40: h.tick()
	# після бою загін збирається там, де люди
	var r = duel({"type": "battaglia", "x": 0, "y": 0}, {"type": "arquebus", "x": 0, "y": 250}, 0.5)
	var b = r.forms[0].blocks[0]
	for i in b.n: b.pos[i] += Vector2(randf_range(-14, 14), randf_range(-14, 14))
	r.forms[0].fought = true
	var a0: float = r.steady._away(b)
	for i in 240: r.tick()
	ok(a0 > 6.0 and r.steady._away(b) < 1.5, "розсипаний загін збирається за 12 с (%.1f → %.1f м)" % [a0, r.steady._away(b)])


## Дружній вогонь: без наказу своїх бережуть, за наказом б'ють і в гущу — і влучають у своїх.
## Ворог поруч без наказу: гармати рубають і вертаються; «тримати місце» — стоять; на піки в чоло не лізуть.
func _near_attack() -> void:
	var res := {}
	for q in [["полководець", "general", "battery", 14, false], ["кіннота", "gendarmes", "arquebus", 18, false], ["тримає місце", "gendarmes", "battery", 14, true], ["піки", "gendarmes", bare(), 26, false], ["піхота", bare(), "arquebus", 14, false]]:
		seed(5 + dice - 7)
		var s = Battle.new()
		s.ai_sides = [false, false]
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": q[1], "x": 0, "y": 0}, {"type": bare(), "x": -250, "y": 200}], "army1": [{"type": q[2], "x": 0, "y": 40}, {"type": bare(), "x": 280, "y": 280}]}
		s.setup("_t")
		var a = s.forms[0]
		var o = s.forms[2]
		o.fire = false
		o.skirmish = false
		o.auto = false; o.alert = false
		a.c = o.c + (a.c - o.c).normalized() * (a.blocks[0].hd + o.blocks[0].hd + q[3] * 0.6)
		a.dest = a.c
		for b in a.blocks: b.snap()
		if q[4]: s.order_hold(a)
		var hit := false
		while s.t < 25.0:
			s.tick()
			s.events.clear()
			hit = hit or a.order == "attack"
		res[q[0]] = hit
	ok(res["полководець"] and res["кіннота"] and res["піхота"] and not res["тримає місце"] and not res["піки"], "ворог поруч без наказу, хто вдарив: %s" % res)


## Прапор лежить, поруч чужі, своїх нема — забрали: дух падає, підсумок про це знає.
func _colors() -> void:
	var s = duel({"type": "tercio", "x": 0, "y": 100}, {"type": "battaglia", "x": 0, "y": 100}, 1.0, func(q): for x in q.forms: x.auto = false; x.alert = false; x.fire = false)
	var f = s.forms[0]
	var e = s.forms[2]
	var en = f.colors[2]
	s.combat._kill(en, 0, "shot", 1.0, null)
	s.tick()
	ok(f.colors.size() == 3 and en.flag_s == 1, "у терції три прапори, один упав і лежить")
	en.flag_p = e.blocks[0].pos[5]
	var m0: float = f.morale
	for i in 60: s.tick()
	ok(en.flag_s == 2 and f.colors_left() == 2 and e.colors_won == 1 and f.morale < m0 - 4.0, "над прапором чужі — забрали, дух упав на %.0f" % (m0 - f.morale))
	ok(s.crew.flags_of(0)[1] == 1 and s.summary()["sides"][0]["flags"][1] == 1, "підсумок рахує втрачені прапори")


## Рукаву показали на частину терції — б'є саме її, хоч інші ближче (скарга гравця).
func _mark_part() -> void:
	var s = duel({"type": "tercio", "x": 0, "y": 45}, {"type": "tercio", "x": 0, "y": 45}, 0.5, func(q): for x in q.forms: x.auto = false; x.alert = false; x.skirmish = false; x.order = "hold")
	var a = s.forms[0]
	var e = s.forms[2]
	e.fire = false
	for b in a.blocks: b.fire_t = 0.5
	var sl = a.blocks.filter(func(x): return x.role == "shot")[0]
	for aim in e.blocks.filter(func(x): return x.role == "shot" and s.fire.mark_gap(sl, x) < 30.0).slice(0, 3):
		s.fire.mark_foe(sl, aim)
		var got := {}
		for i in 500:
			s.tick()
			s.events.clear()
			if sl.target != null and sl.last_fire > s.t - 0.06: got[sl.target.id] = true
		ok(got.keys() == [aim.id], "показали на «%s» — б'ють лише її: %s" % [aim.id, got.keys()])
	var last = sl.mark
	for i in last.n: last.pos[i] = last.pos[i]
	last.n = 0
	s.fire.keep_mark(sl)
	ok(sl.mark != null and sl.mark != last and sl.mark.f == e, "вказану частину вибили — б'ють сусідню з того ж загону")


func _click(v, p: Vector2, btn: int, mods := {}, to = null) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = btn
		e.pressed = down
		e.position = p if down or to == null else to
		for k in mods: e.set(k, mods[k])
		v.hand._unhandled_input(e)
		if down and to != null:
			var mv := InputEventMouseMotion.new()
			mv.position = to
			v.hand._unhandled_input(mv)


## Миша, як у Total War: Ctrl і Shift додають (на Mac Ctrl+клік — це права кнопка), Alt несе вибраних строєм, рукав із картки б'є вказаного ворога, лишаючись у строю.
func _mouse() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	Battle.BATTLES["_t"] = {"name": "", "desc": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": "tercio", "x": -20, "y": 40}, {"type": "arquebus", "x": 45, "y": 40}], "army1": [{"type": "battaglia", "x": -20, "y": 45}, {"type": "arquebus", "x": 60, "y": 70}]}
	m.start("_t", 0)
	var v = m.view
	v.begin()
	await get_tree().process_frame
	await get_tree().process_frame
	var a = v.sim.forms[0]
	var b = v.sim.forms[1]
	var pa: Vector2 = v.lens.on_screen(a.c)
	var pb: Vector2 = v.lens.on_screen(b.c)
	var got: Array = []
	for q in [[1, {"shift_pressed": true}], [1, {"ctrl_pressed": true}], [2, {"ctrl_pressed": true}], [1, {"meta_pressed": true}]]:
		_click(v, pa, 1)
		_click(v, pb, q[0], q[1])
		got.append(v.hand.selected.size())
	ok(got == [2, 2, 2, 2] and a.order != "move", "клік із Shift, Ctrl, Ctrl на Mac і Cmd додає загін: %s" % [got])
	var hud = m.get_node("%Hud")
	v.hand.select([a])
	hud.card_click(hud._cards[1], true, false)
	ok(v.hand.selected.size() == 2, "Ctrl по картці додає загін")
	# картка: велика — лише піки, подвійний клік — уся формація, вкладка — разом із відокремленими
	var e1 := InputEventMouseButton.new()
	e1.button_index = 1
	e1.pressed = true
	v.hand.select([])
	hud._cards[0].get_node("%Main").gui_input.emit(e1)
	ok(v.hand.parts == [a.orig[0]] and v.hand.selected.is_empty(), "велика картка вибирає лише піки")
	e1.double_click = true
	hud._cards[0].get_node("%Main").gui_input.emit(e1)
	ok(v.hand.selected == [a] and v.hand.parts.is_empty(), "подвійний клік вибирає всю формацію")
	var part = v.sim.parts.split_part(a.orig[2])
	v.hand.select([])
	e1.double_click = false
	hud._cards[0].get_node("%Tab").gui_input.emit(e1)
	ok(v.hand.selected.size() == 2 and part in v.hand.selected and a in v.hand.selected, "вкладка вибирає формацію разом із відокремленим рукавом")
	v.sim.parts.rejoin(part)
	v.hand.select([])
	hud.card_click(hud._cards[0], false, false)
	hud.card_click(hud._cards[1], false, true)
	ok(v.hand.selected.size() == 2, "Shift по картках вибирає від і до")
	# ручна група зветься за складом, а сам загін — своєю історичною назвою
	var title := func(list: Array) -> String: return hud.GroupCard.title_of(list.map(func(q): return {"type": "battaglia" if q[0] == "gascons" else q[0], "unit": q[0], "is_gen": q[0] == "general", "orig": q[1].map(func(x): return {"role": x})}))
	var kinds := []
	for q in [[["part", ["musket"]], ["part", ["musket"]]], [["part", ["pike"]], ["part", ["pike"]]], [["part", ["pike"]], ["part", ["musket"]]], [["tercio", ["pike", "shot"]], ["tercio", ["pike", "shot"]]], [["tercio", ["pike", "shot"]], ["arquebus", ["shot"]]], [["gascons", ["pike", "shot"]], ["gascons", ["pike", "shot"]]]]:
		kinds.append(title.call(q))
	ok(kinds == ["Мушкетери", "Пікінери", "Піхотний полк", "Терції", "Піхотний полк", "Гасконці"], "назва групи за складом: %s" % [kinds])
	var gap: Vector2 = b.c - a.c
	_click(v, pa, 1, {"alt_pressed": true}, pa + Vector2(60, -40))
	ok(a.order == "move" and b.order == "move" and (b.dest - a.dest).distance_to(gap) < 0.5 and a.dest.distance_to(a.c) > 3.0, "Alt: стрій перенесли, відстані ті самі")
	v.sim.order_hold(a)
	v.sim.order_hold(b)
	# рукав
	var foe = v.sim.forms[3]
	foe.fire = false
	v.sim.ai_sides = [false, false]
	foe.auto = false; foe.alert = false
	foe.c = a.c + a.face * 95.0 + a.right() * 40.0
	foe.dest = foe.c
	for x in foe.blocks:
		x.c = foe.c
		x.snap()
	var sl = a.blocks.filter(func(x): return x.role == "shot")[1]
	v.hand.select_part(sl)
	v.hand.order_at(foe.c, false)
	ok(sl.f == a and a.blocks.size() == 5 and sl.mark == foe.blocks[0] and a.order == "hold", "рукаву вказали ціль: він у строю, формація тримає місце")
	for i in 600:
		v.sim.tick()
		v.sim.events.clear()
	ok(sl.last_fire > 0.0 and sl.target != null and sl.target.f == foe, "рукав стріляє саме у вказаного ворога")
	# далека ціль: піки пішли, рукави теж ідуть, а не стоять (скарга гравця)
	v.hand.select([])
	var far = v.sim.forms[2]
	far.c = Vector2(150, -190)
	for x in far.blocks:
		x.c = far.c
		x.snap()
	var s2 = a.blocks.filter(func(x): return x.role == "shot")[0]
	v.hand.select_part(s2)
	v.hand.order_at(far.c, false)
	var was: float = s2.c.distance_to(far.c)
	for i in 300:
		v.sim.tick()
		v.sim.events.clear()
	ok(s2.f != a and s2.f.order == "attack" and s2.c.distance_to(far.c) < was - 8.0, "до далекої цілі рукав іде сам: %.0f → %.0f м" % [was, s2.c.distance_to(far.c)])
	v.sim.order_halt(a)
	ok(sl.mark == null, "новий наказ формації знімає ціль")
	m.queue_free()
	await get_tree().process_frame


func _own_fire() -> void:
	var res := {}
	for how in ["сам", "наказ"]:
		seed(7 + dice - 7)
		var s = Battle.new()
		s.ai_sides = [false, false]
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": bare(), "x": 0, "y": 0}, {"type": "arquebus", "x": 0, "y": 55}], "army1": [{"type": bare(), "x": 0, "y": 32}, {"type": "gendarmes", "x": 280, "y": 280}]}
		s.setup("_t")
		var shots = s.forms[1]
		shots.skirmish = false
		s.order_attack(s.forms[0], s.forms[2], true)
		while s.t < 60.0:
			s.tick()
			s.events.clear()
			if how == "наказ" and s.t > 8.0 and shots.order != "attack" and s.forms[2].active(): s.order_attack(shots, s.forms[2], false)
			if s.forms[2].routed or s.forms[0].routed: break
		res[how] = [shots.blocks[0].last_fire > 0.0, int(s.forms[0].losses.get("own", 0)), int(s.forms[2].losses.get("shot", 0))]
	ok(not res["сам"][0] and res["наказ"][0] and res["наказ"][1] > 0 and res["наказ"][2] > 0, "вогонь у гущу лише за наказом, [стріляли, своїх, ворогів]: %s" % res)


## «Чорна скринька»: бій із наказами гравця, записаний у файл, відтворюється до останнього бійця.
func _tape() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("breitenfeld", 0)
	var v = m.view
	v.set_process(false)
	var mine: Array = v.hand.my_forms()
	v.hand.select([mine[0]])
	v.hand.order_at(mine[0].c + Vector2(12, 6), false)          # ще на розстановці
	for i in 7:
		v.hand.select([mine[i % mine.size()]])
		v.changed.emit()                                        # кожен клік ставить військо на місця ще раз — і це теж мусить бути в записі
	v.begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while v.sim.t < 75.0 and not v.sim.done:
		v.sim.tick()
		v.sim.events.clear()
		for q in rng.randi() % 5: randf()                      # картинка теж кидає кості — боєві байдуже
		if v.sim.ticks % 90 == 0:
			var l: Array = v.hand.my_forms().filter(func(f): return f.active())
			if l.is_empty(): break
			var f = l[rng.randi() % l.size()]
			v.hand.select([f])
			match rng.randi() % 7:
				0: v.hand.order_at(f.c + f.face * 40.0, false)
				1: v.hand.order_charge()
				2: v.hand.halt()
				3: v.hand.toggle_run()
				4: v.hand.reshape(1)
				5: v.hand.do_split()
				6: v.hand.order_line(f.c + f.face * 20.0 - f.right() * 15.0, f.c + f.face * 20.0 + f.right() * 15.0)
	var path := "user://boi_test.json"
	ok(v.sim.tape.save(path), "запис бою збережено")
	var tp = Battle.Tape.read(path)
	var end: Array = Battle.Tape.state(v.sim)
	var at: int = v.sim.ticks
	var s = tp.open(Battle)
	while s.ticks < at and not s.done:
		tp.step(s)
		s.events.clear()
	ok(tp.cmds.size() > 10 and tp.drift_at < 0 and JSON.stringify(end) == JSON.stringify(Battle.Tape.state(s)), "запис відтворює бій точно: наказів %d, %.0f с%s" % [tp.cmds.size(), s.t, "" if tp.drift_at < 0 else ", розійшлося на тику %d: %s" % [tp.drift_at, tp.drift_why]])
	DirAccess.remove_absolute(path)
	m.queue_free()
	await get_tree().process_frame


func _jitter() -> void:
	# у Чериньйолі 12 частин зі стрільцями (з розсипом швейцарців; було 6). Вісім боїв: скорих рішень від 3 до 14 на бій (середнє 7,5), і на іншій машині ті самі кубики дають інший бій, тож три бої то проходили, то ні
	var arms := 0
	var fast := 0
	var minds := 0
	for sd in range(4, 12):
		var dz: Dictionary = preload("res://tests/dither.gd").run("cerignola", 160.0, sd)
		arms += int(dz["змін зброї"])
		fast += int(dz["з них скоріше 3 с"])
		minds += int(dz["скоріше 2 с"])
	ok(arms > 0 and fast <= 8 and minds <= 88, "стрільці не смикаються між мечем і аркебузою: за вісім боїв змін зброї %d, скоріше 3 с %d, рішень скоріше 2 с %d" % [arms, fast, minds])


## Наказ гравця понад усе: поки загін іде чи атакує, ніщо саме не міняє ні наказу, ні місця, ні цілі, ні шикування.
func _obey() -> void:
	for ty in ["tercio", "battaglia", "colunela", "dutch", "brigade", "landsknecht", "gendarmes", "arquebus"]:
		for foe in ["gendarmes", "battaglia"]:
			for auto in [false, true]:
				var s = duel({"type": ty, "x": 0, "y": 40}, {"type": foe, "x": 45, "y": 15}, 0.3)
				var f = s.forms[0]
				f.auto = auto
				f.alert = true
				f.skirmish = auto            # перестрілка — окремий вибір гравця, її перевіряємо не тут
				if ty == "arquebus": f.skirmish = false
				var to := Vector2(-60, -80)
				s.cmd("order_move", [f, to, Vector2.ZERO, false])
				s.order_hold(s.forms[2])
				var mode: String = f.mode
				var broke := ""
				for i in 700:
					s.tick()
					s.events.clear()
					if f.routed or f.order == "idle" and f.c.distance_to(to) < 2.0: break
					if f.order != "move": broke = "наказ став «%s»" % f.order
					elif f.dest.distance_to(to) > 0.5: broke = "місце змінилось"
					elif f.mode != mode: broke = "шикування стало «%s»" % f.mode
					if broke != "": break
				ok(broke == "", "%s, поруч %s, самостійність %s: іде, куди послали%s" % [ty, foe, auto, "" if broke == "" else " — ні: " + broke])


## Картинка: крива не завмирає, коли тик узяли трохи зарано, а камера розганяється й гальмує плавно.
func _picture() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var acc := 0.0
	var ready := false
	var ticks := 0
	var was := 0.0
	var worst := 0.0
	for i in 4000:
		var d := maxf(0.004, rng.randfn(1.0 / 60.0, 0.003)) * 0.5
		acc += d
		while acc >= 0.05 or ready:
			acc -= 0.05
			ticks += 1
			ready = false
		var pos: float = ticks + clampf(acc / 0.05, -0.4, 1.0)
		if i > 0: worst = maxf(worst, absf((pos - was) * 0.05 - d))
		was = pos
		ready = acc + d >= 0.05
	ok(worst < 0.0005, "нерівні кадри: картинка не завмирає й не стрибає (найбільша похибка %.2f мс)" % (worst * 1000.0))
	# курсори: кожен малюнок є, у кожному з трьох розмірів, і точка прицілу всередині
	var Gfx = load("res://scripts/view/gfx.gd")
	var Cur := load("res://scripts/ui/cursors.gd")
	var was_cur: String = Gfx.cursor
	var fits := true
	for sz: String in Cur.SIZES:
		Gfx.cursor = sz
		for n in ["arrow", "button", "select", "add", "box", "move", "attack", "shoot", "far", "carry", "turn", "no", "attack_down"]:
			var im = Cur.made(n)
			var want: float = float(Cur.data()["sizes"][sz]) * (0.84 if n.ends_with("_down") else 1.0)
			fits = fits and im != null and absf(maxf(im.get_width(), im.get_height()) - want) <= 1.0
	Gfx.cursor = was_cur
	ok(fits, "курсори є в усіх розмірах: %s" % [Cur.data()["sizes"]])
	# автоякість: без запасу спускається, із запасом вертається, на межі не гойдається
	var Q := load("res://scripts/view/quality.gd")
	for x in [["зблизька важко, здалеку легко", func(st, tm): return (35.0 if tm < 60.0 else 110.0) * (1.0 + 0.25 * st), 144.0, 0],
			["запасу впритул", func(st, _tm): return 50.0 * (1.0 + 0.25 * st), 144.0, 1],
			["екран 60 Гц, відеокарта вільна", func(_st, _tm): return 60.0, 60.0, 0]]:
		var q = Q.new(get_viewport(), DirectionalLight3D.new(), Environment.new())
		var was_step: int = Q.step
		Q.step = 3 if x[2] < 100.0 else 0
		var turns := 0
		var tm := 0.0
		while tm < 240.0:
			var to: int = q.judge(x[1].call(Q.step, tm), 5.0 if x[2] < 100.0 else 0.0, x[2], 1.5)
			if to != Q.step: turns += 1
			Q.step = to
			tm += 1.5
		ok(Q.step == x[3] and turns <= 12, "автоякість: %s — сходинка %d, змін за 4 хв %d" % [x[0], Q.step, turns])
		Q.step = was_step
		q.sun.free()
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("push", 0)
	var v = m.view
	v.set_process(false)
	var steps: Array = []
	var p: Vector2 = v.lens.target
	for i in 80:
		v.lens.glide(Vector2(1, 0) if i < 40 else Vector2.ZERO, 0.0, 0.040 if i == 20 else 0.0167)
		steps.append(v.lens.target.distance_to(p))
		p = v.lens.target
	ok(steps[0] < steps[10] * 0.35 and absf(steps[20] - steps[19]) < steps[19] * 0.25 and steps[41] > steps[79] and steps[79] < 0.01, "камера: розгін %.2f → %.2f м, довгий кадр %.2f, зупинка %.3f" % [steps[0], steps[19], steps[20], steps[79]])
	m.queue_free()
	await get_tree().process_frame


## Редактор карт: дані, «скасувати», файли, миша.
func _map_editor() -> void:
	const Doc := preload("res://scripts/editor/map_doc.gd")
	const Lib := preload("res://scripts/sim/library.gd")
	_wipe_lib("user://test_data/")
	Lib.home = "user://test_data/"
	var bad: Array = []
	for k: String in Battle.BATTLES:
		if k.begins_with("_"):
			continue
		var c = Doc.new()
		c.copy_of(Battle.BATTLES[k], k)
		var back = JSON.parse_string(Lib.text(c.spec))
		if back == null or not c.errors(Battle.FORMS).is_empty() or JSON.stringify(back) != JSON.stringify(JSON.parse_string(JSON.stringify(c.spec))):
			bad.append(k)
	ok(bad.is_empty(), "карта: копія кожної битви пишеться у файл і читається такою самою %s" % [bad])
	var d = Doc.new()
	ok(d.errors(Battle.FORMS).size() == 2, "карта: порожня каже, що нема обох військ")
	for q in [["hill", Vector2(50, 60)], ["ridge", Vector2(-80, 60)], ["ravine", Vector2(100, 0)], ["ditch", Vector2(0, 40)], ["forest", Vector2(150, -90)], ["village", Vector2(-120, -40)],
			["church", Vector2(200, 200)], ["wall", Vector2(0, 20)], ["goal", Vector2(0, 0)], ["sea", Vector2(-250, 0)], ["unit0:tercio", Vector2(0, 110)], ["unit1:battaglia", Vector2(0, -110)]]:
		var r: Array = d.add(q[0], q[1])
		d.commit()
		var a: Vector2 = d.at(r)
		d.shift(r, Vector2(10, 0) if r[0] == "sea" else Vector2(10, -6))
		var b: Vector2 = d.at(r) - a
		ok(b.distance_to(Vector2(10, 0) if r[0] == "sea" else Vector2(10, -6)) < 1.1, "карта: %s рухається за мишею (%s)" % [q[0], b])
		for h in d.handles(r):
			d.pull(r, h[0], h[1] + Vector2(7, 5))
		d.rewind()
		ok(d.at(r).distance_to(a) < 0.01, "карта: %s — кинута дія не лишає сліду" % q[0])
	ok(d.at(["unit", 1, 0]).y < -100.0 and float(d.spec["army1"][0]["y"]) > 100.0, "карта: загін верхньої сторони стоїть згори, а у файлі — від свого краю")
	var full := JSON.stringify(d.spec)
	var n := 0
	while d.undo(): n += 1
	ok(n == 12 and d.all().is_empty(), "карта: «скасувати» вертає до чистого поля (%d)" % n)
	while d.redo(): pass
	ok(JSON.stringify(d.spec) == full, "карта: «повернути» вертає все")
	var close := 0
	for i in 20:
		d.settle(["village", 0], 8)
		var hs: Array = d.of(["village", 0])["houses"]
		for x in hs.size():
			for y in x:
				if d._v(hs[x]).distance_to(d._v(hs[y])) < 9.0: close += 1
	ok(close == 0, "карта: хати в селі не налазять одна на одну")
	ok(Lib.fresh_key("Битва під Берестечком!", ["bytva_pid_berestechkom"]) == "bytva_pid_berestechkom_2", "карта: назва файлу латиницею й без повтору")
	# редактор як вузол: клацаємо й тягнемо
	MapEditor.doc = d
	d.saved("")
	var e := MapEditor.new()
	add_child(e)
	await get_tree().process_frame
	e.size = Vector2(1440, 900)
	var put := func(at: Vector2, down: bool, btn := MOUSE_BUTTON_LEFT) -> void:
		var ev := InputEventMouseButton.new()
		ev.button_index = btn
		ev.pressed = down
		ev.position = e.field.lens.on_screen(at)
		e._gui_input(ev)
	var go := func(at: Vector2) -> void:
		var ev := InputEventMouseMotion.new()
		ev.position = e.field.lens.on_screen(at)
		e._gui_input(ev)
	e.take_tool("unit:arquebus")
	put.call(Vector2(60, 130), true)
	put.call(Vector2(60, 130), false)
	ok(d.spec["army0"].size() == 2 and e.field.sim.forms.size() == 3 and e.tool == "", "редактор: клацнув — загін стоїть")
	put.call(Vector2(60, 130), true)
	go.call(Vector2(90, 160))
	go.call(Vector2(110, 180))
	put.call(Vector2(110, 180), false)
	ok(d.at(["unit", 0, 1]).distance_to(Vector2(110, 180)) < 4.0, "редактор: загін перетягнуто (%s)" % d.at(["unit", 0, 1]))
	ok(e.field.sim.forms[1].c.distance_to(d.at(["unit", 0, 1])) < 1.0, "редактор: на полі він там само")
	e.undo()
	ok(d.at(["unit", 0, 1]).distance_to(Vector2(60, 130)) < 4.0, "редактор: ціле перетягування скасовується одним кроком")
	e.choose(["hill", 0])
	var z0: float = e.field.sim.height_exact(d.at(["hill", 0]))
	d.of(["hill", 0])["h"] = 20.0
	e.done(MapField.LAND)
	ok(e.field.sim.height_exact(d.at(["hill", 0])) > z0 + 8.0, "редактор: пагорб виріс на полі")
	for r in d.all():
		e.choose(r)                  # панель кожної речі малюється без помилок
		await get_tree().process_frame
	e.choose([])
	var t0 := Time.get_ticks_msec()
	while Gfx.full and not e.field.sharp() and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	ok(not Gfx.full or e.field.sharp(), "редактор: чистовик дорахувався у фоні")
	d.spec["name"] = "Проба"
	e.save()
	ok(Lib.has("battles", "proba") and not d.dirty(), "редактор: битва у файлі")
	e.choose(["unit", 0, 0])
	Doc.set_men(d.of(["unit", 0, 0]), ["pike"], 200)
	e.done(MapField.ARMY)
	ok(e.field.sim.forms[0].blocks[0].n == 200 and e.field.sim.forms[0].blocks[1].n == 54, "редактор: пік рівно стільки, скільки задано")
	var made: String = e.make_unit(["unit", 0, 0], "Мала терція")
	ok(made == "mala_tertsiia" and d.of(["unit", 0, 0])["type"] == made and e.field.sim.forms[0].blocks[0].n == 200, "редактор: з поправок вийшов свій рід війська (%s)" % made)
	ok(e._pads.any(func(b): return b.get_meta("tool") == "unit:" + made), "редактор: він у списку")
	e._write_field("dolyna", "Долина")
	ok(d.spec["map"] == "dolyna" and Lib.slim(d.spec).keys().filter(func(k): return k in Lib.FIELD).is_empty(), "редактор: земля стала окремим полем, у битві лишилось посилання")
	d.stand_on("bicocca")
	e.done(MapField.ALL)
	ok(d.spec["villages"].size() == 1 and int(d.spec["villages"][0]["x"]) == 190 and d.spec["army0"].size() == 2, "редактор: битву переставлено на інше поле, війська на місці")
	d.of(["hill", 0])["h"] = 20
	e.done(MapField.LAND)
	ok(d.strays() == ["hills"], "редактор: видно, чим земля відрізняється від поля (%s)" % [d.strays()])
	d.stand_on("dolyna")
	e.done(MapField.ALL)
	e.save()
	Lib.save("maps", "old_one", d.spec)        # так писав редактор, доки поля й битви були разом
	Battle.load_data()
	ok(Battle.BATTLES["old_one"]["tab"] == "own" and Battle.BATTLES["old_one"]["army0"].size() == 2, "давня карта з військами лишається битвою")
	Lib.save("battles", "old_one", Lib.slim(Lib.battle("old_one")))
	ok(not Lib.raw["maps"]["old_one"].has("army0"), "після збереження вона розходиться на битву й поле")
	ok(Lib.has("battles", "proba") and not Lib.raw["battles"]["proba"].has("hills"), "редактор: у файлі битви землі нема")
	# файл поправили в іншому вікні
	var txt := FileAccess.get_file_as_string("user://test_data/battles/proba.json").replace("\"Проба\"", "\"Інакше\"")
	FileAccess.open("user://test_data/battles/proba.json", FileAccess.WRITE).store_string(txt)
	Battle.load_data()
	e.reread()
	ok(d.spec["name"] == "Інакше", "редактор: підхопив правку з файлу")
	e.open_own("dolyna", "maps")
	ok(d.kind == "maps" and d.spec["army0"].is_empty() and not d.spec["hills"].is_empty(), "редактор: поле відкривається й без битви")
	e.battle_on("dolyna")
	ok(d.kind == "battles" and d.key == "" and d.spec["map"] == "dolyna" and not d.spec["hills"].is_empty(), "редактор: нова битва на готовому полі")
	e.open_own("proba")
	var side := [-1]
	e.play.connect(func(s): side[0] = s)
	e.try_out(1)
	ok(side[0] == 1, "редактор: пробний бій починається")
	remove_child(e)
	e.free()
	Battle.load_data()
	ok(Battle.BATTLES.has("proba") and Battle.BATTLES["proba"]["tab"] == "own", "меню: карта серед своїх битв")
	var s = Battle.new()
	s.launch("proba", 0, 5)
	s.cmd("begin")
	for i in 200: s.tick()
	ok(s.forms.size() == 3 and s.forms[0].men() > 300, "своя карта: бій іде")
	s.close()
	Lib.remove("battles", "proba")
	ok(not Lib.has("battles", "proba"), "битву видалено")
	_wipe_lib("user://test_data/")
	Lib.home = ""
	Battle.load_data()
	MapEditor.doc = null


## На бігу в атаку стрій рветься, але люди не забігають одне в одного.
func _run_apart() -> void:
	for ty in ["battaglia", "tercio", "colunela", "gendarmes"]:
		seed(dice)
		var s = Battle.new()
		s.ai_sides = [false, false]
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": ty, "x": 0, "y": 200}], "army1": [{"type": "battaglia", "x": 0, "y": 200}]}
		s.setup("_t")
		var f = s.forms[0]
		f.auto = false; f.alert = false; f.skirmish = false
		s.order_attack(f, s.forms[1], true)
		var tight := 0
		var men := 0
		var wild := 0.0
		for i in 160:
			s.tick()
			if i < 80 or i % 20: continue
			for b in f.blocks:
				var rt := Vector2(-b.face.y, b.face.x)
				for k in b.n:
					men += 1
					var d: Vector2 = b.pos[k] - b.c
					wild += absf(d.dot(b.face) - b.slots[k].y)
					var near := 9.0
					for j in b.n:
						if j != k: near = minf(near, b.pos[k].distance_to(b.pos[j]))
					if near < (0.85 if b.role == "cav" else 0.38): tight += 1
		ok(tight < men * 0.05, "біг, %s: злиплих %.1f%%" % [ty, 100.0 * tight / men])
		ok(f.run and wild / men > 0.2, "біг, %s: але це біг, а не парад: у середньому %.2f м від свого ряду" % [ty, wild / men])
		s.close()


## «Кругом» і чверть кола: задня частина переходить поміж рядами пік або повз ріг, а не збивається змійкою; хто стоїть на місці, той не рушає.
func _about() -> void:
	for q in [["colunela", PI, 9.0], ["landsknecht", PI, 11.0], ["tercio", PI, 6.0], ["colunela", PI / 2.0, 13.0], ["landsknecht", PI / 2.0, 14.0], ["tercio", PI / 2.0, 12.0]]:
		var s = duel({"type": q[0], "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}, 0.5)
		var f = s.forms[0]
		var core = f.core()
		var was := {}
		for i in core.n: was[core.uid[i]] = core.pos[i]
		s.order_move(f, f.c, f.face.rotated(q[1]))
		var tight := 0
		var men := 0
		var t0: float = s.t
		var done := 0.0
		while s.t < t0 + 20.0:
			s.tick()
			var away := 0
			for b in f.blocks:
				for i in b.n:
					away += int((b.c + Vector2(-b.face.y, b.face.x) * b.slots[i].x + b.face * b.slots[i].y).distance_to(b.pos[i]) > 1.0)
			if away > f.men() * 0.03 or f.blocks.any(func(b): return b.c.distance_to(f.c + f.right() * b.off.x + f.face * b.off.y) > 2.0): done = s.t - t0
			if s.ticks % 10 == 0:
				for b in f.blocks:
					if b == core: continue
					men += b.n
					for i in b.n:
						for j in b.n:
							if i != j and b.pos[i].distance_squared_to(b.pos[j]) < 0.144:
								tight += 1
								break
		var name := "%s, %s" % [q[0], "кругом" if q[1] > 3.0 else "чверть кола"]
		ok(done < q[2], "%s: усі на місцях за %.1f с" % [name, done])
		ok(tight < men * 0.05, "%s: злиплих %.1f%%" % [name, 100.0 * tight / men])
		if q[1] > 3.0:
			var walk := 0.0
			for i in core.n: walk += core.pos[i].distance_to(was.get(core.uid[i], core.pos[i])) / core.n
			ok(walk < 1.2, "%s: піки лишились, де стояли (%.1f м)" % [name, walk])
		s.close()


## Кінна сутичка: коні не стоять одне в одному. Алебардники, кинувшись на кінноту, не стають посеред своїх пік.
func _horses_apart() -> void:
	var tight := 0
	var men := 0
	for k in 3:
		seed(dice + k)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("poligon_kin_kin")
		for f in s.forms: f.auto = false; f.alert = false
		s.order_attack(s.forms[0], s.forms[1], true)
		s.order_attack(s.forms[1], s.forms[0], true)
		while s.t < 40.0 and not s.done and s.forms.all(func(f): return f.active()):
			s.tick()
			s.events.clear()
			if s.ticks % 5 or not s.forms[0].engaged: continue
			for f in s.forms:
				var b = f.blocks[0]
				men += b.n
				for i in b.n:
					for j in b.n:
						if i != j and b.pk[i] != 7 and b.pk[j] != 7 and b.pos[i].distance_squared_to(b.pos[j]) < 0.72:
							tight += 1
							break
		s.close()
	ok(tight < men * 0.02, "кінна сутичка: злиплих коней %.1f%%" % (100.0 * tight / maxf(1, men)))
	var inside := 0
	var all := 0
	for k in 3:
		seed(dice + k)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("poligon_kin_piky")
		for f in s.forms: f.auto = false; f.alert = false
		var g = s.forms[1]
		s.order_attack(s.forms[0], g, true)
		s.order_hold(g)
		var pike = g.core()
		var dopp = g.blocks.filter(func(b): return b.role == "halberd")[0]
		while s.t < 45.0 and not s.done and s.forms.all(func(f): return f.active()):
			s.tick()
			s.events.clear()
			if s.ticks % 5 or dopp.react != "melee": continue
			for i in dopp.n:
				all += 1
				var d: Vector2 = dopp.pos[i] - pike.c
				inside += int(absf(d.dot(pike.face)) < pike.hd - 1.0 and absf(d.cross(pike.face)) < pike.hw - 1.0)
		s.close()
	ok(all > 200 and inside < all * 0.2, "алебардники б'ються з кіннотою, а не стоять у своїх піках: %.0f%% із %d" % [100.0 * inside / maxf(1, all), all])


## Кінна сутичка: кінь не стає як укопаний із розгону й не крутиться туди-сюди перед ворогом.
func _horses_calm() -> void:
	const Poly = preload("res://tests/polygon.gd")
	var jerks := 0
	var ticks := 0
	var turns := 0
	for g in 4:
		seed(dice + g)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("poligon_kin_kin")
		for f in s.forms: f.auto = false; f.alert = false
		s.order_attack(s.forms[0], s.forms[1], true)
		s.order_attack(s.forms[1], s.forms[0], true)
		var mem := {}
		while s.t < 40.0 and not s.done and s.forms.all(func(f): return f.active()):
			s.tick()
			s.events.clear()
			if not s.forms[0].engaged: continue
			for f in s.forms:
				var b = f.blocks[0]
				if b.role != "cav": continue
				for i in b.n:
					var v: Vector2 = (b.pos[i] - b.prev[i]) * 20.0
					var o: Dictionary = mem.get_or_add(b.uid[i], {"v": v, "a": b.st[i].x})
					ticks += 1
					if not b.pk[i] in [7, 8, 11] and v.distance_to(o["v"]) > 4.0: jerks += 1
					Poly.swing(o, wrapf(b.st[i].x - o["a"], -PI, PI), s.t)
					o["v"] = v
					o["a"] = b.st[i].x
		for u in mem: turns += mem[u].get("sg", 0)
		s.close()
	var m := maxf(1.0, ticks * 0.1 / 60.0)       # екранних хвилин
	ok(jerks / m < 9.0, "кінь у сутичці не стає як укопаний: ривків за хвилину %.1f" % (jerks / m))
	ok(turns / m < 9.8, "кінь у сутичці не крутиться туди-сюди: розмахів за хвилину %.1f" % (turns / m))


## Перебудова й поворот на місці: люди одного загону йдуть одне повз одного, а не крізь.
func _reform_apart() -> void:
	for q in [["landsknecht", "ширше", 0.02], ["tercio", "ширше", 0.02], ["colunela", "чверть кола", 0.03], ["gendarmes", "чверть кола", 0.045]]:
		var tight := 0
		var men := 0
		var s = duel({"type": q[0], "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}, 0.5)
		var f = s.forms[0]
		f.auto = false; f.alert = false; f.skirmish = false
		if q[1] == "ширше": s.order_wide(f, f.wide * 1.5)
		else: s.order_move(f, f.c, f.right())
		var t0: float = s.t
		while s.t < t0 + 9.0:
			s.tick()
			s.events.clear()
			if s.ticks % 5: continue
			var grid := {}
			for b in f.blocks:
				for i in b.n: grid.get_or_add(Vector2i(b.pos[i].floor()), []).append(b.pos[i])
			for b in f.blocks:
				var r := 0.85 if b.role == "cav" else 0.38
				for i in b.n:
					men += 1
					var near := 0
					for x in 3:
						for y in 3:
							for p: Vector2 in grid.get(Vector2i(b.pos[i].floor()) + Vector2i(x - 1, y - 1), []): near += int(p.distance_to(b.pos[i]) < r)
					tight += int(near > 1)       # себе теж порахували
		s.close()
		ok(tight < men * q[2], "%s, %s: злиплих %.1f%%" % [q[0], q[1], 100.0 * tight / men])


## Рукопашна: задні ряди, до яких ворог не дістає, стоять поряд, а не одне в одному; мечники виходять поміж своїми піками.
func _melee_apart() -> void:
	for k in ["poligon_mechi", "poligon_piky"]:
		seed(dice)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup(k)
		for f in s.forms: f.auto = false; f.alert = false; f.skirmish = false
		s.order_attack(s.forms[0], s.forms[1], true)
		if k == "poligon_piky": s.order_attack(s.forms[1], s.forms[0], true)
		while s.t < 90.0 and not (s.forms[0].engaged and s.forms[1].engaged):
			s.tick()
			s.events.clear()
		var t0: float = s.t
		var tight := {}
		var men := {}
		while s.t < t0 + 15.0 and not s.done and s.forms.all(func(f): return f.active()):
			s.tick()
			s.events.clear()
			if s.ticks % 5: continue
			for f in s.forms:
				var grid := {}
				for b in f.blocks:
					for i in b.n:
						if not b.pk[i] in [7, 8, 11]: grid.get_or_add(Vector2i(b.pos[i].floor()), []).append(b.pos[i])
				for b in f.blocks:
					if b.role in ["shot", "musket"]: continue
					for i in b.n:
						if b.pk[i] in [7, 8, 11]: continue
						var near := 0
						for x in 3:
							for y in 3:
								for p: Vector2 in grid.get(Vector2i(b.pos[i].floor()) + Vector2i(x - 1, y - 1), []): near += int(p.distance_to(b.pos[i]) < 0.38)
						men[f.unit] = men.get(f.unit, 0) + 1
						tight[f.unit] = tight.get(f.unit, 0) + int(near > 1)
		s.close()
		for u in men: ok(tight[u] < men[u] * 0.018, "рукопашна, %s: злиплих %.1f%%" % [u, 100.0 * tight[u] / men[u]])


## Кінна сутичка: хто дістає до ворога, той рубає, а не стоїть поруч, бо ворог уже б'ється з іншим.
func _riders_strike() -> void:
	var idle := 0
	var near := 0
	for g in 4:
		seed(dice + g)
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("poligon_kin_kin")
		for f in s.forms: f.auto = false; f.alert = false
		s.order_attack(s.forms[0], s.forms[1], true)
		s.order_attack(s.forms[1], s.forms[0], true)
		var hit := {}
		var t0 := 0.0
		while s.t < 45.0 and not s.done and s.forms.all(func(f): return f.active()):
			s.tick()
			s.events.clear()
			if not s.forms[0].engaged and t0 == 0.0: continue
			if t0 == 0.0: t0 = s.t
			for f in s.forms:
				var b = f.blocks[0]
				var o = s.forms[1 - s.forms.find(f)].blocks[0]
				for i in b.n:
					if b.pk[i] in [3, 4] and b.pt[i] > b.DUR[3] - 0.051: hit[b.uid[i]] = s.t
					if s.ticks % 5 or s.t < t0 + 3.0 or b.pk[i] in [7, 8, 9, 10, 11]: continue
					if not Array(o.pos.slice(0, o.n)).any(func(p): return p.distance_squared_to(b.pos[i]) < 4.4): continue
					near += 1
					idle += int(s.t - float(hit.get(b.uid[i], t0)) > 3.0)
		s.close()
	ok(near > 500 and idle < near * 0.2, "кінна сутичка: стоять біля ворога й не б'ють %.0f%% (із %d)" % [100.0 * idle / maxf(1, near), near])



## Піхота: хто обступив чужий двобій, той теж б'є, а не стоїть із піднятою зброєю.
func _helpers_strike() -> void:
	var idle := 0
	var near := 0
	var s = duel({"type": "arquebus", "x": 0, "y": 30}, {"type": "arquebus", "x": 0, "y": -10}, 0.5)
	var a = s.forms[0]
	var o = s.forms[2]
	for f in [a, o]: f.skirmish = false; f.fire = false
	s.order_attack(a, o, true)
	s.order_attack(o, a, true)
	var hit := {}
	var t0 := 0.0
	while s.t < 60.0 and not s.done and a.active() and o.active() and (t0 == 0.0 or s.t < t0 + 20.0):
		s.tick()
		s.events.clear()
		if t0 == 0.0:
			if not a.engaged: continue
			t0 = s.t
		for f in [a, o]:
			var b = f.blocks[0]
			var x = (o if f == a else a).blocks[0]
			for i in b.n:
				if b.pk[i] == 3 and b.pt[i] > b.DUR[3] - 0.051: hit[b.uid[i]] = s.t
				if s.ticks % 5 or s.t < t0 + 3.0 or not b.hot[i] or b.duel[i] >= 0 or b.pk[i] in [7, 9, 10, 11]: continue
				if not Array(x.pos.slice(0, x.n)).any(func(p): return p.distance_squared_to(b.pos[i]) < 2.2): continue
				near += 1
				idle += int(s.t - float(hit.get(b.uid[i], t0)) > 3.0)
	ok(near > 200 and idle < near * 0.42, "помічники в чужому двобої: без діла %.0f%% (із %d)" % [100.0 * idle / maxf(1, near), near])


## Комп'ютер не передумує туди-сюди: рушив, за мить став, за мить знов рушив. Полководець не їздить маятником за строєм.
func _steady_mind() -> void:
	var back := 0
	var general := 0
	var minutes := 0.0
	for q in [["pavia", 1], ["breitenfeld", 1], ["cerignola", 2]]:
		seed(int(q[1]) + dice)
		var s = Battle.new()
		s.launch(q[0], 0, int(q[1]) + dice)
		s.ai_sides = [true, true]
		s.cmd("begin")
		var mem := {}
		while s.t < 110.0 and not s.done:
			s.tick()
			s.events.clear()
			for f in s.forms:
				if not f.active():
					mem.erase(f)
					continue
				minutes += s.TICK / float(s.B["PACE"]) / 60.0
				var m: Array = mem.get_or_add(f, [f.order, "", 0.0])      # теперішній наказ, попередній, відколи
				if f.order == m[0]: continue
				if f.order == m[1] and s.t - m[2] < 6.0:
					back += 1
					general += int(f.is_gen)
				mem[f] = [f.order, m[0], s.t]
		s.close()
	ok(back / minutes < 0.45, "комп'ютер передумав і вернувся: %.2f раза на загін за хвилину" % (back / minutes))
	ok(general < 28, "полководці не їздять маятником: %d" % general)


## Загін тікає: його середина йде разом із юрбою, а не скаче від одного втікача до іншого (за нею — білий прапор і погоня).
func _rout_centre() -> void:
	var s = duel({"type": "landsknecht", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": -70}, 0.5)
	var f = s.forms[0]
	s.order_attack(s.forms[2], f, true)
	s.combat.rout(f)
	for i in 30: s.tick()
	var b = f.blocks[0]
	var was: Vector2 = b.c
	var worst := 0.0
	var off := 0.0
	var n := 0
	for i in 120:
		s.tick()
		s.events.clear()
		if b.n < 6 or f.gone: break
		var m := Vector2.ZERO
		for k in b.n: m += b.pos[k] / b.n
		worst = maxf(worst, b.c.distance_to(was))
		off += b.c.distance_to(m)
		was = b.c
		n += 1
	s.close()
	ok(n > 30 and worst < 2.5 and off / n < 4.0, "утеча: середина загону не скаче (крок до %.1f м, від юрби в середньому %.1f м)" % [worst, off / n])


## Хиби, які знайшов сторож (tests/watch.gd): край поля, прапор і рукав відокремленої частини, метушня полководця й кінноти.
func _watched() -> void:
	# розсипані стрільці біля краю: коні ганяють їх довго, та не за поле
	var s = duel({"type": "arquebus", "x": 0, "y": 235}, {"type": "gendarmes", "x": 0, "y": 100}, 0.2, func(q): q.forms[2].stance = "hold"; q.forms[2].order = "hold")
	var b = s.forms[0].blocks[0]
	s.steady._scatter_men(s.forms[0], b)
	b.scat = 25.0
	b.j_away = Vector2(0.1, 1.0).normalized()
	var far := 0.0
	for i in 600:
		s.tick()
		if b.scat > 0.0:
			for k in b.n: far = maxf(far, maxf(absf(b.pos[k].x), absf(b.pos[k].y)))
	ok(far > 200.0 and far < 305.0, "розсипані стрільці не вибігають за край поля (найдалі %.0f м)" % far)
	# наказ за край: доходять до межі й стають
	s = duel({"type": "reiters", "x": -270, "y": 0}, {"type": "battaglia", "x": 200, "y": 0}, 0.2)
	s.ai._go(s.forms[0], Vector2(-331, 5), Vector2.RIGHT)
	for i in 500: s.tick()
	ok(s.forms[0].order != "move", "наказ за край поля виконано на межі, а не тупцюють вічно")
	# прапор відокремленої частини
	s = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "battaglia", "x": 200, "y": 200}, 0.2)
	var g = s.parts.split_part(s.forms[0].blocks[0])
	for i in 5: s.tick()
	var fl: Array = s.crew.staff.filter(func(x): return x.staff == "flag" and x.host == g.blocks[0])
	if not fl.is_empty(): fl[0].n = 0
	for i in 5: s.tick()
	ok(not fl.is_empty() and is_finite(g.morale) and g.morale > 20.0, "прапор відокремлених пік упав, а дух лишився (%.0f)" % g.morale)
	# рукав, відокремлений з рубежу вогню, іде за наказом разом із людьми
	s = duel({"type": "tercio", "x": 0, "y": 0}, {"type": "battaglia", "x": 200, "y": 250}, 0.2)
	b = s.forms[0].blocks.filter(func(x): return x.role == "shot")[0]
	b.react = "post"
	g = s.parts.split_part(b)
	s.order_move(g, g.c + Vector2(0, -60))
	for i in 700: s.tick()
	ok(b.c.distance_to(g.c) < 6.0 and g.c.y < -30.0, "відокремлений рукав іде разом із людьми (люди за %.0f м від загону)" % b.c.distance_to(g.c))
	# піки батальйону полягли: мушкетери йдуть із наказом самі, а не стоять осторонь порожнього місця
	s = duel({"type": "dutch", "x": 0, "y": 60}, {"type": "battaglia", "x": 0, "y": -120}, 0.2, func(q): q.forms[2].stance = "hold"; q.forms[2].order = "hold")
	var d = s.forms[0]
	for x in d.blocks:
		if x.role == "pike": x.n = 0
	s.order_attack(d, s.forms[2], true)
	d.close_in = true
	var gap := 0.0
	for i in 900:
		s.tick()
		if d.active() and not d.engaged and s.t > 5.0:
			var near := INF
			for x in d.blocks:
				if x.n > 0: near = minf(near, x.c.distance_to(d.c))
			gap = maxf(gap, near)
	ok(gap < 35.0, "мушкетери без пік не лишають порожній центр загону самого (найдалі %.0f м)" % gap)
	# збитий із сідла вершник видно одразу там, де він упав, а не посеред поля
	s = duel({"type": "gendarmes", "x": 100, "y": 60}, {"type": "battaglia", "x": 100, "y": -60}, 0.2)
	b = s.forms[0].blocks[0]
	var up: Array = []
	for k in 200:
		if s.afoot._unhorse(b, k % b.n, "blade", Vector3(0, 0, 0)):
			var w = s.forms[0].get_meta("afoot")
			up.append(Vector2(w.buf[(w.n - 1) * 16 + 3], w.buf[(w.n - 1) * 16 + 11]).distance_to(w.pos[w.n - 1]))
	ok(up.size() > 3 and up.max() < 0.01, "збитий вершник з'являється там, де впав (спішених %d, похибка %.1f м)" % [up.size(), up.max() if not up.is_empty() else -1.0])
	# піхота, що зачепила батарею самим кутом, доходить до обслуги
	s = duel({"type": "battery", "x": 0, "y": 0}, {"type": "battaglia", "x": 100, "y": 100}, 0.2, func(q): q.forms[0].stance = "hold"; q.forms[0].order = "hold"; q.forms[0].fire = false; q.order_attack(q.forms[2], q.forms[0], true))
	s.forms[2].c = s.forms[0].c + Vector2(17.5, -16.5)
	s.forms[2].face = Vector2(-0.725, 0.688)
	for x in s.forms[2].blocks: x.snap()
	var close := INF
	for i in 1200:
		s.tick()
		if s.forms[0].active(): close = minf(close, s.forms[2].c.distance_to(s.forms[0].c))
	ok(close < 18.0 or not s.forms[0].active(), "баталія, що торкнулась батареї кутом, доходить до обслуги (підійшла на %.0f м)" % close)
	# полководець комп'ютера між піхотою й кіннотою не крутиться
	for place in [["за своїми", 130], ["відрізаний", -130]]:
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""],
			"army0": [{"type": "battaglia", "x": 0, "y": 0}],
			"army1": [{"type": "tercio", "x": 120, "y": 15}, {"type": "tercio", "x": -120, "y": 15}, {"type": "general", "name": "Г", "x": 0, "y": place[1]}]}
		s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_t")
		for x in s.forms:
			x.stance = "hold"; x.order = "hold"; x.auto = false; x.alert = false; x.fire = false; x.skirmish = false
		var gen = s.forms.filter(func(x): return x.is_gen)[0]
		var turn := 0.0
		var was: float = gen.face.angle()
		for i in 2400:
			if i % 12 == 0: s.land._ai_general(gen)
			s.tick()
			turn += absf(wrapf(gen.face.angle() - was, -PI, PI))
			was = gen.face.angle()
		ok(turn < 20.0 and gen.c.y < -40.0, "полководець комп'ютера, %s, не крутиться маятником і доїжджає за стрій (за дві хвилини %d°, y %.0f)" % [place[0], rad_to_deg(turn), gen.c.y])


## Накази гравця, яких загони не слухались (знайшов tests/orders.gd).
func _orders() -> void:
	# відступати з боєм — разом, а не піки назад, рукави вперед
	var s
	var f
	var torn := 0.0
	var mine := dice
	for k in [1, 2, 3]:          # рукави кидались уперед не щоразу: досить одного з трьох
		dice = k
		s = duel({"type": "dutch", "x": 0, "y": 60}, {"type": "battaglia", "x": 250, "y": 250}, 0.1)
		f = s.forms[0]
		for p in [[f, Vector2(0, 60), Vector2(0, -1)], [s.forms[2], Vector2(0, 12), Vector2(0, 1)]]:
			p[0].c = p[1]
			p[0].dest = p[1]
			p[0].face = p[2]
			p[0].alert = true
			for x in p[0].blocks: x.snap()
		for i in 10: s.tick()
		s.order_attack(s.forms[2], f, true)
		for i in 900:
			s.tick()
			if f.engaged: break
		for i in 60: s.tick()
		s.cmd("order_give", [f])
		for i in 500:
			s.tick()
			if f.active() and i > 400:
				for b in f.blocks:
					if b.n > 0: torn = maxf(torn, b.c.distance_to(f.c + f.right() * b.off.x + f.face * b.off.y))
	dice = mine
	ok(torn < 14.0, "відступаючи з боєм, рукави йдуть разом із піками (розрив %.0f м)" % torn)
	# у сутичці вказали на іншого: раз на два бої її тримали кілька вцілілих із чужого рукава, тож дивимось на різних кубиках
	var far := 0.0
	for k in [5, 6, 7, 12]:
		dice = k
		s = duel({"type": "tercio", "x": 0, "y": 60}, {"type": "battaglia", "x": 0, "y": 40}, 0.2, func(q):
			q.forms[2].stance = "hold"; q.forms[2].order = "hold"; q.order_attack(q.forms[0], q.forms[2], true))
		f = s.forms[0]
		for i in 1500:
			s.tick()
			if f.engaged: break
		for i in 100: s.tick()
		var o = s.forms[3]
		o.c = f.c + Vector2(90, 30); o.dest = o.c; o.stance = "hold"; o.order = "hold"
		for b in o.blocks: b.snap()
		s.cmd("order_attack", [f, o, true])
		var near := INF
		for i in 2000:
			s.tick()
			near = minf(near, f.c.distance_to(o.c))
			if near < 40.0: break
		far = maxf(far, near)
	dice = mine
	ok(far < 55.0, "терція лишає сутичку й іде на ту ціль, яку вказали (найдалі спинилась за %.0f м із 95)" % far)
	# дві терції міняються місцями
	s = duel({"type": "tercio", "x": -50, "y": 60}, {"type": "battaglia", "x": 250, "y": 250}, 0.2)
	f = s.forms[0]
	var g = s.forms[1]
	Battle.BATTLES["_t"]["army0"] = [{"type": "tercio", "x": -50, "y": 60}, {"type": "tercio", "x": 50, "y": 60}]
	s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_t")
	f = s.forms[0]
	g = s.forms[1]
	var a: Vector2 = f.c
	var c: Vector2 = g.c
	s.cmd("order_move", [f, c, f.face, false])
	s.cmd("order_move", [g, a, g.face, false])
	for i in 3600: s.tick()
	ok(f.c.distance_to(c) < 8.0 and g.c.distance_to(a) < 8.0, "дві терції розминаються й міняються місцями (лишилось %.0f і %.0f м)" % [f.c.distance_to(c), g.c.distance_to(a)])
	# кіннота в рубанині слухає «відійди»
	s = duel({"type": "gendarmes", "x": 0, "y": 60}, {"type": "tercio", "x": 0, "y": 40}, 0.2, func(q):
		q.forms[2].stance = "hold"; q.forms[2].order = "hold"; q.forms[2].fire = false; q.order_attack(q.forms[0], q.forms[2], true, q.forms[2].blocks[-1]))
	f = s.forms[0]
	for i in 900:
		s.tick()
		if f.engaged: break
	for i in 60: s.tick()
	var to: Vector2 = f.c + Vector2(0, 80)
	s.cmd("order_move", [f, to, Vector2(0, 1), true])
	var back := false
	for i in 900:
		s.tick()
		if f.order == "attack": back = true
	ok(not back and f.c.distance_to(to) < 15.0, "кіннота виходить із рубанини за наказом і не вертається до атаки сама (до місця %.0f м, вернулась: %s)" % [f.c.distance_to(to), back])
	# зламана посеред чарджу кіннота тікає, а не летить швидше за чардж
	s = duel({"type": "gendarmes", "x": 0, "y": 60}, {"type": "battaglia", "x": 0, "y": 60}, 0.2, func(q): q.order_attack(q.forms[0], q.forms[2], true))
	f = s.forms[0]
	for i in 400:
		s.tick()
		if f.gallop: break
	for i in 6: s.tick()
	var hot: bool = f.gallop
	f.morale = -50.0
	var top := 0.0
	for i in 160:
		var at: PackedVector2Array = f.blocks[0].pos.duplicate()
		var n: int = f.blocks[0].n
		s.tick()
		if i > 50 and f.routed and f.blocks[0].n == n:
			var l: Array = range(n).map(func(k): return at[k].distance_to(f.blocks[0].pos[k]) * 20.0)
			l.sort()
			top = maxf(top, l[n / 2])
	ok(hot and f.routed and top < 20.0, "зламана в чарджі кіннота тікає зі швидкістю коня, а не ядра (%.0f м/с)" % top)
	# піки женуться за ворогом — рукави переносять рубіж ближче, а не лишаються за півтораста метрів
	s = duel({"type": "dutch", "x": 0, "y": 200}, {"type": "battaglia", "x": 0, "y": -120}, 0.2)
	f = s.forms[0]
	g = s.forms[2]
	g.free = false
	s.cmd("order_attack", [f, g, true])
	s.order_move(g, Vector2(g.c.x, -150), Vector2(0, 1), false)
	var lag := 0.0
	var posted := false
	for i in 1800:
		s.tick()
		for b in f.blocks:
			if b.role == "musket" and b.n > 0:
				posted = posted or b.react == "post"
				lag = maxf(lag, b.c.distance_to(f.c + f.right() * b.off.x + f.face * b.off.y))
	ok(posted and lag < 100.0, "рукави на рубежі підтягуються за піками (найдалі %.0f м)" % lag)
	# комп'ютер не ганяє людей між двома шикуваннями
	s = duel({"type": "tercio", "x": 0, "y": 60}, {"type": "battaglia", "x": 250, "y": 250}, 0.2)
	f = s.forms[0]
	var seen: Array = []
	for m in ["front", "battle", "front"]:
		f.ai_mode_t = 0.0
		s.ai._ai_mode(f, m)
		seen.append(f.mode)
		for i in 40: s.tick()
	for i in 320: s.tick()
	f.ai_mode_t = 0.0
	s.ai._ai_mode(f, "front")
	ok(seen == ["front", "battle", "battle"] and f.mode == "front", "комп'ютер не вертається до шикування, яке щойно покинув, а згодом може (%s, %s)" % [seen, f.mode])
	# пістольникам указано терцію, а ближче за спиною стоїть інша: стріляють у вказану й не крутяться між ними
	seed(dice)
	s = Battle.new()
	s.ai_sides = [false, false]
	Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": "reiters", "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}],
		"army1": [{"type": "tercio", "x": 0, "y": 52}, {"type": "tercio", "x": 0, "y": -42}, {"type": "gendarmes", "x": 280, "y": 280}]}
	s.setup("_t")
	for q in s.forms:
		q.auto = false
		q.alert = false
		q.free = false
		q.fire = q.side == 0
	f = s.forms[0]
	var tg: Array = s.forms.filter(func(q): return q.type == "tercio")
	for q in tg: s.order_hold(q)
	f.set_mode("caracole", true)
	s.order_attack(f, tg[0], false)
	for i in 12: s.tick()          # щоб роздивились поле
	var aim = s.fire.find_target(f.blocks[0])
	var spun := 0.0
	var strays := 0
	for i in 600:
		var was: Vector2 = f.face
		s.tick()
		if f.rd == "in": spun += absf(was.angle_to(f.face))          # геть і назад їдуть навмисне
		for e in s.events:
			if e["k"] == "volley" and e["b"].f == f and e["b"].target.f != tg[0]: strays += 1
		s.events.clear()
	ok(aim != null and aim.f == tg[0] and spun < 2.5 and strays == 0 and f.blocks[0].last_fire > 1.0,
		"пістольники б'ють указаних, а не ближчих за спиною (накрутили %.0f°)" % rad_to_deg(spun))
	# кіннота заходить на рукав з діагоналі: шлях не перестрибує з боку на бік від кроку коня
	s = duel({"type": "gendarmes", "x": 0, "y": 120}, {"type": "tercio", "x": 0, "y": 0}, 0.1)
	f = s.forms[0]
	f.tpart = s.forms[2].blocks[1]
	var pf: Vector2 = f.tpart.face
	var pr := Vector2(-pf.y, pf.x)
	var jump := 0.0
	var last := Vector2.INF
	for i in 40:
		f.c = f.tpart.c + pf * 70.0 + pr * (91.0 + (0.4 if i % 2 == 0 else -0.4))
		var ln: Vector2 = s._lane(f)
		if last != Vector2.INF:
			jump = maxf(jump, last.distance_to(ln))
		last = ln
	ok(jump < 5.0, "заїзд кінноти на рукав не перестрибує з боку на бік (%.0f м)" % jump)
	# останній мечник чужого рукава не спиняє цілої баталії, а справжня частина — спиняє
	s = duel({"type": "battaglia", "x": 0, "y": 30}, {"type": "colunela", "x": 0, "y": 30}, 0.1)
	f = s.forms[0]
	g = s.forms[2]
	s.order_attack(f, g, true)
	f.engaged = true
	var sw = g.blocks.filter(func(b): return b.role == "sword")[0]
	var many: int = sw.n
	f.core().contact = true
	f.core().react = ""
	s.contacts = [[f.core(), sw, Vector2(0, 1), 2.0]]
	var held: bool = s._locked(f)
	sw.n = 1
	ok(held and not s._locked(f), "один уцілілий не тримає баталії, а цілий загін мечників тримає")
	sw.n = many
	# комп'ютер не відвертає стрільців від того, в кого вони цілять
	s = duel({"type": "arquebus", "x": 0, "y": 30}, {"type": "battaglia", "x": 0, "y": 200}, 0.1)
	f = s.forms[0]
	s.order_hold(f)
	f.dest_face = Vector2(1, 0)
	f.blocks[0].aim = Vector2(1, 0)
	s.ai._halt(f, Vector2(-1, 0))
	ok(f.dest_face == Vector2(1, 0), "комп'ютер не крутить стрільців між ціллю й найближчим ворогом")
	# свій загін б'ється між нами й ціллю за півтораста метрів: обхід не вмикається й не вимикається від кроку
	s = duel({"type": "gendarmes", "x": 0, "y": 150}, {"type": "battaglia", "x": 0, "y": 0}, 0.1)
	f = s.forms[0]
	g = s.forms[1]
	g.c = Vector2(0, 60)
	g.engaged = true
	var turns := 0
	var side := true
	for i in 40:
		var by: bool = s._beside(f, f.c + Vector2(0, -1) * (150.0 + (0.5 if i % 2 == 0 else -0.5))) != Vector2.INF
		if i > 1 and by != side:
			turns += 1
		side = by
	ok(turns == 0 and side, "обхід своїх не блимає на межі (%d разів)" % turns)
	# заходить у фланг: на межі «вже збоку» не вагається між атакою й обходом
	s = duel({"type": "battaglia", "x": 0, "y": 200}, {"type": "tercio", "x": 0, "y": 0}, 0.1)
	f = s.forms[0]
	g = s.forms[2]
	g.engaged = true
	f.duty = "flank"
	f.duty_foe = g
	f.duty_t = s.t
	turns = 0
	var was_o := ""
	for i in 30:
		f.c = g.c + g.face.rotated(acos(0.55) + (0.02 if i % 2 == 0 else -0.02)) * 110.0
		f.ai_t = 0.0
		f.cav_t = -99.0
		s.plan._ai(f, 0.05)
		if i > 1 and f.order != was_o:
			turns += 1
		was_o = f.order
	ok(turns == 0 and was_o == "attack", "захід у фланг не вагається на межі (%d разів, %s)" % [turns, was_o])
	# стоїть між двома ворогами: пам'ятає, з ким збирався битись, а не вибирає щодумки іншого
	s = duel({"type": "landsknecht", "x": 0, "y": 200}, {"type": "battaglia", "x": -60, "y": 0}, 0.1)
	s.ai_sides = [true, true]
	f = s.forms[0]
	g = s.forms[2]
	var g2 = s.forms[3]
	f.c = Vector2(0, 100)
	g.c = Vector2(-60, 0)
	g2.c = Vector2(60, 0)
	for i in 30: s.tick()          # обох видно
	turns = 0
	var was_f = null
	for i in 20:
		f.c = Vector2(0, 100)
		g.c = Vector2(-60, 0)
		g2.c = Vector2(60, 0.6 if i % 2 == 0 else -0.6)
		f.ai_t = 0.0
		f.target = null
		f.order = "idle"
		s.ai._ai(f, 0.05)
		if i > 0 and f.eyed != was_f:
			turns += 1
		was_f = f.eyed
		f.target = null
	ok(turns == 0, "між двома ворогами не вагається (%d разів)" % turns)
	# обхід своїх: сусід на мить перестав битись — дорогу не міняють
	s = duel({"type": "gendarmes", "x": 0, "y": 100}, {"type": "battaglia", "x": 0, "y": 0}, 0.1)
	f = s.forms[0]
	g = s.forms[1]
	g.c = f.c + Vector2(4, -50)
	g.engaged = true
	g.eng_last = s.t
	var to1: Vector2 = s._beside(f, f.c + Vector2(0, -90))
	g.engaged = false
	var to2: Vector2 = s._beside(f, f.c + Vector2(0, -90))
	ok(to1 != Vector2.INF and to1.distance_to(to2) < 1.0, "сусід на мить вийшов із бою — обхід лишається")
	# іде на постріл, а дорогу заступила своя терція в бою: обходить, а не впирається їй у спину
	seed(dice)
	s = Battle.new()
	s.ai_sides = [false, false]
	Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": "tercio", "x": 0, "y": 150}, {"type": "tercio", "x": 0, "y": 84}],
		"army1": [{"type": "battaglia", "x": 0, "y": -50}, {"type": "arquebus", "x": 0, "y": 60}]}
	s.setup("_t")
	for q in s.forms:
		q.auto = false
		q.alert = false
		q.free = false
		q.morale = 900.0
		if q.side == 1:
			q.fire = false
			s.order_hold(q)
	f = s.forms[0]
	s.order_attack(s.forms[1], s.forms[2], true)
	for i in 200: s.tick()
	s.order_attack(f, s.forms[3], false)
	var y0: float = f.c.y
	for i in 3000:
		if f.c.y < 40.0:
			break
		s.tick()
		for q in s.forms: q.morale = 900.0
	ok(f.c.y < 40.0, "дорогу заступили свої в бою — обходить, а не впирається в спини (пройшла %.0f м)" % (y0 - f.c.y))
	# своя терція попереду стоїть і стріляє — її теж обходять
	s = duel({"type": "tercio", "x": 0, "y": 150}, {"type": "arquebus", "x": 0, "y": 60}, 0.1)
	f = s.forms[0]
	g = s.forms[1]
	g.c = f.c + Vector2(2, -40)
	g.order = "attack"
	g.in_place = true
	ok(s._beside(f, f.c + Vector2(0, -130)) != Vector2.INF, "своїх, що стоять і стріляють, обходять")


# ---------- Стратегічна карта ----------

func _campaign() -> void:
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	Campaign.Chronicle.BOOK = "user://test_chronicle.json"      # справжній запис гравця не чіпаємо й на нього не зважаємо
	if FileAccess.file_exists(Campaign.Chronicle.BOOK): DirAccess.remove_absolute(Campaign.Chronicle.BOOK)
	var c := Campaign.new()
	c.start("milan", 0, dice)
	ok(c.d["towns"].all(func(q): return c.hops("milan", q["id"]) < 99), "кампанія: дорогою дістанешся кожного міста")
	ok(c.d["towns"].all(func(q): return Battle.Lib.raw["maps"].has(q["map"])), "кампанія: кожне місто має поле бою")
	# рух
	var a := c.at("milan", 0)[0] as Dictionary
	var r := c.reach(a)
	ok(r.has("paviia") and not r.has("neapol") and c.go(a, "paviia") and a["at"] == "paviia" and a["moves"] == 1, "кампанія: армія йде дорогою й витрачає кроки")
	c.s["turn"] = 8
	ok(c.road_shut("pass") and not c.road_shut("hill"), "кампанія: взимку перевали закриті")
	c.s["turn"] = 0
	# платня: швейцарці вимагають і йдуть
	c.s["gold"][0] = 0
	for k in c.towns:
		if c.owner(k) == 0: c.s["towns"][k]["looted"] = 5
	c.begin(0)
	var sw: Dictionary = a["squads"][0]
	ok(sw["owed"] == 1 and sw["ask"], "кампанія: без платні швейцарці ставлять вимогу")
	c.s["gold"][0] = 10
	ok(c.settle(0, sw) and not sw["ask"] and c.s["gold"][0] == 0, "кампанія: сплатив борг — вимогу знято")
	var n: int = a["squads"].size()
	c.finish(0)
	ok(a["squads"].size() == n - 1 and sw in a["squads"], "кампанія: хто не дочекався платні, пішов додому")
	# бій і повернення втрат
	c = Campaign.new()
	c.start("milan", 0, dice)
	a = c.at("milan", 0)[0]
	var b := c.at("bolonia", 1)[0] as Dictionary
	b["at"] = "lodi"
	a["squads"][0]["part"] = 0.5
	a["squads"][1]["owed"] = 2
	c.look()
	ok(c.go(a, "lodi") and c.s["fight"]["def"] == b["id"], "кампанія: прийшли до ворожої армії — бій")
	c.call_off()
	ok(c.s["fight"].is_empty() and a["moves"] == 3 and a["at"] == "milan", "кампанія: передумав — наче й не рушав")
	c.go(a, "lodi")
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
	ok(Bridge.side_of(c, 0) == 1 and preload("res://scripts/sim/data_check.gd").map(Battle.BATTLES[Bridge.KEY], Battle.FORMS).is_empty(), "кампанія: з двох армій виходить справна битва")
	var sim = Battle.new()
	sim.setup(Bridge.KEY, dice)
	var mine: Array = sim.side_forms(1)
	ok(absf(mine[0].n0 - Bridge.men(c, a["squads"][0])) <= 2, "кампанія: пошарпаний загін виходить неповним (%d)" % mine[0].n0)
	ok(mine[1].morale0 < mine[0].morale0, "кампанія: без платні б'ються без охоти")
	for i in 100: mine[1].blocks[0].kill_at(0)
	mine[1].losses["shot"] = 100
	sim.winner = 0
	var was: Array = a["squads"].duplicate()
	Bridge.take(c, sim)
	ok(absf(float(was[1]["part"]) - (mine[1].n0 - 80.0) / mine[1].n0) < 0.01, "кампанія: втрати вертаються на карту, частина поранених одужує (%.3f)" % was[1]["part"])
	ok(a["at"] == "marinjano" and b["at"] == "lodi" and c.s["fight"].is_empty(), "кампанія: відбитий вертається, звідки прийшов")
	ok(was[1]["owed"] == 1, "кампанія: після бою найманці тихішають")
	c.s["ask"] = []
	# облога
	b["squads"] = b["squads"].filter(func(q): return q["troop"] != "puhy")
	var need: int = c.walls("lodi")
	for i in need: c.finish(1)
	ok(c.owner("lodi") == 1, "кампанія: місто без помочі здається за %d ходів" % need)
	# запис
	var text := JSON.stringify(c.s)
	var U := preload("res://scripts/data_util.gd")
	ok(JSON.stringify(U.whole(JSON.parse_string(text)), "", true) == JSON.stringify(U.whole(c.s), "", true), "кампанія: запис читається таким самим")
	# чотири війни до кінця: ніхто не застряг, у місті й у полі не лишається мертвих душ
	for q in 4:
		c = Campaign.new()
		c.start("milan", -1, dice * 10 + q)
		var steps := 0
		var fine := true
		while c.s["over"] == -2 and steps < 20000:
			steps += 1
			if c.s["fight"].is_empty(): c.step()
			else: Bridge.auto(c)
			fine = fine and c.s["gold"].min() >= 0 and c.s["armies"].all(func(x): return not x["squads"].is_empty() and x["squads"].size() <= c.d["most_squads"])
		ok(c.s["over"] != -2 and fine, "кампанія: війна комп'ютера проти комп'ютера доходить кінця (%d кроків)" % steps)
	_campaign_envoys()
	_campaign_events()
	_campaign_bands()
	_campaign_bad_war()
	_campaign_states()
	_campaign_court()
	_campaign_italy()
	_campaign_units()
	_campaign_field()
	_campaign_storm()
	_campaign_germany()
	_campaign_chronicle()
	_campaign_home()
	await _campaign_deeds()


## Посольства: дві сторони, один запас людей, слава наймача.
func _campaign_envoys() -> void:
	const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	c.s["gold"] = [200, 200]
	var t := Envoys.state(c, "cantons")
	t["bid"] = [{}, {}]
	t["stock"] = 1
	ok(Envoys.why_not(c, 0, "tyrol", 0) != "" and Envoys.why_not(c, 1, "gelder", 0) != "", "посли: імператорські землі не служать французам, а вигнанці — імператорові")
	ok(Envoys.send(c, 0, "cantons", 0) and c.s["gold"][0] == 186 and not Envoys.send(c, 0, "cantons", 1), "посли: до землі їде один посол за хід")
	Envoys.recall(c, 0, "cantons")
	ok(c.s["gold"][0] == 200, "посли: доки хід не скінчено, посла можна завернути з усіма грошима")
	t["mood"] = [50, 25]
	Envoys.send(c, 0, "cantons", 0)
	Envoys.send(c, 1, "cantons", 2)
	Envoys.settle(c)
	ok(t["wait"] == [0, 1] and t["stock"] == 0 and c.s["gold"][0] == 200, "посли: хто дав більше, того й полк; другому вертають платню")
	t["stock"] = 2
	Envoys.send(c, 0, "cantons", 0)
	t["wait"] = [0, 0]
	Envoys.send(c, 1, "cantons", 0)
	Envoys.settle(c)
	ok(t["wait"] == [1, 0], "посли: з поганою славою звичайної ціни замало")
	# полк приходить на місце збору, а не з повітря
	var n: int = c.armies(0).reduce(func(x, a): return x + a["squads"].size(), 0)
	Envoys.arrive(c, 0)
	ok(t["wait"][0] == 0 and not c.at("bellintsona", 0).is_empty() and c.armies(0).reduce(func(x, a): return x + a["squads"].size(), 0) == n + 1, "посли: найнятий полк збирається в Беллінцоні")
	# не заплатив — удома знають
	var was: int = t["mood"][0]
	var sw: Dictionary = c.at("bellintsona", 0)[0]["squads"][0]
	sw["ask"] = true
	c.finish(0)
	ok(t["mood"][0] == was - 15, "посли: швейцарці пішли без платні — кантони це запам'ятали")
	c = Campaign.new()
	c.start("milan", 0, dice)
	ok(c.s["lands"].size() == 3 and c.towns["bellintsona"].get("hire", []).is_empty(), "посли: у місті швейцарців більше не купиш")


## Події: файл справний, наслідки ті, що на кнопці, вчинки вертаються.
func _campaign_events() -> void:
	const Events := preload("res://scripts/campaign/campaign_events.gd")
	const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	var bad := Events.check(c)
	ok(bad.is_empty(), "події: файл без одруків %s" % [bad])
	c.s["gold"] = [100, 100]
	var a: Dictionary = c.armies(0)[0]
	ok(Events.fit(c, 0, Events.find(c, "pitchforks")).is_empty(), "події: не палив сіл — нема й вил")
	Events.note(c, 0, "raid"); Events.note(c, 0, "raid")
	ok(not Events.fit(c, 0, Events.find(c, "pitchforks")).is_empty() and Events.fit(c, 1, Events.find(c, "pitchforks")).is_empty(), "події: палив двічі — селяни беруться за вила, і лише проти нас")
	ok(Events.fit(c, 0, Events.find(c, "recall")).is_empty(), "події: Комо наше — швейцарців додому не кличуть")
	c.s["towns"]["komo"]["owner"] = 1
	ok(not Events.fit(c, 0, Events.find(c, "recall")).is_empty(), "події: ворог у Комо — кантони кличуть своїх")
	# заскриптоване приходить у свій час і раз
	c.s["turn"] = 6
	c.s["towns"]["komo"]["owner"] = 0
	Events.roll(c, 1)
	ok(c.s["past"][1].has("leo"), "події: у грудні 1521-го помирає папа")
	# вибір гравця: гра чекає, гроші ті самі, що на кнопці
	var who := {"army": a["id"], "squad": a["squads"][0]["id"], "town": ""}
	Events._happen(c, 0, Events.find(c, "loan"), who)
	ok(not c.idle() and c.s["ask"][0]["kind"] == "event", "події: доки не вибрав, хід стоїть")
	var g: int = c.s["gold"][0]
	Events.choose(c, c.s["ask"][0], 0)
	ok(c.idle() and c.s["gold"][0] == g + 25 and "+25" in Events.told(c, 0, Events.find(c, "loan")["options"][0]["do"]), "події: позика прийшла")
	c.s["turn"] = 14
	Events.roll(c, 0)
	ok(c.s["ask"].size() == 1 and c.s["ask"][0]["id"] == "debt", "події: за вісім ходів банкіри приходять по своє")
	c.s["gold"][0] = 5
	ok(Events.why_not(c, c.s["ask"][0], 0) != "" and Events.why_not(c, c.s["ask"][0], 1) == "", "події: нема чим вернути — лишається вказати на двері")
	Events.choose(c, c.s["ask"][0], 1)
	ok(Events.fit(c, 0, Events.find(c, "loan")).is_empty(), "події: хто не вернув, тому більше не позичать")
	var sp := Deeds.spirit(c, a)
	Events.act(c, 0, {"spirit": [6, 2]}, who)
	ok(Deeds.spirit(c, a) == sp + 6.0, "події: дух піднявся")
	c.s["turn"] += 2
	ok(Deeds.spirit(c, a) == sp, "події: і минув за два ходи")
	# за війну події йдуть мало не щоходу, і не самі питання
	var quiet := 0
	var rounds := 0
	for q in 3:
		c = Campaign.new()
		c.start("milan", -1, dice * 7 + q)
		while c.s["over"] == -2:
			if not c.s["fight"].is_empty(): preload("res://scripts/campaign/campaign_battle.gd").auto(c)
			else:
				var t0: int = c.s["turn"]
				var m: int = c.s["n"]
				c.step()
				for l in c.s["log"]:
					if l["n"] > m and l["kind"] == "event" and l["side"] == 0: quiet += 1
				if c.s["turn"] != t0: rounds += 1
	ok(quiet > rounds * 0.75, "події: майже щоходу щось стається (%d за %d ходів)" % [quiet, rounds])


## Кондотьєри: контракт на строк, перекупити можна лише в останній хід, ватага вертається з тими людьми, що лишились.
func _campaign_bands() -> void:
	const Bands := preload("res://scripts/campaign/campaign_bands.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	c.s["gold"] = [200, 200]
	for b in Bands.list(c): Bands.state(c, b["id"])["bid"] = [{}, {}]
	var t := Bands.state(c, "medici")
	t["mood"] = [50, 50]
	ok(Bands.send(c, 0, "medici", 1) and Bands.send(c, 1, "medici", 0), "кондотьєри: вільного кличуть обидва")
	Bands.settle(c)
	ok(t["side"] == 0 and c.s["gold"][1] == 200, "кондотьєри: пішов до того, хто дав більше; другому вернули плату")
	c.s["turn"] += 1
	Bands.arrive(c, 0)
	var l := Bands.squads(c, "medici")
	ok(l.size() == 2 and l[0][0]["side"] == 0 and Bands.why_not(c, 1, "medici", 2) != "", "кондотьєри: ватага при війську, і серед контракту її не перекупиш")
	l[0][1]["part"] = 0.6
	c.s["turn"] = int(t["till"]) - 1
	ok(Bands.last_turn(c, "medici") and Bands.send(c, 1, "medici", 2) and Bands.send(c, 0, "medici", 0), "кондотьєри: в останній хід слухає всіх")
	Bands.settle(c)
	ok(t["side"] == 1 and Bands.squads(c, "medici").is_empty(), "кондотьєри: перекупили — ватага пішла з нашого війська")
	c.s["turn"] += 1
	Bands.arrive(c, 1)
	l = Bands.squads(c, "medici")
	ok(l.size() == 2 and l[0][0]["side"] == 1 and absf(float(l[0][1]["part"]) - 0.6) < 0.01, "кондотьєри: до ворога стала з тими людьми, що лишились")
	for x in l: x[0]["squads"].erase(x[1])
	Bands.settle(c)
	ok(t["side"] == -1 and Bands.why_not(c, 0, "medici", 0) == "Капітан набирає нових людей", "кондотьєри: ватага полягла — капітан набирає нову")
	for i in 8: Bands.settle(c)
	ok(Bands.why_not(c, 0, "medici", 0) == "", "кондотьєри: і за кілька ходів знов на ринку")


## Погана війна: швейцарці проти ландскнехтів — без полону, якщо капітани не домовились.
func _campaign_bad_war() -> void:
	const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	var left: Array = []
	var worth: Array = []
	for deal in 2:
		var c := Campaign.new()
		c.start("milan", 0, dice)
		var a: Dictionary = c.armies(0)[0]
		var b: Dictionary = c.armies(1)[0]
		c.s["armies"] = [a, b]
		a["at"] = "lodi"; b["at"] = "kremona"
		c.s["gold"] = [100, 0]
		c._meet(a, b, "kremona", "lodi", false)
		ok(Deeds.bad_war(c) and Deeds.hate(c, a["squads"][0]) > 0.0 and Deeds.hate(c, a["squads"][2]) == 0.0, "погана війна: дух вищий у швейцарців, а не в жандармів")
		if deal == 1:
			ok(Deeds.truce(c, 0) and c.s["gold"][0] == 92 and not Deeds.bad_war(c), "погана війна: заплатив капітанам — звичайний бій")
		var lands: Dictionary = b["squads"].filter(func(q): return q["troop"] == "lands")[0]
		var spaniard: Dictionary = b["squads"][0]
		var parts := {}
		for q in a["squads"] + b["squads"]: parts[q["id"]] = 0.8
		c.finish_fight(1, parts)
		left.append([float(lands["part"]), float(spaniard["part"])])
		worth.append(int(c.s["ask"][0]["worth"]) if not c.s["ask"].is_empty() else 0)
		if deal == 0:
			ok(Deeds.feud(c) == 1 and c.s["notes"][1].has("slain"), "погана війна: ворожнеча росте, і вдома про це знають")
			c.s["turn"] += 10
			ok(Deeds.feud(c) == 0, "погана війна: за п'ять місяців кров холоне")
	ok(absf(left[0][0] - 0.32) < 0.01 and absf(left[1][0] - 0.8) < 0.01 and left[0][1] == left[1][1], "погана війна: розбитих ландскнехтів добили, іспанців — ні (%s)" % [left])
	ok(worth[0] <= worth[1], "погана війна: за вирізаних викупу нема (%d проти %d)" % worth)


## Держави осторонь: союз дає гроші й дорогу, чужа земля гризе, наклеп псує.
func _campaign_states() -> void:
	const States := preload("res://scripts/campaign/campaign_states.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	c.s["gold"] = [300, 300]
	for q in States.list(c): States.state(c, q["id"])["bid"] = [{}, {}]
	var v := States.state(c, "venice")
	ok(States.friend(c, "verona") == 0 and States.friend(c, "milan") == -1, "держави: на початку Венеція з французами")
	var rich := c.income(0)
	v["mood"] = [66, 48]
	ok(States.doubt(c, 1, "venice", 0) != "" and States.doubt(c, 1, "venice", 2) != "" , "держави: чужого союзника самими грошима не купиш")
	v["mood"] = [50, 62]
	ok(States.send(c, 1, "venice", 0), "держави: посол їде")
	States.settle(c)
	ok(v["with"] == 1 and c.income(0) == rich - 3, "держави: перейшла до імперців, і гроші з нею")
	v["mood"] = [50, 30]
	States.settle(c)
	ok(v["with"] == -1, "держави: зневірилась — союзу кінець")
	# Савойя й перевал
	ok(States.toll(c, 0, "hrenobl", "turyn", "pass") == 3, "держави: нейтральна Савойя пускає за звичну ціну")
	States.state(c, "savoy")["with"] = 0
	ok(States.toll(c, 0, "hrenobl", "turyn", "pass") == 2 and States.toll(c, 1, "hrenobl", "turyn", "pass") == 99, "держави: союзна Савойя своїм ближча, ворогові закрита")
	# топтати чуже
	var b: Dictionary = c.armies(1)[0]
	c.s["armies"] = [b]
	b["at"] = "verona"
	v["mood"] = [60, 40]
	States.trample(c, 1)
	ok(v["mood"][1] == 38 and float(b["squads"][0]["part"]) == 1.0, "держави: на нейтральній землі військо лише псує довіру")
	v["with"] = 0
	States.trample(c, 1)
	ok(v["mood"][1] == 34 and float(b["squads"][0]["part"]) < 1.0, "держави: на землі ворожого союзника ще й тане")
	# страдіоти приходять від союзника й ідуть разом із ним
	var a := c.raise(0, "milan", "Лотрек")
	a["at"] = "krema"
	a["squads"].append(c.squad("swiss"))
	c.s["turn"] = 13
	States.arrive(c, 0)
	ok(a["squads"].size() == 2 and c.troop(a["squads"][1])["pay"] == 0, "держави: Венеція шле страдіотів, платні не просять")
	v["mood"][0] = 10
	States.settle(c)
	ok(a["squads"].size() == 1, "держави: союзу кінець — страдіоти пішли додому")


## Двір: каса раз на пів року, довіра за справи, обіцянки з ціною.
## Уся Італія: вільний рух полем, завдання двору, держави у війні.
func _campaign_italy() -> void:
	var c := Campaign.new()
	c.start("italy", 0, dice)
	c.s["ask"].clear()
	ok(c.free and c.towns.size() > 90 and c.nodes.size() > 2000, "Італія: земля ціла (%d міст, %d вузлів)" % [c.towns.size(), c.nodes.size()])
	var go: Dictionary = c.reach({"side": 1, "at": "milan", "moves": 9999, "shut": false, "squads": []}, 260)
	var cut: Array = ["rym", "neapol", "bari", "lechche", "redzho", "palermo", "syrakuza", "trento", "nitstsa"].filter(func(k): return not go.has(k))
	ok(cut.is_empty(), "Італія: від Мілана суходолом доходять усюди %s" % [cut])
	# поле
	var a: Dictionary = c.armies(0)[0]
	c.s["armies"] = [a]
	c.look()
	var way: Dictionary = c.reach(a)
	var field: Array = way.keys().filter(func(k): return not c.towns.has(k))
	ok(field.size() > 15, "вільний рух: у поле можна (%d місць)" % field.size())
	field.sort_custom(func(x, y): return way[x]["cost"] > way[y]["cost"])
	var was: int = a["moves"]
	c.go(a, field[0])
	ok(a["at"] == field[0] and a["moves"] == was - int(way[field[0]]["cost"]), "вільний рух: став посеред поля, кроки списано")
	ok(c.place(a["at"])["map"] != "" and c.place(a["at"])["name"] != "", "вільний рух: є де битись — %s" % c.place(a["at"])["name"])
	# ворог поруч спиняє
	a["moves"] = 12
	var near: String = c.ways[a["at"]].filter(func(w): return not c.towns.has(w[0]))[0][0]
	var free_way: int = c.reach(a).size()
	var b: Dictionary = c.raise(1, near, "Сторож")
	b["squads"].append(c.squad("lands", "Ландскнехти", 1))
	c.look()
	ok(c.reach(a).has(near) and c.reach(a).size() < free_way, "вільний рух: повз ворожий табір не пройдеш (%d замість %d)" % [c.reach(a).size(), free_way])
	# завдання
	c.start("italy", 0, dice)
	const Tale := preload("res://scripts/campaign/campaign_tale.gd")
	ok(c.s["ask"].any(func(q): return q["kind"] == "story") and Tale.now(c, 0)["id"] == "f1", "двір: перше завдання з розповіддю")
	c.s["ask"].clear()
	var g: int = c.s["gold"][0]
	c.s["turn"] = 7
	Tale.begin(c, 0)
	ok(c.s["gold"][0] == g + 30 and Tale.now(c, 0)["id"] == "f2", "двір: утримав Мілан — нагорода й друге завдання")
	c.s["turn"] = 17
	Tale.begin(c, 0)
	ok(c.s["gold"][0] == g + 30 and Tale.now(c, 0)["id"] == "f3" and Tale.marks(c, 0) == ["mantuia"], "двір: прогавив — без грошей, далі Мантуя")
	# держава береться за зброю
	const S := preload("res://scripts/campaign/campaign_states.gd")
	var n := c.armies(0).size()
	S.state(c, "venice")["with"] = 0
	S.state(c, "venice")["mood"][0] = 90
	S.arrive(c, 0)
	var host: Array = c.armies(0).filter(func(x): return x["squads"].any(func(q): return q.get("host", "") == "venice"))
	ok(c.armies(0).size() == n + 1 and host.size() == 1 and c.pay_of(0) == c.armies(0).filter(func(x): return x != host[0]).reduce(func(x, q): return x + q["squads"].reduce(func(y, w): return y + c.wage(w), 0), 0), "держави: Венеція виводить своє військо, платні не просить")
	S.arrive(c, 0)
	ok(c.armies(0).size() == n + 1, "держави: друге військо щоходу не з'являється")


## Роди війська карти: кожен є в бою, карта знає, хто він, і ставить де слід.
## Підмога, що не встигла, лишається ціла; штурм: проломів стільки, скільки наробила облога, а місто падає того ж дня.
func _campaign_storm() -> void:
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	const Check := preload("res://scripts/sim/data_check.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	var a: Dictionary = c.at("milan", 0)[0]
	var les: Dictionary = c.at("parma", 0)[0]
	var col: Dictionary = c.at("bolonia", 1)[0]
	col["at"] = "piachentsa"; a["at"] = "lodi"; a["moves"] = 3; les["at"] = "fiorentsuola"
	c.look()
	c.go(a, "piachentsa")
	var was: Array = les["squads"].map(func(q): return [q["id"], float(q["part"])])
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
	var sim := Battle.new()
	sim.setup(Bridge.KEY, dice)
	sim.winner = 1
	Bridge.take(c, sim)
	sim.close()
	var now: Dictionary = {}
	for x in c.armies(0): for q in x["squads"]: now[q["id"]] = float(q["part"])
	ok(was.all(func(q): return absf(now.get(q[0], 0.0) - q[1]) < 0.01), "штурм: підмога, що не встигла на поле, вернулась ціла (%s → %s)" % [was, was.map(func(q): return now.get(q[0], -1.0))])
	# комп'ютер облягає Мілан
	var siege := func(share: float) -> Array:
		c.start("milan", 0, dice)
		var us: Dictionary = c.at("milan", 0)[0]
		var they: Dictionary = c.at("bolonia", 1)[0]
		us["shut"] = true
		us["squads"] = us["squads"].slice(0, 4)
		they["at"] = "milan"; they["moves"] = 3
		c.look()
		c.s["towns"]["milan"]["siege"] = ceili(share * c.walls("milan"))
		return [us, they]
	var two: Array = siege.call(0.2)
	ok(c.why_not_storm(two[1]) != "" and not c.storm(two[1]) and c.s["fight"].is_empty(), "штурм: цілого муру не штурмують")
	for i in 3:
		two = siege.call([0.35, 0.65, 0.9][i])
		ok(c.storm(two[1]), "штурм: мур пробито — можна (%s)" % c.why_not_storm(two[1]))
		var sp: Dictionary = Bridge.spec(c)
		ok(sp["walls"][0]["gaps"].filter(func(g): return g["hp"] == 0).size() == i + 1 and not sp.has("mine") and Check.map(sp, Battle.FORMS).is_empty(), "штурм: проломів %d %s" % [i + 1, Check.map(sp, Battle.FORMS)])
		if i == 0: ok(Bridge.odds(c) > 0.0 and not c.can_decline(), "штурм: із міста відступати нікуди")
	var few: float = Bridge.odds(c)
	c.s["towns"]["milan"]["siege"] = ceili(0.35 * c.walls("milan"))
	ok(Bridge.odds(c) < few, "штурм: один пролом боронити легше, ніж три (%.2f і %.2f)" % [Bridge.odds(c), few])
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
	sim = Battle.new()
	sim.ai_sides = [true, true]
	sim.setup(Bridge.KEY, dice)
	ok(sim.fort.on and sim.fort.ours(0), "штурм: на полі мур, і він наш")
	sim.winner = 1
	Bridge.take(c, sim)
	sim.close()
	ok(c.owner("milan") == 1 and c.s["fight"].is_empty() and c.at("milan", 0).is_empty() and two[1]["at"] == "milan", "штурм: узяли пролом — місто впало того ж дня")
	two = siege.call(0.65)
	var mark: int = c.s["towns"]["milan"]["siege"]
	c.storm(two[1])
	Bridge.auto(c, 0)
	ok(c.owner("milan") == 0 and two[0]["shut"] and c.s["towns"]["milan"]["siege"] == mark and (two[1]["squads"].is_empty() or two[1]["at"] == "milan"), "штурм: відбили — місто тримається, облога стоїть")
	two = siege.call(0.65)
	c.storm(two[1])
	c.call_off()
	ok(two[1]["moves"] == 3 and c.s["fight"].is_empty(), "штурм: можна передумати")


func _campaign_field() -> void:
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	const Check := preload("res://scripts/sim/data_check.gd")
	var c := Campaign.new()
	c.start("rhine", 0, dice, {})
	var q: Dictionary = c.squad("drahuny")
	ok(c.troop(q)["type"] == "dragoons" and Bridge.men(c, q) == 80, "поле: драгунів вісімдесят, а не сто шістдесят (%d)" % Bridge.men(c, q))
	q["part"] = 0.5
	c.s["lore"] = [["thin", "sabre"], []]
	c.armies(0)[0]["squads"].append(q)
	var row: Dictionary = Bridge._squad(c, c.armies(0)[0], q, Vector2.ZERO, "advance")
	ok(row["set"]["blocks"][0]["n"] == row["set"]["blocks"][1]["n"], "поле: верхи й пішки їх порівну")
	for key in ["bohemia", "germany", "rhine"]:
		c.start(key, 0, dice, {})
		ok(c.d["troops"]["kirasyry"]["type"] == "cuirassiers" and c.d["troops"]["finy"]["type"] == "swedes" and c.d["troops"]["mushketery"]["type"] == "musketeers", "%s: пізні роди справжні" % key)
	var fight := func(w: Dictionary) -> Dictionary:
		c.start("milan", 0, dice)
		c.s["fight"] = {"att": c.at("milan", 0)[0]["id"], "def": c.at("bolonia", 1)[0]["id"], "at": "lodi", "from": "milan", "sortie": false, "ambush": false, "ford": false, "aid": [{}, {}]}.merged(w, true)
		return Campaign.Bridge.spec(c)
	var trap: Dictionary = fight.call({"ambush": true})
	ok(trap["surprise"] == 1 and trap["army1"].all(func(x): return x["turn"] == -75) and trap["army0"].all(func(x): return not x.has("turn")) and Check.map(trap, Battle.FORMS).is_empty(), "поле: у засідці той, хто йшов, стоїть боком і не шикується")
	c.start("milan", 0, dice)
	c.s["fight"] = {"att": c.at("milan", 0)[0]["id"], "def": c.at("bolonia", 1)[0]["id"], "at": "lodi", "from": "milan", "sortie": false, "ambush": false, "ford": true, "aid": [{}, {}]}
	var wide: Array = []
	for k in c.towns:
		c.s["fight"]["at"] = k
		var s: Dictionary = Bridge.spec(c)
		if s.has("rivers") and s["desc"].contains("броди"): wide.append(k)
		if not Check.map(s, Battle.FORMS).is_empty(): ok(false, "поле: переправа коло %s з помилками" % k)
	ok(wide.size() > 5, "поле: на рівному переправа — справжня річка (%d місць із %d)" % [wide.size(), c.towns.size()])
	c.s["fight"]["at"] = wide[0]
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
	var sim = Battle.new()
	sim.ai_sides = [true, true]
	sim.setup(Bridge.KEY, dice)
	var over := false
	while sim.t < 200.0 and not sim.done and not over:
		sim.tick()
		sim.events.clear()
		over = sim.side_forms(1).any(func(f): return not f.is_gen and f.c.y > 12.0)
	ok(over, "поле: хто йде, переходить річку сам (%.0f с)" % sim.t)
	sim.close()


func _campaign_units() -> void:
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	const Air := preload("res://scripts/campaign/campaign_sky.gd")
	for key in ["milan", "italy"]:
		var d := Campaign.file(key)
		var bad: Array = d["troops"].keys().filter(func(k): return not FileAccess.file_exists("res://data/units/%s.json" % d["troops"][k].get("want", d["troops"][k]["type"])))
		ok(bad.is_empty(), "роди %s: усі є в бою %s" % [key, bad])
		var used: Array = []
		for t in d["towns"]: used += t.get("hire", []).map(func(h): return h["troop"])
		for a in d["armies"]: used += a["squads"].map(func(q): return q["troop"])
		bad = used.filter(func(k): return not d["troops"].has(k))
		ok(bad.is_empty() and ["pihota", "italiitsi", "arbalety", "hinety", "lehki"].all(func(k): return k in used), "роди %s: нові можна найняти, зайвих нема %s" % [key, bad])
	var arms: Array = []
	for t in ["crossbows", "ginetes", "light_horse", "italians", "gascons", "battery", "mounted_arquebus"]: arms.append(Bridge.arm(t))
	ok(arms == ["shot", "cav", "cav", "foot", "foot", "gun", "cav"], "роди: карта сама знає, хто піхота, хто вершник")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	var a: Dictionary = c.armies(0)[0]
	var b: Dictionary = c.armies(1)[0]
	b["squads"] = ["hinety", "gendarmes", "arbalety", "italiitsi", "puhy"].map(func(k): return c.squad(k))
	c.s["fight"] = {"att": a["id"], "def": b["id"], "at": b["at"], "from": a["at"], "aid": [{}, {}], "ambush": false, "sortie": false}
	var at := {}
	for q in Bridge._line(c, b, "hold"): at[q["type"]] = Vector2(q["x"], q["y"])
	ok(absf(at["ginetes"].x) >= 150.0 and absf(at["gendarmes"].x) >= 150.0 and at["crossbows"].y < at["italians"].y and at["battery"].y > at["italians"].y, "роди: легкі коні на крилі, арбалети попереду %s" % [at])
	while Air.at(c, "krema") != "rain": c.s["sky"] += 1
	ok(Air.dim(c, "krema", [c.squad("arbalety")]) == 1.0 and Air.dim(c, "krema", [c.squad("arkebuzy")]) < 0.8, "роди: у дощ арбалети б'ють, аркебузи мокнуть")


## Тридцятилітня війна: край годує й порожніє, зима, великі полководці, князі міняють бік.
func _campaign_germany() -> void:
	const Feed := preload("res://scripts/campaign/campaign_feed.gd")
	const States := preload("res://scripts/campaign/campaign_states.gd")
	const Events := preload("res://scripts/campaign/campaign_events.gd")
	var c := Campaign.new()
	c.start("germany", 0, dice)
	c.s["ask"].clear()
	ok(Events.check(c).is_empty() and Events.list(c).size() > 40, "німці: події цілі %s" % [Events.check(c)])
	var go: Dictionary = c.reach({"side": 0, "at": "shtettin", "moves": 9999, "shut": false, "squads": []}, 300)
	var cut: Array = c.towns.keys().filter(func(k): return k != "shtettin" and not go.has(k))
	ok(cut.is_empty(), "німці: від Штеттіна доходять усюди %s" % [cut])
	ok(c.year() == 1630 and c.month() == 7 and c.s["log"][0]["text"].begins_with("Літо 1630"), "німці: війна починається влітку 1630-го")
	# край
	var a: Dictionary = c.armies(0)[0]
	ok(a["lead"] == "Густав Адольф" and a["moves"] == int(c.d["points"]) + 2, "німці: король ходить швидше")
	c.s["armies"] = [a]
	var full := Feed.gain(c, a)
	var g: int = c.s["gold"][0]
	Feed.begin(c, 0)
	ok(full > 8 and c.s["gold"][0] == g + full and Feed.store(c, "shtettin") < 1.0, "край: годує військо (+%d) і порожніє" % full)
	c.s["towns"]["shtettin"]["store"] = 100
	var was: float = a["squads"][0]["part"]
	Feed.begin(c, 0)
	ok(float(a["squads"][0]["part"]) < was and Feed.gain(c, a) < full / 3, "край: спустошений не годує, люди голодують")
	c.s["turn"] = 11                         # середина грудня
	ok(Feed.winter(c), "зима: настала")
	c.s["towns"]["shtettin"]["store"] = 1000
	for q in a["squads"]: q["part"] = 0.8
	Feed.begin(c, 0)
	ok(float(a["squads"][0]["part"]) > 0.8, "зима: на квартирах одужують")
	a["at"] = "pazevalk"
	c.s["towns"]["pazevalk"]["store"] = 1000
	for q in a["squads"]: q["part"] = 0.8
	a["still"] = 0
	Feed.begin(c, 0)
	ok(float(a["squads"][0]["part"]) < 0.8, "зима: просто неба мерзнуть")
	var n := Feed.store(c, "ulm")
	c.s["towns"]["ulm"]["store"] = 500
	Feed.begin(c, 0)
	ok(Feed.store(c, "ulm") == 0.5 and n == 1.0, "зима: земля не росте")
	# вільне місто й княже
	c.start("germany", 0, dice)
	ok(c.prey("mahdeburh", 1) and c.prey("mahdeburh", 0) and not c.prey("leiptsyh", 0) and not c.prey("miunkhen", 1) and c.prey("miunkhen", 0), "німці: вільне місто бере хто дужчий, нічийного князя не чіпають, союзника ворога — можна")
	var b: Dictionary = c.armies(1)[0]
	c.s["armies"] = [b]
	b["at"] = "halle"
	for i in 9:
		if c.owner("halle") == 1: break
		c.finish(1)
	ok(c.owner("halle") == 1, "німці: вільне місто здається облозі")
	# князь міняє бік разом із військом
	c.start("germany", 0, dice)
	c.s["ask"].clear()
	var t := States.state(c, "saxony")
	t["with"] = 0
	t["mood"] = [80, 20]
	c.s["turn"] = 20
	States._march(c, 0, States.find(c, "saxony"))
	t["mood"] = [84, 20]
	States._march(c, 0, States.find(c, "saxony"))
	var host: Array = c.armies(0).filter(func(x): return x["lead"] == "Ганс Георг фон Арнім")
	ok(host.size() == 1, "князі: Саксонія вивела військо")
	t["mood"] = [40, 60]
	States.settle(c)
	ok(t["with"] == 1 and host[0]["side"] == 1, "князі: Саксонія перейшла до ворога, і військо з нею")
	ok(States.doubt(c, 0, "saxony", 2) != "", "князі: щойно вирішивши, назад не бігають")
	c.s["towns"]["leiptsyh"]["owner"] = 0
	ok(States.heir(c, "leiptsyh", 1) == -1 and States.heir(c, "leiptsyh", 0) == 0, "князі: союзникові місто вертають")
	# смерть короля
	c.start("germany", 0, dice)
	c.s["ask"].clear()
	a = c.armies(0)[0]
	b = c.armies(1)[0]
	b["at"] = "pazevalk"
	c.s["fight"] = {"att": a["id"], "def": b["id"], "at": "pazevalk", "from": a["at"], "aid": [{}, {}], "ambush": false, "sortie": false}
	var trust: int = c.Court.state(c, 0)["trust"]
	c.finish_fight(1, {}, [a["id"]])
	ok(c.Court.state(c, 0)["trust"] == trust - 15 and c.s["ask"].any(func(q): return q["kind"] == "fell") and c.Deeds.spirit(c, a) > 8.0, "полководці: короля вбито — двір у жалобі, військо мститься")
	c.s["turn"] = 3
	ok(not Events.fit(c, 0, Events.find(c, "heilbronn")).is_empty(), "полководці: далі канцлер скликає Гайльбронн")
	# прихід Валленштайна
	var k: int = c.armies(1).size()
	Events.act(c, 1, {"come": Events.find(c, "recall")["options"][0]["do"]["come"]}, {"army": -1, "squad": -1, "town": ""})
	ok(c.armies(1).size() == k + 1 and c.armies(1).any(func(x): return x["lead"] == "Альбрехт Валленштайн"), "полководці: Валленштайн вернувся")


func _campaign_court() -> void:
	const Court := preload("res://scripts/campaign/campaign_court.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	c.s["armies"] = [c.armies(0)[0], c.armies(1)[0]]
	var t := Court.state(c, 0)
	ok(int(t["due"]) == 12 and Court.left(c, 0) == 11 and Court.spare(c, 0) < int(c.s["gold"][0]), "двір: каса дана на пів року, і частину треба берегти")
	var g: int = c.s["gold"][0]
	c.s["turn"] = 1
	Court.begin(c, 0)
	ok(c.s["gold"][0] == g, "двір: щоходу більше не платить")
	# суд
	c.s["towns"]["mantuia"]["owner"] = 0
	c.Events.note(c, 0, "win")
	var rows := Court.verdict(c, 0)
	ok(rows.any(func(q): return q[0] == "Узято міст: 1" and q[1] == 6) and rows.any(func(q): return q[0] == "Виграно битв: 1" and q[1] == 4), "двір: хвалить за міста й битви %s" % [rows])
	c.s["turn"] = 12
	Court.begin(c, 0)
	ok(t["trust"] == 66 and c.s["ask"].size() == 1 and c.s["gold"][0] + int(c.s["late"][0]) == g + Court.grant(c, 0), "двір: довіра зросла, і каса разом із нею (%d)" % t["trust"])
	# обіцянка
	g = c.s["gold"][0]
	Court.choose(c, c.s["ask"][0], "win")
	ok(c.s["gold"][0] > g and c.idle(), "двір: за обіцянку дають наперед")
	c.Events.note(c, 0, "win")
	c.s["turn"] = 13
	Court.begin(c, 0)
	ok(t["pledge"].is_empty() and t["trust"] == 78, "двір: слово дотримано — одразу довіра")
	t["pledge"] = {"kind": "town", "town": "bolonia", "till": 24, "had": 0}
	c.s["turn"] = 23
	Court.begin(c, 0)
	ok(not t["pledge"].is_empty(), "двір: доки строк не вийшов, чекають")
	var was: int = t["trust"]
	t["due"] = 99
	c.s["turn"] = 24
	Court.begin(c, 0)
	ok(t["pledge"].is_empty() and t["trust"] == was - 18, "двір: зірвав обіцянку — заплатив довірою")
	ok(Court.beg(c, 0) and not Court.beg(c, 0) and t["trust"] == was - 26, "двір: просити ще можна раз, і коштує це довіри")


func _campaign_deeds() -> void:
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
	var fresh := func() -> Campaign:
		var q := Campaign.new()
		q.start("milan", 0, dice)
		return q
	var c: Campaign = fresh.call()
	var a: Dictionary = c.at("milan", 0)[0]
	var les: Dictionary = c.at("parma", 0)[0]
	var col: Dictionary = c.at("bolonia", 1)[0]
	# туман і засідка
	ok(c.sees(0, col) and not c.sees_town(0, "trento"), "вчинки: видно на дві дороги, далі туман")
	col["at"] = "bresha"; col["mode"] = "ambush"; c.look()
	ok(not c.sees(0, col) and c.known_foe("bresha", 0).is_empty(), "вчинки: засідки не видно")
	a["moves"] = 5
	ok(c.go(a, "bresha") and c.s["fight"].get("ambush", false) and not c.s["fight"].has("was") and not c.can_decline(), "вчинки: наступив на засідку — бій, і вже не передумаєш")
	var sp := Bridge.spec(c)
	ok(sp["spirit"][1] < 0 and preload("res://scripts/sim/data_check.gd").map(sp, Battle.FORMS).is_empty(), "вчинки: засідка б'є по духу того, хто йшов")
	# режими
	c = fresh.call(); a = c.at("milan", 0)[0]
	ok(not c.reach(a).has("mantuia") and Deeds.set_mode(c, a, "march") and a["moves"] == 5 and not Deeds.may_mode(c, a, "camp"), "вчинки: марш-кидок — п'ять кроків, і другого режиму вже не візьмеш")
	ok(Deeds.spirit(c, a) < 0.0, "вчинки: на марші люди втомлені")
	# погода: одна й та сама для того самого зерна, прогноз частіше правдивий, на полі — те, що на карті
	const Air := preload("res://scripts/campaign/campaign_sky.gd")
	c = fresh.call(); a = c.at("milan", 0)[0]; col = c.at("bolonia", 1)[0]
	var right := 0
	var kinds := {}
	for i in 300:
		c.s["sky"] = i
		c.s["turn"] = i % 90
		kinds[Air.at(c, "milan")] = true
		var said := Air.omen(c, "milan")
		c.s["turn"] += 1
		right += int(said == Air.at(c, "milan"))
	ok(right > 210 and right < 285 and kinds.size() == 4, "вчинки: прогноз погоди здебільшого справджується (%d із 300)" % right)
	var wet_n := 0
	var fog_n := 0
	for i in 300:
		c.s["sky"] = i
		wet_n += int(Air.over(c, 1, 2) == "rain") - int(Air.over(c, 1, 20) == "rain")      # жовтень і липень
		fog_n += int(Air.over(c, 1, 8) == "fog") - int(Air.over(c, 1, 2) == "fog")         # січень і жовтень
	ok(wet_n > 30 and fog_n > 30, "вчинки: восени більше дощів, узимку — туманів (%+d, %+d)" % [wet_n, fog_n])
	c = fresh.call(); a = c.at("milan", 0)[0]; col = c.at("bolonia", 1)[0]
	col["at"] = "krema"; a["at"] = "lodi"; a["moves"] = 3; c.look()
	while Air.at(c, "krema") != "rain": c.s["sky"] += 1
	c.go(a, "krema")
	var field := Bridge.spec(c)
	ok(float(field["weather"][0][1]) > 0.5 and field["marshes"].size() > 0, "вчинки: на карті дощ і болото — на полі теж")
	for t in ["mantuia", "kazal", "krema", "verchelli", "kodono"]:
		ok(not Air.marshes(preload("res://scripts/sim/library.gd").field(c.towns[t]["map"])).is_empty(), "вчинки: болоту під містом %s є де лягти" % t)
	ok(Air.dim(c, "krema", [c.squad("arkebuzy")]) < Air.dim(c, "krema", [c.squad("lands")]), "вчинки: дощ шкодить стрільцям, а не пікам")
	# хто вийшов із бою, вертається на карту живим
	Battle.BATTLES[Bridge.KEY] = field
	var gone = Battle.new()
	gone.setup(Bridge.KEY, dice)
	for x in gone.forms:
		if x.side == 1 and not x.is_gen:
			x.saved = x.men(); x.gone = true
			for b in x.blocks: b.n = 0
	gone.winner = 0
	Bridge.take(c, gone)
	ok(a["squads"].size() > 0 and a["squads"].all(func(q): return float(q["part"]) > 0.95), "вчинки: загони, що вийшли з бою, лишаються у війську")
	# відрізані: спершу попередження, тоді хід без платні; прорвались — платять
	c = fresh.call(); a = c.at("milan", 0)[0]
	c.s["armies"] = [a]; a["at"] = "krema"; c.s["gold"][0] = 500
	c.s["states"]["venice"]["with"] = -1     # земля союзника годувала б
	for t in c.towns:
		if c.owner(t) == 0 and t != "krema": c.s["towns"][t]["owner"] = 1
	c.begin(0)
	ok(a["cut"] == 1 and a["squads"].all(func(q): return q["owed"] == 0), "вчинки: шлях перетято — перший хід лише попередження")
	c.begin(0)
	ok(c.cut(a) and a["squads"].all(func(q): return q["owed"] == 1) and not c.settle(0, a["squads"][0]), "вчинки: відрізаним платня не доходить, хоч скарбниця й повна")
	c.s["towns"]["lodi"]["owner"] = 0
	c.begin(0)
	ok(a["cut"] == 0 and a["squads"].all(func(q): return q["owed"] == 0), "вчинки: шлях відкрито — борги сплачено")
	# малі місця: порожнє береш проходом, замок спиняє, через річку важче
	c = fresh.call(); col = c.at("bolonia", 1)[0]
	c.s["armies"] = [col]; col["at"] = "piachentsa"; col["moves"] = 3
	c.s["towns"]["piachentsa"]["owner"] = 1; c.s["towns"]["lodi"]["owner"] = 1; c.look()
	ok(c.go(col, "lodi") and c.owner("kodono") == 1 and col["at"] == "lodi", "вчинки: застава дорогою міняє господаря, і походу це не спиняє")
	col["at"] = "marinjano"; col["moves"] = 3; col["mode"] = ""
	ok(not c.reach(col).get("paviia", {"from": ""})["from"] == "binasko", "вчинки: замок заступає дорогу")
	ok(c.go(col, "binasko") and c.owner("binasko") == 0 and col["moves"] == 0, "вчинки: замок проходом не візьмеш")
	c.finish(1)
	ok(c.owner("binasko") == 1 and c.s["ask"].is_empty(), "вчинки: замок здається після облоги, без контрибуцій")
	c = fresh.call(); a = c.at("milan", 0)[0]; col = c.at("bolonia", 1)[0]
	col["at"] = "piachentsa"; a["at"] = "kodono"; a["moves"] = 3; c.look()
	ok(c.go(a, "piachentsa") and c.s["fight"]["ford"], "вчинки: удар через річку")
	var wet := Bridge.odds(c)
	ok(Bridge.spec(c)["spirit"][1] < 0, "вчинки: після переправи дух нижчий")
	c.s["fight"]["ford"] = false
	ok(Bridge.odds(c) > wet, "вчинки: через річку шанси гірші")
	# плюндрування
	c = fresh.call(); les = c.at("parma", 0)[0]
	col = c.at("bolonia", 1)[0]
	ok(Deeds.why_not_raid(c, les, "bolonia") != "", "вчинки: під носом у війська не пограбуєш")
	col["at"] = "trento"; c.look()
	var g: int = c.s["gold"][0]
	var was_income := c.income(1)
	ok(Deeds.raid(c, les, "bolonia") and c.s["gold"][0] > g and c.income(1) < was_income and les["moves"] == 0 and les["at"] == "parma", "вчинки: спустошив околиці — здобич нам, їм ходи без доходу")
	# підмога
	c = fresh.call(); a = c.at("milan", 0)[0]; les = c.at("parma", 0)[0]; col = c.at("bolonia", 1)[0]
	col["at"] = "piachentsa"; c.look()
	a["at"] = "lodi"; a["moves"] = 3; les["at"] = "fiorentsuola"
	ok(c.go(a, "piachentsa") and c.s["fight"]["aid"][0]["army"] == les["id"], "вчинки: армія із сусіднього міста йде на поміч")
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
	var sim = Battle.new()
	sim.setup(Bridge.KEY, dice)
	var late: Array = sim.late.awaited(1)
	ok(late.size() == 3 and late.all(func(f): return not f in sim.forms and absf(f.c.y) > 250.0), "вчинки: підмоги на початку бою ще нема, вона в дорозі (%d)" % late.size())
	sim.winner = 1
	late[0].blocks[0].kill_at(0); late[0].losses["shot"] = 60
	for i in 59: late[0].blocks[0].kill_at(0)
	Bridge.take(c, sim)
	ok(float(les["squads"][0]["part"]) < 1.0, "вчинки: втрати підмоги лягають на її армію")
	# полонені
	c = fresh.call(); a = c.at("milan", 0)[0]; col = c.at("bolonia", 1)[0]
	Deeds.captives(c, a, col["id"], 0, 25.0)
	ok(c.s["ask"].size() == 1 and not c.idle() and not c.go(a, "paviia"), "вчинки: доки не вирішив долю полонених, наказів нема")
	g = c.s["gold"][0]
	var foe_gold: int = c.s["gold"][1]
	Deeds.choose(c, c.s["ask"][0], "ransom")
	ok(c.idle() and c.s["gold"][0] == g + 20 and c.s["gold"][1] == foe_gold - 10, "вчинки: викуп нам, половину його платить ворог")
	a["squads"][0]["part"] = 0.5
	Deeds.captives(c, a, col["id"], 0, 25.0)
	Deeds.choose(c, c.s["ask"][0], "recruit")
	ok(float(a["squads"][0]["part"]) > 0.6, "вчинки: переманені поповнюють пошарпаних")
	Deeds.captives(c, a, col["id"], 0, 25.0)
	Deeds.choose(c, c.s["ask"][0], "kill")
	ok(c.s["grim"][1] and Deeds.spirit(c, col) < 0.0, "вчинки: за страту помстяться, а поки бояться")
	# взяте місто
	c = fresh.call(); a = c.at("milan", 0)[0]
	c.s["towns"]["mantuia"]["owner"] = 0
	a["squads"][0]["owed"] = 2
	Deeds.captured(c, a, "mantuia")
	g = c.s["gold"][0]
	Deeds.choose(c, c.s["ask"][0], "sack")
	ok(c.s["gold"][0] == g + 20 and a["squads"][0]["owed"] == 0 and c.s["towns"]["mantuia"]["looted"] == 6, "вчинки: грабунок дає гроші й прощає борги, та місто порожнє")
	var w0 := c.walls("mantuia")
	Deeds.captured(c, a, "mantuia")
	Deeds.choose(c, c.s["ask"][0], "spare")
	ok(c.walls("mantuia") == w0 + 2, "вчинки: помилувані боронять мури")
	# вдача
	for i in 12: Deeds.paid(c, a)
	ok(Deeds.has(c, a, "payer"), "вчинки: хто пів року платить, той щедрий")
	a["squads"][0]["owed"] = 1
	c._grumble(a, a["squads"][0])
	ok(not a["squads"][0]["ask"], "вчинки: щедрому швейцарці вірять на хід довше")
	for i in 4: Deeds.paid(c, a)
	ok(Deeds.has(c, a, "miser") and not Deeds.has(c, a, "payer"), "вчинки: слава минає, як перестав платити")
	# хід і підсумок
	c = Campaign.new()
	c.start("milan", 1, dice)
	while c.step(): pass
	ok(c.s["side"] == 1 and c.s["fight"].is_empty() and c.s["turn"] == 0, "вчинки: граєш за Імперію — війна починається з твого ходу")
	c = fresh.call()
	c.end_turn()
	while c.step(): pass
	ok(c.s["log"].filter(func(q): return q["n"] > c.s["mark"]).size() + c.s["moves"].size() > 0 or not c.s["fight"].is_empty(), "вчинки: підсумок знає, що сталось за ворожий хід")
	ok(c.income_parts(0).reduce(func(n, q): return n + q[1], 0) == c.income(0), "вчинки: доданки доходу сходяться з доходом")
	a = c.armies(0)[0]
	a["lead"] = ""
	a["squads"][0]["owed"] = 1
	ok(absf(c.power_parts(a).reduce(func(n, q): return n + q[1], 0.0) - c.power(a)) < 0.6, "вчинки: доданки сили сходяться з силою")
	c.d["tips"].map(func(q): ok(q.has("id") and q["text"].length() < 230, "вчинки: підказка «%s» коротка" % q["title"]))
	await _campaign_screen()


## Екран кампанії: картинки Юрія, новини, вікно бою, підсумок.
func _campaign_screen() -> void:
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
	const Look := preload("res://scripts/ui/skin.gd")
	var c := Campaign.new()
	c.start("milan", 0, dice)
	var a: Dictionary = c.armies(0)[0]
	Deeds.set_mode(c, a, "march")
	a["moves"] = int(c.d["points"])          # пройшла рівно стільки, скільки додав марш
	a["still"] = 0
	c.finish(0)
	ok(a["still"] == 0, "екран: після марш-кидка армія не окопана")
	# свій малюнок замість намальованого кодом
	var im := Image.create(1000, 360, false, Image.FORMAT_RGBA8)
	im.fill(Color.RED)
	var own := ImageTexture.create_from_image(im)
	for k in ["campaign/scene_pay", "campaign/town_1", "campaign/icon_raid", "cards/battaglia"]:
		Look._kept[k] = own
	ok(CampaignUi.scene("pay") != load("res://assets/campaign/scene_pay.webp") and CampaignUi.scene("pay").get_width() == 1000, "екран: своя сцена заступає намальовану кодом")
	ok(CampaignMap.role("battaglia") == "battaglia", "екран: свій силует роду йде й на карту")
	for k in ["campaign/scene_pay", "campaign/town_1", "campaign/icon_raid", "cards/battaglia"]:
		Look._kept.erase(k)
	ok(CampaignMap.role("battaglia") == ("battaglia" if Look.tex("cards/battaglia") != null else "pike"), "екран: нема свого — як було")
	# вікно бою: ми ліворуч, усе влазить
	c = Campaign.new()
	c.start("milan", 0, dice)
	var root := Control.new()
	root.size = Vector2(1440, 810)
	add_child(root)
	var v := CampaignView.new(c)
	root.add_child(v)
	a = c.armies(0)[0]
	var b: Dictionary = c.armies(1)[0]
	a["at"] = "lodi"
	b["at"] = "kremona"
	for q in [a, b]:
		while q["squads"].size() < int(c.d["most_squads"]): q["squads"].append(c.squad("swiss" if q == a else "lands"))
	c.s["towns"]["lodi"]["owner"] = 0
	c._meet(b, a, "lodi", "kremona", false)
	v.refresh()
	for i in 6: await get_tree().process_frame
	var names: Array = v._ask.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok(names.find(c.called(a)) >= 0 and names.find(c.called(a)) < names.find(c.called(b)), "екран: у вікні бою ми ліворуч, хоч нападає ворог")
	ok(root.get_global_rect().encloses(v._ask.get_global_rect()), "екран: найбільше вікно бою влазить (%s)" % v._ask.size)
	# самі гармати без прикриття — здобич: ні бою на нуль секунд, ні втечі цілими
	var lone := Campaign.new()
	lone.start("milan", 0, dice)
	var hunter: Dictionary = lone.armies(0)[0]
	var prey: Dictionary = lone.armies(1)[0]
	lone.s["armies"] = [hunter, prey]
	hunter["at"] = "lodi"
	prey["at"] = "kremona"
	prey["squads"] = [lone.squad("puhy")]
	var guns_id: int = prey["squads"][0]["id"]
	lone._meet(hunter, prey, "kremona", "lodi", false)
	ok(lone.s["fight"].is_empty() and not lone.s["armies"].any(func(x): return x["squads"].any(func(q): return q["id"] == guns_id)), "кампанія: самі гармати без прикриття захоплюють без бою")
	# об'ємна карта: клацання влучає в місто з будь-якого наближення, коліщатко тримає місце під курсором
	var was_solid := CampaignMap.solid
	CampaignMap.solid = true
	v.map._shape()
	v.map.refresh()
	for z in [1.0, 1.8, 3.2]:
		var far := 0.0
		var miss := []
		for t in c.towns:
			v.map._zoom = z
			v.map._mid = v.map.town_at(t)
			v.map._place()
			var p: Vector2 = v.map.spot(t)
			far = maxf(far, v.map.from_screen(p).distance_to(v.map.town_at(t)))
			if v.map._hit(p) == "": miss.append(t)
		ok(miss.is_empty() and far < 12.0, "об'ємна карта ×%.1f: клац влучає в кожне місто (похибка %.1f, мимо %s)" % [z, far, miss])
	v.map._zoom = 1.6
	v.map._mid = Vector2(700, 350)
	v.map._place()
	var held: Vector2 = v.map.from_screen(Vector2(900, 200))
	v.map.zoom_at(Vector2(900, 200), 1.3)
	ok(v.map.from_screen(Vector2(900, 200)).distance_to(held) < 14.0, "об'ємна карта: коліщатко тримає місце під курсором (%.1f)" % v.map.from_screen(Vector2(900, 200)).distance_to(held))
	v.map._go = null
	v.map._zoom = 1.0
	v.map._mid = v.map._rest()
	v.map._place()
	var lost: Array = c.towns.keys().filter(func(t): return not Rect2(0, 0, v.map.size.x, v.map.size.y - CampaignView.LOW).has_point(v.map.spot(t) + Vector2(0, 34) * v.map.scale_now()))
	ok(lost.is_empty(), "об'ємна карта: здалеку видно всі міста з назвами (за дошкою %s)" % [lost.map(func(t): return [t, v.map.spot(t), v.map.size, v.map.pad.w])])
	ok(v.map.relief.to_screen(Vector2(700, 100)).z < v.map.relief.to_screen(Vector2(700, 500)).z, "об'ємна карта: далеке дрібніше")
	# рани війни на землі: облога росте й заростає, чужого лиха в тумані не видно
	var shut: Dictionary = c.s["towns"].duplicate(true)
	var dark: Array = c.towns.keys().filter(func(t): return not c.sees_town(0, t))
	c.s["towns"]["paviia"]["siege"] = 2
	if not dark.is_empty(): c.s["towns"][dark[0]]["looted"] = 3
	for i in 40: v.map._wounds(0.1)
	var early: Vector2 = v.map._hurt["paviia"]
	c.s["towns"]["paviia"]["siege"] = 6
	for i in 40: v.map._wounds(0.1)
	var later: Vector2 = v.map._hurt["paviia"]
	ok(early.x > 0.2 and later.x > early.x and int(v.map.relief.land.get_shader_parameter("hurts")) >= 1, "об'ємна карта: рови ростуть з облогою (%.2f → %.2f)" % [early.x, later.x])
	ok(dark.is_empty() or v.map._hurt[dark[0]].y == 0.0, "об'ємна карта: згарища в тумані не видно (%s)" % [dark.slice(0, 1)])
	c.s["towns"] = shut
	for i in 40: v.map._wounds(0.1)
	ok(int(v.map.relief.land.get_shader_parameter("hurts")) == 0, "об'ємна карта: облогу знято — рови заросли")
	v.hide()                                 # бій: рельєф не малюється й тіні лишає бойові
	var asleep: bool = not v.map.relief.is_processing() and v.map.relief.world.render_target_update_mode == SubViewport.UPDATE_DISABLED
	v.show()
	ok(asleep and v.map.relief.is_processing(), "об'ємна карта: на час бою засинає, після — прокидається")
	CampaignMap.solid = false
	v.map._shape()
	v.map.refresh()
	ok(v.map.relief == null and v.map._land.visible and v.map.spot("milan").is_equal_approx(v.map.lens() * v.map.town_at("milan")), "пласка карта на місці: перемкнули назад")
	CampaignMap.solid = was_solid
	v.map._shape()
	v.map.whole()
	v.refresh()
	# після бою — аркуш зі втратами; доки не прочитано, ворог чекає
	Bridge.auto(c, 0)
	v.refresh()
	var rep: Dictionary = c.s["report"]
	ok(rep["sides"].size() == 2 and rep["sides"].all(func(x): return x["squads"].all(func(q): return float(q["now"]) <= float(q["was"]))), "екран: після бою відомо, скільки було й скільки лишилось")
	ok(v._ask.visible and not v._ask.find_children("*", "Button", true, false).is_empty(), "екран: аркуш «Після бою» відкрився")
	c.s["ask"] = []
	c.s["side"] = 1
	c.s["todo"] = [b["id"]]
	v._wait = 0.0
	for i in 10: v._process(1.0)
	ok(c.s["todo"] == [b["id"]], "екран: поки аркуш не прочитано, ворог не ходить")
	c.s["side"] = 0
	c.s["report"] = {}
	# автобій: без піхоти чужого поля не взяти, а на свою лаву підмога приходить уся
	var d := Campaign.new()
	d.start("milan", 0, dice)
	var e: Dictionary = d.armies(0)[0]
	var h: Dictionary = d.armies(1)[0]
	for q in d.s["armies"]: q["at"] = "tryent" if d.towns.has("tryent") else "neapol"
	e["at"] = "milan"
	h["at"] = "lodi"
	e["squads"] = [d.squad("swiss"), d.squad("swiss")]
	h["squads"] = [d.squad("lands"), d.squad("lands")]
	d.s["fight"] = {"att": e["id"], "def": h["id"], "at": "lodi", "from": "milan", "sortie": false, "ambush": false, "aid": [{}, {}]}
	var with_foot := Bridge.odds(d)
	var same: float = d.sum(e["squads"])
	e["squads"] = []
	while d.sum(e["squads"]) < same: e["squads"].append(d.squad("gascon" if d.d["troops"].has("gascon") else d.d["troops"].keys().filter(func(k): return d.d["troops"][k]["type"] == "arquebus")[0]))
	ok(Bridge.odds(d) < with_foot * 0.6, "автобій: самі стрільці лави не проб'ють (%.2f проти %.2f)" % [Bridge.odds(d), with_foot])
	# новини з одного місця — один значок
	c.s["fight"] = {}
	c.s["mark"] = c.s["n"]
	c.s["moves"] = []
	c.tell("Лоді: перемогла Франція.", -1, "lodi", "fight")
	c.tell("Лотрек: полководця втрачено.", 0, "lodi", "fight")
	c.tell("Парма: перемогла Імперія.", -1, "parma", "fight")
	v._gather()
	ok(v._events.filter(func(e): return e["kind"] == "fight").size() == 2, "екран: одна битва — один значок новини")
	# підсумок війни
	c.s.erase("tally")
	c._count("won", 0)
	c.s["over"] = 0
	c.tell("Війну скінчено: перемогла Франція.")
	ok("Битв виграно: 1, програно: 0" in v._end_text(), "екран: після війни є підсумок")
	root.queue_free()
	await get_tree().process_frame


## Тик у три заходи (pump.gd): кадри не чекають найдовшої частини, а бій лишається тим самим, хоч би коли прийшов наказ.
func _pump_parts() -> void:
	const Pump := preload("res://scripts/view/pump.gd")
	var ends: Array = []
	for how in 2:
		var s = Battle.new()
		s.ai_sides = [false, true]
		s.setup("ceresole", 5)
		var p = Pump.new([s.head, s.think, s.tail])
		s.before_cmd = p.finish
		var free := 0
		for i in 260:
			if how == 0:
				p.go()
				p.stop()
				free += int(p.begun() and not p.ready)      # бій можна читати, а тик іще не дорахований
			if i % 20 == 3:
				var f = s.side_forms(0)[i / 20 % s.side_forms(0).size()]
				if how == 0:
					s.cmd("order_move", [f, f.c + Vector2(0, -30)])      # наказ посеред тика лягає після нього
					p.take()
				else:
					s.tick()
					s.cmd("order_move", [f, f.c + Vector2(0, -30)])
			elif how == 0:
				p.go()
				p.take()
			else:
				s.tick()
			s.events.clear()
		if how == 0:
			ok(free > 200, "доки рахуються бійці, картинка читає бій і не чекає (%d тиків із 260)" % free)
		ends.append(JSON.stringify(s.Tape.state(s)).md5_text())
		s.before_cmd = Callable()
		p.close()
		s.close()
	ok(ends[0] == ends[1], "бій від потоків не міняється, і наказ посеред тика теж")


## Постріл і ядро: спалах світить і вдень, ядро лишає слід у строю.
func _blast_feel() -> void:
	var s = duel({"type": "battery", "x": 0, "y": 0}, {"type": "battaglia", "x": 0, "y": 150}, 0.1)
	s.order_attack(s.forms[0], s.forms[2] if s.forms[2].side == 1 else s.forms[1], false)
	var plows: Array = []
	while s.t < 60.0 and plows.is_empty():
		s.tick()
		plows = s.events.filter(func(e): return e["k"] == "plow")
		s.events.clear()
	ok(not plows.is_empty() and plows[0]["dir"].length() > 0.9, "ядро, що врізалось у стрій, дає подію з напрямом")
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("breitenfeld", 0)
	var v = m.view
	v.set_process(false)
	v.begin()
	var b = v.sim.forms[0].blocks[0]
	v.lens.target = b.c
	v.lens.dist = 40.0
	for i in 5: v._process(0.0001)
	v.units.blow(b, b.c, Vector2(0, 1))
	var mat = v.units.vis.filter(func(q): return q["b"] == b)[0]["mats"][1]
	ok(mat.get_shader_parameter("burst") != null and absf(mat.get_shader_parameter("burst").x - b.c.x) < 0.01, "сусіди борозни знають, звідки сахатись")
	v.night.flash(b.c, 1.6)
	ok(v.sim.night < 0.1 and v.night._flash.any(func(l): return l.visible and l.light_energy > 5.0), "залп і вдень освітлює ряд")
	m.queue_free()
	await get_tree().process_frame


## Вийти з бою: люди цілі, загону на полі нема; інший наказ — лишаються.
func _leave_field() -> void:
	var s = duel({"type": "tercio", "x": 0, "y": 200}, {"type": "battaglia", "x": 0, "y": 230}, 0.5)
	var f = s.forms[0]
	s.cmd("order_leave", [f])
	ok(f.leaving and f.dest.y > 300.0, "ідуть за свій край")
	for i in 40: s.tick()
	s.cmd("order_move", [f, Vector2(0, 150)])
	for i in 40: s.tick()
	ok(not f.leaving and f.order == "move" and f.dest.y < 160.0, "новий наказ — лишаються")
	s.cmd("order_leave", [f])
	var had: int = f.men()
	while s.t < 200.0 and not f.gone: s.tick()
	ok(f.gone and f.saved == had and not f.routed and f.state_label() == "вийшли з бою", "за краєм зникають цілі: %d із %d (%s)" % [f.saved, had, f.state_label()])
	for i in 60: s.tick()
	var row: Array = s.summary()["sides"][0]["forms"].filter(func(r): return r["saved"] > 0)
	ok(row.size() == 1 and int(row[0]["down"]) == int(f.losses.values().reduce(func(a, x): return a + x, 0)), "у підсумку — окремо від утрат")
	# із сутички: спершу відриваються
	s = duel({"type": "tercio", "x": 0, "y": 200}, {"type": "battaglia", "x": 0, "y": -165, "mode": "ram"}, 0.5, func(q): q.order_attack(q.forms[2] if q.forms[2].side == 1 else q.forms[1], q.forms[0], true))
	f = s.forms[0]
	while not f.engaged and s.t < 90.0: s.tick()
	var in_it: bool = f.engaged
	s.cmd("order_leave", [f])
	while s.t < 400.0 and f.active(): s.tick()
	ok(in_it and (f.saved > 0 or f.routed), "із сутички відриваються й виходять або ламаються (%s, %d людей)" % [f.state_label(), f.saved])
	s.close()


## Готові шикування кількох загонів.
func _arrays() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("bicocca", 0)
	var v = m.view
	v.set_process(false)
	v.hand.select(v.sim.side_forms(0))
	for k: String in v.hand.ARRAYS:
		var plan: Array = v.hand.array_plan(k)
		var who := {}
		for p in plan: who[p[0]] = true
		var hit := 0
		for i in plan.size():
			for j in i:
				# у системі строю: по фронту й углиб
				var d: Vector2 = plan[i][1] - plan[j][1]
				var look: Vector2 = plan[i][2]
				var wide: float = (plan[i][0].width(1.0) + plan[j][0].width(1.0)) / 2.0
				var deep: float = (plan[i][0].body + plan[j][0].body) * 0.6
				hit += int(absf(d.dot(look.orthogonal())) < wide - 0.5 and absf(d.dot(look)) < deep and not (plan[i][0].is_gen or plan[j][0].is_gen))
		ok(who.size() == v.hand.selected.size() and hit == 0, "«%s»: стають усі, ніхто ні на кого (%d із %d, накладок %d)" % [k, who.size(), v.hand.selected.size(), hit])
	var look0: Vector2 = v.hand.array_plan("two")[0][2]
	var deep := {}
	for p in v.hand.array_plan("two"):
		if v.hand._line_kind(p[0]) in ["foot", "shot"]: deep[roundi(p[1].dot(look0) / 10.0)] = true
	ok(deep.size() == 2, "дві лінії — дві")
	var a: Array = v.hand.array_plan("echelon")
	v.begin()
	v.hand.order_array("echelon")
	var b: Array = v.hand.array_plan("echelon")
	ok((a[0][1] - a[1][1]).dot(a[0][2]) * (b[0][1] - b[1][1]).dot(b[0][2]) < 0.0, "уступи вдруге — іншим крилом")
	ok(v.sim.side_forms(0).filter(func(f): return f.order == "move").size() >= 4, "наказ пішов")
	m.queue_free()
	await get_tree().process_frame


## Кілька мет: у одних руках додаються, а головна сама — як раніше.
func _many_goals() -> void:
	var when: Array = []
	for extra in [[], [{"x": 150, "y": 0, "r": 26, "name": "Б", "owner": 1, "w": 0.5}]]:
		Battle.BATTLES["_g"] = {"name": "", "sides": ["А", "Б"], "hints": ["", ""], "goal": {"x": 0, "y": 0, "r": 26, "name": "А", "owner": 1, "limit": 800}, "goals": extra,
			"army0": [{"type": "tercio", "x": 0, "y": 5}, {"type": "tercio", "x": 150, "y": 5}], "army1": [{"type": "battaglia", "x": 250, "y": 250}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_g")
		while s.t < 300.0 and not s.done: s.tick()
		ok(s.done and s.winner == 0 and s.why_end == "goal" and s.goals.size() == 1 + extra.size(), "утримали — перемога (%.0f с)" % s.t)
		when.append(s.t)
	ok(when[1] < when[0] * 0.85, "дві мети — швидше: %.0f с проти %.0f" % [when[1], when[0]])
	# комп'ютер відбиває ту, що дала ворогові більше
	Battle.BATTLES["_g"]["army1"] = [{"type": "battaglia", "x": -100, "y": 150}, {"type": "battaglia", "x": 0, "y": 220}, {"type": "battaglia", "x": 160, "y": 150}]
	var w = Battle.new()
	w.ai_sides = [false, false]
	w.setup("_g")
	w.goals[1]["now"] = 0
	w.goals[1]["score"] = 60.0
	ok(w.plan._losing_goal(1) == w.goals[1] and w.plan._losing_goal(0).is_empty(), "бачать, котру мету програють")
	# редактор: перша — головна, далі додаткові; прибрали головну — нею стає друга
	var d = load("res://scripts/editor/map_doc.gd").new()
	d.add("goal", Vector2(0, 0))
	var r: Array = d.add("goal", Vector2(100, 0))
	ok(r == ["aim", 0] and d.spec["goals"].size() == 1 and d.all().has(["aim", 0]), "у редакторі друга мета — додаткова")
	d.pull(r, "r", Vector2(130, 0))
	d.shift(r, Vector2(0, 20))
	ok(d.at(r) == Vector2(100, 20) and float(d.of(r)["r"]) == 30.0, "її тягнуть і міняють, як головну")
	d.remove(["goal"])
	ok(d.spec["goal"]["x"] == 100.0 and not d.spec.has("goals") and d.spec["goal"].has("limit"), "без головної головною стає друга")


## Числа дощу лежать у balance.json, і кожне справді щось міняє.
func _rain_numbers() -> void:
	var s = duel({"type": "battery", "x": 0, "y": 100}, {"type": "arquebus", "x": 0, "y": 60}, 0.1)
	var foot = s.forms.filter(func(f): return f.type == "arquebus")[0]
	var horse = s.forms.filter(func(f): return f.is_cav())[0]
	s.rain = 1.0
	s.mud = 1.0
	ok(absf(s.fire.misfire() - 0.37) < 0.001, "у зливу не стріляє 37%% (%.0f%%)" % (s.fire.misfire() * 100.0))
	var was: Dictionary = s.B.duplicate()
	var see := func(k: String, what: Callable) -> void:
		var a: float = what.call()
		s.B[k] = float(was[k]) * 0.5
		var b: float = what.call()
		s.B[k] = was[k]
		ok(b > a + 0.0001, "%s щось міняє (%.3f → %.3f)" % [k, a, b])
	see.call("RELOAD_RAIN", func(): return -s.fire._reload(foot.blocks[0]))
	see.call("MISFIRE_RAIN", func(): return -s.fire.misfire())
	for k in ["SLOW_RAIN_FOOT", "SLOW_MUD_FOOT"]: see.call(k, func(): return s.crowd.base_speed(foot))
	for k in ["SLOW_RAIN_HORSE", "SLOW_MUD_HORSE"]: see.call(k, func(): return s.crowd.base_speed(horse))
	s.rain = 0.0
	s.mud = 0.0
	ok(absf(s.fire.misfire() - float(was["MISFIRE"])) < 0.0001 and s.crowd.base_speed(foot) == float(was["SPEED_FOOT"]), "у суху погоду — нічого")
	for f in ["battle_fire", "battle_guns", "battle_men"]:
		var bare: Array = Array(FileAccess.get_file_as_string("res://scripts/sim/%s.gd" % f).split("\n")).filter(func(l): return RegEx.create_from_string("[0-9]\\.[0-9]+ \\* war\\.(rain|mud)").search(l) != null)
		ok(bare.is_empty(), "%s: чисел дощу в коді нема %s" % [f, bare])


## Багно за рельєфом: у яру грузнуть, на горбі ні; кінноту карає більше; у суху погоду все як було.
func _low_mud() -> void:
	Battle.BATTLES["_l"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "weather": [[0, 1.0, 0]], "hills": [{"x": -150, "y": 0, "r": 60, "h": 8}],
		"ravines": [{"pts": [[60, 0], [250, 0]], "w": 14, "d": 3.5}], "army0": [{"type": "battaglia", "x": 0, "y": 200}, {"type": "gendarmes", "x": 100, "y": 200}], "army1": [{"type": "battaglia", "x": 0, "y": 200}]}
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_l")
	var hill := Vector2(-150, 0)
	var flat := Vector2(0, 150)
	var deep := Vector2(155, 0)
	s.mud = 0.8
	ok(s.soil.mud(deep) > s.soil.mud(flat) * 1.35 and s.soil.mud(hill) < s.soil.mud(flat) * 0.65, "яр %.2f, рівне %.2f, горб %.2f" % [s.soil.mud(deep), s.soil.mud(flat), s.soil.mud(hill)])
	var f = s.forms[0]
	var h = s.forms[1]
	var loss := {}
	for q in [f, h]:
		var v: Array = []
		for p in [hill, flat, deep]:
			q.c = p
			v.append(s.crowd.base_speed(q))
		ok(v[0] > v[1] and v[1] > v[2], "%s: горб %.2f, рівне %.2f, яр %.2f м/с" % [q.type, v[0], v[1], v[2]])
		s.mud = 0.0
		loss[q] = 1.0 - v[2] / s.crowd.base_speed(q)
		s.mud = 0.8
	ok(loss[h] > loss[f] * 1.4, "кінноту карає більше: −%.0f%% проти −%.0f%%" % [loss[h] * 100.0, loss[f] * 100.0])
	h.c = deep
	h.face = Vector2(1, 0)
	var low_hit: float = s.soil.rush(h)
	h.c = hill
	ok(low_hit < 0.75 and s.soil.rush(h) > 0.95, "удар із розгону: через яр %.2f, з горба %.2f" % [low_hit, s.soil.rush(h)])
	s.mud = 0.0
	h.c = deep
	ok(s.soil.mud(deep) == 0.0 and s.soil.rush(h) == 1.0, "суха погода — жодної різниці")
	# рівне поле лишається рівним, а в сухій битві ніщо не міняється: сітка нічого не додає
	s = duel({"type": "tercio", "x": 0, "y": 60}, {"type": "tercio", "x": 0, "y": 60}, 0.1)
	ok(s.soil.grid.is_empty() and s.soil.low(Vector2(10, 10)) == 1.0, "на рівному полі низин нема")
	# картинка бере ту саму сітку
	var src := FileAccess.get_file_as_string("res://shaders/ground.gdshader")
	ok(src.contains("war_wet * lw") and FileAccess.get_file_as_string("res://scripts/view/battle_nature.gd").contains("sim.soil.grid"), "калюжі малює та сама сітка")
	Battle.BATTLES.erase("_l")


## Прогноз на розстановці: правда в історичних битвах, приблизно одна помилка на п'ять в інших, і щоразу та сама за тим самим зерном.
func _omens_told() -> void:
	var made := func(tab: String, sky: Array, k: int) -> Object:
		Battle.BATTLES["_o"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "tab": tab, "weather": sky, "army0": [{"type": "arquebus", "x": 0, "y": 200}], "army1": [{"type": "arquebus", "x": 0, "y": 200}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_o", k)
		return s
	var skies := {"ясно": [], "можливий дощ": [[0, 0, 0], [80, 0.9, 0.2]], "іде дощ": [[0, 0.8, 0.2], [100, 0, 0]], "туман розійдеться": [[0, 0, 0.9], [120, 0, 0.1]], "туман": [[0, 0, 0.9]]}
	for t: String in skies:
		var right := 0
		for k in 12:
			right += int(made.call("thirty", skies[t], k + 1).omen() == t)
		ok(right == 12, "історична битва, «%s»: правда щоразу (%d із 12)" % [t, right])
	var miss := 0
	var same := true
	var rain_miss := 0
	for k in 200:
		var s = made.call("own", skies["можливий дощ"], k + 1)
		miss += int(s.omen() != "можливий дощ")
		same = same and s.omen() == s.omen() and s.omen() == made.call("own", skies["можливий дощ"], k + 1).omen()
		rain_miss += int(made.call("own", skies["іде дощ"], k + 1).omen() != "іде дощ")
	ok(miss > 24 and miss < 58, "своя битва: помиляється приблизно раз на п'ять (%d із 200)" % miss)
	ok(same, "те саме зерно — той самий прогноз")
	ok(rain_miss == 0, "про дощ, що вже йде, не бреше")
	var a = made.call("own", skies["ясно"], 7)
	var b = made.call("own", skies["ясно"], 7)
	b.omen()
	for i in 60:
		a.tick()
		b.tick()
	ok(JSON.stringify(a.Tape.state(a)) == JSON.stringify(b.Tape.state(b)), "прогноз на бій не впливає")
	Battle.BATTLES.erase("_o")


## Болото: мокре й без дощу, коні в ньому майже стоять, стрій розпадається, а комп'ютер його обходить.
func _marsh() -> void:
	var set_up := func(bogs: Array, a0: Array, a1: Array, ai: Array) -> Object:
		Battle.BATTLES["_m"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "marshes": bogs, "army0": a0, "army1": a1}
		seed(dice)
		var s = Battle.new()
		s.ai_sides = ai
		s.setup("_m", dice)
		return s
	var bog := [{"x": 0, "y": 0, "r": 45}]
	var s = set_up.call(bog, [{"type": "battaglia", "x": 0, "y": 200}, {"type": "gendarmes", "x": 150, "y": 200}, {"type": "battery", "x": -150, "y": 200}], [{"type": "battaglia", "x": 0, "y": 250}], [false, false])
	var share: Array = []
	for f in s.side_forms(0).slice(0, 3):
		var dry_v: float = s.crowd.base_speed(f)
		f.c = Vector2.ZERO
		share.append(s.crowd.base_speed(f) / dry_v)
	ok(s.mud == 0.0 and share[0] > 0.45 and share[0] < 0.55 and share[1] < 0.2 and share[2] < 0.2, "без дощу: піхота %.2f, кіннота %.2f, гармати %.2f від звичайної швидкості" % share)
	var pike = s.side_forms(0)[0]
	pike.auto = false
	s.order_hold(pike)
	for b in pike.blocks:
		b.snap()
		b.shake = 0.0
	for i in 200: s.soil.wade(pike, 0.05)
	ok(pike.blocks[0].shake > 0.4, "стрій у трясовині розладнується (струс %.2f)" % pike.blocks[0].shake)
	# гравець послав кінноту на той бік: дорога сама йде довкола
	var h = s.side_forms(0)[1]
	h.c = Vector2(0, 110)
	h.blocks[0].snap()
	s.order_move(h, Vector2(0, -110))
	var worst := 0.0
	var from: float = s.t
	while s.t < from + 90.0 and h.c.distance_to(Vector2(0, -110)) > 12.0:
		s.tick()
		worst = maxf(worst, s.soil.marsh(h.c))
	ok(h.c.y < -90.0 and worst < 0.35, "кіннота обходить (дійшла до %.0f за %.0f с, найглибше %.2f)" % [h.c.y, s.t - from, worst])
	# комп'ютер: ворог стоїть у болоті, поруч другий на сухому
	s = set_up.call(bog, [{"type": "gendarmes", "x": -20, "y": 170, "stance": "advance"}, {"type": "battaglia", "x": 200, "y": 200}], [{"type": "arquebus", "x": 0, "y": 0, "stance": "hold"}, {"type": "battaglia", "x": -200, "y": 250}], [true, false])
	h = s.side_forms(0)[0]
	worst = 0.0
	while s.t < 80.0 and h.active():
		s.tick()
		worst = maxf(worst, s.soil.marsh(h.c))
	ok(worst < 0.35, "комп'ютер не веде кінноту в болото, навіть коли там стрільці (найглибше %.2f, проїхали %.0f м)" % [worst, h.c.distance_to(Vector2(-20, 170))])
	ok(s.soil.dry(h, Vector2(5, 3)).length() > 60.0 and s.soil.dry(h, Vector2(200, 0)) == Vector2(200, 0), "наказ у трясовину — до краю, на сухе — як є")
	h.c = Vector2.ZERO
	ok(s.soil.rush(h) < 0.7, "з болота удару нема (%.2f)" % s.soil.rush(h))
	# редактор
	var d = load("res://scripts/editor/map_doc.gd").new()
	var r: Array = d.add("marsh", Vector2(50, 0))
	d.pull(r, "r", Vector2(100, 0))
	d.shift(r, Vector2(0, 30))
	ok(r == ["marsh", 0] and d.at(r) == Vector2(50, 30) and float(d.of(r)["r"]) == 50.0 and d.title(r, {}) == "Болото" and d.all().has(r), "редактор: поставити, розтягнути, перенести")
	d.remove(r)
	ok(d.all().is_empty(), "редактор: прибрати")
	# Рокруа: болото на лівому крилі французів, навпроти Лаферте
	s = Battle.new()
	s.setup("rocroi", 1)
	var left = s.side_forms(0).filter(func(f): return f.name == "Кіннота Лаферте")[0]
	ok(s.soil.marsh(Vector2(-235, 10)) > 0.9 and left.c.x < 0.0 and s.forms.all(func(f): return s.soil.marsh(f.c) == 0.0), "Рокруа: болото з боку Лаферте, і ніхто в ньому не стоїть")
	var x := {}
	for f in s.forms: x[f.name] = f.c.x
	ok(x["Ельзасці Ізенбурга"] * x["Кіннота Лаферте"] > 0.0 and x["Фландрська кіннота"] * x["Кіннота Гассіона"] > 0.0, "Рокруа: Ізенбург навпроти Лаферте, фландрці навпроти Гассіона")
	Battle.BATTLES.erase("_m")


## Склад формацій — за джерелами: швейцарці мають жменьку стрільців зовні квадрата, терції — мушкети з 1590-х, гасконці — свій рід.
func _true_ranks() -> void:
	var s = duel({"type": "battaglia", "x": 0, "y": 200}, {"type": "tercio", "x": 0, "y": 200}, 0.2)
	var f = s.forms[0]
	var shots: Array = f.blocks.filter(func(b): return b.is_shooter())
	var share: float = shots.reduce(func(a, b): return a + b.n, 0) / float(f.men())
	ok(shots.size() == 2 and share > 0.05 and share < 0.12, "швейцарці: стрільців %.0f%%" % (share * 100.0))
	ok(shots.all(func(b): return not f.shut(b)) and f.shut(f.blocks.filter(func(b): return b.role == "halberd")[0]), "стрільці зовні, алебарди всередині")
	# підходить ворог: постріляли й сховались, а квадрат б'ється
	s = duel({"type": "battaglia", "x": 0, "y": 30}, {"type": "battaglia", "x": 0, "y": 90, "mode": "ram"}, 0.2, func(q):
		q.order_hold(q.forms[0])
		q.order_attack(q.forms[2], q.forms[0], true))
	f = s.forms[0]
	shots = f.blocks.filter(func(b): return b.is_shooter())
	var hid := false
	while s.t < 70.0 and f.active():
		s.tick()
		hid = hid or shots.any(func(b): return b.react == "shelter")
	ok(shots.any(func(b): return b.ammo < b.ammo0) and hid, "стріляють і ховаються за піки (лишилось набоїв %s, ховались: %s)" % [shots.map(func(b): return b.ammo), hid])
	f.set_mode("hedgehog")
	ok(shots.all(func(b): return f.shut(b)), "в їжаку — всередині")
	# терції: мушкети в передніх рукавах з 1590-х; 1643 року навпіл з аркебузами, а в імперців 1631-го — самі мушкети
	for q in [[1544, 0.0, 0.0], [1600, 0.2, 0.3], [1631, 0.45, 0.6], [1643, 0.2, 0.3]]:
		var d := Battle.era("tercio", q[0])
		var all := 0.0
		var mus := 0.0
		for b in d["blocks"]:
			all += float(b["n"])
			mus += float(b["n"]) if b["role"] == "musket" else 0.0
		ok(mus / all >= q[1] and mus / all <= q[2], "терція %d року: мушкетерів %.0f%%" % [q[0], mus / all * 100.0])
	# гасконці — стрільці з піками, а не швейцарська баталія
	for k in ["cerignola", "ravenna"]:
		s = Battle.new()
		s.setup(k)
		var g: Array = s.forms.filter(func(x): return x.unit == "gascons")
		ok(g.size() == 1 and g[0].has_shot() and not g[0].blocks.any(func(b): return b.role == "halberd"), "%s: гасконці — свій рід" % k)
	s = duel({"type": "gascons", "x": 0, "y": 20}, {"type": "arquebus", "x": 0, "y": 30}, 15.0)
	ok(s.forms[0].blocks.any(func(b): return b.is_shooter() and b.last_fire > 0.0), "гасконці стріляють")
	# кіннота в чоло квадрата: розсип устигає сховатись і не ламає пік
	var pikes := 0
	var few := 0
	for sd in 3:
		dice += 1
		s = duel({"type": "battaglia", "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 120}, 0.1, func(q):
			q.order_hold(q.forms[0])
			q.order_attack(q.forms[2], q.forms[0], true))
		while s.t < 40.0 and not s.forms[2].engaged: s.tick()
		for i in 80: s.tick()
		for b in s.forms[0].orig:
			if b.role == "pike": pikes += b.n0 - b.n
			elif b.is_shooter(): few += b.n0 - b.n
	dice -= 3
	ok(pikes < 75 and few < 20, "жандарми в чоло квадрата: за три удари пік полягло %d, стрільців %d" % [pikes, few])


## Крила кінноти: у кінну сутичку своїх мушкети без наказу не б'ють, а переможці не стають чекати під чужим вогнем.
func _wings_fair() -> void:
	var res := {}
	for how in ["сам", "наказ"]:
		dice += 1
		seed(11)
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""],
			"army0": [{"type": "gendarmes", "x": 0, "y": 40}, {"type": "arquebus", "x": -75, "y": 20}],
			"army1": [{"type": "gendarmes", "x": 0, "y": 40}, {"type": "battery", "x": 270, "y": 270}]}
		var s = Battle.new()
		s.ai_sides = [false, false]
		s.setup("_t")
		var m = s.forms[1]
		m.face = Vector2(1, 0)
		m.dest_face = m.face
		m.skirmish = false
		for x in m.blocks: x.snap()
		for f in [s.forms[0], s.forms[2]]:
			f.morale0 = 900.0
			f.morale = 900.0
		s.order_attack(s.forms[0], s.forms[2], true)
		s.order_attack(s.forms[2], s.forms[0], true)
		while s.t < 60.0 and not s.forms[0].engaged: s.tick()
		var from := [int(s.forms[0].losses.get("own", 0)), int(s.forms[2].losses.get("shot", 0))]
		if how == "наказ": s.order_attack(m, s.forms[2], false)
		var t0: float = s.t
		while s.t < t0 + 14.0 and s.forms[0].engaged: s.tick()
		res[how] = [s.forms[0].losses.get("own", 0) - from[0], s.forms[2].losses.get("shot", 0) - from[1]]
	dice -= 2
	ok(res["сам"][0] + res["сам"][1] <= 3 and res["наказ"][1] > res["сам"][1], "мушкети поруч із кінною сутичкою: [своїх, ворогів] від куль %s" % res)
	# відскок після перемоги: не вздовж чужих мушкетів
	var b = duel({"type": "gendarmes", "x": 0, "y": 0}, {"type": "dutch", "x": 0, "y": 85}, 0.2)
	var f = b.forms[0]
	var out: Vector2 = b.ai._way_out(f, null)
	ok(b.ai.guns_on(0, Vector2(0, -20)) > 100.0 and b.ai.guns_on(0, f.c + out * 85.0) < 20.0, "після перемоги відходять з-під вогню, а не вздовж нього (%s)" % out.round())
	# чекати на крилі — поза вогнем, хоч своя піхота стоїть і ближче
	Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""],
		"army0": [{"type": "gendarmes", "x": 60, "y": 38}, {"type": "tercio", "x": 0, "y": 35}],
		"army1": [{"type": "dutch", "x": 60, "y": 35}, {"type": "dutch", "x": 0, "y": 35}]}
	b = Battle.new()
	b.ai_sides = [true, false]
	b.setup("_t")
	b.tick()
	f = b.forms[0]
	f.duty = "wing"
	f.ai_t = 0.0
	b.plan._ai(f, 0.05)
	ok(b.ai.guns_on(0, f.dest) < 20.0, "на крилі чекають поза вогнем (місце %s, рушниць %d)" % [f.dest.round(), int(b.ai.guns_on(0, f.dest))])


## Знахідки великого прогону 31.12.2026: загін на межі двох рішень крутився дзиґою, а картки лишались від закритого бою.
func _no_tops() -> void:
	# стрільці гравця без наказу між двома ворогами
	var s = duel({"type": "arquebus", "x": 0, "y": 60}, {"type": "battaglia", "x": 58, "y": 8}, 0.1)
	var f = s.forms[0]
	var a = s.forms[2]
	var b = s.forms[3]
	for x in [[a, Vector2(55, 0)], [b, Vector2(-50, -8)]]:
		x[0].c = x[1]; x[0].dest = x[1]; x[0].stance = "hold"; x[0].order = "hold"; x[0].alert = false; x[0].fire = false; x[0].skirmish = false
		for q in x[0].blocks: q.snap()
	f.alert = true
	f.skirmish = false
	var was: float = f.face.angle()
	var turn := 0.0
	var ammo: float = f.blocks[0].ammo
	for i in 1200:
		s.tick()
		f.blocks[0].last_fire = minf(f.blocks[0].last_fire, s.t - 7.0)          # ніби лінію затуляють: саме тоді й починали крутитись
		turn += absf(wrapf(f.face.angle() - was, -PI, PI))
		was = f.face.angle()
	ok(turn < 5.0, "стрільці без наказу не крутяться між двома ворогами (за хвилину %d°)" % rad_to_deg(turn))
	# кіннота, що б'є в рукав: на самій межі «вже навпроти» не передумує
	s = duel({"type": "gendarmes", "x": 0, "y": 120}, {"type": "tercio", "x": 0, "y": 0}, 0.1)
	f = s.forms[0]
	s.order_attack(f, s.forms[2], true, s.forms[2].blocks[1])
	var p = f.tpart
	var side := Vector2(-p.face.y, p.face.x)
	var jumps := 0
	var last := Vector2.INF
	for i in 40:
		f.c = p.c + p.face * 90.0 + side * (4.7 if i % 2 == 0 else 5.3)
		var to: Vector2 = s._lane(f)
		if last != Vector2.INF and to.distance_to(last) > 20.0: jumps += 1
		last = to
	ok(jumps == 0, "заїзд кінноти навпроти рукава не стрибає на межі (%d разів)" % jumps)
	f.route = [f.c + side * 60.0]
	f.c = p.c + p.face * 90.0 + side * 25.0
	ok(s._lane(f).distance_to(last) < 1.0, "поїхали до рукава в обхід лісу — з півдороги не вертають")
	s.close()
	# бій закрито — карток не лишилось
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("push", 0)
	await get_tree().process_frame
	var n: int = m.get_node("%Hud").cards.get_child_count()
	m.to_menu()
	ok(n > 0 and m.get_node("%Hud").cards.get_child_count() == 0, "після бою карток загонів не лишається (було %d)" % n)
	m.queue_free()
	await get_tree().process_frame


## Дерева, хати й обличчя зблизька: сітки цілі, не заважкі, у півночі й Італії свої матеріали, а шейдер облич не рахує «не числа».
func _fine_land() -> void:
	var Trees = load("res://scripts/view/trees.gd")
	var odd := []
	for k: String in Trees.KINDS:
		var me: ArrayMesh = Trees.mesh(k)
		var n := 0
		for q in me.get_surface_count():
			var arr := me.surface_get_arrays(q)
			n += arr[Mesh.ARRAY_VERTEX].size() / 3
			if Array(arr[Mesh.ARRAY_VERTEX]).any(func(p): return not p.is_finite()) or Array(arr[Mesh.ARRAY_NORMAL]).any(func(p): return absf(p.length() - 1.0) > 0.05):
				odd.append(k)
		if n > {"belt": 90, "wood": 60}.get(k, 2200):          # простих за полем тисячі, тож вони мусять бути дешеві
			odd.append([k, n])
	ok(odd.is_empty(), "дерева цілі й не заважкі %s" % [odd])
	var Houses = load("res://scripts/view/houses.gd")
	var t0 := Time.get_ticks_msec()
	var mats := []
	var size := 0
	var far := 0.0
	for style: String in ["north", "italy"]:
		var h = Houses.new(style)
		for i in 5:
			var d := {"p": Vector2(i * 30, 0), "a": i * 0.7, "l": 10.0, "w": 6.5, "h": 4.0, "s": i / 5.0 + 0.05}
			h.place(d, 0.0)
			h.house(d)
		var c := {"p": Vector2(200, 0), "a": 0.3, "l": 15.0, "w": 7.5, "h": 7.0, "s": 0.5}
		h.place(c, 0.0)
		h.church(c)
		h.well(Vector2(230, 0), 0.0)
		h.stack(Vector2(240, 0), 0.0, 1.4)
		mats.append(h.st.keys())
		for n in h.nodes():
			var arr: Array = n.mesh.surface_get_arrays(0)
			size += arr[Mesh.ARRAY_INDEX].size() / 3
			for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
				if v.is_finite() and v.x < 140.0: far = maxf(far, absf(v.z))
				elif not v.is_finite(): far = INF
			n.free()
	ok("tiles" in mats[0] and not "tiles_it" in mats[0] and "tiles_it" in mats[1] and not "tiles" in mats[1], "на півночі пласка черепиця, в Італії жолобчаста")
	ok(size > 15000 and size < 90000 and far < 9.0, "два села по п'ять хат із церквою: %d трикутників, %d мс, хата не вилазить за своє місце (%.1f м)" % [size, Time.get_ticks_msec() - t0, far])
	# pow(від'ємне, 2.0) у шейдері — «не число»: боєць лишався без голови чи з чорною плямою замість ока
	var re := RegEx.create_from_string("pow\\((?!v_col)[^;]*?, 2\\.0\\)")
	for f in ["soldier_look", "soldier_pose"]:
		var hit := re.search(FileAccess.get_file_as_string("res://shaders/%s.gdshaderinc" % f))
		ok(hit == null, "%s: квадрати рахуються множенням (%s)" % [f, hit.get_string().left(50) if hit else ""])


## Бійці зблизька: докладні, та не задорогі; поверхня дивиться назовні; сонце світить у лице, а не знизу.
func _fine_men() -> void:
	var Sculpt = load("res://scripts/view/soldier_mesh.gd")
	var t0 := Time.get_ticks_msec()
	var heavy := []
	var thin := []
	var inside := []
	for k: String in ["pike", "shot", "sword", "halberd", "gendarme", "reiter"]:
		var rider := k in ["gendarme", "reiter"]
		for l in 2:
			var arr: Array = Sculpt.make(k, l).surface_get_arrays(0)
			var n: int = arr[Mesh.ARRAY_INDEX].size() / 3
			if n > [18000 if rider else 12000, 6500 if rider else 3600][l]:
				heavy.append([k, l, n])
			if n < [9000 if rider else 7000, 3000 if rider else 2000][l]:
				thin.append([k, l, n])
			# голова й тулуб: нормалі від осі тіла
			var bad := 0
			var all := 0
			for i in arr[Mesh.ARRAY_VERTEX].size():
				var bone := int(arr[Mesh.ARRAY_TEX_UV][i].x)
				var p: Vector3 = arr[Mesh.ARRAY_VERTEX][i]
				if bone == 0 and p.y > 1.05 and p.y < 1.35 and Vector2(p.x, p.z).length() > 0.13 and absf(p.x) < 0.16:
					all += 1
					bad += int((arr[Mesh.ARRAY_NORMAL][i] as Vector3).dot(Vector3(p.x, 0, p.z)) < -0.01)
			if all > 0 and bad > all * 0.12 and k != "shot":          # у стрільця там скриньки патронташа: задні стінки дивляться до тіла
				inside.append([k, l, bad, all])
	ok(heavy.is_empty() and thin.is_empty(), "бійці зблизька: заважкі %s, забідні %s; виліплено за %d мс" % [heavy, thin, Time.get_ticks_msec() - t0])
	ok(inside.is_empty(), "поверхня бійців дивиться назовні %s" % [inside])
	for f in ["soldier", "fallen"]:
		var code: String = load("res://shaders/%s.gdshader" % f).code
		ok(not "cull_front" in code or "if (!FRONT_FACING) NORMAL = -NORMAL" in code, "%s: нормаль вивороту повернуто до сонця" % f)
	var im: Image = load("res://assets/battle/cloth.png").get_image()
	ok(im.get_width() == 512 and im.get_height() == 512, "фактури бійців на місці")


## Кінні аркебузири й страдіоти: легкі, швидкі, без лат.
func _light_horse() -> void:
	var fl := func(q):
		q.ai_sides = [true, false]
		q.forms[0].stance = "advance"
	# постріл — аркебузний
	var s = duel({"type": "mounted_arquebus", "x": 0, "y": 60}, {"type": "reiters", "x": 0, "y": 200}, 0.1)
	var a = s.forms[0].blocks[0]
	var r = s.forms[2].blocks[0]
	var dry: float = s.fire._reload(a)
	ok(s.fire._range(a) > s.fire._range(r) * 1.3 and dry > s.fire._reload(r) * 1.5, "кінні аркебузири б'ють далі й рідше за рейтарів (%.0f м проти %.0f, %.0f с проти %.0f)" % [s.fire._range(a), s.fire._range(r), dry, s.fire._reload(r)])
	ok(s.forms[0].caracoles() and s.forms[0].skirmish, "і без окремого слова в битві починають наскоком із вогнем")
	s.rain = 1.0
	ok(s.fire._reload(a) > dry * 1.3 and s.fire.misfire() > 0.3, "у дощ заряджають довше й частіше мають осічку, як усі стрільці")
	s.close()
	# на піки не йдуть, а стріляють
	s = duel({"type": "mounted_arquebus", "x": 0, "y": 60}, {"type": bare(), "x": 0, "y": 30}, 0.1, fl)
	var near := INF
	var touched := false
	while s.t < 70.0:
		s.tick()
		touched = touched or s.forms[0].engaged
		near = minf(near, s.forms[0].c.distance_to(s.forms[2].c))
	ok(not touched and near > 25.0 and int(s.forms[2].losses.get("shot", 0)) > 10, "комп'ютер стріляє по піках і не лізе на них (найближче %.0f м, полягло від куль %d)" % [near, s.forms[2].losses.get("shot", 0)])
	s.close()
	# від жандармів відскакують усі разом, і гравцеві загони теж
	for ai in [true, false]:
		s = duel({"type": "mounted_arquebus", "x": 0, "y": 40}, {"type": "gendarmes", "x": 0, "y": 90}, 0.1, func(q):
			q.ai_sides = [ai, false]
			q.order_attack(q.forms[2], q.forms[0], true)
			if not ai: q.order_attack(q.forms[0], q.forms[2], false))
		var far := 0.0
		while s.t < 45.0:
			s.tick()
			if s.forms[0].evading:
				var mid := Vector2.ZERO
				for p in s.forms[0].blocks[0].pos.slice(0, s.forms[0].blocks[0].n): mid += p
				far = maxf(far, s.forms[0].c.distance_to(mid / s.forms[0].blocks[0].n))
			if s.t > 1.0 and s.forms[2].order != "attack" and not s.forms[2].engaged: s.order_attack(s.forms[2], s.forms[0], true)
		ok(s.forms[0].men() > 74 and far < 50.0, "%s: жандарми не наздоганяють кінних аркебузирів (лишилось %d, люди від центру загону за %.0f м)" % ["комп'ютер" if ai else "гравець", s.forms[0].men(), far])
		s.close()
	# страдіоти: найшвидші, жандармів у лоб не тримають, розсип топчуть, утікачів рубають краще
	var pace := {}
	for u in ["stradiots", "mounted_arquebus", "gendarmes", "reiters"]:
		s = duel({"type": u, "x": 0, "y": 200}, {"type": "battery", "x": 0, "y": 270}, 0.1, func(q): q.order_move(q.forms[0], Vector2(0, -40), Vector2.ZERO, false))
		while s.t < 10.0: s.tick()
		pace[u] = 200.0 - s.forms[0].c.y
		s.close()
	ok(pace["stradiots"] > pace["mounted_arquebus"] and pace["mounted_arquebus"] > maxf(pace["gendarmes"], pace["reiters"]) * 1.1, "страдіоти найшвидші, за ними кінні аркебузири (за 10 с: %s)" % pace)
	s = duel({"type": "stradiots", "x": 0, "y": 60}, {"type": "gendarmes", "x": 0, "y": 60}, 0.1, func(q):
		q.order_attack(q.forms[0], q.forms[2], true); q.order_attack(q.forms[2], q.forms[0], true))
	while s.t < 60.0 and not s.forms[0].routed and not s.forms[2].routed: s.tick()
	ok(s.forms[0].routed and not s.forms[2].routed, "страдіоти не тримають жандармів у лоб (лишилось %d проти %d)" % [s.forms[0].men(), s.forms[2].men()])
	s.close()
	s = duel({"type": "stradiots", "x": 0, "y": 60}, {"type": "arquebus", "x": 0, "y": 30}, 0.1, func(q): q.order_attack(q.forms[0], q.forms[2], true))
	while s.t < 70.0 and not s.forms[0].routed and not s.forms[2].routed: s.tick()
	ok(s.forms[2].routed and not s.forms[0].routed, "страдіоти топчуть самих стрільців")
	s.close()
	var cut := {}
	for u in ["stradiots", "gendarmes"]:
		s = duel({"type": u, "x": 0, "y": 0}, {"type": "arquebus", "x": 0, "y": -20}, 0.1, func(q): q.combat.rout(q.forms[2]))
		while s.t < 4.0:
			s.forms[0].c = s.forms[2].blocks[0].c + Vector2(0, 20)
			s.tick()
		cut[u] = int(s.forms[2].losses.get("hunt", 0)) + int(s.forms[2].losses.get("taken", 0))
		s.close()
	ok(cut["stradiots"] > cut["gendarmes"], "страдіоти рубають утікачів краще за жандармів (%s)" % cut)
	for u in ["mounted_arquebus", "stradiots"]:
		var t: Dictionary = load("res://scripts/view/forecast.gd").table()
		ok(t["front"].has(u) and t["front"]["tercio"].has(u) and t["side"].has(u), "%s є в таблиці прогнозу" % u)


## «Погана війна»: ключ битви bad_war.
func _bad_war() -> void:
	var stage := func(on: bool, x: String, y: String):
		seed(dice)
		var q = Battle.new()
		q.ai_sides = [true, true]
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "bad_war": on, "army0": [{"type": x, "x": 0, "y": 0}, {"type": "gendarmes", "x": -280, "y": 280}], "army1": [{"type": y, "x": 0, "y": 30}, {"type": "gendarmes", "x": 280, "y": 280}]}
		q.setup("_t", dice)
		return q
	var pair := func(on: bool, x: String, y: String) -> bool:
		var q = stage.call(on, x, y)
		var is_so: bool = q.land.bad_war(q.forms[0], q.forms[2]) and q.land.bad_war(q.forms[2], q.forms[0])
		q.close()
		return is_so
	ok(pair.call(true, "battaglia", "landsknecht") and pair.call(true, "landsknecht", "battaglia"), "«погана війна» — швейцарці проти ландскнехтів, хоч хто нападає")
	ok(not pair.call(false, "battaglia", "landsknecht"), "без ключа битви її нема")
	ok(not pair.call(true, "battaglia", "tercio") and not pair.call(true, "gascons", "landsknecht") and not pair.call(true, "battaglia", "battaglia"), "решти, гасконців теж, вона не обходить")
	# дух від утрат
	var fell := {}
	var ran := {}
	var held := 0
	for on in [false, true]:
		var s = stage.call(on, "battaglia", "landsknecht")
		var f = s.forms[0]
		var m0: float = f.morale
		for i in 20: s.combat._kill(f.blocks[0], 0, "pike", 1.0, s.forms[2])
		fell[on] = m0 - f.morale
		if on:
			m0 = f.morale
			for i in 20: s.combat._kill(f.blocks[0], 0, "cav", 1.0, s.forms[3])
			ok(m0 - f.morale > fell[true] * 1.3, "а від чужої кінноти дух падає, як завжди")
			var any := false
			for i in 200: any = any or s.land.quarter(f, s.forms[2]) or s.land.quarter(s.forms[2], f)
			ok(not any, "у полон одне одного не беруть")
		s.close()
		# погоня
		s = stage.call(on, "battaglia", "landsknecht")
		s.forms[2].c = Vector2(0, 22)
		for b in s.forms[2].blocks: b.snap()
		s.forms[0].order = "idle"
		s.mood._give_chase(s.forms[0], s.forms[2])
		ran[on] = s.forms[0].blocks.reduce(func(a, b): return a + b.chasers, 0)
		if on:
			for b in s.forms[0].blocks: b.chasers = 0
			for o in ["hold", "move"]:
				s.forms[0].order = o
				s.mood._give_chase(s.forms[0], s.forms[2])
				held += s.forms[0].blocks.reduce(func(a, b): return a + b.chasers, 0)
		s.close()
	ok(absf(fell[true] / fell[false] - 0.67) < 0.03, "дух від утрат падає на третину повільніше (%.1f замість %.1f)" % [fell[true], fell[false]])
	ok(ran[true] > ran[false] * 1.4, "за розбитим ворогом женуться охочіше (%d замість %d)" % [ran[true], ran[false]])
	ok(held == 0, "та з наказом стояти чи йти не женеться ніхто")
	# увімкнено там, де вони справді стоять одне проти одного, і лише там
	for k: String in Battle.BATTLES:
		if k.begins_with("_") or not Battle.BATTLES[k].has("spirit"): continue
		var q = Battle.new()
		q.setup(k, dice)
		var foes: bool = q.forms.any(func(a): return a.type == "battaglia" and a.pike_school == "swiss" and q.forms.any(func(b): return b.side != a.side and b.type == "landsknecht"))
		ok(foes == bool(Battle.BATTLES[k].get("bad_war", false)), "%s: «погана війна» %s" % [k, "є" if foes else "ні до чого"])
		q.close()


## Роди, введені заради достовірності (01.01.2027): арбалетники, хінети, легка кіннота, хорвати, італійська піхота.
func _more_units() -> void:
	var Sculpt = load("res://scripts/view/soldier_mesh.gd")
	var kin := {"crossbows": "arquebus", "ginetes": "gendarmes", "light_horse": "gendarmes", "croats": "reiters", "italians": "battaglia"}
	var wrong: Array = []
	for u: String in kin:
		var s = duel({"type": u, "x": 0, "y": 200}, {"type": "battery", "x": 0, "y": 200}, 0.1)
		if s.forms[0].type != kin[u]: wrong.append(u)
		var dress: String = s.forms[0].blocks[0].dress
		if dress != "" and not (dress in Sculpt.EASY and preload("res://scripts/view/battle_units.gd").FALLEN.has(dress + "@reiter")): wrong.append(dress)
		if preload("res://scripts/ui/group_card.gd").MANY.get(u, "") == "": wrong.append("назва " + u)
		s.close()
	ok(wrong.is_empty(), "нові роди мають звички, вигляд живих і полеглих, назву групи %s" % [wrong])
	# арбалет
	var s = duel({"type": "crossbows", "x": 0, "y": 0}, {"type": bare(), "x": 0, "y": 45}, 0.1, func(q): q.forms[2].order = "hold"; q.forms[2].fire = false)
	var b = s.forms[0].blocks[0]
	var dry: float = s.fire._reload(b)
	s.rain = 1.0
	ok(s.fire.arm(b) == "BOW" and is_equal_approx(s.fire._reload(b), dry), "арбалет у дощ заряджають так само швидко")
	s.rain = 0.0
	var smoke := 0.0
	var loud := 0
	while s.t < 40.0:
		s.tick()
		smoke = maxf(smoke, s.smoke_between(b.c + Vector2(-20, 0), b.c + Vector2(20, -8)))
		loud += s.events.filter(func(e): return e["k"] == "volley" and e["b"] == b).size()
		s.events.clear()
	ok(loud > 3 and smoke < 0.02 and int(s.forms[2].losses.get("shot", 0)) > 5, "стріляють без диму і влучають (залпів %d, полягло %d)" % [loud, s.forms[2].losses.get("shot", 0)])
	s.close()
	var down := {}
	for u in ["crossbows", "arquebus"]:
		down[u] = 0
		for i in 3:
			dice += 1
			s = duel({"type": u, "x": 0, "y": 0}, {"type": "gendarmes", "x": 0, "y": 50}, 0.1, func(q):
				for f in [q.forms[0], q.forms[2]]: f.order = "hold"; f.skirmish = false)
			while s.t < 40.0: s.tick()
			down[u] += int(s.forms[2].losses.get("shot", 0))
			s.close()
		dice -= 3
	ok(down["crossbows"] < down["arquebus"] * 0.7, "проти лат арбалет слабший за аркебузу (%s)" % down)
	# хто проти кого стояв
	s = Battle.new()
	s.setup("ceresole", dice)
	var at := func(q, n: String) -> float: return q.forms.filter(func(f): return n in f.name)[0].c.x
	ok(at.call(s, "Дамп") < -100.0 and at.call(s, "Ланнуа") < -100.0 and at.call(s, "Терма") > 100.0 and at.call(s, "Бальйоні") > 100.0 and at.call(s, "Грюєр") < 0.0 and at.call(s, "Гасконські") > 0.0, "Черезоле: крила стоять, як насправді")
	s.close()
	s = Battle.new()
	s.setup("lutzen", dice)
	ok(at.call(s, "Ізолані") > 100.0 and at.call(s, "Смоландці") > 100.0 and at.call(s, "Бернгарда") < -100.0, "Лютцен: Бернгард проти млинів, смоландці проти кірасирів і хорватів")
	s.close()


## Кінна сутичка триває довше за одну мить: раніше переможений тікав за 16 секунд на екрані, утративши чверть.
func _riders_last() -> void:
	var sum := 0.0
	var lost := 0
	for sd in 10:
		seed(sd)
		Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": "reiters", "x": 0, "y": 90, "stance": "advance"}, {"type": "general", "x": -200, "y": 200, "stance": "hold"}], "army1": [{"type": "reiters", "x": 0, "y": 90, "stance": "advance"}, {"type": "general", "x": 200, "y": 200, "stance": "hold"}]}
		var s = Battle.new()
		s.ai_sides = [true, true]
		s.setup("_t")
		var q: Array = s.forms.filter(func(f): return not f.is_gen)
		var from := -1.0
		while s.t < 200.0 and not s.done and not q[0].routed and not q[1].routed:
			s.tick()
			s.events.clear()
			if from < 0.0 and q[0].engaged: from = s.t
		sum += (s.t - from) / float(s.B["PACE"])
		lost += 80 - (q[0] if q[0].routed else q[1]).men()
		s.close()
	ok(sum / 10.0 > 28.0 and sum / 10.0 < 110.0 and lost / 10 in range(27, 50), "кінна сутичка: у середньому %.0f с на екрані, переможений утратив %d із 80" % [sum / 10.0, lost / 10])


## «Своя битва»: яке поле, добу й гаманець не візьми, битва справна, війська на своїх місцях і не дорожчі за гроші.
func _own_field() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var wrong: Array = []
	var n := 0
	for age: String in Levy.AGES:
		for map: String in Levy.MAPS:
			for purse: int in Levy.PURSES:
				var of: Array = Levy.AGES[age]["sides"]
				var i := r.randi() % of.size()
				var sides: Array = [of[i], of[(i + 1 + r.randi() % (of.size() - 1)) % of.size()]]
				var plan := {"age": age, "map": map, "sky": Levy.SKIES.keys()[r.randi() % Levy.SKIES.size()], "purse": purse, "sides": sides,
					"armies": sides.map(func(k): return Levy.pick(Battle.FORMS, age, k, purse, r))}
				var d := Levy.battle(Battle.FORMS, plan)
				n += 1
				var say: Array = DataCheck.map(d, Battle.FORMS)
				for a in plan["armies"]:
					var c := Levy.price(Battle.FORMS, a)
					if c > purse or c < purse * 0.8 or Levy.count(a) < 4: say.append("військо за %d із %d, загонів %d" % [c, purse, Levy.count(a)])
				if d.has("goal"): say.append("лишилась чужа мета")
				if purse == 1500:
					Battle.BATTLES["_t"] = d
					var s = Battle.new()
					s.launch("_t", 0)
					s.cmd("deploy", [0])
					s.cmd("begin")
					for k in 40: s.tick()
					if s.forms.any(func(f): return not is_finite(f.c.x) or f.routed): say.append("зламалось на перших секундах")
					s.close()
				if not say.is_empty(): wrong.append("%s/%s/%d: %s" % [age, map, purse, say[0]])
	ok(wrong.is_empty() and n == Levy.AGES.size() * Levy.MAPS.size() * 3, "своя битва справна на всіх полях (%d) %s" % [n, str(wrong.slice(0, 3))])
	var w := OwnBattle.new()
	add_child(w)
	w._change(0, "battery", 1)
	w._new_age("thirty")
	w.fill()
	ok(OwnBattle.plan["armies"].all(func(a): return a.keys().all(func(k): return k in Levy.AGES["thirty"]["units"])), "змінив добу — війська набрано наново з тих, хто тоді був")
	w._new_age("italy")
	w.queue_free()


## Навчання: учень робить, що просять, і доходить до кінця; ворог без підказки не рушає.
func _school() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start(Lesson.KEY, 0)
	var v = m.view
	var l = m.get_node("%Hud").get_node("Lesson")
	v.set_process(false)
	l.set_process(false)
	var go := func(sec: float, till: int):
		var t := 0.0
		while l.at < till and t < sec:
			v._process(0.05)
			l._process(0.05)
			t += 0.05
	var foot = l._f(0, "colunela")
	var guns = l._f(0, "arquebus")
	var horse = l._f(0, "gendarmes")
	var foe = l._f(1, "gascons")
	go.call(3.0, 1)
	ok(l.at == 0, "не зробив — далі не йдемо")
	v.lens.dist *= 0.6
	v.lens.target += Vector2(10, 0)
	go.call(3.0, 1)
	v.hand.select([guns])
	go.call(3.0, 2)
	v.hand.order_at(guns.c + Vector2(-20, 14), false)
	go.call(3.0, 3)
	v.begin()
	go.call(3.0, 4)
	var stood: Vector2 = foe.c
	v.hand.select([foot])
	v.hand.order_at(l.SPOT, false)
	go.call(120.0, 5)
	ok(l.at == 5 and foe.c.distance_to(stood) < 1.0, "п'ять кроків пройдено, ворог стоїть (крок %d)" % l.at)
	v.hand.order_line(foot.c - Vector2(44, 0), foot.c + Vector2(44, 0))
	go.call(60.0, 6)
	go.call(200.0, 7)
	ok(l.at == 7 and foot.men() > 400, "кіннота розбилась об піки (крок %d, піхоти %d)" % [l.at, foot.men()])
	v.sim.cmd("order_attack", [guns, l._f(1, "crossbows"), false])
	go.call(240.0, 8)
	v.sim.cmd("order_move", [horse, Vector2(95, -60), Vector2.ZERO, false])
	go.call(40.0, 9)
	v.sim.cmd("order_attack", [horse, foe, true])
	go.call(200.0, 9)
	v.sim.cmd("order_attack", [foot, foe, true])
	go.call(300.0, 10)
	ok(l.at == 10, "навчання пройдено до кінця (крок %d)" % l.at)
	m.queue_free()
	await get_tree().process_frame


## Одного загону — один прапор: зблизька справжній, здалеку великий; інтерфейс сховано — справжній видно завжди.
func _one_flag() -> void:
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("ravenna", 0)
	var v = m.view
	v.set_process(false)
	v.begin()
	for i in 20: v._process(0.05)
	var s = v.units.standards.keys()[0]
	var fl: Node3D = v.units.standards[s]
	var at: Vector3 = fl.position
	var look := func(d: float) -> Array:
		fl.visible = true
		v.signs.furl(fl, at + Vector3(0, 0, d))
		return [fl.visible, snappedf((fl.get_child(1) as Node3D).scale.x, 0.1)]
	v.signs.live = true
	var got := [look.call(30.0), look.call(73.0), look.call(120.0)]
	v.signs.live = false
	got.append(look.call(120.0))
	ok(got[0] == [true, 1.0] and got[1][0] and got[1][1] < 0.8 and not got[2][0] and got[3] == [true, 1.0], "зблизька справжній прапор, здалеку великий, без панелей справжній завжди (%s)" % str(got))
	m.queue_free()
	await get_tree().process_frame


## Гучність: повзунок справді міняє шину, музика йде за боєм, кожна мелодія на місці.
func _sound_box() -> void:
	var was: Dictionary = Gfx.sound.duplicate()
	var hold := Gfx.frozen
	Gfx.frozen = true
	Gfx.sound = {"music": 0.5, "sfx": 0.0, "voice": 1.0}
	Snd.set_levels()
	var db := func(n: String) -> float: return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(n))
	ok(absf(db.call("Music") + 12.0) < 0.2 and AudioServer.is_bus_mute(AudioServer.get_bus_index("Sfx")) and absf(db.call("Voice")) < 0.1, "повзунки міняють гучність музики, бою й голосів окремо")
	var all := ["menu", "field", "march", "fight"].filter(func(n): return Snd._find(n, Snd.MUSIC).is_empty())
	ok(all.is_empty(), "усі мелодії на місці %s" % str(all))
	var top := Control.new()
	add_child(top)
	var w := SoundBox.open(top)
	ok(w.find_children("*", "HSlider", true, false).size() == 3, "у віконці три повзунки")
	w._done()
	top.queue_free()
	Gfx.sound = was
	Gfx.frozen = hold
	Snd.set_levels()


## Хроніка: розділи однієї війни, спадок між ними, два нові сценарії.
func _campaign_chronicle() -> void:
	const Chronicle := preload("res://scripts/campaign/campaign_chronicle.gd")
	const Events := preload("res://scripts/campaign/campaign_events.gd")
	var book: String = Chronicle.BOOK
	Chronicle.BOOK = "user://test_chronicle.json"
	if FileAccess.file_exists(Chronicle.BOOK): DirAccess.remove_absolute(Chronicle.BOOK)
	ok(Chronicle.beside("charles", 1)["key"] == "sforza" and Chronicle.beside("italy", -1)["key"] == "league" and Chronicle.beside("germany", 1)["key"] == "rhine" and Chronicle.beside("germany", -1)["key"] == "denmark" and Chronicle.beside("milan", 1).is_empty() and Chronicle.beside("charles", -1).is_empty() and Chronicle.beside("bohemia", -1)["war"] != "thirty", "хроніка: сусіди, і війни йдуть одна по одній")
	for pair in _neighbours(Chronicle):
		var key: String = pair[0]
		var c := Campaign.new()
		if FileAccess.file_exists(Chronicle.BOOK): DirAccess.remove_absolute(Chronicle.BOOK)
		c.start(key, 0, dice)
		c.s["ask"].clear()
		var next := Campaign.new()
		next.start(pair[1], 0, dice)
		next.s["ask"].clear()
		ok(Events.check(c).is_empty() and Events.list(c).size() > 20, "%s: події цілі %s" % [key, Events.check(c)])
		ok(pair[3] or c.d["towns"].map(func(t): return t["id"]) == next.d["towns"].map(func(t): return t["id"]), "%s: міста ті самі й у тому самому порядку, що в сусіда" % key)
		var odd: Array = []
		for side in 2:
			for t in c.needs(side): if not c.towns.has(t): odd.append(t)
			for q in c.d["tale"][side]:
				for t in q["want"].get("holds", []) + q["want"].get("keep", []): if not c.towns.has(t): odd.append(t)
		for t in Campaign.U.load_json("res://data/campaigns/%s.json" % key).get("set", {}): if not c.towns.has(t): odd.append(t)
		for q in c.d["states"]: for t in q["towns"]: if not c.towns.has(t) or c.owner(t) >= 0: odd.append(t)
		for a in c.s["armies"]: if c.owner(a["at"]) != a["side"]: odd.append(a["lead"])
		for e in Events.list(c): for t in e.get("do", {}).get("come", {}).get("at", []): if not c.towns.has(t): odd.append(t)
		ok(odd.is_empty(), "%s: міста, князі й армії на своїх місцях %s" % [key, odd])
		var from: String = c.armies(0)[0]["at"]
		var all: Array = c.s["armies"]
		var was: Dictionary = c.s["towns"].duplicate(true)
		c.s["armies"] = []                       # чужа армія й чужий мур на протоці спиняють, як і має; тут питаємо про саму землю
		for t in c.towns: if c.owner(t) >= 0: c.s["towns"][t]["owner"] = 0
		var go: Dictionary = c.reach({"side": 0, "at": from, "moves": 9999, "shut": false, "squads": []}, 900)
		c.s["armies"] = all
		c.s["towns"] = was
		var cut: Array = c.towns.keys().filter(func(k): return k != from and c.owner(k) >= 0 and c.may_enter(k, 0) and not go.has(k))
		ok(cut.is_empty(), "%s: дорога є всюди %s" % [key, cut])
		for side in 2:                           # не просять утримати те, чого вже не маємо
			for i in c.d["tale"][side].size():
				var keep: Array = c.d["tale"][side][i]["want"].get("keep", [])
				if keep.is_empty(): continue
				var d := Campaign.new()
				d.start(key, 1 - side, dice)
				for t in keep: d.s["towns"][t]["owner"] = 1 - side
				d.s["tale"][side] = {"i": i - 1, "till": 0, "had": 0, "done": 0}
				if i > 0: d.s["turn"] = 99
				preload("res://scripts/campaign/campaign_tale.gd").begin(d, side)
				ok(int(d.s["tale"][side]["i"]) != i, "%s: завдання «%s» без міста не дають" % [key, c.d["tale"][side][i]["title"]])
		for q in c.d["states"]:                  # князь, чий полководець уже при чиємусь війську, виводить своє з іншим
			if not q.has("host"): continue
			var d := Campaign.new()
			d.start(key, 0, dice)
			d.s["armies"] = d.s["armies"].slice(0, 2)
			d.s["armies"][0]["lead"] = q["host"]["lead"]
			d.s["turn"] = 30
			d.s["states"][q["id"]]["with"] = 1
			d.s["states"][q["id"]]["mood"] = [0, 100]
			c.States.arrive(d, 1)
			ok(d.s["armies"].filter(func(a): return a["lead"] == q["host"]["lead"]).size() == 1 and d.armies(1).any(func(a): return a["squads"].any(func(x): return x.get("host", "") == q["id"])), "%s: %s виводить військо, полководця не подвоєно" % [key, q["name"]])
		if pair[1] == key: continue              # останній: далі нікуди
		# спадок
		ok(Chronicle.legacy(pair[1], 0).is_empty() and not next.s.get("heir", false), "%s: без запису спадку нема" % key)
		var q: Dictionary = c.armies(0)[0]["squads"][0]
		q["xp"] = 3
		q["part"] = 1.0
		q["name"] = "Полк зі славою"
		c.s["over"] = 0
		Chronicle.close(c)
		var heir := Campaign.new()
		heir.start(pair[1], 0, dice)
		ok(heir.s.get("heir", false) and heir.s["gold"][0] > next.s["gold"][0] + 15 and c.Court.state(heir, 0)["trust"] == c.Court.state(next, 0)["trust"] + 8, "%s: перемога переходить далі" % key)
		ok(pair[3] or heir.armies(0)[0]["squads"].any(func(x): return x["name"] == "Полк зі славою"), "%s: полк іде в наступну війну" % key)
		var foe := Campaign.new()
		foe.start(pair[1], 1, dice)
		ok(not foe.s.get("heir", false), "%s: за іншу сторону спадку нема" % key)
		ok(not Chronicle.read()[key]["towns"].is_empty(), "%s: записано, чиї міста" % key)
		c.s["over"] = 1
		Chronicle.close(c)
		heir = Campaign.new()
		heir.start(pair[1], 0, dice)
		ok(c.Court.state(heir, 0)["trust"] == c.Court.state(next, 0)["trust"] - 6, "%s: поразка коштує ласки" % key)
	# зшивання: світ після минулої війни
	var end := Campaign.new()
	end.start("charles", 0, dice, {})
	for k in ["barletta", "neapol", "kozentsa", "milan"]: end.s["towns"][k]["owner"] = 0
	end.s["towns"]["asti"]["owner"] = 1
	end.s["lost"] = ["Гонсало де Кордова"]
	end.s["states"]["venice"]["mood"] = [end.s["states"]["venice"]["mood"][0] + 20, 0]
	end.s["over"] = 0
	Chronicle.close(end)
	var plain := Campaign.new()
	plain.start("naples", 0, dice, {})
	ok(plain.owner("barletta") == 1 and not plain.s.has("need") and plain.armies(1)[0]["lead"] == "Гонсало де Кордова", "світ: за історією — як у файлі")
	var w := Campaign.new()
	w.start("naples", 0, dice, Chronicle.dress(Chronicle.read()["charles"], Chronicle.find("charles")))
	ok(w.owner("barletta") == 0 and w.owner("kozentsa") == 0 and w.owner("asti") == 1, "світ: узяте лишається, втрачене теж")
	ok(w.owner("foggia") == 0 and w.owner("messina") == 1, "світ: де не воювали, там угода й історія")
	ok(w.s["armies"].all(func(a): return w.owner(a["at"]) == a["side"] and a["lead"] != "" and a["lead"] != "Гонсало де Кордова" and a["squads"].size() <= int(w.d["most_squads"])), "світ: армії у своїх містах, загиблий не воює")
	ok(w.needs(0).size() == 5 and w.needs(1).size() == 3 and "Фоджа" in w.said(0), "світ: мету взято наперед — тепер треба більше (%s)" % w.said(0))
	ok(w.s["ask"][0]["kind"] == "world" and "barletta" in w.s["ask"][0]["mine"] and "asti" in w.s["ask"][0]["gone"], "світ: гравцеві про це кажуть першим")
	ok(w.s["states"]["venice"]["mood"][0] == plain.s["states"]["venice"]["mood"][0] + 5, "світ: князі пам'ятають чверть")
	ok(w.armies(1).reduce(func(n, a): return n + a["squads"].size(), 0) >= plain.armies(1).reduce(func(n, a): return n + a["squads"].size(), 0) and w.s["gold"][1] > plain.s["gold"][1], "світ: біднішому — золото й загони")
	ok(Chronicle.haunted(w, "Двір питає Гонсало про рахунки") and not Chronicle.haunted(w, "Вівці на броді"), "світ: про загиблих подій нема")
	var tower := Campaign.new()
	tower.s = str_to_var(var_to_str(w.s))
	tower._index("naples")
	ok(tower.needs(0).size() == 5, "світ: переживає запис")
	for k in end.towns: if end.may_enter(k, 0): end.s["towns"][k]["owner"] = 0
	Chronicle.close(end)
	w.start("naples", 0, dice, Chronicle.dress(Chronicle.read()["charles"], Chronicle.find("charles")))
	ok(w.armies(1).all(func(a): return w.owner(a["at"]) == 1) and w.towns.keys().any(func(k): return Campaign.Chronicle._base(w, k, 1)), "світ: вигнаний зовсім ворог усе одно висаджується")
	_campaign_lore(Chronicle)
	DirAccess.remove_absolute(Chronicle.BOOK)
	Chronicle.BOOK = book


## Сусідні розділи: [цей, наступний, "", чи інша земля]. Останній — сам собі сусід.
func _neighbours(Chronicle) -> Array:
	return Chronicle.parts().filter(func(p): return not p["school"]).map(func(p):
		var next: Dictionary = Chronicle.beside(p["key"], 1)
		return [p["key"], next.get("key", p["key"]), "", not next.is_empty() and next["war"] != p["war"]])


## Доктрини: вибір за пропущені війни, спадок, ціна, опис загону для бою.
func _campaign_lore(Chronicle) -> void:
	const Lore := preload("res://scripts/campaign/campaign_lore.gd")
	const Lib := preload("res://scripts/sim/library.gd")
	var c := Campaign.new()
	c.start("italy", 0, dice, {})
	var n: int = Lore.owed(Chronicle.before("italy"))
	var ask: Array = c.s["ask"].filter(func(q): return q["kind"] == "lore")
	ok(n > 0 and ask.size() == n and Lore.known(c, 1).size() == n and Lore.known(c, 0).is_empty(), "доктрини: хто почав пізніше, вибирає за пропущене (%d), ворог уже вибрав" % n)
	var l: Array = Lore.table(c, ask[0])
	ok(l.size() == 3 and l.all(func(q): return int(q["from"]) <= c.year()) and Lore.table(c, ask[0]) == l, "доктрини: три на вибір, жодної з майбутнього, і вдруге ті самі")
	var seen := {}
	for i in 30: for q in Lore.offer(1640, [], c.rng): seen[q["id"]] = true
	ok(seen.size() > 12, "доктрини: щоразу інші (%d різних)" % seen.size())
	Lore.choose(c, ask[0], "wheels")
	ok(Lore.known(c, 0) == ["wheels"] and Lore.price(c, 0, "puhy") == roundi(float(c.d["troops"]["puhy"]["cost"]) * 1.5) and Lore.price(c, 0, "lands") == int(c.d["troops"]["lands"]["cost"]), "доктрини: гармати на колесах дорожчі, решта ні")
	c.s["over"] = 0
	Chronicle.close(c)
	var w := Campaign.new()
	w.start(Chronicle.beside("italy", 1)["key"], 0, dice)
	ok(Lore.known(w, 0) == ["wheels"] and w.s["ask"].filter(func(q): return q["kind"] == "lore").size() == 1, "доктрини: ідуть далі, і за нову війну ще одна")
	w = Campaign.new()
	w.start("italy", -1, dice, {})
	ok(Lore.known(w, 0).is_empty() and Lore.known(w, 1).is_empty(), "доктрини: комп'ютер із комп'ютером воює без них")
	w = Campaign.new()
	w.start("milan", 0, dice)
	ok(Lore.known(w, 0).is_empty() and w.s["ask"].all(func(q): return q["kind"] != "lore"), "доктрини: у навчальній їх нема")
	w.start("peace", 0, dice, {})
	for q in w.s["ask"].filter(func(x): return x["kind"] == "lore"): Lore.choose(w, q, "")
	w.s["lore"][0] = ["shot", "deep", "wheels", "ditch", "edge"]
	Lore.choose(w, {"kind": "lore", "side": 0}, "sabre")
	ok(Lore.known(w, 0).size() == 5 and not "sabre" in Lore.known(w, 0), "доктрини: шостій місця нема")
	Lore.choose(w, {"kind": "lore", "side": 0}, "sabre", "deep")
	ok(Lore.known(w, 0).size() == 5 and "sabre" in Lore.known(w, 0) and not "deep" in Lore.known(w, 0), "доктрини: нова витісняє стару")
	# поле: кожна доктрина лишає загін таким, який бій приймає
	var bad: Array = []
	for q in Lore.book()["lore"]:
		c.s["lore"][0] = [q["id"]]
		for kind in c.d["troops"]:
			var type: String = c.d["troops"][kind]["type"]
			var u: Dictionary = Battle.era(type, c.year())
			var out := {}
			Lore.dress(c, 0, type, u, out)
			var x: Dictionary = Lib.patch(u.duplicate(true), out["set"])
			if x["blocks"].size() != u["blocks"].size() or x["blocks"].any(func(b): return int(b["n"]) < 4) or float(x["disc"]) > 0.95: bad.append([q["id"], kind])
	ok(bad.is_empty(), "доктрини: загони для бою цілі %s" % [bad])
	c.s["lore"][0] = ["shot"]
	var out := {}
	var u: Dictionary = Battle.era("colunela", c.year())
	Lore.dress(c, 0, "colunela", u, out)
	var men := func(l2: Array, role: String): return l2.filter(func(b): return b.get("role", "") == role).reduce(func(k, b): return k + int(b["n"]), 0)
	var now: Dictionary = Lib.patch(u.duplicate(true), out["set"])
	ok(men.call(now["blocks"], "shot") > men.call(u["blocks"], "shot") and men.call(now["blocks"], "pike") < men.call(u["blocks"], "pike"), "доктрини: більше рушниць — менше пік")
	# справжній бій із карти: доктрини доходять до поля, і воно їх приймає
	const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
	var m := Campaign.new()
	m.start("milan", 0, dice)
	m.s["lore"] = [["shot", "edge", "regiment"], ["deep", "ditch", "musket"]]
	var a: Dictionary = m.at("milan", 0)[0]
	m.at("bolonia", 1)[0]["at"] = "lodi"
	m.look()
	m.go(a, "lodi")
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(m)
	ok(preload("res://scripts/sim/data_check.gd").map(Battle.BATTLES[Bridge.KEY], Battle.FORMS).is_empty() and int(Battle.BATTLES[Bridge.KEY]["works0"]) >= 1, "доктрини: бій із карти справний, хто чекає — окопаний")
	var sim = Battle.new()
	sim.ai_sides = [true, true]
	sim.setup(Bridge.KEY, dice)
	while sim.t < 40.0 and not sim.done:
		sim.tick()
		sim.events.clear()
	ok(sim.side_forms(0).size() + sim.side_forms(1).size() >= 4, "доктрини: бій іде")
	sim.close()


## Річка: поза бродом глибоко, брід мілкий; кіннота сама їде бродом, а не навпростець, і з води в чардж не зривається.
func _river() -> void:
	Battle.BATTLES["_r"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "rivers": [{"pts": [[-290, 0], [290, 0]], "w": 13, "fords": [[90, 0, 26]]}],
		"army0": [{"type": "gendarmes", "x": 0, "y": 90}, {"type": "general", "x": -200, "y": 200, "stance": "hold"}], "army1": [{"type": "colunela", "x": 200, "y": 230, "stance": "hold"}]}
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_r", 3)
	s.route.warm_routes()
	ok(s.soil.river(Vector2(0, 0)) > 0.95 and s.soil.river(Vector2(90, 0)) < 0.35 and s.soil.river(Vector2(0, 30)) == 0.0, "глибоко — поза бродом, мілко — на броді, сухо — на березі")
	ok(s.height_exact(Vector2(0, 0)) < -1.2 and s.height_exact(Vector2(90, 0)) > -1.0, "русло нижче за берег, на броді мілкіше")
	var f = s.forms[0]
	s.cmd("order_move", [f, Vector2(0, -90), Vector2.ZERO, false])
	var x := INF
	while s.t < 150.0 and f.c.y > -80.0 and not s.done:
		s.tick()
		s.events.clear()
		if absf(f.c.y) < 6.0 and is_inf(x): x = f.c.x
	ok(absf(x - 90.0) < 30.0 and f.c.y < -70.0, "кіннота переїхала бродом (x %.0f, за %.0f с)" % [x, s.t])
	var quick: float = s.t
	s.close()
	Battle.BATTLES["_r"]["rivers"][0]["fords"] = []
	s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_r", 3)
	f = s.forms[0]
	s.cmd("order_move", [f, Vector2(0, -90), Vector2.ZERO, false])
	while s.t < 150.0 and not s.done and f.c.y > -80.0:
		s.tick()
		s.events.clear()
	ok(s.t > quick * 2.0, "без броду переправа хоч удвічі довша (%.0f с проти %.0f)" % [s.t, quick])
	s.close()


## Форново: три нові роди на місці, арбалет із сідла стріляє болтами, італійці переходять річку й б'ються на французькому березі.
func _fornovo() -> void:
	seed(4)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("fornovo")
	var of := func(u: String) -> Array: return s.forms.filter(func(f): return f.unit == u)
	ok(of.call("condottieri").size() == 4 and of.call("provisionati").size() == 3 and of.call("mounted_crossbows").size() == 1, "кондотьєри, провізіонати й кінні арбалетники на полі")
	var bow = of.call("mounted_crossbows")[0].blocks[0]
	ok(bow.xbow and bow.carbine and s.fire.arm(bow) == "BOW" and bow.ammo == int(s.B["CARBINE_SHOTS"]), "кінний арбалетник стріляє болтами")
	ok(s.forms.all(func(f): return s.soil.marsh(f.c) < 0.1), "війська стоять на сухому")
	var over := {}
	while s.t < 150.0 and not s.done:
		s.tick()
		s.events.clear()
		for f in s.forms:
			if f.side == 1 and f.c.y > 20.0: over[f.id] = true
	ok(over.size() >= 2, "Ліга перейшла річку: загонів на тому березі %d" % over.size())
	s.close()


## Заскочені зненацька (Ландріано): колона стоїть боком, розстановки в гравця нема, бій починається на паузі; у ворога все як завжди.
func _caught() -> void:
	seed(5)
	var s = Battle.new()
	s.setup("landriano")
	ok(s.side_forms(0).all(func(f): return absf(rad_to_deg(f.face.angle_to(Vector2(0, -1)))) > 60.0), "французи на марші: боком до ворога")
	ok(s.side_forms(1).all(func(f): return f.face.dot(Vector2(0, 1)) > 0.99), "іспанці — лицем")
	s.phase.begin()
	ok(s.log.any(func(l): return "Розставлятись нема коли" in str(l)), "журнал каже, що розставлятись нема коли")
	s.ai_sides = [true, true]
	var t := 0.0
	while s.t < 60.0 and not s.done and t == 0.0:
		s.tick()
		s.events.clear()
		if s.side_forms(0).filter(func(f): return f.active() and f.face.y < -0.5).size() >= 4: t = s.t
	ok(t > 2.0, "комп'ютер повертає колону лицем, та не за мить (%.0f с)" % t)
	s.close()
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.start("landriano", 0)
	ok(not m.view.sim.phase.deploying and m.view.paused, "за французів: без розстановки, на паузі")
	m.start("landriano", 1)
	ok(m.view.sim.phase.deploying, "за іспанців розстановка є")
	m.to_menu()
	m.queue_free()
	await get_tree().process_frame


## Кожна з італійських воєн, де була польова битва, має свою: роки битв на вкладці потрапляють у всі сім проміжків. Нові битви доходять до діла.
func _more_wars() -> void:
	var years: Array = Battle.BATTLES.values().filter(func(b): return b is Dictionary and b.get("tab") == "italy").map(func(b): return int(b["year"]))
	for w in [[1494, 1498], [1499, 1504], [1508, 1516], [1521, 1526], [1526, 1530], [1542, 1546], [1551, 1559]]:
		ok(years.any(func(y): return y >= w[0] and y <= w[1]), "війна %d–%d має битву" % w)
	for k in ["agnadello", "landriano", "marciano"]:
		seed(6)
		var s = Battle.new()
		s.ai_sides = [true, true]
		s.setup(k)
		ok(s.forms.all(func(f): return s.soil.marsh(f.c) < 0.1), "%s: війська стоять на сухому" % k)
		while s.t < 120.0 and not s.done:
			s.tick()
			s.events.clear()
		var hurt: Array = [0, 1].map(func(i): return s.forms.filter(func(f): return f.side == i and f.men() < f.n0).size())
		ok(hurt[0] >= 3 and hurt[1] >= 3, "%s: за дві хвилини б'ються обидва війська (%d і %d загонів)" % [k, hurt[0], hurt[1]])
		s.close()


## Справи вдома: рада міста, люди на дорученнях, табір, чутки й виклик.
func _campaign_home() -> void:
	var c := Campaign.new()
	c.start("milan", 0, dice, {})
	ok(not c.Home.on(c) and not c.s.has("staff") and c.Home.idle(c, 0).is_empty(), "дім: навчальна кампанія лишилась простою")
	c = Campaign.new()
	c.start("italy", 0, dice, {})
	c.s["ask"].clear()
	var hm: GDScript = c.Home
	ok(hm.on(c) and "milan" in hm.idle(c, 0) and not "henuia" in hm.idle(c, 1), "дім: ради чекають на свого господаря")
	c.s["gold"][0] = 500
	var got: int = c.yields("milan")
	var mur: int = c.walls("milan")
	ok(hm.build(c, 0, "milan", "market") and c.s["gold"][0] == 465 and not hm.build(c, 0, "milan", "walls"), "дім: одна справа за раз, гроші наперед")
	for i in 4: hm.begin(c, 0)
	ok(hm.has(c, "milan", "market") and c.yields("milan") == got + 2, "дім: ринок дає дохід")
	ok(hm.why_not(c, 0, "milan", "market") != "", "дім: двічі того самого не будують")
	hm.build(c, 0, "milan", "walls")
	c.Staff.send(c, 0, "engineer", "build", "milan")
	for i in 2: hm.begin(c, 0)
	ok(c.walls("milan") == mur + 2, "дім: інженер удвічі швидший, мури вищі")
	hm.build(c, 0, "milan", "foundry")
	for i in 7: hm.begin(c, 0)
	var n: int = c.at("milan", 0)[0]["squads"].size()
	ok(hm.guns(c, 0, "milan") and c.at("milan", 0)[0]["squads"].size() == n + 1 and not hm.guns(c, 0, "milan"), "дім: ливарня дала гармати, одні")
	hm.build(c, 0, "milan", "drill")
	for i in 4: hm.begin(c, 0)
	var at_milan: Dictionary = c.at("milan", 0)[0]
	at_milan["squads"] = at_milan["squads"].slice(0, 3)
	c.s["towns"]["milan"]["stock"][0] = 1
	ok(c.hire(0, "milan", 0) and c.at("milan", 0)[0]["squads"][-1]["xp"] == 1, "дім: збройня вчить новобранців")
	hm.burn(c, "milan")
	ok(not hm.has(c, "milan", "drill") and hm.has(c, "milan", "foundry"), "дім: грабунок палить останню будову")
	# люди
	var st: GDScript = c.Staff
	st.recall(c, 0, "engineer")
	ok(st.idle(c, 0).size() == 4 and st.why_not(c, 0, "engineer", "build") != "", "люди: нема будови — нема що квапити")
	var gold: int = c.s["gold"][0]
	ok(st.send(c, 0, "purse", "loan") and c.s["gold"][0] == gold + 40 and st.why_not(c, 0, "purse", "loan") != "", "люди: позика одна")
	c.s["turn"] = 8
	c.s["gold"][0] = 10
	var trust: int = c.Court.state(c, 0)["trust"]
	st.begin(c, 0)
	ok(c.s["gold"][0] == 0 and c.Court.state(c, 0)["trust"] == trust - 10 and not "purse" in st.idle(c, 0) and st.why_not(c, 0, "purse", "count") != "", "люди: борг не вернули — скарбника нема")
	c.s["gold"][0] = 200
	var foe_town: String = st.places(c, 0, "foe_town")[0][0]
	var high: int = c.walls(foe_town)
	var took := 0
	var jail := 0
	for i in 40:
		c.s["staff"][0]["spy"] = st.blank()
		c.s["towns"][foe_town].erase("bribed")
		c.s["gold"][0] = 200
		st.send(c, 0, "spy", "bribe", foe_town)
		for j in 3: st.begin(c, 0)
		if c.walls(foe_town) == high - 3: took += 1
		elif int(st.who(c, 0, "spy")["away"]) > 0: jail += 1
	ok(took + jail == 40 and took > 12 and jail > 5, "люди: підкуп вдається не щоразу (%d із 40)" % took)
	c.s["staff"][0]["spy"] = st.blank()
	var far: Dictionary = c.armies(1)[-1]
	far["at"] = "palermo"
	c.look()
	ok(not c.sees(0, far), "люди: далекого війська не видно")
	c.s["rumor"][0][str(far["id"])] = {"at": "palermo", "turn": 8, "big": 3}
	ok(c.Hunt.heard(c, 0).any(func(q): return q[0]["id"] == far["id"]), "чутки: про нього говорять")
	ok(st.send(c, 0, "spy", "watch", str(far["id"])) and c.sees(0, far), "люди: шпигун його бачить")
	far["at"] = "messina"
	c.look()
	ok(c.sees(0, far), "люди: і не губить")
	var id: String = st.places(c, 0, "state")[0][0]
	var mood: int = c.States.state(c, id)["mood"][0]
	st.send(c, 0, "envoy", "guest", id)
	st.begin(c, 0)
	ok(c.States.state(c, id)["mood"][0] == mini(100, mood + 2), "люди: гість подобається князеві")
	# табір
	var a: Dictionary = c.armies(0)[0]
	a["moves"] = int(c.d["points"])
	a["full"] = a["moves"]
	a["mode"] = ""
	for q in a["squads"]: q["xp"] = 0
	for i in 3:
		a["mode"] = ""
		a["moves"] = a["full"]
		ok(hm.set_task(c, a, "drill"), "табір: муштра, хід %d" % i)
		hm.finish(c, 0)
	ok(a["squads"].filter(func(q): return q["xp"] == 1).size() == 1 and not hm.dug(a), "табір: три ходи муштри — один загін навчено, ровів нема")
	# виклик
	var b: Dictionary = c.armies(1)[0]
	a["at"] = "milan"
	a["mode"] = ""
	a["moves"] = a["full"]
	for k in c.ways["milan"]: if not c.towns.has(k[0]): b["at"] = k[0]
	b["shut"] = false
	b["squads"] = b["squads"].slice(0, 1)
	c.look()
	ok(c.Hunt.dare(c, a) and c.s["fight"].is_empty() and int(b["zeal"][0]) < 0 and c.Hunt.why_not(c, a) != "", "виклик: слабкий ховається, і це чути; двічі поспіль не кличуть")
	c.s["dared"] = [-99, -99]
	a["moves"] = a["full"]
	for i in 6: b["squads"].append(c.squad("lands"))
	c.Hunt.dare(c, a)
	ok(not c.s["fight"].is_empty() and not c.can_decline(), "виклик: дужчий виходить, і вже не втече")
	c.s["fight"] = {}
	c.Hunt.answer(c, {"kind": "dare", "side": 0, "army": a["id"], "foe": b["id"], "at": a["at"]}, true)
	ok(not c.s["fight"].is_empty() and c.s["fight"]["at"] == "milan", "виклик: прийняв гравець — бій у нього")
	c.s["fight"] = {}
	# запис і спадок
	c.s["over"] = 0
	var heir: Dictionary = c.Chronicle.sum_up(c, 0)
	ok(heir["built"]["milan"] == ["market", "walls", "foundry"], "дім: збудоване йде в хроніку")
	var txt := JSON.stringify(c.s)
	c.s = Campaign.U.whole(JSON.parse_string(txt))
	ok(c.Home.has(c, "milan", "walls") and st.told(c, 0, "spy") != "", "дім: переживає запис")


## Кінні стрільці: стріляють на ходу, розряджають усе, що мають, їдуть набивати й вертаються. Женуть їх — стріляють через круп.
func _riders_fire() -> void:
	var aim := func(q): q.order_attack(q.forms[0], q.forms[2], false)
	var s = duel({"type": "mounted_arquebus", "x": 0, "y": 95}, {"type": bare(), "x": 0, "y": 20}, 0.1, aim)
	var b = s.forms[0].blocks[0]
	var going := 0
	var far := 0.0
	var runs := 0
	var was := ""
	while s.t < 75.0:
		s.tick()
		for e in s.events:
			if e["k"] == "volley" and e["b"] == b and s.forms[0].pace > 2.0: going += int(e["count"])
		s.events.clear()
		if b.loaded == 0: far = maxf(far, s.forms[0].c.distance_to(s.forms[2].c))
		if s.forms[0].rd == "in" and was == "load": runs += 1
		was = s.forms[0].rd
	ok(going >= 60, "кінні аркебузири стріляють на ходу (%d пострілів)" % going)
	ok(far > 85.0 and runs >= 1 and not s.forms[0].engaged, "розрядили — від'їхали набивати (на %.0f м) і вернулись (разів: %d)" % [far, runs])
	ok(int(s.forms[0].losses.get("own", 0)) <= 2, "задні ряди не стріляють своїм у спини (%d)" % int(s.forms[0].losses.get("own", 0)))
	s.close()
	# кілька пістолів: рейтари дають три черги поспіль, не набиваючи
	s = duel({"type": "reiters", "x": 0, "y": 60, "mode": "caracole"}, {"type": bare(), "x": 0, "y": 10}, 0.1, aim)
	b = s.forms[0].blocks[0]
	var shots := 0
	var from := -1.0
	while s.t < 60.0 and b.loaded != 0:
		s.tick()
		for e in s.events:
			if e["k"] == "volley" and e["b"] == b:
				shots += int(e["count"])
				if from < 0.0: from = s.t
		s.events.clear()
	ok(shots >= 200 and s.t - from < 32.0, "рейтари: %d пострілів за %.0f с, перш ніж набивати" % [shots, s.t - from])
	s.close()
	# легкий, за яким женуться, огризається
	s = duel({"type": "mounted_arquebus", "x": 0, "y": 20}, {"type": "gendarmes", "x": 0, "y": 80}, 0.1, func(q):
		q.order_attack(q.forms[0], q.forms[2], false); q.order_attack(q.forms[2], q.forms[0], true))
	shots = 0
	while s.t < 45.0:
		s.tick()
		for e in s.events:
			if e["k"] == "volley" and e["b"] == s.forms[0].blocks[0]: shots += int(e["count"])
		s.events.clear()
		if s.forms[2].order != "attack" and not s.forms[2].engaged: s.order_attack(s.forms[2], s.forms[0], true)
	ok(shots > 40 and s.forms[0].men() > 70, "від жандармів утікають, та встигають вистрілити (%d пострілів, лишилось %d)" % [shots, s.forms[0].men()])
	s.close()
	# залп і палаш: один залп за кілька кроків, тоді рубка
	for u in ["cuirassiers", "swedes"]:
		s = duel({"type": u, "x": 0, "y": 60}, {"type": "arquebus", "x": 0, "y": 30}, 0.1, func(q):
			q.forms[2].fire = false
			q.order_attack(q.forms[0], q.forms[2], true))
		var near := 99.0
		shots = 0
		while s.t < 30.0 and not s.forms[0].engaged:
			s.tick()
			for e in s.events:
				if e["k"] == "volley" and e["b"] == s.forms[0].blocks[0]:
					shots += int(e["count"])
					near = s.ai._gap(s.forms[2].blocks[0], s.forms[0].c)
			s.events.clear()
		ok(shots >= 20 and shots <= 40 and near < 22.0 and s.forms[0].engaged, "%s: залп (%d) за %.0f м до удару й одразу в рубку" % [u, shots, near])
		s.close()


## Арбалетники: розсип, перший залп разом, далі рівна мжичка.
func _bolts() -> void:
	var s = duel({"type": "crossbows", "x": 0, "y": 20}, {"type": bare(), "x": 0, "y": 40}, 0.1)
	var b = s.forms[0].blocks[0]
	var v: Array = []
	while s.t < 60.0:
		s.tick()
		for e in s.events:
			if e["k"] == "volley" and e["b"] == b: v.append([s.t, int(e["count"])])
		s.events.clear()
	ok(b.gap > 1.3, "стоять розсипом")
	var first := 0
	var later := {}
	for q in v:
		if q[0] - v[0][0] < 0.7: first += q[1]
		elif q[0] - v[0][0] > 15.0: later[int(q[0] * 5.0)] = int(later.get(int(q[0] * 5.0), 0)) + q[1]
	ok(first > b.n * 0.5, "перший залп разом (%d із %d)" % [first, b.n])
	ok(later.size() >= 12 and later.values().max() < b.n * 0.4, "далі кожен, щойно зарядив: %d пострілів уроздріб, найбільше разом %d" % [later.size(), later.values().max() if not later.is_empty() else 0])
	s.close()


## Драгуни: доїхали верхи, злізли, стріляють пішки, коні позаду, і назад у сідло.
func _dragoons() -> void:
	var s = duel({"type": "dragoons", "x": 0, "y": 200}, {"type": bare(), "x": 0, "y": 20}, 0.1, func(q): q.order_move(q.forms[0], Vector2(0, 55), Vector2(0, -1), false))
	var f = s.forms[0]
	ok(f.is_cav() and f.men() == 80 and f.spare != null and f.ponies.n == 0, "починають верхи, вісімдесят людей")
	while s.t < 25.0: s.tick()
	var near: float = f.c.y
	s.cmd("order_mode", [f, "foot"])
	s.tick()
	ok(f.is_cav(), "злазять не вмить")
	while s.t < 34.0: s.tick()
	ok(not f.is_cav() and f.men() == 80 and f.ponies.n == 80 and near < 75.0, "спішились: %d людей, %d коней позаду" % [f.men(), f.ponies.n])
	var b = f.blocks[0]
	while s.t < 70.0: s.tick()
	ok(b.last_fire > 0.0 and int(s.forms[2].losses.get("shot", 0)) > 2, "пішки стріляють (убито %d)" % int(s.forms[2].losses.get("shot", 0)))
	var horse := Vector2.ZERO
	for i in f.ponies.n: horse += f.ponies.pos[i] / f.ponies.n
	ok((horse - f.c).dot(f.face) < -8.0, "коні за спинами (%.0f м)" % (horse - f.c).dot(f.face))
	var n: int = f.men()
	s.cmd("order_mode", [f, "ride"])
	while s.t < 79.0: s.tick()
	ok(f.is_cav() and f.men() == n and f.ponies.n == 0, "знову в сідлі, ніхто не загубився (%d)" % f.men())
	s.close()


## Ніч на 02.01.2027: вийти з бою бігом, наказ під час пересадки, вибір цілі, неробство.
func _clean_break() -> void:
	for u in ["croats", "arquebus"]:
		var s = duel({"type": u, "x": 0, "y": 60}, {"type": "battaglia" if u == "arquebus" else "arquebus", "x": 0, "y": 20}, 0.1, func(q): q.order_attack(q.forms[0], q.forms[2], true))
		var f = s.forms[0]
		while s.t < 60.0 and not f.engaged: s.tick()
		var t0: float = s.t + 3.0
		while s.t < t0: s.tick()
		var mid := func() -> Vector2: return Array(f.blocks[0].pos).slice(0, f.blocks[0].n).reduce(func(x, y): return x + y, Vector2.ZERO) / f.blocks[0].n
		var from: Vector2 = mid.call()
		ok(f.engaged, "%s: зчепились" % u)
		s.cmd("order_move", [f, from + Vector2(0, 90), Vector2(0, -1), true])
		t0 = s.t
		while s.t < t0 + 30.0 and f.active() and mid.call().y - from.y < 30.0: s.tick()
		ok(f.active() and s.t - t0 < (11.0 if u == "croats" else 15.0), "%s: вийшли з бою за %.1f с" % [u, s.t - t0])
		s.close()
	var s2 = duel({"type": "dragoons", "x": 0, "y": 200}, {"type": bare(), "x": 0, "y": 200}, 2.0)
	var d = s2.forms[0]
	s2.cmd("order_mode", [d, "foot"])
	while s2.t < 3.0: s2.tick()
	s2.cmd("order_move", [d, Vector2(0, 150), Vector2(0, -1), false])
	while s2.t < 12.0: s2.tick()
	ok(not d.is_cav() and d.order == "move" and d.dest.distance_to(Vector2(0, 150)) < 1.0, "драгуни: злізли, а тоді пішли, куди сказано (%s, %s, %s)" % [d.mode, d.order, d.swap_to])
	s2.close()


func _keeps_choice() -> void:
	var s = duel({"type": "battaglia", "x": 0, "y": 60}, {"type": "tercio", "x": 0, "y": 40}, 1.0)
	var f = s.forms[0]
	var foe = s.forms[2]
	s.ai_sides[0] = true
	f.stance = "advance"
	f.order = "idle"
	f.dest_face = Vector2(0, 1)          # лице, з яким стояли до атаки
	s.ai._hit(f, foe)
	ok(f.dest_face == Vector2.ZERO, "атака забуває, куди дивились до неї")
	foe.routed = true
	var look: Vector2 = f.face
	f.ai_t = 9.0
	s.tick()
	ok(f.order == "idle" and f.dest_face.dot(look) > 0.95, "ворог утік — лице лишається, куди йшли")
	s.close()
	s = duel({"type": "battaglia", "x": 0, "y": 60}, {"type": "tercio", "x": 0, "y": 40}, 6.0)
	f = s.forms[0]
	foe = s.forms[2]
	s.ai_sides[0] = true
	# без діла посеред бою
	s.t = 100.0
	foe.seen_t = 100.0
	f.stance = "advance"
	f.order = "idle"
	f.idle_n = 50.0
	s.ai._bored(f, foe)
	ok(f.errand == foe, "хто нудиться, знаходить собі ворога")
	f.errand = null
	f.idle_n = 50.0
	f.stance = "hold"
	ok(not s.ai._bored(f, foe), "хто тримає місце, той тримає")
	s.close()


## Облога: крізь мур не ходять, не бачать і не б'ють; ядра роблять пролом; під бастіоном вибухає порох.
func _walls() -> void:
	seed(dice)
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("padua")
	var fort = s.fort
	ok(fort.on and fort.open_gaps().size() == 1, "мур є, і в ньому один пролом")
	ok(fort.between(Vector2(-20, 30), Vector2(-20, 60)) and not fort.between(Vector2(34, 30), Vector2(34, 60)), "мур ділить поле, пролом — ні")
	ok(s.height(Vector2(-20, 45)) > 5.0 and s.height(Vector2(34, 45)) < 2.0 and s.height(Vector2(-20, 36)) < -1.5, "насип високий, пролом низький, перед муром рів")
	ok(s.fire._clear_line(s.forms[2].blocks[0], Vector2(-10, 43), Vector2(-10, -30)), "з муру видно поле")
	ok(not s.fire._clear_line(s.forms[2].blocks[0], Vector2(-10, -30), Vector2(-10, 75)), "ізнадвору крізь мур не стріляють")
	# загін іде в місто: лише проломом
	var f = s.forms.filter(func(q): return q.side == 1 and q.type == "landsknecht")[0]
	for o in s.forms:
		if o != f:
			o.gone = true
	s.forms = [f] + s.forms.filter(func(q): return q.name.contains("Резерв"))
	s.forms[1].gone = false
	s.forms[1].c = Vector2(-250, 250)
	s.order_move(f, Vector2(-20, 110))
	var through := 0
	for i in 20 * 110:
		var was: PackedVector2Array = f.blocks[0].pos.duplicate()
		s.tick()
		for k in mini(f.blocks[0].n, was.size()):
			if was[k].distance_to(f.blocks[0].pos[k]) < 1.5 and fort.between(was[k], f.blocks[0].pos[k]):
				through += 1
	ok(f.c.distance_to(Vector2(-20, 110)) < 15.0, "загін дійшов у місто (%s)" % f.c)
	ok(through < 15, "і ніхто не пройшов крізь цеглу (%d)" % through)
	ok(Array(f.blocks[0].pos.slice(0, f.blocks[0].n)).all(func(p): return fort.inside(p)), "за муром не лишився ніхто")
	# ядра
	var g: Dictionary = fort.walls[0]["gaps"][2]
	for i in int(g["hp0"]) + 1:
		fort.hit(g["p"] + Vector2(2, 1), null, false)
	ok(g["hp"] <= 0.0 and not fort.between(Vector2(106, 30), Vector2(106, 60)), "мур обвалився — крізь нього вже йдуть")
	ok(s.height(Vector2(106, 45)) < 2.0, "і насип у тому місці просів")
	# міна
	f.c = Vector2(-70, 26)
	for b in f.blocks:
		b.c = f.c
		for i in b.n:
			b.pos[i] = f.c + Vector2.from_angle(i) * (i % 11)
	var n0: int = f.men()
	fort._mine()
	ok(fort.blown and f.men() < n0 * 0.8, "порох під бастіоном (%d → %d)" % [n0, f.men()])
	s.close()
	# гармати самі знаходять слабке місце
	s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("padua", dice)
	for i in 20 * 45:
		s.tick()
		s.events.clear()
	var hurt: float = s.fort.walls[0]["gaps"].reduce(func(a, q): return a + (q["hp0"] - q["hp"] if q["hp0"] > 1.0 else 0.0), 0.0)
	ok(hurt > 4.0, "облогові гармати самі б'ють мур (влучань %.0f)" % hurt)
	ok(s.fort.note() != "" or s.fort.open_gaps().size() > 1, "і видно, скільки він іще витримає")
	s.close()


## Підкріплення: доти їх нема, тоді приходять, свої веселішають, а війна без них не кінчається.
func _reserves() -> void:
	seed(dice)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("lutzen", dice)
	var pap = s.late.awaited(0)
	ok(pap.size() == 1 and pap[0].name.contains("Паппенгайм") and not pap[0] in s.forms, "Паппенгайма на початку нема")
	pap = pap[0]
	var w: float = pap.late
	while s.t < w - 0.2:
		s.tick()
		s.events.clear()
	ok(not pap in s.forms, "і за мить до строку нема")
	for i in 10:
		s.tick()
	ok(pap in s.forms and pap.men() == pap.n0 and absf(pap.c.y) > 200.0, "прийшов вчасно, свіжий, від краю поля")
	ok(s.crew.staff.any(func(q): return q.f == pap), "із сурмачами й прапором")
	ok(s.log.any(func(l): return str(l["text"]).contains("свіжі сили")), "і журнал про це каже")
	var at: Vector2 = pap.c
	for i in 20 * 20:
		s.tick()
		s.events.clear()
	ok(pap.c.distance_to(at) > 30.0, "і йде в бій, а не стоїть")
	s.close()
	s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("lutzen", dice)
	for f in s.forms:
		if f.side == 0:
			f.routed = true
	s.tick()
	ok(not s.done and s.late.awaited(0)[0].late < 10.0, "наші втекли, а свіжі надходять: бій іще не програно")
	var row: Array = s.summary()["sides"][0]["forms"].filter(func(r): return r["name"].contains("Паппенгайм"))
	ok(row.size() == 1 and row[0]["down"] == 0, "у підсумку він теж є")
	s.close()


## Задум комп'ютера: слабке крило, гармати спершу, дірка в лінії, відхід цілих загонів.
func _design() -> void:
	seed(dice)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("breitenfeld", dice)
	var g = s.grand
	for f in s.forms:
		f.seen_t = s.t
	g._choose(0, {-1: 300.0, 0: 800.0, 1: 300.0}, {-1: 300.0, 0: 800.0, 1: 90.0})
	ok(g.aim[0] == 1, "б'є туди, де ворог слабший")
	g._choose(0, {-1: 900.0, 0: 800.0, 1: 100.0}, {-1: 100.0, 0: 800.0, 1: 300.0})
	ok(g.aim[0] == 1, "і не передумує за мить")
	g.aim_t[0] = -99.0
	g._choose(0, {-1: 300.0, 0: 800.0, 1: 300.0}, {-1: 290.0, 0: 800.0, 1: 300.0})
	ok(g.aim[0] == 0, "сили рівні — нема чого вигадувати")
	# зламаний загін у лінії — дірка
	var foot: Array = s.plan._foot(0)
	var gone = foot[0]
	var near = foot[1]
	near.c = gone.c + Vector2(60, 20)
	var foe = s.plan._foot(1)[0]
	foe.c = gone.c + Vector2(0, -25)
	gone.routed = true
	g._t[0] = 0.0
	g.step(0)
	var hole: Array = g.gap(near)
	ok(hole.size() == 2 and hole[0].side == 1, "дірку в лінії видно")
	g.wits = [[], []]
	ok(g.gap(near).is_empty(), "без задуму — не бачить (для замірів)")
	near.order = "idle"
	near.pick = null
	s.ai.nearest_foe(near, true, true)
	ok(near.pick == null, "картинка лише питає, хто ворог, і бою не міняє")
	s.close()
	# відхід
	s = Battle.new()
	s.ai_sides = [true, true]
	s.setup("ceresole", dice)
	s.t = 60.0
	var free: Array = s.plan._foot(0)
	s.grand.share[0] = 0.3
	s.grand._fall_back(0)
	ok(free.filter(func(f): return f.duty == "rally").size() > 1 and s.grand.fell_t[0] >= 0.0, "бій програється — цілі загони відходять разом")
	ok(free.all(func(f): return f.duty != "rally" or f.rally_to.y > f.c.y), "назад, до свого краю")
	s.grand.fell_t[1] = -1.0
	s.grand.share[1] = 0.6
	s.grand._fall_back(1)
	ok(s.grand.fell_t[1] < 0.0, "хто виграє, той не відходить")
	s.close()


## Слово полководця: у кожній битві є що сказати, і воно про це поле.
func _speech() -> void:
	var S = load("res://scripts/view/speech.gd")
	var short: Array = []
	for k in Battle.BATTLES:
		if not Battle.BATTLES[k] is Dictionary or not Battle.BATTLES[k].get("tab", "") in ["italy", "thirty"]:
			continue
		var s = Battle.new()
		s.setup(k, dice)
		for side in 2:
			var l: Array = S.lines(s, side)
			if l.size() < 3 or l.any(func(q): return str(q).length() > 110 or str(q) == ""):
				short.append("%s/%d" % [k, side])
		if k == "padua":
			ok(str(S.lines(s, 0)).contains("пролом") and str(S.lines(s, 1)).contains("пролом"), "в облозі мова про пролом")
			ok(S.lines(s, 0) == S.lines(s, 0), "та сама битва — ті самі слова")
		s.close()
	ok(short.is_empty(), "у кожного полководця є слово (%s)" % ", ".join(short))


## Хата займається від ядра, а не в дощ; дим пожежі заважає цілитись.
func _on_fire() -> void:
	seed(dice)
	var s = Battle.new()
	s.setup("lutzen", dice)
	ok(s.houses.all(func(h): return h.has("fire")), "Лютцен горить від початку")
	s.close()
	s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("padua", dice)
	var h: Dictionary = s.houses[3]
	s.rain = 1.0
	for i in 200:
		s.land.ignite(h["p"])
	ok(not h.has("fire"), "у зливу не займається")
	s.rain = 0.0
	for i in 200:
		s.land.ignite(h["p"])
	ok(h.has("fire"), "насухо — займається")
	s.t = 30.0
	h["fire"] = 0.0
	for i in 40:
		s.land._burning(0.5)
	ok(s.smoke_between(h["p"], h["p"] + Vector2(12, 4)) > 0.3, "і дим стоїть над хатою")
	s.close()


## Нові роди є в битвах, у таблиці прогнозу й мають свій вигляд; хінети кидають дротики.
func _new_kinds() -> void:
	var t: Dictionary = load("res://scripts/view/forecast.gd").table()
	var Mesh3 = load("res://scripts/view/soldier_mesh.gd")
	for u in ["cuirassiers", "swedes", "dragoons", "forlorn", "musketeers"]:
		ok(Battle.BATTLES.values().any(func(b): return b is Dictionary and b.get("tab", "") != "test" and (b.get("army0", []) + b.get("army1", [])).any(func(a): return a["type"] == u)), "%s: є в історичній битві" % u)
		ok(t["front"].has(u) and t["front"]["tercio"].has(u), "%s: є в таблиці прогнозу" % u)
	for k in ["cuirass@reiter", "swede@reiter", "dopp@halberd", "led@reiter"]:
		ok(Mesh3.make(k, 1).get_surface_count() == 1, "%s: є модель" % k)
	var s = duel({"type": "ginetes", "x": 0, "y": 60}, {"type": bare(), "x": 0, "y": 20}, 0.1, func(q): q.order_attack(q.forms[0], q.forms[2], false))
	var near := 99.0
	while s.t < 40.0:
		s.tick()
		for e in s.events:
			if e["k"] == "volley" and e["b"] == s.forms[0].blocks[0]: near = minf(near, s.fire._edge(e["b"], s.forms[2].blocks[0]))
		s.events.clear()
	ok(near < 24.0 and int(s.forms[2].losses.get("shot", 0)) > 2 and not s.forms[0].engaged, "хінети кидають дротики за %.0f м (полягло %d) і не лізуть на піки" % [near, int(s.forms[2].losses.get("shot", 0))])
	s.close()
