extends RefCounted
## Об'ємні бійці й коні, зліплені кодом. Кістки рухає шейдер (soldier_pose.gdshaderinc), тому тисячі людей коштують дешево.
## Що їде у вершині: COLOR.rgb — колір, COLOR.a — наскільки фарбувати в колір загону;
## UV.x — кістка, UV.y — варіант (не в кожного шолом чи борода); UV2.x — метал + 2 * візерунок, UV2.y — шорсткість.

enum { BODY, HEAD, LTHIGH, LSHIN, RTHIGH, RSHIN, LUP, LFORE, RUP, RFORE, WEAPON, SHIELD, HORSE = 20, NECK = 21, FLU = 22, FLL, FRU, FRL, BLU, BLL, BRU, BRL, TAIL }
const SKIN := Color("#c99772")
const STEEL := Color("#aab0b8")
const DARK := Color("#3a2c22")
const LEATHER := Color("#6b4a2e")
const LINEN := Color("#ddd2ba")
const WOOD := Color("#7a5636")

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
var who := ""       # captain, drummer, fifer, horner, captain_horse, trumpeter: замість зброї — своє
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
static func make(kind: String, lod: int) -> ArrayMesh:
	var key := kind + str(lod)
	if not _cache.has(key):
		var m = load("res://scripts/view/soldier_mesh.gd").new()
		m.q = lod
		var base: String = {"captain": "halberd", "drummer": "sword", "fifer": "sword", "horner": "sword", "ensign": "sword", "cornet": "gendarme", "captain_horse": "gendarme", "trumpeter": "reiter"}.get(kind, kind)
		m.who = kind if base != kind else ""
		if base in ["gendarme", "reiter"]:
			m._horse(base == "gendarme")
		m._man(base)
		if m.who != "":
			m._staff_dress(kind)
		_cache[key] = m.commit()
	return _cache[key]


func _man(kind: String) -> void:
	var rider := kind in ["gendarme", "reiter"]
	var plate := kind == "gendarme"
	# --- ноги: пишні штани до коліна, панчохи, черевики ---
	for s in [-1.0, 1.0]:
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
	if plate:
		brush(BODY, STEEL, 0.0, 0.9, 0.33)
		lathe(Vector3(0, 0.90, 0), Vector3(0, 1.50, 0), [[0, 0.0], [0, 0.23], [0.12, 0.21], [0.25, 0.165], [0.55, 0.205], [0.85, 0.20], [0.97, 0.10], [1, 0.0]], 12, 1.0, 0.80)
		brush(BODY, Color(0.75, 0.75, 0.75), 1.0, 0.0, 0.95, 1)     # спідничка в кольорах роти
		lathe(Vector3(0, 0.70, 0), Vector3(0, 0.98, 0), [[0, 0.27], [0.6, 0.22], [1, 0.17]], 12, 1.0, 0.95, 0.7)
	else:
		brush(BODY, Color(0.66, 0.66, 0.66), 1.0, 0.0, 0.95, 3)
		lathe(Vector3(0, 0.86, 0), Vector3(0, 1.50, 0), [[0, 0.0], [0, 0.195], [0.14, 0.165], [0.28, 0.155], [0.62, 0.195], [0.85, 0.185], [0.96, 0.09], [1, 0.0]], 12, 1.0, 0.74, 0.8)
		brush(BODY, LEATHER.darkened(0.3), 0.0, 0.0, 0.6)
		lathe(Vector3(0, 0.985, 0), Vector3(0, 1.035, 0), [[0, 0.175], [1, 0.172]], 10, 1.0, 0.78)
		# кіраса: у пікінерів перших рядів, у рейтарів — у всіх
		if kind in ["pike", "halberd", "reiter"]:
			brush(BODY, STEEL if kind != "reiter" else Color("#4a4d52"), 0.0, 0.85, 0.38, 0, 20 if kind != "reiter" else 0)
			lathe(Vector3(0, 1.02, 0.012), Vector3(0, 1.48, 0.0), [[0, 0.18], [0.12, 0.172], [0.55, 0.215], [0.86, 0.19], [1.0, 0.09]], 12, 1.0, 0.80)
			lathe(Vector3(0, 0.84, 0.0), Vector3(0, 1.04, 0.0), [[0, 0.235], [0.5, 0.21], [1, 0.17]], 12, 1.0, 0.82)
	if q < 2:
		# комір: ряса або гофрований «млинець»
		brush(BODY, LINEN, 0.0, 0.0, 1.0)
		lathe(Vector3(0, 1.485, 0.01), Vector3(0, 1.54, 0.01), [[0, 0.07], [0.5, 0.115], [1, 0.08]], 10)
	if kind == "shot" and q < 2:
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
		brush(BODY, DARK, 0.0, 0.0, 0.6)
		tube(Vector3(-0.19, 0.98, 0.04), Vector3(-0.27, 0.36, -0.32), 0.017, 0.010, 5)
		brush(BODY, STEEL, 0.0, 0.9, 0.35)
		tube(Vector3(-0.19, 0.98, 0.04), Vector3(-0.165, 1.11, 0.12), 0.012, 0.018, 5)
	# --- голова ---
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
	# --- руки ---
	for s in [-1.0, 1.0]:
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
	var gold := Color("#d9a93a")
	if not kind in ["captain_horse", "trumpeter", "cornet"]:
		brush(HEAD, Color("#2c211a"), 0.0, 0.0, 0.95)
		lathe(Vector3(0, 1.74, 0), Vector3(0, 1.93, -0.02), [[0, 0.0], [0, 0.25], [0.05, 0.245], [0.10, 0.11], [0.75, 0.098], [0.97, 0.08], [1, 0.0]], 12)
	brush(HEAD, Color(1, 1, 1) if kind.begins_with("captain") else Color(0.95, 0.95, 0.95), 0.0 if kind.begins_with("captain") else 1.0, 0.0, 1.0)
	var up := 0.12 if kind in ["captain_horse", "cornet"] else 0.0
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
		brush(HEAD, STEEL, 0.0, 0.9, 0.3)
		ball(Vector3(0, 1.67, 0.0), Vector3(0.115, 0.145, 0.135), 11, 7)
		lathe(Vector3(0, 1.45, 0), Vector3(0, 1.60, 0.01), [[0, 0.13], [0.5, 0.10], [1, 0.105]], 10)
		if q < 2:
			brush(HEAD, Color("#17120f"))
			box(Vector3(0, 1.685, 0.128), Vector3(0.15, 0.012, 0.03))
			brush(HEAD, Color(0.9, 0.9, 0.9), 0.75, 0.0, 1.0)
			lathe(Vector3(0, 1.79, -0.04), Vector3(0, 1.84, -0.42), [[0, 0.02], [0.25, 0.065], [0.7, 0.06], [1, 0.0]], 7, 1.0, 1.7)
		return
	# 10: моріон, 11: капелюх із пером, 12: сама чуприна (вище), 13: кабасет
	var hel := STEEL if kind != "reiter" else Color("#55585e")
	brush(HEAD, hel, 0.0, 0.85, 0.36, 0, 10)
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
	brush(HEAD, hel, 0.0, 0.85, 0.4, 0, 13)
	lathe(Vector3(0, 1.69, 0), Vector3(0, 1.90, -0.01), [[0, 0.165], [0.06, 0.16], [0.10, 0.11], [0.5, 0.098], [0.85, 0.035], [1, 0.0]], 11, 0.86, 1.05)
	brush(HEAD, Color("#4b3b2c"), 0.15, 0.0, 0.95, 2, 11)
	lathe(Vector3(0, 1.735, 0), Vector3(0, 1.90, -0.02), [[0, 0.0], [0, 0.21], [0.05, 0.205], [0.10, 0.10], [0.75, 0.088], [0.97, 0.07], [1, 0.0]], 12)
	if q < 2:
		brush(HEAD, Color(0.95, 0.92, 0.85), 0.35, 0.0, 1.0, 0, 11)
		lathe(Vector3(0.10, 1.79, 0.02), Vector3(0.10, 1.94, -0.26), [[0, 0.012], [0.35, 0.05], [0.8, 0.045], [1, 0.0]], 6, 0.5, 1.4)


func _weapon(kind: String) -> void:
	if who != "" and who != "captain_horse":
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
			lathe(Vector3(0, 0, 0.035), Vector3(0, 0, 0.105), [[0, 0.29], [0.3, 0.27], [0.75, 0.13], [1, 0.0]], 14)
			brush(SHIELD, WOOD)
			lathe(Vector3(0, 0, 0.034), Vector3(0, 0, 0.03), [[0, 0.285], [1, 0.0]], 10)
			brush(SHIELD, Color(0.7, 0.7, 0.7), 1.0, 0.2, 0.6)
			lathe(Vector3(0, 0, 0.062), Vector3(0, 0, 0.072), [[0, 0.225], [0.5, 0.225], [1, 0.19]], 14)
		"halberd":
			tube(Vector3(0, -0.75, 0), Vector3(0, 1.25, 0), 0.017, 0.015, 6)
			brush(WEAPON, STEEL.lightened(0.1), 0.0, 0.92, 0.28)
			lathe(Vector3(0, 1.22, 0), Vector3(0, 1.75, 0), [[0, 0.022], [0.3, 0.020], [1, 0.0]], 4)
			blade([Vector2(1.18, 0.015), Vector2(1.14, 0.19), Vector2(1.28, 0.235), Vector2(1.42, 0.19), Vector2(1.38, 0.015)], 0.006)
			blade([Vector2(1.24, -0.012), Vector2(1.34, -0.012), Vector2(1.22, -0.17)], 0.006)
		"gendarme":
			brush(WEAPON, Color(0.9, 0.88, 0.8), 0.55, 0.0, 0.7)
			lathe(Vector3(0, -0.8, 0), Vector3(0, 2.75, 0), [[0, 0.035], [0.19, 0.045], [0.21, 0.02], [0.24, 0.02], [0.255, 0.05], [1, 0.013]], 7)
			brush(WEAPON, STEEL, 0.0, 0.9, 0.3)
			lathe(Vector3(0, 0.08, 0), Vector3(0, 0.18, 0), [[0, 0.11], [1, 0.03]], 9)
			lathe(Vector3(0, 2.75, 0), Vector3(0, 2.95, 0), [[0, 0.022], [1, 0.0]], 5)
		"reiter":
			tube(Vector3(0, -0.10, 0.04), Vector3(0, 0.10, 0.0), 0.022, 0.020, 6)
			ball(Vector3(0, -0.12, 0.05), Vector3.ONE * 0.036, 6, 4)
			brush(WEAPON, Color("#5b5f66"), 0.0, 0.9, 0.4)
			tube(Vector3(0, 0.06, 0), Vector3(0, 0.55, 0), 0.018, 0.014, 6)
		"gun":
			tube(Vector3(0, -0.9, 0), Vector3(0, 0.95, 0), 0.016, 0.016, 5)
			brush(WEAPON, LINEN.darkened(0.3))
			tube(Vector3(0, 0.9, 0), Vector3(0, 1.1, 0), 0.05, 0.05, 7)


func _horse(barded: bool) -> void:
	var coat := Color(0.55, 0.38, 0.25)
	brush(HORSE, coat, 0.0, 0.0, 0.65, 4)
	# тулуб уздовж z
	lathe(Vector3(0, 1.17, -0.82), Vector3(0, 1.20, 0.72), [[0, 0.0], [0.04, 0.17], [0.16, 0.285], [0.38, 0.29], [0.62, 0.30], [0.84, 0.275], [0.95, 0.17], [1, 0.0]], 12, 0.92, 1.08)
	brush(NECK, coat, 0.0, 0.0, 0.65, 4)
	lathe(Vector3(0, 1.22, 0.50), Vector3(0, 1.88, 0.98), [[0, 0.21], [0.35, 0.165], [0.75, 0.115], [1, 0.10]], 9, 0.72, 1.25)
	lathe(Vector3(0, 1.93, 0.93), Vector3(0, 1.60, 1.42), [[0, 0.06], [0.12, 0.115], [0.45, 0.095], [0.8, 0.062], [0.95, 0.062], [1, 0.0]], 8, 0.82, 1.1)
	if q < 2:
		for s in [-1.0, 1.0]:
			tube(Vector3(0.05 * s, 1.95, 0.95), Vector3(0.065 * s, 2.09, 0.95), 0.028, 0.004, 5)
	brush(NECK, DARK, 0.0, 0.0, 1.0)
	blade([Vector2(1.42, 0.38), Vector2(1.60, 0.42), Vector2(1.99, 0.84), Vector2(1.93, 0.99), Vector2(1.52, 0.62)], 0.028)
	brush(TAIL, DARK, 0.0, 0.0, 1.0)
	lathe(Vector3(0, 1.30, -0.80), Vector3(0, 0.55, -1.02), [[0, 0.03], [0.3, 0.075], [0.75, 0.07], [1, 0.0]], 6)
	var k := 0
	for z in [0.50, -0.58]:
		for s in [-1.0, 1.0]:
			var x: float = 0.155 * s
			brush(FLU + k * 2, coat, 0.0, 0.0, 0.65, 4)
			if z > 0:
				lathe(Vector3(x, 1.18, z), Vector3(x, 0.56, z), [[0, 0.12], [0.35, 0.11], [0.8, 0.058], [1, 0.056]], 7)
			else:
				lathe(Vector3(x, 1.22, z), Vector3(x, 0.60, z - 0.06), [[0, 0.17], [0.35, 0.155], [0.8, 0.07], [1, 0.056]], 7)
			brush(FLL + k * 2, coat.darkened(0.45), 0.0, 0.0, 0.7)
			lathe(Vector3(x, 0.60, z - (0.0 if z > 0 else 0.06)), Vector3(x, 0.04, z), [[0, 0.056], [0.5, 0.036], [0.8, 0.046], [0.86, 0.042], [1, 0.062]], 6)
			k += 1
	# сідло й попона; у жандармів — барда в кольорах роти
	brush(HORSE, LEATHER, 0.0, 0.0, 0.6)
	lathe(Vector3(0, 1.42, -0.32), Vector3(0, 1.42, 0.28), [[0, 0.10], [0.1, 0.20], [0.5, 0.17], [0.9, 0.20], [1, 0.08]], 9, 1.0, 0.6)
	if barded:
		brush(HORSE, Color(0.85, 0.85, 0.85), 1.0, 0.0, 0.95, 5)
		lathe(Vector3(0, 0.66, -0.06), Vector3(0, 1.50, -0.06), [[0, 0.44], [0.3, 0.40], [0.65, 0.355], [0.9, 0.23], [1, 0.05]], 14, 0.88, 2.15, 0.75)
		brush(NECK, STEEL, 0.0, 0.9, 0.35)
		lathe(Vector3(0, 1.955, 0.95), Vector3(0, 1.66, 1.38), [[0, 0.07], [0.3, 0.115], [0.8, 0.07], [1, 0.055]], 8, 0.86, 1.12)
	else:
		brush(HORSE, Color(0.6, 0.6, 0.6), 1.0, 0.0, 0.95, 2)
		lathe(Vector3(0, 1.00, -0.34), Vector3(0, 1.50, -0.34), [[0, 0.345], [0.45, 0.340], [0.75, 0.285], [1, 0.12]], 12, 1.0, 1.35, 0.8)
