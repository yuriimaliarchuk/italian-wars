extends RefCounted
## Курсор показує, що станеться від кліку. Малюнки — ui/cursors/<назва>.png; <назва>_down.png — коли кнопку натиснуто (нема — той самий, трохи менший).
## Розміри й точки прицілу — ui/cursors/cursors.json, котрий із розмірів — кнопка «Курсор» у меню.

const Look := preload("res://scripts/ui/skin.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
const FILE := "res://ui/cursors/cursors.json"
const SIZES := {"small": "малий", "normal": "звичайний", "big": "великий"}

static var now := ""
static var _made := {}          # назва й розмір → готовий малюнок
static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_data = d if d is Dictionary else {"sizes": {}, "points": {}}
	return _data


## Розмір змінили в меню: показати одразу.
static func refresh() -> void:
	now = ""
	put("arrow", Input.CURSOR_ARROW)
	put("button", Input.CURSOR_POINTING_HAND)


static func show(view, hud: Control) -> void:
	var n := pick(view, hud)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		n += "_down"
	if n == now or DisplayServer.get_name() == "headless":
		now = n
		return
	now = n
	put(n, Input.CURSOR_ARROW)
	put("button_down" if n.ends_with("_down") else "button", Input.CURSOR_POINTING_HAND)


static func put(n: String, shape: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var t = made(n)
	if t == null:
		Input.set_custom_mouse_cursor(null, shape)
		return
	var p: Array = data().get("points", {}).get(n.trim_suffix("_down"), [0.5, 0.5])
	Input.set_custom_mouse_cursor(t, shape, t.get_size() * Vector2(float(p[0]), float(p[1])))


## Малюнок потрібного розміру: довша сторона — стільки точок, скільки обрано в меню.
static func made(n: String):
	var key := n + Gfx.cursor
	if not _made.has(key):
		var name := n.trim_suffix("_down")
		var own := Look.tex("cursors/" + n)
		var t := own if own != null else Look.tex("cursors/" + name)
		if t == null:
			return null
		var im := t.get_image()
		if im.is_compressed():
			im.decompress()
		var side: float = clampf(float(data().get("sizes", {}).get(Gfx.cursor, 27)), 8.0, 128.0)
		if own == null:
			side *= 0.84
		var k := side / maxf(im.get_width(), im.get_height())
		im.resize(maxi(1, roundi(im.get_width() * k)), maxi(1, roundi(im.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		_made[key] = ImageTexture.create_from_image(im)
	return _made[key]


## Що станеться, якщо клацнути тут.
static func pick(view, hud: Control) -> String:
	if view == null or view.sim == null or not hud.is_visible_in_tree() or view.film.replaying or hud.get_viewport().gui_get_hovered_control() != null:
		return "arrow"
	if view.hand.carry_from != Vector2.INF:
		return "turn" if view.hand.carry_turn else "carry"
	if view.hand.box_from != Vector2.INF and view.hand.box_from.distance_to(view.hand.box_to) > view.hand.DRAG:
		return "box"
	var at := hud.get_viewport().get_mouse_position()
	return over(view, view.lens.pick(at), at)


static func over(view, w: Vector2, at: Vector2) -> String:
	var s = view.sim
	var any: bool = not (view.hand.selected.is_empty() and view.hand.parts.is_empty())
	var more: bool = Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	if any and Input.is_key_pressed(KEY_ALT) and view.hand.form_at(w, 1 - view.player_side) == null:
		return "turn" if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META) else "carry"
	var q = view.hand.banner_at.call(at) if view.hand.banner_at.is_valid() else null
	var mine = q if q != null and q.side == view.player_side else view.hand.form_at(w, view.player_side)
	if not s.phase.deploying and any:
		var foe = q if q != null and q.side != view.player_side else view.hand.form_at(w, 1 - view.player_side)
		if foe != null:
			return _strike(view, foe)
	if mine != null:
		return "add" if more and any else "select"
	if not any:
		return "arrow"
	if absf(w.x) > 285.0 or absf(w.y) > 285.0 or s.phase.deploying and not s.phase.deploy_zone(view.player_side).has_point(w):
		return "no"
	if view.hand.parts.is_empty() and view.hand.selected.all(func(f): return not f.active()):
		return "no"
	return "move"


## Меч — підуть у рукопашну, приціл — стрілятимуть, сірий приціл — ще не дістають.
static func _strike(view, foe) -> String:
	var s = view.sim
	var alt := Input.is_key_pressed(KEY_ALT)
	var guns: Array = view.hand.parts.filter(func(b): return b.role in ["shot", "musket"])
	if guns.is_empty() or not view.hand.selected.is_empty():
		guns = []
		for f in view.hand.selected:
			var only: bool = f.is_guns() or f.core_role() == "" and not alt or f.core_role() == "pike" and alt and f.has_shot() or f.caracoles()
			if not only:
				return "attack"
			guns.append_array(f.blocks.filter(func(b): return b.n > 0 and (b.is_shooter() or b.pistol)))
	if guns.is_empty():
		return "attack"
	return "shoot" if guns.any(func(b): return s.fire._edge(b, foe.core()) <= s.fire._range(b)) else "far"
