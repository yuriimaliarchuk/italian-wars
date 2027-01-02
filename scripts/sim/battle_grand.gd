class_name WarGrand
extends WarSystem
## Задум на весь бій: полководець комп'ютера дивиться не на сусіда, а на все поле.
##   куди бити (aim) — крило, де ворог проти нас найслабший: туди тягнуться кіннота й резерв;
##   гармати спершу (soften) — наші гармати сильніші, а ворог стоїть: хай попрацюють, тоді йдемо. Баталії чекати не вміють;
##   залатати (plug) — загін у лінії зламався: резерв заступає на його місце;
##   відійти (rally) — бій програється, та є ще цілі загони: збираються на вищому місці за спинами, а не гинуть поодинці.
## Самі кроки робить battle_plan.gd: тут лише рішення. Котрі з умінь увімкнено, каже wits.

const STEP := 2.0          # с: не щомиті
const STICK := 45.0        # с: стільки тримаються вибраного крила
const WING := 48.0         # м від середини: далі вже крило
const SOFTEN := 42.0       # с: найдовше, скільки чекають на гармати
const RALLY_FOR := 40.0    # с: стільки стоять на новому місці, далі кожен знову сам

const ALL := ["soften", "plug", "rally", "inside"]
## Заміряно 02.01.2027, 80–160 боїв на вміння, задум проти гри без нього: aim 76:84, plug 80:80, soften 80:80, rally 56:64 — у межах випадку.
## Сильнішим комп'ютер від цього не стає, лише грає різноманітніше й видно, чого він хоче. press (випускати резерв на самій перестрілці) — 74:86, вимкнено.
## aim теж вимкнено: переваги тому, хто ним грає, нема, а коли грають обидва, Рокруа з 47:33 стає 72:8 (перемагає те крило, що й так сильніше).
## Пробували й викинули: стримувати друге крило (Брайтенфельд 9:31), бити вдвох одного, полювати на полководця.
var wits := [ALL, ALL]      # що вміє полководець кожної сторони; порожньо — без задуму (заміри: tests/balance.gd --duel)
var aim := [0, 0]           # −1 ліворуч, 0 усюди однаково, 1 праворуч (за полем, не за тим, хто дивиться)
var aim_t := [-99.0, -99.0]
var share := [0.5, 0.5]     # яка частка всієї сили на полі наша
var soften := [false, false]
var fell_t := [-1.0, -1.0]  # коли відходили: раз на бій
var rally_at := [Vector2.ZERO, Vector2.ZERO]
var _t := [0.0, 0.0]
var _broke := {}            # номер загону → коли зламався: щоб латати свіжу діру, а не стару


func power(f) -> float:
	return f.men() * (3.0 if f.is_cav() else 1.0) * (0.35 + 0.65 * clampf(f.morale / 95.0, 0.0, 1.1))


func mid_x() -> float:
	var s := 0.0
	var n := 0.0
	for f in war.forms:
		if f.active() and not f.is_cav() and not f.is_gen:
			s += f.c.x * f.men()
			n += f.men()
	return s / maxf(1.0, n)


func wing(x: float, mid: float) -> int:
	return 0 if absf(x - mid) < WING else (1 if x > mid else -1)


func step(side: int) -> void:
	_t[side] -= war.plan.PLAN_STEP
	if _t[side] > 0.0:
		return
	_t[side] = STEP
	var mid := mid_x()
	var ours := {-1: 0.0, 0: 0.0, 1: 0.0}
	var theirs := {-1: 0.0, 0: 0.0, 1: 0.0}
	var sum := [0.0, 0.0]
	for f in war.forms:
		if f.routed and f.side == side and not _broke.has(f.id):
			_broke[f.id] = war.t
		if not f.active() or f.is_gen or f.is_guns():
			continue
		var p := power(f)
		sum[0 if f.side == side else 1] += p
		if f.side == side:
			ours[wing(f.c.x, mid)] += p
		elif war.known(f):
			theirs[wing(f.c.x, mid)] += p
	share[side] = sum[0] / maxf(1.0, sum[0] + sum[1])
	if can(side, "aim"):
		_choose(side, ours, theirs)
	soften[side] = can(side, "soften") and _guns_first(side)
	if can(side, "rally"):
		_fall_back(side)


func can(side: int, what: String) -> bool:
	return what in wits[side]


## Де бити. Крило мусить бути таки слабше за решту, інакше задуму нема: лізти всім в один бік без потреби — теж помилка.
func _choose(side: int, ours: Dictionary, theirs: Dictionary) -> void:
	if war.t - aim_t[side] < STICK:
		return
	var best := 0
	var bk := 1.35
	for w in [-1, 1]:
		if theirs[w] < 1.0 or ours[w] < 1.0:
			continue            # нема кого чи нема ким
		var k: float = (ours[w] + 60.0) / (theirs[w] + 60.0)
		if k > bk:
			bk = k
			best = w
	if best == aim[side]:
		return
	aim[side] = best
	aim_t[side] = war.t


## Наскільки ласіша кінноті ціль на тому крилі, куди б'ємо.
func lure(f, o) -> float:
	if aim[f.side] == 0 or not war.ai_sides[f.side]:
		return 0.0
	return 12.0 if wing(o.c.x, mid_x()) == aim[f.side] else 0.0


func _barrels(side: int) -> int:
	var n := 0
	for f in war.forms:
		if f.side == side and f.active() and f.is_guns() and f.blocks[0].ammo > 0:
			n += f.blocks[0].guns.size() if not f.blocks[0].guns.is_empty() else 4
	return n


func _guns_first(side: int) -> bool:
	if war.t > SOFTEN or _barrels(side) == 0 or _barrels(side) < _barrels(1 - side) * 1.5:
		return false
	for o in war.forms:
		if o.side != side and o.active() and not o.is_gen and o.stance != "hold":
			return false        # він сам іде на нас: гармати й так б'ють
	return true


## Чи цей загін зараз чекає на гармати.
func waits(f) -> bool:
	return soften[f.side] and f.type != "battaglia" and not f.is_cav()


## Де в лінії свіжа діра: загін зламався менш як 15 секунд тому, а переможець ще там.
func gap(f, r := 190.0) -> Array:
	if not can(f.side, "plug"):
		return []
	for g in war.forms:
		if g.side != f.side or not g.routed or g.is_cav() or g.is_guns() or g.is_gen or not _broke.has(g.id) or war.t - _broke[g.id] > 15.0:
			continue
		var at: Vector2 = g.c
		if at.distance_to(f.c) > r or war.forms.any(func(o): return o != f and o.side == f.side and o.duty == "plug" and o.duty_id == g.id):
			continue
		var foe = null
		var bd := 75.0
		for o in war.forms:
			if o.side != f.side and o.active() and not o.is_gen and not o.is_guns() and war.known(o) and o.c.distance_to(at) - o.body < bd:
				bd = o.c.distance_to(at) - o.body
				foe = o
		if foe != null:
			return [foe, g.id]
	return []


## Бій програється, а цілі загони ще є: відійти й стати разом. Раз на бій і лише доки є що рятувати.
func _fall_back(side: int) -> void:
	if fell_t[side] >= 0.0 or share[side] > 0.38 or share[side] < 0.2 or war.t < 40.0:
		return
	var free: Array = war.plan._foot(side).filter(func(f): return not f.engaged and f.morale > f.morale0 * 0.5 and not war.plan._foe_near(f, 32.0) and f.duty != "rest" and f.type != "part")
	if free.size() < 2:
		return
	var back: Vector2 = war.plan._back(side)
	var mid := Vector2.ZERO
	for f in free:
		mid += f.c / free.size()
	# мету, яку боронимо, не кидають: стають на ній; інакше — де вище
	var best := mid + back * 60.0
	var bs := -INF
	for dx in [-60.0, 0.0, 60.0]:
		for dy in [35.0, 65.0, 95.0]:
			var p: Vector2 = (mid + back * dy + Vector2(dx, 0)).clamp(Vector2(-250, -250), Vector2(250, 250))
			var s: float = war.height(p) * 4.0 - absf(dx) * 0.05 - dy * 0.06 - 60.0 * war.soil.marsh(p) - 30.0 * war.rough(p)
			for g in war.goals:
				if int(g["now"]) == side and p.distance_to(Vector2(g["x"], g["y"])) < float(g["r"]) + 30.0:
					s += 25.0
			if s > bs:
				bs = s
				best = p
	fell_t[side] = war.t
	rally_at[side] = best
	free.sort_custom(func(a, b): return a.c.x < b.c.x)
	var wide := 0.0
	for f in free:
		wide += f.body * 2.0 + 6.0
	var x := -wide * 0.5
	for f in free:
		f.rally_to = (best + Vector2(x + f.body + 3.0, 0)).clamp(Vector2(-265, -265), Vector2(265, 265))
		x += f.body * 2.0 + 6.0
		war.plan._set_duty(f, "rally")
	war.say(side, "%s: цілі загони відходять і стають разом" % war.spec["sides"][side])
