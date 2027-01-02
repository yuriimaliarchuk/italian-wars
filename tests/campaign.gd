extends Node
## Кампанія комп'ютера проти комп'ютера: godot --headless --path . res://tests/campaign.tscn -- --n=40
## --chain=italian (чи thirty) — усі розділи війни поспіль: світ переходить далі, спадок несе то одна сторона, то друга.
## --pair=ambush (ford, plain, storm1, storm2, storm3) — ті самі дві армії, по черзі боронять: скільки коштує засідка чи брід на полі.
## --log — розповісти одну війну хід за ходом; --real=20 --from=300 — справжні бої з кампанії проти шансів автобою.
const Battle := preload("res://scripts/sim/battle.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")


func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		arg[kv[0]] = kv[1] if kv.size() > 1 else ""
	Battle.load_data()
	if arg.has("pair"):
		_pair(arg["pair"], int(arg.get("n", "10")), int(arg.get("from", "0")))
		get_tree().quit()
		return
	if arg.has("chain"):
		_chain(arg["chain"], int(arg.get("n", "6")), int(arg.get("from", "0")))
		get_tree().quit()
		return
	var real := int(arg.get("real", "0"))
	var n := int(arg.get("n", "40" if real == 0 else "99"))
	var win := {0: 0, 1: 0, -1: 0}
	var stat := {"fights": 0, "att": 0, "asks": 0, "home": 0, "loot": 0, "declined": 0, "falls": 0, "raids": 0, "sacks": 0, "ransom": 0, "recruit": 0, "kills": 0, "surprise": 0, "traits": 0, "aid": 0, "march": 0, "camp": 0, "trap": 0}
	var turns: Array = []
	var shown := 0
	var sums := {"p": 0.0, "won": 0, "draw": 0, "keep_w": 0.0, "keep_l": 0.0, "t": 0.0}
	for r in n:
		var c := Campaign.new()
		c.start(arg.get("map", "milan"), -1, r + 1 + int(arg.get("from", "0")))
		var seen := 0
		var steps := 0
		while c.s["over"] == -2:
			steps += 1
			if steps > 20000:
				print("FAIL застрягли: ", c.s["turn"], c.s["fight"]); get_tree().quit(1); return
			if not c.s["fight"].is_empty():
				stat["fights"] += 1
				if c.s["fight"]["ambush"]: stat["trap"] += 1
				for q in c.s["fight"]["aid"]: if not q.is_empty(): stat["aid"] += 1
				if shown < real and stat["fights"] % 5 == int(arg.get("from", "0")) % 5:      # кожен п'ятий: війни починаються схоже, а перший бій щоразу той самий
					shown += 1
					_real(c, sums, shown + int(arg.get("from", "0")))
				else:
					Bridge.auto(c)
			else:
				var was: Array = c.s["armies"].map(func(a): return a["mode"])
				c.step()
				var now: Array = c.s["armies"].map(func(a): return a["mode"])
				for m in ["march", "camp"]: stat[m] += maxi(0, now.count(m) - was.count(m))
			for l in c.s["log"].slice(-12):
				if l.has("read"): continue
				l["read"] = true
				var t: String = l["text"]
				for w in [["вимагають", "asks"], ["пішли додому", "home"], ["грабують", "loot"], ["зачиняється", "declined"], ["ухиляється", "declined"], ["здалося", "falls"], ["спустошує", "raids"], ["на грабунок", "sacks"], ["за викуп", "ransom"], ["на службу", "recruit"], ["страчено", "kills"], ["не чекали", "surprise"], ["тепер «", "traits"]]:
					if w[0] in t: stat[w[1]] += 1
				if arg.has("log") and r == 0:
					print("%-28s %s   [скарб %s, сила %d:%d]" % [c.date(), t, c.s["gold"], _all(c, 0), _all(c, 1)])
			if real > 0 and shown >= real: break
		if real > 0 and shown >= real: break
		if arg.has("log") and r < 6:
			print("кінець %d: скарб %s, сила %d:%d; %s" % [r + 1, c.s["gold"], _all(c, 0), _all(c, 1), c.s["armies"].map(func(a): return "%s %d@%s×%d стоїть %d%s" % [a["lead"], a["side"], a["at"], a["squads"].size(), a["still"], " за мурами" if a["shut"] else ""])])
		win[c.s["over"]] += 1
		turns.append(c.s["turn"])
	if real > 0:
		print("справжні бої: %d; хто йшов, переміг %d, нічиїх %d, автобій чекав %.1f; лишається у переможця %.2f, у переможеного %.2f; %d с" % [shown, sums["won"], sums["draw"], sums["p"], sums["keep_w"] / maxi(1, shown), sums["keep_l"] / maxi(1, shown), sums["t"] / shown])
	else:
		turns.sort()
		var first: String = Campaign.file(str(arg.get("map", "milan")))["sides"][0]["name"]
		print("%s %d : %d Імперія, нічиїх %d; ходів: половина до %d, найдовша %d, дійшли до кінця %d" % [first, win[0], win[1], win[-1], turns[turns.size() / 2], turns[-1], turns.count(104)])
		for k in stat: stat[k] = snappedf(float(stat[k]) / n, 0.1)
		print("за війну: ", stat)
	get_tree().quit()


func _all(c, side: int) -> float:
	return c.armies(side).reduce(func(x, a): return x + c.power(a), 0.0)


func _real(c, sums: Dictionary, i: int) -> void:
	var f: Dictionary = c.s["fight"].duplicate()
	var a: Dictionary = c.army(f["att"])
	var b: Dictionary = c.army(f["def"])
	var p: float = Bridge.odds(c)
	var pw := [c.power(a), c.power(b)]
	var aid := [c.sum(preload("res://scripts/campaign/campaign_deeds.gd").aid_squads(c, 0)), c.sum(preload("res://scripts/campaign/campaign_deeds.gd").aid_squads(c, 1))]
	var cav := [a, b].map(func(x): return x["squads"].reduce(func(n, q): return n + (float(q["part"]) * c.troop(q)["power"] if Bridge.arm(c.troop(q)["type"]) == "cav" else 0.0), 0.0))      # скільки з сили — кіннота
	var dug := "табір" if b["mode"] == "camp" else ("окоп" if b["still"] > 0 and not f["sortie"] else "-")
	Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
	var sim := Battle.new()
	sim.ai_sides = [true, true]
	sim.setup(Bridge.KEY, i)
	var t0 := Time.get_ticks_msec()
	while not sim.done:
		sim.tick()
		if OS.get_cmdline_user_args().has("--slow") and sim.ticks % 1000 == 0: printerr("%d с бою — %d с" % [sim.t, (Time.get_ticks_msec() - t0) / 1000])
		sim.events.clear()
	var was := [a["squads"].duplicate(), b["squads"].duplicate()]
	var m0 := was.map(func(l): return l.reduce(func(x, q): return x + float(q["part"]) * c.troop(q)["power"], 0.0))
	Bridge.take(c, sim)
	var m1 := was.map(func(l): return l.reduce(func(x, q): return x + float(q["part"]) * c.troop(q)["power"], 0.0))
	var keep := [m1[0] / m0[0], m1[1] / m0[1]]
	print("%2d %-12s сили %4.1f:%4.1f підмога %4.1f:%4.1f кінних %4.1f:%4.1f %s шанс %.2f → %s, %d с, лишилось %.2f / %.2f" % [i, c.title(f["at"]), pw[0], pw[1], aid[0], aid[1], cav[0], cav[1], dug + (" засідка" if f["ambush"] else "") + (" брід" if f.get("ford", false) else "") + (" штурм" if f.has("storm") else ""), p, {1: "взяв", 0: "відбили", -1: "нічия"}[sim.winner], sim.t, keep[0], keep[1]])
	sums["p"] += p
	sums["t"] += sim.t
	if sim.winner == 1: sums["won"] += 1
	if sim.winner < 0: sums["draw"] += 1
	else:
		sums["keep_w"] += keep[0 if sim.winner == 1 else 1]
		sums["keep_l"] += keep[1 if sim.winner == 1 else 0]
	sim.close()


func _chain(id: String, n: int, from: int) -> void:
	const Chronicle := preload("res://scripts/campaign/campaign_chronicle.gd")
	var parts: Array = Chronicle.parts().filter(func(p): return not p["school"] and (id == "all" or p["war"] == id))
	var win := {}
	for r in n:
		var side := r % 2
		var heir := {}
		for p in parts:
			var c := Campaign.new()
			c.start(p["key"], -1, r + 1 + from, heir)
			var file: Dictionary = {}
			for t in c.d["towns"]: file[t["id"]] = int(t["owner"])
			var odd: Array = c.towns.keys().filter(func(k): return c.owner(k) != file[k])
			var has := [0, 1].map(func(i): return c.towns.keys().filter(func(k): return c.owner(k) == i).size())
			var pow := [_all(c, 0), _all(c, 1)]
			var steps := 0
			while c.s["over"] == -2:
				steps += 1
				if steps > 30000: print("FAIL застрягли"); return
				if c.s["fight"].is_empty(): c.step()
				else: Bridge.auto(c)
			if not win.has(p["key"]): win[p["key"]] = [0, 0, 0]
			win[p["key"]][c.s["over"] if c.s["over"] >= 0 else 2] += 1
			print("%d %-8s несе %d: інакших міст %2d, міст %d:%d, сила %d:%d, мета %s → %d на %d ході, загинули %s" % [r, p["key"], side, odd.size(), has[0], has[1], pow[0], pow[1], c.s.get("need", []).map(func(l): return l.size()), c.s["over"], c.s["turn"], c.s.get("lost", [])])
			heir = Chronicle.dress(Chronicle.sum_up(c, side), p)
	print("разом (сторона 0, сторона 1, нічиї): ", win)


func _pair(kind: String, n: int, from: int) -> void:
	var won := 0.0
	var chance := 0.0
	for i in n:
		var c := Campaign.new()
		c.start("milan", -1, 77)
		var l: Array = [c.at("milan", 0)[0], c.at("bolonia", 1)[0]]
		if i % 2 == 1: l.reverse()
		c.s["turn"] = 8                      # літо: без туману й снігу
		c.s["fight"] = {"att": l[0]["id"], "def": l[1]["id"], "at": "pitstsi", "from": "milan", "sortie": false, "ambush": kind == "ambush", "ford": kind == "ford", "aid": [{}, {}]}
		for k in c.towns:
			c.s["fight"]["at"] = k
			if kind != "plain" and kind != "ambush" and Bridge.spec(c).get("desc", "").contains("броди"): break
			if kind in ["plain", "ambush"] and c.place(k)["map"] == "push": break
		if kind.begins_with("storm"):        # storm1, storm2, storm3 — скільки проломів
			c.s["fight"].merge({"at": "milan", "storm": true, "att": c.at("bolonia", 1)[0]["id"], "def": c.at("milan", 0)[0]["id"]}, true)
			c.s["towns"]["milan"]["siege"] = ceili(c.walls("milan") * [0.34, 0.61, 0.86][int(kind[-1]) - 1])
			for q in c.army(c.s["fight"]["def"])["squads"].slice(4): c.army(c.s["fight"]["def"])["squads"].erase(q)      # гарнізон: більше місто не прогодує
		chance += Bridge.odds(c)
		Battle.BATTLES[Bridge.KEY] = Bridge.spec(c)
		var sim := Battle.new()
		sim.ai_sides = [true, true]
		sim.setup(Bridge.KEY, i + 1 + from)
		while not sim.done:
			sim.tick()
			sim.events.clear()
		won += {1: 1.0, 0: 0.0, -1: 0.5}[sim.winner]
		print("  %d: %s (%s) за %d с, сили %.1f:%.1f, шанс %.2f, людей %s" % [i, {1: "взяв", 0: "відбили", -1: "нічия"}[sim.winner], sim.why_end, sim.t, c.power(c.army(c.s["fight"]["def"])), c.power(c.army(c.s["fight"]["att"])), Bridge.odds(c), [0, 1].map(func(w): return sim.side_forms(w).reduce(func(m, f): return m + (f.men() if f.active() else 0), 0))])
		sim.close()
	print("%s: хто йшов, узяв %.1f із %d, автобій чекав %.1f" % [kind, won, n, chance])
