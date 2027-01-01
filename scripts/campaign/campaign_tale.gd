extends RefCounted
## Завдання двору ланцюжком: виконав чи прогавив — приходить наступне, і кожне веде далі картою. Перед кожним — коротка розповідь.
## Самі завдання — "tale" у файлі сценарію: по списку на сторону. want: holds — узяти міста, keep — утримати до строку, win — виграти битв, ally — союзник.
## Стан — c.s["tale"][сторона]: i — котре, till — до якого ходу, had — скільки битв уже було, done — скільки виконано.

const HEADS := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]


static func fresh() -> Array:
	return [{"i": -1, "till": 0, "had": 0, "done": 0}, {"i": -1, "till": 0, "had": 0, "done": 0}]


static func list(c, side: int) -> Array:
	var l: Array = c.d.get("tale", [])
	return l[side] if side < l.size() else []


static func now(c, side: int) -> Dictionary:
	var i: int = c.s["tale"][side]["i"]
	return list(c, side)[i] if i >= 0 and i < list(c, side).size() else {}


static func _wins(c, side: int) -> int:
	return int(c.s["notes"][side].get("win", [0, 0])[0])


static func met(c, side: int, q: Dictionary) -> bool:
	var w: Dictionary = q["want"]
	var t: Dictionary = c.s["tale"][side]
	return w.get("holds", []).all(func(k): return c.owner(k) == side) and (not w.has("win") or _wins(c, side) - int(t["had"]) >= int(w["win"])) \
		and (not w.has("ally") or c.States.ally(c, w["ally"], side)) and (not w.has("keep") or int(c.s["turn"]) >= int(t["till"]) and w["keep"].all(func(k): return c.owner(k) == side))


static func lost(c, side: int, q: Dictionary) -> bool:
	return int(c.s["turn"]) >= int(c.s["tale"][side]["till"]) or q["want"].get("keep", []).any(func(k): return c.owner(k) != side)


## Що саме треба, словами.
static func told(c, side: int) -> String:
	var q := now(c, side)
	if q.is_empty():
		return ""
	var w: Dictionary = q["want"]
	var l: Array = w.get("holds", []).map(func(k): return "%s: %s" % [c.title(k), "наше" if c.owner(k) == side else "узяти"])
	if w.has("keep"): l.append("Утримати: " + ", ".join(w["keep"].map(func(k): return c.title(k))))
	if w.has("win"): l.append("Виграти битв: %d із %d" % [mini(int(w["win"]), _wins(c, side) - int(c.s["tale"][side]["had"])), int(w["win"])])
	if w.has("ally"): l.append("Союзник: %s" % c.States.find(c, w["ally"])["name"])
	return "\n".join(l)


## Початок ходу: чи виконано, чи минув строк, чи пора нового.
static func begin(c, side: int) -> void:
	if list(c, side).is_empty():
		return
	var t: Dictionary = c.s["tale"][side]
	var q := now(c, side)
	if not q.is_empty():
		var good := met(c, side, q)
		if not good and not lost(c, side, q):
			return
		if good:
			t["done"] += 1
			c.s["gold"][side] += int(q["gold"])
		c.Court.trust(c, side, int(q["trust"]) if good else -int(q["trust"]) / 2)
		c.tell(("Завдання «%s» виконано: +%d до скарбниці, довіра двору %+d." % [q["title"], int(q["gold"]), int(q["trust"])]) if good else "Завдання «%s» зірвано: довіра двору %+d." % [q["title"], -int(q["trust"]) / 2], side, "", "gold")
	while int(t["i"]) < list(c, side).size():
		t["i"] += 1
		q = now(c, side)
		if q.is_empty():
			return
		t["till"] = int(c.s["turn"]) + int(q["turns"])
		t["had"] = _wins(c, side)
		if not met(c, side, q) and q["want"].get("keep", []).all(func(k): return c.owner(k) == side):      # уже зроблене не загадують, і берегти чужого теж
			break
	if side == c.s["human"]:
		c.s["ask"].append({"kind": "story", "side": side, "army": -1, "at": "", "i": t["i"]})


## Місця, куди веде завдання: карта їх позначає, а комп'ютер туди охочіше йде.
static func marks(c, side: int) -> Array:
	var q := now(c, side)
	return [] if q.is_empty() else q["want"].get("holds", []).filter(func(k): return c.owner(k) != side)
