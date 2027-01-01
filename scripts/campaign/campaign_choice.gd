class_name CampaignChoice
extends Control
## Вибір кампанії на карті Європи: прапорці розділів, унизу стрічка років, праворуч — про що розділ і за кого грати.
## Розділи й точки — data/campaigns/chronicle.json. Карту малює код; своя картинка — ui/campaign/choice_map.png (те саме вікно: довгота −11…27, широта 58…35).

signal go(id: int)               # розділ × 10 + сторона, +1000 — у своєму світі; -1 — продовжити

const S := preload("res://scripts/ui/style.gd")
const Ui := preload("res://scripts/campaign/campaign_ui.gd")
const Look := preload("res://scripts/ui/skin.gd")
const THEME := preload("res://scenes/theme.tres")
const CARD_W := 430.0
const LINE_H := 128.0
const WEST := -11.0
const EAST := 27.0
const NORTH := 58.0
const SOUTH := 35.0
const FIRST := 1490.0
const LAST := 1652.0
const SEA := Color("#b9b08f")
const LAND := Color("#e6d7ae")

# Берег на око: широта, довгота
const COAST := [
	[[55.6, 8.1], [54.9, 8.6], [54.3, 8.7], [53.9, 8.9], [53.55, 8.5], [53.7, 7.8], [53.4, 7.0], [53.3, 5.5], [53.05, 5.4], [52.65, 5.85], [52.35, 5.35], [52.5, 5.08], [52.75, 5.2], [52.95, 4.85], [52.8, 4.65], [52.1, 4.25], [51.4, 3.5], [51.1, 2.6], [50.9, 1.7], [50.2, 1.5], [49.7, 0.2], [49.35, 0.1], [49.3, -1.1], [49.7, -1.3], [49.7, -1.9], [48.65, -1.6], [48.85, -3.2], [48.4, -4.75], [47.8, -4.2], [47.3, -2.5], [46.2, -1.3], [45.5, -1.1], [44.6, -1.25], [43.4, -1.6],
		[43.45, -3.8], [43.65, -6.0], [43.75, -7.9], [43.1, -9.2], [42.1, -8.85], [40.6, -8.75], [38.75, -9.45], [37.0, -8.95], [37.1, -7.3], [36.2, -6.0], [36.05, -5.5], [36.75, -4.4], [36.75, -2.2], [37.6, -0.8], [38.7, 0.15], [39.5, -0.3], [40.7, 0.8], [41.4, 2.2], [42.3, 3.2], [43.1, 3.1], [43.5, 4.0], [43.35, 5.2], [43.1, 6.2], [43.7, 7.3], [44.35, 8.6], [44.05, 9.9],
		[43.5, 10.3], [42.6, 11.1], [41.8, 12.25], [41.2, 13.5], [40.8, 14.2], [40.3, 14.95], [40.0, 15.7], [39.0, 16.15], [38.2, 15.7], [37.95, 16.05], [38.9, 16.6], [39.4, 17.1], [39.8, 16.5], [40.5, 17.0], [40.0, 18.0], [39.85, 18.4], [40.6, 18.0], [41.2, 16.7], [41.6, 15.95], [41.9, 16.15], [42.0, 15.1], [42.7, 14.05], [43.6, 13.55], [44.1, 12.6], [45.0, 12.45], [45.5, 12.35],
		[45.75, 13.6], [45.0, 13.7], [44.85, 13.95], [45.3, 14.5], [44.2, 15.2], [43.5, 16.3], [42.6, 18.1], [41.9, 19.3], [40.5, 19.35], [39.5, 20.2], [38.3, 21.2], [36.7, 21.7], [36.5, 22.6], [37.5, 23.0], [38.0, 24.0], [39.3, 23.1], [40.5, 22.8], [40.9, 24.5], [40.7, 26.3], [41.3, 31.0], [59.4, 31.0], [59.4, 24.5], [58.3, 23.6], [57.1, 24.2], [57.5, 21.6], [55.7, 21.1], [54.7, 20.0],
		[54.4, 18.8], [54.8, 18.2], [54.4, 16.4], [53.95, 14.2], [54.4, 13.3], [54.0, 11.5], [54.4, 10.1], [55.5, 9.7], [56.6, 10.4], [57.7, 10.6], [57.1, 8.6], [56.0, 8.1]],
	[[50.05, -5.6], [50.35, -3.6], [50.6, -1.9], [50.8, 0.6], [51.3, 1.4], [51.5, 0.6], [52.6, 1.7], [53.0, 0.3], [53.7, -0.1], [54.6, -1.1], [55.8, -2.0], [56.0, -3.2], [57.6, -1.9], [57.6, -4.1], [58.6, -3.1], [58.5, -5.0], [57.0, -5.8], [55.4, -5.6], [55.0, -4.9], [54.6, -3.5], [53.4, -3.0], [53.3, -4.5], [52.0, -4.9], [51.6, -3.9], [51.5, -2.8], [51.1, -4.3]],
	[[51.5, -9.7], [52.1, -6.4], [53.4, -6.1], [54.6, -5.5], [55.3, -7.0], [54.3, -10.0], [53.3, -9.9]],
	[[38.2, 15.6], [36.7, 15.1], [37.5, 12.6], [38.1, 12.6], [38.2, 13.4]], [[41.2, 9.2], [39.2, 9.5], [39.0, 8.5], [40.9, 8.2]], [[43.0, 9.4], [41.5, 9.2], [42.0, 8.6], [42.6, 8.7]],
	[[37.3, 9.9], [36.9, 7.5], [36.8, 3.2], [35.7, -0.7], [35.2, -3.0], [35.8, -5.5], [35.5, -6.2], [33.0, -12.0], [30.0, -12.0], [30.0, 12.0], [33.5, 11.0], [34.5, 10.5], [36.9, 11.0]],
	[[55.4, 13.1], [55.5, 14.3], [56.1, 15.8], [57.7, 16.6], [59.0, 18.0], [60.0, 19.0], [60.0, 5.0], [58.9, 5.6], [58.0, 7.5], [59.0, 10.5], [57.7, 11.9], [56.3, 12.6]], [[56.0, 12.4], [55.3, 12.3], [55.0, 11.8], [55.3, 11.1], [55.9, 11.6]], [[55.6, 9.9], [55.5, 10.8], [55.05, 10.6], [55.1, 9.95]]]
const PEAKS := [[46.0, 7.0], [46.4, 7.9], [46.5, 8.8], [46.5, 9.8], [46.8, 10.7], [47.0, 11.7], [47.1, 12.7], [47.3, 13.8], [45.3, 6.8], [44.6, 6.7], [42.9, -0.9], [42.75, 0.5], [42.6, 1.7], [44.45, 9.6], [44.1, 10.6], [43.6, 11.9], [42.7, 13.0], [41.9, 13.9], [40.6, 15.6], [39.2, 16.4], [50.6, 13.2], [50.7, 15.7], [49.0, 13.4], [49.3, 19.8], [49.1, 20.6], [48.2, 24.0], [47.0, 25.2], [44.0, 17.4], [43.2, 19.2], [42.0, 21.0], [45.2, 2.9], [40.5, -4.5], [37.1, -3.2]]
const RIVERS := [[[46.6, 8.7], [47.6, 9.3], [47.6, 7.6], [49.5, 8.4], [50.4, 7.6], [51.5, 6.7], [51.9, 4.6]], [[48.0, 8.6], [48.8, 11.5], [48.5, 13.5], [48.2, 16.4], [47.5, 19.0], [45.2, 19.3], [44.6, 22.0], [43.8, 25.0], [44.3, 28.0]], [[50.1, 14.4], [50.9, 14.2], [52.1, 11.7], [53.5, 10.0], [53.9, 8.9]], [[49.8, 18.1], [51.1, 17.0], [52.3, 14.6], [53.9, 14.3]], [[44.7, 7.1], [45.1, 8.9], [45.0, 11.0], [45.0, 12.4]], [[47.6, 4.6], [48.85, 2.35], [49.45, 0.3]], [[46.9, 3.1], [47.9, 1.9], [47.3, -2.0]], [[46.2, 6.1], [45.75, 4.85], [43.5, 4.7]]]
const CITIES := [["Париж", 48.86, 2.35], ["Ліон", 45.76, 4.84], ["Мадрид", 40.42, -3.7], ["Мілан", 45.46, 9.19], ["Венеція", 45.44, 12.33], ["Флоренція", 43.77, 11.25], ["Рим", 41.9, 12.5], ["Неаполь", 40.85, 14.27], ["Відень", 48.21, 16.37], ["Прага", 50.09, 14.42], ["Антверпен", 51.22, 4.4], ["Амстердам", 52.37, 4.9], ["Кельн", 50.94, 6.96], ["Гамбург", 53.55, 10.0], ["Лейпциг", 51.34, 12.37], ["Мюнхен", 48.14, 11.58], ["Страсбург", 48.58, 7.75], ["Штеттін", 53.43, 14.55], ["Лондон", 51.5, -0.12], ["Генуя", 44.41, 8.93]]
const NAMES := [["ФРАНЦІЯ", 47.2, 1.6, 24], ["ІСПАНІЯ", 40.3, -3.6, 24], ["НІМЕЧЧИНА", 51.6, 9.8, 17], ["ПОЛЬЩА", 52.3, 19.6, 20], ["АНГЛІЯ", 52.6, -1.6, 16], ["УГОРЩИНА", 47.0, 19.6, 16], ["НЕАПОЛЬ", 40.35, 16.2, 11], ["ШВЕЙЦАРІЯ", 46.85, 8.3, 9], ["ТУРЕЧЧИНА", 42.6, 24.0, 17]]

static var _last := ""           # розділ, на який дивились востаннє

var parts: Array = []
var wars := {}
var pick := 0
var over := -1
var _mid := Vector2.ZERO         # точка карти посередині вікна
var _zoom := 1.0
var _map: Control
var _line: Control
var _card: VBoxContainer
var _spot := {}                  # розділ → де його щит у вікні
var _land: Array = []            # обриси в точках карти
var _own: Texture2D


func _ready() -> void:
	theme = THEME
	parts = Campaign.Chronicle.parts()
	for w in Campaign.Chronicle.all()["wars"]: wars[w["id"]] = w
	_own = Look.art("choice_map", 2400)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for l in COAST: _land.append(_rough(l, rng))
	var back := ColorRect.new()
	back.color = SEA.darkened(0.55)
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	_map = Control.new()
	_map.clip_contents = true
	_map.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_map.offset_right = -CARD_W
	_map.offset_bottom = -LINE_H
	_map.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_map.draw.connect(_draw_map)
	_map.gui_input.connect(_on_map)
	_map.resized.connect(func(): _place())
	add_child(_map)
	var side := Ui.Board.new(true, 26)
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	side.offset_left = -CARD_W
	side.offset_bottom = -LINE_H
	add_child(side)
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 7)
	side.add_child(_card)
	var low := Ui.Board.new(false, 16)
	low.anchor_top = 1.0
	low.anchor_bottom = 1.0
	low.anchor_right = 1.0
	low.offset_top = -LINE_H
	add_child(low)
	_line = Control.new()
	_line.draw.connect(_draw_line)
	_line.gui_input.connect(_on_line)
	_line.mouse_exited.connect(func(): _hover(-1))
	low.add_child(_line)
	var i := parts.find_custom(func(p): return p["key"] == _last)
	choose(i if i >= 0 else 0, true)


## Берег рівними відрізками виглядає як креслення: кожен ламаємо ще на кілька, трохи вбік.
func _rough(l: Array, rng: RandomNumberGenerator) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in l.size():
		var a := world(l[i][0], l[i][1])
		var b := world(l[(i + 1) % l.size()][0], l[(i + 1) % l.size()][1])
		var n := clampi(int(a.distance_to(b) / 9.0), 1, 8)
		for j in n:
			var p := a.lerp(b, float(j) / n)
			if j > 0: p += (b - a).orthogonal().normalized() * rng.randf_range(-2.2, 2.2)
			out.append(p)
	return out


## Широта й довгота → точка карти (1000 точок завширшки).
static func world(lat: float, lon: float) -> Vector2:
	return Vector2((lon - WEST) / (EAST - WEST) * 1000.0, (NORTH - lat) * 1000.0 / (EAST - WEST) * 1.5)


func _fit() -> float:
	return maxf(_map.size.x / 1000.0, _map.size.y / world(SOUTH, 0).y)


func to_map(p: Vector2) -> Vector2:
	return (p - _mid) * _fit() * _zoom + _map.size / 2.0


func _place() -> void:
	# не показувати, чого нема за краєм
	var half := _map.size / 2.0 / (_fit() * _zoom)
	var far := Vector2(1000.0, world(SOUTH, 0).y)
	_mid = Vector2(clampf(_mid.x, half.x, maxf(half.x, far.x - half.x)), clampf(_mid.y, half.y, maxf(half.y, far.y - half.y)))
	_map.queue_redraw()


func choose(i: int, now := false) -> void:
	pick = clampi(i, 0, parts.size() - 1)
	_last = parts[pick]["key"]
	var v: Array = wars[parts[pick]["war"]].get("view", [47.0, 9.0, 1.0])
	var to := world(v[0], v[1])
	if now:
		_mid = to
		_zoom = v[2]
		_place()
	else:
		var was := [_mid, _zoom]
		var t := create_tween()
		t.tween_method(func(k: float):
			_mid = (was[0] as Vector2).lerp(to, k)
			_zoom = lerpf(was[1], v[2], k)
			_place(), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tell()
	_line.queue_redraw()
	_map.queue_redraw()


func _hover(i: int) -> void:
	if i != over:
		over = i
		_map.queue_redraw()
		_line.queue_redraw()


# ---------- Карта ----------

func _draw_map() -> void:
	var font := THEME.default_font
	_map.draw_rect(Rect2(Vector2.ZERO, _map.size), SEA)
	if _own != null:
		var a := to_map(Vector2.ZERO)
		_map.draw_texture_rect(_own, Rect2(a, to_map(Vector2(1000, world(SOUTH, 0).y)) - a), false)
	else:
		_draw_land(font)
	# звідки прийшли й куди далі: лише сусіди вибраного розділу, інакше павутиння
	for d in [-1, 1]:
		var near: Dictionary = Campaign.Chronicle.beside(parts[pick]["key"], d)
		var i := parts.find_custom(func(p): return p["key"] == near.get("key", ""))
		if i >= 0: _dash(to_map(_pin(pick)), to_map(_pin(i)), Color(wars[parts[i]["war"]]["color"]))
	_shields(font)


func _pin(i: int) -> Vector2:
	return world(parts[i]["pin"][0], parts[i]["pin"][1])


func _draw_land(font: Font) -> void:
	var k := _fit() * _zoom
	var shapes: Array = _land.map(func(l): return PackedVector2Array(Array(l).map(func(p): return to_map(p))))
	for w in [26.0, 17.0, 9.0]:                # хвилі коло берега
		for l in shapes: _map.draw_polyline(l + PackedVector2Array([l[0]]), Color(0.36, 0.30, 0.18, 0.13), w, true)
	for l in shapes:
		_map.draw_colored_polygon(l, LAND)
		_map.draw_polyline(l + PackedVector2Array([l[0]]), Color(0.25, 0.17, 0.08, 0.85), 1.8, true)
	for r in RIVERS:
		_map.draw_polyline(_flow(PackedVector2Array(r.map(func(p): return to_map(world(p[0], p[1]))))), Color(0.33, 0.40, 0.42, 0.55), 1.3 + _zoom * 0.4, true)
	for p in PEAKS:
		var c := to_map(world(p[0], p[1]))
		var h := 5.0 * k
		for j in 3:
			var q := c + Vector2((j - 1) * 7.5, absf(j - 1.0) * 2.5) * k * 0.9
			var s := h * (1.0 if j == 1 else 0.72)
			_map.draw_colored_polygon(PackedVector2Array([q + Vector2(-s, 0), q + Vector2(0, -s * 1.5), q + Vector2(s, 0)]), LAND.darkened(0.08))
			_map.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -s * 1.5), q + Vector2(s, 0), q + Vector2(s * 0.15, 0)]), Color(0.35, 0.25, 0.12, 0.45))
			_map.draw_polyline(PackedVector2Array([q + Vector2(-s, 0), q + Vector2(0, -s * 1.5), q + Vector2(s, 0)]), Color(0.28, 0.19, 0.09, 0.8), 1.2, true)
	for q in CITIES:
		var c := to_map(world(q[1], q[2]))
		_map.draw_circle(c, 3.0, Color(0.28, 0.19, 0.09, 0.8), true, -1.0, true)
		_map.draw_string(font, c + Vector2(6, 5), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.28, 0.19, 0.09, 0.8))
	for n in NAMES:
		var size := int(n[3] * clampf(_zoom, 1.0, 1.7))
		var p := to_map(world(n[1], n[2]))
		var t: String = " ".join(str(n[0]).split(""))
		_map.draw_string(font, p - Vector2(font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.30, 0.20, 0.10, 0.42))


## Русло без кутів.
static func _flow(l: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in l.size() - 1:
		for j in 8: out.append(l[i].cubic_interpolate(l[i + 1], l[maxi(0, i - 1)], l[mini(l.size() - 1, i + 2)], j / 8.0))
	out.append(l[-1])
	return out


func _dash(a: Vector2, b: Vector2, col: Color) -> void:
	var n := int(a.distance_to(b) / 11.0)
	for i in n: if i % 2 == 0: _map.draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), Color(col, 0.75), 2.4, true)


## Щити стоять біля своїх точок, та один одного не заступають: розштовхуємо.
func _shields(font: Font) -> void:
	var at := {}
	for i in parts.size(): at[i] = to_map(_pin(i)) + Vector2(0, -34)
	for step in 60:
		for i in parts.size():
			for j in i:
				var gap: Vector2 = at[i] - at[j]
				var need := Vector2(96, 44)
				if absf(gap.x) < need.x and absf(gap.y) < need.y:
					var push := Vector2(0, (need.y - absf(gap.y)) * 0.26 * (1.0 if gap.y >= 0.0 else -1.0)) if need.y - absf(gap.y) < need.x - absf(gap.x) else Vector2((need.x - absf(gap.x)) * 0.26 * (1.0 if gap.x >= 0.0 else -1.0), 0)
					at[i] += push
					at[j] -= push
	_spot = {}
	var order: Array = range(parts.size())
	order.sort_custom(func(x, y): return int(x == pick) < int(y == pick))
	for i in order:
		var p := to_map(_pin(i))
		_map.draw_line(p, at[i], Color(S.INK, 0.6), 1.5, true)
		_map.draw_circle(p, 5.0, S.INK, true, -1.0, true)
		_map.draw_circle(p, 3.6, S.GOLD.lightened(0.3) if i in [pick, over] else Color(wars[parts[i]["war"]]["color"]), true, -1.0, true)
	for i in order:
		var c: Vector2 = at[i]
		var col := Color(wars[parts[i]["war"]]["color"])
		var on: bool = i == pick
		var lit: bool = on or i == over
		var r := Rect2(c - Vector2(44, 18), Vector2(88, 36))
		_map.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35))
		_map.draw_rect(r.grow(2.5 if on else 1.5), S.GOLD.lightened(0.25) if lit else S.INK)
		_map.draw_rect(r, col.lightened(0.14) if lit else col)
		if not Campaign.Chronicle.read().get(parts[i]["key"], {}).is_empty():      # уже зіграно — печатка
			_map.draw_circle(r.position + Vector2(r.size.x, 0), 8.0, S.INK, true, -1.0, true)
			_map.draw_circle(r.position + Vector2(r.size.x, 0), 6.6, S.GOLD, true, -1.0, true)
		_map.draw_string(font, r.position + Vector2(0, 23), _years(i), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, S.PAPER)
		_spot[i] = r


func _years(i: int) -> String:
	return parts[i]["years"] if not parts[i]["school"] else "Навчання"


func _on_map(ev: InputEvent) -> void:
	if not ev is InputEventMouse:
		return
	var hit := -1
	for i in _spot: if (_spot[i] as Rect2).grow(3).has_point(ev.position): hit = i
	_hover(hit)
	_map.mouse_default_cursor_shape = CURSOR_POINTING_HAND if hit >= 0 else CURSOR_ARROW
	if Look.left(ev) and hit >= 0:
		Snd.play("click")
		choose(hit)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom = clampf(_zoom * (1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), 1.0, 4.0)
		_place()
	elif ev is InputEventMouseMotion and ev.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		_mid -= ev.relative / (_fit() * _zoom)
		_place()


# ---------- Стрічка років ----------

func _span(i: int) -> Rect2:
	var y: PackedStringArray = str(parts[i]["years"]).split("–")
	var a := (float(y[0]) - FIRST) / (LAST - FIRST) * _line.size.x
	var b := (float(y[-1]) + 1.0 - FIRST) / (LAST - FIRST) * _line.size.x
	return Rect2(a, 34, maxf(b - a, 12.0), 30)


func _draw_line() -> void:
	var font := THEME.default_font
	var w := _line.size.x
	_line.draw_rect(Rect2(0, 48, w, 3), Color(Ui.SOFT, 0.6))
	for y in range(1500, 1651, 10):
		var x := (y - FIRST) / (LAST - FIRST) * w
		_line.draw_line(Vector2(x, 44), Vector2(x, 55), Color(Ui.SOFT, 0.7), 1.5)
		if y % 20 == 0: _line.draw_string(font, Vector2(x - 25, 82), str(y), HORIZONTAL_ALIGNMENT_CENTER, 50, 13, Ui.SOFT)
	for id in wars:
		var l: Array = range(parts.size()).filter(func(i): return parts[i]["war"] == id and not parts[i]["school"])
		if not l.is_empty(): _line.draw_string(font, Vector2(_span(l[0]).position.x, 20), wars[id]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Ui.CREAM)
	for i in parts.size():
		if parts[i]["school"]: continue
		var r := _span(i)
		var col := Color(wars[parts[i]["war"]]["color"])
		_line.draw_rect(r.grow(2.0 if i == pick else 1.0), S.GOLD.lightened(0.3) if i in [pick, over] else S.INK)
		_line.draw_rect(r, col.lightened(0.18) if i in [pick, over] else col)


func _on_line(ev: InputEvent) -> void:
	if not ev is InputEventMouse:
		return
	var hit := -1
	for i in parts.size(): if not parts[i]["school"] and _span(i).grow(4).has_point(ev.position): hit = i
	_hover(hit)
	_line.tooltip_text = "" if hit < 0 else "%s, %s" % [parts[hit]["name"], parts[hit]["years"]]
	if Look.left(ev) and hit >= 0:
		Snd.play("click")
		choose(hit)


func _unhandled_key_input(ev: InputEvent) -> void:
	if not ev.is_pressed() or ev.is_echo(): return
	match ev.keycode:
		KEY_ESCAPE: queue_free()
		KEY_LEFT: choose(pick - 1)
		KEY_RIGHT: choose(pick + 1)
		_: return
	get_viewport().set_input_as_handled()


# ---------- Картка розділу ----------

func _text(t: String, size: int, col := S.INK) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = CARD_W - 60.0
	_card.add_child(l)
	return l


func _button(t: String, do: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.theme = Ui.DARK
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size.y = 38
	b.pressed.connect(func(): Snd.play("click"); do.call())
	_card.add_child(b)
	return b


func _tell() -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	var p: Dictionary = parts[pick]
	var d: Dictionary = Campaign.file(p["key"])
	var Lore := Campaign.Lore
	if Campaign.saved(): _button("Продовжити свою війну", func(): go.emit(-1))
	_text("%s, %s" % [p["war_name"], p["years"]], 14, Color(wars[p["war"]]["color"]).darkened(0.15))
	_text(p["name"], 24)
	var pic := TextureRect.new()
	pic.texture = Ui.scene(d["tale"][0][0]["scene"] if d.has("tale") else "fight")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.custom_minimum_size.y = 118
	_card.add_child(pic)
	_text(d["desc"], 15)
	var n: int = 0 if p["school"] else Lore.owed(Campaign.Chronicle.before(p["key"]))
	if n > 0: _text("Почнеш звідси — за пропущені війни вибереш доктрин: %d." % n, 13, Color("#6a5236"))
	var was: Dictionary = Campaign.Chronicle.read().get(p["key"], {})
	if not was.is_empty(): _text("Уже зіграно за сторону «%s»: %s." % [d["sides"][int(was["side"])]["name"], "перемога" if int(was["won"]) == int(was["side"]) else ("нічия" if int(was["won"]) < 0 else "поразка")], 13, Color("#6a5236"))
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	_card.add_child(gap)
	for side in 2:
		var b: Dictionary = Campaign.Chronicle.legacy(p["key"], side)
		var who: String = d["sides"][side]["name"]
		if not b.is_empty(): _flagged(_button("%s, твій світ" % who, func(): go.emit(1000 + pick * 10 + side), "Після розділу «%s»: твої міста, загиблі й доктрини" % b["name"]), d["sides"][side])
		_flagged(_button(who + (", за історією" if not b.is_empty() else ""), func(): go.emit(pick * 10 + side)), d["sides"][side])
	_button("Назад", func(): queue_free())


func _flagged(b: Button, side: Dictionary) -> void:
	b.draw.connect(func(): CampaignMap.flag(b, Rect2(10, b.size.y / 2.0 - 10, 32, 20), side["flag"]))
