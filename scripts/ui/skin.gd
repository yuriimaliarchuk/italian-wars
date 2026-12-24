extends RefCounted
## Картинки, які можна підмінити, не чіпаючи коду: поклади PNG у теку ui/ з потрібною назвою (ІНТЕРФЕЙС.md).
## Нема файлу — гра малює своє.

static var _kept := {}


## «icons/hold» → ui/icons/hold.png або null.
static func tex(what: String) -> Texture2D:
	if _kept.has(what):
		return _kept[what]
	var t: Texture2D = null
	for ext in ["png", "webp", "svg", "jpg"]:
		var p := "res://ui/%s.%s" % [what, ext]
		if ResourceLoader.exists(p):
			t = load(p)
			break
	_kept[what] = t
	return t


## Перша, що є.
static func first(list: Array) -> Texture2D:
	for w in list:
		var t := tex(w)
		if t != null:
			return t
	return null


## Вписати картинку в прямокутник, не розтягуючи.
static func fit(t: Texture2D, r: Rect2) -> Rect2:
	var s := t.get_size()
	var k := minf(r.size.x / s.x, r.size.y / s.y)
	return Rect2(r.get_center() - s * k / 2.0, s * k)


## Ліва кнопка натиснута. На Mac Ctrl+клік приходить як права кнопка.
static func left(ev: InputEvent) -> bool:
	return ev is InputEventMouseButton and ev.pressed and (ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT and ev.ctrl_pressed)
