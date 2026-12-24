extends RefCounted
## Частина формації: піки, рукав стрільців, мечники, гармати чи кіннота.
## Тримає справжні позиції бійців у щільних масивах. Лад (order) рахується з того, наскільки
## бійці відхилились від своїх місць, тому повороти, рів і втрати псують стрій самі собою.

const SPACING := {"pike": 1.05, "shot": 1.15, "musket": 1.15, "sword": 1.1, "halberd": 1.1, "cav": 2.1, "gun": 1.9, "lightgun": 1.4}
const Dice := preload("res://scripts/sim/dice.gd")
const Shared := preload("res://scripts/sim/men_shared.gd")
const DT := 0.05
const CODE := {"pike": 0, "shot": 1, "musket": 2, "sword": 3, "halberd": 4, "cav": 5, "gun": 6, "lightgun": 7}
const STRIDE := 16        # чисел на бійця в буфері MultiMesh: матриця 12 + custom 4

var f                      # формація-власник
var id := ""
var role := "pike"
var n0 := 0
var n := 0
var sp := 1.05
var c := Vector2.ZERO      # справжній центр частини
var drift := Vector2.ZERO  # швидкість самої частини
var off := Vector2.ZERO    # місце у формації: x праворуч, y вперед
var face := Vector2(0, -1)  # зазвичай як у формації; частина, що діє сама, дивиться на свого ворога
var aim := Vector2.ZERO     # куди цілимось; нуль — ніде
var react := ""            # "", melee, shelter, post — див. battle_react.gd
var post_t := 0.0
var post := Vector2.ZERO   # рубіж вогню: де стали стрільці, поки піки йдуть далі
var guns: Array = []       # гармати: куди дивляться, скільки ще заряджати (battle_guns)
var foe                    # ворожа частина (melee) або кіннота (shelter)
var flank := 0.0           # з якого боку ворога заходимо
var layout := {}           # опис із formations.json → modes → at
var allround := false
var cols := 1
var hw := 1.0              # пів ширини
var hd := 1.0              # пів глибини

var pos := PackedVector2Array()
var prev := PackedVector2Array()
var vel := PackedVector2Array()        # швидкість кожного: інерція й поштовхи
var cd := PackedFloat32Array()         # за скільки боєць ударить знову
var st := PackedVector4Array()         # пам'ять тіла: куди дивиться, фаза кроку, стійка 0…1, швидкість повороту
var pp := PackedVector2Array()         # де був два тики тому: з трьох точок картинка малює плавну криву
var gait := 0.0                        # спільний крок строю
var pk := PackedByteArray()            # стан бійця: 0 звичайний, 3–4 довів удар, 5 відбив, 6 здригнувся, 7 збитий, 8 кінь дибки, 9 вагається, 10 тікає сам, 11 поранений на коліні, 12 підпирає передніх, 13 тріумфує, 14 погнався за втікачами, 15 пригнувся від куль
var mo := PackedByteArray()            # яким ударом замахнувся: 0 згори, 1 навідліг, 2 укол, 3 зворотний, 4 добиває
var rx := PackedByteArray()            # на який удар відповідає (+8 — не встиг): пара грає одну сцену
var luck := PackedFloat32Array()       # жереб удару кинуто ще на замаху, тож супротивник знає, чи встигне
var pt := PackedFloat32Array()         # скільки цей стан іще триває
var uid := PackedInt32Array()          # незмінний номер бійця на весь бій
var duel := PackedInt32Array()         # номер супротивника в поєдинку або −1
var hot := PackedByteArray()           # 1 — бачить ворога поруч
var seeds := PackedFloat32Array()
var slots := PackedVector2Array()
var slot_ang := PackedFloat32Array()     # куди дивиться боєць відносно формації
var slot_dep := PackedFloat32Array()     # котрий він від краю (0 — перший)
var buf := PackedFloat32Array()
var _slots_n := 0
var turn := 0              # котрий ряд стріляє наступним
var staff := ""            # captain, music: частина з однієї людини при host (battle_staff.gd)
var host                   # чий він
var look := ""             # яку фігуру малювати
var flag_s := 0                 # прапор цього прапороносця: 0 несуть, 1 лежить у flag_p, 2 захопив ворог (battle_staff)
var flag_p := Vector2.ZERO
var crew := {}             # captain, music → їхні частини
var load_k := 1.0          # перезарядка від перків: більше — довше
var edge := 1.0            # удар по піках від перків
var spent := 0.0           # яку частку набою вже вистріляно (стріляють не всі ряди)
var rot_t := -99.0         # коли востаннє мінялись рядами
var turn_back := false     # ряд відстрілявся, зараз піде назад
var was_hit := false       # на минулій думці вже рубались
var seen: Array = []       # ворожі частини, до яких дістає хоч хтось
var placed := false        # уже на полі: перешиковуючись, люди йдуть, а не з'являються
var was_near := false
# яким порядком стріляють: 0 — контрмарш чи ніяк, 1 — вистрілив і став на коліно заряджати (Бікокка, 1522), 2 — три ряди разом: перший на коліні, другий пригнувся
var drill_m := 0
var drill_n := 0           # скільки рядів уже відстрілялись і стоять на коліні
var mark                    # частина ворожого строю, в яку гравець указав стріляти саме цій частині; у строю лишається (battle_fire.mark_foe)
var blade := false         # стрільці взялись за мечі
var blade_t := 0.0
var mind_t := -99.0        # коли й за якого наказу частина востаннє щось вирішила сама
var mind_order := ""
var react_t := 0.0         # скільки ще триматися останнього рішення (battle_react)

var dev := 0.0             # середнє відхилення від місця, м
var shake := 0.0           # струс від тиску, ядер, залпів
var order := 1.0
var near := false          # ворог поруч: бійці думають самі (tick_fight)
var gbase := 0             # де починаються наші бійці у спільних масивах бою
var gid := 0
var mean := Vector2.ZERO
var march := 0.0           # скільки вже йдемо: наказ доходить до задніх не вмить
var bulge := PackedFloat32Array()      # тиск крізь ряди: на скільки метрів вигнувся стрій у кожній смузі (men.cpp)
var press := -0.1          # −0.1 натиск … 1.1 передих: лінії розійшлись на кілька кроків
var press_goal := 0        # 1 — усі, з ким б'ємось, теж перевели подих
var fear := 0.0            # 0 — спокійні, 1 — от-от побіжать
var rout_e := 0.0          # скільки вже тікають
var bid := 0               # номер частини на весь бій
var gone_n := 0            # скільки зараз тікає поодинці
var rag := 0.0             # наскільки на бігу рветься лінія, м
# наслідки кроку, які потім застосовує головний потік: кого (індекс у спільних масивах; < 0 — сам себе) і поштовх
var hit_who := PackedInt32Array()
var hit_v := PackedVector3Array()
var shove_who := PackedInt32Array()
var shove_v := PackedVector2Array()
var strikes := PackedInt32Array()  # удари по чотири числа: кого, бік (0 лице, 1 фланг, 2 спина), чи в поєдинку, хто бив
var ask_me := PackedInt32Array()   # виклики на поєдинок
var ask_he := PackedInt32Array()
# завдання для потоку: готує battle_men перед кроком
var sh: Shared
var j_role := 0
var j_side := 0
var j_speed := 1.0
var j_routed := false
var j_charge := false
var j_aim_gid := -1        # частина, яку наказано бити
var j_lane := 0            # контрмарш: 1 — піші йдуть між шеренгами, 2 — вершники об'їздять колону
var j_flee: bool = false          # відбігають: обличчям туди, куди біжать
var j_back: bool = false          # задкують, не повертаючись спиною
var loose: bool = false            # перебігають на нове місце врозсип, кожен сам
var loose_t: float = 0.0
var go := Vector2.ZERO             # де частина має стати
var go_v := Vector2.ZERO           # і як швидко це місце рухається
var j_walls := PackedFloat32Array()   # квадрати пік, які оббігають: x, y, лице x, y, пів ширини, пів глибини
var j_crowd: bool = false         # тісно: бійці розминаються (лише в модулі C++)
var j_away := Vector2(0, 1)       # куди тікають
var j_panic := Vector2.ZERO       # звідки пішла паніка
var j_chase := Vector2.ZERO       # за ким погнались запальні
var bow := 0.0                    # вигин строю в тиску: центр уперед чи назад, м
var bow_to := 0.0
var dent := 0.0                   # де строй рветься: глибина, м (− западає), і місце вздовж фронту −1…1
var dent_x := 0.0
var dent_to := 0.0
var breach_t := -99.0
var coh := 0.0                    # згуртованість: теперішня й стеля (battle_steady)
var coh0 := 0.0
var scat := 0.0                   # розсипались: ще стільки секунд біжать кожен сам
var scat_n := 0
var j_mass := 1.0                 # вага вершника в ударі (зімкнений чардж важчий)
var heave_t := 9.0                # поштовх, що котиться крізь ряди: скільки вже триває
var heave_a := 0.0                # і який: + ззаду наперед, − спереду назад
var heave_n := 0.0
var wave := 0.0                   # хвиля шеренги на марші, м
var wave_ph := 0.0
var stretch := 0.0                # наскільки задні відстають, м на ряд
var chasers := 0
var chase                         # чия це здобич
var dressing := false             # підтягуються після розтягу
var j_ditch := false
var j_da := Vector2.ZERO
var j_dab := Vector2.ZERO
var j_dw := 0.0
var wide := 1.0            # розтягнення строю вшир (глибина — навпаки)
var rng := RandomNumberGenerator.new()
var kill_p: float = 0.0    # шанс останнього удару цієї частини в поєдинку
var j_rocks: bool = false
var j_has_foe: bool = false    # з ким зчепились: туди завертають ті, проти кого нікого нема
var j_foe := Vector2.ZERO
var j_foe_pike: bool = false
var j_foe_face := Vector2(0, 1)
var j_foe_half := Vector2.ONE   # пів ширини, пів глибини
var j_fury: bool = false       # щойно врізались: коні ще несуть розгін
var lock_t := 0.0          # скільки піки вже впираються в піки
var contact := false
var front_contact := false
var style := {}            # школа піки: _pikes у formations.json
var brace := 0.0           # проти кінноти: піки вперті в землю
var carry := 0.0           # похід: піки на плечі
var j_tip: float = 4.6     # скільки піки стирчить уперед: на цю лінію й налітають коні
var j_reach: float = 1.0   # на скільки далі чи ближче дістає піка: залежить від хвату
var lowered := 0.0         # піки: 0 — вгору, 1 — опущені
var fire_t := 0.0
var ammo := 0
var ammo0 := 0
var pistol := false        # вершники з пістолями: вміють караколь
var last_fire := -99.0
var target                 # частина, по якій стріляємо
var target_t := 0.0
var in_ditch := false


func setup(owner, d: Dictionary) -> void:
	f = owner
	id = d["id"]
	role = d["role"]
	n0 = int(d["n"])
	n = n0
	pistol = bool(d.get("pistol", false))
	sp = SPACING[role]
	pos.resize(n)
	prev.resize(n)
	seeds.resize(n)
	vel.resize(n)
	cd.resize(n)
	hot.resize(n)
	pk.resize(n)
	st.resize(n)
	pp.resize(n)
	pt.resize(n)
	mo.resize(n)
	rx.resize(n)
	luck.resize(n)
	uid.resize(n)
	duel.resize(n)
	duel.fill(-1)
	rng.seed = Dice.r.randi()
	buf.resize(n * STRIDE)
	for i in n:
		seeds[i] = Dice.r.randf()


## Б'ється поєдинками: усі, крім пікінерів і гармашів.
func is_single() -> bool:
	return role in ["sword", "halberd", "shot", "musket", "cav"]


func cav_role() -> bool:
	return role == "cav"


func is_shooter() -> bool:
	return role in ["shot", "musket", "gun", "lightgun"]


func rank_count() -> int:
	return maxi(1, ceili(float(n) / cols))


func set_layout(d: Dictionary, w := 1.0) -> void:
	layout = d
	wide = w
	off = Vector2(float(d["x"]) * w, float(d["y"]) / w)
	allround = bool(d.get("allround", false))
	rebuild()
	if placed:
		reslot()


## Перерахувати місця бійців під теперішню чисельність.
func rebuild() -> void:
	_slots_n = n
	slots.resize(n)
	slot_ang.resize(n)
	slot_dep.resize(n)
	if n == 0:
		return
	if layout.has("hollow"):
		_slots_hollow(int(round(float(layout["hollow"]) / sp)))
	elif layout.has("wedge"):
		_slots_wedge()
	else:
		cols = clampi(int(round(float(layout["cols"]) * wide)), 1, n)
		var rk := ceili(float(n) / cols)
		for i in n:
			var r := i / cols
			var row := mini(cols, n - r * cols)
			slots[i] = Vector2((i % cols - (row - 1) / 2.0) * sp, ((rk - 1) / 2.0 - r) * sp)
			slot_dep[i] = r
			slot_ang[i] = 0.0
		hw = cols * sp / 2.0
		hd = rk * sp / 2.0


const CREW := [Vector2(-0.95, -0.3), Vector2(0.95, -0.3), Vector2(-1.15, -1.7), Vector2(1.15, -1.7), Vector2(-0.6, -3.1), Vector2(0.7, -3.0), Vector2(-1.7, 0.5), Vector2(1.9, -4.0)]

## Обслуга стоїть довкола своєї гармати й повертається разом із нею.
func crew_places() -> void:
	var g := guns.size()
	if g == 0 or slots.size() < n:
		return
	var base := face.angle()
	for i in n:
		var a: float = float(guns[i % g]["yaw"]) - base
		var q: Vector2 = CREW[(i / g) % CREW.size()]
		# у місці гармати: x — праворуч, y — вперед
		slots[i] = Vector2((i % g - (g - 1) / 2.0) * 8.0 + q.x * cos(a) - q.y * sin(a), 1.8 + q.x * sin(a) + q.y * cos(a))
		slot_ang[i] = a


## Квадрат із порожнечею k×k усередині: кільця ззовні досередини, крайні — перші.
func _slots_hollow(k: int) -> void:
	var s := k + 2
	while s * s - k * k < n:
		s += 2
	cols = s
	var i := 0
	var ring := 0
	while i < n and ring * 2 < s:
		var side := s - ring * 2
		var h := (side - 1) / 2.0
		for e in 4:
			for j in maxi(1, side - 1):
				if i >= n:
					break
				var a := j - h
				var p := Vector2(a, h)
				match e:
					1: p = Vector2(h, -a)
					2: p = Vector2(-a, -h)
					3: p = Vector2(-h, a)
				slots[i] = p * sp
				slot_dep[i] = ring if allround else (s - 1) / 2.0 - p.y
				slot_ang[i] = e * PI / 2.0 if allround else 0.0
				i += 1
		ring += 1
	hw = s * sp / 2.0
	hd = hw


func _slots_wedge() -> void:
	var i := 0
	var r := 0
	while i < n:
		var row := mini(2 + r * 3, n - i)
		for j in row:
			slots[i] = Vector2((j - (row - 1) / 2.0) * sp, -r * sp)
			slot_dep[i] = r
			slot_ang[i] = 0.0
			i += 1
		r += 1
	cols = 2 + (r - 1) * 3
	for j in n:
		slots[j].y += (r - 1) * sp / 2.0
	hw = cols * sp / 2.0 * 0.7
	hd = r * sp / 2.0


## Поставити всіх на місця одразу (розстановка).
func snap() -> void:
	face = f.face
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	c = f.c + rt * off.x + fw * off.y
	go = c
	loose = false
	for i in n:
		pos[i] = c + rt * slots[i].x + fw * slots[i].y
		prev[i] = pos[i]
		pp[i] = pos[i]
		st[i] = Vector4(fw.angle(), 0.0, 0.0, 0.0)
	placed = true


## Поставити на місце просто зараз, не питаючи формації (капітан, барабанщик).
func snap_here() -> void:
	var rt := Vector2(-face.y, face.x)
	for i in n:
		pos[i] = c + rt * slots[i].x + face * slots[i].y
		prev[i] = pos[i]
		pp[i] = pos[i]
		st[i] = Vector4(face.angle(), 0.0, 0.0, 0.0)
	placed = true


func depth() -> float:
	return float(n) / maxf(1.0, cols)


## Один боєць падає. Змикають ряди: з кожної шеренги позаду вперед ступає той, хто стояв у потилицю.
## Рухаються лише номери, більші за i, тож убитих за тик можна знімати з кінця.
func kill_at(i: int) -> Vector2:
	var p := pos[i]
	var last := n - 1
	if layout.has("cols"):
		var j := i
		while j + cols < n:
			_move_man(j + cols, j)
			# місце вбитого займають не вмить: наступний переступає, за ним іще один
			if pk[j] == 0 and hot[j] == 0:
				pk[j] = 9
				pt[j] = minf(0.9, 0.15 + 0.1 * (j / cols)) + seeds[j] * 0.3
			j += cols
		_move_man(last, j)
	else:
		_move_man(last, i)
	n -= 1
	if _slots_n - n > maxi(4, _slots_n / 20):
		rebuild()
		if not layout.has("cols"):
			reslot()
	return p


func _move_man(a: int, b: int) -> void:
	if a == b:
		return
	pos[b] = pos[a]
	prev[b] = prev[a]
	seeds[b] = seeds[a]
	vel[b] = vel[a]
	cd[b] = cd[a]
	hot[b] = hot[a]
	pk[b] = pk[a]
	st[b] = st[a]
	pp[b] = pp[a]
	pt[b] = pt[a]
	mo[b] = mo[a]
	rx[b] = rx[a]
	luck[b] = luck[a]
	uid[b] = uid[a]
	duel[b] = duel[a]


## Прийняти k людей із частини o.
func take(o, k: int) -> void:
	for q in k:
		var a: int = o.n - 1
		pos[n] = o.pos[a]
		prev[n] = o.prev[a]
		seeds[n] = o.seeds[a]
		vel[n] = o.vel[a]
		cd[n] = o.cd[a]
		hot[n] = 0
		pk[n] = 0
		pt[n] = 0.0
		mo[n] = 0
		rx[n] = 0
		luck[n] = 1.0
		st[n] = o.st[a]
		pp[n] = o.pp[a]
		uid[n] = o.uid[a]
		duel[n] = -1
		n += 1
		o.n -= 1
	rebuild()


## Хто в списку — у перші ряди; решта за ними, не міняючи порядку.
func lead(who: Dictionary) -> void:
	var ord := PackedInt32Array()
	for first: bool in [true, false]:
		for i in n:
			if who.has(uid[i]) == first:
				ord.append(i)
	_permute(ord)


## Переставити людей: на місце k стає той, хто був ord[k].
func _permute(ord: PackedInt32Array) -> void:
	var p := pos.duplicate()
	var q := prev.duplicate()
	var s := seeds.duplicate()
	var v := vel.duplicate()
	var c0 := cd.duplicate()
	var h := hot.duplicate()
	var k0 := pk.duplicate()
	var m0 := st.duplicate()
	var p2 := pp.duplicate()
	var t0 := pt.duplicate()
	var w0 := mo.duplicate()
	var r0 := rx.duplicate()
	var l0 := luck.duplicate()
	var u := uid.duplicate()
	var d := duel.duplicate()
	for k in ord.size():
		var o := ord[k]
		pos[k] = p[o]
		prev[k] = q[o]
		seeds[k] = s[o]
		vel[k] = v[o]
		cd[k] = c0[o]
		hot[k] = h[o]
		pk[k] = k0[o]
		st[k] = m0[o]
		pp[k] = p2[o]
		pt[k] = t0[o]
		mo[k] = w0[o]
		rx[k] = r0[o]
		luck[k] = l0[o]
		uid[k] = u[o]
		duel[k] = d[o]


## Роздати місця заново так, щоб кожен ішов найближчою дорогою й ніхто нікого не перетинав:
## шеренги набираємо спереду назад, у шерензі — зліва направо. Порожнистий квадрат — кільцями й за кутом.
func reslot() -> void:
	if n < 2:
		return
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	var mid := Vector2.ZERO
	for i in n:
		mid += pos[i]
	mid /= n
	var men: Array = []
	for i in n:
		var d := pos[i] - mid
		men.append([d.dot(rt), d.dot(fw), i])
	var ord := PackedInt32Array()
	ord.resize(n)
	if layout.has("hollow"):
		var sl: Array = []
		for i in n:
			sl.append([maxf(absf(slots[i].x), absf(slots[i].y)), slots[i].angle(), i])
		for m in men:
			var v := Vector2(m[0], m[1])
			m[0] = maxf(absf(v.x), absf(v.y))
			m[1] = v.angle()
		sl.sort_custom(func(a, b): return a[0] > b[0] + 0.01 or (absf(a[0] - b[0]) <= 0.01 and a[1] < b[1]))
		men.sort_custom(func(a, b): return a[0] > b[0])
		var i := 0
		while i < n:
			var k := i
			while k < n and absf(sl[k][0] - sl[i][0]) <= 0.01:
				k += 1
			var ring: Array = men.slice(i, k)
			ring.sort_custom(func(a, b): return a[1] < b[1])
			for q in ring.size():
				ord[sl[i + q][2]] = ring[q][2]
			i = k
	else:
		men.sort_custom(func(a, b): return a[1] > b[1])
		var i := 0
		while i < n:
			var k := i
			while k < n and absf(slots[k].y - slots[i].y) < 0.01:
				k += 1
			var row: Array = men.slice(i, k)
			row.sort_custom(func(a, b): return a[0] < b[0])
			for q in row.size():
				ord[i + q] = row[q][2]
			i = k
	_permute(ord)


## Контрмарш: перший ряд відстрілявся й іде назад перезаряджати, кожен — своїм проміжком.
func countermarch() -> void:
	var k := mini(cols, n)
	if k <= 0 or n <= k:
		return
	var ord := PackedInt32Array()
	for i in range(k, n):
		ord.append(i)
	# задні місця можуть лежати у двох неповних шеренгах: роздаємо їх за збігом у ряду
	var back: Array = range(n - k, n)
	back.sort_custom(func(a, b): return slots[a].x < slots[b].x)
	var at := {}
	for i in k:
		at[back[i]] = i
	for i in range(n - k, n):
		ord.append(at[i])
	_permute(ord)


## Поштовх довкола точки: ядро, кінь, вибух. Людей відкидає, і стрій розходиться сам собою.
func knock(p: Vector2, r: float, dir: Vector2, power: float) -> void:
	var r2 := r * r
	for i in n:
		var d := pos[i] - p
		var l2 := d.length_squared()
		if l2 < r2:
			var k := 1.0 - sqrt(l2) / r
			vel[i] += (dir + d.normalized() * 0.8) * power * k


## Боєць переходить у стан k (див. pk), якщо не зайнятий чимось важливішим.
func strike_pose(i: int, k: int, part := 1.0, how := -1) -> void:
	if i < 0 or i >= n or pk[i] >= 7 and pk[i] < 12 and (k < 7 or k == 12) or pk[i] == 10 or k == 12 and pk[i] != 0:
		return
	rx[i] = how if how >= 0 else Dice.r.randi() % 4
	pk[i] = k
	pt[i] = DUR[k] * part


## Робота потоку. Далі до кінця файлу — лише типізований код (див. men_shared.gd).
func run_job() -> void:
	if near:
		tick_fight()
	else:
		tick_men()


const DUR: Array[float] = [1.0, 1.0, 1.0, 0.25, 0.25, 0.5, 0.5, 1.9, 1.1, 1.0, 1.0, 1.5, 0.8, 2.2, 6.0, 1.1, 0.8]
const WIND: float = 0.35


func pose_code(k: int, left: float) -> float:
	var x: float = 1.0 - left / DUR[k]
	if k == 3 or k == 4:
		x = 0.58 + 0.42 * x
	return float(k) + clampf(x, 0.0, 0.97)


func on_body(p: Vector2) -> bool:
	return sh.bodies[clampi(int((p.y + 300.0) / 1.5), 0, 399) * 400 + clampi(int((p.x + 300.0) / 1.5), 0, 399)] > 0


## Записати бійця для картинки. Те саме, що emit у native/src/men.cpp.
func emit(i: int, p: Vector2, q: Vector2, want: float, act: float, beat: float, how: float) -> void:
	var m: Vector4 = st[i]
	var a0: float = m.x
	var w0: float = m.z
	var da: float = wrapf(want - m.x, -PI, PI)
	var tm: float = minf(0.17, 0.6 / maxf(1.0, p.distance_to(q) * 20.0)) if j_role == 5 else 0.34
	m.w += (clampf(da * 0.26, -tm, tm) - m.w) * 0.42
	if absf(da) < 0.03 and absf(m.w) < 0.02:
		m.w = 0.0
	m.x += m.w
	var d: Vector2 = q - p
	var dist: float = d.length()
	var sp: float = dist * 20.0
	var dph: float = TAU * dist / (1.2 + 0.35 * sp) if j_role == 5 else PI * dist / (0.45 + 0.15 * sp)
	if sp > 0.4 and d.x * cos(m.x) + d.y * sin(m.x) < -0.7 * dist:
		dph = -dph
	if sp < 0.5:
		dph += clampf(absf(m.w) * (0.5 if j_role == 5 else 1.3), 0.0, 0.35)
	if beat > -999.0 and sp > 1.0:
		dph += clampf(wrapf(beat + seeds[i] * 0.9 - slot_dep[i] * 0.12 - m.y, -PI, PI) * 0.05, -0.09, 0.09)
	m.y += dph
	if absf(m.y) > 200.0:
		m.y -= signf(m.y) * TAU * 30.0
	m.z += ((1.0 if act >= 1.9 else 0.0) - m.z) * 0.16
	st[i] = m
	var k: int = i * STRIDE
	buf[k] = p.x
	buf[k + 1] = pp[i].x
	buf[k + 2] = m.z
	buf[k + 3] = q.x
	buf[k + 4] = a0
	buf[k + 5] = how
	buf[k + 6] = m.y
	buf[k + 7] = dph
	buf[k + 8] = p.y
	buf[k + 9] = pp[i].y
	buf[k + 10] = w0
	buf[k + 11] = q.y
	buf[k + 12] = m.x
	buf[k + 13] = act
	buf[k + 14] = slot_dep[i]
	buf[k + 15] = seeds[i]
	pp[i] = p


## Кінь не їздить боком: він повертає туди, куди йде, і лише підступає на крок убік чи назад. Кут — у rein_a.
var rein_a: float = 0.0

func rein(i: int, u: Vector2, want: Vector2, l: float, going: float, arc: bool) -> Vector2:
	var f1: Vector2 = Vector2(cos(st[i].x), sin(st[i].x))
	var wl: float = want.length()
	var al: float = want.dot(f1) / maxf(wl, 0.01)
	var uf: float = u.dot(f1)
	var go: bool = wl > 1.5 and (l > 1.2 or going > 1.0 or (l > 0.5 and al > 0.3 and uf > 0.5))
	if go:
		rein_a = want.angle()
	var lat: Vector2 = (u - f1 * uf).limit_length(0.35 if go else 0.6)
	if go and al < 0.35:
		uf = clampf(uf, 1.3, 2.2) if arc and l > 2.0 else minf(uf, 1.6)
	return f1 * maxf(uf, -0.2 if go else -0.7) + lat


## Куди бігти просто зараз: до свого місця або до рогу квадрата пік, що стоїть на дорозі. Те саме, що detour у native/src/men.cpp.
func detour(p: Vector2, g: Vector2, s: float) -> Vector2:
	var out: Vector2 = g
	var bt: float = 2.0
	for q: int in range(0, j_walls.size() - 5, 6):
		var wc: Vector2 = Vector2(j_walls[q], j_walls[q + 1])
		var f1: Vector2 = Vector2(j_walls[q + 2], j_walls[q + 3])
		var r1: Vector2 = Vector2(-f1.y, f1.x)
		var a: Vector2 = Vector2((p - wc).dot(r1), (p - wc).dot(f1))
		var b: Vector2 = Vector2((g - wc).dot(r1), (g - wc).dot(f1))
		var h: Vector2 = Vector2(j_walls[q + 4] + 0.3, j_walls[q + 5] + 0.3)
		if absf(a.x) < h.x and absf(a.y) < h.y or absf(b.x) < h.x and absf(b.y) < h.y:
			continue
		var t0: float = 0.0
		var t1: float = 1.0
		for k: int in 2:
			var dk: float = b[k] - a[k]
			if absf(dk) < 0.0001:
				if absf(a[k]) >= h[k]:
					t0 = 2.0
				continue
			var u: float = (-h[k] - a[k]) / dk
			var v: float = (h[k] - a[k]) / dk
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
		if t0 >= t1 or t0 >= bt:
			continue
		bt = t0
		var x: float = 1.0 if a.x >= 0.0 else -1.0
		var y: float = 1.0 if a.y >= 0.0 else -1.0
		if absf(a.x) < h.x:
			x = 1.0 if a.x + b.x + (s - 0.5) * 2.0 >= 0.0 else -1.0
		elif absf(a.y) < h.y:
			y = 1.0 if a.y + b.y + (s - 0.5) * 2.0 >= 0.0 else -1.0
		elif absf(b.y) > h.y and b.y * a.y < 0.0:
			y = -y
		else:
			x = -x
		var m: float = 0.5 + s * 2.4
		out = wc + r1 * x * (h.x + m) + f1 * y * (h.y + m)
	return out


## Людина йде лицем уперед, а ставши — знову до фронту. Те саме, що stride у native/src/men.cpp.
func stride(i: int, u: Vector2, home: float, l: float, going: float) -> float:
	var v: float = u.length()
	var on: bool = absf(wrapf(st[i].x - home, -PI, PI)) > 0.5
	if v < (0.45 if on else 0.9) or (l < (0.5 if on else 1.7) and going < 0.6):
		return home
	var da: float = wrapf(u.angle() - home, -PI, PI)
	return home + da * clampf((absf(da) - 0.35) / 0.5, 0.0, 1.0)


func soft(dv: Vector2, lim: float) -> Vector2:
	var l: float = dv.length()
	return dv * (lim / l) if l > lim else dv


## Хати: обтікаємо, а не проходимо крізь.
func around(p: Vector2, u: Vector2, go: bool, s: float) -> Vector2:
	for r: Vector3 in sh.rocks:
		var d: Vector2 = p + u * DT - Vector2(r.x, r.y)
		var l: float = d.length() + 0.001
		if l > r.z:
			continue
		var nv: Vector2 = d / l
		u -= nv * minf(0.0, u.dot(nv))
		var side: float = nv.x * u.y - nv.y * u.x
		u += nv * (r.z - l) * 4.0
		if go:
			u += Vector2(-nv.y, nv.x) * (signf(side) if absf(side) > 0.2 else (1.0 if s < 0.5 else -1.0)) * 1.6
	return u


## Крок бійців далеко від ворога: тримають стрій або тікають.
func tick_men() -> void:
	var dt: float = DT
	# стрій повзе поволі — люди не ковзають за ним, а час від часу ступають
	var creep: bool = drift.length_squared() < 0.42 and not j_routed
	var dr: Vector2 = Vector2.ZERO if creep else drift
	var routed: bool = j_routed
	var speed: float = j_speed
	var away: Vector2 = j_away
	var fw: Vector2 = face
	var rt: Vector2 = Vector2(-fw.y, fw.x)
	var base: float = atan2(fw.y, fw.x)
	if aim != Vector2.ZERO:
		base = aim.angle()          # люди дивляться на ціль, хоч би як стояв ряд
	var sum: float = 0.0
	var k: int = 0
	var cx: float = go.x if loose else c.x
	var cy: float = go.y if loose else c.y
	var near_ditch: bool = j_ditch
	var da: Vector2 = j_da
	var dab: Vector2 = j_dab
	var dl2: float = maxf(0.001, dab.length_squared())
	var dw: float = j_dw
	var lane: int = j_lane
	var flee: bool = j_flee
	var half: float = hw
	var maxd: float = maxf(1.0, slot_dep[n - 1])
	var going: float = drift.length_squared()
	for i in n:
		var p := pos[i]
		var q := p
		var mv: float = 0.0
		var u0 := vel[i]
		var ang := base
		var pz: int = pk[i]
		if pz != 0:
			pt[i] -= dt
			if pt[i] <= 0.0 and pz != 10:
				pk[i] = 0
				pz = 0
		if pz == 7 or pz == 11:
			u0 *= 0.8
			q = p + u0 * dt
			mv = pose_code(pz, pt[i])
			ang = st[i].x
		elif routed and pz != 10 and rout_e < minf(5.0, p.distance_to(j_panic) / 9.0) + seeds[i] * 0.9:
			u0 *= 0.7                 # паніка котиться від того місця, де найгірше
			q = p + u0 * dt
		elif routed or pz == 10:
			var s := seeds[i]
			var dir := away.rotated((s - 0.5) * 1.6)
			u0 = u0.lerp(dir * speed * (0.7 + s * 0.6), 0.18)
			if j_rocks:
				u0 = around(p, u0, true, seeds[i])
			q = p + u0 * dt
			mv = 1.0
			ang = dir.angle()
		else:
			var sl := slots[i]
			var ahead := sl.y + rag * (seeds[i] - 0.5) * 2.0 - (fear * seeds[i] * seeds[i] * 1.8 if slot_dep[i] > 0.0 else 0.0)
			var goal := Vector2(cx + rt.x * sl.x + fw.x * ahead, cy + rt.y * sl.x + fw.y * ahead)
			var d := goal - p
			var l := d.length()
			# наказ іде від прапора: перші рушають одразу, задні — слідом
			var lag: float = minf(1.6, slot_dep[i] * 0.07 + absf(sl.x) * 0.025 + seeds[i] * 0.3)
			var wait: bool = pz == 9 or (loose_t < seeds[i] * 1.1 and l > 1.5 if loose else going > 0.16 and march < lag)
			sum += minf(l, 8.0) * (0.3 if wait or loose or (going > 0.16 and march < lag + 1.5) else 1.0)
			var turned: bool = false
			if lane == 1 and l > 1.7:
				d += rt * 0.6                      # назад — проміжком між шеренгами
				turned = l > 2.2
			elif lane == 2 and l > 5.0:
				var sgn: float = 1.0 if sl.x >= 0.0 else -1.0
				d += rt * sgn * (half - absf(sl.x) + 3.0) * clampf((l - 4.0) / 5.0, 0.0, 1.0) * 1.6
				turned = true
			var lim := speed
			if near_ditch:
				var u := clampf((p - da).dot(dab) / dl2, 0.0, 1.0)
				if (da + dab * u).distance_squared_to(p) < dw:
					lim *= 0.3 + seeds[i] * 0.35
			# тримається свого місця, але важить: розганяється й спиняється не вмить, кожен по-своєму
			var over: bool = on_body(p)
			if over:
				lim *= 0.75
			var want := dr + d * 3.2
			if loose and l > 1.5:
				lim = maxf(lim, 4.0) * (0.85 + 0.4 * seeds[i])
				want = go_v + (detour(p, p + d, seeds[i]) - p) * 3.2
			if wait:
				want = Vector2.ZERO
			if pz == 6:
				want *= 0.3
			var wl := want.length()
			if wl > lim:
				want *= lim / wl
			if creep and not wait:
				if (l < 0.32 + seeds[i] * 0.4 if u0.length_squared() < 0.12 else l < 0.1):
					want = Vector2.ZERO          # став — стоїть, а не доповзає
				elif l < 0.5:
					want = d * (1.25 / maxf(l, 0.01))
			u0 += soft((want - u0) * (0.16 + seeds[i] * 0.16), 0.85)
			if l < 0.12 and u0.length_squared() < 0.02:
				u0 = Vector2.ZERO
			if j_role == 5:
				rein_a = base + slot_ang[i]
				u0 = rein(i, u0, want, l, going, true)
			if j_rocks:
				u0 = around(p, u0, going > 0.4, seeds[i])
			q = p + u0 * dt
			mv = pose_code(pz, pt[i]) if pz in [6, 8, 13, 15] or (pz == 12 and u0.length_squared() < 1.0) else ((1.5 if over else 1.0) if u0.length_squared() > 0.35 else 0.0)
			ang = base + slot_ang[i]
			if j_role == 5:
				ang = rein_a
			elif (turned or flee) and u0.length_squared() > 0.5:
				ang = u0.angle()               # хто відстрілявся, іде назад обличчям у тил
			elif not j_back:
				ang = stride(i, u0, ang, l, going)
		vel[i] = u0
		prev[i] = p
		pos[i] = q
		emit(i, p, q, ang, mv, -9999.0 if routed or flee or j_role == 5 else gait, float(rx[i]))
		k += STRIDE
	dev = sum / maxf(1.0, n)


# за родом військ (CODE): досяжність зброї, як далеко боєць відходить від свого місця, шанс коня збити насмерть
const REACH: Array[float] = [3.0, 1.4, 1.4, 1.5, 1.9, 2.3, 1.3, 1.3]
const LEASH: Array[float] = [0.9, 3.0, 3.0, 5.0, 4.5, 11.0, 0.5, 0.5]
const TRAMPLE: Array[float] = [0.24, 0.5, 0.5, 0.4, 0.35, 0.22, 0.5, 0.5]


## Крок бійців, біля яких є ворог: кожен сам знаходить противника, штовхається, б'є й ухиляється.
func tick_fight() -> void:
	hit_who.clear()
	hit_v.clear()
	shove_who.clear()
	shove_v.clear()
	strikes.clear()
	ask_me.clear()
	ask_he.clear()
	var dt: float = DT
	# стрій повзе поволі — люди не ковзають за ним, а час від часу ступають
	var creep: bool = drift.length_squared() < 0.42 and not j_routed
	var dr: Vector2 = Vector2.ZERO if creep else drift
	var fw: Vector2 = face
	var rt: Vector2 = Vector2(-fw.y, fw.x)
	var base: float = atan2(fw.y, fw.x)
	if aim != Vector2.ZERO:
		base = aim.angle()
	var gp: PackedVector2Array = sh.pos
	var gb: PackedInt32Array = sh.blk
	var gang: PackedFloat32Array = sh.ang
	var gcav: PackedByteArray = sh.cav
	var gduel: PackedInt32Array = sh.duel
	var where: PackedInt32Array = sh.where
	var brole: PackedInt32Array = sh.role
	var border: PackedFloat32Array = sh.order
	var bsingle: PackedByteArray = sh.single
	var eh: PackedInt32Array = sh.head1 if j_side == 0 else sh.head0
	var en: PackedInt32Array = sh.next
	var fh: PackedInt32Array = sh.fhead
	var fnx: PackedInt32Array = sh.fnext
	var tick: int = sh.tick
	var tgid: int = j_aim_gid
	var cav: bool = j_role == 5
	var pike: bool = j_role == 0
	var single: bool = j_role >= 1 and j_role <= 5
	var gcd: PackedFloat32Array = sh.cd
	var gpk: PackedByteArray = sh.pk
	var gmo: PackedByteArray = sh.mo
	var gluck: PackedFloat32Array = sh.luck
	var bkill: PackedFloat32Array = sh.kill
	var blow: PackedFloat32Array = sh.low
	var bbrace: PackedFloat32Array = sh.brace
	var btip: PackedFloat32Array = sh.tip
	var ghead: PackedFloat32Array = sh.head
	var gdep: PackedFloat32Array = sh.dep
	var gvel: PackedVector2Array = sh.vel
	var reach: float = REACH[j_role] * j_reach
	var leash: float = LEASH[j_role]
	var charging: bool = j_charge
	var sum: float = 0.0
	var tot: Vector2 = Vector2.ZERO
	var k: int = 0
	var lim0: float = j_speed * (0.45 if in_ditch else 1.0)
	var rself: float = 1.7 if cav else 0.8
	for i in n:
		var p := gp[gbase + i]
		var u0 := vel[i]
		var sl := slots[i]
		var ahead := sl.y + rag * (seeds[i] - 0.5) * 2.0
		var d := (go if loose else c) + rt * sl.x + fw * ahead - p
		var l := d.length()
		var ang := base + slot_ang[i]
		var act: float = 0.0
		cd[i] -= dt
		var pz: int = pk[i]
		if pz != 0:
			pt[i] -= dt
			if pt[i] <= 0.0 and pz != 10:
				pk[i] = 0
				pz = 0
		if pz == 7 or pz == 9 or pz == 10:
			# лежить, вагається або вже тікає
			cd[i] = maxf(cd[i], 0.6)
			var home := p + d
			if pz == 10:
				var run := j_away.rotated((seeds[i] - 0.5) * 1.6)
				u0 = u0.lerp(run * lim0 * (0.8 + seeds[i] * 0.4), 0.18)
				ang = run.angle()
			else:
				u0 = (u0 * 0.8).limit_length(13.0)
				if pz == 7:
					ang = st[i].x
				sum += minf(l, 4.0) * 0.3
			duel[i] = -1
			var w := p + u0 * dt
			tot += home if pz == 10 else w
			vel[i] = u0
			prev[i] = p
			pos[i] = w
			emit(i, p, w, ang, pose_code(7, pt[i]) if pz == 7 else (1.0 if pz == 10 else 0.0), -9999.0, float(rx[i]))
			k += STRIDE
			continue
		if pz == 11:
			# поранений, на коліні: чекає, чи доб'ють, чи встигне підвестись
			u0 *= 0.7
			var g: int = where[duel[i]] if duel[i] >= 0 else -1
			if g >= 0 and gduel[g] == uid[i]:
				ang = (gp[g] - p).angle()
			else:
				duel[i] = -1
			var w1: Vector2 = p + u0 * dt
			sum += minf(l, 4.0) * 0.3
			tot += w1
			vel[i] = u0
			prev[i] = p
			pos[i] = w1
			cd[i] = maxf(cd[i], 0.6)
			emit(i, p, w1, ang, pose_code(11, pt[i]), -9999.0, float(rx[i]))
			k += STRIDE
			continue
		var show: float = float(rx[i])
		# натиск і передих: лінія відходить на крок не вся разом, а хвилею
		var lull: bool = not cav and not charging and press > 0.1 + 0.4 * (1.0 + sin(sl.x * 0.3 + gid * 1.7)) + seeds[i] * 0.1
		# --- найближчий ворог ---
		var e := -1
		var el: float = 36.0
		var paired := false
		if duel[i] >= 0:
			var j := where[duel[i]]
			if j >= 0 and gduel[j] == uid[i] and p.distance_squared_to(gp[j]) < 49.0 and not charging:
				e = j
				el = p.distance_squared_to(gp[j])
				paired = true
			else:
				duel[i] = -1
		if paired and el > (reach + 0.9) * (reach + 0.9) and rng.randf() < 0.02:
			duel[i] = -1                  # не пробився до супротивника — шукає іншого
			paired = false
			e = -1
			el = 36.0
		if paired:
			hot[i] = 1
		elif hot[i] == 1 or ((i + tick) & 3) == 0:
			var best: float = 40.0 if not single else 74.0
			var head := Vector2(cos(st[i].x), sin(st[i].x))
			var gx := clampi(int((p.x + 300.0) / 3.0), 1, 198)
			var gy := clampi(int((p.y + 300.0) / 3.0), 1, 198)
			for yy in range(gy - 1, gy + 2):
				for xx in range(gx - 1, gx + 2):
					var j := eh[yy * 200 + xx]
					while j >= 0:
						var q2 := p.distance_squared_to(gp[j])
						# вільний супротивник кращий за зайнятого
						var score := q2 if not single or gduel[j] < 0 else q2 + 30.0
						if gb[j] == tgid:
							score -= 14.0        # наказано бити саме цих
						score -= (gp[j] - p).dot(head) / sqrt(q2 + 0.01) * 3.0      # хто перед очима, той кращий
						if q2 < 36.0 and score < best:
							best = score
							el = q2
							e = j
						j = en[j]
			hot[i] = 1 if e >= 0 else 0
		var want := dr + d * 3.2
		if loose and l > 1.5:
			want = go_v + (detour(p, p + d, seeds[i]) - p) * 3.2
		var grip: float = 0.2 + seeds[i] * 0.22
		if e < 0:
			cd[i] = maxf(cd[i], WIND)      # без ворога зброя не занесена: перший удар теж починається із замаху
		if e >= 0:
			var to := gp[e] - p
			el = sqrt(el)
			var dir := to / maxf(el, 0.01)
			var vg: int = gb[e]
			var vr: int = brole[vg]
			var va: float = gang[e]
			var facing := -dir.dot(Vector2(cos(va), sin(va)))      # 1 — дивиться на мене, −1 — спиною
			var sp := u0.length()
			ang = dir.angle()
			# п'ятиметрову піку в тісному ряду не розвернеш: дістане лише того, хто перед вістрям
			var aside: bool = false
			if pike and vr == 5:
				var home: float = base + slot_ang[i]
				var off1: float = wrapf(ang - home, -PI, PI)
				aside = absf(off1) > 0.5 or el < 1.8 or slot_dep[i] > 3.5 or absf(dir.cross(gvel[e])) > 2.5
				ang = home + clampf(off1, -0.4, 0.4)
			if paired:
				lull = false              # двобій передиху лінії не чекає
			var arm: float = minf(reach, REACH[vr]) * 0.86     # відстань поєдинку
			var hit: float = reach + 0.25 if paired else reach
			var second: bool = (uid[i] & 1) == 0
			if el > hit and cd[i] < WIND:
				cd[i] = WIND          # замах — лише коли дістає
			# один на один: вільний викликає вільного; зайнятого чекають осторонь
			var busy := false
			if single and not paired and bsingle[vg] == 1 and not charging:
				if gduel[e] >= 0:
					busy = true
				elif el < 4.5:
					ask_me.append(gbase + i)
					ask_he.append(e)
			if cav and pz == 8:
				pass                      # дибки: ні вперед, ні рубати
			elif cav and sp > 4.0 and el < 2.1 and u0.dot(dir) > 0.0:
				# кінь на повному ходу
				if vr == 4 and facing > 0.3 and border[vg] > 0.35 + rng.randf() * 0.3 and rng.randf() < 0.35:
					pk[i] = 8
					pt[i] = DUR[8]
					if rng.randf() < 0.22:
						hit_who.append(-1 - i)
						hit_v.append(Vector3(u0.x, 2.5, u0.y) * 0.5)
					u0 = -u0 * 0.12
				elif cd[i] <= 0.0:
					cd[i] = 0.2
					luck[i] = rng.randf()
					if rng.randf() < TRAMPLE[vr]:
						hit_who.append(e)
						hit_v.append(Vector3(u0.x * 0.5, rng.randf_range(1.5, 4.0), u0.y * 0.5))
					else:
						shove_who.append(e)
						shove_v.append(u0 * 0.9 + Vector2(-dir.y, dir.x) * rng.randf_range(-5.0, 5.0))
					# удар іде крізь ряди: ближчих валить, дальші задкують, задні підпирають
					if vr != 5 and sp > 5.0:
						var nv: Vector2 = u0 / sp
						var hx := clampi(int((gp[e].x + 300.0) / 3.0), 1, 198)
						var hy := clampi(int((gp[e].y + 300.0) / 3.0), 1, 198)
						for yy in range(hy - 1, hy + 2):
							for xx in range(hx - 1, hx + 2):
								var j := eh[yy * 200 + xx]
								while j >= 0:
									var a: Vector2 = gp[j] - p
									var al: float = a.dot(nv)
									var la: float = nv.cross(a)
									if j != e and gcav[j] == 0 and gpk[j] != 7 and gpk[j] != 11 and al > 0.4 and al < 4.4 and absf(la) < 0.75 + al * 0.12:
										var wv: Vector2 = nv * (3.3 if al < 1.7 else (2.3 if al < 3.0 else 0.7))
										if al < 3.0:
											wv += Vector2(-nv.y, nv.x) * (0.8 if la > 0.0 else -0.8)
										shove_who.append(j)
										shove_v.append(wv)
									j = en[j]
					u0 *= 0.45 if vr == 5 else 0.80
			elif el <= hit:
				if cd[i] < WIND and cd[i] >= WIND - dt * 1.01:
					# замахується: який це буде удар і чи влучить — вирішено вже зараз
					luck[i] = rng.randf() * (10.0 if aside else (1.6 if pike and vr == 5 else 1.0))
					var r1: float = rng.randf()
					mo[i] = 4 if paired and gpk[e] == 11 else (0 if r1 < 0.34 else (1 if r1 < 0.62 else (2 if r1 < 0.84 else 3)))
				if cd[i] <= WIND and ((busy and (not second or rng.randf() < 0.5)) or (aside and el > 1.8) or (lull and rng.randf() < 0.9)):
					cd[i] = rng.randf_range(0.8, 1.6)
				elif cd[i] <= 0.0:
					cd[i] = rng.randf_range(0.6, 1.3)
					pz = 4 if pike else 3
					pk[i] = pz
					pt[i] = DUR[pz]
					var sv := 0 if facing > 0.25 else (2 if facing < -0.45 else 1)
					# чи смертельний удар, вирішує головний потік: шанс залежить від стану обох частин
					strikes.append(e)
					strikes.append(sv)
					strikes.append(1 if paired else 0)
					strikes.append(i)
				if not charging:
					want = dr + d * (1.6 if l < leash else 3.2)
			if el < reach + 0.8:
				var cc: float = cd[i]
				if pz >= 3 and pz <= 6 or pz == 12:
					act = pose_code(pz, pt[i])
					if pz <= 4:
						show = float(mo[i])
				elif (not busy or second) and cc > 0.0 and cc < WIND and el <= hit:
					act = (4.0 if pike else 3.0) + (WIND - cc) / WIND * 0.58
					show = float(mo[i])
				elif paired and gcd[e] > 0.0 and gcd[e] < 0.3 and el <= REACH[vr]:
					act = 5.0 + (0.3 - gcd[e]) / 0.3 * 0.5       # бачить замах — підставляє зброю
					rx[i] = gmo[e] + (8 if gluck[e] < bkill[vg] else 0)
					show = float(rx[i])
				else:
					act = 4.0 if pike else 2.0
			if pk[i] == 8:
				act = pose_code(8, pt[i])
			if cav and not charging and vr == 0 and blow[vg] > 0.55 and facing > 0.4 and sp < 5.0 and el < btip[vg] + 1.2:
				# коня на стіну вістрів не заженеш: вершники крутяться перед нею, поки не відведуть
				want = dir * ((el - btip[vg] - 1.2) * 1.6)
				if el > 1.8:
					act = 0.0
			elif lull and vr != 5:
				want = dir * (el - (arm + 1.3 if paired else reach + 1.1)) * 1.5 + d * (0.08 if paired else 0.4)
				if want.length() > 1.8:
					want = want.normalized() * 1.8
			elif paired:
				# кружляють один довкола одного, тримаючи відстань меча
				var pr: int = mini(uid[i], duel[i])
				var turn: float = 0.55 if (pr & 1) == 0 else -0.55
				if sin(tick * 0.03 + pr * 1.7) < 0.80 or cd[i] < WIND + 0.1:
					turn = 0.0                # придивляються, тоді крок убік
				var gapv: float = el - arm
				if absf(gapv) < 0.14:
					gapv = 0.0
				want = dir * gapv * 2.6 + Vector2(-dir.y, dir.x) * turn + d * 0.08
			elif busy and el < 5.0:
				want = dr + dir * (el - (reach * 0.86 if second else 2.6)) * 1.5      # один допомагає збоку, решта чекає нагоди
			elif charging:
				want = (fw * 0.75 + dir * 0.5) * lim0
				grip *= 0.5
			elif el > reach * 0.8 and l < leash:
				want = dr + dir * minf(lim0 * 0.7, (el - reach * 0.7) * 2.6)
			# --- тіла не проходять одне крізь одного ---
			var sx := clampi(int((p.x + 300.0) / 1.5), 1, 398)
			var sy := clampi(int((p.y + 300.0) / 1.5), 1, 398)
			var me := gbase + i
			var push := Vector2.ZERO
			for yy in range(sy - 1, sy + 2):
				for xx in range(sx - 1, sx + 2):
					var j := fh[yy * 400 + xx]
					while j >= 0:
						if j != me:
							var a := p - gp[j]
							var r := rself
							if gcav[j] == 1:
								r = 1.7 if cav else 1.35
							elif cav:
								r = 1.2
							elif paired and j != e:
								r = 1.2          # парі треба місце
							var a2 := a.length_squared()
							if a2 < r * r:
								a2 = sqrt(a2) + 0.001
								push += a / a2 * (r - a2) * (0.35 if cav and gcav[j] == 0 else (2.0 if gcav[j] == 1 else 1.0))
						j = fnx[j]
			u0 += push * 1.1
			want += push * 7.0
			# бій — це стояти, ступити й знову стати, а не совгатись
			if not charging and not cav and creep:
				var w2: float = want.length_squared()
				if (w2 < (0.10 if paired else 0.72) if u0.length_squared() < 0.12 else w2 < 0.10):
					want = Vector2.ZERO
					grip = 0.34
		elif charging:
			want = fw * lim0
			grip *= 0.5
		elif creep and not cav:
			if (l < 0.32 + seeds[i] * 0.4 if u0.length_squared() < 0.12 else l < 0.1):
				want = Vector2.ZERO
			elif l < 0.5:
				want = d * (1.25 / maxf(l, 0.01))
		# налетів на вістря: рахуємо кожну піку, чию лінію вістря кінь перетинає саме в цю мить
		if cav and u0.length_squared() > 9.0 and pk[i] != 8:
			var hx := clampi(int((p.x + 300.0) / 3.0), 2, 197)
			var hy := clampi(int((p.y + 300.0) / 3.0), 2, 197)
			var stop: bool = false
			for yy in range(hy - 2, hy + 3):
				for xx in range(hx - 2, hx + 3):
					var j := eh[yy * 200 + xx]
					while j >= 0 and not stop:
						var vj: int = gb[j]
						if brole[vj] == 0 and blow[vj] >= 0.55 and gdep[j] <= 3.5 and not (gpk[j] in [7, 9, 10, 11]):
							var f2: Vector2 = Vector2(cos(ghead[j]), sin(ghead[j]))
							var a2v: Vector2 = p - gp[j]
							var vin: float = -u0.dot(f2)
							var lt: float = btip[vj] * (1.0 - 0.2 * bbrace[vj])
							var al2: float = a2v.dot(f2)
							if vin >= 3.0 and al2 <= lt and al2 + vin * dt > lt and absf(f2.cross(a2v)) <= 0.55:
								if rng.randf() > (0.40 + 0.45 * bbrace[vj]) * (0.35 + 0.65 * border[vj]) * clampf(vin / 7.0, 0.6, 1.15):
									u0 *= 0.88
									if rng.randf() < 0.5:
										shove_who.append(j)
										shove_v.append(u0 * 0.22)
								else:
									stop = true
									pk[i] = 8
									pt[i] = DUR[8]
									if rng.randf() < (0.34 + 0.26 * bbrace[vj]) * clampf(vin / 8.0, 0.5, 1.2):
										hit_who.append(-1 - i)
										hit_v.append(Vector3(u0.x, 2.5, u0.y) * 0.5)
									u0 *= -0.10
									want = Vector2.ZERO
						j = en[j]
		var wl := want.length()
		if wl > lim0:
			want *= lim0 / wl
		u0 += soft((want - u0) * grip, 1.6 if charging else (0.8 if cav else 0.75))
		if cav and pk[i] != 8:
			rein_a = ang
			var u2: Vector2 = rein(i, u0, want, l, drift.length_squared(), e < 0 and not charging)
			if e < 0:
				ang = rein_a
			if not charging:
				u0 = u2
		var ul := u0.length()
		if ul > 16.0:
			u0 *= 16.0 / ul
		elif ul < 0.09:
			u0 = Vector2.ZERO
			ul = 0.0
		if j_rocks:
			u0 = around(p, u0, drift.length_squared() > 0.4, seeds[i])
		if not cav and e < 0 and not j_back:
			ang = stride(i, u0, ang, l, drift.length_squared())
		var q := p + u0 * dt
		sum += (minf(l, 8.0) if pike else minf(l, 4.0) * 0.5) * (0.4 if lull else 1.0)
		tot += q
		vel[i] = u0
		prev[i] = p
		pos[i] = q
		emit(i, p, q, ang, act if act >= 5.0 or ul <= (2.6 if act > 0.0 else 0.6) else 1.0, -9999.0, show)
		k += STRIDE
	dev = sum / maxf(1.0, n)
	mean = tot / maxf(1.0, n)
