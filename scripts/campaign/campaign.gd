class_name Campaign
extends RefCounted
## Стратегічна карта: міста, дороги, армії, платня. Лише числа, без картинки.
## Незмінне (міста, дороги, ціни) — у data/campaigns/<ключ>.json, це d. Усе, що міняється, — у словнику s: його й пишемо у файл гравця.
## Хід — пів місяця. Спершу ходить гравець, тоді комп'ютер. Бій ставить гру на паузу: s["fight"] чекає, доки його зіграють чи порахують.

const U := preload("res://scripts/data_util.gd")
const Ai := preload("res://scripts/campaign/campaign_ai.gd")
const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
const Events := preload("res://scripts/campaign/campaign_events.gd")
const Bands := preload("res://scripts/campaign/campaign_bands.gd")
const States := preload("res://scripts/campaign/campaign_states.gd")
const Court := preload("res://scripts/campaign/campaign_court.gd")
const Field := preload("res://scripts/campaign/campaign_field.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
const Feed := preload("res://scripts/campaign/campaign_feed.gd")
const Heroes := preload("res://scripts/campaign/campaign_heroes.gd")
const Chronicle := preload("res://scripts/campaign/campaign_chronicle.gd")
const Tale := preload("res://scripts/campaign/campaign_tale.gd")
const Home := preload("res://scripts/campaign/campaign_home.gd")
const Staff := preload("res://scripts/campaign/campaign_staff.gd")
const Hunt := preload("res://scripts/campaign/campaign_hunt.gd")
const Lore := preload("res://scripts/campaign/campaign_lore.gd")
const VERSION := 4               # стан інакший — давній запис не читаємо
const SAVE := "user://campaign.json"
const MONTHS := ["", "січень", "лютий", "березень", "квітень", "травень", "червень", "липень", "серпень", "вересень", "жовтень", "листопад", "грудень"]
const WEAK := 0.15               # лишилось менше — загону більше нема
const DEBT_SPIRIT := 6.0         # скільки духу в бою коштує кожен хід без платні

var d := {}
var s := {}
var towns := {}                  # ключ → опис із файлу
var home := {}                   # справи вдома: data/campaigns/home.json, де в сценарії "home"
var free := false                # вільний рух по сітці, а не від міста до міста
var nodes := {}                  # вузол → Vector3(x, y, рід землі): лише у вільному русі
var tris: Array = []
var _spots := {}                 # поле, описане як місто
var _memo := {}                  # хто куди дійде: рахуємо раз, доки ніхто не рушив
var ways := {}                   # ключ → [[сусід, рід дороги], …]
var rng := RandomNumberGenerator.new()
var news: Array = []             # що сталось і де: екран дивиться туди. Не зберігаємо
var _eyes := [{}, {}]            # хто які міста бачить; освіжає look()


## Файл сценарію. "base" — від кого взяти решту: новий файл пише лише те, що міняє.
## На готовій землі інший рік: "all" — що однакове для всіх міст, "set" — {місто: що в нього інакше}. Список міст і їхній порядок не чіпати: за ним намальовано землю.
static func file(key: String) -> Dictionary:
	var q: Dictionary = U.load_json("res://data/campaigns/%s.json" % key)
	if q.has("base"): q = q.merged(file(q["base"]))
	if q.has("all") or q.has("set"):
		var every: Dictionary = q.get("all", {})
		var some: Dictionary = q.get("set", {})
		for t in q["towns"]:
			if every.get("bare", false): t.erase("hire")       # хто де наймає, новий рік пише наново
			t.merge(every, true)
			t.merge(some.get(t["id"], {}), true)
			t.erase("bare")
		q.erase("all")
		q.erase("set")
	return q


func _index(key: String) -> void:
	d = file(key)
	d["events"] = file(d.get("events_from", d.get("base", key)) + "_events")["events"] + d.get("more_events", [])
	for k in d.get("events_also", {}):       # спільні пригоди з інших розділів: {розділ: [id, …]}
		d["events"] = d["events"] + file(k + "_events")["events"].filter(func(e): return e["id"] in d["events_also"][k])
	free = d.get("free", false)
	home = U.load_json("res://data/campaigns/home.json") if d.get("home", false) else {}
	if not home.is_empty() and not d.get("tips", []).any(func(q): return q["id"] == "home"): d["tips"] = d.get("tips", []) + [home["tip"]]
	for t in d["troops"].values():        # рід, якого ще нема в бою: з'явиться файл — візьмемо його
		if t.has("want") and FileAccess.file_exists("res://data/units/%s.json" % t["want"]):
			t["type"] = t["want"]
	for q in d["towns"]:
		towns[q["id"]] = q
		ways[q["id"]] = []
	if free:
		Field.load_net(self, d["land"].get("net", key))
		return
	for r in d["roads"]:
		ways[r["a"]].append([r["b"], r.get("kind", "")])
		ways[r["b"]].append([r["a"], r.get("kind", "")])


## Нова кампанія. human: за кого грає людина; -1 — обидві сторони веде комп'ютер.
## heir: null — спадок із хроніки гравця, {} — усе за історією, інакше — сам спадок.
func start(key: String, human: int, dice := -1, heir: Variant = null) -> void:
	_index(key)
	rng.seed = dice if dice >= 0 else randi()
	s = {"v": VERSION, "n": 0, "mark": 0, "moves": [], "raided": [-9, -9], "tips": [], "quiet": false, "ask": [], "grim": [false, false], "lead": {}, "sites": [], "key": key, "sky": rng.randi() % 100000, "human": human, "turn": 0, "side": 0, "next": 1, "over": -2, "hold": [0, 0], "late": [0, 0], "log": [], "fight": {}, "todo": [],
		"gold": d["sides"].map(func(q): return int(q["gold"])), "towns": {}, "armies": []}
	for k in towns:
		s["towns"][k] = {"owner": int(towns[k]["owner"]), "siege": 0, "looted": 0, "loyal": 0, "stock": towns[k].get("hire", []).map(func(h): return int(h["n"]))}
	s["lands"] = Envoys.fresh(self)
	s.merge(Events.fresh())
	s["bands"] = Bands.fresh(self)
	s["feud"] = [0, 0]
	s["states"] = States.fresh(self)
	s["court"] = Court.fresh(self)
	s["tale"] = Tale.fresh()
	for a in d["armies"]:
		var b := raise(int(a["side"]), a["at"], str(a["lead"]))
		for q in a["squads"]:
			b["squads"].append(squad(q["troop"], q.get("name", ""), int(q.get("xp", 1))))
	for q in d.get("prologue", []):
		tell(q[0], int(q[1]))
	if not d.has("prologue"):
		tell("Осінь 1521-го. Французи тримають Мілан уже шостий рік. З півдня йде Просперо Колонна з імперцями й папським військом.")
		tell("Швейцарці Лотрека служать, поки їм платять. Гроші з Парижа обіцяно, але обіцянками не платять.", 0)
		tell("Скарбниця повна, та ненадовго. Мілан треба взяти, доки є чим платити ландскнехтам.", 1)
	_homely()
	var from: Dictionary = heir if heir is Dictionary else (Chronicle.legacy(key, human) if human >= 0 else {})
	Chronicle.inherit(self, from)
	if not Chronicle.find(key).get("school", true):      # доктрини: спадкові й ще одна, а хто почав з цього розділу — за пропущені війни
		Lore.begin(self, from.get("lore", []), from.get("lore", []).size() + 1 if not from.is_empty() else Lore.owed(Chronicle.before(key)))
	look()
	begin(0)
	if human != 0:                   # першою ходить Франція
		Ai.money(self, 0)
	if human < 0:                    # людині за Імперію даємо спершу роздивитись: Франція лише наймає
		s["todo"] = armies(0).map(func(a): return a["id"])


func save() -> void:
	s["dice"] = str(rng.state)
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(s))


static func saved() -> bool:
	return FileAccess.file_exists(SAVE)


func restore() -> bool:
	var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE)) if saved() else null
	if not j is Dictionary or not j.has("armies") or int(j.get("v", 1)) != VERSION:
		return false
	s = U.whole(j)
	_index(s["key"])
	if not s.has("lands"):           # запис до посольств: війна триває, лише найм тепер інший
		s["lands"] = Envoys.fresh(self)
	s.merge(Events.fresh())
	_homely()
	s.merge({"bands": Bands.fresh(self), "feud": [0, 0], "states": States.fresh(self), "court": Court.fresh(self), "tale": Tale.fresh()})
	rng.state = int(s["dice"])
	look()
	return true


## Стан справ удома; давній запис дістає їх на ходу.
func _homely() -> void:
	if Home.on(self):
		s.merge(Hunt.fresh())
		s.merge({"staff": Staff.fresh(), "loan": [0, 0]})


# ---------- Питання до стану ----------

func month() -> int:
	return (int(d["start"]["month"]) - 1 + int(s["turn"]) / 2) % 12 + 1


func year() -> int:
	return int(d["start"]["year"]) + (int(d["start"]["month"]) - 1 + int(s["turn"]) / 2) / 12


func date() -> String:
	return "%s %s %d" % ["Початок," if int(s["turn"]) % 2 == 0 else "Кінець,", MONTHS[month()], year()]


func title(k: String) -> String:
	return place(k)["name"]


## Місто або поле — тими самими словами.
func place(k: String) -> Dictionary:
	if towns.has(k):
		return towns[k]
	if not _spots.has(k):
		_spots[k] = Field.spot(self, k)
	return _spots[k]


## Сусідні міста: на карті з дорогами — за одну дорогу, у вільному русі — на відстані роз'їзду.
func around(k: String) -> Array:
	return Field.around(self, k) if free else ways[k]


func owner(k: String) -> int:
	return s["towns"][k]["owner"] if s["towns"].has(k) else -1


## Що мусить тримати ця сторона, щоб виграти до строку.
func needs(side: int) -> Array:
	if s.has("need") and not s["need"][side].is_empty(): return s["need"][side]      # мету взято ще минулої війни: тепер усі
	return d["goal"].get("need", [d["goal"]["towns"], d["goal"]["towns"]])[side]


## Те саме словами.
func said(side: int) -> String:
	if s.has("need") and not s["need"][side].is_empty():
		var l: Array = s["need"][side].map(func(k): return title(k))
		return ", ".join(l.slice(0, -1)) + " і " + l[-1]
	return d["goal"].get("said", "Мілан, Павію й Геную").replace("{last}", d["goal"].get("last", ["", ""])[side])


## Чи може ця сторона взяти місто облогою: вороже; а де князі воюють по-справжньому ("take") — ще й вільне місто та землю ворожого союзника.
func prey(k: String, side: int) -> bool:
	if not towns.has(k) or not may_enter(k, side):
		return false
	if owner(k) == 1 - side:
		return true
	return owner(k) < 0 and d.get("pacts", {}).get("take", false) and (towns[k].get("free", false) or States.friend(self, k) == 1 - side)


## Мале місце: застава, переправа, замок. Грошей не дає, військо там не гоїться.
func small(k: String) -> bool:
	return place(k).get("small", false)


## Мале місце без мурів: чиє військо пройшло, того й воно.
func open_place(k: String) -> bool:
	return small(k) and int(place(k)["walls"]) == 0


func way(a: String, b: String) -> String:
	for w in ways[a]:
		if w[0] == b:
			return w[1]
	return ""


func _claim(k: String, side: int) -> void:
	if open_place(k) and owner(k) == 1 - side:
		s["towns"][k]["owner"] = side


func army(id: int) -> Dictionary:
	for a in s["armies"]:
		if a["id"] == id:
			return a
	return {}


func armies(side: int) -> Array:
	return s["armies"].filter(func(a): return a["side"] == side)


## Скільки армій годує сама сторона: союзне військо годує союзник.
func crowd(side: int) -> int:
	return armies(side).filter(func(a): return not a.has("guest") and not a["squads"].all(func(q): return q.has("host"))).size()


## Хто стоїть у цьому місті: спершу ті, що в полі, тоді зачинені за мурами.
func at(k: String, side := -1) -> Array:
	var l: Array = s["armies"].filter(func(a): return a["at"] == k and (side < 0 or a["side"] == side))
	return l.filter(func(a): return not a["shut"]) + l.filter(func(a): return a["shut"])


func field_foe(k: String, side: int) -> Dictionary:
	for a in at(k, 1 - side):
		if not a["shut"]:
			return a
	return {}


var _hops := {}

## Скільки доріг між містами.
func hops(a: String, b: String) -> int:
	if free:
		return roundi(Field.far(self, a, b) / Field.ROAD)
	if not _hops.has(a):
		var far := {a: 0}
		var line: Array = [a]
		while not line.is_empty():
			var k: String = line.pop_front()
			for w in ways[k]:
				if not far.has(w[0]):
					far[w[0]] = far[k] + 1
					line.append(w[0])
		_hops[a] = far
	return int(_hops[a].get(b, 99))


## Освіжити, хто що бачить. Кличемо, коли хтось пішов або місто змінило господаря.
func look() -> void:
	_memo.clear()
	_eyes = [Deeds.eyes(self, 0), Deeds.eyes(self, 1)]


## Розвідка побачила, хто там стоїть.
func scout(side: int, k: String) -> void:
	_eyes[side][k] = true


func sees(side: int, b: Dictionary) -> bool:
	return Deeds.seen(self, side, b, _eyes[side] if side >= 0 else {})


func sees_town(side: int, k: String) -> bool:
	return side < 0 or _eyes[side].has(k)


## Ворожа армія, про яку ця сторона знає.
func known_foe(k: String, side: int) -> Dictionary:
	var b := field_foe(k, side)
	return b if not b.is_empty() and sees(side, b) else {}


## Чи можна зараз наказувати: ніщо не чекає на рішення.
func idle() -> bool:
	return s["over"] == -2 and s["fight"].is_empty() and s["ask"].is_empty()


func troop(q: Dictionary) -> Dictionary:
	return d["troops"][q["troop"]]


func temper(q: Dictionary) -> Dictionary:
	return d["temper"][troop(q)["temper"]]


func sum(l: Array) -> float:
	var p := 0.0
	for q in l:
		p += float(troop(q)["power"]) * float(q["part"]) * (1.0 + 0.1 * (int(q["xp"]) - 1)) * maxf(0.6, 1.0 - 0.07 * int(q["owed"]))
	return p


func power(a: Dictionary) -> float:
	return sum(a["squads"]) * (1.0 if a["lead"] != "" else 0.9) * (1.0 + Deeds.spirit(self, a) * 0.008)


func pay_of(side: int) -> int:
	var n := 0
	for a in armies(side):
		for q in a["squads"]:
			n += Lore.wage(self, side, wage(q))
	return n


func income(side: int) -> int:
	var n := 0
	for k in towns:
		if owner(k) == side and s["towns"][k]["looted"] == 0 and field_foe(k, side).is_empty():
			n += yields(k)
	for q in States.gold(self, side):
		n += int(q[1])
	return n


## Дохід міста за хід; де армії живуть з землі, з'їдений край платить і господареві менше.
func yields(k: String) -> int:
	return Home.gold(self, k, roundi(int(towns[k]["gold"]) * (0.3 + 0.7 * Feed.store(self, k))) if Feed.on(self) else int(towns[k]["gold"]))


## З чого складається дохід: [[що, скільки], …].
func income_parts(side: int) -> Array:
	var out: Array = []
	for k in towns:
		var g := yields(k)
		if owner(k) == side and g > 0:
			var t: Dictionary = s["towns"][k]
			out.append([title(k) + (" (пограбоване)" if t["looted"] > 0 else (" (в облозі)" if not field_foe(k, side).is_empty() else "")), g if t["looted"] == 0 and field_foe(k, side).is_empty() else 0])
	out.append_array(States.gold(self, side))
	return out


## З чого складається сила армії.
func power_parts(a: Dictionary) -> Array:
	var out: Array = []
	for q in a["squads"]:
		var why: Array = []
		if float(q["part"]) < 0.99: why.append("людей %d%%" % roundi(float(q["part"]) * 100.0))
		if q["xp"] != 1: why.append("досвід %+d%%" % ((int(q["xp"]) - 1) * 10))
		if q["owed"] > 0: why.append("борг −%d%%" % mini(40, int(q["owed"]) * 7))
		out.append([q["name"] + ("" if why.is_empty() else " (%s)" % ", ".join(why)), sum([q])])
	if a["lead"] == "": out.append(["Без полководця", -0.1 * sum(a["squads"])])
	var sp := Deeds.spirit(self, a)
	if sp != 0.0: out.append(["Вдача, втома, страх", sum(a["squads"]) * sp * 0.008])
	return out


func road_shut(kind: String) -> bool:
	return month() in d["road"].get(kind, {}).get("shut", []).map(func(x): return int(x))


func may_enter(k: String, side: int) -> bool:
	return not towns.has(k) or not towns[k].has("open") or side in towns[k]["open"].map(func(x): return int(x))


## Куди армія дійде цим ходом: місто → {cost, from}. Ворожа армія й ворожі мури спиняють.
func reach(a: Dictionary, points := -1) -> Dictionary:
	var left: int = int(a["moves"]) if points < 0 else points
	var out := {}
	if a["shut"] or left <= 0:
		return out
	if free:
		var key := "%d %s %d" % [a["side"], a["at"], left]
		if not _memo.has(key):
			_memo[key] = Field.reach(self, a, left)
		out = _memo[key].duplicate()
		for b in armies(a["side"]):
			if out.has(b["at"]) and b["squads"].size() + a["squads"].size() > int(d["most_squads"]):
				out[b["at"]] = {"cost": out[b["at"]]["cost"], "from": out[b["at"]]["from"], "full": true}
		return out
	var best := {a["at"]: 0}
	var line: Array = [a["at"]]
	while not line.is_empty():
		line.sort_custom(func(x, y): return best[x] < best[y])
		var k: String = line.pop_front()
		if k != a["at"] and (not known_foe(k, a["side"]).is_empty() or owner(k) == 1 - a["side"] and not open_place(k)):
			continue
		for w in ways[k]:
			if road_shut(w[1]) or not may_enter(w[0], a["side"]):
				continue
			var c: int = best[k] + States.toll(self, a["side"], k, w[0], w[1])
			if c <= left and c < int(best.get(w[0], 999)):
				best[w[0]] = c
				out[w[0]] = {"cost": c, "from": k}
				if not w[0] in line:
					line.append(w[0])
	for k in out.keys():
		for b in at(k, a["side"]):
			if b["squads"].size() + a["squads"].size() > int(d["most_squads"]) and known_foe(k, a["side"]).is_empty():
				out[k]["full"] = true      # пройти повз своїх можна, стати поруч — ні
	return out


# ---------- Війська ----------

func squad(kind: String, called := "", xp := 0) -> Dictionary:
	s["next"] += 1
	return {"id": s["next"], "troop": kind, "name": called if called != "" else str(d["troops"][kind]["name"]), "xp": xp, "part": 1.0, "owed": 0, "ask": false}


func raise(side: int, k: String, lead := "") -> Dictionary:
	s["next"] += 1
	var a := {"id": s["next"], "side": side, "at": k, "lead": lead, "squads": [], "moves": 0, "shut": false, "still": 1, "fled": false, "mode": "", "dread": 0}
	s["armies"].append(a)
	return a


## Поділ: частина загонів стає окремою армією на тому самому місці, з тими самими кроками.
func why_not_split(a: Dictionary) -> String:
	if a["shut"] or not field_foe(a["at"], a["side"]).is_empty():
		return "Ворог поруч"
	if crowd(a["side"]) >= int(d["most_armies"]):
		return "Більш як %d армії не прогодувати" % int(d["most_armies"])
	return ""


func split(a: Dictionary, ids: Array) -> Dictionary:
	var b := raise(a["side"], a["at"], _free_lead(a["side"]))
	for k in ["moves", "still", "mode", "cut"]:
		if a.has(k): b[k] = a[k]
	b["squads"] = a["squads"].filter(func(q): return q["id"] in ids)
	a["squads"] = a["squads"].filter(func(q): return not q["id"] in ids)
	look()
	return b


func join(a: Dictionary, b: Dictionary) -> void:
	b["squads"].append_array(a["squads"])
	b["moves"] = mini(b["moves"], a["moves"])
	if b["lead"] == "": b["lead"] = a["lead"]
	a["squads"] = []
	_sweep()
	look()


func _free_lead(side: int) -> String:
	for n in d["sides"][side]["lead"]:
		if not armies(side).any(func(a): return a["lead"] == n) and not n in s.get("lost", []):
			return n
	return ""


## Чому найняти не можна; порожньо — можна.
func why_not_hire(side: int, k: String, i: int) -> String:
	var h: Dictionary = towns[k]["hire"][i]
	if owner(k) == 1 - side or not may_enter(k, side):
		return "Не наше місто"
	if d.get("pacts", {}).get("take", false) and States.of(self, k) != "" and States.friend(self, k) != side:
		return "Князь не дозволяє вербувати"
	if not field_foe(k, side).is_empty():
		return "Місто в облозі"
	if s["towns"][k]["stock"][i] <= 0:
		return "Поки нема кого наймати"
	if s["gold"][side] < Lore.price(self, side, h["troop"]):
		return "Бракує грошей"
	var mine := at(k, side)
	if mine.is_empty() and crowd(side) >= int(d["most_armies"]):
		return "Більш як %d армії не прогодувати" % int(d["most_armies"])
	if not mine.is_empty() and mine[0]["squads"].size() >= int(d["most_squads"]):
		return "В армії вже %d загонів" % int(d["most_squads"])
	return ""


func hire(side: int, k: String, i: int) -> bool:
	if why_not_hire(side, k, i) != "":
		return false
	var kind: String = towns[k]["hire"][i]["troop"]
	s["gold"][side] -= Lore.price(self, side, kind)
	s["towns"][k]["stock"][i] -= 1
	var mine := at(k, side)
	(mine[0] if not mine.is_empty() else raise(side, k, _free_lead(side)))["squads"].append(squad(kind, "", 1 if Home.has(self, k, "drill") or Lore.num(self, side, "xp") > 0.0 else 0))
	return true


## Чи дійдуть сюди гроші: дорогами до свого міста (не замку) повз вороже військо й чужі місця. cork — місце, яке подумки зайняв ворог.
func linked(k: String, side: int, cork := "") -> bool:
	if free:
		var key := "l%d %s %s" % [side, k, cork]
		if not _memo.has(key):
			_memo[key] = Field.linked(self, k, side, cork)
		return _memo[key]
	var seen := {k: true}
	var q := [k]
	while not q.is_empty():
		var x: String = q.pop_front()
		if States.friend(self, x) == side or owner(x) == side and not small(x) and (x == k or s["towns"][x]["siege"] == 0):
			return true
		for w in ways[x]:
			if seen.has(w[0]) or w[0] == cork or road_shut(w[1]) or owner(w[0]) == 1 - side or not may_enter(w[0], side) or not field_foe(w[0], side).is_empty():
				continue
			seen[w[0]] = true
			q.append(w[0])
	return false


## Обоз із платнею сюди не доїде.
func cut(a: Dictionary) -> bool:
	return int(a.get("cut", 0)) >= int(d["supply"])


## Платня загону за хід; союзних годує союзник.
func wage(q: Dictionary) -> int:
	return 0 if q.has("ally") else int(troop(q)["pay"])


func debt(q: Dictionary) -> int:
	return wage(q) * int(q["owed"])


func settle(side: int, q: Dictionary) -> bool:
	if q["owed"] == 0 or s["gold"][side] < debt(q) or s["armies"].any(func(a): return q in a["squads"] and cut(a)):
		return false
	s["gold"][side] -= debt(q)
	q["owed"] = 0
	q["ask"] = false
	return true


func dismiss(a: Dictionary, q: Dictionary) -> void:
	if q["owed"] > 0:
		Envoys.cheated(self, a["side"], q)
	a["squads"].erase(q)
	_sweep()


func _sweep() -> void:
	for a in s["armies"]:
		a["squads"] = a["squads"].filter(func(q): return float(q["part"]) >= WEAK)
	s["armies"] = s["armies"].filter(func(a): return not a["squads"].is_empty())
	for a in s["armies"]:
		if a["shut"] and field_foe(a["at"], a["side"]).is_empty():
			a["shut"] = false
	for k in s["towns"]:
		if s["towns"][k]["siege"] > 0 and (field_foe(k, owner(k)).is_empty() if owner(k) >= 0 else not s["armies"].any(func(a): return a["at"] == k and not a["shut"] and prey(k, a["side"]))):
			s["towns"][k]["siege"] = 0


# ---------- Рух і зустрічі ----------

func go(a: Dictionary, k: String) -> bool:
	var r := reach(a)
	if not idle() or not r.has(k) or r[k].has("full"):
		return false
	# дорогою можна наступити на тих, кого не видно: у тумані чи в засідці
	var road: Array = [k]
	while r[road[0]]["from"] != a["at"]:
		road.push_front(r[road[0]]["from"])
	for i in road.size():
		var hid := field_foe(road[i], a["side"]) if not free else _lurks(road[i], a["side"])
		if not hid.is_empty() and (free or known_foe(road[i], a["side"]).is_empty()):
			a["moves"] = 0
			a["still"] = 0
			scout(a["side"], road[i])
			tell("%s: %s натрапляє на ворога там, де його не чекали!" % [title(road[i]), called(a)], a["side"], road[i], "fight")
			_meet(a, hid, hid["at"], road[i - 1] if i > 0 else a["at"], false, hid["mode"] == "ambush")
			return true
	var foe := field_foe(k, a["side"])
	var was := [a["moves"], a["still"]]
	a["moves"] -= r[k]["cost"]
	if free: a["trail"] = [a["at"]] + road       # картка йде тією самою дорогою
	a["still"] = 0
	if not foe.is_empty():
		_meet(a, foe, k, r[k]["from"], false)
		if not s["fight"].is_empty():
			s["fight"]["was"] = was
		return true
	for q in road:                           # застави дорогою міняють господаря
		_claim(q, a["side"])
	_enter(a, k)
	return true


## У полі на засідку натрапляєш, пройшовши поруч.
func _lurks(k: String, side: int) -> Dictionary:
	for b in armies(1 - side):
		if not b["shut"] and not sees(side, b) and Field.far(self, k, b["at"]) < 1.2 * Field.step(self):
			return b
	return {}


func _enter(a: Dictionary, k: String) -> void:
	if not may_enter(k, a["side"]):          # гнав засідку аж до воріт, за які йому не можна: стоїть, де стояв
		a["moves"] = 0
		_sweep()
		look()
		return
	a["at"] = k
	a["shut"] = false
	for b in at(k, a["side"]):
		if b["id"] != a["id"] and b["squads"].size() + a["squads"].size() <= int(d["most_squads"]):
			b["squads"].append_array(a["squads"])        # прийшли до своїх — одна армія
			if b["lead"] == "":
				b["lead"] = a["lead"]
			b["moves"] = mini(b["moves"], a["moves"])
			a["squads"] = []
			break
	_claim(k, a["side"])
	if owner(k) == 1 - a["side"]:
		a["moves"] = 0
	_sweep()
	look()
	if a["side"] != s["human"] and sees(s["human"], a):
		news.append({"at": k, "kind": "move"})
		s["moves"].append({"who": called(a), "at": k})


## Вилазка: зачинені виходять на тих, хто їх обложив.
func sortie(a: Dictionary) -> bool:
	var foe := field_foe(a["at"], a["side"])
	if not a["shut"] or foe.is_empty() or a["moves"] <= 0 or not idle():
		return false
	a["moves"] = 0
	_meet(a, foe, a["at"], a["at"], true)
	return true


## Чому штурмувати ще не можна; порожньо — можна.
func why_not_storm(a: Dictionary) -> String:
	var k: String = a["at"]
	if a["shut"] or not prey(k, a["side"]): return "Штурмують місто, яке тримають в облозі."
	if at(k, 1 - a["side"]).is_empty(): return "Війська всередині нема: місто здасться й так, щойно облога дійде кінця."
	if Bridge.breaches(self, k) == 0: return "Мур іще цілий. Перший пролом — коли облога пройде третину: зараз %d із %d." % [s["towns"][k]["siege"], walls(k)]
	if not a["squads"].any(func(q): return Bridge.arm(troop(q)["type"]) == "foot"): return "На мур лізе піхота, а її в армії нема."
	if int(a["moves"]) <= 0: return "Цього ходу армія вже натомилась."
	return ""


## Штурм: бій під муром, у якому проломів стільки, скільки наробила облога.
func storm(a: Dictionary) -> bool:
	if why_not_storm(a) != "" or not idle():
		return false
	var k: String = a["at"]
	var was := [a["moves"], a["still"]]
	a["moves"] = 0
	s["fight"] = {"att": a["id"], "def": at(k, 1 - a["side"])[0]["id"], "at": k, "from": k, "sortie": false, "ambush": false, "ford": false, "storm": true, "was": was, "aid": [{}, {}]}
	news.append({"at": k, "kind": "fight"})
	return true


func _meet(a: Dictionary, foe: Dictionary, k: String, from: String, out: bool, trap := false) -> void:
	s["fight"] = {"att": a["id"], "def": foe["id"], "at": k, "from": from, "sortie": out, "ambush": trap, "ford": not out and way(from, k) == "river",
		"aid": [Deeds.aid(self, a["side"], k, a["id"]), Deeds.aid(self, foe["side"], k, foe["id"])]}
	# самі гармати, без піхоти й кіннотників, — здобич, а не військо: беруть без бою
	for i in 2:
		var x: Dictionary = [foe, a][i]
		if x["squads"].all(func(q): return troop(q)["type"] == "battery") and Deeds.aid_squads(self, 1 - i).is_empty():
			var none := {}
			for q in x["squads"]: none[q["id"]] = 0.0
			tell("%s: гармати без прикриття захоплено." % title(k), -1, k, "fight")
			finish_fight(1 - i, none)
			return
	news.append({"at": k, "kind": "fight"})
	for x in [a["side"], foe["side"]]:       # комп'ютер часом домовляється про полон
		if x != s["human"] and Court.spare(self, x) > pay_of(x) and Deeds.bad_war(self) and rng.randf() < 0.3:
			Deeds.truce(self, x)
	if foe["side"] != s["human"] and not trap and can_decline() and Ai.declines(self, a, foe):
		decline()


## Гравець побачив, хто там, і передумав: наче й не рушав.
func call_off() -> void:
	var f: Dictionary = s["fight"]
	if f.has("was"):
		var a := army(f["att"])
		a["moves"] = f["was"][0]
		a["still"] = f["was"][1]
		s["fight"] = {}


## Чи може той, на кого йдуть, ухилитись від бою.
func can_decline() -> bool:
	var f: Dictionary = s["fight"]
	var a := army(f["def"])
	return not f["sortie"] and not f.has("storm") and not f.has("dare") and not f["ambush"] and not f.has("left") and (fits(a, f["at"]) or not a["fled"] and _way_out(a) != "")


## Чи сховається армія за мурами цього міста: велику воно не прогодує.
func fits(a: Dictionary, k: String) -> bool:
	return owner(k) == a["side"] and int(place(k)["walls"]) > 0 and a["squads"].size() <= int(d["most_inside"])


## У своєму місті зачиняються за мурами, у полі — відходять, гублячи обоз і відсталих.
func decline() -> void:
	var f: Dictionary = s["fight"]
	var a := army(f["att"])
	var b := army(f["def"])
	s["fight"] = {}
	if fits(b, f["at"]):
		b["shut"] = true
		tell("%s зачиняється в місті %s." % [called(b), title(f["at"])], -1, f["at"], "move")
	else:
		tell("%s ухиляється від бою й відходить." % called(b), -1, f["at"], "move")
		_lose(b, 0.05)
		b["fled"] = true
		Deeds.mark(self, b, "runaway")
		_retreat(b)
	_enter(a, f["at"])


func _lose(a: Dictionary, share: float) -> void:
	for q in a["squads"]:
		q["part"] = float(q["part"]) * (1.0 - share)


## Найближче місце, куди можна відійти: не ворожий мур і не ворожа армія.
func _way_out(a: Dictionary, first := "") -> String:
	if free:
		return Field.way_out(self, a)
	var side: int = a["side"]
	var good := func(k: String) -> bool:
		return k != a["at"] and owner(k) != 1 - side and may_enter(k, side) and at(k, 1 - side).is_empty() \
			and at(k, side).all(func(b): return b["squads"].size() + a["squads"].size() <= int(d["most_squads"]))
	if first != "" and good.call(first):
		return first
	var seen := {a["at"]: true}
	var line: Array = [[a["at"], 0]]
	while not line.is_empty():
		var q: Array = line.pop_front()
		var l: Array = ways[q[0]].duplicate()
		l.sort_custom(func(x, y): return int(owner(x[0]) == side) > int(owner(y[0]) == side))
		for w in l:
			if seen.has(w[0]) or q[1] >= 3 or road_shut(w[1]):
				continue
			seen[w[0]] = true
			if good.call(w[0]):
				return w[0]
			if field_foe(w[0], side).is_empty() and owner(w[0]) != 1 - side and may_enter(w[0], side):
				line.append([w[0], q[1] + 1])
	return ""


func _retreat(a: Dictionary, first := "") -> void:
	var k := _way_out(a, first)
	if k == "":
		tell("%s: відступати нема куди, армія склала зброю." % called(a), -1, a["at"], "fight")
		a["squads"] = []
		_sweep()
		return
	a["moves"] = 0
	_enter(a, k)


## Підсумок бою. win: 1 — взяв гору той, хто йшов, 0 — той, на кого йшли, -1 — розійшлись.
## parts: загін → яка частка його людей лишилась; lost: номери армій, що втратили полководця.
func finish_fight(win: int, parts: Dictionary, lost: Array = [], bonus := 0.0) -> void:
	var f: Dictionary = s["fight"]
	var a := army(f["att"])
	var b := army(f["def"])
	var help: Array = [Deeds.aid_squads(self, 0), Deeds.aid_squads(self, 1)]
	var grave := Deeds.no_quarter(self, win, parts)      # погана війна: за цих викупу не буде
	var had := [sum(a["squads"] + help[0]), sum(b["squads"] + help[1])]
	var rep := {"at": f["at"], "win": win, "sides": []}         # для аркуша «Після бою»
	for i in 2:
		var x: Dictionary = [a, b][i]
		var row: Array = (x["squads"] + help[i]).map(func(q): return {"id": q["id"], "troop": q["troop"], "name": q["name"], "xp": q["xp"], "was": q["part"], "aid": not q in x["squads"]})
		rep["sides"].append({"side": x["side"], "army": x["id"], "who": called(x), "lost_lead": x["id"] in lost and x["lead"] != "", "squads": row})
	var kept := {}                          # самі загони: декого зараз викреслять
	for q in a["squads"] + b["squads"] + help[0] + help[1]:
		kept[q["id"]] = q
	s["fight"] = {}
	s["sites"] = s["sites"].filter(func(q): return q["at"] != f["at"]).slice(-7) + [{"at": f["at"], "turn": s["turn"]}]
	for q in help[0] + help[1]:
		q["part"] = clampf(float(parts.get(q["id"], q["part"])), 0.0, 1.0)
	var fell_leads: Array = []
	for x in [a, b]:
		x["dread"] = 0
		var won: bool = win == (1 if x == a else 0)
		for q in x["squads"]:
			q["part"] = clampf(float(parts.get(q["id"], q["part"])), 0.0, 1.0)
			q["ask"] = false                 # був бій — своє вибороли, поки мовчать
			q["owed"] = mini(q["owed"], 1)
			if won:
				q["xp"] = mini(3, q["xp"] + 1)
		if x["id"] in lost and x["lead"] != "":
			tell("%s: полководця втрачено." % called(x), x["side"], f["at"], "fight")
			s["lost"] = s.get("lost", []) + [x["lead"]]
			fell_leads.append([x, x["lead"]])
			x["lead"] = ""
	for q in fell_leads: Heroes.fall(self, q[0], q[1])
	var where := title(f["at"])
	if win < 0:
		tell("%s: війська розійшлись, ніхто не взяв гору." % where, -1, f["at"], "fight")
	else:
		_count("won", (a if win == 1 else b)["side"])
		Events.note(self, (a if win == 1 else b)["side"], "win")
		Events.note(self, (b if win == 1 else a)["side"], "lose")
		tell("%s: перемогла %s." % [where, d["sides"][(a if win == 1 else b)["side"]]["name"]], -1, f["at"], "fight")
	a["moves"] = 0
	var fell: float = had[1 if win == 1 else 0] - sum((b if win == 1 else a)["squads"] + help[1 if win == 1 else 0])
	fell = maxf(0.0, fell - grave)
	for x in [a, b]:
		x["squads"] = x["squads"].filter(func(q): return float(q["part"]) >= WEAK)
	if win == 1:
		if not b["squads"].is_empty():
			_retreat(b)
		for x in at(f["at"], b["side"]):      # друга армія там же: за мури або геть
			if x["id"] != b["id"] and not x["shut"]:
				if fits(x, f["at"]): x["shut"] = true
				else: _retreat(x)
		if f["sortie"]:
			a["shut"] = false
		elif not a["squads"].is_empty():
			_enter(a, f["at"])
			if f.has("storm"): _take_town(f["at"], a["side"], a, true)
	elif not f["sortie"] and not a["squads"].is_empty() and a["at"] != f["from"]:
		_retreat(a, f["from"])
	elif win == 0 and not f["sortie"] and not f.has("storm") and not a["squads"].is_empty() and owner(a["at"]) == 1 - a["side"]:
		_retreat(a)
	_sweep()
	look()
	for x in rep["sides"]:
		for q in x["squads"]:
			q["now"] = kept[q["id"]]["part"] if float(kept[q["id"]]["part"]) >= WEAK else 0.0
			q["up"] = int(kept[q["id"]]["xp"]) > int(q["xp"])
		x["to"] = army(x["army"]).get("at", "")
	if s["human"] >= 0:
		s["report"] = rep
	if win >= 0:
		var hero: Dictionary = a if win == 1 else b
		var beaten: Dictionary = b if win == 1 else a
		if not hero["squads"].is_empty():
			Deeds.mark(self, hero, "victor")
			Bands.won(self, hero["side"], hero["squads"])
			Deeds.captives(self, hero, beaten["id"], hero["side"], fell, bonus)


## Лічба для підсумку війни: виграні битви, взяті міста.
func _count(what: String, side: int) -> void:
	if not s.has("tally"):
		s["tally"] = {}
	var l: Array = s["tally"].get(what, [0, 0])
	l[side] += 1
	s["tally"][what] = l


func called(a: Dictionary) -> String:
	return a["lead"] if a["lead"] != "" else "Армія без полководця (%s)" % d["sides"][a["side"]]["name"]


## side: кого це стосується; -1 — обох.
## at — де, kind — що саме: екран знає, куди летіти й яку картинку показати.
func tell(text: String, side := -1, at_town := "", kind := "") -> void:
	s["n"] += 1
	s["log"].append({"n": s["n"], "turn": s["turn"], "text": text, "side": side, "at": at_town, "kind": kind})
	if s["log"].size() > 60:
		s["log"].pop_front()


# ---------- Хід ----------

## Початок ходу сторони: гроші, платня, вимоги.
func begin(side: int) -> void:
	s["side"] = side
	var got := income(side) + int(s["late"][side])
	s["late"][side] = 0
	s["gold"][side] += got
	Court.begin(self, side)
	Tale.begin(self, side)
	Feed.begin(self, side)
	Home.begin(self, side)
	Staff.begin(self, side)
	var all: Array = []
	for a in armies(side):
		a["moves"] = int(d["points"]) + int(Heroes.gift(self, a, "moves")) + int(Lore.num(self, side, "points"))
		a["full"] = a["moves"]
		a["fled"] = false
		a["mode"] = ""
		a["cut"] = 0 if linked(a["at"], side) else int(a.get("cut", 0)) + 1
		if a["cut"] == int(d["supply"]) - 1:
			tell("%s: шлях до своїх перетято. Не проб'ємось — наступного ходу платні не буде." % called(a), side, a["at"], "pay")
		elif a["cut"] >= int(d["supply"]):
			tell("%s відрізано: обоз із платнею не дійшов." % called(a), side, a["at"], "pay")
		a["dread"] = maxi(0, a["dread"] - 1)
		for q in a["squads"]:
			all.append([a, q])
	# першими беруть ті, кому винні найбільше
	all.sort_custom(func(x, y):
		var ox := int(x[1]["owed"])
		var oy := int(y[1]["owed"])
		return ox > oy if ox != oy else int(x[1]["id"]) < int(y[1]["id"]))
	for x in all:
		var q: Dictionary = x[1]
		var pay := Lore.wage(self, side, wage(q))
		if s["gold"][side] >= pay and not cut(x[0]):
			s["gold"][side] -= pay
			if q["owed"] > 0 and s["gold"][side] >= debt(q) + pay_of(side):
				settle(side, q)
		else:
			q["owed"] += 1
	Envoys.paid(self, side)
	Bands.paid(self, side)
	for x in all:
		_grumble(x[0], x[1])
	for a in armies(side):
		Deeds.paid(self, a)
		if (owner(a["at"]) == side or States.friend(self, a["at"]) == side) and not a["shut"] and not small(a["at"]):
			for q in a["squads"]:
				if q["owed"] == 0:
					q["part"] = minf(1.0, float(q["part"]) + 0.08)
			if a["lead"] == "":
				a["lead"] = _free_lead(side)
	for k in towns:
		if owner(k) == side or owner(k) < 0 and side == 0:
			s["towns"][k]["looted"] = maxi(0, s["towns"][k]["looted"] - 1)
			var h: Array = towns[k].get("hire", [])
			for i in h.size():
				if (int(s["turn"]) + 1) % int(h[i]["every"]) == 0:
					s["towns"][k]["stock"][i] = mini(int(h[i]["n"]), s["towns"][k]["stock"][i] + 1)
	_sweep()
	Envoys.arrive(self, side)
	Bands.arrive(self, side)
	States.arrive(self, side)
	Hunt.begin(self, side)
	Events.roll(self, side)


func _grumble(a: Dictionary, q: Dictionary) -> void:
	var t := temper(q)
	if q["owed"] < int(t["after"]) + (1 if Deeds.has(self, a, "payer") else 0):
		return
	match t["does"]:
		"leave":
			q["ask"] = true
			tell("%s вимагають: платня, бій або додому. Чекають до кінця ходу." % q["name"], a["side"], a["at"], "pay")
		"loot":
			if owner(a["at"]) >= 0 and s["towns"][a["at"]]["looted"] == 0:
				s["towns"][a["at"]]["looted"] = int(d["deeds"]["sack_turns"])
				news.append({"at": a["at"], "kind": "fire"})
				q["owed"] = 0
				tell("%s без платні грабують місто %s: три місяці воно нічого не дасть." % [q["name"], title(a["at"])], -1, a["at"], "fire")
			else:
				q["part"] = float(q["part"]) * 0.75
				tell("%s без платні розходяться." % q["name"], a["side"], a["at"], "pay")
		"desert":
			q["part"] = float(q["part"]) * 11.0 / 12.0


## Кінець ходу сторони: вимоги збуваються, облоги рухаються.
func finish(side: int) -> void:
	for a in armies(side):
		for q in a["squads"].filter(func(x): return x["ask"]):
			tell("%s не дочекались ні платні, ні бою й пішли додому." % q["name"], side, a["at"], "pay")
			Envoys.cheated(self, side, q)
			a["squads"].erase(q)
		a["still"] = int(a["still"]) + 1 if int(a["moves"]) == int(a.get("full", d["points"])) and a["mode"] == "" or a["mode"] in ["camp", "ambush"] else 0
		if a["mode"] == "camp":
			for q in a["squads"]:
				if q["owed"] == 0: q["part"] = minf(1.0, float(q["part"]) + 0.05)
	Home.finish(self, side)
	if Lore.num(self, side, "heal") > 0.0:
		for a in armies(side): Home._heal(a, Lore.num(self, side, "heal"))
	_sweep()
	for a in armies(side):
		var k: String = a["at"]
		if a["shut"] or not prey(k, side):
			continue
		var t: Dictionary = s["towns"][k]
		t["siege"] += 2 if a["squads"].any(func(q): return troop(q)["type"] == "battery") else 1
		t["siege"] += 1 if Deeds.has(self, a, "besieger") or Heroes.gift(self, a, "siege") > 0.0 else 0
		t["siege"] += int(Lore.num(self, side, "siege")) + (int(Lore.num(self, side, "siege_gun")) if a["squads"].any(func(q): return troop(q)["type"] == "battery") else 0)
		t["siege"] += 1 if Staff.at_work(self, side, "engineer", "siege", str(a["id"])) else 0
		_lose(a, 0.02 if a["mode"] != "camp" else 0.0)
		var inside := at(k, 1 - side)
		for b in inside:
			_lose(b, 0.05)
		if t["siege"] >= walls(k):
			_take_town(k, side, a)
	_sweep()
	States.trample(self, side)
	_sweep()


## Місто впало: здалось з голоду чи взяте на списи.
func _take_town(k: String, side: int, a: Dictionary, by_storm := false) -> void:
	var t: Dictionary = s["towns"][k]
	t["owner"] = States.heir(self, k, side)
	t["siege"] = 0
	t["loyal"] = 0
	Home.taken(self, k)
	news.append({"at": k, "kind": "fall"})
	if not small(k):
		Deeds.mark(self, a, "besieger")
		_count("took", side)
	tell(("%s взято штурмом. Тепер там %s." if by_storm else ("Замок %s здався. Тепер там %s." if small(k) else "Місто %s здалося. Тепер це %s.")) % [title(k), d["sides"][side]["name"]], -1, k, "fall")
	for b in at(k, 1 - side):            # вийшли без зброї й обозу
		_lose(b, 0.4)
		b["shut"] = false
		_retreat(b)
	look()
	if not small(k):
		Deeds.captured(self, a, k)


func walls(k: String) -> int:
	return int(towns[k]["walls"]) + Home.walls(self, k) + 2 * int(s["towns"][k]["loyal"]) + States.guard(self, k) + (2 if owner(k) >= 0 and not at(k, owner(k)).is_empty() else 0)


## Обидві сторони походили: рахуємо, чи не скінчилась війна.
func _round() -> void:
	Envoys.settle(self)
	Bands.settle(self)
	States.settle(self)
	var g: Dictionary = d["goal"]
	for side in 2:
		var mine: bool = needs(side).all(func(k): return owner(k) == side)
		var clear: bool = armies(1 - side).all(func(a): return not a["at"] in g["land"])
		s["hold"][side] = s["hold"][side] + 1 if mine and clear and int(s["turn"]) >= int(g["from"]) else 0
		if s["hold"][side] >= int(g["hold"]):
			s["over"] = side
	s["turn"] += 1
	if s["over"] == -2 and s["turn"] >= int(d["last"]):
		var n := [0, 0]
		for k in g["towns"]:
			if owner(k) >= 0: n[owner(k)] += 1
		s["over"] = -1 if n[0] == n[1] else (0 if n[0] > n[1] else 1)
	if s["over"] != -2:
		tell("Війну скінчено: %s." % ("ніхто не взяв гору" if s["over"] < 0 else "перемогла " + str(d["sides"][s["over"]]["name"])))


## Гравець скінчив хід. Далі step(), доки не верне false.
func end_turn() -> void:
	if s["side"] == s["human"]:
		s["mark"] = s["n"]           # усе новіше гравець прочитає в підсумку
		s["moves"] = []
	finish(s["side"])
	_pass_on()


func _pass_on() -> void:
	if s["side"] == 1:
		_round()
	if s["over"] != -2:
		return
	begin(1 - s["side"])
	s["todo"] = armies(s["side"]).map(func(a): return a["id"])
	if s["side"] != s["human"]:
		Ai.money(self, s["side"])


## Один крок комп'ютера. false — черга гравця, кінець війни або бій, що чекає на розв'язку.
func step() -> bool:
	if not idle() or s["side"] == s["human"]:
		return false
	if s["todo"].is_empty():
		end_turn()
		return s["over"] == -2 and s["side"] != s["human"]
	var a := army(s["todo"].pop_front())
	if not a.is_empty():
		Ai.act(self, a)
	return idle()
