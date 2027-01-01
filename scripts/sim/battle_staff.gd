class_name WarCrew
extends WarSystem
## Капітани, барабанщики й сурмачі: у загону та в кожного рукава свої. Це справжні люди на полі: їх видно, у них влучають кулі,
## а в сутичці вони стають за строєм. Кожен — частина (Block) з однієї людини, host — чий він. Риси культур — _staff у data/formations.json.
##   капітан — поки живий, діє риса його війська; упав — удар по духу, керує лейтенант (новий капітан за back секунд);
##   прапороносець — людина з прапором. Великий загін має їх два чи три. Упав — прапор лежить на землі: свої поруч підхоплять,
##     а доберуться чужі першими — заберуть назавжди. Це важкий удар по духу; без усіх прапорів дух відновлюється вдвічі повільніше;
##   барабанщик чи сурмач — швидше перешиковуються (disc); нема кому бити — навпаки, доки хтось не підбере.

const MANY := 7000             # у більших боях лише при основі: інакше забагато малювати
const NONE_DRUM := -0.06
const FLAG_BACK := 5.0         # за скільки секунд хтось підхопить прапор
const FLAG_FALL := 6.0         # дух, коли прапор упав (на всі прапори загону разом)
const FLAG_LOST := 20.0        # дух, коли його забрали (так само)
const FLAG_WON := 5.0          # дух тим, хто забрав
const FLAG_GRAB := 1.5         # скільки секунд чужим треба простояти над прапором, поки своїх поруч нема
const FLAG_NEAR := 3.2

var staff: Array = []


func muster_staff() -> void:
	var men := 0
	for f in war.forms:
		men += f.n0
	for f in war.forms:
		var key: String = f.def.get("staff", "")
		if key == "":
			continue
		f.culture = war.FORMS["_staff"][key]
		for b in f.blocks:
			if b == f.blocks[0] or b.role in ["shot", "musket"] and men < MANY:
				_enlist(b, "captain")
				_enlist(b, "music")
		var k := 3 if f.blocks[0].n >= 300 else (2 if f.blocks[0].n >= 180 else 1)
		for i in k:
			_enlist(f.blocks[0], "flag", i, k)


## i з k — котрий прапор: стоять на рівних відстанях уздовж строю, перший посередині.
func _enlist(h, who: String, i := 0, k := 1) -> void:
	var cav: bool = h.role == "cav"
	var s = h.get_script().new()
	s.staff = who
	s.host = h
	s.look = h.f.culture["look"] if who == "music" else (("captain_horse" if cav else "captain") if who == "captain" else ("cornet" if cav else "ensign"))
	s.setup(h.f, {"id": who + (str(i) if i > 0 else ""), "role": "cav" if cav else "sword", "n": 1, "pistol": h.pistol})
	s.set_layout({"x": 0, "y": 0, "cols": 1})
	s.set_meta("back", 0.0)
	staff.append(s)
	h.crew[who + (str(i) if i > 0 else "")] = s
	if who == "flag":
		s.set_meta("along", 0.0 if i == 0 else (0.62 if k > 1 else 0.0) * (1.0 if i == 1 else -1.0))
		s.set_meta("grab", 0.0)
		h.f.colors.append(s)
	_station(s)
	s.snap_here()


## Де його місце: у поході попереду, біля стрільців — збоку, у сутичці — за спинами.
func _station(s) -> void:
	var h = s.host
	var sd := -1.0 if s.staff == "captain" else 1.0
	var p := Vector2(sd * 0.8, h.hd + 1.7)
	if s.staff == "flag":
		p = _flag_spot(h)
		var al: float = s.get_meta("along", 0.0)
		if al != 0.0 and h.layout.has("cols"):
			p.x += roundf(h.hw * al / h.sp) * h.sp
		elif al != 0.0:
			p.x += signf(al) * 1.4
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
	var y: float = -roundf(h.hd * 0.3 / h.spy) * h.spy + (h.spy * 0.5 if rk % 2 == 1 else 0.0)
	return Vector2(x, y)


func _staff_step(dt: float) -> void:
	for s in staff:
		var h = s.host
		var f = h.f
		s.f = f
		if s.staff in ["afoot", "led"]:
			continue
		if s.staff == "flag":
			_flag_step(s, dt)
			if s.n > 0 and h.n > 0:
				_station(s)
			continue
		if h.n == 0 or f.gone:
			s.n = 0
			continue
		_station(s)
		if s.n == 0:
			_fallen_staff(s, dt)
		elif h.contact and f.active() and Dice.r.randf() < 0.004 * dt:
			war.combat._kill(s, 0, "blade", 1.0, null)
	for f in war.forms:
		if f.culture.is_empty() or not f.active():
			continue
		var core = f.blocks[0]
		var cap: bool = _has(core, "captain")
		var q: Dictionary = f.culture
		f.staff_disc = float(q.get("disc", 0.05)) if _has(core, "music") else NONE_DRUM
		f.staff_rec = (float(q.get("recover", 1.0)) if cap else 0.8) * (1.0 if f.colors.is_empty() or f.colors_left() > 0 else 0.5)
		f.staff_load = float(q.get("reload", 1.0)) if cap else 1.0
		f.staff_gallop = float(q.get("gallop", 0.0)) if _has(core, "music") else 0.0
		if q.has("psalm") and cap and not f.sang and f.morale < f.morale0 * 0.45:
			f.sang = true
			f.morale += float(q["psalm"])
			war.tell(f, "%s: заспівали псалом, стрій зімкнувся" % f.name)
			war.events.append({"k": "rally", "p": f.c, "side": f.side})


func _has(b, who: String) -> bool:
	return b.crew.has(who) and b.crew[who].n > 0


## Упав: скільки часу минуло й чи є кому замінити.
func _fallen_staff(s, dt: float) -> void:
	var f = s.host.f
	var left: float = s.get_meta("back")
	if left <= 0.0:
		left = float(f.culture.get("back", 25.0)) * (2.0 if s.staff == "captain" else 1.0)
		if f.active():
			var main: bool = s.host == f.blocks[0]
			if s.staff == "captain":
				f.unnerve(float(f.culture.get("hit", 7.0)) * (1.0 if main else 0.35), "captain")
				if main:
					war.tell(f, "%s: %s упав! Керує лейтенант" % [f.name, f.culture["captain"]])
			elif main:
				war.tell(f, "%s: %s %s" % [f.name, f.culture["music"], "замовкла" if str(f.culture["music"]).ends_with("а") else "замовк"])
	left -= dt
	if left <= 0.0 and f.active() and s.host.n > 12:
		s.n = 1
		s.pk[0] = 0
		s.vel[0] = Vector2.ZERO
		s.snap_here()
		left = 0.0
	s.set_meta("back", maxf(left, 0.0) if s.n == 1 else maxf(left, 0.01))


# ---------- Прапори ----------

func _flag_step(s, dt: float) -> void:
	var f = s.f
	if s.flag_s == 2:
		return
	if s.flag_s == 0:
		if f.gone and s.host.n > 0:
			return                       # пішли з поля разом із прапором (чи злились) — він урятований
		if s.n > 0 and s.host.n > 0:
			if s.host.contact and f.active() and Dice.r.randf() < 0.004 * dt:
				war.combat._kill(s, 0, "blade", 1.0, null)
			return
		s.n = 0
		s.flag_s = 1
		s.flag_p = s.pos[0]
		s.set_meta("back", FLAG_BACK)
		s.set_meta("grab", 0.0)
		if f.active():
			f.unnerve(FLAG_FALL / _flags(s), "flag")
			war.tell(f, "%s: прапор упав!" % f.name)
		return
	# лежить: хто добереться першим
	var left: float = s.get_meta("back") - dt
	s.set_meta("back", left)
	if fposmod(war.t + s.gid * 0.05, 0.25) >= war.TICK:
		return
	var foe = null
	var fd := FLAG_NEAR
	var own := INF
	for o in war.forms:
		if not o.active() or o.is_guns() or o.c.distance_to(s.flag_p) > o.radius + 12.0:
			continue
		for b in o.blocks:
			for p in b.pos.slice(0, b.n):
				var d: float = p.distance_to(s.flag_p)
				if o.side == f.side:
					own = minf(own, d)
				elif d < fd:
					fd = d
					foe = o
	if foe != null and own > FLAG_NEAR:
		s.set_meta("grab", float(s.get_meta("grab")) + 0.25)
		if s.get_meta("grab") >= FLAG_GRAB:
			_flag_lost(s, foe)
		return
	s.set_meta("grab", 0.0)
	if left > 0.0 or not f.active() or s.host.n <= 12 or foe != null:
		return
	# підхоплює свій, хто поруч; бій відкотився — по прапор пошлють, щойно стихне
	if Array(s.host.pos.slice(0, s.host.n)).any(func(p): return p.distance_to(s.flag_p) < FLAG_NEAR + 1.0) or not f.engaged and left < -6.0 and f.c.distance_to(s.flag_p) < 45.0 + f.body:
		s.flag_s = 0
		s.n = 1
		s.pk[0] = 0
		s.vel[0] = Vector2.ZERO
		_station(s)
		s.snap_here()
		f.morale = minf(f.morale0, f.morale + FLAG_FALL * 0.5 / _flags(s))
		war.tell(f, "%s: прапор підхопили" % f.name)


## Скільки прапорів при цій частині. Не f.colors: відокремлена частина бере прапор із собою, а список лишається у формації,
## і ділення на нуль забирало в неї весь дух, щойно прапор падав.
func _flags(s) -> int:
	return maxi(1, s.host.crew.values().filter(func(x): return x.staff == "flag").size())


func _flag_lost(s, foe) -> void:
	var f = s.f
	s.flag_s = 2
	f.unnerve(FLAG_LOST / _flags(s), "taken")
	foe.colors_won += 1
	foe.morale = minf(foe.morale0, foe.morale + FLAG_WON)
	war.tell(f, "%s: ворог забрав %s!" % [f.name, "наш прапор" if f.colors_left() > 0 or f.colors.size() == 1 else "останній прапор"])
	war.tell(foe, "%s: узяли прапор ворога!" % foe.name)
	war.events.append({"k": "rally", "p": s.flag_p, "side": foe.side})


## Прапори сторони: [було, забрали вороги, лишилось на полі]. Що лежить, коли бій скінчився, дістається тому, за ким поле.
func flags_of(side: int) -> Array:
	var a := [0, 0, 0]
	for s in staff:
		if s.staff == "flag" and s.f.side == side:
			a[0] += 1
			if s.flag_s == 2 or s.flag_s == 1 and war.winner == 1 - side:
				a[1] += 1
			elif s.flag_s == 1:
				a[2] += 1
	return a


## Ріг лякає: викликається в першу мить зіткнення (battle_combat._clash).
func _horn(att, vict) -> void:
	if att.culture.has("dread") and _has(att.blocks[0], "music"):
		vict.unnerve(float(att.culture["dread"]), "horn")
		war.events.append({"k": "horn", "p": att.c})
