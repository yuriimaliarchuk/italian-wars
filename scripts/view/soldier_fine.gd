extends RefCounted
## Боєць зблизька (докладності 0 і 1): складки, розрізи на штанах, застібки, кований обладунок, обличчя й пальці.
## Дальші докладності ліпить soldier_mesh.gd, як і раніше: там видно лише силует. Кістки й висоти ті самі, тож рухи спільні.
## m — той, хто ліпить (soldier_mesh): його «пензель» (brush), точки й індекси.

enum { BODY, HEAD, LTHIGH, LSHIN, RTHIGH, RSHIN, LUP, LFORE, RUP, RFORE, WEAPON, SHIELD }
const SKIN := Color("#c99772")
const STEEL := Color("#aab0b8")
const DARK := Color("#3a2c22")
const LEATHER := Color("#6b4a2e")
const LINEN := Color("#ddd2ba")
const PLATE := 20          # варіант: кіраса в перших рядах


## Поверхня з рядів точок. Нормалі — з самої форми, назовні від середин рядів; dark — затінення в складках.
static func skin(m, pts: Array, mids: Array, closed: bool, dark: Array = []) -> void:
	var base: int = m.v.size()
	var rows := pts.size()
	var n: int = pts[0].size()
	var w := n + 1 if closed else n
	var vote := 0.0          # поверхня суцільна, тож сторона в неї одна: інакше у вм'ятинах (тулія капелюха, підошва гребеня) світились дірки
	for sure in 2:
		if sure == 1:
			vote = signf(vote)
		vote = _side(m, pts, mids, closed, dark, w, vote, sure == 1)
	for i in rows - 1:
		for j in w - 1:
			var k := base + i * w + j
			m.ix.append_array([k, k + 1, k + w, k + 1, k + w + 1, k + w])


static func _side(m, pts: Array, mids: Array, closed: bool, dark: Array, w: int, vote: float, write: bool) -> float:
	var rows := pts.size()
	var n: int = pts[0].size()
	for i in rows:
		var up: PackedVector3Array = pts[mini(i + 1, rows - 1)]
		var dn: PackedVector3Array = pts[maxi(i - 1, 0)]
		var row: PackedVector3Array = pts[i]
		for j in w:
			var a: Vector3 = row[(j + 1) % n] if closed else row[mini(j + 1, n - 1)]
			var b: Vector3 = row[(j + n - 1) % n] if closed else row[maxi(j - 1, 0)]
			var p := row[j % n]
			var nr := (a - b).cross(up[j % n] - dn[j % n])
			var out: Vector3 = p - mids[i]
			if nr.length() < 1e-8:
				nr = out if out.length() > 1e-5 else (mids[i] - mids[rows - 1 - i] if rows > 1 else Vector3.UP)
				if nr.dot(out) < 0.0:
					nr = -nr
			elif write:
				nr *= vote
			else:
				vote += signf(nr.dot(out)) * nr.length()
			if write:
				m._put(p, nr, dark[i][j % n] if not dark.is_empty() else 1.0)
	return vote


## Радіус за силуетом prof ([[частка, радіус], …]) плавно між вузлами.
static func at(prof: Array, u: float) -> float:
	for i in prof.size() - 1:
		if u <= prof[i + 1][0] or i == prof.size() - 2:
			var a: float = prof[i][0]
			var b: float = prof[i + 1][0]
			var t := clampf((u - a) / maxf(1e-5, b - a), 0.0, 1.0)
			var r0: float = prof[maxi(0, i - 1)][1]
			var r3: float = prof[mini(prof.size() - 1, i + 2)][1]
			return maxf(0.0, cubic_interpolate(prof[i][1], prof[i + 1][1], r0, r3, t))
	return 0.0


## Тіло вздовж осі a→b. f0 = 0 — перед (+z), кут росте праворуч. fn(частка, кут) → [у скільки разів ширше, затінення, зсув уперед].
static func turn(m, a: Vector3, b: Vector3, prof: Array, seg: int, rows: int, sx: float, sz: float, fn := Callable()) -> void:
	seg = maxi(5, int(seg * [0.84, 0.44][m.q]))
	rows = maxi(2, int(rows * [0.8, 0.5][m.q]))
	var ax := (b - a).normalized()
	var x := Vector3.RIGHT if absf(ax.x) < 0.8 else Vector3.BACK
	x = (x - ax * x.dot(ax)).normalized()
	var z := x.cross(ax)
	if z.z < 0.0 or absf(z.z) < 0.2 and z.y < 0.0:
		z = -z
	var pts: Array = []
	var mids: Array = []
	var dark: Array = []
	for i in rows + 1:
		var u := i / float(rows)
		var r := at(prof, u)
		var c := a.lerp(b, u)
		var row := PackedVector3Array()
		var dk := PackedFloat32Array()
		for j in seg:
			var t := TAU * j / seg
			var e: Array = fn.call(u, t) if fn.is_valid() else [1.0, 1.0, 0.0]
			row.append(c + (x * sin(t) * sx + z * cos(t) * sz) * r * float(e[0]) + z * float(e[2]))
			dk.append(e[1])
		pts.append(row)
		mids.append(c)
		dark.append(dk)
	skin(m, pts, mids, true, dark)


static func bell(x: float, w: float) -> float:
	return exp(-x * x / (w * w))


static func ang(t: float) -> float:
	return wrapf(t, -PI, PI)


# ---------- людина ----------
static func legs(m, kind: String) -> void:
	for s: float in [-1.0, 1.0]:
		var x := 0.105 * s
		var up := LTHIGH if s < 0 else RTHIGH
		var lo := LSHIN if s < 0 else RSHIN
		# штани з розрізами: дванадцять смуг, у щілинах темна підкладка
		m.brush(up, Color(0.62, 0.62, 0.62), 1.0, 0.0, 0.95, 1)
		turn(m, Vector3(x, 0.985, 0), Vector3(x, 0.50, 0), [[0, 0.088], [0.10, 0.118], [0.30, 0.143], [0.62, 0.147], [0.85, 0.108], [0.95, 0.074], [1.0, 0.066]], 24, 11, 1.0, 1.02,
			func(u, t): return [1.0 + (0.045 * cos(t * 12.0) + 0.030 * sin(u * 17.0 + 2.0 * sin(t + s))) * smoothstep(0.02, 0.2, u) * smoothstep(1.0, 0.86, u), 1.0 - 0.42 * smoothstep(0.25, 1.0, -cos(t * 12.0)) * smoothstep(1.0, 0.8, u), 0.0])
		# підв'язка з бантом
		m.brush(up, Color(0.85, 0.85, 0.85), 1.0, 0.0, 0.8)
		turn(m, Vector3(x, 0.520, 0), Vector3(x, 0.490, 0), [[0, 0.071], [0.5, 0.075], [1, 0.069]], 12, 2, 1.0, 1.0)
		if m.q == 0:
			for d: float in [-1.0, 1.0]:
				m.ball(Vector3(x + 0.068 * s, 0.503, 0.016 * d + 0.01), Vector3(0.012, 0.016, 0.020), 5, 3)
		if kind == "reiter":
			# чоботи з розтрубом
			m.brush(lo, DARK, 0.0, 0.0, 0.55, 9)
			turn(m, Vector3(x, 0.66, 0), Vector3(x, 0.05, 0), [[0, 0.118], [0.05, 0.120], [0.16, 0.090], [0.30, 0.076], [0.50, 0.074], [0.82, 0.052], [0.93, 0.053], [1, 0.058]], 14, 11, 1.0, 1.05,
				func(u, t): return [1.0 + 0.035 * sin(u * 46.0 + 2.0 * cos(t)) * bell(u - 0.78, 0.16), 1.0 - 0.2 * bell(u - 0.17, 0.05), -0.010 * bell(u - 0.42, 0.18)])
		else:
			# панчоха: литка ззаду, зморшки над кісточкою
			m.brush(lo, LINEN, 0.0, 0.0, 0.95, 2)
			turn(m, Vector3(x, 0.54, 0), Vector3(x, 0.07, 0), [[0, 0.061], [0.14, 0.056], [0.34, 0.063], [0.60, 0.050], [0.86, 0.036], [1, 0.042]], 14, 10, 0.96, 1.06,
				func(u, t): return [1.0 + 0.05 * sin(u * 60.0 + 1.7 * sin(t)) * bell(u - 0.88, 0.10), 1.0 - 0.10 * bell(u - 0.9, 0.08), -0.016 * bell(u - 0.36, 0.22)])
		_shoe(m, lo, x, s)


static func _shoe(m, bone: int, x: float, s: float) -> void:
	m.brush(bone, DARK, 0.0, 0.0, 0.6, 9)
	var ring := func(z: float, hw: float, top: float) -> Array: return [Vector3(x + 0.012 * s * clampf(z * 6.0, -0.5, 1.0), 0.012, z), hw, Vector3(0, top, 0), 0.0]
	m.loft([ring.call(-0.078, 0.012, 0.02), ring.call(-0.070, 0.036, 0.070), ring.call(-0.035, 0.043, 0.098), ring.call(0.010, 0.044, 0.096), ring.call(0.050, 0.046, 0.070), ring.call(0.105, 0.051, 0.052), ring.call(0.150, 0.046, 0.043), ring.call(0.180, 0.028, 0.034), ring.call(0.190, 0.006, 0.014)], 10, 0.8)
	m.box(Vector3(x, 0.010, -0.045), Vector3(0.070, 0.022, 0.060))
	if m.q == 0:
		m.brush(bone, LEATHER, 0.0, 0.0, 0.6, 9)
		m.box(Vector3(x, 0.088, 0.045), Vector3(0.064, 0.018, 0.030), Basis(Vector3.RIGHT, 0.55))


static func torso(m, kind: String) -> void:
	# камзол: застібка, зморшки в поясі, підбиті груди
	m.brush(BODY, Color(0.66, 0.66, 0.66), 1.0, 0.0, 0.95, 3)
	turn(m, Vector3(0, 0.95, 0), Vector3(0, 1.505, 0), [[0, 0.0], [0.004, 0.166], [0.10, 0.158], [0.22, 0.160], [0.48, 0.190], [0.70, 0.201], [0.86, 0.172], [0.95, 0.092], [1, 0.05]], 26, 14, 1.0, 0.74,
		func(u, t):
			var fr := absf(ang(t))
			return [1.0 + 0.020 * sin(u * 58.0 + 2.6 * sin(t * 2.0)) * bell(u - 0.16, 0.13) + 0.012 * sin(t * 9.0 + u * 14.0) * bell(u - 0.55, 0.3), 1.0 - 0.45 * bell(fr, 0.05) - 0.18 * bell(u - 0.02, 0.05) - 0.12 * absf(sin(u * 29.0)) * bell(u - 0.14, 0.10), 0.016 * bell(fr, 0.9) * bell(u - 0.42, 0.24)])
	# поли камзола: вісім клинців
	turn(m, Vector3(0, 1.00, 0), Vector3(0, 0.845, 0), [[0, 0.160], [0.3, 0.182], [1, 0.226]], 32, 3, 1.0, 0.80,
		func(u, t): return [1.0 + 0.022 * cos(t * 8.0) * u, 1.0 - 0.45 * smoothstep(0.80, 1.0, -cos(t * 8.0)) * u - 0.22 * (1.0 - u), 0.0])
	# пояс із пряжкою
	m.brush(BODY, LEATHER.darkened(0.3), 0.0, 0.0, 0.55, 9)
	turn(m, Vector3(0, 0.985, 0), Vector3(0, 1.030, 0), [[0, 0.172], [0.5, 0.177], [1, 0.170]], 20, 2, 1.0, 0.78)
	if m.q == 0:
		m.brush(BODY, Color("#a98a45"), 0.0, 0.9, 0.4)
		m.box(Vector3(0, 1.007, 0.140), Vector3(0.038, 0.034, 0.010))
		m.brush(BODY, Color("#8d7440"), 0.0, 0.8, 0.45)
		for i in 9:
			var y := 1.055 + i * 0.043
			m.ball(Vector3(0, y, 0.74 * at([[0, 0.166], [0.22, 0.160], [0.48, 0.190], [0.70, 0.201], [0.86, 0.176]], (y - 0.95) / 0.555) + 0.016 * bell((y - 0.95) / 0.555 - 0.42, 0.24) + 0.003), Vector3.ONE * 0.0085, 4, 2)
		# гаманець на поясі
		m.brush(BODY, LEATHER, 0.0, 0.0, 0.7, 9, 32)
		m.ball(Vector3(0.155, 0.925, 0.085), Vector3(0.042, 0.055, 0.028), 8, 5)
		m.box(Vector3(0.158, 0.962, 0.092), Vector3(0.076, 0.034, 0.040), Basis(Vector3.UP, 0.5))
	if kind in ["pike", "halberd", "reiter"] and (not m.easy() or m.who == "lancer"):
		_cuirass(m, STEEL if kind != "reiter" or m.who == "lancer" else Color("#4a4d52"), PLATE if kind != "reiter" else 0, kind != "reiter")
	_ruff(m)


## Кіраса: гребінь посередині, «гусяче черево», закочені краї, ремені й набедреники з чотирьох пластин.
static func _cuirass(m, c: Color, va: int, tassets: bool) -> void:
	m.brush(BODY, c, 0.0, 0.85, 0.38, 0, va)
	turn(m, Vector3(0, 1.000, 0.004), Vector3(0, 1.480, 0.0), [[0, 0.190], [0.03, 0.196], [0.07, 0.181], [0.20, 0.186], [0.50, 0.213], [0.72, 0.219], [0.88, 0.200], [0.96, 0.150], [0.98, 0.140], [1.0, 0.085]], 28, 14, 1.0, 0.79,
		func(u, t):
			var fr := absf(ang(t))
			var side := bell(absf(fr - PI / 2.0), 0.10)
			return [1.0, 1.0 - 0.40 * side - 0.22 * bell(u - 0.075, 0.03) - 0.2 * bell(u - 0.93, 0.03), (0.020 * bell(fr, 0.30) + 0.020 * bell(fr, 0.8)) * bell(u - 0.34, 0.30)])
	# спідничка обладунку: дві смуги
	turn(m, Vector3(0, 1.020, 0.0), Vector3(0, 0.875, 0.0), [[0, 0.182], [0.45, 0.207], [0.52, 0.202], [1, 0.236]], 24, 6, 1.0, 0.82,
		func(u, _t): return [1.0, 1.0 - 0.30 * bell(u - 0.50, 0.06), 0.0])
	if m.q == 0:
		m.brush(BODY, Color("#8d7440"), 0.0, 0.9, 0.4, 0, va)
		for i in 12:
			var t := TAU * (i + 0.5) / 12.0
			m.ball(Vector3(sin(t) * 0.214, 0.945, cos(t) * 0.214 * 0.82), Vector3.ONE * 0.007, 4, 2)
	m.brush(BODY, LEATHER.darkened(0.2), 0.0, 0.0, 0.6, 9, va)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.110 * s, 1.462, 0.035), Vector3(0.034, 0.012, 0.150), Basis(Vector3.RIGHT, 0.16))
	if not tassets:
		return
	for s: float in [-1.0, 1.0]:
		m.brush(LTHIGH if s < 0 else RTHIGH, c, 0.0, 0.85, 0.38, 0, va)
		var pts: Array = []
		var mids: Array = []
		var dark: Array = []
		var n: int = 9 if m.q == 0 else 5
		for i in 9:          # кожна пластина виступає з-під верхньої
			var u := i / 8.0
			var step: float = 0.007 if i % 2 == 0 else 0.0
			var row := PackedVector3Array()
			var dk := PackedFloat32Array()
			for j in n:
				var t := lerpf(-1.05, 1.05, j / float(n - 1)) + 0.25 * s
				var r := 0.164 + step + 0.006 * u
				row.append(Vector3(0.100 * s + sin(t) * r, 0.930 - u * 0.235, cos(t) * r))
				dk.append(0.72 if i % 2 == 1 else 1.0)
			pts.append(row)
			mids.append(Vector3(0.100 * s, 0.930 - u * 0.235, 0))
			dark.append(dk)
		skin(m, pts, mids, false, dark)


## Гофрований комір: справжні фалди.
static func _ruff(m) -> void:
	m.brush(BODY, LINEN, 0.0, 0.0, 1.0)
	var seg: int = 44 if m.q == 0 else 14
	var pts: Array = []
	var mids: Array = []
	var dark: Array = []
	for e: Array in [[0.056, 0.020], [0.085, 0.016], [0.118, 0.006], [0.121, -0.006], [0.085, -0.014], [0.060, -0.018]]:
		var row := PackedVector3Array()
		var dk := PackedFloat32Array()
		for j in seg:
			var t := TAU * j / seg
			var w: float = sin(t * 11.0) * 0.011 * smoothstep(0.055, 0.115, e[0]) if m.q == 0 else 0.0
			row.append(Vector3(sin(t) * e[0], 1.512 + e[1] + w, cos(t) * float(e[0]) + 0.010))
			dk.append((1.0 if e[1] > 0.0 else 0.70) * (0.86 + 0.14 * sin(t * 11.0) if m.q == 0 else 0.92))
		pts.append(row)
		mids.append(Vector3(0, 1.512, 0.010))
		dark.append(dk)
	skin(m, pts, mids, true, dark)


static func arms(m, kind: String) -> void:
	for s: float in [-1.0, 1.0]:
		var up := LUP if s < 0 else RUP
		var lo := LFORE if s < 0 else RFORE
		m.brush(up, Color(0.72, 0.72, 0.72), 1.0, 0.0, 0.95, 1)
		turn(m, Vector3(0, 0.060, 0), Vector3(0, -0.300, 0), [[0, 0.0], [0.03, 0.040], [0.12, 0.074], [0.34, 0.089], [0.62, 0.082], [0.86, 0.060], [1, 0.050]], 18, 11, 1.0, 1.0,
			func(u, t): return [1.0 + (0.045 * cos(t * 8.0) + 0.040 * sin(u * 30.0 + 2.0 * sin(t))) * smoothstep(0.05, 0.25, u), 1.0 - 0.36 * smoothstep(0.3, 1.0, -cos(t * 8.0)) * smoothstep(0.08, 0.3, u) - 0.12 * absf(sin(u * 15.0)), 0.0])
		# крильце на плечі
		m.brush(up, Color(0.60, 0.60, 0.60), 1.0, 0.0, 0.95, 3)
		turn(m, Vector3(0, 0.050, 0), Vector3(0, -0.018, 0), [[0, 0.0], [0.10, 0.060], [0.45, 0.096], [0.80, 0.106], [0.92, 0.096], [1, 0.070]], 16, 6, 1.0, 1.0,
			func(u, t): return [1.0, 1.0 - 0.35 * smoothstep(0.7, 1.0, -cos(t * 9.0)) * u, 0.0])
		m.brush(lo, Color(0.66, 0.66, 0.66), 1.0, 0.0, 0.95, 3)
		turn(m, Vector3(0, 0.014, 0), Vector3(0, -0.225, 0), [[0, 0.0], [0.03, 0.036], [0.10, 0.052], [0.25, 0.058], [0.6, 0.050], [1, 0.037]], 13, 9, 1.0, 1.0,
			func(u, t): return [1.0 + 0.045 * sin(u * 34.0 + 1.8 * sin(t)) * bell(u - 0.15, 0.25), 1.0 - 0.15 * absf(sin(u * 17.0)) * bell(u - 0.15, 0.25) - 0.3 * bell(ang(t - PI), 0.12), 0.0])
		if kind != "reiter":
			m.brush(lo, LINEN, 0.0, 0.0, 1.0)
			turn(m, Vector3(0, -0.205, 0), Vector3(0, -0.240, 0), [[0, 0.036], [0.35, 0.050], [0.7, 0.052], [0.85, 0.046], [1, 0.0]], 16, 5, 1.0, 1.0, func(u, t): return [1.0 + 0.07 * cos(t * 8.0) * u, 0.9 + 0.1 * cos(t * 8.0), 0.0])
			m.brush(lo, SKIN, 0.0, 0.0, 0.7)
		else:
			m.brush(lo, LEATHER, 0.0, 0.0, 0.7, 9)
			turn(m, Vector3(0, -0.150, 0), Vector3(0, -0.245, 0), [[0, 0.070], [0.5, 0.054], [1, 0.036]], 12, 3, 1.0, 1.0)
		_hand(m, s)


## Кисть у хваті: долоня, чотири зігнуті пальці, великий навпроти.
static func _hand(m, s: float) -> void:
	if m.q > 0:
		m.ball(Vector3(0, -0.275, 0), Vector3(0.036, 0.052, 0.040), 7, 4)
		return
	m.ball(Vector3(0.012 * s, -0.268, -0.004), Vector3(0.021, 0.043, 0.037), 9, 6)
	for i in 4:
		var z := -0.030 + i * 0.0185
		var y := -0.292 - 0.006 * sin(i * 1.05)
		var a := Vector3(0.018 * s, y, z)
		var b := Vector3(0.004 * s, y - 0.026, z + 0.002)
		var c := Vector3(-0.022 * s, y - 0.016, z + 0.002)
		var d := Vector3(-0.024 * s, y + 0.008, z)
		m.tube(a, b, 0.0098, 0.0092, 5)
		m.tube(b, c, 0.0092, 0.0084, 5)
		m.tube(c, d, 0.0084, 0.0070, 5)
	m.tube(Vector3(0.006 * s, -0.256, 0.034), Vector3(-0.020 * s, -0.276, 0.046), 0.0110, 0.0095, 5)
	m.tube(Vector3(-0.020 * s, -0.276, 0.046), Vector3(-0.030 * s, -0.298, 0.034), 0.0095, 0.0078, 5)


## Обличчя: ніс, очниці, вилиці, губи, підборіддя. Де що — як у фарбі (soldier_look: очі на 0,020, рот на -0,049 від середини).
static func head(m, plate := false) -> void:
	m.brush(HEAD, SKIN, 0.0, 0.0, 0.62)
	turn(m, Vector3(0, 1.44, -0.012), Vector3(0, 1.60, 0.004), [[0, 0.070], [0.3, 0.056], [1, 0.054]], 12, 4, 1.0, 1.0)
	var seg: int = 24 if m.q == 0 else 9
	var rows: int = 20 if m.q == 0 else 7
	var c := Vector3(0, 1.655, 0.012)
	var pts: Array = []
	var mids: Array = []
	var dark: Array = []
	for i in rows + 1:
		var th := PI * i / rows
		var y := -cos(th) * 0.115
		var ring := sin(th)
		var row := PackedVector3Array()
		var dk := PackedFloat32Array()
		var jaw := smoothstep(0.0, -0.115, y)
		for j in seg:
			var k := j * 2.0 / seg          # спереду точок більше, ніж ззаду
			k = k if k <= 1.0 else k - 2.0
			var t := PI * signf(k) * pow(absf(k), 1.6)
			var p := Vector3(sin(t) * ring * 0.083 * (1.0 - 0.24 * jaw * jaw), y, cos(t) * ring * 0.098)
			if p.z > 0.0:
				var x := absf(p.x)
				var nose := bell(x, 0.0125) * smoothstep(0.030, -0.018, y) * smoothstep(-0.034, -0.022, y)
				var nostril := bell(x - 0.013, 0.007) * bell(y + 0.020, 0.008)
				p.z += 0.027 * nose + 0.007 * nostril
				p.z += -0.0125 * bell(x - 0.034, 0.017) * bell(y - 0.019, 0.014) + 0.0060 * bell(y - 0.041, 0.010) * smoothstep(0.062, 0.02, x)
				p.z += 0.0055 * bell(x - 0.046, 0.018) * bell(y + 0.008, 0.016)
				p.z += 0.0060 * bell(x, 0.018) * (bell(y + 0.044, 0.0055) + bell(y + 0.056, 0.0060)) - 0.0035 * bell(x, 0.028) * bell(y + 0.066, 0.006)
				p.z += 0.0125 * bell(x, 0.024) * bell(y + 0.086, 0.017) - 0.005 * bell(x - 0.040, 0.016) * bell(y + 0.040, 0.02)
				dk.append(1.0 - 0.28 * bell(x - 0.034, 0.016) * bell(y - 0.022, 0.012) - 0.30 * jaw * jaw)
			else:
				dk.append(1.0 - 0.30 * jaw)
			row.append(c + p)
		pts.append(row)
		mids.append(c + Vector3(0, y * 0.6, 0))
		dark.append(dk)
	skin(m, pts, mids, true, dark)
	if m.q == 0:
		for s: float in [-1.0, 1.0]:
			m.ball(Vector3(0.082 * s, 1.655, -0.002), Vector3(0.010, 0.030, 0.018), 6, 5)
	if plate:
		return
	var hair := Color("#4a3220")
	m.brush(HEAD, hair, 0.0, 0.0, 1.0, 6)
	turn(m, Vector3(0, 1.545, -0.030), Vector3(0, 1.768, -0.022), [[0, 0.030], [0.08, 0.072], [0.4, 0.090], [0.75, 0.080], [0.94, 0.040], [1, 0.0]], 16, 8, 1.0, 0.93, func(u, t): return [1.0 + 0.05 * sin(t * 11.0 + u * 5.0) * (1.0 - u), 0.85 + 0.15 * sin(t * 11.0 + u * 5.0), 0.0])
	m.brush(HEAD, hair, 0.0, 0.0, 1.0, 6, 31)          # борода
	turn(m, Vector3(0, 1.625, 0.030), Vector3(0, 1.505, 0.075), [[0, 0.055], [0.3, 0.066], [0.65, 0.052], [0.9, 0.022], [1, 0.0]], 14, 6, 0.95, 0.80, func(u, t): return [1.0 + 0.07 * sin(t * 13.0), 0.8 + 0.2 * sin(t * 13.0 + u * 4.0), 0.0])
	if m.q == 0:
		m.brush(HEAD, hair, 0.0, 0.0, 1.0, 6, 34)          # борода лопатою: лежить на грудях
		turn(m, Vector3(0, 1.560, 0.072), Vector3(0, 1.375, 0.150), [[0, 0.050], [0.25, 0.062], [0.6, 0.056], [0.85, 0.036], [1, 0.004]], 14, 6, 1.0, 0.50, func(u, t): return [1.0 + 0.09 * sin(t * 9.0 + u * 3.0), 0.78 + 0.22 * sin(t * 13.0 + u * 5.0), 0.0])
	m.brush(HEAD, hair, 0.0, 0.0, 1.0, 6, 35)          # волосся до коміра
	turn(m, Vector3(0, 1.665, -0.034), Vector3(0, 1.470, -0.048), [[0, 0.084], [0.3, 0.099], [0.65, 0.104], [0.9, 0.090], [1, 0.050]], 18, 5, 1.03, 0.78, func(u, t): return [1.0 + 0.07 * sin(t * 12.0 + u * 2.0), 0.78 + 0.22 * sin(t * 12.0 + u * 3.0), 0.0])
	m.brush(HEAD, hair, 0.0, 0.0, 1.0, 6, 33)          # вуса й клинець — у тих, хто без бороди
	for s: float in [-1.0, 1.0]:
		m.tube(Vector3(0.002 * s, 1.621, 0.121), Vector3(0.024 * s, 1.615, 0.109), 0.0065, 0.0050, 5)
		if m.q == 0:
			m.tube(Vector3(0.024 * s, 1.615, 0.109), Vector3(0.041 * s, 1.624, 0.094), 0.0050, 0.0012, 5)
	m.ball(Vector3(0, 1.566, 0.108), Vector3(0.013, 0.022, 0.012), 6, 4)
	m.brush(HEAD, hair, 0.0, 0.0, 1.0, 6, 12)          # чуприна в простоволосих
	turn(m, Vector3(0, 1.610, -0.026), Vector3(0, 1.790, -0.012), [[0, 0.080], [0.35, 0.099], [0.7, 0.092], [0.93, 0.048], [1, 0.0]], 18, 8, 0.98, 1.02, func(u, t): return [1.0 + 0.06 * sin(t * 9.0 + u * 6.0), 0.82 + 0.18 * sin(t * 9.0 + u * 6.0), 0.0])


# ---------- шоломи й капелюхи ----------
static func morion(m) -> void:
	# дзвін
	turn(m, Vector3(0, 1.695, 0), Vector3(0, 1.888, -0.004), [[0, 0.116], [0.10, 0.119], [0.18, 0.113], [0.5, 0.101], [0.8, 0.062], [0.95, 0.024], [1, 0.0]], 22, 9, 0.90, 1.08, func(u, _t): return [1.0, 1.0 - 0.25 * bell(u - 0.17, 0.05), 0.0])
	# криси: човником, ніс і корма вгору; обидва боки
	var seg: int = 24 if m.q == 0 else 11
	var pts: Array = []
	var mids: Array = []
	var dark: Array = []
	for e: Array in [[0.104, 0.003, 0.0], [0.140, 0.004, 0.45], [0.172, 0.003, 1.0], [0.174, -0.004, 1.0], [0.140, -0.006, 0.45], [0.104, -0.010, 0.0]]:
		var row := PackedVector3Array()
		var dk := PackedFloat32Array()
		for j in seg:
			var t := TAU * j / seg
			var z := cos(t)
			var lift: float = e[2]
			row.append(Vector3(sin(t) * e[0] * lerpf(0.90, 0.78, lift), 1.702 + e[1] + lift * (0.085 * pow(absf(z), 3.0) - 0.018), z * e[0] * lerpf(1.08, 1.22, lift)))
			dk.append(1.0 if e[1] > 0.0 else 0.55)
		pts.append(row)
		mids.append(Vector3(0, 1.702, 0))
		dark.append(dk)
	skin(m, pts, mids, true, dark)
	_comb(m, 1.955, 0.013)
	if m.q == 0:
		var steel: Color = m.col
		var va: int = m.variant
		m.brush(HEAD, Color("#a98a45"), 0.0, 0.9, 0.4, 0, va)
		for i in 12:
			var t := TAU * i / 12.0
			m.ball(Vector3(sin(t) * 0.107, 1.722, cos(t) * 0.128), Vector3.ONE * 0.006, 4, 2)
		m.brush(HEAD, LEATHER, 0.0, 0.0, 0.7, 9, va)
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(0.086 * s, 1.645, 0.022), Vector3(0.007, 0.115, 0.022), Basis(Vector3.RIGHT, -0.35))
		m.col = steel


## Гребінь моріона: дуга з потовщеним краєм.
static func _comb(m, top: float, th: float) -> void:
	var n: int = 14 if m.q == 0 else 7
	var pts: Array = []
	var mids: Array = []
	for i in n + 1:
		var a := lerpf(-1.28, 1.28, i / float(n))
		var foot := Vector3(0, 1.735 + cos(a) * 0.150, -0.004 + sin(a) * 0.120)
		var tip := Vector3(0, 1.735 + cos(a) * (top - 1.735), -0.004 + sin(a) * 0.150)
		var w := th * cos(a * 0.9)
		pts.append(PackedVector3Array([foot + Vector3(w, 0, 0), foot.lerp(tip, 0.7) + Vector3(w * 0.35, 0, 0), tip + Vector3(w * 0.45, 0, 0), tip - Vector3(w * 0.45, 0, 0), foot.lerp(tip, 0.7) - Vector3(w * 0.35, 0, 0), foot - Vector3(w, 0, 0)]))
		mids.append(foot.lerp(tip, 0.3))
	skin(m, pts, mids, false)


static func cabasset(m) -> void:
	turn(m, Vector3(0, 1.688, 0), Vector3(0, 1.915, -0.008), [[0, 0.166], [0.03, 0.170], [0.07, 0.150], [0.11, 0.114], [0.35, 0.108], [0.65, 0.082], [0.88, 0.036], [0.97, 0.010], [1, 0.0]], 24, 14, 0.86, 1.06, func(u, t): return [1.0 + 0.012 * bell(ang(t), 0.10) * smoothstep(0.1, 0.4, u), 1.0 - 0.30 * bell(u - 0.12, 0.04), 0.0])
	m.tube(Vector3(0, 1.910, -0.010), Vector3(0, 1.932, -0.040), 0.007, 0.002, 5)


static func hat(m) -> void:
	# фетр: криси гнуться, у кожного трохи по-своєму, наголовок зім'ято
	var seg: int = 22 if m.q == 0 else 11
	var pts: Array = []
	var mids: Array = []
	var dark: Array = []
	for e: Array in [[0.0, 0.180, 1.0], [0.052, 0.178, 1.0], [0.082, 0.160, 1.0], [0.090, 0.110, 0.95], [0.096, 0.040, 0.85], [0.102, 0.012, 0.62], [0.150, 0.008, 0.92], [0.212, 0.010, 1.0], [0.214, 0.002, 0.8], [0.150, -0.002, 0.5], [0.095, -0.004, 0.45]]:
		var row := PackedVector3Array()
		var dk := PackedFloat32Array()
		var brim := smoothstep(0.10, 0.21, e[0])
		for j in seg:
			var t := TAU * j / seg
			var dent: float = -0.022 * bell(sin(t), 0.35) * smoothstep(0.10, 0.18, e[1]) * float(e[0] < 0.09)
			row.append(Vector3(sin(t) * e[0], 1.728 + e[1] + brim * (0.026 * sin(t * 2.0 + 0.7) + 0.030 * bell(ang(t - 1.7), 0.9)) + dent, cos(t) * e[0] * 1.06 - 0.010 * e[1] / 0.18))
			dk.append(e[2])
		pts.append(row)
		mids.append(Vector3(0, 1.728 + (e[1] * 0.4 if e[0] < 0.1 else 0.0), 0))
		dark.append(dk)
	skin(m, pts, mids, true, dark)
	var va: int = m.variant
	m.brush(HEAD, Color(0.85, 0.85, 0.85), 1.0, 0.0, 0.8, 0, va)          # стрічка в барві
	turn(m, Vector3(0, 1.738, 0), Vector3(0, 1.768, -0.002), [[0, 0.103], [1, 0.099]], 18, 1, 1.0, 1.06)


# ---------- зброя й лати ----------
## Шпага при боці: кошик з дужок, піхви з наконечником.
static func side_sword(m) -> void:
	m.brush(BODY, DARK, 0.0, 0.0, 0.5, 9)
	m.loft(m._spine([[Vector3(-0.190, 0.985, 0.045), 0.012, 0.019], [Vector3(-0.230, 0.670, -0.140), 0.010, 0.016], [Vector3(-0.268, 0.370, -0.315), 0.007, 0.011], [Vector3(-0.272, 0.345, -0.330), 0.002, 0.003]]), 7)
	m.brush(BODY, STEEL, 0.0, 0.9, 0.35)
	var g := Vector3(-0.188, 0.998, 0.053)
	var up := Vector3(0.12, 0.80, 0.50).normalized()
	m.tube(g, g + up * 0.018, 0.017, 0.015, 6)
	m.ball(g + up * 0.142, Vector3.ONE * 0.017, 6, 4)
	m.tube(g + up * 0.02 + Vector3(0, 0.045, -0.085), g + up * 0.02 + Vector3(0, -0.045, 0.085), 0.0055, 0.0055, 4)
	if m.q == 0:
		var q0 := g + up * 0.02 + Vector3(0, -0.045, 0.085)
		m.tube(q0, g + up * 0.085 + Vector3(0, -0.030, 0.062), 0.0045, 0.0045, 4)
		m.tube(g + up * 0.085 + Vector3(0, -0.030, 0.062), g + up * 0.137, 0.0045, 0.0045, 4)
		m.tube(Vector3(-0.268, 0.375, -0.312), Vector3(-0.272, 0.340, -0.332), 0.010, 0.006, 5)
	m.brush(BODY, DARK, 0.0, 0.0, 0.8, 9)
	m.tube(g + up * 0.018, g + up * 0.128, 0.0105, 0.0095, 6)
	m.brush(BODY, LEATHER, 0.0, 0.0, 0.7, 9)
	m.tube(Vector3(-0.160, 1.005, 0.060), Vector3(-0.202, 0.920, 0.005), 0.007, 0.007, 4)


## Жандарм: повний обладунок.
static func plate_legs(m) -> void:
	for s: float in [-1.0, 1.0]:
		var x := 0.105 * s
		m.brush(LTHIGH if s < 0 else RTHIGH, STEEL, 0.0, 0.9, 0.35)
		turn(m, Vector3(x, 0.96, 0), Vector3(x, 0.545, 0), [[0, 0.108], [0.35, 0.106], [0.8, 0.083], [0.97, 0.076], [1, 0.079]], 18, 8, 1.0, 1.05, func(u, t): return [1.0, 1.0 - 0.3 * bell(u - 0.96, 0.03) - 0.25 * bell(absf(ang(t)) - 1.6, 0.08), 0.010 * bell(ang(t), 0.25)])
		# наколінок із крильцем
		m.ball(Vector3(x, 0.520, 0.030), Vector3(0.078, 0.066, 0.076), 12, 7)
		m.ball(Vector3(x + 0.074 * s, 0.520, -0.004), Vector3(0.016, 0.055, 0.050), 8, 5)
		m.brush(LSHIN if s < 0 else RSHIN, STEEL, 0.0, 0.9, 0.35)
		turn(m, Vector3(x, 0.50, 0), Vector3(x, 0.070, 0), [[0, 0.070], [0.25, 0.078], [0.55, 0.066], [0.86, 0.048], [1, 0.060]], 16, 9, 1.0, 1.06, func(u, t): return [1.0, 1.0 - 0.25 * bell(absf(ang(t)) - 1.6, 0.08), 0.010 * bell(ang(t), 0.22) - 0.012 * bell(u - 0.28, 0.2)])
		# сабатон зі смуг
		var rings: Array = []
		for i in 8:
			var u := i / 7.0
			rings.append([Vector3(x + 0.010 * s * u, 0.012, lerpf(-0.075, 0.185, u)), (0.046 + 0.010 * sin(u * PI)) * (0.55 if i in [0, 7] else 1.0) + 0.002 * (i % 2), Vector3(0, lerpf(0.100, 0.042, u) * (0.6 if i in [0, 7] else 1.0) + 0.004 * (i % 2), 0), 0.0])
		m.loft(rings, 9)


static func plate_torso(m) -> void:
	m.brush(BODY, STEEL, 0.0, 0.9, 0.33)
	turn(m, Vector3(0, 0.98, 0), Vector3(0, 1.50, 0), [[0, 0.0], [0.004, 0.172], [0.05, 0.168], [0.30, 0.196], [0.62, 0.219], [0.84, 0.196], [0.95, 0.110], [0.98, 0.106], [1, 0.09]], 30, 14, 1.0, 0.84,
		func(u, t):
			var fr := absf(ang(t))
			return [1.0 + 0.010 * cos(t * 26.0) * bell(fr, 0.75) * bell(u - 0.45, 0.28), 1.0 - 0.35 * bell(fr - PI / 2.0, 0.08) - 0.15 * maxf(0.0, -cos(t * 26.0)) * bell(fr, 0.75) * bell(u - 0.45, 0.28), 0.018 * bell(fr, 0.8) * bell(u - 0.5, 0.3)])
	# спідничка зі смуг
	turn(m, Vector3(0, 1.010, 0), Vector3(0, 0.800, 0), [[0, 0.170], [0.24, 0.196], [0.26, 0.190], [0.49, 0.216], [0.51, 0.210], [0.74, 0.236], [0.76, 0.230], [1, 0.252]], 24, 12, 1.0, 0.90, func(u, _t): return [1.0, 1.0 - 0.32 * smoothstep(0.12, 0.0, fposmod(u * 4.0, 1.0)), 0.0])
	m.brush(BODY, Color(0.75, 0.75, 0.75), 1.0, 0.0, 0.95, 1)
	turn(m, Vector3(0, 0.90, 0), Vector3(0, 0.68, 0), [[0, 0.20], [0.4, 0.245], [1, 0.285]], 32, 5, 1.0, 0.95, func(u, t): return [1.0 + 0.055 * cos(t * 13.0) * u, 1.0 - 0.38 * smoothstep(0.0, 1.0, -cos(t * 13.0)) * u, 0.0])


static func plate_arms(m) -> void:
	for s: float in [-1.0, 1.0]:
		m.brush(LUP if s < 0 else RUP, STEEL, 0.0, 0.9, 0.33)
		# наплічник зі смуг, далі наруч
		turn(m, Vector3(0, 0.085, 0), Vector3(0, -0.150, 0), [[0, 0.0], [0.10, 0.070], [0.30, 0.108], [0.33, 0.104], [0.55, 0.112], [0.58, 0.106], [0.80, 0.104], [1, 0.090]], 18, 11, 1.02, 1.08, func(u, _t): return [1.0, 1.0 - 0.35 * (bell(u - 0.32, 0.03) + bell(u - 0.57, 0.03)), 0.0])
		turn(m, Vector3(0, -0.12, 0), Vector3(0, -0.285, 0), [[0, 0.064], [0.6, 0.062], [1, 0.058]], 13, 4, 1.0, 1.0)
		m.brush(LFORE if s < 0 else RFORE, STEEL, 0.0, 0.9, 0.33)
		m.ball(Vector3(0, 0.0, -0.008), Vector3(0.062, 0.052, 0.066), 11, 6)
		m.ball(Vector3(0.056 * s, 0.0, 0.012), Vector3(0.013, 0.050, 0.046), 8, 5)
		turn(m, Vector3(0, -0.030, 0), Vector3(0, -0.225, 0), [[0, 0.056], [0.3, 0.058], [1, 0.043]], 13, 6, 1.0, 1.0, func(_u, t): return [1.0, 1.0 - 0.3 * bell(absf(ang(t)) - 1.6, 0.1), 0.0])
		# рукавиця: розтруб і кулак зі смуг
		turn(m, Vector3(0, -0.170, 0), Vector3(0, -0.250, 0), [[0, 0.066], [0.5, 0.056], [1, 0.042]], 13, 3, 1.0, 1.0)
		_hand(m, s)


static func armet(m) -> void:
	m.brush(HEAD, STEEL, 0.0, 0.9, 0.3)
	turn(m, Vector3(0, 1.525, 0.0), Vector3(0, 1.822, -0.006), [[0, 0.080], [0.12, 0.096], [0.4, 0.113], [0.7, 0.106], [0.9, 0.060], [1, 0.0]], 24, 12, 0.96, 1.12,
		func(u, t):
			var fr := absf(ang(t))
			# забороло клином уперед, над ним щілина
			return [1.0, 1.0 - 0.75 * bell(u - 0.545, 0.022) * bell(fr, 0.75) - 0.3 * bell(fr - 1.25, 0.05) * smoothstep(0.75, 0.6, u), 0.040 * bell(fr, 0.42) * bell(u - 0.33, 0.20)])
	_comb(m, 1.862, 0.010)
	# горжет
	turn(m, Vector3(0, 1.545, 0.0), Vector3(0, 1.435, 0.0), [[0, 0.092], [0.3, 0.098], [0.34, 0.094], [0.65, 0.115], [0.69, 0.110], [1, 0.150]], 20, 9, 1.0, 0.95, func(u, _t): return [1.0, 1.0 - 0.32 * (bell(u - 0.33, 0.03) + bell(u - 0.68, 0.03)), 0.0])
	m.brush(HEAD, Color("#17120f"))
	m.box(Vector3(0, 1.687, 0.124), Vector3(0.125, 0.009, 0.024))
	if m.q == 0:
		for i in 10:
			m.box(Vector3((i % 5 - 2) * 0.017, 1.632 - (i / 5) * 0.018, 0.152 - absf(i % 5 - 2) * 0.012), Vector3(0.0055, 0.0055, 0.010))
