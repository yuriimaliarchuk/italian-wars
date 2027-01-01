extends RefCounted
## Об'ємні бійці й коні, зліплені кодом. Кістки рухає шейдер (soldier_pose.gdshaderinc), тому тисячі людей коштують дешево.
## Що їде у вершині: COLOR.rgb — колір, COLOR.a — наскільки фарбувати в колір загону;
## UV.x — кістка, UV.y — варіант (не в кожного шолом чи борода); UV2.x — метал + 2 * візерунок, UV2.y — шорсткість.

enum { BODY, HEAD, LTHIGH, LSHIN, RTHIGH, RSHIN, LUP, LFORE, RUP, RFORE, WEAPON, SHIELD, HORSE = 20, NECK = 21, FLU = 22, FLL, FRU, FRL, BLU, BLL, BRU, BRL, TAIL, MUZZLE, HOOF, TAIL2 = 36 }
const SKIN := Color("#c99772")
const STEEL := Color("#aab0b8")
const DARK := Color("#3a2c22")
const LEATHER := Color("#6b4a2e")
const LINEN := Color("#ddd2ba")
const WOOD := Color("#7a5636")

const Fine := preload("res://scripts/view/soldier_fine.gd")      # зблизька: складки, лати, обличчя
const Own := preload("res://scripts/view/own_model.gd")
const OWN_TRIS := [900, 400, 120, 40]      # скільки трикутників лишаємо чужій моделі на кожній докладності
const BODY_TRIS := [3000, 1100, 420, 220]  # те саме для цілої фігури
const HEADS := 4                           # скільки різних голів і тіл може бути в одному строю
const BODIES := 3
# Манекен стоїть, відвівши руки: звідси плече дивиться вниз і вбік. Плече й лікоть — як у soldier_pose.gdshaderinc (arm).
const ARM_OUT := 0.6
const SHOULDER := Vector3(0.205, 1.41, 0.0)
const ELBOW := 0.285

static var _cache := {}
var v := PackedVector3Array()
var nn := PackedVector3Array()
var cc := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var ix := PackedInt32Array()
# «пензель»: чим зараз ліпимо
var bone := 0
var variant := 0
var col := Color.WHITE
var tint := 0.0
var metal := 0.0
var rough := 0.9
var pat := 0
var based_reiter := false
var who := ""       # captain, drummer, fifer, horner, captain_horse, trumpeter: замість зброї — своє
var folk := ""     # формація, якщо для неї зліплено свій убір (models/hat_landsknecht.glb)
var q := 0          # 0 — зблизька … 3 — дуже далеко


func brush(b: int, c: Color, t := 0.0, m := 0.0, r := 0.9, p := 0, va := 0) -> void:
	bone = b
	col = c
	tint = t
	metal = m
	rough = r
	pat = p
	variant = va


func _put(p: Vector3, n: Vector3, k := 1.0) -> void:
	v.append(p)
	nn.append(n.normalized())
	cc.append(Color(col.r * k, col.g * k, col.b * k, tint))
	uv.append(Vector2(bone, variant))
	uv2.append(Vector2(metal + 2.0 * pat, rough))


## Тіло обертання вздовж осі a→b. prof: [[частка шляху, радіус], …]. sx, sz — сплющення.
func lathe(a: Vector3, b: Vector3, prof: Array, seg: int, sx := 1.0, sz := 1.0, dark := 1.0) -> void:
	seg = maxi(3, [seg, int(seg * 0.65), int(seg * 0.45), 3][q])
	if q >= 2 and prof.size() > 4:
		# здалеку досить кожної другої точки силуету
		var few: Array = []
		for i in prof.size():
			if i % 2 == 0 or i == prof.size() - 1:
				few.append(prof[i])
		prof = few
	var ax := b - a
	var y := ax.normalized()
	var x := (Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.BACK)
	x = (x - y * x.dot(y)).normalized()
	var z := x.cross(y)
	var base := v.size()
	var m := prof.size()
	for i in m:
		var r: float = prof[i][1]
		var p0 := a + ax * float(prof[i][0])
		var i0 := maxi(0, i - 1)
		var i1 := mini(m - 1, i + 1)
		var dr: float = prof[i1][1] - prof[i0][1]
		var dl: float = (prof[i1][0] - prof[i0][0]) * ax.length()
		for j in seg + 1:
			var t := TAU * j / seg
			var o := x * cos(t) * sx + z * sin(t) * sz
			var no := x * cos(t) / maxf(sx, 0.05) + z * sin(t) / maxf(sz, 0.05)
			_put(p0 + o * r, no.normalized() * maxf(absf(dl), 0.001) - y * dr, lerpf(dark, 1.0, float(i) / maxf(1, m - 1)))
	for i in m - 1:
		for j in seg:
			var k := base + i * (seg + 1) + j
			ix.append_array([k, k + 1, k + seg + 1, k + 1, k + seg + 2, k + seg + 1])


func tube(a: Vector3, b: Vector3, ra: float, rb: float, seg := 8, dark := 1.0) -> void:
	lathe(a, b, [[0.0, 0.0], [0.0, ra], [1.0, rb], [1.0, 0.0]], seg, 1.0, 1.0, dark)


func ball(c: Vector3, r: Vector3, seg := 9, rows := 6) -> void:
	rows = maxi(2, [rows, rows - 2, 3, 2][q])
	var prof: Array = []
	for i in rows + 1:
		var t := PI * i / rows
		prof.append([0.5 - cos(t) * 0.5, sin(t)])
	lathe(c - Vector3(0, r.y, 0), c + Vector3(0, r.y, 0), prof, seg, r.x, r.z)


func box(c: Vector3, s: Vector3, rot := Basis.IDENTITY) -> void:
	for d in 3:
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[d] = sg
			var a := Vector3.ZERO
			a[(d + 1) % 3] = 1.0
			var b := n.cross(a)
			var k := v.size()
			for o in [-a - b, a - b, a + b, -a + b]:
				_put(c + rot * ((n + o) * s * 0.5), rot * n)
			ix.append_array([k, k + 2, k + 1, k, k + 3, k + 2])


## Пласка фігура (лезо), товщиною th. pts — у площині yz.
func blade(pts: Array, th: float) -> void:
	for s in [-1.0, 1.0]:
		var k := v.size()
		for p in pts:
			_put(Vector3(s * th, p.x, p.y), Vector3(s, 0.15, 0.1))
		for i in range(1, pts.size() - 1):
			ix.append_array([k, k + i, k + i + 1] if s > 0.0 else [k, k + i + 1, k + i])


func commit() -> ArrayMesh:
	# обхід кожного трикутника звіряємо з нормаллю, щоб нічого не вивернулось
	for i in range(0, ix.size(), 3):
		var g := (v[ix[i + 1]] - v[ix[i]]).cross(v[ix[i + 2]] - v[ix[i]])
		if g.dot(nn[ix[i]] + nn[ix[i + 1]] + nn[ix[i + 2]]) > 0.0:
			var t := ix[i + 1]
			ix[i + 1] = ix[i + 2]
			ix[i + 2] = t
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = ix
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return me


## kind: pike, shot, sword, halberd, gun, gendarme, reiter. lod: 0…3.
static func make(kind: String, lod: int, type := "") -> ArrayMesh:
	if not Own.for_folk(type):
		type = ""
	var key := kind + str(lod) + type
	if not _cache.has(key):
		var m = load("res://scripts/view/soldier_mesh.gd").new()
		m.q = lod
		m.folk = type
		var base: String = {"captain": "halberd", "drummer": "sword", "fifer": "sword", "horner": "sword", "ensign": "sword", "cornet": "gendarme", "captain_horse": "gendarme", "trumpeter": "reiter"}.get(kind, kind)
		if "@" in kind:
			base = kind.get_slice("@", 1)
			kind = kind.get_slice("@", 0)
		m.who = kind if base != kind else ""
		m.based_reiter = base == "reiter"
		if base in ["gendarme", "reiter"] and kind != "afoot":
			m._horse(base == "gendarme")
		if kind != "led":          # кінь драгуна, що чекає без вершника
			m._man(base)
		if m.who != "" and not m.easy():
			m._staff_dress(kind)
		_cache[key] = m.commit()
	return _cache[key]


## Легкі вершники: тіло рейтара, та без кіраси, зі своїм убором і зброєю.
const EASY := ["stradiot", "carbine", "ginete", "lancer", "croat", "bow", "crossbow", "cuirass", "swede", "dopp", "led"]
const MAIL := ["lancer", "cuirass", "dopp"]          # хто з них лишається в кірасі

func easy() -> bool:
	return who in EASY


func mail() -> bool:
	return not easy() or who in MAIL


func _man(kind: String) -> void:
	var rider := kind in ["gendarme", "reiter"]
	var plate := kind == "gendarme"
	var mine := not rider and _own_body(kind)      # тіло зліплено руками: свого вбрання не малюємо, лише спорядження
	var fine := q < 2 and not mine
	if fine:
		if plate:
			Fine.plate_legs(self)
			Fine.plate_torso(self)
		else:
			Fine.legs(self, kind)
			Fine.torso(self, kind)
	# --- ноги: пишні штани до коліна, панчохи, черевики ---
	for s in ([] if mine or fine else [-1.0, 1.0]):
		var up := LTHIGH if s < 0 else RTHIGH
		var lo := LSHIN if s < 0 else RSHIN
		var x: float = 0.105 * s
		if plate:
			brush(up, STEEL, 0.0, 0.9, 0.35)
			lathe(Vector3(x, 0.96, 0), Vector3(x, 0.50, 0), [[0, 0.11], [0.5, 0.10], [0.9, 0.075], [1.0, 0.085]], 8)
			brush(lo, STEEL, 0.0, 0.9, 0.35)
			lathe(Vector3(x, 0.54, 0), Vector3(x, 0.06, 0), [[0, 0.08], [0.1, 0.07], [0.45, 0.075], [0.9, 0.05], [1, 0.06]], 8)
			box(Vector3(x, 0.05, 0.06), Vector3(0.10, 0.09, 0.27))
		else:
			brush(up, Color(0.62, 0.62, 0.62), 1.0, 0.0, 0.95, 1)
			lathe(Vector3(x, 0.98, 0), Vector3(x, 0.50, 0), [[0, 0.09], [0.22, 0.135], [0.62, 0.145], [0.88, 0.10], [1.0, 0.065]], 9)
			brush(lo, LINEN if kind != "reiter" else DARK, 0.0, 0.0, 0.95, 2)
			lathe(Vector3(x, 0.54, 0), Vector3(x, 0.08, 0), [[0, 0.062], [0.3, 0.066], [0.85, 0.042], [1, 0.045]], 7)
			brush(lo, DARK, 0.0, 0.0, 0.7)
			if kind == "reiter":
				lathe(Vector3(x, 0.62, 0), Vector3(x, 0.05, 0), [[0, 0.10], [0.25, 0.075], [0.85, 0.055], [1, 0.06]], 8)
			box(Vector3(x, 0.045, 0.05), Vector3(0.095, 0.09, 0.26))
	# --- тулуб ---
	if fine:
		pass
	elif plate:
		brush(BODY, STEEL, 0.0, 0.9, 0.33)
		lathe(Vector3(0, 0.90, 0), Vector3(0, 1.50, 0), [[0, 0.0], [0, 0.23], [0.12, 0.21], [0.25, 0.165], [0.55, 0.205], [0.85, 0.20], [0.97, 0.10], [1, 0.0]], 12, 1.0, 0.80)
		brush(BODY, Color(0.75, 0.75, 0.75), 1.0, 0.0, 0.95, 1)     # спідничка в кольорах роти
		lathe(Vector3(0, 0.70, 0), Vector3(0, 0.98, 0), [[0, 0.27], [0.6, 0.22], [1, 0.17]], 12, 1.0, 0.95, 0.7)
	elif not mine:
		brush(BODY, Color(0.66, 0.66, 0.66), 1.0, 0.0, 0.95, 3)
		lathe(Vector3(0, 0.86, 0), Vector3(0, 1.50, 0), [[0, 0.0], [0, 0.195], [0.14, 0.165], [0.28, 0.155], [0.62, 0.195], [0.85, 0.185], [0.96, 0.09], [1, 0.0]], 12, 1.0, 0.74, 0.8)
		brush(BODY, LEATHER.darkened(0.3), 0.0, 0.0, 0.6)
		lathe(Vector3(0, 0.985, 0), Vector3(0, 1.035, 0), [[0, 0.175], [1, 0.172]], 10, 1.0, 0.78)
		# кіраса: у пікінерів перших рядів, у рейтарів — у всіх
		if kind in ["pike", "halberd", "reiter"] and mail():
			brush(BODY, STEEL if kind != "reiter" or who == "lancer" else Color("#4a4d52"), 0.0, 0.85, 0.38, 0, 20 if kind != "reiter" else 0)
			lathe(Vector3(0, 1.02, 0.012), Vector3(0, 1.48, 0.0), [[0, 0.18], [0.12, 0.172], [0.55, 0.215], [0.86, 0.19], [1.0, 0.09]], 12, 1.0, 0.80)
			lathe(Vector3(0, 0.84, 0.0), Vector3(0, 1.04, 0.0), [[0, 0.235], [0.5, 0.21], [1, 0.17]], 12, 1.0, 0.82)
	if q < 2 and not mine and not fine:
		# комір: ряса або гофрований «млинець»
		brush(BODY, LINEN, 0.0, 0.0, 1.0)
		lathe(Vector3(0, 1.485, 0.01), Vector3(0, 1.54, 0.01), [[0, 0.07], [0.5, 0.115], [1, 0.08]], 10)
	if who == "bow" and q < 2:          # сагайдак із болтами на поясі
		brush(BODY, LEATHER, 0.0, 0.0, 0.7)
		tube(Vector3(0.20, 0.72, 0.02), Vector3(0.23, 1.02, 0.05), 0.050, 0.060, 7)
		brush(BODY, WOOD, 0.0, 0.0, 0.7)
		for i in 4:
			tube(Vector3(0.20 + 0.02 * (i % 2), 0.95, 0.01 + 0.025 * i), Vector3(0.21 + 0.02 * (i % 2), 1.10, 0.02 + 0.025 * i), 0.006, 0.006, 4)
	if kind == "shot" and q < 2 and who != "bow":
		# бандольєра з дванадцятьма зарядами
		brush(BODY, LEATHER, 0.0, 0.0, 0.7)
		for i in 9:
			var a := lerpf(-0.9, 1.0, i / 8.0)
			var p := Vector3(a * 0.17, 1.42 - (i / 8.0) * 0.40, 0.155 - absf(a) * 0.055)
			box(p, Vector3(0.055, 0.055, 0.02), Basis(Vector3.BACK, -0.9))
			if i % 2 == 0:
				tube(p + Vector3(0, -0.01, 0.022), p + Vector3(0, -0.085, 0.026), 0.015, 0.013, 5)
		ball(Vector3(0.20, 0.93, 0.05), Vector3(0.05, 0.08, 0.035), 7, 4)
	if kind in ["shot", "pike", "reiter", "halberd"] and q < 2:
		# шпага на боці
		if fine:
			Fine.side_sword(self)
	if kind in ["shot", "pike", "reiter", "halberd"] and q < 2 and not fine:
		brush(BODY, DARK, 0.0, 0.0, 0.6)
		tube(Vector3(-0.19, 0.98, 0.04), Vector3(-0.27, 0.36, -0.32), 0.017, 0.010, 5)
		brush(BODY, STEEL, 0.0, 0.9, 0.35)
		tube(Vector3(-0.19, 0.98, 0.04), Vector3(-0.165, 1.11, 0.12), 0.012, 0.018, 5)
	# --- голова ---
	if not plate and _own_head(kind):
		_arms(kind, plate, mine)
		return
	if fine:
		if not plate:
			Fine.head(self)
		_headgear(kind)
		_arms(kind, plate, mine)
		return
	brush(HEAD, SKIN, 0.0, 0.0, 0.75)
	tube(Vector3(0, 1.46, 0), Vector3(0, 1.60, 0.01), 0.055, 0.052, 7)
	ball(Vector3(0, 1.655, 0.012), Vector3(0.083, 0.115, 0.098), 10, 7)
	if q == 0:
		tube(Vector3(0, 1.675, 0.10), Vector3(0, 1.635, 0.128), 0.010, 0.017, 5)
		brush(HEAD, Color("#2a1c14"))
		for s in [-1.0, 1.0]:
			box(Vector3(0.033 * s, 1.678, 0.101), Vector3(0.021, 0.011, 0.01))
	if not plate:
		brush(HEAD, Color("#4a3220"), 0.0, 0.0, 1.0, 6)
		ball(Vector3(0, 1.655, -0.026), Vector3(0.089, 0.108, 0.082), 8, 5)
	if q < 2 and not plate:
		brush(HEAD, Color("#4a3220"), 0.0, 0.0, 1.0, 6, 31)
		ball(Vector3(0, 1.585, 0.062), Vector3(0.062, 0.058, 0.055), 7, 4)
		brush(HEAD, Color("#4a3220"), 0.0, 0.0, 1.0, 6, 12)
		ball(Vector3(0, 1.69, -0.018), Vector3(0.094, 0.10, 0.10), 8, 5)
	_headgear(kind)
	_arms(kind, plate, mine)


## Руки й те, що в них.
func _arms(kind: String, plate: bool, mine: bool) -> void:
	var fine := q < 2 and not mine
	if fine and plate:
		Fine.plate_arms(self)
	elif fine:
		Fine.arms(self, kind)
	for s in ([] if mine or fine else [-1.0, 1.0]):
		var up := LUP if s < 0 else RUP
		var lo := LFORE if s < 0 else RFORE
		if plate:
			brush(up, STEEL, 0.0, 0.9, 0.33)
			lathe(Vector3(0, 0.07, 0), Vector3(0, -0.29, 0), [[0, 0.0], [0.08, 0.085], [0.25, 0.10], [0.42, 0.065], [1, 0.058]], 8)
			brush(lo, STEEL, 0.0, 0.9, 0.33)
			lathe(Vector3(0, 0.02, 0), Vector3(0, -0.31, 0), [[0, 0.065], [0.3, 0.055], [0.78, 0.05], [0.85, 0.06], [1, 0.03]], 8)
		else:
			brush(up, Color(0.72, 0.72, 0.72), 1.0, 0.0, 0.95, 1)
			lathe(Vector3(0, 0.06, 0), Vector3(0, -0.30, 0), [[0, 0.0], [0.08, 0.062], [0.35, 0.088], [0.7, 0.078], [1, 0.05]], 8)
			brush(lo, Color(0.66, 0.66, 0.66), 1.0, 0.0, 0.95, 3)
			lathe(Vector3(0, 0.01, 0), Vector3(0, -0.23, 0), [[0, 0.052], [0.4, 0.055], [1, 0.038]], 7)
			brush(lo, SKIN if kind != "reiter" else LEATHER, 0.0, 0.0, 0.8)
			ball(Vector3(0, -0.275, 0), Vector3(0.038, 0.055, 0.042), 6, 4)
	_weapon(kind)


## Капітан: шарф через плече, капелюх із великим пером, клинок. Музика: барабан, флейта, ріг, сурма з прапорцем.
func _staff_dress(kind: String) -> void:
	if kind == "afoot":          # вершник без коня: самі лати й меч
		brush(WEAPON, DARK)
		tube(Vector3(0, -0.09, 0), Vector3(0, 0.05, 0), 0.015, 0.015, 5)
		brush(WEAPON, STEEL.lightened(0.15), 0.0, 0.95, 0.25)
		tube(Vector3(0, 0.055, -0.10), Vector3(0, 0.055, 0.10), 0.010, 0.010, 4)
		lathe(Vector3(0, 0.05, 0), Vector3(0, 0.98, 0), [[0, 0.024], [0.85, 0.017], [1, 0.0]], 4, 0.3, 1.0)
		return
	var gold := Color("#d9a93a")
	if not kind in ["captain_horse", "trumpeter", "cornet"]:
		brush(HEAD, Color("#2c211a"), 0.0, 0.0, 0.95)
		lathe(Vector3(0, 1.74, 0), Vector3(0, 1.93, -0.02), [[0, 0.0], [0, 0.25], [0.05, 0.245], [0.10, 0.11], [0.75, 0.098], [0.97, 0.08], [1, 0.0]], 12)
	brush(HEAD, Color(1, 1, 1) if kind.begins_with("captain") else Color(0.95, 0.95, 0.95), 0.0 if kind.begins_with("captain") else 1.0, 0.0, 1.0)
	var up := 0.12 if kind in ["captain_horse", "cornet"] and not based_reiter else 0.0
	lathe(Vector3(0.09, 1.82 + up, 0.05), Vector3(0.11, 2.12 + up, -0.42), [[0, 0.015], [0.3, 0.085], [0.75, 0.08], [1, 0.0]], 7, 0.6, 1.5)
	if kind.begins_with("captain"):
		brush(BODY, gold, 0.0, 0.0, 0.7)
		for i in 9:
			var a := i / 8.0
			box(Vector3(lerpf(0.17, -0.19, a), lerpf(1.46, 1.0, a), 0.185 - absf(a - 0.5) * 0.10), Vector3(0.085, 0.10, 0.03), Basis(Vector3.BACK, -0.9))
		ball(Vector3(-0.22, 0.96, 0.06), Vector3(0.07, 0.10, 0.06), 6, 4)
	if kind == "captain":
		brush(WEAPON, WOOD, 0.0, 0.0, 0.7)
		tube(Vector3(0, -0.10, 0), Vector3(0, 0.05, 0), 0.017, 0.017, 5)
		brush(WEAPON, gold, 0.0, 0.9, 0.3)
		tube(Vector3(0, 0.055, -0.12), Vector3(0, 0.055, 0.12), 0.014, 0.014, 5)
		brush(WEAPON, STEEL.lightened(0.2), 0.0, 0.95, 0.22)
		lathe(Vector3(0, 0.05, 0), Vector3(0, 1.10, 0), [[0, 0.026], [0.85, 0.018], [1, 0.0]], 4, 0.3, 1.0)
	elif kind in ["drummer", "fifer"]:
		var r := 0.21 if kind == "drummer" else 0.29          # у ландскнехтів барабан завбільшки з бочку
		var c := Vector3(-0.06, 0.92, 0.13 + r)
		var h := 0.20 if kind == "drummer" else 0.27
		brush(BODY, Color(0.95, 0.95, 0.95), 1.0, 0.0, 0.8)
		tube(c - Vector3(0, h, 0), c + Vector3(0, h, 0), r, r, 14)
		brush(BODY, LINEN.lightened(0.2), 0.0, 0.0, 0.8)
		tube(c + Vector3(0, h, 0), c + Vector3(0, h + 0.015, 0), r * 0.94, r * 0.94, 14)
		brush(BODY, WOOD, 0.0, 0.0, 0.7)
		for y in [-h, h]:
			lathe(c + Vector3(0, y - 0.025, 0), c + Vector3(0, y + 0.025, 0), [[0, r * 1.05], [1, r * 1.05]], 14)
		brush(WEAPON, WOOD.lightened(0.3), 0.0, 0.0, 0.7)
		tube(Vector3(0, -0.05, 0), Vector3(0, 0.36, 0), 0.013, 0.010, 5)
	elif kind == "horner":
		# ріг дикого бика через плече
		brush(BODY, Color("#d8c9a0"), 0.0, 0.0, 0.5)
		for i in 7:
			var a0 := lerpf(-1.1, 1.7, i / 7.0)
			var a1 := lerpf(-1.1, 1.7, (i + 1) / 7.0)
			tube(Vector3(0.10 + cos(a0) * 0.30, 1.28 + sin(a0) * 0.30, 0.24), Vector3(0.10 + cos(a1) * 0.30, 1.28 + sin(a1) * 0.30, 0.24), lerpf(0.095, 0.02, i / 7.0), lerpf(0.095, 0.02, (i + 1) / 7.0), 8)
		brush(BODY, gold, 0.0, 0.9, 0.3)
		ball(Vector3(0.236, 1.013, 0.24), Vector3(0.10, 0.05, 0.10), 9, 4)
	elif kind == "trumpeter":
		brush(WEAPON, gold, 0.0, 0.9, 0.28)
		tube(Vector3(0, -0.05, 0), Vector3(0, 0.80, 0), 0.014, 0.018, 7)
		lathe(Vector3(0, 0.80, 0), Vector3(0, 1.0, 0), [[0, 0.018], [0.6, 0.045], [1, 0.10]], 9)
		brush(WEAPON, Color(1, 1, 1), 1.0, 0.0, 0.95)
		blade([Vector2(0.15, 0.02), Vector2(0.15, 0.42), Vector2(0.68, 0.42), Vector2(0.68, 0.02)], 0.008)


func _headgear(kind: String) -> void:
	if who in ["captain", "drummer", "fifer", "horner", "ensign"]:
		return
	if kind == "gendarme":
		if q < 2:
			Fine.armet(self)
		else:
			brush(HEAD, STEEL, 0.0, 0.9, 0.3)
			ball(Vector3(0, 1.67, 0.0), Vector3(0.115, 0.145, 0.135), 11, 7)
			lathe(Vector3(0, 1.45, 0), Vector3(0, 1.60, 0.01), [[0, 0.13], [0.5, 0.10], [1, 0.105]], 10)
		if q < 2:
			brush(HEAD, Color(0.72, 0.72, 0.72), 0.97, 0.0, 1.0)
			# султан: вигинається вгору й спадає назад
			loft(_spine([[Vector3(0, 1.80, -0.06), 0.015, 0.015], [Vector3(0, 1.90, -0.12), 0.040, 0.030], [Vector3(0, 1.935, -0.22), 0.058, 0.036], [Vector3(0, 1.89, -0.33), 0.055, 0.032], [Vector3(0, 1.78, -0.41), 0.036, 0.022], [Vector3(0, 1.68, -0.44), 0.004, 0.004]]), 7)
		return
	if _own("head", 0):          # зліплено один убір для всіх (обличчя в ньому нема)
		return
	# 10: моріон, 11: капелюх із пером, 12: сама чуприна (вище), 13: кабасет
	if who == "croat":          # хутряна шапка з суконним верхом
		brush(HEAD, Color("#3a281c"), 0.0, 0.0, 1.0, 6)
		lathe(Vector3(0, 1.70, 0), Vector3(0, 1.80, 0), [[0, 0.0], [0, 0.120], [0.3, 0.138], [0.8, 0.132], [1, 0.10]], 12)
		brush(HEAD, Color(0.75, 0.75, 0.75), 1.0, 0.0, 1.0, 2)
		loft(_spine([[Vector3(0, 1.79, 0), 0.10, 0.10], [Vector3(0.03, 1.87, -0.03), 0.075, 0.07], [Vector3(0.09, 1.88, -0.11), 0.045, 0.04], [Vector3(0.14, 1.79, -0.15), 0.01, 0.01]]), 8)
		return
	if who == "cuirass":          # глухий чорний шолом із козирком і гребенем
		var iron := Color("#3f4248")
		brush(HEAD, iron, 0.0, 0.9, 0.34)
		ball(Vector3(0, 1.685, -0.005), Vector3(0.118, 0.142, 0.135), 13, 8)
		lathe(Vector3(0, 1.45, 0), Vector3(0, 1.60, 0.005), [[0, 0.135], [0.45, 0.104], [1, 0.108]], 12)
		if q < 2:
			box(Vector3(0, 1.805, -0.02), Vector3(0.014, 0.05, 0.20))
			box(Vector3(0, 1.738, 0.125), Vector3(0.17, 0.012, 0.09), Basis(Vector3.RIGHT, 0.25))
			brush(HEAD, Color("#101114"), 0.0, 0.2, 0.8)
			box(Vector3(0, 1.700, 0.124), Vector3(0.125, 0.012, 0.022))
			for i in 3:
				box(Vector3(0, 1.655 - i * 0.022, 0.126 - i * 0.004), Vector3(0.06, 0.006, 0.018))
		return
	if who == "swede":          # крислатий повстяний капелюх, поля загнуто збоку
		brush(HEAD, Color("#55483a"), 0.0, 0.0, 1.0, 2)
		if q < 2:
			Fine.hat(self)
		else:
			lathe(Vector3(0, 1.735, 0), Vector3(0, 1.90, -0.02), [[0, 0.0], [0, 0.21], [0.05, 0.205], [0.10, 0.10], [0.75, 0.088], [0.97, 0.07], [1, 0.0]], 12)
		return
	if who == "stradiot":          # високий повстяний капелюх без крис
		brush(HEAD, Color("#5a2a22"), 0.35, 0.0, 1.0, 2)
		lathe(Vector3(0, 1.70, 0), Vector3(0, 1.985, -0.035), [[0, 0.0], [0, 0.108], [0.08, 0.116], [0.18, 0.108], [0.7, 0.090], [0.95, 0.070], [1, 0.0]], 12)
		return
	var hel := STEEL if kind != "reiter" or who == "lancer" else Color("#55585e")
	brush(HEAD, hel, 0.0, 0.85, 0.36, 0, 10)
	if not _own("morion", 10):
		if q < 2:
			Fine.morion(self)
		else:
			_morion()
	brush(HEAD, hel, 0.0, 0.85, 0.4, 0, 13)
	if not _own("cabasset", 13) and q < 2:
		Fine.cabasset(self)
	elif Own.variants("cabasset", folk, "", 1).is_empty():
		lathe(Vector3(0, 1.69, 0), Vector3(0, 1.90, -0.01), [[0, 0.165], [0.06, 0.16], [0.10, 0.11], [0.5, 0.098], [0.85, 0.035], [1, 0.0]], 11, 0.86, 1.05)
	brush(HEAD, Color("#4b3b2c"), 0.15, 0.0, 0.95, 2, 11)
	if _own("hat", 11):
		return
	if q < 2:
		Fine.hat(self)
	else:
		lathe(Vector3(0, 1.735, 0), Vector3(0, 1.90, -0.02), [[0, 0.0], [0, 0.21], [0.05, 0.205], [0.10, 0.10], [0.75, 0.088], [0.97, 0.07], [1, 0.0]], 12)
	if q < 2:
		brush(HEAD, Color(0.95, 0.92, 0.85), 0.35, 0.0, 1.0, 0, 11)
		loft(_spine([[Vector3(0.10, 1.78, 0.05), 0.010, 0.010], [Vector3(0.115, 1.88, -0.02), 0.030, 0.030], [Vector3(0.13, 1.92, -0.12), 0.040, 0.034], [Vector3(0.14, 1.88, -0.23), 0.036, 0.028], [Vector3(0.145, 1.79, -0.30), 0.004, 0.004]]), 6)


## Убір, зліплений руками: спершу для цієї формації, далі — спільний. Повертає, чи знайшовся.
func _own(slot: String, va: int) -> bool:
	var all := Own.variants(slot, folk, "", 1)
	if all.is_empty():
		return false
	variant = va
	pat = 0
	if slot in ["hat", "head"]:
		metal = 0.0
		rough = 0.95
	_wear(all[0], OWN_TRIS[q], {HEAD: []})
	return true


## Цілі голови: ті, де зліплено й обличчя (модель сягає підборіддя). Кілька різних — діляться між бійцями порівну.
func _own_head(kind: String) -> bool:
	if who != "":          # у старшин і музики свої капелюхи
		return false
	var all := Own.variants("head", folk, kind, HEADS).filter(func(m): return Array(m["v"]).any(func(p): return p.y < 1.58))
	for i in all.size():
		variant = 0 if all.size() == 1 else 50 + all.size() * 10 + i
		pat = 0
		metal = 0.0
		rough = 0.85
		# тіло, яке лишилось у файлі голови, відкидаємо: воно — окремий файл
		_wear(all[i], OWN_TRIS[q] * 2, {HEAD: [[Vector3.UP, 1.47]]})
	return not all.is_empty()


## Ціла фігура: гра сама ріже її по суглобах. Біля суглоба шматки заходять один на один, щоб на згині не світилась діра.
func _own_body(kind: String) -> bool:
	var all := Own.variants("body", folk, kind, BODIES)
	for i in all.size():
		variant = 0 if all.size() == 1 else 150 + all.size() * 10 + i
		pat = 8
		metal = 0.0
		rough = 0.95
		_wear(all[i], BODY_TRIS[q], cuts())
	return not all.is_empty()


## Де проходять розрізи: для кожної кістки — площини (нормаль, зсув), по той бік яких вона живе. Сусідні шматки трохи заходять один на один.
## Голову (вище коміра) відкидаємо: вона — окремий файл.
static func cuts() -> Dictionary:
	var out := {BODY: [[Vector3.UP, 0.86], [Vector3.DOWN, -1.55]]}
	for s: float in [-1.0, 1.0]:
		var rt := s > 0.0
		# шов рукава: від плеча вниз і трохи вбік
		var seam := Vector3(s, 0.25, 0.0)
		var at := 0.17 + 0.25 * 1.42
		out[BODY].append([-seam, -(at + 0.015)])
		var collar := [Vector3(s, 0, 0), 0.135]      # комір лишається тулубові
		var down := Vector3(sin(ARM_OUT) * s, -cos(ARM_OUT), 0.0)
		var elbow := down.dot(Vector3(SHOULDER.x * s, SHOULDER.y, 0.0)) + ELBOW
		out[RUP if rt else LUP] = [[seam, at - 0.04], [Vector3.UP, 0.75], [Vector3.DOWN, -1.50], collar, [-down, -(elbow + 0.03)]]
		out[RFORE if rt else LFORE] = [[seam, at - 0.04], [Vector3.UP, 0.75], [Vector3.DOWN, -1.50], collar, [down, elbow - 0.03]]
		out[RTHIGH if rt else LTHIGH] = [[Vector3(s, 0, 0), -0.02], [Vector3.UP, 0.49], [Vector3.DOWN, -0.92], [-seam, -(at + 0.015)]]
		out[RSHIN if rt else LSHIN] = [[Vector3(s, 0, 0), -0.02], [Vector3.DOWN, -0.55]]
	return out


## Де стоїть кістка руки на манекені: у грі рука висить від початку координат донизу.
static func arm_at(b: int) -> Transform3D:
	var s := 1.0 if b in [RUP, RFORE] else -1.0
	var down := Vector3(sin(ARM_OUT) * s, -cos(ARM_OUT), 0.0)
	var y := -down
	var x := y.cross(Vector3.BACK).normalized()
	var at := Vector3(SHOULDER.x * s, SHOULDER.y, 0.0)
	return Transform3D(Basis(x, y, x.cross(y)), at + (down * ELBOW if b in [LFORE, RFORE] else Vector3.ZERO))


static var _sliced := {}

## Модель, порізана на кістки: [кістка, точки, нормалі, кольори, індекси]. У файлі x дивиться ліворуч (так у glTF), у нас — праворуч, тож віддзеркалюємо.
static func slice(m: Dictionary, most: int, by: Dictionary) -> Array:
	const FLIP := Vector3(-1, 1, 1)
	var tris: PackedInt32Array = Own.fit(m, most)
	var out: Array = []
	for b: int in by:
		var back := arm_at(b).affine_inverse() if b >= LUP and b <= RFORE else Transform3D.IDENTITY
		var ov := PackedVector3Array()
		var on := PackedVector3Array()
		var oc := PackedColorArray()
		var oi := PackedInt32Array()
		var map := {}
		for t in range(0, tris.size(), 3):
			var poly: Array = []
			var whole := true
			for k in 3:
				var i := tris[t + k]
				poly.append([(m["v"][i] as Vector3) * FLIP, (m["n"][i] as Vector3) * FLIP, m["c"][i], i])
			for pl in by[b]:
				var d: Array = poly.map(func(e): return (pl[0] as Vector3).dot(e[0]) - float(pl[1]))
				if d.min() >= 0.0:
					continue
				whole = false
				var kept: Array = []
				for k in poly.size():
					var a: Array = poly[k]
					var z: Array = poly[(k + 1) % poly.size()]
					var da: float = d[k]
					var dz: float = d[(k + 1) % poly.size()]
					if da >= 0.0:
						kept.append(a)
					if (da >= 0.0) != (dz >= 0.0):
						var u := da / (da - dz)
						kept.append([a[0].lerp(z[0], u), a[1].lerp(z[1], u), a[2] if u < 0.5 else z[2], -1])
				poly = kept
				if poly.size() < 3:
					break
			if poly.size() < 3:
				continue
			var ids: Array = []
			for e in poly:
				if e[3] < 0 or not map.has(e[3]):
					if e[3] >= 0:
						map[e[3]] = ov.size()
					ids.append(ov.size())
					ov.append(back * (e[0] as Vector3))
					on.append(back.basis * (e[1] as Vector3))
					oc.append(e[2])
				else:
					ids.append(map[e[3]])
			for k in range(1, ids.size() - 1):
				oi.append_array([ids[0], ids[k], ids[k + 1]])
		if not oi.is_empty():
			out.append([b, ov, on, oc, oi])
	return out


## Одягти модель. by — які кістки й де розрізи.
func _wear(m: Dictionary, most: int, by: Dictionary) -> void:
	var key := [m["v"].size(), hash(m["v"]), hash(m["c"]), most, by.keys()]
	if not _sliced.has(key):
		_sliced[key] = slice(m, most, by)
	var cloth := [metal, rough, pat]
	for part in _sliced[key]:
		bone = part[0]
		var base := v.size()
		for i in part[1].size():
			var c: Color = part[3][i]
			var hard := c.a < 0.0      # блакить: сталь
			col = c
			tint = maxf(0.0, c.a)
			metal = 0.9 if hard else float(cloth[0])
			rough = 0.36 if hard else float(cloth[1])
			pat = 0 if hard else int(cloth[2])
			_put(part[1][i], part[2][i])
		for i in part[4]:
			ix.append(base + i)


func _morion() -> void:
	lathe(Vector3(0, 1.70, 0), Vector3(0, 1.88, 0), [[0, 0.118], [0.35, 0.112], [0.75, 0.07], [1, 0.0]], 11, 0.88, 1.08)
	if q < 2:
		# криси моріона загнуті спереду й ззаду догори, гребінь — уздовж
		var k := v.size()
		var seg := 14 if q == 0 else 9
		for ring in 2:
			for j in seg + 1:
				var a := TAU * j / seg
				var r := 0.108 if ring == 0 else 0.172
				var z := cos(a)
				_put(Vector3(sin(a) * r * (0.9 if ring == 0 else 0.82), 1.705 + (0.0 if ring == 0 else 0.075 * z * z - 0.02), z * r * 1.18), Vector3(sin(a) * 0.3, 1.0, z * 0.3 * -1.0))
		for j in seg:
			ix.append_array([k + j, k + j + seg + 1, k + j + 1, k + j + 1, k + j + seg + 1, k + j + seg + 2])
		blade([Vector2(1.84, -0.11), Vector2(1.80, 0.12), Vector2(1.87, 0.10), Vector2(1.925, 0.0), Vector2(1.89, -0.09)], 0.006)


func _weapon(kind: String) -> void:
	if easy():
		kind = who
	elif who != "" and who != "captain_horse":
		return
	brush(WEAPON, WOOD, 0.0, 0.0, 0.7)
	match kind:
		"shot":
			lathe(Vector3(0, -0.02, 0), Vector3(0, 0.42, 0), [[0, 0.0], [0, 0.055], [0.4, 0.036], [0.7, 0.026], [1, 0.026]], 6, 0.55, 1.15)
			tube(Vector3(0, 0.36, 0.012), Vector3(0, 1.18, 0.012), 0.024, 0.020, 6)
			brush(WEAPON, Color("#5b5f66"), 0.0, 0.9, 0.42)
			tube(Vector3(0, 0.38, -0.02), Vector3(0, 1.45, -0.02), 0.021, 0.016, 6)
			if q < 2:
				box(Vector3(0.028, 0.42, 0.0), Vector3(0.02, 0.15, 0.04))
				tube(Vector3(0.035, 0.44, -0.01), Vector3(0.03, 0.40, -0.09), 0.007, 0.007, 4)
		"sword", "gendarme_sword":
			brush(WEAPON, DARK)
			tube(Vector3(0, -0.09, 0), Vector3(0, 0.05, 0), 0.015, 0.015, 5)
			brush(WEAPON, STEEL.lightened(0.15), 0.0, 0.95, 0.25)
			ball(Vector3(0, -0.11, 0), Vector3.ONE * 0.026, 5, 3)
			tube(Vector3(0, 0.055, -0.10), Vector3(0, 0.055, 0.10), 0.010, 0.010, 4)
			lathe(Vector3(0, 0.05, 0), Vector3(0, 0.98, 0), [[0, 0.024], [0.85, 0.017], [1, 0.0]], 4, 0.3, 1.0)
			# круглий щит — рондаш
			brush(SHIELD, STEEL, 0.0, 0.8, 0.42)
			lathe(Vector3(0, 0, 0.035), Vector3(0, 0, 0.105), [[0, 0.29], [0.3, 0.27], [0.75, 0.13], [1, 0.0]], 26)
			brush(SHIELD, WOOD)
			lathe(Vector3(0, 0, 0.034), Vector3(0, 0, 0.03), [[0, 0.285], [1, 0.0]], 10)
			brush(SHIELD, Color(0.7, 0.7, 0.7), 1.0, 0.2, 0.6)
			lathe(Vector3(0, 0, 0.062), Vector3(0, 0, 0.072), [[0, 0.225], [0.5, 0.225], [1, 0.19]], 26)
		"carbine":          # аркебуза, коротша за пішу
			lathe(Vector3(0, -0.02, 0), Vector3(0, 0.34, 0), [[0, 0.0], [0, 0.050], [0.4, 0.034], [0.7, 0.025], [1, 0.025]], 6, 0.55, 1.15)
			tube(Vector3(0, 0.30, 0.012), Vector3(0, 0.84, 0.012), 0.023, 0.019, 6)
			brush(WEAPON, Color("#5b5f66"), 0.0, 0.9, 0.42)
			tube(Vector3(0, 0.30, -0.02), Vector3(0, 1.02, -0.02), 0.020, 0.015, 6)
		"bow", "crossbow":          # арбалет: ложе, сталевий лук упоперек, тятива, стремено
			lathe(Vector3(0, -0.06, 0), Vector3(0, 0.78, 0), [[0, 0.0], [0, 0.034], [0.3, 0.030], [0.7, 0.026], [1, 0.022]], 6, 0.8, 1.2)
			brush(WEAPON, Color("#6a6e74"), 0.0, 0.9, 0.38)
			var arch := [Vector3(-0.40, 0.56, 0.0), Vector3(-0.24, 0.69, 0.0), Vector3(0, 0.74, 0.0), Vector3(0.24, 0.69, 0.0), Vector3(0.40, 0.56, 0.0)]
			for i in 4:
				tube(arch[i], arch[i + 1], 0.013 if i in [0, 3] else 0.018, 0.018 if i == 0 else (0.013 if i == 3 else 0.018), 5)
			if q < 2:
				tube(Vector3(-0.045, 0.80, 0), Vector3(0.045, 0.80, 0), 0.007, 0.007, 4)
				tube(Vector3(-0.045, 0.80, 0), Vector3(-0.045, 0.88, 0), 0.007, 0.007, 4)
				tube(Vector3(0.045, 0.80, 0), Vector3(0.045, 0.88, 0), 0.007, 0.007, 4)
				tube(Vector3(-0.045, 0.88, 0), Vector3(0.045, 0.88, 0), 0.007, 0.007, 4)
			brush(WEAPON, LINEN.darkened(0.25))
			tube(Vector3(-0.40, 0.56, 0.0), Vector3(0, 0.40, -0.025), 0.005, 0.005, 3)
			tube(Vector3(0.40, 0.56, 0.0), Vector3(0, 0.40, -0.025), 0.005, 0.005, 3)
		"ginete":          # тонкий спис
			tube(Vector3(0, -0.95, 0), Vector3(0, 1.45, 0), 0.014, 0.012, 6)
			brush(WEAPON, STEEL, 0.0, 0.9, 0.3)
			lathe(Vector3(0, 1.42, 0), Vector3(0, 1.66, 0), [[0, 0.013], [0.35, 0.036], [1, 0.0]], 4, 0.3, 1.0)
			# адарга: шкіряний щит серцем, на спині
			brush(BODY, Color("#7d5a36"), 0.0, 0.0, 0.8, 9)
			ball(Vector3(0, 1.17, -0.215), Vector3(0.20, 0.27, 0.030), 12, 7)
			brush(BODY, Color(0.8, 0.8, 0.8), 1.0, 0.0, 0.9)
			ball(Vector3(0, 1.22, -0.243), Vector3(0.055, 0.055, 0.010), 8, 4)
		"lancer":          # спис, коротший за жандармський, без щитка, з прапорцем
			tube(Vector3(0, -0.75, 0), Vector3(0, 2.05, 0), 0.020, 0.014, 6)
			brush(WEAPON, STEEL, 0.0, 0.9, 0.3)
			lathe(Vector3(0, 2.02, 0), Vector3(0, 2.24, 0), [[0, 0.015], [0.25, 0.026], [1, 0.0]], 4)
			brush(WEAPON, Color(1, 1, 1), 1.0, 0.0, 0.95)
			blade([Vector2(1.98, 0.02), Vector2(1.80, 0.02), Vector2(1.89, 0.27)], 0.006)
		"croat":          # короткий карабін; червоний плащ за плечима
			brush(BODY, Color("#8e241f"), 0.0, 0.0, 1.0, 2)
			ball(Vector3(0, 1.14, -0.13), Vector3(0.235, 0.36, 0.115), 11, 7)
			brush(WEAPON, WOOD, 0.0, 0.0, 0.7)
			lathe(Vector3(0, -0.02, 0), Vector3(0, 0.30, 0), [[0, 0.0], [0, 0.046], [0.4, 0.032], [0.7, 0.024], [1, 0.024]], 6, 0.55, 1.15)
			brush(WEAPON, Color("#5b5f66"), 0.0, 0.9, 0.42)
			tube(Vector3(0, 0.26, -0.015), Vector3(0, 0.74, -0.015), 0.018, 0.014, 6)
		"stradiot":          # легкий спис із вістрям на обох кінцях
			tube(Vector3(0, -1.05, 0), Vector3(0, 1.55, 0), 0.016, 0.014, 6)
			brush(WEAPON, STEEL, 0.0, 0.9, 0.3)
			lathe(Vector3(0, 1.52, 0), Vector3(0, 1.80, 0), [[0, 0.014], [0.3, 0.032], [1, 0.0]], 4, 0.35, 1.0)
			lathe(Vector3(0, -1.03, 0), Vector3(0, -1.22, 0), [[0, 0.014], [0.3, 0.026], [1, 0.0]], 4, 0.35, 1.0)
		"dopp":          # з кожних трьох двоє з алебардою, третій — із дворучним мечем
			var a0 := v.size()
			who = ""
			_weapon("halberd")
			who = "dopp"
			for i in range(a0, v.size()):
				uv[i].y = 81
			var a1 := v.size()
			var half := ix.size()
			for i in range(a0, a1):          # та сама алебарда ще раз: для другого з трьох
				v.append(v[i]); nn.append(nn[i]); cc.append(cc[i]); uv.append(Vector2(uv[i].x, 82)); uv2.append(uv2[i])
			for i in range(0, half):
				if ix[i] >= a0: ix.append(ix[i] + a1 - a0)
			brush(WEAPON, LEATHER.darkened(0.3), 0.0, 0.0, 0.7, 0, 80)
			tube(Vector3(0, -0.52, 0), Vector3(0, -0.06, 0), 0.016, 0.018, 6)
			brush(WEAPON, STEEL, 0.0, 0.9, 0.3, 0, 80)
			ball(Vector3(0, -0.56, 0), Vector3(0.034, 0.044, 0.034), 7, 5)
			tube(Vector3(0, -0.05, -0.25), Vector3(0, -0.05, 0.25), 0.011, 0.011, 5)
			ball(Vector3(0, -0.05, -0.26), Vector3.ONE * 0.022, 5, 3)
			ball(Vector3(0, -0.05, 0.26), Vector3.ONE * 0.022, 5, 3)
			brush(WEAPON, STEEL.lightened(0.15), 0.0, 0.95, 0.24, 0, 80)
			lathe(Vector3(0, -0.04, 0), Vector3(0, 1.22, 0), [[0, 0.022], [0.12, 0.022], [0.13, 0.034], [0.93, 0.026], [1, 0.0]], 4, 0.28, 1.0)
			blade([Vector2(0.10, 0.02), Vector2(0.20, 0.10), Vector2(0.16, 0.02)], 0.006)
			blade([Vector2(0.10, -0.02), Vector2(0.16, -0.02), Vector2(0.20, -0.10)], 0.006)
		"halberd":
			tube(Vector3(0, -0.75, 0), Vector3(0, 1.25, 0), 0.017, 0.015, 6)
			brush(WEAPON, STEEL.lightened(0.1), 0.0, 0.92, 0.28)
			lathe(Vector3(0, 1.22, 0), Vector3(0, 1.75, 0), [[0, 0.022], [0.3, 0.020], [1, 0.0]], 4)
			blade([Vector2(1.18, 0.015), Vector2(1.14, 0.19), Vector2(1.28, 0.235), Vector2(1.42, 0.19), Vector2(1.38, 0.015)], 0.006)
			blade([Vector2(1.24, -0.012), Vector2(1.34, -0.012), Vector2(1.22, -0.17)], 0.006)
		"gendarme":
			brush(WEAPON, Color(0.72, 0.72, 0.72), 0.9, 0.0, 0.7)
			lathe(Vector3(0, -0.8, 0), Vector3(0, 2.75, 0), [[0, 0.028], [0.19, 0.036], [0.21, 0.018], [0.24, 0.018], [0.255, 0.040], [0.6, 0.027], [1, 0.012]], 8)
			brush(WEAPON, STEEL, 0.0, 0.9, 0.3)
			lathe(Vector3(0, 0.08, 0), Vector3(0, 0.18, 0), [[0, 0.11], [1, 0.03]], 9)
			lathe(Vector3(0, 2.75, 0), Vector3(0, 2.95, 0), [[0, 0.022], [1, 0.0]], 5)
		"reiter", "cuirass", "swede":
			if who == "cuirass":          # чорні набедреники до коліна
				for s: float in [-1.0, 1.0]:
					brush(LTHIGH if s < 0 else RTHIGH, Color("#3f4248"), 0.0, 0.88, 0.36)
					lathe(Vector3(0.108 * s, 0.96, 0.01), Vector3(0.108 * s, 0.50, 0.01), [[0, 0.118], [0.3, 0.136], [0.7, 0.122], [0.92, 0.088], [1.0, 0.094]], 10)
				brush(WEAPON, WOOD, 0.0, 0.0, 0.7)
			tube(Vector3(0, -0.10, 0.04), Vector3(0, 0.10, 0.0), 0.022, 0.020, 6)
			ball(Vector3(0, -0.12, 0.05), Vector3.ONE * 0.036, 6, 4)
			brush(WEAPON, Color("#5b5f66"), 0.0, 0.9, 0.4)
			tube(Vector3(0, 0.06, 0), Vector3(0, 0.55, 0), 0.018, 0.014, 6)
		"gun":
			tube(Vector3(0, -0.9, 0), Vector3(0, 0.95, 0), 0.016, 0.016, 5)
			brush(WEAPON, LINEN.darkened(0.3))
			tube(Vector3(0, 0.9, 0), Vector3(0, 1.1, 0), 0.05, 0.05, 7)


## Тіло з кілець уздовж довільної лінії. rings: [середина, пів ширини, пів висоти (вектор), у скільки разів нижня половина більша].
func loft(rings: Array, seg: int, dark := 1.0) -> void:
	seg = maxi(3, [int(seg * 1.5), seg, int(seg * 0.5), int(seg * 0.4)][q])
	if q == 0 and rings.size() > 4:          # зблизька між кільцями ще по одному: кінь гладкий, а не з бочок
		var more: Array = []
		for i in rings.size() - 1:
			more.append(rings[i])
			var z: Array = [rings[maxi(0, i - 1)], rings[i], rings[i + 1], rings[mini(rings.size() - 1, i + 2)]]
			var mid: Array = []
			for k in rings[i].size():
				mid.append((z[1][k] + z[2][k]) * 0.5625 - (z[0][k] + z[3][k]) * 0.0625)
			more.append(mid)
		more.append(rings[-1])
		rings = more
	if q >= 2 and rings.size() > 5 - (q - 2) * 2:
		var few: Array = []
		for i in rings.size():
			if i % q == 0 or i == rings.size() - 1:
				few.append(rings[i])
		rings = few
	var pts: Array = []
	for r in rings:
		var row := PackedVector3Array()
		for j in seg:
			var t := TAU * j / seg + 0.0001
			var sn := sin(t)
			row.append(r[0] + Vector3(r[1] * cos(t), 0, 0) + r[2] * sn * (1.0 if sn > 0.0 else (r[3] if r.size() > 3 else 1.0)))
		pts.append(row)
	_grid(pts, rings.map(func(r): return r[0]), true, dark)


## Сітка точок зі згладженими нормалями, що дивляться від mids.
func _grid(pts: Array, mids: Array, closed: bool, dark := 1.0) -> void:
	var base := v.size()
	var m := pts.size()
	var n: int = pts[0].size()
	var w := n + 1 if closed else n
	for i in m:
		for j in w:
			var a: Vector3 = pts[i][(j + 1) % n] if closed else pts[i][mini(j + 1, n - 1)]
			var b: Vector3 = pts[i][(j + n - 1) % n] if closed else pts[i][maxi(j - 1, 0)]
			var p: Vector3 = pts[i][j % n]
			var nr: Vector3 = (a - b).cross(pts[mini(i + 1, m - 1)][j % n] - pts[maxi(i - 1, 0)][j % n])
			var out: Vector3 = p - mids[i]
			if nr.length() < 1e-6:
				nr = out if out.length() > 1e-4 else Vector3(0, 0, -1 if i == 0 else 1)
			nr = nr.normalized()
			if nr.dot(out) < 0.0:
				nr = -nr
			_put(p, nr, lerpf(dark, 1.0, clampf(nr.y * 0.7 + 0.8, 0.0, 1.0)))
	for i in m - 1:
		for j in w - 1:
			var k := base + i * w + j
			ix.append_array([k, k + 1, k + w, k + 1, k + w + 1, k + w])


## Кільця поперек хребта: лінія точок, пів ширини, пів товщини.
func _spine(line: Array, grow := 0.0) -> Array:
	var out: Array = []
	for i in line.size():
		var t: Vector3 = line[mini(i + 1, line.size() - 1)][0] - line[maxi(i - 1, 0)][0]
		var up := t.cross(Vector3.RIGHT).normalized()
		out.append([line[i][0], line[i][1] + grow, up * (line[i][2] + grow)])
	return out


## Тканина, перекинута через спину. rings: [z, верх, пів ширини, низ].
func _drape(rings: Array, seg: int) -> void:
	seg = [seg, 10, 8, 6][q]
	var pts: Array = []
	var mids: Array = []
	for i in rings.size():
		var r: Array = rings[i]
		var row := PackedVector3Array()
		for j in seg + 1:
			var a := j * 2.0 / seg - 1.0
			var sd := signf(a)
			a = absf(a)
			if a < 0.5:
				row.append(Vector3(sd * r[2] * sin(a * PI), 1.15 + (r[1] - 1.15) * cos(a * PI), r[0]))
			else:
				var w := (a - 0.5) * 2.0
				var hem: float = r[3] + (0.05 if i % 2 == 0 and q < 2 else 0.0)
				row.append(Vector3(sd * r[2] * (1.0 + 0.16 * w), lerpf(1.15, hem, w), r[0] * (1.0 + 0.03 * w)))
		pts.append(row)
		mids.append(Vector3(0, 1.0, r[0] * 0.8))
	_grid(pts, mids, false, 0.75)


func _horse(barded: bool) -> void:
	var coat := Color(0.55, 0.38, 0.25)
	var body := func(z: float, top: float, bot: float, hw: float) -> Array:
		var c := lerpf(bot, top, 0.52)
		return [Vector3(0, c, z), hw, Vector3(0, top - c, 0), (c - bot) / (top - c)]
	brush(HORSE, coat, 0.0, 0.0, 0.55, 4)
	loft([body.call(-0.93, 1.28, 1.16, 0.02), body.call(-0.90, 1.38, 1.03, 0.13), body.call(-0.80, 1.46, 0.95, 0.225), body.call(-0.62, 1.515, 0.92, 0.28), body.call(-0.42, 1.505, 0.93, 0.275), body.call(-0.20, 1.45, 0.88, 0.292), body.call(0.02, 1.435, 0.845, 0.300), body.call(0.22, 1.465, 0.835, 0.275), body.call(0.38, 1.515, 0.845, 0.245), body.call(0.54, 1.475, 0.88, 0.245), body.call(0.68, 1.36, 0.94, 0.215), body.call(0.77, 1.26, 1.01, 0.145), body.call(0.80, 1.18, 1.10, 0.02)], 14, 0.62)
	# шия й голова
	var neck := [[Vector3(0, 1.18, 0.44), 0.17, 0.27], [Vector3(0, 1.32, 0.60), 0.140, 0.235], [Vector3(0, 1.47, 0.72), 0.108, 0.195], [Vector3(0, 1.62, 0.81), 0.088, 0.162], [Vector3(0, 1.76, 0.89), 0.078, 0.135], [Vector3(0, 1.87, 0.96), 0.070, 0.110], [Vector3(0, 1.93, 1.02), 0.045, 0.06]]
	brush(NECK, coat, 0.0, 0.0, 0.55, 4)
	loft(_spine(neck), 10, 0.7)
	var hd := func(d: float, hw: float, hh: float) -> Array: return [Vector3(0, 1.925, 0.955).lerp(Vector3(0, 1.50, 1.36), d), hw, hh]
	var skull := [hd.call(0.0, 0.03, 0.03), hd.call(0.05, 0.066, 0.075), hd.call(0.18, 0.088, 0.115), hd.call(0.34, 0.086, 0.122), hd.call(0.50, 0.066, 0.094), hd.call(0.68, 0.052, 0.070), hd.call(0.84, 0.055, 0.066), hd.call(0.95, 0.048, 0.052), hd.call(1.0, 0.012, 0.014)]
	brush(MUZZLE, coat, 0.0, 0.0, 0.55, 4)
	loft(_spine(skull), 10, 0.75)
	if q < 3:
		for s in [-1.0, 1.0]:
			brush(MUZZLE, coat, 0.0, 0.0, 0.6, 4)
			lathe(Vector3(0.045 * s, 1.93, 0.965), Vector3(0.070 * s, 2.09, 0.985), [[0, 0.022], [0.35, 0.034], [0.75, 0.018], [1, 0.0]], 5, 1.0, 0.6)
			if q < 2:
				brush(MUZZLE, Color("#0d0a08"), 0.0, 0.0, 0.2)
				ball(Vector3(0.079 * s, 1.835, 1.095), Vector3(0.014, 0.022, 0.022), 6, 4)
				ball(Vector3(0.040 * s, 1.575, 1.345), Vector3(0.014, 0.018, 0.014), 5, 4)
	# грива: гребінь і пасма, що спадають на один бік
	brush(NECK, DARK, 0.0, 0.0, 0.9, 7)
	var crest := [Vector2(1.52, 0.40), Vector2(1.60, 0.535), Vector2(1.735, 0.655), Vector2(1.85, 0.775), Vector2(1.955, 0.90)]
	var fin: Array = crest.duplicate()
	for i in range(crest.size() - 1, -1, -1):
		fin.append(crest[i] + Vector2(-0.08, 0.05))
	for i in crest.size() - 1:
		blade([fin[i], fin[i + 1], fin[fin.size() - 2 - i], fin[fin.size() - 1 - i]], 0.022)
	if q < 3:
		var locks: int = [9, 7, 5][q]
		for i in locks:
			var a := i / float(locks - 1) * 3.99
			var c: Vector2 = crest[int(a)].lerp(crest[int(a) + 1], fposmod(a, 1.0))
			var ln := 0.27 - 0.02 * i * 7.0 / locks + 0.04 * (i % 2)
			lathe(Vector3(0.012, c.x - 0.01, c.y + 0.01), Vector3(0.125 - 0.006 * i, c.x - ln, c.y + 0.055), [[0, 0.02], [0.3, 0.050], [0.7, 0.042], [1, 0.0]], 5, 0.42 if q < 2 else 0.5, 1.15)
		brush(MUZZLE, DARK, 0.0, 0.0, 0.9, 7)
		lathe(Vector3(0, 1.96, 0.96), Vector3(0.015, 1.80, 1.155), [[0, 0.022], [0.4, 0.034], [1, 0.0]], 5, 1.0, 0.5)
	brush(TAIL, DARK, 0.0, 0.0, 0.9, 7)
	loft(_spine([[Vector3(0, 1.41, -0.84), 0.03, 0.03], [Vector3(0, 1.37, -0.935), 0.045, 0.045], [Vector3(0, 1.20, -0.985), 0.062, 0.060], [Vector3(0, 0.96, -1.0), 0.075, 0.066]]), 7)
	brush(TAIL2, DARK, 0.0, 0.0, 0.9, 7)
	loft(_spine([[Vector3(0, 1.03, -0.995), 0.066, 0.058], [Vector3(0, 0.80, -1.005), 0.082, 0.070], [Vector3(0, 0.60, -1.0), 0.062, 0.055], [Vector3(0, 0.42, -0.985), 0.006, 0.006]]), 7)
	# ноги: плече або стегно, п'ясток, копито
	var k := 0
	for z in [1.0, -1.0]:
		for s in [-1.0, 1.0]:
			var x: float = 0.15 * s
			var leg := func(y: float, zz: float, hz: float, hw: float, ox := 0.0) -> Array: return [Vector3(x + ox * s, y, zz), hw, Vector3(0, 0, hz)]
			brush(FLU + k * 2, coat, 0.0, 0.0, 0.55, 4)
			if z > 0:
				loft([leg.call(1.36, 0.46, 0.05, 0.02, 0.03), leg.call(1.22, 0.49, 0.150, 0.080, 0.03), leg.call(1.06, 0.50, 0.165, 0.090, 0.025), leg.call(0.93, 0.465, 0.122, 0.078, 0.01), leg.call(0.80, 0.48, 0.080, 0.062), leg.call(0.67, 0.505, 0.056, 0.047), leg.call(0.58, 0.525, 0.052, 0.046), leg.call(0.52, 0.532, 0.050, 0.045)], 8, 0.8)
				brush(FLL + k * 2, coat, 0.0, 0.0, 0.6, 4)
				loft([leg.call(0.57, 0.532, 0.050, 0.045), leg.call(0.50, 0.527, 0.046, 0.040), leg.call(0.42, 0.520, 0.036, 0.029), leg.call(0.24, 0.512, 0.034, 0.027), leg.call(0.16, 0.508, 0.045, 0.037), leg.call(0.12, 0.512, 0.040, 0.034)], 7)
			else:
				loft([leg.call(1.44, -0.56, 0.08, 0.02, 0.02), leg.call(1.28, -0.60, 0.225, 0.105, 0.03), leg.call(1.10, -0.60, 0.245, 0.120, 0.025), leg.call(0.94, -0.60, 0.185, 0.100, 0.015), leg.call(0.80, -0.655, 0.118, 0.070), leg.call(0.68, -0.735, 0.074, 0.050), leg.call(0.59, -0.790, 0.062, 0.043), leg.call(0.53, -0.800, 0.055, 0.042)], 8, 0.8)
				brush(FLL + k * 2, coat, 0.0, 0.0, 0.6, 4)
				loft([leg.call(0.60, -0.805, 0.050, 0.040), leg.call(0.52, -0.798, 0.052, 0.040), leg.call(0.42, -0.780, 0.041, 0.031), leg.call(0.25, -0.745, 0.037, 0.029), leg.call(0.16, -0.728, 0.047, 0.038), leg.call(0.12, -0.722, 0.042, 0.035)], 7)
			var hz0 := 0.51 if z > 0 else -0.725
			brush(HOOF + k, coat, 0.0, 0.0, 0.6, 4)
			loft([leg.call(0.17, hz0, 0.040, 0.034), leg.call(0.12, hz0 + 0.012, 0.038, 0.033), leg.call(0.075, hz0 + 0.034, 0.046, 0.042)], 7)
			brush(HOOF + k, Color("#2b241d"), 0.0, 0.0, 0.5)
			loft([leg.call(0.082, hz0 + 0.036, 0.050, 0.046), leg.call(0.004, hz0 + 0.052, 0.068, 0.058), leg.call(0.0, hz0 + 0.052, 0.01, 0.01)], 7)
			k += 1
	# сідло з високими луками
	brush(HORSE, LEATHER, 0.0, 0.0, 0.5, 9)
	if q < 3:
		_drape([[-0.34, 1.52, 0.335, 1.06], [-0.30, 1.52, 0.347, 0.98], [-0.05, 1.495, 0.350, 0.93], [0.16, 1.51, 0.342, 0.98], [0.21, 1.52, 0.330, 1.08]], 12)
	if q < 3:
		loft([[Vector3(0, 1.50, -0.385), 0.10, Vector3(0, 0.06, 0)], [Vector3(0, 1.50, -0.37), 0.22, Vector3(0, 0.19, -0.02)], [Vector3(0, 1.49, -0.31), 0.215, Vector3(0, 0.16, 0)], [Vector3(0, 1.48, -0.22), 0.20, Vector3(0, 0.07, 0)], [Vector3(0, 1.48, 0.04), 0.17, Vector3(0, 0.055, 0)], [Vector3(0, 1.49, 0.14), 0.16, Vector3(0, 0.13, 0)], [Vector3(0, 1.50, 0.20), 0.13, Vector3(0, 0.17, 0.02)], [Vector3(0, 1.50, 0.225), 0.05, Vector3(0, 0.08, 0)]], 10)
	if q < 2:
		# вуздечка й віжки до лівої руки
		brush(MUZZLE, LEATHER.darkened(0.45), 0.0, 0.0, 0.5)
		var nose := _spine(skull, 0.006)
		for e in [[4, 5, 0.35], [2, 3, 0.1]]:
			var a: Array = nose[e[0]]
			var b: Array = nose[e[1]]
			var band: Array = []
			for w in [e[2], e[2] + 0.22]:
				band.append([a[0].lerp(b[0], w), lerpf(a[1], b[1], w), a[2].lerp(b[2], w)])
			loft(band, 10)
		for s in [-1.0, 1.0]:
			tube(Vector3(0.090 * s, 1.90, 1.00), Vector3(0.064 * s, 1.635, 1.215), 0.008, 0.008, 4)
			brush(NECK, LEATHER.darkened(0.45), 0.0, 0.0, 0.5)
			tube(Vector3(0.066 * s, 1.62, 1.20), Vector3(0.13 * s, 1.60, 0.72), 0.008, 0.008, 4)
			var from := uv.size()
			tube(Vector3(0.13 * s, 1.60, 0.72), Vector3(-0.06, 1.72, 0.30), 0.008, 0.008, 4)
			for i in range(from, uv.size()):          # кінець у руці вершника шиї не слухається
				if v[i].z < 0.45:
					uv[i].x = HORSE
			brush(MUZZLE, LEATHER.darkened(0.45), 0.0, 0.0, 0.5)
	if barded:
		brush(HORSE, Color(0.85, 0.85, 0.85), 1.0, 0.0, 0.95, 5)
		var cl: Array = []
		for r in [[-1.0, 1.28, 0.03], [-0.99, 1.40, 0.17], [-0.88, 1.48, 0.290], [-0.72, 1.53, 0.340], [-0.54, 1.545, 0.350], [-0.36, 1.52, 0.342], [-0.18, 1.47, 0.330], [0.0, 1.46, 0.330], [0.18, 1.49, 0.318], [0.36, 1.54, 0.300], [0.52, 1.50, 0.295], [0.68, 1.42, 0.270], [0.80, 1.34, 0.20], [0.84, 1.28, 0.03]]:
			cl.append([r[0], r[1], r[2], 0.60])
		_drape(cl, 16)
		brush(NECK, STEEL, 0.0, 0.9, 0.35)
		if q < 3:
			for i in range(2, 6):          # лускатий нашийник
				var a: Array = neck[i - 1]
				var b: Array = neck[i]
				loft(_spine([[a[0].lerp(b[0], 0.1), lerpf(a[1], b[1], 0.1) + 0.030, lerpf(a[2], b[2], 0.1) + 0.030], [b[0], b[1] + 0.014, b[2] + 0.014]]), 10)
		brush(MUZZLE, STEEL, 0.0, 0.9, 0.35)
		var mask: Array = []
		for i in range(1, 7):
			mask.append([skull[i][0] + Vector3(0, 0.020, 0.022), skull[i][1] + 0.006, skull[i][2]])
		if q < 3:
			loft(_spine(mask), 10)
	else:
		brush(HORSE, Color(0.6, 0.6, 0.6), 1.0, 0.0, 0.95, 2)
		_drape([[-0.70, 1.53, 0.330, 1.02], [-0.62, 1.54, 0.345, 0.96], [-0.40, 1.53, 0.340, 0.94], [-0.15, 1.48, 0.325, 0.94], [0.10, 1.47, 0.322, 0.94], [0.28, 1.51, 0.305, 0.98]], 14)
