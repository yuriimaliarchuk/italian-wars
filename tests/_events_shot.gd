extends Node
## Кадри посольств і подій: /tmp/e_*.png
const Events := preload("res://scripts/campaign/campaign_events.gd")
func snap(n: String) -> void:
	for i in 6: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/e_%s.png" % n)
func _ready() -> void:
	CampaignMap.keep = false
	preload("res://scripts/sim/battle.gd").load_data()
	var w := Campaign.new()
	w.start("milan", 0, 5)
	w.s["quiet"] = true
	var v := CampaignView.new(w)
	add_child(v)
	v._turn_page("envoys"); await snap("page")
	v._turn_page("court"); await snap("court")
	w.Events.note(w, 0, "win"); w.s["court"][0]["due"] = 0; w.Court.begin(w, 0); v.refresh(); await snap("judge")
	w.s["ask"] = []; v._ask.hide(); v._page = "envoys"
	v._envoy = "state"; v.refresh(); await snap("states"); v._pact("venice"); await snap("pact"); v._shut(); v._envoy = "band"; v.refresh(); await snap("bands")
	v._condotta("medici"); await snap("condotta"); v._shut()
	v._embassy("cantons"); await snap("embassy")
	v._shut(); v._page = ""; v.click("verona"); await snap("town")
	v.click("")
	for id in ["brawl", "fever", "duel"]:
		var a: Dictionary = w.armies(0)[1]
		w.s["ask"] = [{"kind": "event", "side": 0, "id": id, "army": a["id"], "squad": a["squads"][0]["id"], "town": "", "at": a["at"]}]
		v.refresh(); await snap(id)
	w.s["ask"] = []
	var at0: Dictionary = w.armies(0)[0]
	var foe: Dictionary = w.armies(1)[0]
	at0["at"] = "lodi"; foe["at"] = "kremona"; w.look()
	w._meet(at0, foe, "kremona", "lodi", false)
	w.s["fight"].erase("truce"); v.refresh(); await snap("badwar")
	w.s["fight"] = {}
	w.s["turn"] = 7
	Events._happen(w, 0, Events.find(w, "content"), Events.fit(w, 0, {"when": {"troop": ["swiss"]}}))
	v._gather(); v.refresh(); await get_tree().create_timer(1.5).timeout
	v._read(v._events[0]); await snap("quiet")
	get_tree().quit()
