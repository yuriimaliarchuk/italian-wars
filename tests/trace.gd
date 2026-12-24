extends Node
## Записує рух кожного бійця в типових ситуаціях і рахує «хаос». godot --headless --path . res://tests/trace.tscn -- --out=/tmp/trace
## Міри: зайвий шлях (скільки пройшли понад потрібне, м на бійця), час доки стали, перетини (частка бійців, що помінялись місцями з сусідами),
## смикання (скільки разів загін різко змінив напрям), накази (скільки разів формація сама змінила намір).
const Battle := preload("res://scripts/sim/battle.gd")
var out := ""

func _ready() -> void:
	Battle.load_data()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	for ty in ["tercio", "brigade", "gendarmes"]:
		_run(ty + "_forward", ty, func(s, f): s.order_move(f, f.c + Vector2(0, -60)))
		_run(ty + "_side", ty, func(s, f): s.order_move(f, f.c + Vector2(70, 0)))
		_run(ty + "_back", ty, func(s, f): s.order_move(f, f.c + Vector2(0, 60)))
		_run(ty + "_turn", ty, func(s, f): s.order_move(f, f.c + Vector2(2, 0), Vector2(1, 0)))
		_run(ty + "_wide", ty, func(s, f): s.order_wide(f, 1.6))
		_run(ty + "_losses", ty, func(s, f):
			for b in f.blocks:
				for k in int(b.n * 0.3): b.kill_at(randi() % int(b.n)))
	_run("tercio_front", "tercio", func(s, f): s.order_mode(f, "front"))
	for k in ["cerignola", "breitenfeld", "push"]: _battle(k)
	get_tree().quit()

func _start(ty: String):
	seed(5)
	Battle.BATTLES["_t"] = {"name": "", "sides": ["", ""], "hints": ["", ""], "army0": [{"type": ty, "x": 0, "y": 0}], "army1": [{"type": "gendarmes", "x": 280, "y": 285}]}
	var s = Battle.new()
	s.ai_sides = [false, false]
	s.setup("_t")
	for i in 20: s.tick()
	return s

func _dump(name: String, frames: Array) -> void:
	if out == "": return
	var fa := FileAccess.open(out + "_" + name + ".json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(frames))

func _snap(s) -> Array:
	var r := []
	for f in s.forms:
		if f.gone: continue
		for b in f.blocks:
			var p := []
			for i in b.n: p.append_array([snappedf(b.pos[i].x, 0.1), snappedf(b.pos[i].y, 0.1), b.uid[i]])
			r.append([f.side, b.role, f.id, p])
	return r

func _run(name: String, ty: String, act: Callable) -> void:
	var s = _start(ty)
	var f = s.forms[0]
	act.call(s, f)
	var p0 := {}
	var last := {}
	var walk := {}
	for b in f.blocks:
		for i in b.n:
			p0[b.uid[i]] = b.pos[i]; last[b.uid[i]] = b.pos[i]; walk[b.uid[i]] = 0.0
	var settled := 0.0
	var frames := [_snap(s)]
	for k in 1200:
		s.tick()
		var worst := 0.0
		for b in f.blocks:
			for i in b.n:
				var u: int = b.uid[i]
				walk[u] += last[u].distance_to(b.pos[i]); last[u] = b.pos[i]
				worst = maxf(worst, b.vel[i].length())
		if worst > 0.5: settled = s.t - 1.0
		if k % 20 == 19 and k < 700: frames.append(_snap(s))
	var extra := 0.0
	var top := 0.0
	var n := 0
	for b in f.blocks:
		for i in b.n:
			var u: int = b.uid[i]
			var e: float = walk[u] - p0[u].distance_to(b.pos[i])
			extra += e; top = maxf(top, walk[u]); n += 1
	print("%-18s зайвий шлях %5.1f м, найдовший %5.1f м, стали за %4.1f с" % [name, extra / n, top, settled])
	_dump(name, frames)

func _battle(k: String) -> void:
	seed(3)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup(k)
	var frames := []
	var prev := {}
	var jerk := 0
	var orders := 0
	var modes := 0
	var reacts := 0
	var splits := 0
	var time := 0.0
	var q := 0
	var why := {}
	while not s.done and s.t < 200.0:
		s.tick(); q += 1
		if q % 20 == 0: frames.append(_snap(s))
		if q % 10: continue
		for f in s.forms:
			if not f.active(): continue
			for b in f.blocks:
				if b.role in ["shot", "musket"] and b.n > 5 and b.ammo > 0:
					var w := _why(s, f, b)
					if w != "": why[w] = int(why.get(w, 0)) + 1
			time += 0.5
			var d: Dictionary = prev.get(f.id, {})
			var v: Vector2 = f.c - d.get("c", f.c)
			if d.has("v") and v.length() > 0.5 and d["v"].length() > 0.5 and absf(v.angle_to(d["v"])) > 1.2: jerk += 1
			if d.has("o") and d["o"] != [f.order, f.target]: orders += 1
			if d.has("m") and d["m"] != f.mode: modes += 1
			if d.is_empty() and s.t > 1.0: splits += 1
			var r: Array = f.blocks.map(func(b): return b.react)
			if d.has("r") and d["r"].size() == r.size():
				for i in r.size(): reacts += int(r[i] != d["r"][i])
			prev[f.id] = {"c": f.c, "v": v if v.length() > 0.5 else d.get("v", Vector2.ZERO), "o": [f.order, f.target], "m": f.mode, "r": r}
	var mn := time / 60.0
	print("%-12s на хвилину одного загону: різких поворотів %.1f, змін наміру %.1f, перешикувань %.1f, самовільних рухів частин %.1f; роз'єднань за бій %d" % [k, jerk / mn, orders / mn, modes / mn, reacts / mn, splits])
	var tot := 0
	for w in why.values(): tot += w
	var ks: Array = why.keys()
	ks.sort_custom(func(a, b): return why[a] > why[b])
	print("     стрільці, коли ворог у зоні: ", ", ".join(ks.map(func(w): return "%s %d%%" % [w, roundi(100.0 * why[w] / tot)])))
	_dump(k, frames)

## Чому цей загін зараз не стріляє, хоч ворог у межах дальності. "" — ворога в зоні нема.
func _why(s, f, b) -> String:
	var near := INF
	for o in s.forms:
		if o.side != f.side and o.active():
			for e in o.blocks:
				if e.n > 0: near = minf(near, s.fire._edge(b, e))
	if near > s.fire._range(b): return ""
	if s.t - b.last_fire < 7.0: return "стріляє"
	if b.contact: return "у рукопашній"
	if b.react != "": return "сам пішов: " + b.react
	if f.evading: return "відбігає"
	if f.md()["fire"] == "hold" or not f.fire: return "шикування без вогню"
	if f.moved > 0.8: return "на ходу"
	if b.order < 0.35: return "стрій розладнаний"
	if near < float(s.B["MIN_RANGE"]): return "впритул"
	if s.fire.find_target(b) == null: return "ціль закрита чи збоку"
	return "заряджає чи розвертається"
