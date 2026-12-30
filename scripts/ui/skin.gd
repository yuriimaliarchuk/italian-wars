extends RefCounted
## Картинки, які можна підмінити, не чіпаючи коду: поклади PNG у теку ui/ з потрібною назвою (ІНТЕРФЕЙС.md).
## Нема файлу — гра малює своє.

static var _kept := {}


## «icons/hold» → ui/icons/hold.png або null.
static func tex(what: String) -> Texture2D:
	if _kept.has(what):
		return _kept[what]
	var t: Texture2D = null
	for ext in ["png", "PNG", "webp", "svg", "jpg"]:      # iPad зберігає .PNG, а в збірці великі й малі літери — різні назви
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


static var _soft := {}


## Свій малюнок для карти кампанії: «scene_pay» → ui/campaign/scene_pay.png. Великий зменшуємо раз і гладко: інакше на екрані рябить.
static func art(what: String, most := 1200) -> Texture2D:
	var t := tex("campaign/" + what)
	if t == null:
		return null
	if not _soft.has(t):
		_soft[t] = t
		var im := t.get_image()
		if im != null:
			im = im.duplicate()
			if im.is_compressed():
				im.decompress()
			im.convert(Image.FORMAT_RGBA8)
			im.fix_alpha_edges()
			var k := minf(1.0, float(most) / maxi(im.get_width(), im.get_height()))
			if k < 1.0:
				im.resize(maxi(1, roundi(im.get_width() * k)), maxi(1, roundi(im.get_height() * k)), Image.INTERPOLATE_LANCZOS)
			im.generate_mipmaps()
			_soft[t] = ImageTexture.create_from_image(im)
	return _soft[t]


const CANVAS := Vector2i(720, 472)      # холст силуету в пам'яті; малюють на 1800×1180 — та сама пропорція
static var _figures := {}


## Силует — картинка з прозорим тлом. Повертає {tex, c, r}: картинку на холсті картки й овал під неї, або {}, якщо тло непрозоре.
## Овал підлаштовується під фігуру: стоїть на весь зріст — вузький, по пояс — широкий.
static func figure(t: Texture2D) -> Dictionary:
	if t == null:
		return {}
	if _figures.has(t):
		return _figures[t]
	_figures[t] = {}
	var src := t.get_image()
	if src == null:
		return {}
	src = src.duplicate()
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var s := src.get_size()
	if src.get_pixel(1, 1).a > 0.05 or src.get_pixel(s.x - 2, 1).a > 0.05:
		return {}
	src.fix_alpha_edges()
	# інший холст — ставимо посередині, вписавши у висоту й ширину
	var k := minf(float(CANVAS.x) / s.x, float(CANVAS.y) / s.y)
	src.resize(maxi(1, roundi(s.x * k)), maxi(1, roundi(s.y * k)), Image.INTERPOLATE_LANCZOS)
	var im := Image.create(CANVAS.x, CANVAS.y, false, Image.FORMAT_RGBA8)
	im.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), (CANVAS - src.get_size()) / 2)
	var small := im.duplicate() as Image
	small.resize(90, 59, Image.INTERPOLATE_BILINEAR)
	var x0 := 90
	var x1 := 0
	for y in 59:
		for x in 90:
			if small.get_pixel(x, y).a > 0.35:
				x0 = mini(x0, x)
				x1 = maxi(x1, x + 1)
	var wide := clampf((x1 - x0) * 0.62, 17.0, 40.0)
	im.generate_mipmaps()
	_figures[t] = {"tex": ImageTexture.create_from_image(im), "c": Vector2(clampf((x0 + x1) / 180.0, 0.4, 0.6), 0.5), "r": Vector2(wide / 90.0, 0.485)}
	return _figures[t]


## Поставити картинку на картку. Силует дістає овал барви війська; звичайна картинка заповнює картку, як і раніше.
static func dress(p: TextureRect, t: Texture2D, side: Color) -> bool:
	var f := figure(t)
	p.material = null
	p.texture = t
	if f.is_empty():
		return false
	p.texture = f["tex"]
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/card.gdshader")
	m.set_shader_parameter("side_c", side)
	m.set_shader_parameter("oval_c", f["c"])
	m.set_shader_parameter("oval_r", f["r"])
	p.material = m
	return true


## Мала картка: своя картинка part_<рід>, а нема — силует із великої. Повертає, чи щось поставило.
static func dress_part(p: TextureRect, role: String, side: Color) -> bool:
	var t := tex("cards/part_" + role)
	if t == null and not figure(tex("cards/" + role)).is_empty():
		t = tex("cards/" + role)
	if t == null:
		return false
	if dress(p, t, side):
		p.offset_left = 1.0
		p.offset_right = 37.0
	return true


## Вписати картинку в прямокутник, не розтягуючи.
static func fit(t: Texture2D, r: Rect2) -> Rect2:
	var s := t.get_size()
	var k := minf(r.size.x / s.x, r.size.y / s.y)
	return Rect2(r.get_center() - s * k / 2.0, s * k)


## Ліва кнопка натиснута. На Mac Ctrl+клік приходить як права кнопка.
static func left(ev: InputEvent) -> bool:
	return ev is InputEventMouseButton and ev.pressed and (ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT and ev.ctrl_pressed)


## Те саме для відпущеної кнопки.
static func left_up(ev: InputEventMouseButton) -> bool:
	return ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT and ev.ctrl_pressed
