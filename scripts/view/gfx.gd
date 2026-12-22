extends RefCounted
## Якість картинки: full — об'ємні бійці, трава, тіні; simple — пласкі спрайти, як було. Вибір пам'ятаємо.

const PATH := "user://settings.cfg"
static var full := true
static var _read := false


static func load_settings() -> void:
	if _read:
		return
	_read = true
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		full = bool(c.get_value("gfx", "full", true))
	for a in OS.get_cmdline_user_args():
		if a == "--simple": full = false
		if a == "--full": full = true


static func set_full(on: bool) -> void:
	full = on
	var c := ConfigFile.new()
	c.load(PATH)
	c.set_value("gfx", "full", on)
	c.save(PATH)
