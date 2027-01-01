extends Node
## Хто кого бере один на один — таблиця для прогнозу під курсором (scripts/view/forecast.gd).
##   godot --headless --path . res://tests/matchups.tscn -- --seeds=4 --out=res://data/matchups.json     наново, ~годину
##   godot --headless --path . res://tests/matchups.tscn -- --check=80 --seed=7                          чи справджується прогноз на випадкових боях
## front — ворог вільний і дивиться на нас; side — ворог уже б'ється з рівним собі, а ми заходимо збоку.
## Рахунок −1…1: чия частка сили (люди × дух) лишилась більша за 80 секунд бою.
const Battle := preload("res://scripts/sim/battle.gd")
const Forecast := preload("res://scripts/view/forecast.gd")
const WHO := ["tercio", "colunela", "battaglia", "landsknecht", "gascons", "arquebus", "dutch", "brigade", "gendarmes", "reiters", "mounted_arquebus", "stradiots", "crossbows", "ginetes", "light_horse", "croats", "italians", "condottieri", "mounted_crossbows", "provisionati", "cuirassiers", "swedes", "dragoons", "forlorn", "musketeers", "battery"]
const FIGHT := 80.0
var arg := {"seeds": "4", "out": "", "check": "0", "seed": "1", "part": "0/1"}


func _ready() -> void:
	Battle.load_data()
	for q in OS.get_cmdline_user_args():
		if "=" in q: arg[q.trim_prefix("--").get_slice("=", 0)] = q.get_slice("=", 1)
	if int(arg["check"]) > 0:
		_check(int(arg["check"]))
	else:
		_table()
	get_tree().quit()


func _table() -> void:
	var out := {"front": {}, "side": {}}
	var i := 0
	for way in out:
		for a in WHO:
			if a == "battery": continue
			for b in WHO:
				if arg.has("only") and not a in arg["only"].split(",") and not b in arg["only"].split(","): continue      # змінились один чи кілька родів — досить його рядка й стовпчика
				i += 1
				if i % int(arg["part"].get_slice("/", 1)) != int(arg["part"].get_slice("/", 0)): continue
				var sum := 0.0
				for sd in int(arg["seeds"]):
					var s = stage(a, b, way == "side", sd + 1)
					sum += play(s, s.forms[0], s.forms[1])
				out[way].get_or_add(a, {})[b] = snappedf(sum / int(arg["seeds"]), 0.01)
				print("ПАРА %s %s → %s  %.2f" % [way, a, b, out[way][a][b]])
	if arg["out"] != "":
		FileAccess.open(arg["out"], FileAccess.WRITE).store_string(JSON.stringify(out, "\t"))


## 0 — наш, 1 — ворог; збоку — ще й свій, що вже б'ється з ворогом (такий самий, як ворог).
func stage(a: String, b: String, side: bool, sd: int):
	seed(sd)
	var s = Battle.new()
	var mine: Array = [{"type": a, "x": 0, "y": 40}]
	if side: mine.append({"type": b if b != "battery" else "colunela", "x": 0, "y": 30})
	Battle.BATTLES["_m"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": mine + [{"type": "gendarmes", "x": -285, "y": 285}], "army1": [{"type": b, "x": 0, "y": 40}, {"type": "gendarmes", "x": 285, "y": 285}]}      # кіннота в кутах — щоб бій не скінчився сам
	s.setup("_m", sd)
	s.ai_sides = [false, false]
	var by := [[], []]
	for f in s.forms: by[f.side].append(f)
	var me = by[0][0]
	var he = by[1][0]
	s.forms = [me, he] + by[0].slice(1) + by[1].slice(1)
	for f in [by[0][-1], by[1][1]]:
		f.stance = "hold"
		f.order = "hold"
		f.alert = false
	_put(he, Vector2(0, -45), Vector2(0, 1))
	_put(me, Vector2(0, 45), Vector2(0, -1))
	if side:
		_put(me, Vector2(95, -45), Vector2(-1, 0))
		_put(by[0][1], Vector2(0, 5), Vector2(0, -1))
		s.order_attack(by[0][1], he, true)
		while s.t < 25.0 and not he.engaged: s.tick()
		for i in 60: s.tick()
	for i in 5: s.tick()
	s.events.clear()
	return s


func _put(f, at: Vector2, look: Vector2) -> void:
	f.c = at
	f.face = look
	f.dest = at
	for b in f.blocks:
		b.snap()


static func worth(f) -> float:
	return 0.0 if f.routed or f.gone else f.men() * (0.35 + 0.65 * f.spirit_share())


func play(s, me, he) -> float:
	var m0 := worth(me)
	var h0 := worth(he)
	if h0 <= 0.0:          # зламався ще до нашого удару
		return 1.0
	s.order_attack(me, he, not me.blocks[0].carbine and (me.core_role() != "" or not me.has_shot()))      # кінні аркебузири стріляють, а не рубаються
	var t0: float = s.t
	var met := -1.0
	while s.t - t0 < 150.0 and not s.done:
		s.tick()
		s.events.clear()
		if met < 0.0 and (me.engaged or worth(me) < m0 * 0.97 or worth(he) < h0 * 0.97): met = s.t
		if me.routed or he.routed or met > 0.0 and s.t - met > FIGHT: break
	return clampf(worth(me) / m0 - worth(he) / h0, -1.0, 1.0)


## Випадкові бої: інша чисельність, утома, дух. Чи слово прогнозу збіглося з тим, що вийшло.
func _check(n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(arg["seed"])
	var hit := {}
	for i in n:
		var a: String = WHO[r.randi() % 9]
		var b: String = WHO[r.randi() % 9]
		var side := r.randf() < 0.35
		var s = stage(a, b, side, 1000 + i)
		var me = s.forms[0]
		var he = s.forms[1]
		for f in [me, he]:
			var cut := r.randf_range(0.0, 0.55)
			for k in f.blocks:
				for j in int(k.n * cut): k.kill_at(r.randi() % k.n)
				k.rebuild()
			f.morale = f.morale0 * r.randf_range(0.55, 1.0)
			f.fatigue = r.randf_range(0.0, 60.0)
		var p: Dictionary = Forecast.look(s, [me], he)
		var got := play(s, me, he)
		var q: Array = hit.get_or_add(p["word"], [0, 0, 0, 0.0])
		q[0 if got > 0.15 else (2 if got < -0.15 else 1)] += 1
		q[3] += got
		print("БІЙ %s → %s%s  прогноз %.2f «%s» (%s)  вийшло %.2f" % [a, b, " збоку" if side else "", p["v"], p["word"], p["why"], got])
	for w in hit:
		print("СЛОВО «%s»: виграли %d, рівно %d, програли %d, середнє %.2f" % [w, hit[w][0], hit[w][1], hit[w][2], hit[w][3] / (hit[w][0] + hit[w][1] + hit[w][2])])
