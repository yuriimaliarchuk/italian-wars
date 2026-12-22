extends RefCounted
## Частина формації: піки, рукав стрільців, мечники, гармати чи кіннота.
## Тримає справжні позиції бійців у щільних масивах. Лад (order) рахується з того, наскільки
## бійці відхилились від своїх місць, тому повороти, рів і втрати псують стрій самі собою.

const SPACING := {"pike": 1.05, "shot": 1.15, "musket": 1.15, "sword": 1.1, "halberd": 1.1, "cav": 2.1, "gun": 1.9, "lightgun": 1.4}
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
var react := ""            # "", melee, shelter — див. battle_react.gd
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
var seeds := PackedFloat32Array()
var slots := PackedVector2Array()
var slot_ang := PackedFloat32Array()     # куди дивиться боєць відносно формації
var slot_dep := PackedFloat32Array()     # котрий він від краю (0 — перший)
var buf := PackedFloat32Array()
var _slots_n := 0

var dev := 0.0             # середнє відхилення від місця, м
var shake := 0.0           # струс від тиску, ядер, залпів
var order := 1.0
var kill_acc := 0.0
var lock_t := 0.0          # скільки піки вже впираються в піки
var contact := false
var front_contact := false
var lowered := 0.0         # піки: 0 — вгору, 1 — опущені
var fire_t := 0.0
var ammo := 0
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
	sp = SPACING[role]
	pos.resize(n)
	prev.resize(n)
	seeds.resize(n)
	vel.resize(n)
	buf.resize(n * STRIDE)
	for i in n:
		seeds[i] = randf()


func is_shooter() -> bool:
	return role in ["shot", "musket", "gun", "lightgun"]


func set_layout(d: Dictionary) -> void:
	layout = d
	off = Vector2(float(d["x"]), float(d["y"]))
	allround = bool(d.get("allround", false))
	rebuild()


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
		cols = clampi(int(layout["cols"]), 1, n)
		var rk := ceili(float(n) / cols)
		for i in n:
			var r := i / cols
			var row := mini(cols, n - r * cols)
			slots[i] = Vector2((i % cols - (row - 1) / 2.0) * sp, ((rk - 1) / 2.0 - r) * sp)
			slot_dep[i] = r
			slot_ang[i] = 0.0
		hw = cols * sp / 2.0
		hd = rk * sp / 2.0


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
	for i in n:
		pos[i] = c + rt * slots[i].x + fw * slots[i].y
		prev[i] = pos[i]


func depth() -> float:
	return float(n) / maxf(1.0, cols)


## Один боєць падає; його місце заступає задній (він справді йде туди пішки).
func kill_at(i: int) -> Vector2:
	var p := pos[i]
	n -= 1
	pos[i] = pos[n]
	prev[i] = prev[n]
	seeds[i] = seeds[n]
	vel[i] = vel[n]
	if _slots_n - n > maxi(4, _slots_n / 20):
		rebuild()
	return p


## Контрмарш: перший ряд відстрілявся й іде назад перезаряджати.
func countermarch() -> void:
	var k := mini(cols, n)
	if k <= 0 or n <= k:
		return
	pos = pos.slice(k, n) + pos.slice(0, k) + pos.slice(n)
	prev = prev.slice(k, n) + prev.slice(0, k) + prev.slice(n)
	vel = vel.slice(k, n) + vel.slice(0, k) + vel.slice(n)


## Поштовх довкола точки: ядро, кінь, вибух. Людей відкидає, і стрій розходиться сам собою.
func knock(p: Vector2, r: float, dir: Vector2, power: float) -> void:
	var r2 := r * r
	for i in n:
		var d := pos[i] - p
		var l2 := d.length_squared()
		if l2 < r2:
			var k := 1.0 - sqrt(l2) / r
			vel[i] += (dir + d.normalized() * 0.8) * power * k


## Крок усіх бійців. Викликається з потоків: чіпає лише дані цієї частини.
func tick_men(dt: float, routed: bool, away: Vector2, speed: float, ditch: Array) -> void:
	var fw := face
	var rt := Vector2(-fw.y, fw.x)
	var base := atan2(fw.y, fw.x)
	var stepv := speed * dt
	var sum := 0.0
	var k := 0
	var cx := c.x
	var cy := c.y
	var near_ditch := not ditch.is_empty()
	var da := Vector2.ZERO
	var dab := Vector2.ZERO
	var dl2 := 1.0
	var dw := 0.0
	if near_ditch:
		da = ditch[0]
		dab = Vector2(ditch[1]) - da
		dl2 = dab.length_squared()
		dw = ditch[2] * ditch[2]
	for i in n:
		var p := pos[i]
		var q := p
		var mv := 0.0
		var u0 := vel[i]
		var ang := base
		if routed:
			var s := seeds[i]
			var dir := away.rotated((s - 0.5) * 1.6)
			u0 = u0.lerp(dir * speed * (0.7 + s * 0.6), 0.18)
			q = p + u0 * dt
			mv = 1.0
			ang = dir.angle()
		else:
			var sl := slots[i]
			var goal := Vector2(cx + rt.x * sl.x + fw.x * sl.y, cy + rt.y * sl.x + fw.y * sl.y)
			var d := goal - p
			var l := d.length()
			sum += minf(l, 8.0)
			var lim := speed
			if near_ditch:
				var u := clampf((p - da).dot(dab) / dl2, 0.0, 1.0)
				if (da + dab * u).distance_squared_to(p) < dw:
					lim *= 0.3 + seeds[i] * 0.35
			# тримається свого місця, але важить: розганяється й спиняється не вмить, кожен по-своєму
			var want := drift + d * 3.2
			var wl := want.length()
			if wl > lim:
				want *= lim / wl
			u0 += (want - u0) * (0.2 + seeds[i] * 0.22)
			if l < 0.05 and u0.length_squared() < 0.04:
				u0 = Vector2.ZERO
			q = p + u0 * dt
			mv = 1.0 if u0.length_squared() > 0.35 else 0.0
			ang = base + slot_ang[i]
		vel[i] = u0
		prev[i] = p
		pos[i] = q
		buf[k] = p.x
		buf[k + 3] = q.x
		buf[k + 8] = p.y
		buf[k + 11] = q.y
		buf[k + 12] = ang
		buf[k + 13] = mv
		buf[k + 14] = slot_dep[i]
		buf[k + 15] = seeds[i]
		k += STRIDE
	dev = sum / maxf(1.0, n)
