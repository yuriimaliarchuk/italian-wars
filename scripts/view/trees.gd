extends RefCounted
## Дерева: стовбур із корінням, сучки, що гнуться, і крона з гілок (tools/gen_leaves.py). Картка росте від сучка назовні, тож край крони рваний, а не круглий.
## Породи: oak, old (кремезніший), poplar, birch — на полі й поруч; belt, wood — прості, для узлісь і обрію; bush — кущ.

const Gfx := preload("res://scripts/view/gfx.gd")
const LEAVES := preload("res://assets/battle/leaves.png")
# [висота стовбура, радіус унизу, кольори кори, листя, яка гілка з картинки]
const KINDS := {
	"oak": [5.2, 0.30, "#5d4c3b", "#626b3a", 0],
	"old": [4.6, 0.46, "#574a3c", "#585f34", 0],
	"poplar": [10.5, 0.30, "#6b6050", "#56633a", 1],
	"birch": [10.5, 0.17, "#c2bdae", "#74793f", 1],
	"belt": [5.0, 0.30, "#4a3e30", "#565f33", 0],
	"wood": [4.6, 0.40, "#4a3b2c", "#4b5a2e", 0],
	"bush": [0.0, 0.0, "#4a3b2c", "#5e5b3c", 0],
}

static var _made := {}


static func mesh(kind: String) -> ArrayMesh:
	if not _made.has(kind):
		_made[kind] = _build(kind)
	return _made[kind]


static func forget() -> void:
	_made.clear()


static func _build(kind: String) -> ArrayMesh:
	var k: Array = KINDS[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + KINDS.keys().find(kind)
	var near: bool = not kind in ["belt", "wood"]
	var top: float = k[0]
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	bark.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var tips: Array = []          # [звідки росте гілка, куди, розмір]
	if top > 0.0:
		_trunk(kind, k, near, rng, bark, tips)
	else:
		for i in 26:
			var a := i * 2.4
			var up := rng.randf_range(0.15, 1.2)
			var o := Vector3(cos(a), up, sin(a)).normalized()
			tips.append([Vector3(cos(a) * 0.12, 0.05, sin(a) * 0.12) + o * rng.randf_range(0.0, 0.35), o, rng.randf_range(0.34, 0.74)])
	var me := ArrayMesh.new()
	if top > 0.0:
		bark.commit(me)
		var bm := ShaderMaterial.new()
		bm.shader = load("res://shaders/bark.gdshader")
		bm.set_shader_parameter("tone", Color(k[2]))
		bm.set_shader_parameter("birch", 1.0 if kind == "birch" else 0.0)
		me.surface_set_material(0, bm)
	_crown(kind, k, near, rng, tips, me)
	return me


## Стовбур і сучки; кінці сучків стають місцями, звідки росте листя.
static func _trunk(kind: String, k: Array, near: bool, rng: RandomNumberGenerator, st: SurfaceTool, tips: Array) -> void:
	var top: float = k[0]
	var r: float = k[1]
	var line: Array = []
	var bend := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)) * (0.35 if kind in ["poplar", "birch"] else 1.0)
	var n := 8 if near else 2
	for i in n + 1:
		var t := float(i) / n
		var fat := r * (lerpf(1.0, 0.42 if not kind in ["poplar", "birch"] else 0.14, t) + 0.75 * pow(maxf(0.0, 1.0 - t * 5.0), 2.0))
		line.append([Vector3(0, -0.4 + (top + 0.4) * t, 0) + bend * sin(t * 3.0) * 0.5, fat])
	_limb(st, line, 10 if near else 3, r * 0.28 if near else 0.001)
	var at := func(h: float) -> Vector3:
		var t := clampf((h + 0.4) / (top + 0.4), 0.0, 1.0)
		return Vector3(0, h, 0) + bend * sin(t * 3.0) * 0.5
	if kind == "poplar":
		for i in 44:
			var h := 1.3 + (top - 1.0) * i / 44.0
			var o := Vector3(cos(i * 2.4) * 0.42, 1.0, sin(i * 2.4) * 0.42).normalized()
			tips.append([at.call(h), o, 1.25 * (1.0 - 0.45 * absf(float(i) / 44.0 - 0.35))])
		return
	if kind == "birch":
		for i in 15:
			var h := 3.6 + (top - 3.8) * i / 15.0
			var a := i * 2.4
			var long := 2.1 * (1.0 - 0.72 * i / 15.0)
			var o := Vector3(cos(a), 0.9, sin(a)).normalized()
			var p0: Vector3 = at.call(h)
			var p1 := p0 + o * long
			_limb(st, [[p0, 0.055], [p0.lerp(p1, 0.5) + Vector3.UP * 0.12, 0.035], [p1, 0.012]], 4, 0.0)
			for j in 3:           # берізка опускає кінчики
				var d := (Vector3(cos(a), -0.35, sin(a)) + Vector3(rng.randfn(), rng.randfn() * 0.4, rng.randfn()) * 0.5).normalized()
				tips.append([p0.lerp(p1, 0.45 + j * 0.27), d, rng.randf_range(0.62, 0.88)])
		tips.append([at.call(top - 0.6), Vector3.UP, 0.8])
		return
	# дуб і його рідня: важкі сучки в боки, кожен ділиться натроє
	var arms := {"oak": 8, "old": 9, "belt": 6, "wood": 4}[kind] as int
	var span := 1.25 if kind == "old" else 1.0
	for i in arms + 1:
		var a := i * 2.4 + rng.randf_range(-0.3, 0.3)
		var last: bool = i == arms
		var h: float = top if last else lerpf(2.3, top - 0.2, float(i) / arms)
		var o := Vector3(0.15, 1, 0.1).normalized() if last else Vector3(cos(a), rng.randf_range(0.28, 0.75) + 0.5 * i / arms, sin(a)).normalized()
		var long: float = (1.9 if last else lerpf(2.5, 1.7, float(i) / arms) * rng.randf_range(0.85, 1.15)) * span
		var p0: Vector3 = at.call(h)
		var p2 := p0 + o * long + Vector3.UP * 0.35
		var p1 := p0.lerp(p2, 0.5) - Vector3.UP * rng.randf_range(-0.05, 0.25)
		if near:
			_limb(st, [[p0, r * 0.40], [p0.lerp(p1, 0.5), r * 0.30], [p1, r * 0.24], [p1.lerp(p2, 0.6), r * 0.15], [p2, r * 0.07]], 6, 0.0)
		var subs := 4 if near else (3 if kind == "belt" else 2)
		for j in subs:
			var s0 := p1.lerp(p2, float(j) / maxf(1.0, subs - 1))
			var d := (o + Vector3(rng.randfn(), rng.randfn() * 0.55, rng.randfn()) * 0.62).normalized()
			var s1 := s0 + d * rng.randf_range(0.55, 1.05) * span
			if near:
				_limb(st, [[s0, r * 0.13], [s0.lerp(s1, 0.5) + Vector3.UP * 0.06, r * 0.08], [s1, r * 0.03]], 4, 0.0)
				for q in 3:
					var e := (d + Vector3(rng.randfn(), rng.randfn() * 0.6 + 0.15, rng.randfn()) * 0.6).normalized()
					tips.append([s0.lerp(s1, 0.25 + q * 0.35), e, rng.randf_range(0.72, 1.02) * span])
			else:
				tips.append([s0, d, rng.randf_range(1.15, 1.45) * (1.25 if kind == "wood" else 1.0)])


## Сучок: кільця вздовж ламаної. flare — коріння: стовбур унизу з жолобами.
static func _limb(st: SurfaceTool, line: Array, seg: int, flare: float) -> void:
	var rows: Array = []
	for i in line.size():
		var fw: Vector3 = (line[mini(i + 1, line.size() - 1)][0] - line[maxi(i - 1, 0)][0]).normalized()
		var rt := fw.cross(Vector3(0.13, 0.05, 1.0)).normalized()
		var up := rt.cross(fw)
		var row: Array = []
		for j in seg + 1:
			var a := TAU * j / seg
			var o := rt * cos(a) + up * sin(a)
			var root := flare * pow(maxf(0.0, 1.0 - i * 0.55), 2.0) * maxf(0.0, cos(a * 5.0 * 0.6 + 0.7))
			row.append([line[i][0] + o * (float(line[i][1]) + root), o, Color(line[i][0].x, line[i][0].y, line[i][0].z, 0.0 if flare > 0.0 else 1.0)])
		rows.append(row)
	for i in rows.size() - 1:
		for j in seg:
			for t in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var v: Array = rows[i + t[0]][j + t[1]]
				st.set_normal(v[1])
				st.set_custom(0, v[2])
				st.add_vertex(v[0])


static func _crown(kind: String, k: Array, near: bool, rng: RandomNumberGenerator, tips: Array, me: ArrayMesh) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
	var mid := Vector3.ZERO
	var low := INF
	var high := -INF
	for t in tips:
		var e: Vector3 = t[0] + t[1] * t[2]
		mid += e / tips.size()
		low = minf(low, e.y)
		high = maxf(high, e.y)
	var wide := 0.1
	for t in tips:
		wide = maxf(wide, ((t[0] + t[1] * t[2]) - mid).length())
	var cell: int = k[4]
	for t in tips:
		var up: Vector3 = t[1]
		for turn in (2 if near else 1):
			var side := up.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
			if turn == 1:
				side = up.cross(st_last).normalized()
			st_last = side
			var fw := side.cross(up)
			var sz: float = t[2]
			var o: Vector3 = t[0] - up * sz * 0.15
			for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
				var v := o + side * q.x * sz * 0.95 + up * q.y * sz * 1.9 + fw * (0.22 * sz * q.y * q.y)          # гілка трохи вигнута
				var d := (v - mid) / wide
				# ближче до середини крони й до споду темніше: світло туди не доходить
				var ao := clampf(0.44 + 0.55 * d.length() + 0.30 * (v.y - low) / maxf(0.1, high - low), 0.44, 1.2)
				st.set_normal((d * Vector3(1, 0.8, 1) + Vector3(0, 0.30, 0) + up * 0.35).normalized())
				st.set_uv(Vector2((q.x * 0.5 + 0.5 + cell) * 0.5, 1.0 - q.y))
				st.set_color(Color(ao, rng.randf() if q == Vector2(-1, 0) else 0.5, 0))
				st.set_custom(0, Color(o.x + up.x * sz, o.y + up.y * sz, o.z + up.z * sz))
				st.add_vertex(v)
	st.commit(me)
	var lm := ShaderMaterial.new()
	lm.shader = load("res://shaders/leaves.gdshader")
	lm.set_shader_parameter("tex", Gfx.soft(LEAVES))
	lm.set_shader_parameter("tone", Color(k[3]))
	lm.set_shader_parameter("part", 1.0)
	me.surface_set_material(me.get_surface_count() - 1, lm)

static var st_last := Vector3.RIGHT
