class_name WarState
extends RefCounted
## Стан бою: баланс із data/balance.json, поле, рельєф, рів, дим, події для показу.
## Системи (вогонь, мораль, ШІ…) лежать окремо, у battle_*.gd: див. system.gd. Сам бій збирає battle.gd.

const U := preload("res://scripts/data_util.gd")
const Formation := preload("res://scripts/sim/formation.gd")
const Doctrine := preload("res://scripts/sim/doctrine.gd")
const Dice := preload("res://scripts/sim/dice.gd")
const Tape := preload("res://scripts/sim/tape.gd")
const HALF := 300.0             # поле 600×600 м, центр у нулі
const CELL := 10.0              # клітинка диму
const GN := 60
const TICK := 0.05

static var B := {}
static var FORMS := {}
static var BATTLES := {}
const Lib := preload("res://scripts/sim/library.gd")
static var B0 := {}              # числа балансу без поправок окремої битви
static var sketchy := false        # редактор карт: сітка висот не потрібна, бо люди лише стоять

# системи бою: кожна — свій файл, лежить у battle_*.gd, бачить бій через war
var combat: WarCombat
var fire: WarFire
var battery: WarBattery
var ai: WarAi
var react: WarReact
var skirmish: WarSkirmish
var riders: WarRiders
var crowd: WarCrowd
var parts: WarParts
var command: WarCommand
var phase: WarPhase
var auto: WarAuto
var doctrine: WarDoctrine
var crew: WarCrew
var land: WarLand
var plan: WarPlan
var grand: WarGrand
var merge: WarMerge
var route: WarRoute
var mood: WarMood
var steady: WarSteady
var afoot: WarAfoot
var evolve: WarEvolve
var serry: WarSerry
var soil: WarSoil
var late: WarLate
var fort: WarFort

var key := ""
var dice_seed := 0               # з нього починаються всі кості бою
var spec := {}
var forms: Array = []
var by_id := {}                 # номер → формація (і ті, що вже злились назад)
var next_id := 0
var contacts: Array = []        # [частина a, частина b, вісь a→b, проникнення]
var ditch: Array = []           # [a, b, пів ширини]
var smoke := PackedFloat32Array()
var smoke_t := 0.0
var t := 0.0
var ticks := 0
var tape = null                 # «чорна скринька» (tape.gd); пише лише справжня гра
var done := false
var winner := -1
var events: Array = []          # для картинки й звуку; показ забирає й чистить
var log: Array = []             # {t, side, text}
var ai_sides := [false, true]
var blast_done := false
var houses: Array = []          # {p, a, w, l, h, kind}: хати, церква; крізь них не пройти
var trees: Array = []           # {p, kind, s}: справжні стовбури, у них влучають кулі

# поле бою (battle_field.gd)
var rain := 0.0                 # 0…1
var fog := 0.0
var night := 0.0                 # 0 день … 1 ніч: б'ються при смолоскипах
var mud := 0.0                  # розкисла земля
const SKY_SOON := 30.0          # за скільки секунд до зміни її видно на небі (на годиннику гравця — хвилина)
var sky_said := ""
var weather: Array = []         # [[мить, дощ, туман, ніч], …]
var works: Array = []           # {kind: wall|hedge|stakes|gabions, a, b, side}
var goals: Array = []           # мети битви: {x, y, r, name, owner, w, now, p, score, limit}; w — вага, 1 — досить її самої
var goal := {}                  # головна, goals[0]: за нею строк бою
var ransom := [0, 0]
var why_end := ""
var lost_t := [0.0, 0.0]        # скільки секунд сторона безнадійно слабша (battle._hopeless)
static var weather_pick := ""   # меню: "" — як у битві, clear, rain, fog, change, dusk, night, chance (як випаде, з зерна бою)
const WEATHERS := {"clear": [[0, 0, 0]], "rain": [[0, 0.9, 0.25]], "fog": [[0, 0, 1], [150, 0, 0.9], [230, 0, 0.15]], "change": [[0, 0, 0], [50, 0, 0.1], [75, 1, 0.3], [150, 0.9, 0.3], [190, 0, 0.1], [260, 0, 0]], "dusk": [[0, 0, 0, 0.1], [70, 0, 0.05, 0.4], [150, 0, 0.1, 1]], "night": [[0, 0, 0.05, 1]]}

var sea: Array = []              # [x краю води спершу, x наприкінці, за скільки секунд]. Вода — ліворуч від x
var nat = null                  # модуль на C++ (native/): кожен боєць і кожна куля


static func load_data() -> void:
	Lib.read()
	B0 = U.flatten(U.load_json("res://data/balance.json"))
	B = B0
	FORMS = U.load_json("res://data/formations.json")
	for k in Lib.sorted("units", FORMS.get("_order", [])):
		var d := Lib.unit(k)
		if d.has("blocks") and d.has("modes"):       # без цього в бій не можна; що не так, скаже data_check.gd
			FORMS[k] = d
	var was := BATTLES
	BATTLES = U.load_json("res://data/battles.json")
	Doctrine.load_data()
	for k in Lib.sorted("battles", BATTLES.get("_order", [])):
		BATTLES[k] = Lib.battle(k)
		if not BATTLES[k].has("tab"):
			BATTLES[k]["tab"] = "own"
	for k in was:                # чернетка редактора й тестові битви живуть лише в пам'яті
		if str(k).begins_with("_") and not BATTLES.has(k):
			BATTLES[k] = was[k]


## Без модуля бою не буде. Чому його може не бути, каже main.gd.
static func ready() -> bool:
	return ClassDB.class_exists("BattleNative")


const COUNTERMARCH := 1594       # відтоді голландська й шведська муштра вміє контрмарш; терції б'ють хвилею рядів

func setup(k: String, dice := -1) -> void:
	if B.is_empty():
		load_data()
	dice_seed = dice if dice >= 0 else randi()
	Dice.r.seed = dice_seed
	key = k
	smoke.resize(GN * GN)
	smoke.fill(0.0)
	sketch(BATTLES[k])
	B = B0 if not spec.has("balance") else B0.merged(spec["balance"], true)
	for s in 2:
		for i in spec["army%d" % s].size():
			var a: Dictionary = spec["army%d" % s][i]
			var f := Formation.new()
			var d := era(a["type"], int(spec.get("year", 0)))
			if a.has("doctrine"):
				f.doctrine = a["doctrine"]
				f.perks = Doctrine.chosen(k, s, i, a, int(spec.get("year", 9999)))
				Doctrine.train_all(f)
				f.counter = "countermarch" in f.perks
				d = Doctrine.apply(FORMS[a["type"]], f.doctrine, f.perks)
			else:
				f.counter = int(spec.get("year", 0)) >= COUNTERMARCH and bool(d.get("counter", false))
			if a.has("set"):             # поправки саме цьому загонові
				d = Lib.patch(d, a["set"])
				if f.perks == null:
					f.counter = int(spec.get("year", 0)) >= COUNTERMARCH and bool(d.get("counter", false))
			f.setup(forms.size(), s, a, d)
			f.pic = str(a.get("pic", ""))
			f.disc = clampf(f.disc + f.disc_perk, 0.1, 1.0)
			f.tongue = str(a.get("tongue", d.get("tongue", "")))
			f.morale0 += float(spec.get("spirit", [0, 0])[s])      # вирівнює сторони саме цієї битви
			f.morale = f.morale0
			for b in f.blocks:
				b.ammo = b.arms if b.dart else int(B["CARBINE_SHOTS"]) if b.carbine else int(B["PISTOL_SHOTS"]) if b.pistol else int(B["BALLS"] if b.role in ["gun", "lightgun"] else B["SHOTS"])
				b.ammo0 = b.ammo
				if f.perks != null:
					Doctrine.train(b, f.doctrine, f.perks)
				if b.role == "pike":
					b.style = FORMS["_pikes"][str(a.get("pikes", d.get("pikes", "spanish")))]
					b.j_reach = float(b.style["reach"])
					b.j_tip = clampf(5.4 - float(b.style["behind"]), 3.6, 4.9)
				b.fire_t = Dice.r.randf_range(1.0, 4.0)
			if f.is_cav() and f.blocks[0].pistol:
				f.skirmish = f.md()["fire"] == "caracole"
			riders.saddle(f)
			forms.append(f)
			by_id[f.id] = f
			next_id = f.id
	_ground_cache()
	crowd.number_men()
	crew.muster_staff()
	riders.muster_led()
	steady.muster_coh()
	serry.muster()
	afoot.muster_afoot()
	if not sketchy:
		late.hold_back()
	nat = ClassDB.instantiate("BattleNative")
	nat.seed(Dice.r.randi())
	_give_field()


## Саме поле, без військ: рельєф, рови, гаї, хати, укриття, погода, мета. Редактор карт кличе це на кожну правку.
## Погода «як випаде»: ясно, туман, що розходиться, або дощ, що зривається й минає. Береться з зерна бою своїми костями, тож запис бою грає ту саму.
func _chance() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = dice_seed * 7 + 3
	var k := r.randf()
	var t := r.randf_range(45.0, 130.0)
	if k < 0.30:
		return [[0, 0, 0]]
	if k < 0.58:
		return [[0, 0, r.randf_range(0.55, 1.0)], [t, 0, 0.5], [t + 60.0, 0, 0.05]]
	var hard := r.randf_range(0.5, 1.0)
	var long := r.randf_range(40.0, 110.0)
	var out := [[0, 0, 0], [t, 0, 0.05], [t + 18.0, hard, 0.2], [t + 18.0 + long, hard * 0.9, 0.2], [t + 50.0 + long, 0, 0.05]]
	if k > 0.88:         # злива налітає двічі
		out.append_array([[t + 110.0 + long, 0, 0.05], [t + 130.0 + long, 0.8, 0.25]])
	return out


## Яка погода буде за скільки секунд: [дощ, туман, ніч].
func weather_at(at: float) -> Array:
	if weather.is_empty():
		return [rain, fog, night]
	var i := 0
	while i + 1 < weather.size() and float(weather[i + 1][0]) <= at:
		i += 1
	var a: Array = weather[i]
	var z: Array = weather[mini(i + 1, weather.size() - 1)]
	var k := clampf((at - float(a[0])) / maxf(1.0, float(z[0]) - float(a[0])), 0.0, 1.0)
	return [lerpf(float(a[1]), float(z[1]), k), lerpf(float(a[2]), float(z[2]), k), lerpf(_nt(a), _nt(z), k)]


## Куди йде погода: "" або gather — збирається на дощ, ease — ущухає, lift — туман рідшає, sink — сідає.
func weather_turn() -> String:
	var q := weather_at(t + SKY_SOON)
	if rain < 0.15 and float(q[0]) >= 0.3: return "gather"
	if rain >= 0.3 and float(q[0]) < 0.3: return "ease"
	if fog > 0.35 and float(q[1]) <= 0.35: return "lift"
	if fog <= 0.35 and float(q[1]) > 0.35: return "sink"
	return ""


const OMEN_MISS := 0.2         # як часто прогноз помиляється
const TRUE_TABS := ["italy", "thirty"]      # історичні битви: яка була погода, відомо напевно

## Прогноз на розстановці, словами й без часу. Те, що вже є, видно й так: помилитись можна лише про дальше.
## Помилка — із зерна бою окремою лічбою, тож запис грає те саме, а сам бій про прогноз не знає.
func omen() -> String:
	if rain >= 0.3:
		return "іде дощ"
	var wet := weather.any(func(q): return float(q[1]) >= 0.3)
	var lifts := fog > 0.35 and weather.any(func(q): return float(q[2]) <= 0.35)
	if omen_wrong():
		if fog > 0.35:
			lifts = not lifts
		else:
			wet = not wet
	if fog > 0.35:
		return "туман розійдеться" if lifts else "туман"
	return "можливий дощ" if wet else "ясно"


func omen_wrong() -> bool:
	if spec.get("tab", "") in TRUE_TABS:
		return false
	var d := RandomNumberGenerator.new()
	d.seed = hash([dice_seed, "прогноз"])
	return d.randf() < OMEN_MISS


func sketch(from: Dictionary) -> void:
	spec = from
	sea = spec.get("sea", [])
	ditch = []
	if spec.has("ditch"):
		var d: Dictionary = spec["ditch"]
		ditch = [Vector2(d["ax"], d["ay"]), Vector2(d["bx"], d["by"]), float(d["w"])]
	weather = _chance() if weather_pick == "chance" else (WEATHERS[weather_pick] if WEATHERS.has(weather_pick) else spec.get("weather", []))
	rain = 0.0
	fog = 0.0
	mud = 0.0
	night = 0.0
	if not weather.is_empty():
		rain = float(weather[0][1])
		fog = float(weather[0][2])
		mud = rain * 0.5
		night = _nt(weather[0])
	works = []
	for w in spec.get("works", []):
		works.append({"kind": w["kind"], "a": Vector2(w["ax"], w["ay"]), "b": Vector2(w["bx"], w["by"]), "side": -1})
	goals = []
	for g: Dictionary in ([spec["goal"]] if spec.has("goal") else []) + spec.get("goals", []):
		var q := g.duplicate()
		q.merge({"owner": -1, "w": 1.0 if goals.is_empty() else 0.5})
		q.merge({"now": int(q["owner"]), "p": 0.0, "score": 0.0, "by": -1})
		goals.append(q)
	goal = goals[0] if not goals.is_empty() else {}
	_plant()
	_build_houses()
	fort.build()


## Формація такою, якою була того року: ключ "eras" у formations.json — список змін, кожна від свого "from".
## Пізніша доба лягає поверх ранішої; частини зливаються за id, шикування — за назвою, решта просто міняється.
static func era(type: String, year: int) -> Dictionary:
	var base: Dictionary = FORMS[type]
	if base.has("base"):           # спершу основа такою, якою була того року, тоді власні відміни роду
		var own: Dictionary = Lib.raw["units"][type].duplicate(true)
		own.erase("eras")
		var eras = base.get("eras", [])
		base = Lib.patch(era(str(base["base"]), year), own)
		base["kin"] = FORMS[type]["kin"]
		base["eras"] = eras
	var steps: Array = base.get("eras", []).filter(func(e): return year >= int(e["from"]))
	if steps.is_empty():
		return base
	var d := base.duplicate(true)
	for e in steps:
		for k in e:
			if k == "blocks":
				for q in e[k]:
					for b in d["blocks"]:
						if b["id"] == q["id"]:
							b.merge(q, true)
			elif k == "modes":
				for m in e[k]:
					for w in e[k][m]:
						if w == "at":
							for id in e[k][m]["at"]:
								d["modes"][m]["at"][id].merge(e[k][m]["at"][id], true)
						else:
							d["modes"][m][w] = e[k][m][w]
			else:
				d[k] = e[k]
	return d


static func _nt(w: Array) -> float:
	return float(w[3]) if w.size() > 3 else 0.0


## Дерева гаїв: одні й ті самі для картинки й для куль.
func _plant() -> void:
	trees = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for f in spec.get("forests", []):
		var r := float(f["r"])
		for i in int(r * r / 16.0):
			var a := rng.randf() * TAU
			var p := Vector2(f["x"], f["y"]) + Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * r
			trees.append({"p": p, "kind": rng.randi() % 2, "s": rng.randf_range(0.8, 1.35)})


const HGRID := 301
static var _hcache := {}
var _hg := PackedFloat32Array()

## Висоти поля рахуємо раз на битву: далі всі питають сітку.
func _ground_cache() -> void:
	if sketchy:
		_hg = PackedFloat32Array()
		_hg.resize(HGRID * HGRID)
		soil.build()
		return
	var id := hash([spec.get("hills"), spec.get("ravines"), spec.get("ditch"), spec.get("sea"), spec.get("rivers"), spec.get("walls")])
	if not _hcache.has(id):
		var h := PackedFloat32Array()
		h.resize(HGRID * HGRID)
		for j in HGRID:
			for i in HGRID:
				h[j * HGRID + i] = height_exact(Vector2(i, j) / (HGRID - 1.0) * HALF * 2.0 - Vector2(HALF, HALF))
		_hcache[id] = h
	_hg = _hcache[id]
	soil.build()


## Хати села: стоять уздовж вулиць, кожна трохи інакша, але завжди ті самі.
func _build_houses() -> void:
	houses = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for v in spec.get("villages", []):
		for q in v["houses"]:
			var kind: String = q[3] if q.size() > 3 else "house"
			houses.append({"p": Vector2(v["x"] + q[0], v["y"] + q[1]), "a": deg_to_rad(float(q[2])), "kind": kind,
				"l": (15.0 if kind == "church" else rng.randf_range(8.5, 11.0)), "w": (7.5 if kind == "church" else rng.randf_range(6.0, 7.0)), "h": (7.0 if kind == "church" else rng.randf_range(3.4, 4.4)), "s": rng.randf()})
			if v.has("fire"):          # палає від самого початку
				houses[-1]["fire"] = -float(v["fire"]) * fposmod(houses[-1]["s"] * 7.3, 1.0)


## Кола, що їх обтікають люди: по два-три на хату.
func house_rounds() -> PackedVector3Array:
	var out := PackedVector3Array()
	for h in houses:
		var u: Vector2 = Vector2.from_angle(h["a"])
		var r: float = h["w"] * 0.5 + 0.7
		var e: float = h["l"] * 0.5 - h["w"] * 0.5
		var n := 3 if e > 2.5 else 2
		for i in n:
			var p: Vector2 = h["p"] + u * lerpf(-e, e, float(i) / (n - 1))
			out.append(Vector3(p.x, p.y, r))
	return out


func _rocks() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for q in house_rounds():
		out.append_array([q.x, q.y, q.z])
	return out


## Чи затуляє хата пряму a→b.
func house_between(a: Vector2, b: Vector2) -> bool:
	for h in houses:
		if seg_dist(h["p"], a, b) < h["l"] * 0.5:
			var u: Vector2 = Vector2.from_angle(h["a"]) * h["l"] * 0.5
			if Geometry2D.segment_intersects_segment(a, b, h["p"] - u, h["p"] + u) != null or seg_dist(h["p"], a, b) < h["w"] * 0.45:
				return true
	return false


## Наскільки важко йти строєм: яр, вулиці села. 0 — рівне поле.
func rough(p: Vector2) -> float:
	var k := 0.0
	for r in spec.get("ravines", []):
		var d := line_dist(p, r["pts"])
		k = maxf(k, 1.0 - smoothstep(float(r["w"]) * 0.7, float(r["w"]) * 1.4, d))
	for v in spec.get("villages", []):
		k = maxf(k, 0.7 * (1.0 - smoothstep(float(v["r"]) * 0.8, float(v["r"]) * 1.1, p.distance_to(Vector2(v["x"], v["y"])))))
	return k


static func line_dist(p: Vector2, pts: Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		best = minf(best, seg_dist(p, Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1])))
	return best


func _give_field() -> void:
	nat.set_heights(_hg, HGRID, HALF)
	var tr := PackedFloat32Array()
	for q in trees:
		tr.append_array([q["p"].x, q["p"].y, 0.32 * q["s"], 7.0 * q["s"]])
	for q in house_rounds():
		tr.append_array([q.x, q.y, q.z - 0.7, 5.0])
	nat.set_trees(tr)
	nat.set_rocks(_rocks())
	fort.give()


## Чи бачить ворог цей загін (кожен загін має лише одного ворога).
func known(o) -> bool:
	return o == null or t - o.seen_t < 2.5


const COVER := {"wall": 0.65, "gabions": 0.6, "hedge": 0.3, "stakes": 0.12}

## Яку частку куль спиняє укриття перед людьми в точці p, коли стріляють з боку from.
func cover_at(p: Vector2, from: Vector2) -> float:
	if fort.on:
		var k: float = fort.parapet(p, from)
		if k > 0.0:
			return k
	for w in works:
		if seg_dist(p, w["a"], w["b"]) < 6.5 and Geometry2D.segment_intersects_segment(p, p + (from - p).limit_length(8.0), w["a"], w["b"]) != null:
			return COVER[w["kind"]]
	return 0.0


## Чи переходить тут загін через укриття.
func over_work(p: Vector2, r: float) -> bool:
	for w in works:
		if w["kind"] != "stakes" and seg_dist(p, w["a"], w["b"]) < r:
			return true
	return false


func side_forms(s: int, only_active := true) -> Array:
	return forms.filter(func(f): return f.side == s and (not only_active or f.active()))


func say(side: int, text: String, who := -1) -> void:
	for l in log.slice(-12):
		if l["text"] == text and l["side"] == side and l["who"] == who and t - float(l["t"]) < 10.0:
			return
	log.append({"t": t, "side": side, "text": text, "who": who})


## Те саме від імені загону: однакових назв буває кілька, тож журнал пам'ятає, хто саме.
func tell(f, text: String) -> void:
	say(f.side, text, f.id)


# ---------- Рельєф ----------

func height(p: Vector2) -> float:
	var q := (p + Vector2(HALF, HALF)) / (HALF * 2.0) * (HGRID - 1.0)
	if q.x < 0.0 or q.y < 0.0 or q.x >= HGRID - 1.0 or q.y >= HGRID - 1.0 or _hg.is_empty():
		return height_exact(p)
	var i := int(q.x)
	var j := int(q.y)
	var u := q.x - i
	var o := j * HGRID + i
	return lerpf(lerpf(_hg[o], _hg[o + 1], u), lerpf(_hg[o + HGRID], _hg[o + HGRID + 1], u), q.y - j)


func height_exact(p: Vector2) -> float:
	var z := 0.0
	if not sea.is_empty() and p.x < sea[1]:
		# пляж полого сходить під воду
		z -= 1.4 * clampf((sea[1] - p.x) / (sea[1] - sea[0]), 0.0, 1.0) + 0.05 * maxf(0.0, sea[0] - p.x)
	for h in spec.get("hills", []):
		if h.has("x2"):
			# гряда: пагорб, витягнутий уздовж відрізка
			var rd := seg_dist(p, Vector2(h["x"], h["y"]), Vector2(h["x2"], h["y2"])) / float(h["r"])
			if rd < 2.3:
				z += float(h["h"]) * exp(-rd * rd * 1.3)
			continue
		var d2 := p.distance_squared_to(Vector2(h["x"], h["y"])) / (float(h["r"]) * float(h["r"]))
		if d2 < 5.0:
			z += float(h["h"]) * exp(-d2 * 1.3)
	for r in spec.get("ravines", []):
		# яр: пласке дно, круті боки, що сходять нанівець біля кінців
		var rd := line_dist(p, r["pts"]) / float(r["w"])
		if rd < 2.2:
			var a: Array = r["pts"][0]
			var b: Array = r["pts"][-1]
			var e := minf(p.distance_to(Vector2(a[0], a[1])), p.distance_to(Vector2(b[0], b[1])))
			z -= float(r["d"]) * (1.0 - smoothstep(0.35, 1.7, rd)) * smoothstep(0.0, 30.0, e)
	for r in spec.get("rivers", []):          # русло: пологі береги, на броді мілко
		var rd := line_dist(p, r["pts"]) / float(r["w"])
		if rd < 1.8:
			var deep := 1.5
			for f in r.get("fords", []):
				deep = minf(deep, lerpf(0.75, 1.5, smoothstep(float(f[2]) * 0.6, float(f[2]) * 1.2, p.distance_to(Vector2(f[0], f[1])))))
			z -= deep * (1.0 - smoothstep(0.55, 1.7, rd))
	if fort.on:
		z += fort.height(p)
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
