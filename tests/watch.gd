extends Node
## Сторож: грає битви цілком, рахує перемоги й записує, що поламалось. Нічого не лагодить.
## godot --headless --path . res://tests/watch.tscn [-- --battles=pavia,rocroi --n=8 --first=1 --hands]
## --hands — перша сторона дістає випадкові накази, ніби за неї хтось безладно клацає; інакше обидві веде комп'ютер.
const Battle := preload("res://scripts/sim/battle.gd")
const STEP := 5                  # раз на стільки тиків дивимось на загони
const MORE := 12                 # скільки прикладів на битву друкувати
const WIN := 10.0                # с: вікно, за яке рахуємо оберти й накази
var found := {}                  # що → {битва: скільки}
var where := {}                  # що → перші випадки
var worst := {}
var tape := false                # --tape: для кожної дзиґи друкує її останні десять секунд
var by := {}                     # що → {рід: скільки}


func _ready() -> void:
	var a := {"n": "4", "first": "1", "battles": ""}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tape = a.has("tape")
	Battle.load_data()
	for k: String in Battle.BATTLES:
		if k.begins_with("_") or not Battle.BATTLES[k].has("spirit") or a["battles"] != "" and not k in a["battles"].split(","):
			continue
		var w := [0, 0, 0]
		var tm := 0.0
		var ends := {}
		for i in int(a["n"]):
			var s = play(k, int(a["first"]) + i, a.has("hands"))
			w[s.winner if s.winner >= 0 else 2] += 1
			tm += s.t / int(a["n"])
			ends[s.why_end] = int(ends.get(s.why_end, 0)) + 1
			s.close()
		print("РАХУНОК %s %d:%d нічиїх %d · у середньому %d с · %s" % [k, w[0], w[1], w[2], tm, ends])
	for m in found:
		print("ХИБА %s · %s · %s" % [m, found[m], by.get(m, {})])
		for l in where[m]: print("      ", l)
	print("СТОРОЖ СКІНЧИВ")
	get_tree().quit()


func note(m: String, k: String, line: String) -> void:
	var r: Dictionary = found.get_or_add(m, {})
	r[k] = int(r.get(k, 0)) + 1
	var l: Array = where.get_or_add(m, [])
	if r[k] <= MORE:
		l.append(line)


func play(k: String, sd: int, hands: bool):
	seed(sd)
	var s = Battle.new()
	s.ai_sides = [not hands, true]
	s.setup(k)
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 7919 + 13
	var mem := {}
	var next := 1.0
	while not s.done:
		s.tick()
		s.events.clear()
		if hands and s.t > next:
			next = s.t + rng.randf_range(0.5, 6.0)
			click(s, rng)
		if s.ticks % STEP == 0:
			for f in s.forms:
				look(s, f, k, sd, mem)
	return s


## Одне безладне клацання.
func click(s, r: RandomNumberGenerator) -> void:
	var mine: Array = s.forms.filter(func(f): return f.side == 0 and f.active())
	var foes: Array = s.forms.filter(func(f): return f.side == 1 and f.active())
	if mine.is_empty() or foes.is_empty():
		return
	var f = mine[r.randi() % mine.size()]
	var foe = foes[r.randi() % foes.size()]
	match r.randi() % 14:
		0, 1, 2: s.cmd("order_attack", [f, foe, r.randf() < 0.5])
		3, 4: s.cmd("order_move", [f, f.c + Vector2(r.randf_range(-90, 90), r.randf_range(-90, 90)), Vector2.ZERO if r.randf() < 0.5 else Vector2.from_angle(r.randf() * TAU), r.randf() < 0.4])
		5: s.cmd("order_halt", [f])
		6: s.cmd("order_hold", [f])
		7: s.cmd("order_wide", [f, f.wide * (1.25 if r.randf() < 0.5 else 0.8)])
		8:
			var ms: Array = f.menu_modes()
			s.cmd("order_mode", [f, ms[r.randi() % ms.size()]])
		9: s.cmd("put", [f, ["free", "skirmish", "fire", "auto", "run"][r.randi() % 5], r.randf() < 0.5])
		10: s.cmd("order_give", [f])
		11: s.cmd("order_hold", [f])
		12:
			if f.blocks.size() > 1:
				s.cmd("split_part", [f.blocks[r.randi() % f.blocks.size()]])
			elif f.parent != null:
				s.cmd("rejoin", [f])
		13: s.cmd("order_attack", [f, foe, true, foe.blocks[r.randi() % foe.blocks.size()] if not foe.blocks.is_empty() else null])


func look(s, f, k: String, sd: int, mem: Dictionary) -> void:
	if f.gone or f.routed or not f.active() or f.men() == 0:
		mem.erase(f.id)
		return
	var tag := "%s зерно %d, %.0f с: %s (%s, сторона %d) наказ %s, місце %s" % [k, sd, s.t, f.name, f.unit, f.side, f.order, Vector2i(f.c)]
	if not f.c.is_finite() or not f.face.is_finite() or not is_finite(f.morale):
		note("нечисло", k, tag)
		return
	if absf(f.c.x) > 330.0 or absf(f.c.y) > 330.0:
		once(mem, f, "за краєм поля", 30.0, s.t, k, tag)
	var o: Dictionary = mem.get_or_add(f.id, {"tr": [], "o": "", "hurt": s.t, "n": f.men(), "still": s.t, "at": f.c, "said": {}})
	var ord := "%s/%s" % [f.order, f.target.id if f.target != null else -1]
	o["tr"].append([s.t, f.face.angle(), f.c, ord])
	if tape:
		var log: Array = o.get_or_add("log", [])
		log.append("%.1f %s місце %s лице %d° %s%s%s%s наказ %s→%s дух %d людей %d зустріч %s" % [s.t, f.mode, Vector2i(f.c), rad_to_deg(f.face.angle()), "зчеп " if f.engaged else "", "відбігає " if f.evading else "", "рейд:" + f.rd + " " if f.rd != "" else "", "галоп " if f.gallop else "", f.order, f.target.name if f.target != null else str(Vector2i(f.dest)), f.morale, f.men(), Vector2i(f.dest_face * 10.0)])
		if log.size() > 42: log.pop_front()
	while o["tr"][0][0] < s.t - WIN:
		o["tr"].pop_front()
	var tr: Array = o["tr"]
	var sum := 0.0
	var flips := 0
	for i in range(1, tr.size()):
		sum += absf(wrapf(tr[i][1] - tr[i - 1][1], -PI, PI))
		if tr[i][3] != tr[i - 1][3]: flips += 1
	var net := absf(wrapf(tr[-1][1] - tr[0][1], -PI, PI))
	# саме на місці: хто виїхав на сорок метрів, ударив і вернувся, той не крутиться
	if sum - net > PI * 1.5 and tr.all(func(q): return q[2].distance_to(f.c) < 15.0):
		once(mem, f, "крутиться на місці" + (" (полководець)" if f.is_gen else ""), WIN, s.t, k, tag + ", накрутив %d°" % rad_to_deg(sum))
	if flips >= 6:
		once(mem, f, "метається між наказами", WIN, s.t, k, tag + ", змін %d за %d с" % [flips, WIN])
	# стоїть, хоч наказано йти
	if ord != o["o"] or f.is_guns() and f.order == "attack" or f.c.distance_to(o["at"]) > 1.5 or f.engaged or not f.order in ["move", "attack"] or f.in_place or f.balk or f.evading or f.rd == "load" or f.order == "move" and f.c.distance_to(f.dest) < 4.0:
		o["at"] = f.c
		o["o"] = ord
		o["still"] = s.t
	elif s.t - o["still"] > 25.0:
		var shot: bool = f.blocks.any(func(b): return b.is_shooter() and b.fire_t > 0.0 or b.pistol and f.mode == "caracole")
		once(mem, f, "застряг: наказано %s, а стоїть" % ("йти" if f.order == "move" else "бити") + (", стріляє" if shot and f.order == "attack" else ""), 60.0, s.t, k, tag + ", до мети %d м" % f.c.distance_to(f.dest if f.order == "move" else (f.target.c if f.target != null else f.c)))
	# стоїть без діла, коли бій у розпалі: не стріляє, не б'ється, нікуди не йде, і нема причини (не тримає місця, не тікав щойно)
	var busy: bool = f.engaged or f.evading or f.order in ["move", "attack", "give"] or f.blocks.any(func(b): return s.t - b.last_fire < 15.0) or s.t < 40.0
	if busy or f.stance == "hold" or f.is_gen or f.is_guns():
		o["lazy"] = s.t
	elif s.t - o.get("lazy", s.t) > 45.0:
		once(mem, f, "байдикує", 60.0, s.t, k, tag + ", завдання «%s», дух %d" % [f.duty, f.morale])
	# зчепились, а ніхто не гине
	var foe = null
	var near := 1e9
	for e in s.forms:
		if e.side != f.side and e.active():
			var d: float = e.c.distance_to(f.c)
			if d < near:
				near = d
				foe = e
	var n: int = f.men() + (foe.men() if foe != null else 0)
	if not f.engaged or n != o["n"]:
		o["hurt"] = s.t
	o["n"] = n
	if s.t - o["hurt"] > 30.0:
		once(mem, f, "зчепились і мовчать", 60.0, s.t, k, tag + ", ворог за %d м" % near)
	# ворог упритул, а загін і не б'ється, і не тікає
	if foe != null and near < 14.0 and not f.engaged and not f.evading and not f.is_gen and not foe.is_gen:
		o["idle"] = o.get("idle", s.t)
		if s.t - o["idle"] > 12.0:
			once(mem, f, "ворог упритул, а бою нема", 60.0, s.t, k, tag + ", %s за %d м" % [foe.name, near])
	else:
		o.erase("idle")
	# сам загін в одному місці, а його люди в іншому
	for b in f.blocks:
		if b.n > 0 and b.scat <= 0.0 and (b.react != "post" or f.blocks.size() < 2) and b.c.distance_to(f.c) > f.half + f.body + 40.0:
			once(mem, f, "частина відстала від загону", 60.0, s.t, k, tag + ", %s за %d м (%s)" % [b.role, b.c.distance_to(f.c), b.react])
	# бійці, що відбились далеко
	if f.rallies > o.get("rallies", 0) or f.blocks.any(func(b): return b.scat > 0.0):
		o["rallies"] = f.rallies
		o["calm"] = s.t + 45.0
	if s.ticks % 100 == 0:
		var lost := 0
		for b in f.blocks:
			for i in b.n:
				# утікачі (10), розсипані кіннотою і ті, що збираються до прапора після втечі, — не загублені
				if b.pos[i].distance_to(b.c) > 45.0 + b.hw + b.hd and b.pk[i] != 10 and b.scat <= 0.0 and s.t > o.get("calm", -99.0): lost += 1
		if lost > 2:
			once(mem, f, "люди далеко від загону", 60.0, s.t, k, tag + ", %d людей" % lost)


func once(mem: Dictionary, f, m: String, pause: float, t: float, k: String, line: String) -> void:
	var said: Dictionary = mem.get_or_add(f.id, {"said": {}}).get_or_add("said", {})
	if t - said.get(m, -999.0) > pause:
		if tape and (m.begins_with("крутиться") or m.begins_with("байдикує")):
			print("СКРИНЬКА ", m, " · ", line)
			for l in range(0, mem[f.id]["log"].size(), 2): print("    ", mem[f.id]["log"][l])
		said[m] = t
		note(m, k, line)
		var who: Dictionary = by.get_or_add(m, {})
		who[f.unit] = int(who.get(f.unit, 0)) + 1
