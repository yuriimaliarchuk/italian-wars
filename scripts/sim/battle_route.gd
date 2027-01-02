class_name WarRoute
extends WarSystem
## Дорога загону: обходить село, яр, гай, болото, мур і море, а не лізе навпростець. Іде вся формація, окремі бійці дерева й хати огинають самі (native).
## Нічого не заборонено, лише дорожче: коли обхід задовгий чи ціль у самому селі — ідуть навпростець.

const RCELL := 10.0
const RN := 60
# скільки «коштує» метр: яр, село, гай, мур, кілки. Піки й кіннота бояться вузького, стрільці — ні
const COST := {"pike": [5.0, 9.0, 3.5, 2.0, 0.5], "shot": [3.0, 3.0, 1.2, 1.0, 0.5], "cav": [7.0, 14.0, 6.0, 6.0, 16.0], "gun": [10.0, 9.0, 8.0, 6.0, 1.0]}
const WALL := 250.0           # клітинка муру: навпростець не пройти, хіба в пролом
const BOG := {"pike": 6.0, "shot": 5.0, "cav": 40.0, "gun": 40.0}      # болото

var _rbase: Array = []          # по клітинках: [яр, село, гай, мур, кілки, море, болото]
var _rgrid := {}                # рід → AStarGrid2D
var _rworks := -1


func _route_class(f) -> String:
	if f.is_guns():
		return "gun"
	if f.is_cav():
		return "cav"
	for b in f.blocks:
		if b.role == "pike" and b.n > 0:
			return "pike"
	return "shot"


func _route_base() -> void:
	_rbase.clear()
	_rgrid.clear()
	_rworks = war.works.size()
	for j in RN:
		for i in RN:
			var p := Vector2(i + 0.5, j + 0.5) * RCELL - Vector2(war.HALF, war.HALF)
			var v := PackedFloat32Array([0.0, 0.0, 1.0 if war.in_forest(p) else 0.0, 0.0, 0.0, 0.0, war.soil.marsh(p)])
			for r in war.spec.get("ravines", []):
				v[0] = maxf(v[0], 1.0 - smoothstep(float(r["w"]) * 0.8, float(r["w"]) * 1.6, war.line_dist(p, r["pts"])))
			for q in war.spec.get("villages", []):
				v[1] = maxf(v[1], 1.0 - smoothstep(float(q["r"]) * 0.9, float(q["r"]) * 1.25, p.distance_to(Vector2(q["x"], q["y"]))))
			for w in war.works:
				if war.seg_dist(p, w["a"], w["b"]) < RCELL * 0.75:
					v[4 if w["kind"] == "stakes" else 3] = 1.0
			if not war.sea.is_empty() and p.x < war.sea[1] + 8.0:
				v[5] = 1.0
			_rbase.append(v if v.count(0.0) < 7 else PackedFloat32Array())


func _route_grid(k: String) -> AStarGrid2D:
	if _rworks != war.works.size():
		_route_base()
	if _rgrid.has(k):
		return _rgrid[k]
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, RN, RN)
	g.cell_size = Vector2(RCELL, RCELL)
	g.offset = Vector2(RCELL * 0.5 - war.HALF, RCELL * 0.5 - war.HALF)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	g.update()
	var c: Array = COST[k]
	# стрій широкий: зважаємо й на те, що поруч. Розносимо лише від клітинок, де щось є
	var add := PackedFloat32Array()
	add.resize(RN * RN * 7)
	var spill: Array = [1.0, 0.7, 0.25] if k != "shot" else [1.0, 0.4]
	for q in RN * RN:
		var b: PackedFloat32Array = _rbase[q]
		if b.is_empty():
			continue
		var j: int = q / RN
		var i: int = q % RN
		var rr := spill.size() - 1
		for y in range(maxi(0, j - rr), mini(RN, j + rr + 1)):
			for x in range(maxi(0, i - rr), mini(RN, i + rr + 1)):
				var m: float = spill[maxi(absi(x - i), absi(y - j))]
				var o := (y * RN + x) * 7
				for z in 7:
					if b[z] * m > add[o + z]:
						add[o + z] = b[z] * m
	for q in RN * RN:
		var i: int = q % RN
		var j: int = q / RN
		var w := 1.0 + add[q * 7 + 5] * 30.0 + add[q * 7 + 6] * float(BOG[k])
		for z in 5:
			w += add[q * 7 + z] * float(c[z])
		if i < 2 or j < 2 or i > RN - 3 or j > RN - 3:
			w += 2.0              # край поля — теж не місце
		if war.fort.on and war.fort.cell(Vector2(i + 0.5, j + 0.5) * RCELL - Vector2(war.HALF, war.HALF)):
			w += WALL
		if w > 1.0:
			g.set_point_weight_scale(Vector2i(i, j), w)
	_rgrid[k] = g
	return g


func _rcell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x + war.HALF) / RCELL), 0, RN - 1), clampi(int((p.y + war.HALF) / RCELL), 0, RN - 1))


func _line_cost(g: AStarGrid2D, a: Vector2, b: Vector2) -> float:
	var l := a.distance_to(b)
	var n := maxi(1, int(l / 5.0))
	var s := 0.0
	for i in n:
		s += g.get_point_weight_scale(_rcell(a.lerp(b, (i + 0.5) / n)))
	return s / n * l


## Рахуємо заздалегідь, щоб перший наказ не смикав картинку.
func warm_routes() -> void:
	for k in COST:      # усі роди: загін без пік стає стрілецьким посеред бою
		_route_grid(k)


## Куди йти просто зараз, щоб дійти до goal. Порожній маршрут — навпростець.
func route_step(f, goal: Vector2) -> Vector2:
	if f.c.distance_to(goal) < 40.0 and not (war.fort.on and war.fort.between(f.c, goal)):
		f.route = []
		return goal
	if war.t > f.route_t or f.route_to.distance_to(goal) > 25.0:
		var way := _find_route(f, goal)
		# дві дороги майже однакові — їдуть тією, якою вже їдуть, а не розвертаються що кілька секунд
		var keep: bool = not f.route.is_empty() and f.route_to.distance_to(goal) < 60.0 and _way_cost(f, f.route, goal) < _way_cost(f, way, goal) * 1.2
		f.route_t = war.t + 4.0 + (f.id % 5) * 0.3
		f.route_to = goal
		if not keep:
			f.route = way
	while not f.route.is_empty() and f.c.distance_to(f.route[0]) < 10.0:
		f.route.pop_front()
	return goal if f.route.is_empty() else f.route[0]


func _way_cost(f, way: Array, goal: Vector2) -> float:
	var g := _route_grid(_route_class(f))
	var from: Vector2 = f.c
	var s := 0.0
	for p in way + [goal]:
		s += _line_cost(g, from, p)
		from = p
	return s


func _find_route(f, goal: Vector2) -> Array:
	var g := _route_grid(_route_class(f))
	var straight := _line_cost(g, f.c, goal)
	if straight < f.c.distance_to(goal) * 1.3:
		return []
	var raw := g.get_point_path(_rcell(f.c), _rcell(goal))
	if raw.size() < 3:
		return []
	raw[0] = f.c
	raw[-1] = goal
	var acc := PackedFloat32Array([0.0])
	for i in range(1, raw.size()):
		acc.append(acc[-1] + _line_cost(g, raw[i - 1], raw[i]))
	if acc[-1] > straight * 0.85:
		return []
	# натягуємо нитку: лишаються тільки справжні повороти
	var out: Array = []
	var i := 0
	while i < raw.size() - 1:
		var j := raw.size() - 1
		while j > i + 1 and _line_cost(g, raw[i], raw[j]) > (acc[j] - acc[i]) * 1.04 + 1.0:
			j -= 1
		if j < raw.size() - 1:
			out.append(raw[j])
		i = j
	return out


## Де зараз край води. Приплив: sea = [x спершу, x наприкінці, секунд].
func sea_x() -> float:
	return -INF if war.sea.is_empty() else lerpf(war.sea[0], war.sea[1], clampf(war.t / maxf(1.0, war.sea[2]), 0.0, 1.0))
