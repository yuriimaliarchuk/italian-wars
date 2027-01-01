extends RefCounted
## Великі полководці: кожен щось уміє й може загинути, і це міняє війну. Самі вони — "heroes" у файлі кампанії:
## spirit — дух армії, moves — кроків більше, siege — облога швидша, feed — край дає більше, rash — ризик загинути навіть у виграному бою; fall — що стається з його смертю.


static func find(c, lead: String) -> Dictionary:
	return c.d.get("heroes", {}).get(lead, {})


static func gift(c, a: Dictionary, what: String) -> float:
	return float(find(c, a.get("lead", "")).get(what, 0.0))


## Що вміє, словами.
static func told(c, lead: String) -> String:
	var h := find(c, lead)
	if h.is_empty():
		return ""
	var l: Array = []
	if h.has("spirit"): l.append("дух війська %+d" % int(h["spirit"]))
	if h.has("moves"): l.append("кроків %+d" % int(h["moves"]))
	if h.has("siege"): l.append("облога швидша")
	if h.has("feed"): l.append("край дає %+d%%" % roundi(float(h["feed"]) * 100.0))
	var t := ", ".join(l)
	return h["text"] + ("" if t == "" else "\n" + t.left(1).to_upper() + t.substr(1) + ".")


## Чи загинув цього бою: для автобою. Хто програв — ризикує, як усі; сміливець гине й перемігши.
static func falls(c, a: Dictionary, won: bool) -> bool:
	if a["lead"] == "":
		return false
	return c.rng.randf() < float(find(c, a["lead"]).get("rash", 0.0)) + (0.0 if won else 0.2)


## Полководця втрачено: наслідки для війська, двору й князів. who — армія, де він був; її наслідки їй.
static func fall(c, a: Dictionary, lead: String) -> void:
	var h := find(c, lead)
	if not h.has("fall"):
		return
	var f: Dictionary = h["fall"]
	var gist: String = c.Events.told(c, a["side"], f["do"])
	c.Events.act(c, a["side"], f["do"], {"army": a["id"], "squad": -1, "town": ""})
	c.tell("%s %s" % [f["text"], "(%s)" % gist if gist != "" else ""], -1, a["at"], "fight")
	c.Events.note(c, a["side"], "fell:" + lead)
	if a["side"] == c.s["human"]:
		c.s["ask"].append({"kind": "fell", "side": a["side"], "army": a["id"], "at": a["at"], "who": lead, "gist": gist})
