extends "res://scripts/sim/battle_doctrine.gd"
## Капітани, барабанщики й сурмачі: у загону та в кожного рукава свої. Це справжні люди на полі: їх видно, у них влучають кулі,
## а в сутичці вони стають за строєм. Кожен — частина (Block) з однієї людини, host — чий він. Риси культур — _staff у data/formations.json.
##   капітан — поки живий, діє риса його війська; упав — удар по духу, керує лейтенант (новий капітан за back секунд);
##   прапороносець — людина з прапором: упав — страшно всім, за кілька секунд прапор підхоплює інший;
##   барабанщик чи сурмач — швидше перешиковуються (disc); нема кому бити — навпаки, доки хтось не підбере.

const MANY := 7000             # у більших боях лише при основі: інакше забагато малювати
const NONE_DRUM := -0.06
const FLAG_BACK := 5.0         # за скільки секунд хтось підхопить прапор

var staff: Array = []


func muster_staff() -> void:
	var men := 0
	for f in forms:
		men += f.n0
	for f in forms:
		var key: String = f.def.get("staff", "")
		if key == "":
			continue
		f.culture = FORMS["_staff"][key]
		for b in f.blocks:
			if b == f.blocks[0] or b.role in ["shot", "musket"] and men < MANY:
				_enlist(b, "captain")
				_enlist(b, "music")
		_enlist(f.blocks[0], "flag")


func _enlist(h, who: String) -> void:
	var cav: bool = h.role == "cav"
	var s = h.get_script().new()
	s.staff = who
	s.host = h
	s.look = h.f.culture["look"] if who == "music" else (("captain_horse" if cav else "captain") if who == "captain" else ("cornet" if cav else "ensign"))
	s.setup(h.f, {"id": who, "role": "cav" if cav else "sword", "n": 1, "pistol": h.pistol})
	s.set_layout({"x": 0, "y": 0, "cols": 1})
	s.set_meta("back", 0.0)
	staff.append(s)
	h.crew[who] = s
	_station(s)
	s.snap_here()


## Де його місце: у поході попереду, біля стрільців — збоку, у сутичці — за спинами.
func _station(s) -> void:
	var h = s.host
	var sd := -1.0 if s.staff == "captain" else 1.0
	var p := Vector2(sd * 0.8, h.hd + 1.7)
	if s.staff == "flag":
		p = _flag_spot(h)
	elif h.allround:
		p = Vector2(sd * 0.7, 0.0)
	elif h.role == "cav":
		p = Vector2(sd * 1.6, h.hd + 2.6) if not h.contact else Vector2(sd * 1.6, -h.hd - 2.4)
	elif h.near or h.lowered > 0.3:
		p = Vector2(sd * 1.1, -h.hd - 1.4)
	elif h.is_shooter():
		p = Vector2(h.hw + 1.3, h.hd - 0.4 if sd < 0.0 else h.hd - 1.9)
		if h.off.x < 0.0:
			p.x = -p.x
	s.slots[0] = p
	s.c = h.c
	s.face = h.face
	s.drift = h.drift
	s.hw = h.hw
	s.hd = h.hd


## Прапороносець стоїть усередині строю, між рядами й шеренгами: так його найважче дістати й так за ним рівняються.
func _flag_spot(h) -> Vector2:
	if not h.layout.has("cols"):
		return Vector2(0.0, 0.75)
	var x: float = h.sp * 0.5 if int(h.cols) % 2 == 1 else 0.0
	var rk: int = h.rank_count()
	if rk < 3:
		return Vector2(x, -h.hd - 0.9)
	var y: float = -roundf(h.hd * 0.3 / h.sp) * h.sp + (h.sp * 0.5 if rk % 2 == 1 else 0.0)
	return Vector2(x, y)


func _staff_step(dt: float) -> void:
	for s in staff:
		var h = s.host
		var f = h.f
		s.f = f
		if s.staff == "afoot":
			continue
		if h.n == 0 or f.gone:
			s.n = 0
			continue
		_station(s)
		if s.n == 0:
			_fallen_staff(s, dt)
		elif h.contact and f.active() and randf() < 0.004 * dt:
			_kill(s, 0, "blade", 1.0, null)
	for f in forms:
		if f.culture.is_empty() or not f.active():
			continue
		var core = f.blocks[0]
		var cap: bool = _has(core, "captain")
		var q: Dictionary = f.culture
		f.staff_disc = float(q.get("disc", 0.05)) if _has(core, "music") else NONE_DRUM
		f.staff_rec = float(q.get("recover", 1.0)) if cap else 0.8
		f.staff_load = float(q.get("reload", 1.0)) if cap else 1.0
		f.staff_gallop = float(q.get("gallop", 0.0)) if _has(core, "music") else 0.0
		if q.has("psalm") and cap and not f.sang and f.morale < f.morale0 * 0.45:
			f.sang = true
			f.morale += float(q["psalm"])
			say(f.side, "%s: заспівали псалом, стрій зімкнувся" % f.name)
			events.append({"k": "rally", "p": f.c, "side": f.side})


func _has(b, who: String) -> bool:
	return b.crew.has(who) and b.crew[who].n > 0


## Упав: скільки часу минуло й чи є кому замінити.
func _fallen_staff(s, dt: float) -> void:
	var f = s.host.f
	var left: float = s.get_meta("back")
	if left <= 0.0:
		left = float(f.culture.get("back", 25.0)) * (2.0 if s.staff == "captain" else 1.0) if s.staff != "flag" else FLAG_BACK
		if f.active() and s.staff == "flag":
			f.morale -= 4.0
			say(f.side, "%s: прапор упав!" % f.name)
		elif f.active():
			var main: bool = s.host == f.blocks[0]
			if s.staff == "captain":
				f.morale -= float(f.culture.get("hit", 7.0)) * (1.0 if main else 0.35)
				if main:
					say(f.side, "%s: %s упав! Керує лейтенант" % [f.name, f.culture["captain"]])
			elif main:
				say(f.side, "%s: %s замовк" % [f.name, f.culture["music"]])
	left -= dt
	if left <= 0.0 and f.active() and s.host.n > 12:
		s.n = 1
		s.pk[0] = 0
		s.vel[0] = Vector2.ZERO
		s.snap_here()
		left = 0.0
		if s.staff == "flag":
			say(f.side, "%s: прапор підхопили" % f.name)
	s.set_meta("back", maxf(left, 0.0) if s.n == 1 else maxf(left, 0.01))


## Ріг лякає: викликається в першу мить зіткнення (battle_combat._clash).
func _horn(att, vict) -> void:
	if att.culture.has("dread") and _has(att.blocks[0], "music"):
		vict.morale -= float(att.culture["dread"])
		events.append({"k": "horn", "p": att.c})
