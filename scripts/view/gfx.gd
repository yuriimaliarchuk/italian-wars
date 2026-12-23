extends RefCounted
## Якість картинки: full — об'ємні бійці, трава, тіні; simple — пласкі спрайти, як було. Вибір пам'ятаємо.

const PATH := "user://settings.cfg"
static var full := true
static var ink := false             # стиль гравюри (N у бою)
static var lines := 0               # лінії цілей: 0 свої, 1 усі, 2 жодних (клавіша «кома»)
static var _read := false


static func load_settings() -> void:
	if _read:
		return
	_read = true
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		full = bool(c.get_value("gfx", "full", true))
		ink = bool(c.get_value("gfx", "ink", false))
		lines = int(c.get_value("gfx", "lines", 0))
	for a in OS.get_cmdline_user_args():
		if a == "--simple": full = false
		if a == "--full": full = true
		if a == "--ink": ink = true
		if a == "--noink": ink = false


static func save() -> void:
	var c := ConfigFile.new()
	c.load(PATH)
	c.set_value("gfx", "full", full)
	c.set_value("gfx", "ink", ink)
	c.set_value("gfx", "lines", lines)
	c.save(PATH)
