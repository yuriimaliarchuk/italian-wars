extends RefCounted
## Небо над картою: погода кожного краю й ходу, прогноз на наступний, болото на полі бою.
## Погода не лежить у стані: її дає зерно війни, хід і край, тож збережена гра пам'ятає її сама. Числа — "sky" у milan.json.

const KINDS := ["clear", "rain", "showers", "fog"]
const WORDS := {"clear": "сухо", "rain": "дощ", "showers": "дощ пізніше", "fog": "туман"}
## Що це значить у бою: [[мить, дощ, туман], …], як у файлах битв.
const FIELD := {"clear": [], "rain": [[0, 0.8, 0.2]], "showers": [[0, 0, 0], [110, 0, 0.1], [160, 0.8, 0.25]], "fog": [[0, 0, 0.95], [150, 0, 0.8], [240, 0, 0.15]]}


static func season(c, turn: int) -> String:
	var m: int = (int(c.d["start"]["month"]) - 1 + turn / 2) % 12 + 1
	return ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "autumn", "autumn", "autumn", "winter"][m - 1]


## До якого краю належить місце.
static func region(c, p: Vector2) -> int:
	var l: Array = c.d["sky"]["lands"]
	var best := 0
	for i in l.size():
		if p.distance_squared_to(Vector2(l[i][0], l[i][1])) < p.distance_squared_to(Vector2(l[best][0], l[best][1])):
			best = i
	return best


static func _roll(c, land: int, turn: int, salt: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = ("%d/%d/%d/%d" % [int(c.s.get("sky", 7)), land, turn, salt]).hash()
	r.randf()
	return r.randf()


static func over(c, land: int, turn: int) -> String:
	var q := _roll(c, land, turn, 0)
	var odds: Dictionary = c.d["sky"][season(c, turn)]
	for k in odds:
		q -= float(odds[k])
		if q < 0.0:
			return k
	return "clear"


## Погода в місті. Над болотом туман частіший.
static func at(c, k: String, turn := -1) -> String:
	if turn < 0:
		turn = c.s["turn"]
	var land := region(c, Vector2(c.place(k)["x"], c.place(k)["y"]))
	var o := over(c, land, turn)
	if o == "clear" and marshy(c, k) and season(c, turn) in ["autumn", "winter"] and _roll(c, land, turn, 1) < float(c.d["sky"]["marsh_fog"]):
		return "fog"
	return o


## Прогноз на наступний хід: приблизно раз на п'ять помиляється, як і на полі.
static func omen(c, k: String) -> String:
	var turn: int = int(c.s["turn"]) + 1
	var true_one := at(c, k, turn)
	var land := region(c, Vector2(c.place(k)["x"], c.place(k)["y"]))
	if _roll(c, land, turn, 2) >= float(c.d["sky"]["wrong"]):
		return true_one
	return "clear" if true_one != "clear" else "rain"


## Те саме для цілого краю, без болотних туманів: для значків на карті.
static func omen_over(c, land: int) -> String:
	var turn: int = int(c.s["turn"]) + 1
	var true_one := over(c, land, turn)
	if _roll(c, land, turn, 2) >= float(c.d["sky"]["wrong"]):
		return true_one
	return "clear" if true_one != "clear" else "rain"


static func marshy(c, k: String) -> bool:
	return c.place(k).get("marsh", false)


## Рядок для гравця.
static func told(c, k: String) -> String:
	return "Зараз %s, далі, кажуть, %s" % [WORDS[at(c, k)], WORDS[omen(c, k)]] + (". Довкола болото" if marshy(c, k) else "")


## У скільки разів слабше військо в таку погоду на такому ґрунті: мокрий порох, грузькі коні. Для автобою й комп'ютера; число приблизне.
static func dim(c, k: String, squads: Array) -> float:
	var sky := at(c, k)
	var wet: float = {"rain": 1.0, "showers": 0.5}.get(sky, 0.0)
	var all := 0.0
	var left := 0.0
	for q in squads:
		var p: float = c.sum([q])
		var cut := 0.0
		var type: String = c.troop(q)["type"]
		match c.Bridge.arm(type):
			"shot": cut = 0.08 if sky == "fog" else 0.0
			"gun": cut = 0.25 * wet + (0.15 if sky == "fog" else 0.0) + (0.10 if marshy(c, k) else 0.0)
			"cav": cut = (0.20 if c.Bridge._has(type, "carbine") else 0.08) * wet + (0.12 if marshy(c, k) else 0.0)
			"foot": cut = 0.08 * wet if type in ["colunela", "gascons", "italians"] else 0.0
		if c.Bridge.arm(type) == "shot" and not c.Bridge._has(type, "bow"):      # арбалетові дощ не страшний
			cut += 0.25 * wet
		all += p
		left += p * (1.0 - cut)
	return left / all if all > 0.0 else 1.0


## Де на полі бою болото: між військами, обабіч середини, подалі від сіл, лісу, рову й ярів.
static func marshes(field: Dictionary) -> Array:
	var taken: Array = []                    # [місце, радіус]
	for key in ["villages", "forests", "hills"]:
		for q in field.get(key, []):
			taken.append([Vector2(q["x"], q["y"]), Vector2(q.get("x2", q["x"]), q.get("y2", q["y"])), float(q["r"]) * (0.7 if key == "hills" else 1.0)])
	for q in field.get("ravines", []):
		for i in q["pts"].size() - 1:
			taken.append([Vector2(q["pts"][i][0], q["pts"][i][1]), Vector2(q["pts"][i + 1][0], q["pts"][i + 1][1]), float(q["w"])])
	if field.get("ditch", {}) is Dictionary and field.get("ditch", {}).has("ax"):
		var w: Dictionary = field["ditch"]
		taken.append([Vector2(w["ax"], w["ay"]), Vector2(w["bx"], w["by"]), float(w["w"])])
	var out: Array = []
	for side in [-1.0, 1.0]:
		var best := Vector2.ZERO
		var room := 0.0
		for i in 9:
			for j in 7:
				var p := Vector2(side * (70.0 + i * 14.0), -55.0 + j * 12.0)
				var r := 44.0
				for t in taken:
					r = minf(r, p.distance_to(Geometry2D.get_closest_point_to_segment(p, t[0], t[1])) - t[2])
				if r > room:
					room = r
					best = p
		if room >= 20.0:
			out.append({"x": best.x, "y": best.y, "r": minf(room, 40.0)})
	return out
