class_name WarSoil
extends WarSystem
## Ґрунт: де вода збирається, а де стікає. war.mud — наскільки розкисло все поле; тут — наскільки саме в цьому місці.
## На рівному — як скрізь (1), у низині й на дні яру до 2, на горбі менше. Та сама сітка малює калюжі (shaders/ground.gdshader, low).

const N := 151                 # вузлів сітки на поле: крок 4 м
const NEAR := 9                # вузлів: з якої околиці стікає вода (36 м)
const LOW := 0.3               # сухіше за це не буває: на горбі теж мокро
const HIGH := 2.0
static var _cache := {}
var grid := PackedFloat32Array()      # порожня — поле рівне


## Рахуємо раз на поле, після висот.
func build() -> void:
	grid = PackedFloat32Array()
	if war.sketchy or war._hg.is_empty():
		return
	var id := hash(war._hg)
	if not _cache.has(id):
		_cache[id] = _make()
	grid = _cache[id]


func _make() -> PackedFloat32Array:
	var h := PackedFloat32Array()
	h.resize(N * N)
	var k: int = (war.HGRID - 1) / (N - 1)
	for j in N:
		for i in N:
			h[j * N + i] = war._hg[j * k * war.HGRID + i * k]
	var sorted := h.duplicate()
	sorted.sort()
	if sorted[-1] - sorted[0] < 0.3:
		return PackedFloat32Array()
	var mid: float = sorted[N * N / 2]
	var around := _blur(_blur(h, 1), N)
	var out := PackedFloat32Array()
	out.resize(N * N)
	for q in N * N:
		# і загальна висота, і чи це западина серед своєї околиці
		out[q] = clampf(1.0 - (h[q] - mid) * 0.10 - (h[q] - around[q]) * 0.32, LOW, HIGH)
	return out


## Середнє вздовж рядка (step 1) чи стовпця (step N).
static func _blur(a: PackedFloat32Array, step: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(N * N)
	for l in N:
		var o: int = l * (N if step == 1 else 1)
		var s := 0.0
		for i in range(-NEAR, NEAR + 1):
			s += a[o + clampi(i, 0, N - 1) * step]
		for i in N:
			out[o + i * step] = s / (NEAR * 2 + 1)
			s += a[o + mini(i + NEAR + 1, N - 1) * step] - a[o + maxi(i - NEAR, 0) * step]
	return out


## У скільки разів тут мокріше, ніж на рівному.
func low(p: Vector2) -> float:
	if grid.is_empty():
		return 1.0
	var q := ((p + Vector2(war.HALF, war.HALF)) / (war.HALF * 2.0) * (N - 1.0)).clamp(Vector2.ZERO, Vector2(N - 1.001, N - 1.001))
	var i := int(q.x)
	var j := int(q.y)
	var o := j * N + i
	return lerpf(lerpf(grid[o], grid[o + 1], q.x - i), lerpf(grid[o + N], grid[o + N + 1], q.x - i), q.y - j)


## Глибина багна в цьому місці: 0 — сухо, 1 — розкисле рівне поле, до 2 — дно яру в сльоту.
func mud(p: Vector2) -> float:
	return war.mud * low(p) if war.mud > 0.0 else 0.0


## Річка (rivers: точки, w — половина ширини, fords: [[x, y, радіус], …]): 0 — берег, 1 — глибока вода, на броді — FORD.
## Для строю це та сама трясовина: повільно, стрій розсипається, з води не розженешся. Тому обхід і дорогу до броду комп'ютер знаходить сам (battle_route).
const FORD := 0.22

func river(p: Vector2) -> float:
	var k := 0.0
	for r in war.spec.get("rivers", []):
		var w := float(r["w"])
		var q := 1.0 - smoothstep(w * 0.75, w * 1.15, war.line_dist(p, r["pts"]))
		if q <= 0.0:
			continue
		for f in r.get("fords", []):
			q *= lerpf(FORD, 1.0, smoothstep(float(f[2]) * 0.75, float(f[2]) * 1.1, p.distance_to(Vector2(f[0], f[1]))))
		k = maxf(k, q)
	return k


## Болото й річка: 0 — сухо, 1 — посередині. Мокре завжди, хоч який день.
func marsh(p: Vector2) -> float:
	var k := river(p) if war.spec.has("rivers") else 0.0
	for m in war.spec.get("marshes", []):
		k = maxf(k, 1.0 - smoothstep(float(m["r"]) * 0.80, float(m["r"]) * 1.05, p.distance_to(Vector2(m["x"], m["y"]))))
	return k


## Найближче сухе місце: туди комп'ютер веде замість трясовини.
func dry(f, p: Vector2) -> Vector2:
	for turn in 3:
		for m in war.spec.get("marshes", []):
			var c := Vector2(m["x"], m["y"])
			var r: float = float(m["r"]) * 1.05 + minf(f.half, 30.0) + 4.0
			if p.distance_to(c) < r:
				p = c + (p - c if p.distance_to(c) > 1.0 else Vector2(-signf(c.x), 0.0)).normalized() * r
	return p


## Стрій у трясовині розпадається, люди втомлюються.
func wade(f, dt: float) -> void:
	if not war.spec.has("marshes") and not war.spec.has("rivers"):
		return
	for b in f.blocks:
		if b.n > 0:
			b.shake += float(war.B["MARSH_SHAKE"]) * marsh(b.c) * (1.0 - b.shake) * dt
	f.fatigue = minf(100.0, f.fatigue + float(war.B["MARSH_TIRE"]) * marsh(f.c) * dt * float(f.moved > 0.1 or f.engaged))


## Що лишається від удару з розгону: останні тридцять метрів кінь місив багно.
func rush(f) -> float:
	var m := 0.0
	for d in [0.0, 15.0, 30.0]:
		m += (mud(f.c - f.face * d) + 1.2 * marsh(f.c - f.face * d)) / 3.0
	return 1.0 - float(war.B["CHARGE_MUD"]) * smoothstep(0.35, 1.2, m)
