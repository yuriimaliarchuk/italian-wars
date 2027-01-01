class_name CampaignUi
extends RefCounted
## Деталі екрана кампанії: дошка з латунною рамкою, круглі кнопки, медаль, картка загону, радар.
## Картинки — assets/campaign/ui_*, малює tools/campaign_ui.py. Правил гри тут нема.

const S := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")
const Plank := preload("res://scripts/ui/board.gd")
const ROUND := preload("res://assets/campaign/ui_round.png")
const MEDAL := preload("res://assets/campaign/ui_medal.png")
const SIGNS := preload("res://assets/campaign/ui_icons.png")
const ICONS := ["march", "camp", "ambush", "raid", "sortie", "goal", "lists", "help", "menu", "fight", "fall", "pay", "move", "siege", "plus", "minus", "gold", "all"]
const CREAM := Color("#f0dfb4")
const SOFT := Color("#c9ae7c")
const FONT := preload("res://scenes/theme.tres")
const DARK := preload("res://scenes/theme_wood.tres")      # темні кнопки для рішень


## Картина події: своя (ui/campaign/scene_<назва>.png) або намальована кодом.
static func scene(what: String) -> Texture2D:
	var own := Look.art("scene_" + what)
	return own if own != null else load("res://assets/campaign/scene_%s.webp" % what)



## Свій значок — ui/campaign/icon_<назва>.png.
static func icon(on: CanvasItem, what: String, r: Rect2, tint := Color.WHITE) -> void:
	what = {"fire": "raid"}.get(what, what)
	var own := Look.art("icon_" + what, 256)
	if own == null: what = {"envoy": "gold", "event": "help"}.get(what, what)      # своїх значків ще нема
	if own != null:
		on.draw_texture_rect(own, Look.fit(own, r), false, tint)
		return
	on.draw_texture_rect_region(SIGNS, r, Rect2(maxi(0, ICONS.find(what)) * 96, 0, 96, 96), tint)


## Дошка та сама, що в бою: scripts/ui/board.gd.
class Board extends "res://scripts/ui/board.gd":
	func _init(on_paper := false, p := 16) -> void:
		paper = on_paper
		pad = p


## Кругла латунна кнопка зі значком.
class Round extends Button:
	var sign_name := ""
	var lit := false                 # режим увімкнено
	var count := 0

	func _init(what: String, tip: String, do: Callable, wide := 44.0, off := false) -> void:
		sign_name = what
		tooltip_text = tip
		disabled = off
		custom_minimum_size = Vector2(wide, wide)
		size_flags_horizontal = SIZE_SHRINK_CENTER
		size_flags_vertical = SIZE_SHRINK_CENTER
		focus_mode = FOCUS_NONE
		texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		pressed.connect(func(): Snd.play("click"); do.call())

	func _draw() -> void:
		var i := 2 if button_pressed or get_draw_mode() == DRAW_PRESSED or lit else (1 if is_hovered() and not disabled else 0)
		var dim := Color(0.62, 0.58, 0.55) if disabled and not lit else Color.WHITE
		draw_texture_rect_region(ROUND, Rect2(Vector2.ZERO, size), Rect2(i * 128, 0, 128, 128), dim)
		var g := size.x * 0.20
		if sign_name == "3D":                  # написом: значка нема
			draw_string(FONT.default_font, Vector2(0, size.y * 0.5 + 5.5), "3D", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, CREAM)
		else: CampaignUi.icon(self, sign_name, Rect2(Vector2(g, g + (1.0 if i == 2 else 0.0)), size - Vector2(g, g) * 2.0), Color(1, 1, 1, 0.45) if disabled and not lit else Color.WHITE)
		if lit:
			draw_arc(size / 2.0, size.x * 0.40, 0, TAU, 40, S.GOLD.lightened(0.4), 2.5, true)
		if count > 1:
			var f := FONT.default_font
			draw_circle(size - Vector2(9, 9), 8.5, S.RED, true, -1.0, true)
			draw_string(f, size - Vector2(17, 4.5), str(count), HORIZONTAL_ALIGNMENT_CENTER, 17, 12, S.PAPER)


## Велика медаль: кінець ходу.
class Medal extends Button:
	func _init(do: Callable, wide := 112.0) -> void:
		custom_minimum_size = Vector2(wide, wide)
		size_flags_vertical = SIZE_SHRINK_CENTER
		focus_mode = FOCUS_NONE
		texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for s in ["normal", "hover", "pressed", "disabled"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		pressed.connect(func(): Snd.play("click"); do.call())

	func _draw() -> void:
		var down := get_draw_mode() == DRAW_PRESSED
		var r := Rect2(Vector2.ZERO, size).grow(-3.0 if down else 0.0)
		draw_texture_rect_region(MEDAL, r, Rect2(256 if is_hovered() and not disabled else 0, 0, 256, 256), Color(0.50, 0.46, 0.44) if disabled else Color.WHITE)


## Картка загону: силует, досвід нашивками вгорі праворуч, люди, платня. Та сама — для найму: тоді число вгорі — скільки їх чекає, внизу ціна.
class Card extends Button:
	var word := ""
	var share := 1.0
	var men := ""
	var coin := 0
	var stripes := 0
	var stock := -1
	var owed := 0
	var ask := false
	var on := false
	const BIG := Vector2(76, 138)

	func _init(type: String, side: Color) -> void:
		custom_minimum_size = BIG
		size_flags_vertical = SIZE_SHRINK_CENTER
		focus_mode = FOCUS_NONE
		for s in ["normal", "hover", "pressed", "disabled"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.position = Vector2(8, 6)
		t.size = Vector2(60, 80)
		t.mouse_filter = MOUSE_FILTER_IGNORE
		t.show_behind_parent = false
		Look.dress(t, Look.tex("cards/" + CampaignMap.role(type)), side)
		add_child(t)
		var top := Control.new()                # нашивки й печатка — поверх силуету
		top.mouse_filter = MOUSE_FILTER_IGNORE
		top.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		top.draw.connect(_over.bind(top))
		add_child(top)
		pressed.connect(func(): Snd.play("click"))

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), BIG - Vector2(2, 2))
		var lift := is_hovered() and not disabled
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.45))
		draw_rect(r, S.PAPER.lightened(0.25) if lift or on else S.PAPER)
		draw_rect(Rect2(1, 88, 74, 49), S.PAPER_D if not ask else Color("#e2b79a"))
		for i in 5:
			draw_rect(r.grow(-i), Color(0.42, 0.27, 0.10, 0.14 - i * 0.026), false, 1.0)
		draw_rect(r, S.GOLD.lightened(0.35) if on else (S.RED if ask else S.INK), false, 3.0 if on or ask else 1.5)
		draw_line(Vector2(2, 88), Vector2(74, 88), S.INK, 1.0)
		var f := FONT.default_font
		var h := 12
		while h > 9 and f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, h).x > 70.0:
			h -= 1
		draw_string(f, Vector2(2, 102), word, HORIZONTAL_ALIGNMENT_CENTER, 72, h, S.INK)
		if stock < 0:
			draw_rect(Rect2(6, 107, 64, 6), Color(S.INK, 0.35))
			draw_rect(Rect2(6, 107, 64.0 * clampf(share, 0.0, 1.0), 6), S.bar_color(share))
			draw_rect(Rect2(6, 107, 64, 6), S.INK, false, 1.0)
			draw_string(f, Vector2(6, 130), men, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, S.INK)
		if coin > 0:
			var big := stock >= 0
			CampaignMap.coin(self, Vector2(22 if big else 52, 122 if big else 125), 9.0 if big else 6.0, owed > 0)
			draw_string(f, Vector2(35, 128) if big else Vector2(60, 130), str(coin), HORIZONTAL_ALIGNMENT_LEFT, -1, 18 if big else 13, S.INK)

	func _over(c: Control) -> void:
		for i in stripes:                       # нашивки, як в Empire: кутиком угору
			var y := 17.0 + i * 6.0
			var l := PackedVector2Array([Vector2(56, y), Vector2(63, y - 5), Vector2(70, y)])
			c.draw_polyline(l, S.INK, 5.0, true)
			c.draw_polyline(l, S.GOLD.lightened(0.3), 2.6, true)
		var f := FONT.default_font
		if stock >= 0:
			c.draw_circle(Vector2(62, 15), 10.0, S.INK, true, -1.0, true)
			c.draw_circle(Vector2(62, 15), 8.6, S.GREEN if stock > 0 else S.RED, true, -1.0, true)
			c.draw_string(f, Vector2(52, 20), str(stock), HORIZONTAL_ALIGNMENT_CENTER, 20, 14, S.PAPER)
		if owed > 0:                            # сургуч: винні стільки ходів
			c.draw_circle(Vector2(17, 74), 12.0, S.RED.darkened(0.45), true, -1.0, true)
			c.draw_circle(Vector2(17, 73.4), 10.6, S.RED, true, -1.0, true)
			c.draw_arc(Vector2(17, 73.4), 7.6, 0, TAU, 24, S.RED.darkened(0.3), 1.2, true)
			c.draw_string(f, Vector2(7, 78.5), "!" if ask else str(owed), HORIZONTAL_ALIGNMENT_CENTER, 20, 14, S.PAPER)
		if disabled:
			c.draw_rect(Rect2(Vector2(2, 2), BIG - Vector2(4, 4)), Color(0.55, 0.47, 0.34, 0.50))


## Радар: та сама карта малою, з туманом і володіннями; клац — і ми там.
class Radar extends Control:
	var map: CampaignMap
	var FROM := CampaignMap.VIEW.position - Vector2(50, 34)            # лівий верхній ріг того, що видно
	var WIDE := maxf(CampaignMap.VIEW.size.x + 100.0, CampaignMap.VIEW.size.y * 1.42)
	var _over: Control

	func _init(m: CampaignMap) -> void:
		map = m
		clip_contents = true
		mouse_filter = MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(176, 132)

	func _ready() -> void:
		var t := TextureRect.new()
		t.texture = CampaignMap.LAND
		t.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.material = map.land_material()
		t.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(t)
		var place := func():
			t.position = at(CampaignMap.WORLD.position)
			t.size = CampaignMap.WORLD.size * _k()
		resized.connect(place)
		place.call()
		_over = Control.new()
		_over.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_over.mouse_filter = MOUSE_FILTER_IGNORE
		_over.draw.connect(_marks)
		add_child(_over)

	func _k() -> float:
		return size.x / WIDE

	func at(p: Vector2) -> Vector2:
		return (p - FROM) * _k()

	func _process(_dt: float) -> void:
		if Engine.get_process_frames() % 4 == 0:
			_over.queue_redraw()

	func _marks() -> void:
		var war := map.war
		for k in war.towns:
			var o := war.owner(k)
			var c := at(map.town_at(k))
			var r := 3.6 if k in war.d["goal"]["towns"] else (1.0 if war.small(k) else 2.4)
			_over.draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0).grow(1.0), S.INK)
			_over.draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Color(war.d["sides"][o]["color"]).lightened(0.15) if o >= 0 else Color("#a79c80"))
		for q in map.marks():
			var c := at(q[0])
			var col := Color(war.d["sides"][q[1]]["color"])
			_over.draw_line(c, c - Vector2(0, 14), S.INK, 2.0)
			_over.draw_rect(Rect2(c + Vector2(0, -15), Vector2(12, 8)), S.INK)
			_over.draw_rect(Rect2(c + Vector2(1, -14), Vector2(10, 6)), col.lightened(0.25))
		var v := map.window()
		for i in 4:                            # на об'ємній карті видно трапецію
			_over.draw_line(at(v[i]).clamp(Vector2.ONE, size - Vector2.ONE), at(v[(i + 1) % 4]).clamp(Vector2.ONE, size - Vector2.ONE), S.PAPER, 1.5)
		_over.draw_rect(Rect2(Vector2.ZERO, size), S.INK, false, 2.0)

	func _gui_input(ev: InputEvent) -> void:
		if Look.left(ev) or ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			map.center(ev.position / _k() + FROM, ev is InputEventMouseMotion)
			accept_event()
