extends Node
## Баланс: бої комп'ютера проти комп'ютера. Запуск: godot --headless --path . res://tests/balance.tscn -- --n=16
const Battle := preload("res://scripts/sim/battle.gd")


func _ready() -> void:
	var n := 10
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.trim_prefix("--n="))
	Battle.load_data()
	var only := ""
	var from := 1                 # --s0=41: інші кубики, щоб звірити рахунок
	var spirit: Array = []        # --spirit=8,-4: приміряти дух, не чіпаючи файлу битви
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--battle="):
			only = a.trim_prefix("--battle=")
		if a.begins_with("--s0="): from = int(a.trim_prefix("--s0="))
		if a.begins_with("--spirit="): spirit = Array(a.trim_prefix("--spirit=").split(",")).map(func(x): return float(x))
	var xp := 0                   # --xp1=2: досвід піхоти й кінноти другої сторони
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--xp1="): xp = int(a.trim_prefix("--xp1="))
	var duel = null               # --duel=aim,plug: задум із цими вміннями (battle_grand.gd) проти гри без задуму; кожні кубики — по разу за кожну сторону
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--duel="): duel = a.trim_prefix("--duel=").split(",")
	var wise := [0, 0]
	var both = null               # --wits=aim,plug: лише ці вміння, обом сторонам (--wits=x — нікому нічого)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wits="): both = Array(a.trim_prefix("--wits=").split(","))
	for k in Battle.BATTLES:
		if only != "" and k != only:
			continue
		if k.begins_with("_") or k in ["stress", "grand"]:
			continue
		var w := {0: 0, 1: 0, -1: 0}
		var tm := 0.0
		var cost := 0.0
		var used: Array = []
		var why := {}
		for r in n:
			seed((r if duel == null else r / 2) + from)
			if not spirit.is_empty(): Battle.BATTLES[k]["spirit"] = spirit
			if xp > 0:
				for f in Battle.BATTLES[k]["army1"]: if not f["type"] in ["general", "battery"]: f["xp"] = mini(xp, int(f["xp"]))
			var b := Battle.new()
			b.ai_sides = [true, true]
			Battle.BATTLES[k]["bad_war"] = OS.get_cmdline_user_args().has("--bad") or Battle.BATTLES[k].get("bad_war", false)      # чи міняє рахунок «погана війна»
			if both != null:
				b.grand.wits = [both, both]
			if duel != null:
				b.grand.wits = [Array(duel), []] if r % 2 == 0 else [[], Array(duel)]
			b.setup(k)
			var down := 0
			while not b.done:
				b.tick()
				if k == "push" and not b.forms[1].engaged and b.forms[1].engage_t == 0.0 and b.t < 40.0:
					down = b.forms[1].n0 - b.forms[1].men()
				b.events.clear()
			var gl := [false, false]
			for f in b.forms:
				if f.is_gen and f.gen_lost: gl[f.side] = true
			var wk := "%s%s%s" % [b.why_end, " без полк.0" if gl[0] else "", " без полк.1" if gl[1] else ""]
			why[wk] = int(why.get(wk, 0)) + 1
			for f in b.forms:
				for x in f.blocks:
					if x.role in ["shot", "musket"]:
						used.append(x.ammo0 - x.ammo)
			w[b.winner] += 1
			if duel != null and b.winner >= 0:
				wise[0 if b.winner == r % 2 else 1] += 1
			tm += b.t / n
			if k == "push":
				cost += down / float(n)
		var sd: Array = Battle.BATTLES[k]["sides"]
		print("%-24s %s %d : %d %s, нічиїх %d, у середньому %d с" % [Battle.BATTLES[k]["name"], sd[0], w[0], w[1], sd[1], w[-1], tm])
		if duel != null:
			print("   : нічиїх не лічимо: із задумом %d : %d без нього" % wise)
			wise = [0, 0]
		used.sort()
		print("   : набоїв вистріляно: половина стрільців до %d, десята частина понад %d" % [used[used.size() / 2], used[used.size() * 9 / 10]])
		print("   : кінець ", why)
		if k == "push":
			print("   : баталія втрачає на підході %d" % cost)
	get_tree().quit()
