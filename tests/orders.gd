extends Node
## Чи слухаються накази: кожен наказ гравця для кожного роду військ, на рівному полі, один загін проти одного.
## godot --headless --path . res://tests/orders.tscn [-- --units=tercio,reiters --only=іти,рукав --n=3]
## Рядок таблиці — наказ, стовпець — рід. «+4» — виконав, почав за 4 с; «!» — почав пізно; «НІ» — не виконав; «·» — не для нього.

const Battle = preload("res://scripts/sim/battle.gd")
const UNITS := ["tercio", "colunela", "dutch", "brigade", "battaglia", "landsknecht", "arquebus", "gendarmes", "reiters", "general", "battery"]
const LATE := 6.0            # с: довше за це гравець уже натискає вдруге

var units: Array = UNITS
var only: Array = []
var tries := 2
var dice := 1
var rows := {}               # наказ → рід → [слова]
var told: Array = []


func _ready() -> void:
	for q in OS.get_cmdline_user_args():
		if q.begins_with("--units="): units = Array(q.trim_prefix("--units=").split(","))
		if q.begins_with("--only="): only = Array(q.trim_prefix("--only=").split(","))
		if q.begins_with("--n="): tries = int(q.trim_prefix("--n="))
	Battle.load_data()
	var list := {
		"іти вперед": _go.bind(Vector2(0, -80), Vector2.ZERO, false),
		"іти бігом": _go.bind(Vector2(0, -80), Vector2.ZERO, true),
		"іти вбік": _go.bind(Vector2(70, 0), Vector2(0, -1), false),
		"іти назад": _go.bind(Vector2(0, 70), Vector2(0, 1), false),
		"повернутись на місці": _turn,
		"крок назад": _go.bind(Vector2(0, 12), Vector2(0, -1), false),
		"шлях із двох точок": _path,
		"передумати на ходу": _change,
		"стій на ходу": _halt,
		"іти крізь своїх": _through,
		"бити": _hit.bind(false),
		"бити бігом": _hit.bind(true),
		"бити гармати": _guns,
		"бити саме рукав": _sleeve,
		"наздогнати": _chase,
		"вийти з бою": _leave,
		"відступати з боєм": _give,
		"тримати місце": _hold,
		"іти повз ворога": _past,
		"не стріляти": _quiet,
		"стріляти в указаного": _mark,
		"ширше": _wide.bind(1.5),
		"глибше": _wide.bind(0.66),
		"стрій": _modes,
		"щільніше": _serry.bind(1),
		"вільніше": _serry.bind(-1),
		"відокремити й повести": _split,
		"вернути в стрій": _rejoin,
		"злити два загони": _merge,
		"клацати часто: іти": _spam,
		"клацати часто: бити": _spam_hit,
		"іти, щойно перешиковуючись": _mode_go,
		"перешикуватись на ходу": _go_mode,
		"самостійність: іти": _auto_go,
		"самостійність: тримати": _auto_hold,
		"змінити ціль у бою": _retarget,
		"стій у бою": _halt_in,
		"бити через своїх": _hit_through,
		"наказ після розсипання": _after_scatter,
		"помінятись місцями": _swap,
	}
	if "--maps" in OS.get_cmdline_user_args():
		_maps()
		get_tree().quit()
		return
	for k in list:
		if not only.is_empty() and not only.any(func(x): return k.contains(x)):
			continue
		rows[k] = {}
		var line := "%-24s" % k
		for u in units:
			var l: Array = []
			for i in tries:
				dice = i + 1
				var w: String = list[k].call(u)
				l.append(w)
			rows[k][u] = l
			line += "| %-9s" % _word(l)
			l.sort_custom(func(x, y): return x.begins_with("НІ") and not y.begins_with("НІ"))
			for w in l:
				if w.begins_with("НІ") or w.begins_with("!"):
					told.append("%s · %s: %s" % [k, u, w])
					break
		print("РЯД ", line)
	print("      %-20s" % "", "".join(units.map(func(u): return "| %-9s" % u.left(9))))
	for x in told: print("УВАГА ", x)
	print("НАКАЗИ СКІНЧИЛИСЬ")
	get_tree().quit()


## Найгірше з кількох спроб: «НІ», тоді «!», тоді час.
func _word(l: Array) -> String:
	for p in ["НІ", "!"]:
		var bad: Array = l.filter(func(w): return w.begins_with(p))
		if not bad.is_empty():
			return bad[0].get_slice(" ", 0) + ("" if bad.size() == l.size() else "~")
	return l[0].get_slice(" ", 0)


func field(u: String, foe := "battaglia", fx := 0.0, fy := -250.0, extra: Array = []) -> Object:
	seed(dice)
	var s = Battle.new()
	s.ai_sides = [false, false]
	Battle.BATTLES["_o"] = {"name": "", "sides": ["", ""], "hints": ["", ""],
		"army0": [{"type": u, "name": "Я", "x": 0, "y": 60}] + extra + [{"type": "gendarmes", "x": -285, "y": 285}],
		"army1": [{"type": foe, "name": "Він", "x": 0, "y": 200}, {"type": "gendarmes", "x": 285, "y": 285}]}
	s.setup("_o")
	var me = s.forms[0]
	put(me, Vector2(0, 60), Vector2(0, -1))
	var he = foe_of(s)
	put(he, Vector2(fx, fy), Vector2(0, 1))
	still(he)
	for i in 10: s.tick()
	return s


func put(f, at: Vector2, look: Vector2) -> void:
	f.c = at
	f.face = look
	f.dest = at
	for b in f.blocks:
		b.snap()


func still(f) -> void:
	f.stance = "hold"; f.order = "hold"; f.alert = false; f.auto = false; f.fire = false; f.skirmish = false; f.free = false


func foe_of(s):
	return s.forms.filter(func(f): return f.side == 1)[0]


## Крутити час, доки не справдиться: повертає секунди або -1.
func wait(s, sec: float, test: Callable) -> float:
	var t0: float = s.t
	while s.t - t0 < sec:
		s.tick()
		s.events.clear()
		if test.call():
			return s.t - t0
	return -1.0


## Де насправді люди, а не центр загону.
func men(f) -> Vector2:
	var m := Vector2.ZERO
	var n := 0
	for b in f.blocks:
		for i in b.n:
			m += b.pos[i]
			n += 1
	return m / maxi(1, n)


## Який гурт розсипаний: середня відстань бійця від свого місця.
func loose(f) -> float:
	var s := 0.0
	var n := 0
	for b in f.blocks:
		var rt := Vector2(-b.face.y, b.face.x)
		for i in b.n:
			s += b.pos[i].distance_to(b.c + rt * b.slots[i].x + b.face * b.slots[i].y)
			n += 1
	return s / maxi(1, n)


func say(t0: float, extra := "") -> String:
	return ("+%d" % roundi(t0) if t0 <= LATE else "!%d" % roundi(t0)) + (" " + extra if extra != "" else "")


func _go(u: String, by: Vector2, look: Vector2, run: bool) -> String:
	var s = field(u)
	var f = s.forms[0]
	var from := men(f)
	var to: Vector2 = f.c + by
	s.cmd("order_move", [f, to, look, run])
	var way := by.normalized()
	var t0 := wait(s, 40.0, func(): return (men(f) - from).dot(way) > 1.5)
	if t0 < 0.0:
		return "НІ не рушив за 40 с"
	var t1 := wait(s, 150.0, func(): return f.order != "move" and men(f).distance_to(to) < 6.0 and loose(f) < 2.5)
	if t1 < 0.0:
		return "НІ не став: наказ %s, люди за %.0f м від місця, розсипані на %.1f м" % [f.order, men(f).distance_to(to), loose(f)]
	var want := look if look != Vector2.ZERO else Vector2(0, -1)
	if f.face.dot(want) < 0.9:
		return "НІ лице не туди (%d° убік)" % rad_to_deg(absf(f.face.angle_to(want)))
	return say(t0, "дійшов за %.0f с" % (t0 + t1))


func _turn(u: String) -> String:
	var s = field(u)
	var f = s.forms[0]
	s.cmd("order_move", [f, f.c, Vector2(1, 0), false])
	var t0 := wait(s, 60.0, func(): return f.face.dot(Vector2(0, -1)) < 0.97)
	var t1 := wait(s, 90.0, func(): return f.face.dot(Vector2(1, 0)) > 0.98 and loose(f) < 2.0)
	if t0 < 0.0 or t1 < 0.0:
		return "НІ повернувся на %d° з 90, розсипані на %.1f м" % [rad_to_deg(absf(f.face.angle_to(Vector2(0, -1)))), loose(f)]
	return say(t0, "готово за %.0f с" % (t0 + t1))


func _path(u: String) -> String:
	var s = field(u)
	var f = s.forms[0]
	var a: Vector2 = f.c + Vector2(50, -30)
	var b: Vector2 = f.c + Vector2(0, -90)
	s.cmd("order_move", [f, a, Vector2.ZERO, false])
	s.cmd("queue_to", [f, b, Vector2.ZERO, false])
	var t0 := wait(s, 150.0, func(): return f.c.distance_to(a) < 10.0)
	if t0 < 0.0:
		return "НІ першої точки не дійшов"
	var t1 := wait(s, 150.0, func(): return f.order != "move" and men(f).distance_to(b) < 6.0)
	return "НІ другої точки не дійшов (%.0f м, наказ %s)" % [men(f).distance_to(b), f.order] if t1 < 0.0 else "+ за %.0f с" % (t0 + t1)


func _change(u: String) -> String:
	var s = field(u)
	var f = s.forms[0]
	s.cmd("order_move", [f, f.c + Vector2(0, -120), Vector2.ZERO, false])
	wait(s, 60.0, func(): return men(f).y < 35.0)
	var top := men(f).y
	var to := Vector2(0, 90)
	s.cmd("order_move", [f, to, Vector2(0, -1), false])
	var low := [top]
	var t0 := wait(s, 60.0, func(): low[0] = minf(low[0], men(f).y); return men(f).y > low[0] + 1.5)
	var t1 := wait(s, 150.0, func(): return f.order != "move" and men(f).distance_to(to) < 6.0)
	if t0 < 0.0 or t1 < 0.0:
		return "НІ новий наказ не виконано (%s, %.0f м)" % [f.order, men(f).distance_to(to)]
	return say(t0, "ще пройшли вперед %.0f м" % (top - low[0]))


func _halt(u: String) -> String:
	var s = field(u)
	var f = s.forms[0]
	s.cmd("order_move", [f, f.c + Vector2(0, -150), Vector2.ZERO, true])
	wait(s, 60.0, func(): return men(f).y < 20.0)
	var at := men(f)
	s.cmd("order_halt", [f])
	var last := [at, 0.0]
	var t0 := wait(s, 30.0, func():
		if s.ticks % 20 != 0: return false
		var v: float = men(f).distance_to(last[0])
		last[0] = men(f)
		return v < 0.25)
	return "НІ не спинився" if t0 < 0.0 else say(t0, "проїхали ще %.0f м" % men(f).distance_to(at))


func _through(u: String) -> String:
	var s = field(u, "battaglia", 0.0, -250.0, [{"type": "tercio", "name": "Свій", "x": 0, "y": 10}])
	var f = s.forms[0]
	put(s.forms[1], Vector2(0, 10), Vector2(0, -1))
	var to := Vector2(0, -60)
	s.cmd("order_move", [f, to, Vector2.ZERO, false])
	var t1 := wait(s, 220.0, func(): return f.order != "move" and men(f).distance_to(to) < 8.0)
	return "НІ не пройшов: %s, %.0f м" % [f.order, men(f).distance_to(to)] if t1 < 0.0 else "+ за %.0f с, своїх зсунуто на %.0f м" % [t1, s.forms[1].c.distance_to(Vector2(0, 10))]


func shot(f) -> int:
	return int(f.kills)


## Ворог стоїть за 90 м: піхота сходиться або стріляє, кіннота б'є, гармати стріляють.
func _hit(u: String, run: bool) -> String:
	if u == "general":
		return "·"
	# кіннота в чоло на наставлені піки не йде, а стрільці врукопаш проти них — самогубці: їм ціль під силу
	var s = field(u, "arquebus" if u in ["gendarmes", "reiters", "arquebus"] else "battaglia", 0.0, -40.0)
	var f = s.forms[0]
	var he = foe_of(s)
	var from := men(f)
	var n0: int = he.men()
	s.cmd("order_attack", [f, he, run])
	var t0 := wait(s, 40.0, func(): return men(f).distance_to(from) > 1.5 or he.men() < n0 or f.is_guns() and f.face.dot((he.c - f.c).normalized()) > 0.9)
	var t1 := wait(s, 120.0, func(): return he.men() < n0 - 4 or not he.active())
	if t0 < 0.0 or t1 < 0.0:
		return "НІ за 2 хв жодної шкоди: %s, %.0f м, engaged %s" % [f.order, f.c.distance_to(he.c), f.engaged]
	return say(t0, "перші втрати ворога за %.0f с" % (t0 + t1))


func _guns(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = field(u, "battery", 0.0, -60.0)
	var f = s.forms[0]
	var he = foe_of(s)
	s.cmd("order_attack", [f, he, true])
	var t1 := wait(s, 170.0, func(): return not he.active() or he.men() <= 6)
	return "НІ батарея жива: %d, %s, %.0f м" % [he.men(), f.order, f.c.distance_to(he.c)] if t1 < 0.0 else "+ за %.0f с" % t1


## Удар саме по лівому рукаву терції.
func _sleeve(u: String) -> String:
	if u in ["general"]:
		return "·"
	var s = field(u, "tercio", 0.0, -60.0)
	var f = s.forms[0]
	var he = foe_of(s)
	var p = he.blocks.filter(func(b): return b.role == "shot")[0]
	var n := {}
	for b in he.blocks: n[b] = b.n
	var close: bool = not f.is_guns() and u != "arquebus"
	s.cmd("order_attack", [f, he, close, p])
	var hurt := [0, 0]
	var t1 := wait(s, 150.0, func():
		hurt = [0, 0]
		for b in he.blocks: hurt[0 if b == p else 1] += n[b] - b.n
		return hurt[0] + hurt[1] >= 14)
	if t1 < 0.0:
		return "НІ за 150 с втрат: рукав %d, інші %d, %s, %.0f м" % [hurt[0], hurt[1], f.order, f.c.distance_to(p.c)]
	return ("НІ дісталось не тому: рукав %d, інші %d" if hurt[0] < hurt[1] else "+ рукав %d, інші %d") % hurt


func _chase(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = field(u, "arquebus", 0.0, -40.0)
	var f = s.forms[0]
	var he = foe_of(s)
	s.cmd("order_attack", [f, he, true])
	s.order_move(he, Vector2(150, -60), Vector2(1, 0), false)
	var n0: int = he.men()
	var t1 := wait(s, 170.0, func(): return he.men() < n0 - 4 or not he.active())
	return "НІ не дістав: %s, %.0f м" % [f.order, f.c.distance_to(he.c)] if t1 < 0.0 else "+ за %.0f с" % t1


func melee(u: String):
	var s = field(u, "tercio" if u in ["gendarmes", "reiters"] else "battaglia", 0.0, 10.0)
	var f = s.forms[0]
	var he = foe_of(s)
	s.cmd("order_attack", [f, he, true, he.blocks[-1] if f.is_cav() else null])
	wait(s, 60.0, func(): return f.engaged)
	wait(s, 3.0 if f.is_cav() else 6.0, func(): return false)
	return s if f.engaged and f.active() else null


func _leave(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = melee(u)
	if s == null:
		return "· не зчепились"
	var f = s.forms[0]
	var to: Vector2 = f.c + Vector2(0, 80)
	s.cmd("order_move", [f, to, Vector2(0, 1), true])
	var from := men(f)
	var t0 := wait(s, 60.0, func(): return men(f).y - from.y > 4.0 or not f.active())
	var t1 := wait(s, 120.0, func(): return not f.active() or f.order != "move" and men(f).distance_to(to) < 10.0)
	if not f.active():
		return "+ розбито, поки виходив"
	return "НІ не вийшов: %s, %.0f м до місця, у сутичці %s" % [f.order, men(f).distance_to(to), f.engaged] if t0 < 0.0 or t1 < 0.0 else say(t0, "за %.0f с на місці" % (t0 + t1))


func _give(u: String) -> String:
	var s = field(u, "battaglia", 0.0, 12.0)
	var f = s.forms[0]
	if f.is_guns() or f.is_cav():
		return "·"
	var he = foe_of(s)
	he.free = true
	s.order_attack(he, f, true)
	wait(s, 60.0, func(): return f.engaged)
	wait(s, 3.0, func(): return false)
	if not f.active():
		return "· розбито до наказу"
	var from := men(f)
	s.cmd("order_give", [f])
	var t0 := wait(s, 40.0, func(): return men(f).y - from.y > 2.0 or not f.active())
	if not f.active():
		return "+ розбито, поки відступав"
	wait(s, 15.0, func(): return not f.active())
	for b in f.blocks:
		if f.active() and b.n > 0 and b.c.distance_to(f.c + f.right() * b.off.x + f.face * b.off.y) > 12.0:
			return "НІ розірвався: %s за %.0f м від свого місця (%s)" % [b.role, b.c.distance_to(f.c + f.right() * b.off.x + f.face * b.off.y), b.react]
	return "НІ за 40 с відійшов на %.1f м (%s)" % [men(f).y - from.y, f.order] if t0 < 0.0 else say(t0, "лицем до ворога" if f.face.dot((he.c - f.c).normalized()) > 0.5 else "СПИНОЮ")


## «Тримати»: ворожа кіннота й піхота підходять упритул, загін лишається на місці.
func _hold(u: String) -> String:
	var s = field(u, "gendarmes", 0.0, -90.0)
	var f = s.forms[0]
	var he = foe_of(s)
	s.cmd("order_hold", [f])
	var at: Vector2 = f.c
	he.fire = true
	s.order_move(he, Vector2(60, 10), Vector2(0, 1), true)
	var far := [0.0]
	wait(s, 25.0, func(): far[0] = maxf(far[0], f.c.distance_to(at)); return false)
	return "НІ зійшов з місця на %.0f м (наказ %s)" % [far[0], f.order] if far[0] > 8.0 else "+ зсунувся на %.0f м, наказ %s" % [far[0], f.order]


## Наказано йти, а ворог стоїть збоку за 35 м: не зупиняється й не кидається на нього.
func _past(u: String) -> String:
	var s = field(u, "arquebus", 45.0, 10.0)
	var f = s.forms[0]
	var to := Vector2(0, -60)
	s.cmd("order_move", [f, to, Vector2.ZERO, false])
	var t1 := wait(s, 150.0, func(): return f.order != "move" and men(f).distance_to(to) < 6.0)
	return "НІ не дійшов: %s, %.0f м" % [f.order, men(f).distance_to(to)] if t1 < 0.0 else "+ за %.0f с" % t1


func ammo(f) -> int:
	return f.blocks.reduce(func(a, b): return a + b.ammo, 0)


func _quiet(u: String) -> String:
	var s = field(u, "battaglia", 0.0, 0.0)
	var f = s.forms[0]
	var a := ammo(f)
	if not f.has_shot():
		return "·"
	s.cmd("put", [f, "fire", false])
	wait(s, 25.0, func(): return false)
	if ammo(f) < a:
		return "НІ стріляв (%d)" % (a - ammo(f))
	s.cmd("put", [f, "fire", true])
	var let: float = s.t
	var t0 := wait(s, 40.0, func(): return f.blocks.any(func(b): return b.last_fire > let))
	return "НІ дозволили — не стріляє" if t0 < 0.0 else say(t0)


func _mark(u: String) -> String:
	var s = field(u, "battaglia", 45.0, 0.0)
	var f = s.forms[0]
	var bs: Array = f.blocks.filter(func(b): return b.role in ["shot", "musket"])
	if bs.is_empty():
		return "·"
	var he = foe_of(s)
	var n0: int = he.men()
	var any := false
	for b in bs:
		any = s.cmd("mark_foe", [b, he.blocks[0]]) or any
	if not any:
		return "НІ не прийняв"
	var t0 := wait(s, 60.0, func(): return he.men() < n0 - 1)
	return "НІ за хвилину жодного влучання" if t0 < 0.0 else ("+%d" % roundi(t0) if t0 < 15.0 else "!%d" % roundi(t0))


func span(f) -> Vector2:
	var rt := Vector2(-f.face.y, f.face.x)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for b in f.blocks:
		for i in b.n:
			var d: Vector2 = b.pos[i] - f.c
			var p := Vector2(d.dot(rt), d.dot(f.face))
			lo = lo.min(p)
			hi = hi.max(p)
	return hi - lo


func _wide(u: String, k: float) -> String:
	var s = field(u)
	var f = s.forms[0]
	if f.is_gen or f.is_guns():
		return "·"
	var a := span(f)
	s.cmd("order_wide", [f, f.wide * k])
	var t0 := wait(s, 60.0, func(): return (span(f).x - a.x) * (k - 1.0) > a.x * 0.03)
	var t1 := wait(s, 60.0, func(): return loose(f) < 1.5)
	var b := span(f)
	if t0 < 0.0:
		return "НІ фронт %.0f → %.0f м" % [a.x, b.x]
	return "НІ не склався: розсипані на %.1f м" % loose(f) if t1 < 0.0 else say(t0, "фронт %.0f → %.0f, глибина %.0f → %.0f, готово за %.0f с" % [a.x, b.x, a.y, b.y, t0 + t1])


func _modes(u: String) -> String:
	var out: Array = []
	var bad := ""
	for m in field(u).forms[0].menu_modes():
		var s = field(u)
		var f = s.forms[0]
		if m == f.mode:
			continue
		var was: String = f.mode
		for x in [m, was]:
			s.cmd("order_mode", [f, x])
			var t1 := wait(s, 90.0, func(): return s.ticks % 20 == 0 and f.mode == x and loose(f) < 1.5)
			if t1 < 0.0:
				bad = "НІ %s: стрій %s, розсипані на %.1f м" % [x, f.mode, loose(f)]
			out.append("%s %.0f" % [x, t1])
	if out.is_empty():
		return "·"
	return bad if bad != "" else "+ " + ", ".join(out)


## Зімкнутись: далекий ворог, піки мають стати плече до плеча. Не змикатись: піхота впритул, а стрій лишається похідним.
func _serry(u: String, v: int) -> String:
	var s = field(u, "battaglia", 0.0, -250.0 if v > 0 else 15.0)
	var f = s.forms[0]
	if s.serry.share(f) < 0.0:
		return "·"
	s.cmd("order_serry", [f, v])
	if v > 0:
		var t0 := wait(s, 60.0, func(): return s.serry.share(f) > 0.95)
		return "НІ за хвилину зімкнуто на %d%%" % (s.serry.share(f) * 100) if t0 < 0.0 else "+ зімкнулись за %.0f с" % t0
	wait(s, 20.0, func(): return false)
	return "НІ зімкнулись самі" if s.serry.share(f) > 0.1 else "+"


func _split(u: String) -> String:
	var worst := 0.0
	var k: int = field(u).forms[0].blocks.size()
	if k < 2:
		return "·"
	for i in k:
		var s = field(u)
		var f = s.forms[0]
		var b = f.blocks[i]
		var g = s.cmd("split_part", [b])
		if g == null or g == f:
			return "НІ %s не відокремлюється" % b.role
		var to: Vector2 = g.c + Vector2(40 if g.c.x >= 0.0 else -40, -50)
		var from := men(g)
		var home: Vector2 = f.c
		s.cmd("order_move", [g, to, Vector2.ZERO, false])
		var t0 := wait(s, 40.0, func(): return men(g).distance_to(from) > 1.5)
		var t1 := wait(s, 120.0, func(): return g.order != "move" and men(g).distance_to(to) < 6.0)
		if t0 < 0.0 or t1 < 0.0:
			return "НІ %s: %s, люди за %.0f м" % [b.role, g.order, men(g).distance_to(to)]
		if f.active() and f.c.distance_to(home) > 12.0:
			return "НІ решта загону зійшла з місця на %.0f м" % f.c.distance_to(home)
		worst = maxf(worst, t0)
	return say(worst)


func _rejoin(u: String) -> String:
	var k: int = field(u).forms[0].blocks.size()
	if k < 2:
		return "·"
	var worst := 0.0
	for i in k:
		var s = field(u)
		var f = s.forms[0]
		var n0: int = f.men()
		var g = s.cmd("split_part", [f.blocks[i]])
		s.cmd("order_move", [g, g.c + Vector2(30, -30), Vector2.ZERO, false])
		wait(s, 60.0, func(): return g.order != "move")
		s.cmd("rejoin", [g])
		if not g.gone:
			return "НІ не прийняв"
		var t1 := wait(s, 90.0, func(): return loose(f) < 1.5)
		if t1 < 0.0 or f.men() != n0:
			return "НІ людей %d з %d, розсипані на %.1f м" % [f.men(), n0, loose(f)]
		worst = maxf(worst, t1)
	return "+ за %.0f с" % worst


func _merge(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = field(u, "battaglia", 0.0, -250.0, [{"type": u, "name": "Другий", "x": 0, "y": 60}])
	var f = s.forms[0]
	var g = s.forms[1]
	put(g, Vector2(90, 60), Vector2(0, -1))
	for x in [f, g]:
		for b in x.blocks:
			for i in int(b.n * 0.6): s.combat._kill(b, b.n - 1, "shot", 0.0, null)
	for i in 5: s.tick()
	var n0: int = f.men() + g.men()
	if s.cmd("order_merge", [[f, g]]) == 0:
		return "НІ відмовився"
	var t1 := wait(s, 150.0, func(): return f.gone or g.gone or f.men() == 0 or g.men() == 0)
	if t1 < 0.0:
		return "НІ не зійшлись: %.0f м" % f.c.distance_to(g.c)
	return "+ за %.0f с" % t1 if f.men() + g.men() >= n0 - 2 else "НІ людей було %d, стало %d" % [n0, f.men() + g.men()]


## Той самий наказ по два рази на секунду: гравець нервує, а загін має йти так само швидко.
func _spam(u: String) -> String:
	var way := [0.0, 0.0]
	for k in 2:
		var s = field(u)
		var f = s.forms[0]
		var from := men(f)
		for i in 400:
			if i == 0 or k == 1 and i % 10 == 0:
				s.cmd("drop_path", [f])
				s.cmd("order_move", [f, Vector2(20, -140), Vector2.ZERO, false])
			s.tick()
		way[k] = from.distance_to(men(f))
	return ("+ " if way[1] > way[0] * 0.85 else "НІ ") + "за 20 с один клік %.0f м, часті %.0f м" % way


func _spam_hit(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var when := [0.0, 0.0]
	for k in 2:
		var s = field(u, "arquebus", 0.0, -40.0)
		var f = s.forms[0]
		var he = foe_of(s)
		var n0: int = he.men()
		s.cmd("order_attack", [f, he, true])
		when[k] = wait(s, 90.0, func():
			if k == 1 and s.ticks % 10 == 0:
				s.cmd("order_attack", [f, he, true])
			return he.men() < n0 - 8 or not he.active())
	return ("НІ " if when[1] < 0.0 or when[1] > when[0] * 1.3 + 3.0 else "+ ") + "один клік %.0f с, часті %.0f с" % when


func other(f) -> String:
	for m in f.menu_modes():
		if m != f.mode:
			return m
	return ""


func _mode_go(u: String) -> String:
	var s = field(u)
	var f = s.forms[0]
	var m := other(f)
	if m == "":
		return "·"
	s.cmd("order_mode", [f, m])
	wait(s, 1.0, func(): return false)
	var from := men(f)
	var to := Vector2(0, -40)
	s.cmd("order_move", [f, to, Vector2.ZERO, false])
	var t0 := wait(s, 60.0, func(): return from.y - men(f).y > 4.0)
	var t1 := wait(s, 200.0, func(): return f.order != "move" and men(f).distance_to(to) < 6.0 and loose(f) < 2.5)
	if t0 < 0.0 or t1 < 0.0 or f.mode != m:
		return "НІ %s, стрій %s, %.0f м, розсипані на %.1f м" % [f.order, f.mode, men(f).distance_to(to), loose(f)]
	return ("+%d" if t0 < 10.0 else "!%d") % roundi(t0) + " (%s)" % m


func _go_mode(u: String) -> String:
	var s = field(u)
	var f = s.forms[0]
	var m := other(f)
	if m == "":
		return "·"
	var to := Vector2(0, -60)
	s.cmd("order_move", [f, to, Vector2.ZERO, false])
	wait(s, 6.0, func(): return false)
	s.cmd("order_mode", [f, m])
	var t1 := wait(s, 220.0, func(): return f.order != "move" and men(f).distance_to(to) < 6.0 and loose(f) < 2.5)
	return "НІ %s, стрій %s, %.0f м, розсипані на %.1f м" % [f.order, f.mode, men(f).distance_to(to), loose(f)] if t1 < 0.0 or f.mode != m else "+ за %.0f с (%s)" % [t1, m]


## Самостійність увімкнена, поруч ворожа піхота й кіннота: наказ іти все одно головніший.
func _auto_go(u: String) -> String:
	var s = field(u, "gendarmes", 80.0, 0.0)
	var f = s.forms[0]
	s.cmd("put", [f, "auto", true])
	var to := Vector2(-20, -60)
	s.cmd("order_move", [f, to, Vector2.ZERO, false])
	var t1 := wait(s, 150.0, func(): return men(f).distance_to(to) < 8.0)
	return "НІ не дійшов: %s, %.0f м" % [f.order, men(f).distance_to(to)] if t1 < 0.0 else "+ за %.0f с" % t1


func _auto_hold(u: String) -> String:
	var s = field(u, "arquebus", 0.0, -10.0)
	var f = s.forms[0]
	s.cmd("put", [f, "auto", true])
	s.cmd("order_hold", [f])
	var at: Vector2 = f.c
	var far := [0.0]
	wait(s, 40.0, func(): far[0] = maxf(far[0], f.c.distance_to(at)); return false)
	return ("НІ " if far[0] > 8.0 else "+ ") + "зійшов на %.0f м, наказ %s" % [far[0], f.order]


func _retarget(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = melee(u)
	if s == null:
		return "· не зчепились"
	var f = s.forms[0]
	var b = s.forms.filter(func(x): return x.side == 1)[1]
	still(b)
	put(b, Vector2(90, 60), Vector2(-1, 0))
	s.cmd("order_attack", [f, b, true])
	var n0: int = b.men()
	var t1 := wait(s, 120.0, func(): return b.men() < n0 or f.engaged and f.c.distance_to(b.c) < 25.0 or not f.active())
	if not f.active():
		return "+ розбито, поки виходив"
	return "НІ за 2 хв не дійшов: наказ %s, ціль нова %s, %.0f м, у сутичці %s" % [f.order, f.target == b, f.c.distance_to(b.c), f.engaged] if t1 < 0.0 else "+ за %.0f с" % t1


## «Стій» посеред сутички: не тікати, не йти далі, битись на місці.
func _halt_in(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = melee(u)
	if s == null:
		return "· не зчепились"
	var f = s.forms[0]
	s.cmd("order_halt", [f])
	var at: Vector2 = f.c
	var far := [0.0]
	wait(s, 12.0, func(): far[0] = maxf(far[0], f.c.distance_to(at)); return not f.active())
	return ("НІ " if far[0] > (28.0 if f.is_cav() else 14.0) and f.active() else "+ ") + "зсунувся на %.0f м, наказ %s" % [far[0], f.order]


func _hit_through(u: String) -> String:
	if u in ["general", "battery"]:
		return "·"
	var s = field(u, "arquebus", 0.0, -60.0, [{"type": "battaglia", "name": "Свій", "x": 0, "y": 10}])
	var f = s.forms[0]
	put(s.forms[1], Vector2(0, 10), Vector2(0, -1))
	still(s.forms[1])
	var he = foe_of(s)
	var n0: int = he.men()
	s.cmd("order_attack", [f, he, true])
	var t1 := wait(s, 150.0, func(): return he.men() < n0 - 4 or not he.active())
	return "НІ %s, %.0f м до ворога" % [f.order, f.c.distance_to(he.c)] if t1 < 0.0 else "+ за %.0f с" % t1


## Кіннота розсипала загін і пішла: чи збирається він на новий наказ.
func _after_scatter(u: String) -> String:
	if u in ["battery", "general"]:
		return "·"
	var s = field(u, "gendarmes", 0.0, -120.0)
	var f = s.forms[0]
	var he = foe_of(s)
	for b in f.blocks:
		s.steady._scatter_men(f, b)
	wait(s, 4.0, func(): return false)
	var to := Vector2(30, 140)
	s.cmd("order_move", [f, to, Vector2(0, -1), false])
	var t1 := wait(s, 150.0, func(): return f.order != "move" and men(f).distance_to(to) < 8.0 and loose(f) < 2.5)
	return "НІ %s, %.0f м, розсипані на %.1f м" % [f.order, men(f).distance_to(to), loose(f)] if t1 < 0.0 else "+ за %.0f с" % t1


## Двоє своїх міняються місцями.
func _swap(u: String) -> String:
	var s = field(u, "battaglia", 0.0, -250.0, [{"type": "tercio", "name": "Другий", "x": 0, "y": 60}])
	var f = s.forms[0]
	var g = s.forms[1]
	put(f, Vector2(-50, 60), Vector2(0, -1))
	put(g, Vector2(50, 60), Vector2(0, -1))
	s.cmd("order_move", [f, Vector2(50, 60), Vector2(0, -1), false])
	s.cmd("order_move", [g, Vector2(-50, 60), Vector2(0, -1), false])
	var t1 := wait(s, 240.0, func(): return f.order != "move" and g.order != "move" and men(f).distance_to(Vector2(50, 60)) < 7.0 and men(g).distance_to(Vector2(-50, 60)) < 7.0 and loose(f) < 2.5 and loose(g) < 2.5)
	return "НІ %s %.0f м, %s %.0f м" % [f.order, men(f).distance_to(Vector2(50, 60)), g.order, men(g).distance_to(Vector2(-50, 60))] if t1 < 0.0 else "+ за %.0f с" % t1


## Справжні поля без ворога: кожен загін лівої сторони дістає навмання місця, куди йти. Дійшов чи застряг, і де саме.
func _maps() -> void:
	for k in Battle.BATTLES:
		if k.begins_with("_") or k in ["stress", "grand", "push", "pikes"] or k.begins_with("poligon") or not only.is_empty() and not k in only:
			continue
		var sum := [0, 0]
		for i in tries:
			seed(i + 1)
			var r := RandomNumberGenerator.new()
			r.seed = i * 977 + 5
			var s = Battle.new()
			s.ai_sides = [false, false]
			s.setup(k)
			var he = s.forms.filter(func(f): return f.side == 1 and f.is_cav())
			he = he[0] if not he.is_empty() else foe_of(s)
			still(he)
			put(he, Vector2(284, -284), Vector2(0, 1))
			for f in s.forms.duplicate():
				if f.side == 1 and f != he:
					s.forms.erase(f)
			var run := {}
			while s.t < 420.0:
				for f in s.forms:
					if f.side != 0:
						continue
					var o: Dictionary = run.get_or_add(f.id, {"to": Vector2.INF, "best": INF, "t": 0.0, "from": f.c, "t0": 0.0})
					if o["to"] == Vector2.INF or f.order != "move":
						if o["to"] != Vector2.INF:
							sum[0] += 1
							if men(f).distance_to(f.dest) > 14.0:
								sum[1] += 1
								print("ПОЛЕ %s зерно %d, %.0f с: %s (%s) став, а люди за %.0f м від місця %s" % [k, i + 1, s.t, f.name, f.unit, men(f).distance_to(f.dest), Vector2i(f.dest)])
						var to := Vector2.INF
						for q in 40:
							to = Vector2(r.randf_range(-240, 240), r.randf_range(-240, 240))
							if to.distance_to(f.c) > 60.0 and _free(s, f, to): break
						o.merge({"to": to, "best": INF, "t": s.t, "from": f.c, "t0": s.t}, true)
						s.cmd("order_move", [f, to, Vector2.ZERO, r.randf() < 0.3])
					var l: float = f.c.distance_to(o.get("at", Vector2.INF))
					if l > 2.0:
						o["at"] = f.c
						o["t"] = s.t
					elif s.t - o["t"] > 25.0:
						sum[0] += 1
						sum[1] += 1
						print("ПОЛЕ %s зерно %d, %.0f с: %s (%s) застряг у %s, до місця %s — %.0f м; рів %s, шлях %s, відстали %.0f м, лад %.2f" % [k, i + 1, s.t, f.name, f.unit, Vector2i(f.c), Vector2i(f.dest), f.c.distance_to(f.dest), f.blocks.any(func(b): return b.in_ditch), f.route.map(func(p): return Vector2i(p)), f.lag(), f.cohesion()])
						o["to"] = Vector2.INF
				s.done = false          # пагорб узято, та бій тут не важить
				s.tick()
				s.events.clear()
		print("РЯД %-14s переходів %d, збоїв %d" % [k, sum[0], sum[1]])


func _free(s, f, p: Vector2) -> bool:
	return p == s.inside(f, p) and not (s.route.has_method("_blocked") and s.route._blocked(f, p))
