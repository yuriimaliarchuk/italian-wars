extends Node
## Кадр вибору кампанії: /tmp/cc_*.png
func _ready() -> void:
	var w := CampaignChoice.new()
	add_child(w)
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 4: await get_tree().process_frame
	for k in ["charles", "germany", "revolt", "cognac"]:
		var n: int = w.parts.find_custom(func(p): return p["key"] == k)
		if n < 0: continue
		w.choose(n, true)
		for i in 4: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/cc_%s.png" % k)
	get_tree().quit()
