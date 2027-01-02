extends RefCounted
## Формація (терція, баталія, бригада…): кілька частин, спільні дух, втома, наказ і шикування.

const Dice := preload("res://scripts/sim/dice.gd")
const Block := preload("res://scripts/sim/block.gd")
const Evolution := preload("res://scripts/sim/evolution.gd")

var id := 0
var side := 0
var type := ""                  # кревність: tercio, battaglia… За нею живуть звички комп'ютера й фігури
var unit := ""                  # сам рід війська: файл у data/units. Без "base" це те саме, що type
var def := {}
var name := ""
var blocks: Array = []
var orig: Array = []           # усі частини, з якими вийшли на поле
var parent                      # для відокремленого загону — його формація
var pivot := Vector2.ZERO        # середина решти частин у координатах повної формації
var full := {}                   # повний опис, поки в строю лишилась одна частина
var full_wide := 1.0
var home := 0                   # котрою частиною він був
var c := Vector2.ZERO
var face := Vector2(0, -1)
var mode := "battle"
var stance := "advance"
var n0 := 0

var order := "idle"            # idle, move, attack, hold
var dest := Vector2.ZERO
var dest_face := Vector2.ZERO
var target                      # ворожа формація
var tpart                       # яку саме частину ворожої формації атакуємо
var on_part := false            # уже дістались до неї
var keep_wide := 0.0            # ширина до того, як звузились для удару по частині
var job := ""                   # відокремлений загін ворога: flank, hunt, home
var split_t := 0.0
var run := false
var close_in := false           # атака врукопашну, а не вогнем
var fire := true
var shell := 0                 # чим б'ють гармати: 0 — самі вирішують, 1 — лише ядра, 2 — лише картеч (доти мовчать)
var skirmish := true           # стрільці не чекають ворога впритул (battle_skirmish.gd)
var want_range := 0.85         # на якій частці дальності ставати до стрільби
var hurry := false             # гравець увімкнув біг (R)
var path: Array = []           # подальші точки шляху (Shift + права)
var leg := Vector2.INF           # для якого місця вирішено, як іти (battle._keep_front)
var leg_face := Vector2.ZERO    # фронт, який загін тримає всю дорогу; нуль — розвертається за ходом
var turning := false           # довертається до цілі
var in_place := false          # уже стали на постріл
var calm := false                # ворог далеко: можна переходити з боку на бік, як на муштрі
var face_t := 0.0              # коли знову можна повернути всю формацію одразу
var alert := true               # без наказу б'є того, хто підійшов упритул, і стрільці повертаються до ворога
var auto := false               # самостійність понад найпотрібніше (battle_auto.gd); вмикає гравець кнопкою U
var auto_prev := ""            # яке шикування було до загрози
var auto_now := ""
var auto_t := 0.0
var auto_turn := 0.0
var auto_faced := -99.0        # коли востаннє самі повернулись до ворога
var auto_home: Array = []      # звідки пішли помагати: [місце, обличчя]
var refused_t := -9.0
var stale := false             # перешикувались у бою не всі; довершити, коли скінчиться
var break_t := 0.0
var disc := 0.6               # дисципліна 0…1: як швидко перешиковуються, збирають розхитаний стрій і заряджають. На втечу не впливає — то дух
var route: Array = []          # повороти обходу (battle_route.gd)
var route_to := Vector2.INF
var route_t := -1.0
var clash_t := -99.0          # коли врізались з розгону
var gallop := false            # кіннота пішла в чардж: галоп, списи донизу
var bounced := false           # щойно налетіли на піки
var resume: Array = []         # куди їхали, коли дорогу перекрив ворог: [місце, обличчя, бігом]
var again: Array = []          # кіннота відійшла на розгін: [ціль, частина]
var fled := 0              # скільки вже втекло поодинці
var is_gen := false          # загін полководця
var gen_lost := false
var led := false             # полководець поруч
var xp := 1                  # 0 рекрути, 1 звичайні, 2 досвідчені, 3 ветерани
var xp_up := 0
var taken := 0               # скільки взяли в полон
var seen_t := -99.0          # коли ворог востаннє бачив
var ambush_t := -99.0
var rd := ""                 # вершники-стрільці: in — до ворога, out — геть, load — набивають (battle_riders.gd)
var rd_to := Vector2.INF
var rd_t := 0.0
var rd_side := 1.0
var rd_slow := false
var spare                    # драгуни: друга подоба загону — пішки, коли їдуть верхи, і навпаки
var ponies                   # їхні коні, що стоять позаду
var swap_to := ""
var swap_then: Array = []    # наказ, що прийшов, поки злазять чи сідають: виконають по тому
var swap_t := 0.0
var work := ""               # укриття, поставлене перед боєм
var pike_school := ""
var pace := 0.0            # теперішня швидкість: розгін і гальмування
var nudge := Vector2.ZERO    # куди штовхають усі сутички цього тику разом
var nudge_v := Vector2.ZERO  # і як загін справді посувається
var way := Vector2.ZERO     # куди йшли востаннє: спиняються не вкопані, а за крок-два
var blow_t := -99.0         # коли в сутичці востаннє хтось упав (battle_combat.idle_for)
var blow_at := -99.0
var blow_n := 0
var scare = null            # полководець: від кого тікає (battle_field._ai_general)
var eyed = null             # з ким збирався битись, поки стоїть (battle_ai.nearest_foe)
var eyed_t := -99.0
var pick = null             # кого піхота комп'ютера вибрала бити й коли
var pick_t := -99.0
var idle_n := 0.0            # скільки стоїть без діла й куди через це пішов (battle_ai._bored)
var errand = null
var errand_t := -99.0
var sidle := false          # обходить своїх: іде вбік приставним кроком (battle._beside)
var lane_part = null        # на яку частину ворога заходить кіннота і чи збоку від неї (battle._lane)
var lane_ax := false
var lane_in := false         # уже навпроти неї: тримається цього, доки не з'їде далеко вбік
var cav_on := false         # коні ще загрожують: їжака не розпускають
var cav_t := -99.0         # коли востаннє стали проти кінноти й проти якої
var cav_who = null
var tend                      # полководець: кого поїхав підбадьорити (battle_field._ai_general)
var turn_t := -99.0        # коли востаннє передумав «іти» на «атакувати» чи навпаки
var stir_t := -99.0        # коли розум востаннє змінив «стояти» на «йти» чи навпаки
var swing := Vector2.ZERO   # куди заходить плечем, стоячи
var wheel := 0.0           # заходить плечем: кут за секунду
var lane_of = null           # кого зі своїх обходимо дорогою до ворога, і з котрого боку
var lane_s := 1.0
var omega := 0.0                # як швидко зараз повертає (рад/с): розганяється й гальмує, а не смикається
var c_was := Vector2.INF       # де був центр тик тому й куди котиться сутичка
var c_v := Vector2.ZERO
var plan_t := -99.0           # коли полководець востаннє обрав місце
var auto_rest := 0.0           # скільки ще не кидатись на сусідів самому
var half := 8.0            # пів ширини всього строю
var pack := 0.0            # гармати: 0 — на позиції, 1 — причеплені й їдуть
var pack_goal := 0.0
var gun_note := ""
var body := 8.0            # як radius, але без стрільців, що лишились на рубежі
var spread := false        # стрільці лишились на рубежі, піки пішли вперед
var breaking := false          # відриваються від ворога
var pull := false              # гравець наказав бити іншого чи відійти: лишають цю сутичку
var left: Array = []           # від кого відходять
var evade_t := -99.0           # коли почали відходити
var evading := false           # саме відходять
var was_target                 # по кому стріляли до відходу

var morale := 90.0
var morale0 := 90.0
var woe := {}                         # що саме недавно забирало дух: причина → скільки (лише для показу)
var fatigue := 0.0
var moved := 0.0                # секунди безперервного розгону
var charge_t := 0.0
var engaged := false
var flanked := 0.0             # наскільки боляче б'ють у бік чи тил: 0…1
var behind := 0.0              # пам'ять про удар у спину: гасне за кілька секунд, коли вершники відскочили
var engage_t := 0.0
var think_t := 0.0
var wide := 1.0                 # ширина строю відносно звичайної; глибина міняється навпаки
var serry := 0                  # зімкнений стрій: 0 — самі, 1 — наказано, −1 — заборонено (battle_serry.gd)
var serry_t := 0.0
var serry_on := false
var halted: Array = []             # піки спинились на марші перед кіннотою: [куди йшли, лице, подальший шлях] (battle_serry._halt_march)
var halted_t := 0.0
var free := true                # частини діють самі (battle_react.gd)
var routed := false
var gone := false
var leaving := false        # наказ «вийти з бою»: ідуть за свій край поля
var saved := 0              # скільки людей вийшло з поля строєм
var shaky := false              # хитаються
var rallies := 0
var rallied := false            # уже раз збирались після втечі
var rout_t := -1.0
var radius := 20.0

var ai_t := 0.0
var ai_mode_t := 0.0
var ai_left := {}               # шикування → коли комп'ютер його покинув
var ai_state := ""
var prey = null               # кого кіннота комп'ютера об'їжджає, щоб ударити збоку
var prey_t := -99.0
var ai_side := 1.0
var ai_wait := 0.0             # скільки вже перестрілюємось
var salvos := 0
var quality := 1.0              # вишкіл цього дня: трохи краще чи гірше
var duty := ""                # завдання від задуму битви (battle_plan.gd)
var late := 0.0                # підкріплення: на якій секунді приходить (battle_late.gd)
var duty_foe
var duty_id := -1              # чиє місце заступає (plug)
var rally_to := Vector2.ZERO    # куди відходить, коли бій програється (battle_grand.gd)
var merge_to                    # до кого йдемо, щоб злитись (battle_merge.gd)
var merged := false
var eng_last := -99.0           # коли востаннє торкались ворога: мить без дотику — ще не вихід із бою
var duty_t := -99.0
var rested := false             # уже відходили віддихатись
var doctrine := ""              # ключ у data/doctrines.json
var perks = null                # обрані перки; null — загін без доктрини, уміє все, як у старих битвах
var counter := false            # контрмарш увімкнено
var counter_hand := false       # гравець перемкнув його сам
var forlorn := false            # пропащу ватагу вже вислано
var culture := {}              # риси капітанів і музики (_staff у formations.json)
var staff_disc := 0.0
var staff_rec := 1.0
var staff_load := 1.0
var staff_gallop := 0.0
var sang := false              # псалом уже співали
var speed_k := 1.0              # крок і втома від перків
var tire_k := 1.0
var disc_perk := 0.0            # дисципліна від перків
var own_work := false           # укриття від перка: не з запасу сторони
var lost := false               # це вона: у стрій не вертається
var flee := Vector2.ZERO        # куди тікають (battle_mood)
var dread: Array = []           # страх, що ще не дійшов: [коли, скільки]
var reform_t := 0.0             # до цього часу лаштуються після втечі, а не йдуть у бій (battle_ai._ai_reform)
var colors: Array = []           # прапороносці: великий загін має 2–3 прапори
var colors_won := 0             # скільки ворожих прапорів узяли
var tongue := ""               # мова відгуків: es, de, fr… Порожньо — за родом і військом (scripts/view/voices.gd)
var pic := ""                  # своя картинка на картку: ui/cards/<pic>.png (ключ "pic" у battles.json)
var gather_t := 0.0             # збираються після бою (battle_steady)
var regroup_t := 0.0
var fought := false
var balk := false               # духу на атаку нема: стоять
var formed_k := 1.0             # наскільки зімкненим був останній чардж
var own_n := 0                  # скільки впало від своїх куль за останні секунди
var own_t := -99.0
var joy := 0.0                  # ворог побіг: ще стільки секунд радіють
var losses := {}                # причина → скільки впало
var kills := 0


## Чи вчили цього загін. Без доктрини — вміють усе.
func knows(p: String) -> bool:
	return perks == null or p in perks


## Шикування для кнопок і клавіш: ті, що їх вмикає перк, мають власну кнопку.
func menu_modes() -> Array:
	return def["modes"].keys().filter(func(m): return perks == null or not m in perks)


## Множник від дисципліни: 1 для звичайного вишколу 0,6. k — наскільки вона тут важить.
func drill(k: float) -> float:
	return maxf(0.35, 1.0 + (disc + staff_disc - 0.6) * k)


func disc_name() -> String:
	return "розхлябані" if disc < 0.42 else ("посередня" if disc < 0.56 else ("добра" if disc < 0.7 else ("висока" if disc < 0.84 else "зразкова")))


func setup(i: int, s: int, spec: Dictionary, d: Dictionary) -> void:
	id = i
	side = s
	unit = spec["type"]
	type = str(d.get("kin", unit))
	def = d.duplicate()
	for k in ["color", "flag"]:
		if spec.has(k):
			def[k] = spec[k]
	name = spec.get("name", d["name"])
	if spec.has("name"):
		def["short"] = name.left(3).to_upper()
	stance = spec.get("stance", "advance")
	late = float(spec.get("later", 0.0))
	c = Vector2(float(spec["x"]), float(spec["y"]) * (1.0 if s == 0 else -1.0))
	face = Vector2(0, -1.0 if s == 0 else 1.0).rotated(deg_to_rad(float(spec.get("turn", 0.0))))      # хто на марші, той стоїть боком до ворога
	dest = c
	morale0 = float(spec.get("morale", d["morale"]))
	xp = int(spec.get("xp", 1))
	is_gen = type == "general"
	disc = clampf(float(spec.get("disc", d.get("disc", 0.6))) + 0.08 * (xp - 1), 0.1, 1.0)
	pike_school = str(spec.get("pikes", d.get("pikes", "")))
	if not spec.has("morale") or xp != 1:
		morale0 += 6.0 * (xp - 1)
	quality = Dice.r.randf_range(0.9, 1.1) * (1.0 + 0.05 * (xp - 1))
	morale = morale0
	for bd in d["blocks"]:
		var b := Block.new()
		b.setup(self, bd)
		blocks.append(b)
		n0 += b.n0
	orig = blocks.duplicate()
	set_mode(spec.get("mode", d.get("mode", "battle")))
	for b in blocks:
		b.snap()


## lock — формація в сутичці: хто вже рубається, лишається на місці, переходять тільки вільні частини.
func set_mode(m: String, lock := false, turned := false) -> void:
	if not def["modes"].has(m):
		return
	var same: bool = mode == m       # лише підрівнялись: що частини вирішили, те й роблять
	mode = m
	var at: Dictionary = def["modes"][m]["at"]
	if lock:
		stale = true
	else:
		_trade_places(at)
	var front := _front()
	var deep := {}
	for b in blocks:
		if lock and b.contact:
			continue
		deep[b] = b.hd
		b.set_layout(at[b.id], shape(), false)
		if not same:
			b.react = ""
			b.foe = null
			b.flank = 0.0
		b.fire_t = maxf(b.fire_t, 2.0)
	pivot = pivot_at(shape())
	for b in blocks:
		if lock and b.contact:
			b.off = Vector2((b.c - c).dot(right()), (b.c - c).dot(face))
		else:
			b.off -= pivot
	# перша шеренга лишається на місці: глибшає й тоншає стрій за її спиною
	# і на марші теж: інакше частини стрибають уперед, а центр тягне їх назад
	if not turned and not lock and not is_guns() and blocks.any(func(b): return b.placed):
		var d := face * (front - _front())
		if d.length() < 12.0:
			c += d
			c_was = c
			if order != "move":
				dest += d
	for b in blocks:
		if not deep.has(b) or not b.placed:
			continue
		# кіннота перестроюється на ходу; у вулицях і обходах теж ніхто не муштрується
		if is_guns() or is_cav() and (same or order in ["move", "attack"]) or not route.is_empty():
			b.reslot()
			continue
		if not turned:
			b.c += face * (float(deep[b]) - b.hd)
		elif b.react == "" and not engaged and not is_cav():
			var to: Vector2 = c + right() * b.off.x + face * b.off.y
			if calm and b != core() and b.role in ["shot", "musket", "sword", "halberd"] and not b.loose and b.c.distance_to(to) > 6.0 and Evolution.straight(b, core(), to):
				b.face = face
				b.c = to
				b.go = to
				Evolution.cross(b, core())
				continue
			_quarter(b)
		Evolution.plan(b)
	refresh_radius()


## Де перший ряд найпереднішої частини, м від центру.
func _front() -> float:
	var y := -INF
	for b in blocks:
		if b.n > 0:
			y = maxf(y, b.off.y + b.hd)
	return y if y > -INF else 0.0



## Однакові частини міняються місцями в шикуванні, якщо так ближче: лівий рукав не побіжить праворуч навколо пік.
func _trade_places(at: Dictionary) -> void:
	var w := shape()
	for r in ["pike", "shot", "musket"]:
		var g: Array = blocks.filter(func(b): return b.role == r and b.n > 0 and b.placed)
		if g.size() < 2 or g.size() > 4:
			continue
		var ids: Array = g.map(func(b): return b.id)
		var best: Array = ids
		var cost := INF
		for p in _perms(ids):
			var s := 0.0
			for i in g.size():
				var a: Dictionary = at[p[i]]
				var o := Vector2(float(a["x"]) * w, float(a["y"]) / w) - pivot
				s += g[i].c.distance_squared_to(c + right() * o.x + face * o.y)
			if s < cost - 0.5:
				cost = s
				best = p
		for i in g.size():
			g[i].id = best[i]


static func _perms(a: Array) -> Array:
	if a.size() < 2:
		return [a]
	var out: Array = []
	for i in a.size():
		var rest := a.duplicate()
		rest.remove_at(i)
		for p in _perms(rest):
			out.append([a[i]] + p)
	return out


## Поворот на місці, як у Total War: формація не описує дуги, а кожен повертається й стає на найближче місце.
func reface(dir: Vector2) -> void:
	face = dir.normalized()
	for b in blocks:
		if b.react == "" and (engaged or is_cav() or is_guns()):
			b.face = face
	set_mode(mode, false, true)
	for b in blocks:
		b.fire_t = minf(b.fire_t, 2.5)


## Поворот, як на муштрі: «праворуч!» — кожен повертається на місці на чверть, пів чи три чверті кола, і стрій лишається строєм;
## решту кута частина доходить плечем (battle._move). Рукав їде довкола пік по дузі, тож свій кут він здебільша набирає дорогою.
func _quarter(b) -> void:
	var was: Vector2 = b.c - c
	var to: Vector2 = right() * b.off.x + face * b.off.y
	var arc: float = was.angle_to(to) if was.length() > 6.0 and to.length() > 6.0 else 0.0
	b.face = b.face.rotated(roundf((b.face.angle_to(face) - arc) / (PI / 2.0)) * PI / 2.0).normalized()


## Чи ще довертаються плечем після повороту.
func wheeling() -> bool:
	var b = core()          # рукави доганяють на ходу, чекати варто лише основу
	return not is_cav() and b.n > 0 and b.react == "" and absf(b.face.angle_to(face)) > 0.12


## Наскільки найдальша частина відстала від свого місця, м.
func lag() -> float:
	var m := 0.0
	for b in blocks:
		if b.n > 0 and b.react == "" and not b.tow:      # рукави, що наздоганяють піки, атаки не гальмують
			m = maxf(m, b.c.distance_to(c + right() * b.off.x + face * b.off.y))
	return m


## Коли частини йдуть чи вертаються, центр переїжджає до середини решти, а люди лишаються, де стояли.
func recenter() -> void:
	var old := pivot
	set_mode(mode, false, true)
	var d := right() * (pivot.x - old.x) + face * (pivot.y - old.y)
	c += d
	if order == "move":
		dest += d


## Середина частин, що лишились у строю (у повній формації — нуль).
func pivot_at(w: float) -> Vector2:
	if blocks.size() >= orig.size() or blocks.is_empty():
		return Vector2.ZERO
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for r in _raw_rects(w):
		lo = lo.min(r[0] - Vector2(r[1], r[2]))
		hi = hi.max(r[0] + Vector2(r[1], r[2]))
	return (lo + hi) / 2.0 if lo.x < INF else Vector2.ZERO


func refresh_radius() -> void:
	radius = 8.0
	body = 8.0
	half = 4.0
	for b in blocks:
		var screen: bool = b.gap > 1.0 and blocks.size() > 1      # розсип попереду — не стіна: обходити треба квадрат, а не його
		if b.react != "post" and not screen:
			half = maxf(half, absf(b.off.x) + b.hw)
		var r: float = b.off.length() + Vector2(b.hw, b.hd).length()
		radius = maxf(radius, r)
		if b.react != "post" and not screen:
			body = maxf(body, r)


## Чи форма стала. Лише їжак: йому треба бути квадратом, щоб щетинитись на всі боки. Решту тягнуть мишею, як хочуть.
func rigid() -> bool:
	for a in md()["at"].values():
		if a.get("allround", false):
			return true
	return false


func shape() -> float:
	return 1.0 if rigid() else wide


## Межі ширини. Один загін — від глибокої колони (удвічі глибша, ніж ширша) до тонкої лінії; складна формація — доки в кожної частини лишається хоч два ряди.
func wide_limits() -> Vector2:
	if rigid():
		return Vector2.ONE
	var at: Dictionary = md()["at"]
	if blocks.any(func(b): return not at[b.id].has("cols")):
		return Vector2(0.55, 1.9)
	if blocks.size() > 1:
		var top := 2.6
		for b in blocks:
			if b.n > 12:
				top = minf(top, maxf(1.2, b.n / 2.0 / float(at[b.id]["cols"])))
		return Vector2(clampf(_deep(blocks[0]) / float(at[blocks[0].id]["cols"]), 0.5, 1.0), top)
	var col := float(at[blocks[0].id]["cols"])
	var m := maxf(1.0, blocks[0].n)
	if is_guns():
		return Vector2(m / 8.0 / col, m / col)
	return Vector2(minf(1.0, _deep(blocks[0]) / col), maxf(1.0, m / (1.0 if is_cav() else 2.0) / col))      # кіннота стає й в одну шеренгу: так билися жандарми


## Скільки людей в ряд у найглибшій колоні: удвічі глибша, ніж широка.
func _deep(b) -> float:
	return maxf(4.0, sqrt(b.n * 0.45))


## Місця частин за ширини w: [зсув, пів ширини, пів глибини] — для примари й для розрахунку ширини.
func rects(w: float) -> Array:
	var p := pivot_at(w)
	var out := _raw_rects(w)
	for r in out:
		r[0] -= p
	return out


func _raw_rects(w: float) -> Array:
	if rigid():
		w = 1.0
	var out: Array = []
	for b in blocks:
		if b.n == 0:
			continue
		var a: Dictionary = md()["at"][b.id]
		if not a.has("cols"):
			var o := Vector2(float(a["x"]) * w, float(a["y"]) / w)
			if a.has("hollow"):
				var q: Array = b.hollow_at(int(round(float(a["hollow"]) / b.SPACING[b.role])), w)
				out.append([o, q[3] * b.sp / 2.0, q[4] * b.sp / 2.0])
			else:
				var q: Array = b.wedge_at(w)
				out.append([o, q[1] * b.sp / 2.0 * 0.7, q[2] * b.spy / 2.0])
			continue
		var cl := clampi(int(round(float(a["cols"]) * w)), 1, b.n)
		var g := float(a.get("gap", 1.0))
		out.append([Vector2(float(a["x"]) * w, float(a["y"]) / w), cl * b.sp / b.gap * g / 2.0, ceili(float(b.n) / cl) * b.spy / b.gap * g / 2.0])
	return out


## Місце кожного бійця відносно центру формації за ширини w (для крапок на землі).
func spots(w: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if rigid():
		w = 1.0
	var pv := pivot_at(w)
	for b in blocks:
		if b.n == 0:
			continue
		var a: Dictionary = md()["at"][b.id]
		if not a.has("cols"):
			var o2 := Vector2(float(a["x"]) * w, float(a["y"]) / w) - pv
			for q in (b.hollow_at(int(round(float(a["hollow"]) / b.SPACING[b.role])), w)[0] if a.has("hollow") else b.wedge_at(w)[0]):
				out.append(o2 + q)
			continue
		var cl := clampi(int(round(float(a["cols"]) * w)), 1, b.n)
		var rk := ceili(float(b.n) / cl)
		var g := float(a.get("gap", 1.0))
		var o := Vector2(float(a["x"]) * w, float(a["y"]) / w) - pv
		for i in int(b.n):
			var r: int = i / cl
			var row: int = mini(cl, b.n - r * cl)
			out.append(o + Vector2((i % cl - (row - 1) / 2.0) * b.sp, ((rk - 1) / 2.0 - r) * b.spy) / b.gap * g + b.astray(i, r, g))
	return out


## Скільки людей у ряд і скільки рядів у головної частини за ширини w.
func grid(w: float) -> Vector2i:
	var b = blocks[0]
	var a: Dictionary = md()["at"][b.id]
	if a.has("cols"):
		var cl := clampi(roundi(float(a["cols"]) * (1.0 if rigid() else w)), 1, maxi(1, b.n))
		return Vector2i(cl, ceili(float(b.n) / cl))
	var q: Array = b.hollow_at(roundi(float(a["hollow"]) / b.SPACING[b.role]), 1.0 if rigid() else w) if a.has("hollow") else b.wedge_at(w)
	return Vector2i(q[3], q[4]) if a.has("hollow") else Vector2i(q[1], q[2])


func width(w: float) -> float:
	var m := 1.0
	for r in rects(w):
		m = maxf(m, absf(r[0].x) + r[1])
	return m * 2.0


func set_wide(w: float) -> void:
	var lim := wide_limits()
	w = clampf(w, lim.x, lim.y)
	if rigid() or absf(w - wide) < 0.02:
		return
	wide = w
	set_mode(mode)


## Скільки рядів углиб у головної частини.
func ranks() -> int:
	return ceili(float(blocks[0].n) / maxf(1.0, blocks[0].cols))


## Яка частка вже стала на нові місця; −1 — ніхто не перешиковується.
func evolving() -> float:
	var left := 0
	var all := 0
	for b in blocks:
		if b.ev_left > 0:
			left += b.ev_left
			all += b.ev_n
	return -1.0 if left <= all * 0.05 else clampf(1.0 - float(left) / all, 0.0, 0.99)


func md() -> Dictionary:
	return def["modes"][mode]


## Чи схована ця частина всередині зімкненого шикування. "out" — хто лишається зовні й діє, як завжди (стрільці швейцарців).
func shut(b) -> bool:
	return md().get("closed", false) and not b.id in md().get("out", [])


func men() -> int:
	var s := 0
	for b in blocks:
		s += b.n
	return s


func active() -> bool:
	return not routed and not gone


func role() -> String:
	return blocks[0].role


func is_cav() -> bool:
	return blocks[0].role == "cav"


## Хто виходить із бою, просто повернувшись і побігши: коні та самі стрільці. Стрій із піками задкує лицем до ворога.
func nimble() -> bool:
	return is_cav() or not is_guns() and blocks.all(func(b): return b.n == 0 or b.is_shooter())


func is_guns() -> bool:
	return blocks.size() == 1 and blocks[0].role in ["gun", "lightgun"]


func right() -> Vector2:
	return Vector2(-face.y, face.x)


## Вершники, що зараз воюють караколлю: стріляють із місця, поки є заряди.
func caracoles() -> bool:
	return blocks[0].pistol and blocks[0].ammo > 0 and md()["fire"] == "caracole"


## Легкі вершники без лат відскакують учвал: жандармові їх не наздогнати.
func flies() -> bool:
	return evading and blocks[0].carbine


## Рід військ, що веде рукопашну: піки, а де їх нема — мечі чи алебарди. Порожньо — самі стрільці чи гармати.
func core_role() -> String:
	for r in ["pike", "cav", "halberd", "sword"]:
		for b in blocks:
			if b.role == r and b.n > 0:
				return r
	return ""


## Головна частина основи: на неї рівняється атака.
func core():
	var r := core_role()
	for b in blocks:
		if b.role == r and b.n > 0:
			return b
	return blocks[0]


## Набоїв на стрільця: у середньому; −1 — тут ніхто не стріляє.
func ammo_left() -> int:
	var s := 0
	var m := 0
	for b in blocks:
		if b.n > 0 and (b.is_shooter() or b.pistol) and (b.role != "lightgun" or blocks.size() == 1):
			s += b.ammo * b.n
			m += b.n
	return -1 if m == 0 else ceili(float(s) / m)


func has_shot() -> bool:
	for b in blocks:
		if b.role in ["shot", "musket"] and b.n > 0 and b.ammo > 0:
			return true
	return false


## Згуртованість: чи лишаються разом. Середня по частинах, зважена людьми.
func bond() -> float:
	var s := 0.0
	var m := 0
	for b in blocks:
		s += b.coh * b.n
		m += b.n
	return s / maxf(1.0, m)


## Те саме відносно стелі: 1 — як на параді. Це число й показуємо.
func bond_share() -> float:
	var s := 0.0
	for b in blocks:
		s += b.coh0 * b.n
	return clampf(bond() * men() / s, 0.0, 1.0) if s > 0.0 else 1.0


## Одним числом, як у Total War: слабша з двох ланок. Загін ламається або через дух, або через згуртованість.
func resolve_share() -> float:
	return minf(spirit_share(), bond_share())


func resolve_note() -> String:
	return bond_note() if bond_share() < spirit_share() and bond_share() < 0.5 else spirit_note()


func colors_left() -> int:
	return colors.reduce(func(a, s): return a + (1 if s.flag_s != 2 else 0), 0)


func spirit_share() -> float:
	return clampf(morale / maxf(1.0, morale0), 0.0, 1.0)


## Дух падає лише тут, із причиною: гравець має бачити, чому загін хитається.
func unnerve(k: float, why: String) -> void:
	morale -= k
	woe[why] = float(woe.get(why, 0.0)) + k


const WOES := {
	"shot": "втрати від куль", "cannon": "втрати від ядер", "melee": "втрати в рукопашній", "own": "стріляють свої", "pikes": "напоролись на піки",
	"charge": "удар кінноти", "rear": "удар у тил", "flank": "б'ють у бік", "loose": "стрій розладнано", "tired": "втома", "leaving": "відходять під ударами",
	"captain": "упав капітан", "flag": "упав прапор", "taken": "ворог узяв прапор", "general": "нема полководця", "rout": "поруч утекли свої",
	"powder": "вибухнув порох", "scatter": "стрільці розбіглись", "caught": "застали за перешикуванням", "breach": "стрій прорвано",
	"ambush": "засідка", "horn": "ріг швейцарців", "breached": "мур упав", "fresh": "до ворога надійшли свіжі сили",
}

## Одна-дві найважчі причини за останні чверть хвилини; дух не падав — порожньо.
func woes() -> String:
	var ks: Array = woe.keys().filter(func(k): return woe[k] > morale0 * 0.02)
	ks.sort_custom(func(a, b): return woe[a] > woe[b])
	if ks.size() > 1 and woe[ks[1]] < woe[ks[0]] * 0.35:
		ks.resize(1)
	return ", ".join(ks.slice(0, 2).map(func(k): return WOES[k]))


## Що означає теперішній дух і теперішня згуртованість — людською мовою, для підказок.
func spirit_note() -> String:
	var v := spirit_share()
	if routed:
		return "утекли з поля."
	if balk:
		return "в атаку не йдуть, доки не віддихаються; боронитись можуть."
	return "рвуться в бій." if v > 0.75 else ("битись готові." if v > 0.5 else ("вагаються: ще трохи, і в атаку не підуть." if v > 0.36 else "от-от побіжать."))


func bond_note() -> String:
	if blocks.any(func(b): return b.scat > 0.0):
		return "розсипались! Біжать до своїх і зараз зберуться."
	var v := bond_share()
	var soft: bool = blocks.any(func(b): return b.n > 0 and b.role in ["shot", "musket", "sword"])
	if v > 0.7:
		var weak: bool = blocks.all(func(b): return b.role in ["shot", "musket"])
		return "тримаються разом, але самі в полі чарджу не витримають." if weak else "тримаються плече до плеча."
	if v > 0.35:
		return "стрій хитається" + (", а кіннота може його розсипати." if soft else ", після ударів оговтуються довше.")
	return "майже нарізно" + (": від кінноти розбіжаться." if soft else ": прорвати їх легко.")


## Лад формації: середній по частинах, зважений людьми.
func cohesion() -> float:
	var s := 0.0
	var m := 0
	for b in blocks:
		s += b.order * b.n
		m += b.n
	return s / maxf(1.0, m)


func ranged_frac() -> float:
	var s := 0
	for b in blocks:
		if b.role in ["shot", "musket"]:
			s += b.n
	return float(s) / maxf(1.0, men())


func has_mode(m: String) -> bool:
	return def["modes"].has(m)


func state_label() -> String:
	if merged:
		return "злились"
	if merge_to != null:
		return "сходяться"
	if gone:
		return "утекли" if saved == 0 else "вийшли з бою"
	if routed:
		return "тікають!"
	if shaky:
		return "хитаються!"
	var ev := evolving()
	if ev >= 0.0:
		return "стають %d%%" % int(ev * 100.0)
	if blocks.any(func(b): return b.scat > 0.0):
		return "розсипались!"
	if balk:
		return "не йдуть!"
	if breaking:
		return "відриваються"
	if not halted.is_empty() and not engaged:
		return "проти коней"
	if serry_on and not engaged and blocks.any(func(b): return b.role == "pike" and b.serr > 0.02 and b.serr < 0.95):
		return "змикаються"
	if order == "give":
		return "відступають"
	if leaving and not engaged:
		return "виходять"
	if gallop:
		return "чардж!"
	if engaged:
		return "рукопашна"
	if evading:
		return "відходять"
	if is_guns() and gun_note != "" and pack < 1.0:
		return gun_note
	if gather_t > 0.0:
		return "збираються"
	match order:
		"move": return "марш"
		"attack": return "атака" if close_in else "наступ"
		"hold": return "стоять"
	return "чекають"
