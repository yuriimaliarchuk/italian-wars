extends Node
## Полігон: чотири сцени по два загони. Міряє рух (марш, убік, поворот, кругом, ширше) і рукопашну, нічого не лагодить.
## godot --headless --path . res://tests/polygon.tscn [-- --seeds=5 --out=/tmp/polygon.json]
## Час у звіті — екранний: бій іде вдвічі повільніше за розрахунок (PACE).
const Battle := preload("res://scripts/sim/battle.gd")
const SCENES := ["poligon_piky", "poligon_mechi", "poligon_kin_piky", "poligon_kin_kin"]
const MOVES := ["уперед 40", "убік 50, фронт той самий", "поворот 90°", "кругом", "ширше"]
const FIGHT := 30.0             # скільки секунд розрахунку міряємо після зіткнення
# міра → з якого значення це вже видно оком (моя оцінка). Частки — у відсотках, події — на бійця за екранну хвилину
const BAD := {"стрибок": 0.1, "ривок": 6.0, "тремтить": 0.5, "дзиґа": 3.0, "метушня": 6.0, "боком": 4.0, "задом": 3.0, "злиплі зі своїми": 3.0, "крізь ворога": 2.0,
	"без діла біля ворога": 35.0, "спиною до ворога": 5.0, "пара мовчить": 15.0, "пара задалеко": 10.0}
const SHARE := ["боком", "задом", "злиплі зі своїми", "крізь ворога", "без діла біля ворога", "спиною до ворога", "пара мовчить", "пара задалеко"]
var res := {}                   # "сцена|дія|загін" → {міра: [подій, з чого]}
var spots := {}                 # те саме + міра → {вікно: [подій, сума місць, зерно]}
var extra: Array = []


func _ready() -> void:
	Battle.load_data()
	var seeds := 5
	var out := ""
	for q in OS.get_cmdline_user_args():
		if q.begins_with("--seeds="): seeds = int(q.trim_prefix("--seeds="))
		if q.begins_with("--out="): out = q.trim_prefix("--out=")
	for k in SCENES:
		for sd in seeds:
			for m in MOVES:
				move(k, m, sd + 1)
			fight(k, sd + 1)
	var rows: Array = []
	for key in res:
		for m in res[key]:
			var r: Array = res[key][m]
			if r[1] < 200.0:           # замало, щоб судити
				continue
			var v: float = 100.0 * r[0] / r[1] if m in SHARE else r[0] / r[1]
			var top := [0.0, Vector2.ZERO, 0, ""]
			for w in spots.get(key + "|" + m, {}):
				var s: Array = spots[key + "|" + m][w]
				if s[0] > top[0]: top = [s[0], s[1] / s[0], s[2], w]
			rows.append({"key": key, "m": m, "v": v, "k": v / BAD[m], "n": r[1], "at": str(top[3]), "x": top[1].x, "y": top[1].y})
	rows.sort_custom(func(a, b): return a["k"] > b["k"])
	for r in rows:
		if r["k"] > 0.5:
			print("%5.1f×  %-62s %-22s %6.2f   найгірше (зерно:секунда) %s біля (%.0f, %.0f)" % [r["k"], r["key"], r["m"], r["v"], r["at"], r["x"], r["y"]])
	print("--- вправи: зайвий шлях і час, доки став рівно")
	for e in extra: print(e)
	if out != "":
		FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify({"rows": rows, "extra": extra}))
	get_tree().quit()


func start(k: String, sd: int):
	seed(sd)
	var s = Battle.new()
	s.launch(k, 0, sd)
	s.ai_sides = [false, false]
	for f in s.forms:
		f.auto = false
		f.alert = false
		f.skirmish = false
	s.cmd("begin")
	for i in 10: s.tick()
	return s


## Обидва загони роблять ту саму вправу, далеко один від одного.
func move(k: String, m: String, sd: int) -> void:
	var s = start(k, sd)
	for f in s.forms: f.fire = false
	var goal := {}
	for f in s.forms:
		var fw: Vector2 = f.face
		match m:
			"уперед 40": s.order_move(f, f.c + fw * 40.0)
			"убік 50, фронт той самий": s.order_move(f, f.c + Vector2(50, 0), fw)
			"поворот 90°": s.order_move(f, f.c, f.right())
			"кругом": s.order_move(f, f.c, -fw)
			"ширше": s.order_wide(f, f.wide * 1.5)
		goal[f] = {"walk": {}, "p0": {}, "t": 0.0}
		for b in f.blocks:
			for i in b.n:
				goal[f]["p0"][b.uid[i]] = b.pos[i]
	var t0: float = s.t
	var mem := {}
	while s.t < t0 + 45.0:
		s.tick()
		s.events.clear()
		watch(s, k, m, sd, mem, false, t0)
		var stir := false
		for f in s.forms:
			var mv := 0
			for b in f.blocks:
				for i in b.n:
					var d: float = b.pos[i].distance_to(b.prev[i])
					goal[f]["walk"][b.uid[i]] = float(goal[f]["walk"].get(b.uid[i], 0.0)) + d
					if d > 0.04: mv += 1
			if mv > f.men() * 0.03 or f.order == "move":
				goal[f]["t"] = s.t - t0
				stir = true
		if not stir and s.t > t0 + 3.0: break
	for f in s.forms:
		var over := 0.0
		for b in f.blocks:
			for i in b.n:
				over += float(goal[f]["walk"].get(b.uid[i], 0.0)) - b.pos[i].distance_to(goal[f]["p0"].get(b.uid[i], b.pos[i]))
		if sd == 1:
			extra.append("%-18s %-26s %-14s зайвий шлях %5.1f м · рівно за %5.1f с" % [k, m, f.unit, over / maxf(1, f.men()), float(goal[f]["t"]) / float(s.B["PACE"])])
	s.close()


func fight(k: String, sd: int) -> void:
	var s = start(k, sd)
	var a = s.forms[0]
	var b = s.forms[1]
	# рукави при піках ховаються за них, як у грі; окремі стрільці стоять, інакше сутички не буде
	for f in s.forms: f.skirmish = f.blocks.size() > 1
	s.order_attack(a, b, true)
	if k == "poligon_piky" or k == "poligon_kin_kin": s.order_attack(b, a, true)
	else: s.order_hold(b)
	var mem := {}
	var t0: float = s.t
	while not (a.engaged and b.engaged) and s.t < 90.0 and not s.done:
		s.tick()
		s.events.clear()
		watch(s, k, "зближення", sd, mem, false, t0)
	var t1: float = s.t
	mem = {}
	while s.t < t1 + FIGHT and not s.done and a.active() and b.active():
		s.tick()
		s.events.clear()
		watch(s, k, "рукопашна", sd, mem, true, t1)
	extra.append("%-18s зерно %d: зійшлись за %3.0f с, бились %2.0f с, втрати %d із %d проти %d із %d%s" % [k, sd, (t1 - t0) / float(s.B["PACE"]), (s.t - t1) / float(s.B["PACE"]), a.n0 - a.men(), a.n0, b.n0 - b.men(), b.n0,
		"" if a.active() and b.active() else ", побігли: " + (b if a.active() else a).unit])
	s.close()


func add(key: String, m: String, hit: bool, out_of: float, p: Vector2, sec: String) -> void:
	var r: Dictionary = res.get_or_add(key, {})
	var q: Array = r.get_or_add(m, [0.0, 0.0])
	q[1] += out_of
	if hit:
		q[0] += 1.0
		var w: Array = spots.get_or_add(key + "|" + m, {}).get_or_add(sec, [0.0, Vector2.ZERO, 0])
		w[0] += 1.0
		w[1] += p


## Розмах: крутнувся на 17° в один бік і назад. Правда — коли попередній розмах був щойно, менш як секунду тому.
## У o["sg"] лишається, скільки розмахів зробив узагалі.
static func swing(o: Dictionary, da: float, t: float) -> bool:
	var a: float = o.get("acc", 0.0) + da
	var ext: float = o.get("ext", 0.0)
	var dir: int = o.get("dir", 0)
	o["acc"] = a
	if dir >= 0 and a < ext - 0.3 or dir <= 0 and a > ext + 0.3:
		var quick: bool = dir != 0 and o.get("et", t) - o.get("pt", -9.0) < 1.0
		if dir != 0: o["sg"] = o.get("sg", 0) + 1
		o["pt"] = o.get("et", t)
		o["dir"] = -1 if a < ext else 1
		o["ext"] = a
		o["et"] = t
		return quick
	if dir > 0 and a > ext or dir < 0 and a < ext:
		o["ext"] = a
		o["et"] = t
	return false


## Один тик усіх бійців. mem — що було з кожним досі.
func watch(s, k: String, act: String, sd: int, mem: Dictionary, melee: bool, t0: float) -> void:
	var minute: float = s.TICK / float(s.B["PACE"]) / 60.0      # екранних хвилин за тик
	var sec := "%d:%d" % [sd, int((s.t - t0) / float(s.B["PACE"]))]
	var all: Array = []            # [місце, сторона, частина, i]
	var grid := {}
	var where := {}
	for f in s.forms:
		if f.gone or not f.active(): continue
		for b in f.blocks:
			for i in b.n:
				where[b.uid[i]] = b.pos[i]
				var g := Vector2i((b.pos[i] / 3.0).floor())
				grid.get_or_add(g, []).append(all.size())
				all.append([b.pos[i], f.side, b, i])
	for me in all.size():
		var p: Vector2 = all[me][0]
		var b = all[me][2]
		var i: int = all[me][3]
		var f = b.f
		var cav: bool = b.role == "cav"
		var key := "%s | %s | %s%s" % [k.trim_prefix("poligon_"), act, f.unit, "" if f.blocks.size() == 1 else "/" + b.role]
		var u: int = b.uid[i]
		var v: Vector2 = (p - b.prev[i]) * 20.0
		var ang: float = b.st[i].x
		var pk: int = b.pk[i]
		var down: bool = pk in [7, 8, 11]
		var o = mem.get(u)
		if o == null:
			mem[u] = {"v": v, "a": ang, "jit": 0, "go": v.length() > 0.6, "sw": -99.0, "swn": 0, "hit": s.t, "pair": s.t}
			o = mem[u]
			continue
		var mark := func(m: String, hit: bool, of := minute) -> void: add(key, m, hit, of, p, sec)
		mark.call("стрибок", v.length() > (40.0 if cav else 22.0))
		if not down: mark.call("ривок", (v - o["v"]).length() > (4.0 if cav else 2.5))
		# тремтить: туди-сюди на місці
		if v.length() > 0.24 and o["v"].length() > 0.24 and v.dot(o["v"]) < -0.3 * v.length() * o["v"].length(): o["jit"] += 4
		else: o["jit"] = maxi(0, o["jit"] - 1)
		mark.call("тремтить", o["jit"] > 14)
		if o["jit"] > 14: o["jit"] = 0
		var da := wrapf(ang - o["a"], -PI, PI)
		mark.call("дзиґа", swing(o, da, s.t))
		var go: bool = v.length() > (0.2 if o["go"] else 0.6)
		var fuss := false
		if go != o["go"]:
			o["swn"] = o["swn"] + 1 if s.t - o["sw"] < 0.7 else 0
			fuss = o["swn"] >= 2
			o["sw"] = s.t
		mark.call("метушня", fuss)
		# частка від усіх людей, а не лише від тих, хто йде; навмисне задкування з піками (j_back) — не хиба
		if not down:
			var off := absf(wrapf(v.angle() - ang, -PI, PI)) if v.length() > 1.0 else 0.0
			mark.call("боком", off > 0.9 and off < 2.2, 1.0)
			mark.call("задом", off >= 2.2 and not b.j_back, 1.0)
		o["v"] = v
		o["a"] = ang
		o["go"] = go
		if pk in [3, 4] and b.pt[i] > b.DUR[3] - 0.051: o["hit"] = s.t
		# сусіди: раз на п'ять тиків
		if (s.ticks + u) % 5: continue
		var tight := false
		var through := false
		var foe := 99.0
		var fp := Vector2.ZERO
		var ahead := false          # є ворог перед очима
		var g := Vector2i((p / 3.0).floor())
		for x in 3:
			for y in 3:
				for q: int in grid.get(g + Vector2i(x - 1, y - 1), []):
					if q == me: continue
					var d: float = p.distance_to(all[q][0])
					var both: bool = cav and all[q][2].role == "cav"
					if all[q][1] == f.side:
						tight = tight or d < (0.85 if both else 0.38)
					else:
						through = through or d < (0.85 if both else 0.38)
						ahead = ahead or absf(wrapf((all[q][0] - p).angle() - ang, -PI, PI)) < 1.2
						if d < foe:
							foe = d
							fp = all[q][0]
		if not down:
			mark.call("злиплі зі своїми", tight, 1.0)
			if melee: mark.call("крізь ворога", through, 1.0)
		if not melee or down or pk in [9, 10]: continue
		var reach := 4.5 if b.role == "pike" else (3.0 if cav else 2.2)
		if foe < reach and s.t - t0 > 3.0:
			mark.call("без діла біля ворога", s.t - o["hit"] > 3.0, 1.0)
			# б'ється з тим, хто спереду, — не хиба, хоч би хто стояв ззаду
			var facing: bool = ahead or where.has(b.duel[i]) and absf(wrapf((where[b.duel[i]] - p).angle() - ang, -PI, PI)) < 1.2
			mark.call("спиною до ворога", not facing and absf(wrapf((fp - p).angle() - ang, -PI, PI)) > 2.2, 1.0)
		var he: int = b.duel[i]
		if he >= 0 and where.has(he):
			if o.get("he", -1) != he: o["pair"] = s.t
			mark.call("пара мовчить", s.t - o["pair"] > 3.0 and s.t - o["hit"] > 3.0 and s.t - float(mem.get(he, {"hit": 0.0})["hit"]) > 3.0, 1.0)
			mark.call("пара задалеко", s.t - o["pair"] > 1.5 and p.distance_to(where[he]) > (3.6 if cav else 2.3), 1.0)
		o["he"] = he
