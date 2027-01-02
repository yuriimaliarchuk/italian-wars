extends RefCounted
## Частина формації: піки, рукав стрільців, мечники, гармати чи кіннота.
## Тримає справжні позиції бійців у щільних масивах. Лад (order) рахується з того, наскільки
## бійці відхилились від своїх місць, тому повороти, рів і втрати псують стрій самі собою.

const SPACING := {"pike": 1.05, "shot": 1.05, "musket": 1.05, "sword": 1.05, "halberd": 1.05, "cav": 2.0, "gun": 1.9, "lightgun": 1.4}
## Від ряду до ряду далі, ніж від сусіда до сусіда: саме тому око бачить шеренги. Піки в зімкненому строю стають щільно (battle_serry).
const RANKS := {"pike": 1.45, "shot": 1.5, "musket": 1.5, "sword": 1.4, "halberd": 1.4, "cav": 2.3}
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
var sp := 1.05             # від сусіда до сусіда
var spy := 1.05            # від ряду до ряду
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
var j_quit: bool = false          # виходять із бою за наказом: двобоїв не шукають
var j_flee: bool = false          # відбігають: обличчям туди, куди біжать
var j_back: bool = false          # задкують, не повертаючись спиною
var loose: bool = false            # перебігають на нове місце врозсип, кожен сам
var loose_t: float = 0.0
var loose_dir := Vector2.ZERO      # і в який бік (у місцях строю): передні рушають першими
var ev := PackedFloat32Array()     # перебудова: хто коли й куди (evolution.gd); веде модуль
var ev_left := 0                   # скільки ще в дорозі
var ev_far := false                # переходять на інший бік строю: далеко, тож підтюпцем
var ev_n := 0                      # а скільки рушило
var ev_t := 0.0
var ev_v := 4.0
var ev_hit := 0.0
var spin := 0.0                    # як швидко стрій повертається, рад/с
var dress_t := 0.0                 # «рівняйсь»: останній став, і всі підрівнюються разом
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
var j_foe_cav: bool = false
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
var serr := 0.0            # піки: 0 — похідний стрій, 1 — зімкнений (battle_serry.gd)
var tuck := 0.0            # на скільки підсунутись до пік, що зімкнулись: убік і вглиб
var tuck_y := 0.0
var j_hold := 1.0          # чи втримає піка коня
var lowered := 0.0         # піки: 0 — вгору, 1 — опущені
var fire_t := 0.0
var ammo := 0
var ammo0 := 0
var pistol := false        # вершники, що стріляють із сідла: вміють караколь
var carbine := false       # …і стріляють з аркебуз, а не з пістолів: далі, рідше, самі легкі
var cock := PackedFloat32Array()      # арбалетники: коли котрий знову матиме болт на тятиві
var arms := 1             # скільки пострілів вершник має напохваті, не набиваючи: пістолі в кобурах і за халявою
var loaded := -1           # скільки рядів ще заряджено (−1 — усі); решту рахує battle_riders.gd
var load_p := 0.0
var fired := 0
var dart := false          # дротики хінетів: арбалет без арбалета — тихо, близько, лати майже не бере
var job := -1              # яка вона за рахунком у модулі: його кулі не чіпають власної частини
var haze := 0.0            # дим перед наскоком: власний, щойно пущений, їм не заважає — стріляють майже разом
var back_shot := false     # стріляє назад, через круп
var xbow := false          # арбалет замість аркебузи: тихо, без диму, дощ не страшний, проти лат слабший
var dress := ""            # своє вбрання (soldier_mesh.gd): "" — звичайне для роду зброї
# вершник проти важкого, з якого писано правила: удар, витривалість, вага в розгоні, погоня, удар збоку
var hit := 1.0
var guard := 1.0
var heft := 1.0
var chase_k := 1.0
var side_k := 1.0
var last_fire := -99.0
var tow := false              # рукав, що підтягується до своїх пік
var wave_t := -99.0       # коли почали останню хвилю залпів
var wait_t := 0.0         # скільки вже чекають на сусідні рукави
var over_t := -99.0        # коли востаннє був постріл понад своїми, що нижче на схилі
var over_said := false
var vol_n := 3             # скільки рядів б'є залпом: на схилі більше
var gap := 1.0             # у скільки разів ширше за звичайне стоять: стрільці розсипом перед квадратом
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
	carbine = pistol and bool(d.get("carbine", false))
	dart = pistol and bool(d.get("dart", false))
	arms = maxi(1, int(d.get("arms", 1)))
	xbow = (role == "shot" or carbine) and bool(d.get("bow", false))
	dress = str(d.get("dress", ""))
	hit = float(d.get("hit", 1.0))
	guard = float(d.get("guard", 1.0))
	heft = float(d.get("heft", 1.0))
	chase_k = float(d.get("chase", 1.0))
	side_k = float(d.get("side", 1.0))
	sp = SPACING[role]
	spy = RANKS.get(role, sp)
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


func set_layout(d: Dictionary, w := 1.0, seat := true) -> void:
	layout = d
	wide = w
	off = Vector2(float(d["x"]) * w, float(d["y"]) / w)
	allround = bool(d.get("allround", false))
	# у каре, їжаку й «стіні» всі тиснуться докупи: там не до рівних шеренг
	var tight: bool = f.md().get("serried", false) or f.md()["at"].values().any(func(q): return q.has("hollow"))
	if role != "pike":
		gap = float(d.get("gap", 1.0))
		sp = SPACING[role] * gap
		spy = sp if tight and gap == 1.0 else RANKS.get(role, SPACING[role]) * gap
	rebuild()
	if placed and seat:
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
		_slots_hollow(int(round(float(layout["hollow"]) / SPACING[role])))
	elif layout.has("wedge"):
		_slots_wedge()
	else:
		cols = clampi(int(round(float(layout["cols"]) * wide)), 1, n)
		var rk := ceili(float(n) / cols)
		for i in n:
			var r := i / cols
			var row := mini(cols, n - r * cols)
			slots[i] = Vector2((i % cols - (row - 1) / 2.0) * sp, ((rk - 1) / 2.0 - r) * spy) + astray(i, r, gap)
			slot_dep[i] = r
			slot_ang[i] = 0.0
		hw = cols * sp / 2.0
		hd = rk * spy / 2.0


## Розсип ("gap" більше за 1): ніхто не стоїть у рівному ряду. Зсув залежить лише від номера, тож місце в кожного своє й стале.
func astray(i: int, r: int, k: float) -> Vector2:
	if k <= 1.0:
		return Vector2.ZERO
	return Vector2((r % 2) * 0.5 - 0.25 + sin(i * 12.9898) * 0.3, sin(i * 78.233) * 0.35) * (k - 1.0) * SPACING[role]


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


## Прямокутник із порожнечею всередині: кільця ззовні досередини, крайні — перші. w розтягує його вшир, глибина — навпаки.
## Повертає [місця, відступ від краю, куди лицем, бійців уздовж фронту, бійців углиб].
func hollow_at(k: int, w: float) -> Array:
	var kx := maxi(1, roundi(k * w))
	var ky := maxi(1, roundi(k / w))
	var t := 1
	while (kx + t * 2) * (ky + t * 2) - kx * ky < n:
		t += 1
	var sx := kx + t * 2
	var sy := ky + t * 2
	var at := PackedVector2Array()
	var dep := PackedFloat32Array()
	var ang := PackedFloat32Array()
	var ring := 0
	while at.size() < n and ring * 2 < mini(sx, sy):
		var a := sx - ring * 2
		var b := sy - ring * 2
		var hx := (a - 1) / 2.0
		var hy := (b - 1) / 2.0
		for e in 4:
			for q in maxi(1, (a if e % 2 == 0 else b) - 1):
				if at.size() >= n:
					break
				var p := Vector2(q - hx, hy)
				match e:
					1: p = Vector2(hx, hy - q)
					2: p = Vector2(hx - q, -hy)
					3: p = Vector2(-hx, q - hy)
				at.append(p * sp)
				dep.append(float(ring) if allround else (sy - 1) / 2.0 - p.y)
				ang.append(e * PI / 2.0 if allround else 0.0)
		ring += 1
	return [at, dep, ang, sx, sy]


func _slots_hollow(k: int) -> void:
	var q := hollow_at(k, wide)
	for i in mini(n, q[0].size()):
		slots[i] = q[0][i]
		slot_dep[i] = q[1][i]
		slot_ang[i] = q[2][i]
	cols = q[3]
	hw = q[3] * sp / 2.0
	hd = q[4] * sp / 2.0


## Клин: у кожному ряду на кілька коней більше. w — тупіший чи гостріший. Повертає [місця, найширший ряд, рядів].
func wedge_at(w: float) -> Array:
	var grow := clampi(roundi(3.0 * w), 1, 8)
	var at := PackedVector2Array()
	var r := 0
	while at.size() < n:
		var row := mini(2 + r * grow, n - at.size())
		for j in row:
			at.append(Vector2((j - (row - 1) / 2.0) * sp, -r * spy))
		r += 1
	for j in n:
		at[j].y += (r - 1) * spy / 2.0
	return [at, 2 + (r - 1) * grow, r]


func _slots_wedge() -> void:
	var q := wedge_at(wide)
	for i in n:
		slots[i] = q[0][i]
		slot_dep[i] = roundf(((q[2] - 1) * spy / 2.0 - slots[i].y) / spy)
		slot_ang[i] = 0.0
	cols = q[1]
	hw = cols * sp / 2.0 * 0.7
	hd = q[2] * spy / 2.0


## Поставити всіх на місця одразу (розстановка).
func snap() -> void:
	face = f.face
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	c = f.c + rt * (off.x + tuck) + fw * (off.y + tuck_y)
	go = c
	loose = false
	ev_left = 0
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


## Боєць з'явився посеред тику, коли рушій уже всіх намалював: показати його одразу на місці,
## а не там, де лишився рядок попереднього полеглого чи порожній — у середині поля.
func show_at(i: int, act := 0.0) -> void:
	var o := i * STRIDE
	if buf.size() < o + STRIDE:
		return
	for k in STRIDE:
		buf[o + k] = 0.0
	for k in [0, 1, 3]:
		buf[o + k] = pos[i].x
		buf[o + 8 + k] = pos[i].y
	buf[o + 4] = st[i].x
	buf[o + 12] = st[i].x
	buf[o + 13] = act
	buf[o + 15] = seeds[i]


func depth() -> float:
	return float(n) / maxf(1.0, cols)


## Один боєць падає. Змикають ряди: з кожної шеренги позаду вперед ступає той, хто стояв у потилицю.
## Рухаються лише номери, більші за i, тож убитих за тик можна знімати з кінця.
func kill_at(i: int) -> Vector2:
	var p := pos[i]
	var last := n - 1
	if layout.has("cols"):
		var calm: bool = not near and not contact and drift.length_squared() < 0.3
		var at := i / cols
		var j := i
		while j + cols < n:
			_move_man(j + cols, j)
			# місце вбитого займають не вмить: наступний переступає, за ним іще один
			if pk[j] == 0 and hot[j] == 0:
				pk[j] = 9
				if calm:      # під вогнем діру видно: спершу озираються на вбитого, тоді по черзі ступають уперед
					pt[j] = 0.9 + minf(1.6, 0.35 * (j / cols - at)) + seeds[j] * 0.7
				else:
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
	_carry_look(buf, a, b)


## Рядок для картинки йде з людиною: у ньому пам'ять тіла — нахил, хода, незакінчений удар.
## Лишився б на місці — сусід, що заступив полеглого, на мить узяв би чужу позу.
func _carry_look(from: PackedFloat32Array, a: int, b: int) -> void:
	var x := a * STRIDE
	var y := b * STRIDE
	if from.size() < x + STRIDE or buf.size() < y + STRIDE:
		return
	for k in STRIDE:
		buf[y + k] = from[x + k]


## Прийняти k людей із частини o.
func take(o, k: int) -> void:
	ev_left = 0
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
		_carry_look(o.buf, a, n)
		n += 1
		o.n -= 1
	rebuild()


## Хто в списку — у перші ряди; решта за ними, не міняючи порядку.
func lead(who: Dictionary) -> void:
	ev_left = 0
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
	var look := buf.duplicate()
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
		if o != k:
			_carry_look(look, o, k)


## Роздати місця заново так, щоб кожен ішов найближчою дорогою й ніхто нікого не перетинав:
## шеренги набираємо спереду назад, у шерензі — зліва направо. Порожнистий квадрат — кільцями й за кутом.
func reslot() -> void:
	ev_left = 0
	ev_hit = 0.0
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


const DUR: Array[float] = [1.0, 1.0, 1.0, 0.25, 0.25, 0.5, 0.5, 1.9, 1.1, 1.0, 1.0, 1.5, 0.8, 2.2, 6.0, 1.1, 0.8]      # скільки триває кожна дія; те саме в native/src/men.cpp
