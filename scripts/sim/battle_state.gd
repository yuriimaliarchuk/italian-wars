extends RefCounted
## Стан бою: баланс із data/balance.json, поле, рельєф, рів, дим, події для показу.
## Ланцюжок: battle_state → battle_combat → battle_fire → battle_ai → battle_react → battle_men → battle_parts → battle_command → battle_phase → battle (його й створюють).

const U := preload("res://scripts/data_util.gd")
const Formation := preload("res://scripts/sim/formation.gd")
const HALF := 300.0             # поле 600×600 м, центр у нулі
const CELL := 10.0              # клітинка диму
const GN := 60
const TICK := 0.05

static var B := {}
static var FORMS := {}
static var BATTLES := {}

var key := ""
var spec := {}
var forms: Array = []
var by_id := {}                 # номер → формація (і ті, що вже злились назад)
var next_id := 0
var contacts: Array = []        # [частина a, частина b, вісь a→b, проникнення]
var ditch: Array = []           # [a, b, пів ширини]
var smoke := PackedFloat32Array()
var smoke_t := 0.0
var t := 0.0
var done := false
var winner := -1
var events: Array = []          # для картинки й звуку; показ забирає й чистить
var log: Array = []             # {t, side, text}
var ai_sides := [false, true]
var blast_done := false
var trees: Array = []           # {p, kind, s}: справжні стовбури, у них влучають кулі

static var use_native := true   # false — рахувати по-старому, на GDScript (для порівняння й запасний шлях)
var nat = null                  # модуль native/: бійці й політ куль. null — модуль не завантажився


static func load_data() -> void:
	B = U.flatten(U.load_json("res://data/balance.json"))
	FORMS = U.load_json("res://data/formations.json")
	BATTLES = U.load_json("res://data/battles.json")


func setup(k: String) -> void:
	if B.is_empty():
		load_data()
	key = k
	spec = BATTLES[k]
	smoke.resize(GN * GN)
	smoke.fill(0.0)
	if spec.has("ditch"):
		var d: Dictionary = spec["ditch"]
		ditch = [Vector2(d["ax"], d["ay"]), Vector2(d["bx"], d["by"]), float(d["w"])]
	for s in 2:
		for a in spec["army%d" % s]:
			var f := Formation.new()
			f.setup(forms.size(), s, a, FORMS[a["type"]])
			for b in f.blocks:
				b.ammo = int(B["PISTOL_SHOTS"]) if b.pistol else int(B["BALLS"] if b.role in ["gun", "lightgun"] else B["SHOTS"])
				b.ammo0 = b.ammo
				if b.role == "pike":
					b.style = FORMS["_pikes"][str(a.get("pikes", FORMS[a["type"]].get("pikes", "spanish")))]
					b.j_reach = float(b.style["reach"])
				b.fire_t = randf_range(1.0, 4.0)
			forms.append(f)
			by_id[f.id] = f
			next_id = f.id
	number_men()
	_plant()
	if use_native and ClassDB.class_exists("BattleNative"):
		nat = ClassDB.instantiate("BattleNative")
		nat.seed(randi())
		_give_field()


## Дерева гаїв: одні й ті самі для картинки й для куль.
func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for f in spec.get("forests", []):
		var r := float(f["r"])
		for i in int(r * r / 16.0):
			var a := rng.randf() * TAU
			var p := Vector2(f["x"], f["y"]) + Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * r
			trees.append({"p": p, "kind": rng.randi() % 2, "s": rng.randf_range(0.8, 1.35)})


const HGRID := 241
static var _hcache := {}

func _give_field() -> void:
	if not _hcache.has(spec):
		var h := PackedFloat32Array()
		h.resize(HGRID * HGRID)
		for j in HGRID:
			for i in HGRID:
				h[j * HGRID + i] = height(Vector2(i, j) / (HGRID - 1.0) * HALF * 2.0 - Vector2(HALF, HALF))
		_hcache[spec] = h
	nat.set_heights(_hcache[spec], HGRID, HALF)
	var tr := PackedFloat32Array()
	for q in trees:
		tr.append_array([q["p"].x, q["p"].y, 0.32 * q["s"], 7.0 * q["s"]])
	nat.set_trees(tr)


## Перевизначає battle_men: роздає бійцям номери.
func number_men() -> void:
	pass


func side_forms(s: int, only_active := true) -> Array:
	return forms.filter(func(f): return f.side == s and (not only_active or f.active()))


func say(side: int, text: String) -> void:
	for l in log.slice(-12):
		if l["text"] == text and l["side"] == side and t - float(l["t"]) < 10.0:
			return
	log.append({"t": t, "side": side, "text": text})


# ---------- Рельєф ----------

func height(p: Vector2) -> float:
	var z := 0.0
	for h in spec.get("hills", []):
		var d2 := p.distance_squared_to(Vector2(h["x"], h["y"])) / (float(h["r"]) * float(h["r"]))
		if d2 < 5.0:
			z += float(h["h"]) * exp(-d2 * 1.3)
	if not ditch.is_empty():
		var d := seg_dist(p, ditch[0], ditch[1]) / float(ditch[2])
		if d < 3.0:
			z -= 1.7 * exp(-d * d * 2.0)
			# вал із викопаної землі з боку оборонців
			var bk := p - (Vector2(ditch[0]) + Vector2(ditch[1])) / 2.0
			if bk.y > 0.0:
				z += 1.1 * exp(-(d - 1.4) * (d - 1.4) * 5.0)
	return z


static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0))


func in_forest(p: Vector2) -> bool:
	for h in spec.get("forests", []):
		if p.distance_to(Vector2(h["x"], h["y"])) < float(h["r"]):
			return true
	return false


func over_ditch(p: Vector2, extra := 0.0) -> bool:
	return not ditch.is_empty() and seg_dist(p, ditch[0], ditch[1]) < float(ditch[2]) + extra


## Чи перетинає шлях a→b рів.
func path_ditch(a: Vector2, b: Vector2) -> bool:
	return not ditch.is_empty() and Geometry2D.segment_intersects_segment(a, b, ditch[0], ditch[1]) != null


# ---------- Дим ----------

func _cell(p: Vector2) -> int:
	return clampi(int((p.y + HALF) / CELL), 0, GN - 1) * GN + clampi(int((p.x + HALF) / CELL), 0, GN - 1)


func add_smoke(p: Vector2, v: float) -> void:
	var i := _cell(p)
	smoke[i] = minf(1.5, smoke[i] + v)


func smoke_between(a: Vector2, b: Vector2) -> float:
	return minf(1.0, (smoke[_cell(a.lerp(b, 0.1))] + smoke[_cell(a.lerp(b, 0.35))] + smoke[_cell(a.lerp(b, 0.65))]) / 1.6)


func _smoke_step(dt: float) -> void:
	smoke_t += dt
	if smoke_t < 0.5:
		return
	smoke_t = 0.0
	for i in smoke.size():
		if smoke[i] > 0.004:
			smoke[i] *= 0.966
		else:
			smoke[i] = 0.0


# ---------- Геометрія частин ----------

## Перетин двох повернутих прямокутників. Порожній масив — не торкаються, інакше [вісь a→b, глибина].
func overlap(a, b, margin: float) -> Array:
	var d: Vector2 = b.c - a.c
	var fa: Vector2 = a.face
	var fb: Vector2 = b.face
	var ra := Vector2(-fa.y, fa.x)
	var rb := Vector2(-fb.y, fb.x)
	var reach: float = a.hw + a.hd + b.hw + b.hd + margin
	if d.length_squared() > reach * reach:
		return []
	var best := INF
	var bax := Vector2.ZERO
	for ax in [fa, ra, fb, rb]:
		var dist: float = d.dot(ax)
		var o: float = a.hw * absf(ra.dot(ax)) + a.hd * absf(fa.dot(ax)) + b.hw * absf(rb.dot(ax)) + b.hd * absf(fb.dot(ax)) + margin - absf(dist)
		if o <= 0.0:
			return []
		if o < best:
			best = o
			bax = ax if dist >= 0.0 else -ax
	return [bax, best]


## З якого боку частина v приймає удар від a: front, flank, rear.
func side_hit(v, a) -> String:
	if v.allround:
		return "front"
	var d: Vector2 = a.c - v.c
	var fw: Vector2 = v.face
	var y: float = d.dot(fw) / (v.hd + a.hd)
	var x: float = absf(d.dot(Vector2(-fw.y, fw.x))) / (v.hw + minf(a.hw, a.hd))
	if y >= x * 0.8:
		return "front"
	return "rear" if -y >= x else "flank"


## Чи перекриває відрізок a→b прямокутник частини (трохи зменшений).
func blocks_line(bl, a: Vector2, b: Vector2, wide := 0.85) -> bool:
	var fw: Vector2 = bl.face
	var rt := Vector2(-fw.y, fw.x)
	var la := Vector2((a - bl.c).dot(rt), (a - bl.c).dot(fw))
	var lb := Vector2((b - bl.c).dot(rt), (b - bl.c).dot(fw))
	var d := lb - la
	var t0 := 0.0
	var t1 := 1.0
	for i in 2:
		var h: float = (bl.hw if i == 0 else bl.hd) * wide
		if absf(d[i]) < 0.0001:
			if absf(la[i]) > h:
				return false
		else:
			var u := (-h - la[i]) / d[i]
			var w := (h - la[i]) / d[i]
			t0 = maxf(t0, minf(u, w))
			t1 = minf(t1, maxf(u, w))
			if t0 > t1:
				return false
	return true
