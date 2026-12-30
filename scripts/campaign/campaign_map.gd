class_name CampaignMap
extends Control
## Сама карта: земля (assets/campaign, малює tools/campaign_map.py), дороги, міста, армії. Армії не стрибають, а їдуть дорогою.
## Коліщатко чи щипок — ближче й далі, тягнути — зсунути. Нічого не вирішує: лише показує й каже, де клацнули.

signal pressed(town: String, send: bool)
signal hovered(town: String)

const S := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")
const LAND := preload("res://assets/campaign/land.webp")
const ZONES := preload("res://assets/campaign/zones.png")
const PIECES := preload("res://assets/campaign/pieces.png")
const WORLD := Rect2(-330, -80, 2040, 1000)       # скільки намальовано; те саме — у tools/campaign_map.py
const VIEW := Rect2(10, 24, 1190, 726)           # що видно, коли не наближено
const TENT := 4
const SHIP := 5
const ROSE := 6
const PUFF := 7
const SWORDS := 8
const FLAME := 9
const NAMES := ["town_1", "town_2", "town_3", "town_4", "camp", "ship", "rose", "smoke", "swords", "flame"]      # свій малюнок — ui/campaign/<назва>.png
const SPEED := 230.0             # точок світу за секунду
const REGIONS := [["А Л Ь П И", 330, 210, 27, -0.42], ["А П Е Н Н І Н И", 800, 560, 19, 0.30], ["П Р О В А Н С", 130, 640, 18, 0.1], ["Т О С К А Н А", 985, 760, 18, 0.0],
	["В Е Н Е Ц І Я", 1130, 235, 18, 0.0], ["С А В О Й Я", 235, 285, 16, -0.2]]

var war: Campaign
var picked := -1
var way := {}
var over := ""
var pad := Vector4.ZERO          # що закрито панелями: ліво, верх, право, низ
var _land: TextureRect
var _ink: Control
var _zoom := 1.0
var _mid := Vector2.ZERO
var _drag := false
var _far := 0.0                  # скільки протягли: клік це чи зсув
var _show := {}                  # армія → {at, line, k, pos}: де її видно зараз
var _winter := 0.0
var _fall := 0.0
var _t := 0.0
var _tick := 0.0
var _eye := {}                   # місто → радіус, яким його видно зараз (росте й тане)
var _go: Tween
var frozen := false              # відкрито вікно: клавіші карти мовчать
var flash := {}                  # місто → [що, скільки ще світити]
var _font: Font = preload("res://scenes/theme.tres").default_font
var _bold := FontVariation.new()


func _init(w: Campaign) -> void:
	war = w


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip_contents = true
	_bold.base_font = _font
	_bold.variation_opentype = {2003265652: 650}
	_mid = VIEW.get_center()
	_land = TextureRect.new()
	_land.texture = LAND
	_land.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_land.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_land.mouse_filter = MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/campaign_land.gdshader")
	m.set_shader_parameter("zones", ZONES)
	_land.material = m
	add_child(_land)
	_ink = Control.new()
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_ink.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ink.draw.connect(_draw_all)
	add_child(_ink)
	resized.connect(_place)
	_winter = _cold()
	_fall = _dry()
	refresh()


func _dry() -> float:
	return {9: 0.25, 10: 0.7, 11: 1.0, 12: 0.7, 1: 0.5, 2: 0.4, 3: 0.15}.get(war.month(), 0.0)


func _cold() -> float:
	return {12: 0.85, 1: 1.0, 2: 0.8, 11: 0.25, 3: 0.2}.get(war.month(), 0.0)


## Стан війни змінився: перефарбувати володіння, послати фігурки на нові місця.
func refresh() -> void:
	var dye := PackedColorArray()
	dye.resize(32)
	dye.fill(Color(0, 0, 0, 0))
	var i := 0
	for k in war.towns:
		var o := war.owner(k)
		dye[i] = Color(war.d["sides"][o]["color"]) if o >= 0 else Color(0, 0, 0, 0)
		i += 1
	_land.material.set_shader_parameter("owner", dye)
	var live := {}
	for a in war.s["armies"]:
		var id: int = a["id"]
		live[id] = true
		if not _show.has(id):
			_show[id] = {"at": a["at"], "line": PackedVector2Array(), "k": 0.0, "pos": town_at(a["at"])}
		elif _show[id]["at"] != a["at"]:
			_show[id]["line"] = route(_show[id]["at"], a["at"], _show[id]["pos"])
			_show[id]["k"] = 0.0
			_show[id]["at"] = a["at"]
	for id in live:                          # виринув із туману — одразу на місці, а не через пів карти
		var a := war.army(id)
		var see := war.sees(war.s["human"], a)
		if see and not _show[id].get("see", false):
			_show[id]["line"] = PackedVector2Array()
			_show[id]["pos"] = town_at(a["at"])
		_show[id]["see"] = see
	for id in _show.keys():
		if not live.has(id):
			_show.erase(id)
	_place()


func moving() -> bool:
	return _go != null and _go.is_running() or _show.values().any(func(q): return q.get("see", false) and not q["line"].is_empty())


func _process(dt: float) -> void:
	_t += dt
	_tick += dt
	_keys(dt)
	var stir := _tick > 0.05 and _alive()
	for k in flash.keys():
		flash[k][1] -= dt
		stir = true
		if flash[k][1] <= 0.0: flash.erase(k)
	_see(dt)
	for q in _show.values():
		if q["line"].is_empty():
			continue
		stir = true
		q["k"] += SPEED * dt
		var left: float = q["k"]
		var l: PackedVector2Array = q["line"]
		var done := true
		for i in l.size() - 1:
			var d := l[i].distance_to(l[i + 1])
			if left < d:
				q["pos"] = l[i].lerp(l[i + 1], left / d)
				done = false
				break
			left -= d
		if done:
			q["pos"] = l[-1]
			q["line"] = PackedVector2Array()
	var w := move_toward(_winter, _cold(), dt * 0.6)
	_fall = move_toward(_fall, _dry(), dt * 0.6)
	_land.material.set_shader_parameter("autumn", _fall)
	if w != _winter:
		_winter = w
		_land.material.set_shader_parameter("winter", w)
	if stir:
		_tick = 0.0
		_ink.queue_redraw()


## Чи є що ворушитись: дим, вогонь.
func _alive() -> bool:
	return war.s["towns"].values().any(func(t): return t["siege"] > 0 or t["looted"] > 0)


## Обрій: видно коло за кожним містом, яке бачать наші. Розходиться й тане поволі.
func _see(dt: float) -> void:
	var moved := false
	for k in war.towns:
		var want := 104.0 if war.sees_town(war.s["human"], k) else 0.0
		var now: float = _eye.get(k, want)
		var next := move_toward(now, want, dt * 170.0)
		if next != now or not _eye.has(k):
			moved = true
		_eye[k] = next
	if moved:
		var l := PackedVector3Array()
		for k in war.towns:
			l.append(Vector3(war.towns[k]["x"], war.towns[k]["y"], _eye[k] if _eye[k] > 2.0 else 0.0))
		while l.size() < 40:
			l.append(Vector3.ZERO)
		_land.material.set_shader_parameter("eyes", l)


# ---------- Дороги ----------

func town_at(k: String) -> Vector2:
	return Vector2(war.towns[k]["x"], war.towns[k]["y"])


## Дорога не пряма, а дугою. Та сама формула — road() у tools/campaign_map.py: там під дорогу вирізано долину.
func bend(i: int) -> PackedVector2Array:
	var r: Dictionary = war.d["roads"][i]
	var a := town_at(r["a"])
	var b := town_at(r["b"])
	var d := b - a
	var c := (a + b) / 2.0 + Vector2(-d.y, d.x) * sin(i * 2.4 + 0.6) * (0.16 if r.get("kind", "") in ["pass", "hill"] else 0.08)
	var out := PackedVector2Array()
	for j in 17:
		var t := j / 16.0
		out.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	return out


func leg(a: String, b: String) -> PackedVector2Array:
	for i in war.d["roads"].size():
		var r: Dictionary = war.d["roads"][i]
		if r["a"] == a and r["b"] == b:
			return bend(i)
		if r["a"] == b and r["b"] == a:
			var l := bend(i)
			l.reverse()
			return l
	return PackedVector2Array([town_at(a), town_at(b)])


## Найкоротша дорога між містами, щоб фігурка їхала нею, а не навпростець.
func route(a: String, b: String, from: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	var k := a
	while k != b:
		var next := k
		for w in war.ways[k]:
			if war.hops(w[0], b) < war.hops(next, b):
				next = w[0]
		if next == k:
			break
		out.append_array(leg(k, next).slice(1))
		k = next
	return out


## Куди поведе наказ: ті самі міста, що порахував reach().
func plan(to: String) -> PackedVector2Array:
	var a := war.army(picked)
	var out := PackedVector2Array()
	var k := to
	while not a.is_empty() and way.has(k) and k != a["at"]:
		var l := leg(way[k]["from"], k)
		out = l + out
		k = way[k]["from"]
	return out


# ---------- Око ----------

func scale_now() -> float:
	var room := size - Vector2(pad.x + pad.z, pad.y + pad.w)
	return maxf(0.2, minf(room.x / VIEW.size.x, room.y / VIEW.size.y)) * _zoom


func lens() -> Transform2D:
	var k := scale_now()
	var c := Vector2(pad.x + (size.x - pad.x - pad.z) / 2.0, pad.y + (size.y - pad.y - pad.w) / 2.0)
	return Transform2D(0.0, Vector2(k, k), 0.0, c - _mid * k)


func _place() -> void:
	if _land == null:
		return
	# не дати краєві намальованого зайти на екран
	var k := scale_now()
	var c := Vector2(pad.x + (size.x - pad.x - pad.z) / 2.0, pad.y + (size.y - pad.y - pad.w) / 2.0)
	for q in 2:
		var lo: float = WORLD.position[q] + c[q] / k
		var hi: float = WORLD.end[q] - (size[q] - c[q]) / k
		_mid[q] = clampf(_mid[q], lo, hi) if lo < hi else (lo + hi) / 2.0
	var m := lens()
	_land.position = m * WORLD.position
	_land.size = WORLD.size * k
	_land.material.set_shader_parameter("zoom", k)
	_land.material.set_shader_parameter("winter", _winter)
	_ink.queue_redraw()


func zoom_at(p: Vector2, by: float) -> void:
	var was := lens().affine_inverse() * p
	_zoom = clampf(_zoom * by, 1.0, 2.6)
	_mid += was - lens().affine_inverse() * p
	if _zoom <= 1.001:                       # віддалили до кінця — карта знову вся
		_mid = VIEW.get_center()
	_place()


## Перелетіти до міста. keep — запам'ятати, звідки, щоб back() вернув.
func fly(k: String, zoom := 1.7) -> void:
	if _home.is_empty():
		_home = [_mid, _zoom]
	_slide(town_at(k) + Vector2(0, -20), maxf(zoom, _zoom))


var _home := []
var _backing := false

func back() -> void:
	if not _home.is_empty() and not _backing:
		_slide(_home[0], _home[1])
		_backing = true
		_go.tween_callback(func():             # дім забуваємо, аж коли долетіли: полетить знову з півдороги — вернеться туди ж
			_home = []
			_backing = false)


## Для радара: матеріал землі, що видно у вікні, прапорці видимих армій, стрибок.
func land_material() -> Material:
	return _land.material


func window() -> Rect2:
	var m := lens().affine_inverse()
	return Rect2(m * Vector2.ZERO, Vector2(size.x, size.y - pad.w) / scale_now())


func marks() -> Array:
	return _show.keys().filter(func(id): return _show[id].get("see", false) and not war.army(id).is_empty()).map(func(id): return [_show[id]["pos"], war.army(id)["side"]])


func center(to: Vector2, now := false) -> void:
	_home = []
	if now:
		if _go != null: _go.kill()
		_zoom = maxf(_zoom, 1.5)
		_mid = to
		_place()
	else:
		_slide(to, maxf(1.5, _zoom))


## W A S D і стрілки — рухати карту.
func _keys(dt: float) -> void:
	if not frozen and is_visible_in_tree():
		var d := Vector2.ZERO
		for q in [[KEY_W, 0, -1], [KEY_UP, 0, -1], [KEY_S, 0, 1], [KEY_DOWN, 0, 1], [KEY_A, -1, 0], [KEY_LEFT, -1, 0], [KEY_D, 1, 0], [KEY_RIGHT, 1, 0]]:
			if Input.is_physical_key_pressed(q[0]):
				d += Vector2(q[1], q[2])
		if d != Vector2.ZERO:
			if _go != null: _go.kill()
			_backing = false
			_home = []
			_mid += d.limit_length(1.0) * 620.0 * dt / scale_now()
			_place()


## Показати місце з наказу гравця: сюди й лишаємось.
func show_town(k: String) -> void:
	_home = []
	_slide(town_at(k), maxf(1.6, _zoom))


func whole() -> void:
	_home = []
	_slide(VIEW.get_center(), 1.0)


func near() -> bool:
	return _zoom > 1.05


func _slide(to: Vector2, z: float) -> void:
	if _go != null:
		_go.kill()
	_backing = false
	var from := [_mid, _zoom]
	_go = create_tween()
	_go.tween_method(func(q: float):
		_mid = from[0].lerp(to, q)
		_zoom = lerpf(from[1], z, q)
		_place(), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func spot(k: String) -> Vector2:
	return lens() * town_at(k)


func _hit(p: Vector2) -> String:
	var k := scale_now()
	for id in _show:                          # фігурка стоїть вище за місто: спершу вона
		if not _show[id].get("see", false):
			continue
		var f := _foot(id)
		if Rect2(f + Vector2(-19, -58) * k, Vector2(38, 60) * k).has_point(p):
			return _show[id]["at"]
	for t in war.towns:
		if (spot(t) - p).length() < 24.0 * k:
			return t
	return ""


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		if _drag:
			_far += ev.relative.length()
			if _far > 6.0:
				if _go != null: _go.kill()
				_backing = false
				_home = []                   # узяв карту в руки — далі вона твоя
				_mid -= ev.relative / scale_now()
				_place()
		var k := _hit(ev.position)
		if k != over:
			over = k
			hovered.emit(k)
			_ink.queue_redraw()
	elif ev is InputEventMagnifyGesture:
		zoom_at(ev.position, ev.factor)
	elif ev is InputEventPanGesture:
		_mid += ev.delta * 12.0 / scale_now()
		_place()
	elif ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_WHEEL_UP: if ev.pressed: zoom_at(ev.position, 1.1)
			MOUSE_BUTTON_WHEEL_DOWN: if ev.pressed: zoom_at(ev.position, 1.0 / 1.1)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_drag = ev.pressed
				if ev.pressed:
					_far = 0.0
				elif _far <= 6.0 and ev.button_index != MOUSE_BUTTON_MIDDLE:
					pressed.emit(_hit(ev.position), not Look.left_up(ev))


# ---------- Малюнок ----------

func _draw_all() -> void:
	var m := lens()
	var k := m.get_scale().x
	for r in REGIONS:
		_ink.draw_set_transform(m * Vector2(r[1], r[2]), r[4], Vector2(k, k))
		var w := _bold.get_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, r[3]).x
		_ink.draw_string_outline(_bold, Vector2(-w / 2.0, 0), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, r[3], 5, Color(0.13, 0.08, 0.04, 0.55))
		_ink.draw_string(_bold, Vector2(-w / 2.0, 0), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, r[3], Color(0.98, 0.93, 0.80, 0.80))
	_ink.draw_set_transform(Vector2.ZERO)
	_sites(m, k)
	_sea_name(m * Vector2(610, 700), "Лігурійське море", 21 * k)
	_sea_name(m * Vector2(1330, 420), "Адріатика", 18 * k)
	_piece(SHIP, m * Vector2(742, 640), 50 * k)
	_piece(ROSE, m * Vector2(790, 712), 66 * k, Color(1, 1, 1, 0.85))
	for i in war.d["roads"].size():
		_road(i, m, k)
	_plan(m, k)
	var order: Array = war.towns.keys()
	order.sort_custom(func(a, b): return war.towns[a]["y"] < war.towns[b]["y"])
	for t in order:
		_town(t, k)
	for t in order:
		_smoke(t, k)
	var ids: Array = _show.keys()
	ids.sort_custom(func(a, b): return _show[a]["pos"].y < _show[b]["pos"].y)
	for id in ids:
		if _show[id].get("see", false):
			_army(id, k)
	for t in order:                          # назви понад усім: місто має читатись, хто б біля нього не стояв
		_name(t, k)
	for t in flash:
		var q: float = flash[t][1]
		var c := spot(t)
		if flash[t][0] == "fight":
			_piece(SWORDS, c + Vector2(0, -30 * k), (74 + 10 * sin(q * 9.0)) * k, Color(1, 1, 1, minf(1.0, q * 2.0)))
		var wide := fposmod(1.0 - q, 1.0)
		_ink.draw_arc(c, (24 + 44 * wide) * k, 0, TAU, 48, Color(S.RED if flash[t][0] != "fall" else S.GOLD, (1.0 - wide) * minf(1.0, q)), 4.0 * k, true)


## Де недавно бились: схрещені мечі коло міста, за рік вицвітають.
func _sites(m: Transform2D, k: float) -> void:
	for q in war.s["sites"]:
		var age: int = war.s["turn"] - q["turn"]
		if age < 24:
			_piece(SWORDS, m * (town_at(q["at"]) + Vector2(-46, -4)), 26 * k, Color(1, 1, 1, 0.85 * (1.0 - age / 24.0)))


## Дим облоги білий і рідкий, над спаленим — темний і густий; перший час видно й вогонь.
func _smoke(t: String, k: float) -> void:
	var q: Dictionary = war.s["towns"][t]
	if q["siege"] <= 0 and q["looted"] <= 0:
		return
	var burnt: bool = q["looted"] > 0
	if burnt and not war.sees_town(war.s["human"], t):
		return
	var c := spot(t)
	var seed_t := float(war.towns[t]["x"])
	if burnt:
		for i in 3:
			var h := (9.0 + 3.0 * sin(_t * (7.0 + i) + seed_t + i * 2.0)) * k * (1.5 if q["looted"] > 2 else 1.0)
			_piece(FLAME, c + Vector2((i - 1) * 15 + 3, 4 + (i % 2) * 5) * k, h * 1.7)
	for i in 9:
		var life := fposmod(_t * (0.13 if burnt else 0.22) + i / 9.0 + seed_t, 1.0)
		var x := (-18.0 + 9.0 * (i % 5)) if burnt else (-34.0 if i % 2 == 0 else 30.0)
		var p := c + Vector2(x + life * 26.0 + 4.0 * sin(life * 6.0 + i), (0.0 if burnt else 8.0) - life * (72.0 if burnt else 30.0)) * k
		var col := Color(0.20, 0.16, 0.14) if burnt else Color(0.95, 0.92, 0.86)
		_piece(PUFF, p, (34.0 + life * 62.0) * k * (1.0 if burnt else 0.62), Color(col, (0.85 if burnt else 0.9) * sin(life * PI)))


func _sea_name(p: Vector2, t: String, h: float) -> void:
	_ink.draw_string(preload("res://fonts/Lora-Italic-Variable.ttf"), p - Vector2(h * 4, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), Color(0.90, 0.95, 0.90, 0.75))


func _piece(i: int, p: Vector2, w: float, tint := Color.WHITE) -> void:
	piece(_ink, i, Rect2(p - Vector2(w, w) / 2.0, Vector2(w, w)), tint)


## Річ на карті: свій малюнок або намальований кодом.
static func piece(on: CanvasItem, i: int, r: Rect2, tint := Color.WHITE) -> void:
	var own := Look.art(NAMES[i], 512)
	if own != null:
		on.draw_texture_rect(own, Look.fit(own, r), false, tint)
	else:
		on.draw_texture_rect_region(PIECES, r, Rect2(i * 256, 0, 256, 256), tint)


func _road(i: int, m: Transform2D, k: float) -> void:
	var kind: String = war.d["roads"][i].get("kind", "")
	var l := m * bend(i)
	if war.road_shut(kind):                  # перевал під снігом
		_dots(l, 9.0 * k, 2.2 * k, Color(0.25, 0.35, 0.5, 0.8))
		var c := l[8]
		_ink.draw_circle(c, 8.0 * k, Color("#eef1f4"), true, -1.0, true)
		_ink.draw_arc(c, 8.0 * k, 0, TAU, 24, Color("#4a5f7a"), 1.6 * k, true)
		for q in 3:
			var d := Vector2.from_angle(q * PI / 3.0 + 0.5) * 5.0 * k
			_ink.draw_line(c - d, c + d, Color("#4a5f7a"), 1.5 * k, true)
		return
	_ink.draw_polyline(l, Color(0.24, 0.15, 0.08, 0.62), 4.6 * k, true)
	_ink.draw_polyline(l, Color("#ecd9a4") if not kind in ["pass", "hill"] else Color("#cdb183"), 2.5 * k, true)
	if kind in ["pass", "hill"]:
		for j in range(1, 16, 2):              # у горах дорога — рисками
			_ink.draw_line(l[j], l[j + 1], Color(0.24, 0.15, 0.08, 0.75), 2.6 * k, true)
	if kind == "river":
		_bridge(l[8], (l[9] - l[7]).normalized(), k)


func _bridge(c: Vector2, d: Vector2, k: float) -> void:
	var n := d.orthogonal()
	_ink.draw_line(c - d * 8 * k, c + d * 8 * k, S.INK, 9.0 * k, true)
	_ink.draw_line(c - d * 7 * k, c + d * 7 * k, Color("#d8c08d"), 6.4 * k, true)
	for q in [-4.5, -1.5, 1.5, 4.5]:
		_ink.draw_line(c + d * q * k - n * 3 * k, c + d * q * k + n * 3 * k, Color(S.INK, 0.6), 1.0 * k, true)


func _dots(l: PackedVector2Array, gap: float, r: float, col: Color, from := 0.0) -> void:
	var left := from
	for i in l.size() - 1:
		var d := l[i].distance_to(l[i + 1])
		while left < d:
			_ink.draw_circle(l[i].lerp(l[i + 1], left / d), r, col, true, -1.0, true)
			left += gap
		left -= d


## Кудою піде армія, якщо клацнути.
func _plan(m: Transform2D, k: float) -> void:
	if over == "" or not way.has(over) or way[over].has("full"):
		return
	var l := m * plan(over)
	if l.size() < 2:
		return
	var red: bool = war.owner(over) == 1 - war.s["human"] or not war.known_foe(over, war.s["human"]).is_empty()
	_dots(l, 11.0 * k, 4.2 * k, S.INK, 26.0 * k)
	_dots(l, 11.0 * k, 3.0 * k, S.RED.lightened(0.15) if red else S.GOLD.lightened(0.25), 26.0 * k)


func look_of(t: String) -> int:
	return 3 if t == "milan" else (2 if t in war.d["goal"]["towns"] or int(war.towns[t]["walls"]) >= 8 else (1 if int(war.towns[t]["walls"]) >= 4 or war.owner(t) < 0 else 0))


func _town(t: String, k: float) -> void:
	var c := spot(t)
	var q := look_of(t)
	var w: float = [54.0, 62.0, 74.0, 92.0][q] * k
	if way.has(t) and not way[t].has("full"):
		var red: bool = war.owner(t) == 1 - war.s["human"] or not war.known_foe(t, war.s["human"]).is_empty()
		var col := S.RED.lightened(0.1) if red else S.GOLD.lightened(0.2)
		var r := Vector2(w * 0.52, w * 0.27)
		var ring := PackedVector2Array()
		for i in 41:
			ring.append(c + Vector2(0, w * 0.10) + Vector2.from_angle(i * TAU / 40.0) * r)
		_ink.draw_colored_polygon(ring.slice(0, 40), Color(col, 0.42 if t == over else 0.22))
		_ink.draw_polyline(ring, S.INK, 4.6 * k, true)
		_ink.draw_polyline(ring, col, 2.8 * k, true)
	var town: Dictionary = war.s["towns"][t]
	var clear := war.sees_town(war.s["human"], t)
	_piece(q, c + Vector2(-w * 0.02, -w * 0.10), w, Color(0.80, 0.70, 0.55, 0.62) if not clear else (Color(0.62, 0.55, 0.5) if town["looted"] > 0 else Color.WHITE))
	if war.owner(t) >= 0 and clear:           # чий прапор над вежею
		var top := c + Vector2([-0.09, 0.0, 0.0, -0.13][q], [-0.25, -0.24, -0.30, -0.36][q]) * w
		_ink.draw_line(top + Vector2(0, 7) * k, top - Vector2(0, 13) * k, S.INK, 1.4 * k, true)
		flag(_ink, Rect2(top + Vector2(0, -13) * k, Vector2(13, 8.5) * k), war.d["sides"][war.owner(t)]["flag"])
	if town["siege"] > 0:
		for p in [Vector2(-0.55, 0.12), Vector2(0.5, 0.2)]:
			_piece(TENT, c + p * w, 40 * k)


func _name(t: String, k: float) -> void:
	var c := spot(t)
	var key: bool = t in war.d["goal"]["towns"]
	var w: float = [54.0, 62.0, 74.0, 92.0][look_of(t)] * k
	var h := int((17.0 if key else 13.5) * maxf(k, 0.85))
	var f: Font = _bold if key else _font
	var text: String = war.towns[t].get("gate", war.title(t))
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, h).x
	var y := c.y + w * 0.24
	var o := war.owner(t)
	# стрічка з назвою, край — барва господаря
	var r := Rect2(c.x - tw / 2.0 - 8 * k, y, tw + 16 * k, h * 1.28)
	var col := Color(war.d["sides"][o]["color"]).darkened(0.1) if o >= 0 else Color("#7d745c")
	var n := r.size.y * 0.32
	var band := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x + n, r.get_center().y), r.end, Vector2(r.position.x, r.end.y), Vector2(r.position.x - n, r.get_center().y)])
	_ink.draw_colored_polygon(band, Color(col, 0.93))
	_ink.draw_polyline(band + PackedVector2Array([band[0]]), S.GOLD.lightened(0.25) if key else S.INK, 1.8 * k if key else 1.2 * k, true)
	_ink.draw_string(f, Vector2(r.position.x + 8 * k, y + h * 0.98), text, HORIZONTAL_ALIGNMENT_LEFT, -1, h, S.PAPER)
	var s: Dictionary = war.s["towns"][t]
	if s["siege"] > 0:                       # скільки ще триматись
		var b := Rect2(c.x - 26 * k, r.end.y + 3 * k, 52 * k, 6 * k)
		_ink.draw_rect(b.grow(1.5), S.INK)
		_ink.draw_rect(Rect2(b.position, Vector2(b.size.x * minf(1.0, float(s["siege"]) / war.walls(t)), b.size.y)), S.RED.lightened(0.15))


## Де стоять ноги фігурки. Кілька армій в одному місті — поруч.
func _foot(id: int) -> Vector2:
	var q: Dictionary = _show[id]
	var here: Array = war.at(q["at"]).filter(func(a): return war.sees(war.s["human"], a)).map(func(a): return a["id"])
	var i := here.find(id)
	var side := 0.0 if q["line"].size() > 0 else 34.0 - i * 40.0 + (here.size() - 1) * 12.0
	return lens() * (q["pos"] + Vector2(side, 6.0 if side == 0.0 else 8.0))


## Хто в армії головний: за ним і силует.
func figure_of(a: Dictionary) -> String:
	var sum := {}
	for q in a["squads"]:
		var u: String = war.troop(q)["type"]
		sum[u] = float(sum.get(u, 0.0)) + float(war.troop(q)["power"]) * float(q["part"])
	var best := ""
	for u in sum:
		if best == "" or sum[u] > sum[best]: best = u
	return role(best)


## Який силует показати. Є в ui/cards малюнок саме цього роду — він.
static func role(type: String) -> String:
	if Look.tex("cards/" + type) != null:
		return type
	return {"arquebus": "shot", "gendarmes": "gendarmes", "battery": "gun"}.get(type, "pike")


func _army(id: int, k: float) -> void:
	var a := war.army(id)
	if a.is_empty():
		return
	var p := _foot(id)
	var col := Color(war.d["sides"][a["side"]]["color"])
	var on := id == picked
	var ghost := 0.72 if a["shut"] else 1.0
	k *= 1.12 if on else 1.0
	_oval(p, Vector2(21, 8.5) * k, Color(0.10, 0.06, 0.02, 0.45))
	_oval(p - Vector2(0, 1.5 * k), Vector2(18, 7.4) * k, S.GOLD.lightened(0.2) if on else S.INK)
	_oval(p - Vector2(0, 2.5 * k), Vector2(16, 6.2) * k, col.darkened(0.25))
	# ліс пік за щитом: що більше загонів, то густіший
	var n: int = a["squads"].size()
	for i in n:
		var x := (i - (n - 1) / 2.0) * 5.2
		var top := p + Vector2(x * 1.35, -68.0 - 6.0 * cos(x * 0.16) + 3.0 * ((i * 7) % 3 - 1)) * k
		_ink.draw_line(p + Vector2(x * 0.7, -18) * k, top, Color("#4a2f1a"), 2.0 * k, true)
		_ink.draw_line(top + Vector2(0, 1) * k, top + Vector2(x * 0.03, -5) * k, Color("#e8e8e0"), 1.7 * k, true)
	# щит барви війська, на ньому силует із карток
	var c := p + Vector2(0, -28) * k
	_oval(c, Vector2(15.5, 24.5) * k, S.GOLD.lightened(0.25) if on else S.INK)
	_oval(c, Vector2(13.8, 22.8) * k, col.lightened(0.1) * Color(ghost, ghost, ghost))
	if a["mode"] != "":                      # режим — значком на щиті
		_mode(p + Vector2(19, -10) * k, a["mode"], k)
	_oval(c + Vector2(0, -6) * k, Vector2(10.5, 14.0) * k, Color(1, 1, 1, 0.13))
	var f := Look.figure(Look.tex("cards/" + figure_of(a)))
	if not f.is_empty():
		var t: Texture2D = f["tex"]
		var src := Rect2(t.get_width() * f["c"].x - 124, 0, 248, t.get_height())
		var hh := 44.0 * k
		_ink.draw_texture_rect_region(t, Rect2(c - Vector2(hh * 248 / 472.0, hh) / 2.0, Vector2(hh * 248 / 472.0, hh)), src)
	_flag(p + Vector2(-17, -14) * k, a["side"], k)
	# сила на стрічці
	var text := str(roundi(war.power(a)))
	var w := _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * k)).x
	var r := Rect2(p.x - w / 2.0 - 5 * k, p.y - 9 * k, w + 10 * k, 16 * k)
	_ink.draw_rect(r.grow(1.3 * k), S.GOLD.lightened(0.2) if on else S.INK)
	_ink.draw_rect(r, S.PAPER)
	_ink.draw_string(_bold, Vector2(r.position.x + 5 * k, r.end.y - 3.2 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * k), S.INK)
	if a["side"] == war.s["human"] and a["squads"].any(func(q): return q["owed"] > 0):
		var ask: bool = a["squads"].any(func(q): return q["ask"])
		coin(_ink, p + Vector2(17, -47) * k, 7.5 * k, ask)


func _mode(c: Vector2, m: String, k: float) -> void:
	_ink.draw_circle(c, 9.0 * k, S.INK, true, -1.0, true)
	_ink.draw_circle(c, 7.8 * k, S.PAPER, true, -1.0, true)
	if m == "camp":
		_piece(TENT, c + Vector2(0, -1.5) * k, 21 * k)
	elif m == "march":
		for i in 2:
			_ink.draw_polyline(PackedVector2Array([c + Vector2(-4 + i * 4, -4) * k, c + Vector2(i * 4, 0) * k, c + Vector2(-4 + i * 4, 4) * k]), S.RED, 2.0 * k, true)
	else:                                    # око, що примружилось
		_ink.draw_arc(c + Vector2(0, -3) * k, 6.0 * k, 0.35, PI - 0.35, 12, S.INK, 1.8 * k, true)
		_ink.draw_circle(c + Vector2(0, 1) * k, 1.9 * k, S.RED, true, -1.0, true)


func _oval(c: Vector2, r: Vector2, col: Color) -> void:
	var l := PackedVector2Array()
	for i in 28:
		l.append(c + Vector2.from_angle(i * TAU / 28.0) * r)
	_ink.draw_colored_polygon(l, col)
	l.append(l[0])
	_ink.draw_polyline(l, col, 1.0, true)


## Дукат; червоний — вимагають платні.
static func coin(on: CanvasItem, c: Vector2, r: float, angry := false) -> void:
	on.draw_circle(c, r, S.INK, true, -1.0, true)
	on.draw_circle(c, r * 0.86, S.RED if angry else S.GOLD, true, -1.0, true)
	on.draw_arc(c, r * 0.60, 0, TAU, 20, (S.RED if angry else S.GOLD).lightened(0.45), maxf(1.0, r * 0.14), true)
	on.draw_line(c - Vector2(0, r * 0.34), c + Vector2(0, r * 0.34), S.PAPER, maxf(1.0, r * 0.22), true)


func _flag(p: Vector2, side: int, k: float) -> void:
	_ink.draw_line(p + Vector2(0, 14) * k, p + Vector2(0, -52) * k, S.INK, 2.6 * k, true)
	_ink.draw_circle(p + Vector2(0, -53) * k, 2.4 * k, S.GOLD, true, -1.0, true)
	flag(_ink, Rect2(p + Vector2(-25, -50) * k, Vector2(25, 18) * k), war.d["sides"][side]["flag"])


## Полотнище з легкою хвилею; хрест прямий чи косий.
static func flag(on: CanvasItem, r: Rect2, look: Array) -> void:
	var at := func(u: float, v: float) -> Vector2:
		return r.position + Vector2(u * r.size.x, (v + sin(u * 5.2) * 0.09) * r.size.y)
	var strip := func(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
		var top := PackedVector2Array()
		var low := PackedVector2Array()
		var n := (b - a).orthogonal().normalized() * w
		for i in 9:
			var q := a.lerp(b, i / 8.0)
			var x := (q + n).clamp(Vector2.ZERO, Vector2.ONE)
			var y := (q - n).clamp(Vector2.ZERO, Vector2.ONE)
			top.append(at.call(x.x, x.y))
			low.append(at.call(y.x, y.y))
		low.reverse()
		return top + low
	var cloth: PackedVector2Array = strip.call(Vector2(0, 0.5), Vector2(1, 0.5), 0.5)
	on.draw_colored_polygon(cloth, Color(look[0]))
	if look[2] == "saltire":
		on.draw_colored_polygon(strip.call(Vector2(0.06, 0.06), Vector2(0.94, 0.94), 0.09), Color(look[1]))
		on.draw_colored_polygon(strip.call(Vector2(0.06, 0.94), Vector2(0.94, 0.06), 0.09), Color(look[1]))
	else:
		on.draw_colored_polygon(strip.call(Vector2(0, 0.5), Vector2(1, 0.5), 0.12), Color(look[1]))
		on.draw_colored_polygon(strip.call(Vector2(0.5, 0), Vector2(0.5, 1), 0.09), Color(look[1]))
	on.draw_polyline(cloth + PackedVector2Array([cloth[0]]), S.INK, 1.3, true)
