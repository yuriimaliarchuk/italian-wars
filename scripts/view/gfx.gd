extends RefCounted
## Якість картинки: full — об'ємні бійці, трава, тіні; simple — пласкі спрайти, як було. Вибір пам'ятаємо.

const PATH := "user://settings.cfg"
static var full := true
static var ink := false             # стиль гравюри (N у бою)
static var lines := 0               # лінії цілей: 0 свої, 1 усі, 2 жодних (клавіша «кома»)
static var simple := true          # бойовий дух однією смужкою, як у Total War; false — дух і згуртованість окремо. Механіка та сама
static var quality := "auto"        # auto, high, fast (quality.gd)
static var cursor := "normal"       # small, normal, big (ui/cursors/cursors.json)
static var screen := false           # на весь екран
static var sound := {"music": 0.6, "sfx": 1.0, "voice": 1.0}      # гучність 0…1: віконце «Звук» (ui/sound_box.gd)
static var intro := true             # слово полководця перед боєм (battle_intro.gd)
static var _read := false


static func load_settings() -> void:
	if _read:
		return
	_read = true
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		full = bool(c.get_value("gfx", "full", true))
		ink = bool(c.get_value("gfx", "ink", false))
		simple = bool(c.get_value("gfx", "simple", true))
		lines = int(c.get_value("gfx", "lines", 0))
		cursor = str(c.get_value("gfx", "cursor", "normal"))
		quality = str(c.get_value("gfx", "quality", "auto"))
		intro = bool(c.get_value("gfx", "intro", true))
		screen = bool(c.get_value("gfx", "screen", false))
		for k: String in sound:
			sound[k] = clampf(float(c.get_value("sound", k, sound[k])), 0.0, 1.0)
	for a in OS.get_cmdline_user_args():
		if a == "--simple": full = false
		if a == "--full": full = true
		if a == "--ink": ink = true
		if a == "--noink": ink = false


static var frozen := false            # перевірка клацає навмання (tests/monkey.gd): налаштувань гравця не чіпати

static func save() -> void:
	if frozen:
		return
	var c := ConfigFile.new()
	c.load(PATH)
	c.set_value("gfx", "full", full)
	c.set_value("gfx", "ink", ink)
	c.set_value("gfx", "lines", lines)
	c.set_value("gfx", "simple", simple)
	c.set_value("gfx", "quality", quality)
	c.set_value("gfx", "cursor", cursor)
	c.set_value("gfx", "screen", screen)
	c.set_value("gfx", "intro", intro)
	for k: String in sound:
		c.set_value("sound", k, sound[k])
	c.save(PATH)


## На весь екран чи у вікні: F11, Alt+Enter, кнопки в меню й у бою. Вікно могли розгорнути й самою системою, тож питаємо в неї.
static func toggle_window() -> void:
	screen = not is_full()
	apply_window()
	save()


static func is_full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


static func apply_window() -> void:
	if DisplayServer.get_name() != "headless" and screen != is_full():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if screen else DisplayServer.WINDOW_MODE_WINDOWED)


static var _soft := {}

## Та сама картинка зі зменшеними копіями (mipmaps): без них фактура здалеку рябить і мерехтить.
## Робимо самі, бо налаштування імпорту в git не лежать, і в кожного на комп'ютері вони свої.
static func soft(t: Texture2D) -> Texture2D:
	if not _soft.has(t):
		_soft[t] = t
		var im := t.get_image()
		if im != null and not im.is_empty() and not im.has_mipmaps():
			if im.is_compressed():
				im.decompress()
			im.generate_mipmaps()
			_soft[t] = ImageTexture.create_from_image(im)
	return _soft[t]
