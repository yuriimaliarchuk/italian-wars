extends RefCounted
## Вільний рух (сценарій із "free": true): земля — густа сітка вузлів, міста — теж вузли. Правила ті самі, що й на карті з дорогами:
## армія стоїть у вузлі a["at"], ходить сусідніми. Сітку робить tools/campaign_net.py: data/campaigns/<ключ>_net.json.
## Вузол поля зветься «n123»; у c.towns його нема, лише в c.nodes. Відстані — у точках світу.

const U := preload("res://scripts/data_util.gd")
const SEE := 190.0               # так далеко бачить армія
const SEE_TOWN := 130.0          # а так — своє місто
const HELP := 100.0              # звідси встигне підмога
const ROB := 100.0               # до такої околиці дістануть роз'їзди
const ROAD := 85.0               # одна «дорога» старої карти: нею міряє відстані комп'ютер
const LEASH := 30                # обоз ходить не далі: стільки кроків до свого міста


## Прочитати сітку: вузли, хто з ким сусід, трикутники для малюнка.
static func load_net(c, key: String) -> void:
	var net: Dictionary = U.load_json("res://data/campaigns/%s_net.json" % key)
	var ids: Array = c.d["towns"].map(func(t): return t["id"])
	for i in net["nodes"].size():
		if i >= ids.size(): ids.append("n%d" % i)
		var q: Array = net["nodes"][i]
		c.nodes[ids[i]] = Vector3(q[0], q[1], q[2])
		c.ways[ids[i]] = []
	for e in net["edges"]:
		c.ways[ids[e[0]]].append([ids[e[1]], e[2], int(e[3])])
		c.ways[ids[e[1]]].append([ids[e[0]], e[2], int(e[3])])
	c.tris = net["tris"].map(func(t): return [ids[t[0]], ids[t[1]], ids[t[2]]])


static func pos(c, k: String) -> Vector2:
	if c.towns.has(k): return Vector2(c.towns[k]["x"], c.towns[k]["y"])
	return Vector2(c.nodes[k].x, c.nodes[k].y)


static func far(c, a: String, b: String) -> float:
	return pos(c, a).distance_to(pos(c, b))


## Вузол поля в тих самих словах, що й місто: ніщо не його, мурів нема, поле бою — за землею довкола.
static func spot(c, k: String) -> Dictionary:
	var p := pos(c, k)
	var near := ""
	for t in c.towns:
		if near == "" or p.distance_squared_to(pos(c, t)) < p.distance_squared_to(pos(c, near)): near = t
	var way := p.distance_to(pos(c, near))
	var river: bool = c.ways[k].any(func(w): return w[1] == "river")
	var maps: Array = ["ceresole", "cerignola"] if c.nodes[k].z > 0.0 else (["marignano", "ravenna"] if river else ["push", "poligon", "pikes", "ceresole"])
	return {"id": k, "name": ("Під містом %s" if way < 60.0 else "Поле, найближче місто %s") % c.towns[near]["name"], "x": p.x, "y": p.y, "owner": -1, "gold": 0, "walls": 0, "small": true, "field": true,
		"near": near, "way": way, "marsh": c.towns[near].get("marsh", false) and way < 70.0, "map": maps[(int(p.x) + int(p.y)) % maps.size()]}


## Куди дійде той, хто має left кроків. Поруч із ворогом (сусідній вузол) спиняється: повз табір не пройдеш.
static func reach(c, a: Dictionary, left: int) -> Dictionary:
	var side: int = a["side"]
	var stop := {}                           # вузол → true: ворог стоїть тут; false: він поруч
	for b in c.armies(1 - side):
		if not b["shut"] and c.sees(side, b):
			stop[b["at"]] = true
			for w in c.ways[b["at"]]:
				if not stop.has(w[0]): stop[w[0]] = false
	return flood(c, side, a["at"], left, stop)


## Розлив по сітці: вузол → {cost, from}. stop — вузли коло ворога: звідти лише на нього самого; shut — куди не можна зовсім.
## till — спинитись, щойно дійшли до одного з цих міст (тоді в out є ключ "!").
static func flood(c, side: int, from: String, left: int, stop := {}, shut := {}, till := {}) -> Dictionary:
	var ways: Dictionary = c.ways
	var towns: Dictionary = c.towns
	var snow: bool = c.road_shut("pass")
	var best := {from: 0}
	var out := {}
	var line: Array = []                     # черга за ціною: ціни малі й цілі
	for i in left + 1: line.append([])
	line[0].append(from)
	for v in left:
		for k in line[v]:
			if best[k] != v or k != from and (stop.get(k, false) or towns.has(k) and c.owner(k) == 1 - side and not c.open_place(k)):
				continue
			if till.has(k):
				out["!"] = {"cost": v, "from": k}
				return out
			var held: bool = k != from and stop.has(k)
			for w in ways[k]:
				var t: String = w[0]
				if shut.has(t) or held and not stop.get(t, false) or w[1] == "pass" and snow or towns.has(t) and not c.may_enter(t, side):
					continue
				var n: int = v + (w[2] if w[1] != "pass" else c.States.toll(c, side, k, t, w[1], w[2]))
				if n <= left and n < int(best.get(t, 9999)):
					best[t] = n
					out[t] = {"cost": n, "from": k}
					line[n].append(t)
	return out


## Крок сітки в точках світу.
static func step(c) -> float:
	return float(c.d["land"].get("step", 28))


## Чи дійде обоз: своє чи союзне місто не далі за LEASH, і дорогу ніхто не заступив. cork — вузол, що його подумки зайняв ворог.
static func linked(c, k: String, side: int, cork := "") -> bool:
	var shut := {}
	for b in c.armies(1 - side):
		if not b["shut"]:
			shut[b["at"]] = true
			for w in c.ways[b["at"]]: shut[w[0]] = true
	if cork != "":
		shut[cork] = true
		for w in c.ways[cork]: shut[w[0]] = true
	shut.erase(k)
	var mine := {}
	for x in c.towns:
		if c.States.friend(c, x) == side or c.owner(x) == side and not c.small(x) and (x == k or c.s["towns"][x]["siege"] == 0):
			if x == k: return true
			if far(c, k, x) < LEASH * step(c) * c.Home.road(c, x) * c.Lore.num(c, side, "road", true): mine[x] = true          # далі обоз не дійде й прямою дорогою
	return not mine.is_empty() and flood(c, side, k, LEASH + 1 if not c.Home.on(c) else roundi(LEASH * 1.5) + 1, {}, shut, mine).has("!")


## Куди відступити: до свого міста, а нема — подалі від ворога. Порожньо — оточені.
static func way_out(c, a: Dictionary) -> String:
	var side: int = a["side"]
	var foes: Array = c.armies(1 - side).filter(func(b): return not b["shut"])
	var shut := {}
	for b in foes: shut[b["at"]] = true
	shut.erase(a["at"])
	var best := ""
	var top := -999.0
	var go := flood(c, side, a["at"], int(c.d["points"]) * 2, {}, shut)
	for k in go:
		if go[k]["cost"] < 5 or c.owner(k) == 1 - side or c.at(k, side).any(func(b): return b["squads"].size() + a["squads"].size() > int(c.d["most_squads"])):
			continue
		var safe := 200.0
		for b in foes: safe = minf(safe, far(c, k, b["at"]))
		var w: float = safe - float(go[k]["cost"]) * 4.0 + (90.0 if c.towns.has(k) and (c.owner(k) == side or c.States.friend(c, k) == side) else 0.0)
		if w > top:
			top = w
			best = k
	return best


## Міста, до чиїх околиць звідси дістати.
static func around(c, k: String) -> Array:
	return c.towns.keys().filter(func(t): return t != k and far(c, k, t) <= ROB).map(func(t): return [t, "", 4])


## Хто й звідки дивиться: [[місце, як далеко], …]. Те саме коло карта малює в тумані.
static func watch(c, side: int) -> Array:
	var out: Array = []
	for a in c.armies(side): out.append([pos(c, a["at"]), SEE * c.Lore.num(c, side, "sight", true), "a%d" % a["id"]])
	for k in c.towns:
		if c.owner(k) == side: out.append([pos(c, k), SEE_TOWN if not c.small(k) else 80.0, k])
		elif c.States.friend(c, k) == side: out.append([pos(c, k), 60.0, k])
	return out


static func eyes(c, side: int) -> Dictionary:
	var out := {}
	var l := watch(c, side)
	var at: PackedVector2Array = []
	var how: PackedFloat32Array = []
	for q in l:
		at.append(q[0])
		how.append(q[1] * q[1])
	var what := {}
	for k in c.towns: what[k] = pos(c, k)
	var spy: bool = int(c.s["spy"][side]) >= int(c.s["turn"])
	var tail: Array = c.Staff.watched(c, side) if c.Home.on(c) else []
	for b in c.armies(1 - side):
		if spy or int(b["id"]) in tail: out[b["at"]] = true
		else: what[b["at"]] = pos(c, b["at"])
	for k in what:
		var p: Vector2 = what[k]
		for i in at.size():
			if p.distance_squared_to(at[i]) <= how[i]:
				out[k] = true
				break
	return out
