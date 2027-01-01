class_name CampaignMap
extends Control
## Сама карта: земля (assets/campaign, малює tools/campaign_map.py), дороги, міста, армії. Армії не стрибають, а їдуть дорогою.
## Коліщатко чи щипок — ближче й далі, тягнути — зсунути. Нічого не вирішує: лише показує й каже, де клацнули.

signal pressed(town: String, send: bool)
signal hovered(town: String)

const S := preload("res://scripts/ui/style.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
const Look := preload("res://scripts/ui/skin.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
static var ART := "res://assets/campaign/"      # тека землі: у кожного сценарію своя
static var LAND: Texture2D
static var ZONES: Texture2D
const BIG := ["rym", "neapol", "florentsiia", "venetsiia", "palermo", "messina"]      # великі міста, хай і без грошей у грі
static var PITCH := 4.0                               # на що помножено номер міста в zones.png
static var SCALE := 1.6                               # точок малюнка на точку світу
const PIECES := preload("res://assets/campaign/pieces.png")
static var WORLD := Rect2(-330, -80, 2040, 1000)       # скільки намальовано; інший сценарій каже своє в "land"
static var VIEW := Rect2(10, 24, 1190, 726)           # що видно, коли не наближено
const FIRST := {"art": "", "world": [-330, -80, 2040, 1000], "view": [10, 24, 1190, 726], "tile": [17, 10]}
static var TILE := Vector2i(17, 10)                   # на скільки шматків порізано об'ємну землю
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
static var keep := true          # тести вимикають: налаштувань гравця не чіпають
var pad := Vector4.ZERO          # що закрито панелями: ліво, верх, право, низ
var _land: TextureRect
var relief: CampaignRelief       # об'ємна земля; нема — карта пласка
static var solid := true         # яку карту вибрав гравець (M); пам'ятаємо в налаштуваннях
var _ink: Control
var _life: Control               # вози, птахи, димок над дахами: перемальовується окремо й дешево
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
var _hurt := {}                   # місто → Vector2(облога, вогонь): як видно зараз, росте й гасне поволі
var _go: Tween
var frozen := false              # відкрито вікно: клавіші карти мовчать
var flash := {}                  # місто → [що, скільки ще світити]
var _font: Font = preload("res://scenes/theme.tres").default_font
var _bold := FontVariation.new()


func _init(w: Campaign) -> void:
	war = w
	var l: Dictionary = w.d.get("land", FIRST)
	ART = "res://assets/campaign/" + l["art"]
	LAND = load(ART + "land.webp")
	ZONES = load(ART + "zones.png")
	WORLD = Rect2(l["world"][0], l["world"][1], l["world"][2], l["world"][3])
	VIEW = Rect2(l["view"][0], l["view"][1], l["view"][2], l["view"][3])
	TILE = Vector2i(l["tile"][0], l["tile"][1])
	PITCH = float(l.get("pitch", 4))
	SCALE = float(l.get("scale", 1.6))


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip_contents = true
	_bold.base_font = _font
	_bold.variation_opentype = {2003265652: 650}
	_mid = _rest()
	_land = TextureRect.new()
	_land.texture = LAND
	_land.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_land.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_land.mouse_filter = MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/campaign_land.gdshader")
	m.set_shader_parameter("zones", ZONES)
	m.set_shader_parameter("pitch", PITCH)
	m.set_shader_parameter("WIDE", WORLD.size)
	m.set_shader_parameter("FROM", WORLD.position)
	_land.material = m
	add_child(_land)
	var c := ConfigFile.new()
	if c.load(Gfx.PATH) == OK:
		solid = bool(c.get_value("campaign", "solid", true))
	if "--flat" in OS.get_cmdline_user_args(): solid = false
	_life = Control.new()
	_life.mouse_filter = MOUSE_FILTER_IGNORE
	_life.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_life.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_life.draw.connect(_draw_life)
	add_child(_life)
	_ink = Control.new()
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_ink.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ink.draw.connect(_draw_all)
	add_child(_ink)
	resized.connect(_place)
	_winter = _cold()
	_fall = _dry()
	_shape()
	_mid = _rest()
	refresh()
	if war.free and not war.armies(war.s["human"]).is_empty():      # велика карта відкривається на своїй армії
		_mid = town_at(war.armies(war.s["human"])[0]["at"])
		_zoom = 1.6 * _by()
		_place()


## Перемкнути об'ємну карту на пласку й назад.
func swap() -> void:
	solid = not solid
	if keep:
		var c := ConfigFile.new()
		c.load(Gfx.PATH)
		c.set_value("campaign", "solid", solid)
		c.save(Gfx.PATH)
	_shape()
	if _zoom <= 1.001: _mid = _rest()
	_zoom = minf(_zoom, _nearest())
	refresh()


func _shape() -> void:
	if solid and relief == null:
		relief = CampaignRelief.new()
		add_child(relief)
		move_child(relief, 0)
		relief.season(_winter, _fall)
	elif not solid and relief != null:
		relief.queue_free()
		relief = null
	_land.visible = relief == null
	_life.queue_redraw()
	_hurt.clear()
	_eye.clear()                             # туман переслати новій землі


func _dry() -> float:
	return {9: 0.25, 10: 0.7, 11: 1.0, 12: 0.7, 1: 0.5, 2: 0.4, 3: 0.15}.get(war.month(), 0.0)


func _cold() -> float:
	return {12: 0.85, 1: 1.0, 2: 0.8, 11: 0.25, 3: 0.2}.get(war.month(), 0.0)


## Стан війни змінився: перефарбувати володіння, послати фігурки на нові місця.
func refresh() -> void:
	var dye := PackedColorArray()
	dye.resize(128)
	dye.fill(Color(0, 0, 0, 0))
	var i := 0
	for k in war.towns:
		var o := war.owner(k)
		var pal: int = war.States.friend(war, k)      # союзник — та сама барва, лише блідіша
		dye[i] = Color(war.d["sides"][o]["color"]) if o >= 0 else (Color(war.d["sides"][pal]["color"]).lerp(Color("#b9ab86"), 0.5) if pal >= 0 else Color(0, 0, 0, 0))
		i += 1
	_land.material.set_shader_parameter("owner", dye)
	if relief != null: relief.dress(dye)
	var live := {}
	for a in war.s["armies"]:
		var id: int = a["id"]
		live[id] = true
		if not _show.has(id):
			_show[id] = {"at": a["at"], "line": PackedVector2Array(), "k": 0.0, "pos": town_at(a["at"])}
		elif _show[id]["at"] != a["at"]:
			_show[id]["line"] = _trail(a, _show[id]) if war.free else route(_show[id]["at"], a["at"], _show[id]["pos"])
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
	if relief != null and Engine.get_process_frames() % 2 == 0:
		_life.queue_redraw()
	var stir := _tick > 0.05 and _alive()
	for k in flash.keys():
		flash[k][1] -= dt
		stir = true
		if flash[k][1] <= 0.0: flash.erase(k)
	_see(dt)
	if relief != null:
		_wounds(dt)
		_weather(dt)
		_follow(dt)
	for q in _show.values():
		if q["line"].is_empty():
			continue
		stir = true
		var was: Vector2 = q["pos"]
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
		if relief != null and q.get("see", false):      # пил — через кожні кілька кроків, а не за часом: на повільному комп'ютері той самий
			var n := ceili(was.distance_to(q["pos"]) / 6.0)
			for i in n:
				_dust.append([was.lerp(q["pos"], float(i) / n) + Vector2(randf_range(-4, 4), randf_range(-2, 3)), _t, randf_range(0.7, 1.3)])
	var w := move_toward(_winter, _cold(), dt * 0.6)
	var f := move_toward(_fall, _dry(), dt * 0.6)
	if relief != null and (w != _winter or f != _fall): relief.season(w, f)
	_fall = f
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
	if war.free:
		_see_free(dt)
		return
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
		while l.size() < 96:
			l.append(Vector3.ZERO)
		_land.material.set_shader_parameter("eyes", l)
		if relief != null: relief.eyes(l)


## Вільний рух: коло видно за кожною армією, а не лише за містом.
func _see_free(dt: float) -> void:
	var want := {}
	for q in war.Field.watch(war, war.s["human"]): want[q[2]] = q
	var moved := false
	for k in want:
		var e: Array = _eye.get(k, [want[k][0], want[k][1] if _eye.is_empty() else 0.0])
		var to: Vector2 = want[k][0]
		if k.begins_with("a") and _show.has(int(k.substr(1))) and not war.towns.has(k): to = _show[int(k.substr(1))]["pos"]
		var r := move_toward(e[1], want[k][1], dt * 220.0)
		moved = moved or not _eye.has(k) or r != e[1] or to != e[0]
		_eye[k] = [to, r]
	for k in _eye.keys():
		if not want.has(k):
			moved = true
			_eye[k][1] = move_toward(_eye[k][1], 0.0, dt * 220.0)
			if _eye[k][1] <= 0.0: _eye.erase(k)
	if moved:
		var l := PackedVector3Array()
		for k in _eye: l.append(Vector3(_eye[k][0].x, _eye[k][0].y, _eye[k][1]))
		l.resize(96)
		_land.material.set_shader_parameter("eyes", l)
		if relief != null: relief.eyes(l)


var aim := ""                    # вузол поля під курсором, куди армія може піти

func _nearest_node(p: Vector2) -> String:
	var at := from_screen(p)
	var best := ""
	var top := 30.0
	for k in war.nodes:
		var d := at.distance_to(Vector2(war.nodes[k].x, war.nodes[k].y))
		if d < top and (way.is_empty() or way.has(k)):
			top = d
			best = k
	return best


## Пляма, куди сьогодні дійде вибрана армія: трикутники сітки, а по краю — золота риска.
func _reach_area() -> void:
	if way.is_empty() or picked < 0 or war.army(picked).is_empty():
		return
	var here: String = war.army(picked)["at"]
	var sides := {}
	var at := {}
	for t in war.tris:
		if not t.all(func(k): return k == here or way.has(k)):
			continue
		for k in t:
			if not at.has(k): at[k] = to_screen(town_at(k))
		_ink.draw_colored_polygon(PackedVector2Array([at[t[0]], at[t[1]], at[t[2]]]), Color(S.GOLD.lightened(0.35), 0.30))
		for i in 3:
			var a: String = t[i]
			var b: String = t[(i + 1) % 3]
			var key := a + "|" + b if a < b else b + "|" + a
			sides[key] = int(sides.get(key, 0)) + 1
	for key in sides:
		if sides[key] == 1:
			var a := key.get_slice("|", 0) as String
			var b := key.get_slice("|", 1) as String
			_ink.draw_line(at[a], at[b], Color(S.INK, 0.55), 4.0, true)
			_ink.draw_line(at[a], at[b], S.GOLD.lightened(0.3), 2.2, true)


## Дорога, якою армія щойно пройшла.
func _trail(a: Dictionary, q: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array([q["pos"]])
	var l: Array = a.get("trail", [])
	if l.size() > 1 and l[-1] == a["at"] and l[0] == q["at"]:
		for k in l.slice(1): out.append(town_at(k))
	else:
		out.append(town_at(a["at"]))
	return out


const Air := preload("res://scripts/campaign/campaign_sky.gd")
var _dust: Array = []            # пил за військом: [місце, коли здійнявся, розмір]
var _sky: Array = []             # краї: Vector2(дощ, туман), як видно зараз

## Погода переходить поволі: над краєм темніє або лягає туман.
func _weather(dt: float) -> void:
	var l: Array = war.d["sky"]["lands"]
	var stir := _sky.size() != l.size()
	for i in l.size():
		var o := Air.over(war, i, war.s["turn"])
		var want := Vector2({"rain": 1.0, "showers": 0.35}.get(o, 0.0), 1.0 if o == "fog" else 0.0)
		if _sky.size() <= i:
			_sky.append(want)
		elif _sky[i] != want:
			_sky[i] = _sky[i].move_toward(want, dt * 0.8)
			stir = true
	if stir or relief.dry:
		var out := PackedVector4Array()
		for i in l.size():
			out.append(Vector4(l[i][0], l[i][1], _sky[i].x, _sky[i].y))
		relief.dry = false
		relief.skies(out)


## Своє військо в дорозі не випускаємо з вікна: камера м'яко йде слідом, доки ніхто інший її не веде.
func _follow(dt: float) -> void:
	if _go != null and _go.is_running() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	for id in _show:
		var q: Dictionary = _show[id]
		if q["line"].is_empty() or war.army(id).is_empty() or war.army(id)["side"] != war.s["human"]:
			continue
		var p := to_screen(q["pos"])
		var room := Rect2(Vector2(pad.x, pad.y), Vector2(size.x - pad.x - pad.z, size.y - pad.y - pad.w)).grow(-120.0)
		var want := p.clamp(room.position, room.end)
		if want != p:
			_mid += (from_screen(p) - from_screen(want)) * minf(1.0, dt * 4.0)
			_place()
		return


## Значки погоди над краями: зараз — більший, далі, як кажуть, — менший.
const SIGNS := [Vector2(425, 300), Vector2(800, 178), Vector2(945, 185), Vector2(1010, 590), Vector2(575, 655), Vector2(62, 440)]

## Чутки: прапорець зі знаком питання там, де бачили військо; що давніше, то блідіший.
func _rumors() -> void:
	for q in war.Hunt.heard(war, war.s["human"]):
		var p: Vector2 = to_screen(town_at(q[1]["at"]) if war.towns.has(q[1]["at"]) else Vector2(war.place(q[1]["at"])["x"], war.place(q[1]["at"])["y"]))
		var k := clampf(scale_now(), 0.8, 1.4)
		var dim := clampf(1.0 - 0.13 * (int(war.s["turn"]) - int(q[1]["turn"])), 0.35, 1.0)
		var c := p + Vector2(24, -26) * k
		_ink.draw_circle(c, 13.0 * k, Color(S.INK, dim), true, -1.0, true)
		_ink.draw_circle(c, 11.2 * k, Color(Color(war.d["sides"][q[0]["side"]]["color"]).lightened(0.1), dim), true, -1.0, true)
		_ink.draw_string(_bold, c + Vector2(-12, 6.5) * k, "?", HORIZONTAL_ALIGNMENT_CENTER, 24 * k, int(19 * k), Color(S.PAPER, dim))


func _draw_signs() -> void:
	_rumors()
	if war.free and scale_now() < 0.75:
		return                               # здалеку хмари й туман видно і так
	for i in war.d["sky"]["lands"].size():
		var here: Vector2 = SIGNS[i] if not war.free else _empty(i)
		var c := to_screen(here)
		var now := Air.over(war, i, war.s["turn"])
		var next := Air.omen_over(war, i)
		if now == "clear" and next == "clear":
			continue
		var k := clampf(size_at(here), 0.8, 1.3)
		_sign(c, now, 15.0 * k)
		_ink.draw_polyline(PackedVector2Array([c + Vector2(18, -4) * k, c + Vector2(22, 0) * k, c + Vector2(18, 4) * k]), S.PAPER, 2.0 * k, true)
		_sign(c + Vector2(35, 2) * k, next, 10.5 * k)


var _spare := {}

## Де поставити значок погоди краю, щоб не заступав міста: найпорожніше місце поблизу.
func _empty(i: int) -> Vector2:
	if not _spare.has(i):
		var mid := Vector2(war.d["sky"]["lands"][i][0], war.d["sky"]["lands"][i][1])
		var best := -1.0
		for q in 49:
			var p := mid + Vector2(q % 7 - 3, q / 7 - 3) * 24.0
			var gap := 1e9
			for t in war.towns: gap = minf(gap, p.distance_to(town_at(t) + Vector2(0, -14)))
			if gap > best:
				best = gap
				_spare[i] = p
	return _spare[i]


func _sign(c: Vector2, what: String, r: float) -> void:
	_ink.draw_circle(c, r + 1.8, S.INK, true, -1.0, true)
	_ink.draw_circle(c, r, S.PAPER, true, -1.0, true)
	var u := r / 15.0
	if what == "clear" or what == "showers":
		var q := c + (Vector2(-3, -3.5) * u if what == "showers" else Vector2.ZERO)
		var s := 0.75 if what == "showers" else 1.0
		for i in 8:
			var a := Vector2.from_angle(i * TAU / 8.0)
			_ink.draw_line(q + a * 6.6 * u * s, q + a * 10.0 * u * s, S.GOLD.darkened(0.1), 1.8 * u, true)
		_ink.draw_circle(q, 4.8 * u * s, S.GOLD, true, -1.0, true)
	if what == "rain" or what == "showers":
		var q := c + Vector2(1.0, -2.0) * u
		var col := Color("#4d5a68")
		_ink.draw_circle(q + Vector2(-4.5, 1.0) * u, 3.4 * u, col, true, -1.0, true)
		_ink.draw_circle(q + Vector2(0, -1.6) * u, 4.6 * u, col, true, -1.0, true)
		_ink.draw_circle(q + Vector2(5.0, 1.0) * u, 3.4 * u, col, true, -1.0, true)
		_ink.draw_rect(Rect2(q + Vector2(-4.5, 0) * u, Vector2(9.5, 4.4) * u), col)
		for i in 3:
			_ink.draw_line(q + Vector2(-3.6 + i * 4.0, 6.2) * u, q + Vector2(-5.2 + i * 4.0, 10.2) * u, Color("#33638f"), 1.7 * u, true)
	elif what == "fog":
		for i in 4:
			var w := [6.0, 9.0, 8.0, 5.0][i] as float
			_ink.draw_line(c + Vector2(-w + (i % 2) * 1.5, -6.0 + i * 4.0) * u, c + Vector2(w + (i % 2) * 1.5, -6.0 + i * 4.0) * u, Color("#6d7780"), 2.0 * u, true)


## Дощ навскіс і пил за військом.
func _draw_air() -> void:
	_dust = _dust.filter(func(q): return _t - q[1] < 2.2)
	for q in _dust:
		var life: float = (_t - q[1]) / 2.2
		var k := size_at(q[0])
		var w: float = (16.0 + life * 30.0) * k * q[2]
		var wet: float = _sky[Air.region(war, q[0])].x if not _sky.is_empty() else 0.0
		var col := Color("#f3e6cb").lerp(Color("#ffffff"), _winter).lerp(Color("#6d5c45"), wet)
		piece(_life, PUFF, Rect2(to_screen(q[0]) - Vector2(w, w * 0.8) / 2.0 - Vector2(0, life * 9.0 * k), Vector2(w, w * 0.8)), Color(col, 0.95 * (1.0 - life) * (1.0 - wet * 0.6)))
	if _sky.all(func(q): return q.x < 0.1):
		return
	var n := 260
	for i in n:
		var fall := fposmod(_t * (1.5 + 0.5 * fposmod(i * 0.37, 1.0)) + i * 0.618, 1.0)
		var p := Vector2(fposmod(i * 0.7548 + floorf(_t * 1.5 + i * 0.618) * 0.31, 1.0) * size.x, fposmod(i * 0.5698, 1.0) * (size.y - pad.w) + fall * 70.0)
		var q: Vector2 = _sky[Air.region(war, from_screen(p))]
		if q.x > 0.1:
			_life.draw_line(p, p + Vector2(-3.5, 15.0), Color(0.84, 0.90, 0.97, 0.55 * q.x * sin(fall * PI)), 1.5, true)


## Рани землі: рови ростуть з облогою, згарище темніє, доки міста не відбудують. Тільки те, що видно й на самій карті.
func _wounds(dt: float) -> void:
	var stir := _hurt.is_empty()
	for k in war.towns:
		var t: Dictionary = war.s["towns"][k]
		var want := Vector2(clampf(0.25 + 0.75 * float(t["siege"]) / maxf(1.0, war.walls(k)), 0.0, 1.0) if t["siege"] > 0 else 0.0,
			minf(1.0, 0.55 + 0.2 * int(t["looted"])) if t["looted"] > 0 and war.sees_town(war.s["human"], k) else 0.0)
		var now: Vector2 = _hurt.get(k, want)
		var next := now.move_toward(want, dt * 0.45)
		if next != now: stir = true
		_hurt[k] = next
	if _sites_key != war.s["turn"] * 100 + war.s["sites"].size():
		_sites_key = war.s["turn"] * 100 + war.s["sites"].size()
		stir = true
	if not stir:
		return
	var l := PackedVector4Array()
	var big := PackedFloat32Array()
	for k in _hurt:
		if _hurt[k] != Vector2.ZERO:
			l.append(Vector4(town_at(k).x, town_at(k).y, _hurt[k].x, _hurt[k].y))
			big.append(0.55 if war.small(k) else 0.78)
	var f := PackedVector3Array()
	for q in war.s["sites"]:
		var age := float(war.s["turn"] - q["turn"]) / 24.0
		if age < 1.0:
			f.append(Vector3(town_at(q["at"]).x - 46.0, town_at(q["at"]).y - 4.0, 1.0 - age))
	relief.wounds(l, f, big)


var _sites_key := -1

# ---------- Дороги ----------

func town_at(k: String) -> Vector2:
	return Vector2(war.towns[k]["x"], war.towns[k]["y"]) if war.towns.has(k) else Vector2(war.nodes[k].x, war.nodes[k].y)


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
	if war.free:
		return PackedVector2Array([town_at(a), town_at(b)])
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

## У скільки разів ця карта вища за міланську: «зблизька» має виглядати однаково на обох.
func _by() -> float:
	return maxf(1.0, VIEW.size.y / 726.0) if war.free else 1.0


## Чи видно місто у вікні: на великій карті за його краєм лишається більша частина міст.
func _on(t: String) -> bool:
	return not war.free or Rect2(-170, -120, size.x + 340, size.y + 320).has_point(spot(t))


func scale_now() -> float:
	var room := size - Vector2(pad.x + pad.z, pad.y + pad.w)
	return maxf(0.2, minf(room.x / VIEW.size.x, room.y / VIEW.size.y)) * _zoom * (1.0 if relief == null else 0.98)


func lens() -> Transform2D:
	var k := scale_now()
	var c := Vector2(pad.x + (size.x - pad.x - pad.z) / 2.0, pad.y + (size.y - pad.y - pad.w) / 2.0)
	return Transform2D(0.0, Vector2(k, k), 0.0, c - _mid * k)


## Точка світу на екрані: пласка карта чи об'ємна.
func to_screen(p: Vector2) -> Vector2:
	if relief == null:
		return lens() * p
	var q := relief.to_screen(p)
	return Vector2(q.x, q.y)


func from_screen(p: Vector2) -> Vector2:
	return lens().affine_inverse() * p if relief == null else relief.from_screen(p)


## Масштаб у цьому місці: на об'ємній карті далеке дрібніше.
func scale_at(p: Vector2) -> float:
	return scale_now() if relief == null else relief.to_screen(p).z


## Розмір фігурок і табличок: зблизька ростуть удвічі повільніше за землю, тож між містами з'являється місце.
func size_at(p: Vector2) -> float:
	var k := scale_at(p)
	return k if relief == null or k < 1.2 else 1.2 + (k - 1.2) * 0.4


func trace(l: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in l:
		out.append(to_screen(p))
	return out


func _nearest() -> float:
	return (2.6 if relief == null else 4.6) * maxf(1.0, VIEW.size.y / 726.0)


func _place() -> void:
	if _land == null:
		return
	# не дати краєві намальованого зайти на екран
	var k := scale_now()
	var c := Vector2(pad.x + (size.x - pad.x - pad.z) / 2.0, pad.y + (size.y - pad.y - pad.w) / 2.0)
	for q in 2:
		var lo: float = WORLD.position[q] + c[q] / k
		var hi: float = WORLD.end[q] - (size[q] - c[q]) / k
		if relief != null: hi += 90.0 * _by()         # край світу там сходить у чистий папір
		_mid[q] = clampf(_mid[q], lo, hi) if lo < hi else (lo + hi) / 2.0
	var m := lens()
	_land.position = m * WORLD.position
	_land.size = WORLD.size * k
	_land.material.set_shader_parameter("zoom", k)
	_land.material.set_shader_parameter("winter", _winter)
	if relief != null:
		relief.look(_mid, c, k, (_zoom - 1.0) / (_nearest() - 1.0))
		_life.queue_redraw()
	_ink.queue_redraw()


func zoom_at(p: Vector2, by: float) -> void:
	var was := from_screen(p)
	_zoom = clampf(_zoom * by, 1.0, _nearest())
	_place()
	_mid += was - from_screen(p)
	if _zoom <= 1.001:                       # віддалили до кінця — карта знову вся
		_mid = _rest()
	_place()


## Перелетіти до міста. keep — запам'ятати, звідки, щоб back() вернув.
func fly(k: String, zoom := 1.7) -> void:
	if _home.is_empty():
		_home = [_mid, _zoom]
	_slide(town_at(k) + Vector2(0, -20), maxf(zoom * _by(), _zoom))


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


## Що видно у вікні: чотири кути. На об'ємній карті — трапеція.
func window() -> PackedVector2Array:
	var low := size.y - pad.w
	var out := PackedVector2Array()
	for p in [Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, low), Vector2(0, low)]:
		out.append(from_screen(p))
	return out


func marks() -> Array:
	return _show.keys().filter(func(id): return _show[id].get("see", false) and not war.army(id).is_empty()).map(func(id): return [_show[id]["pos"], war.army(id)["side"]])


func center(to: Vector2, now := false) -> void:
	_home = []
	if now:
		if _go != null: _go.kill()
		_zoom = maxf(_zoom, 1.5 * _by())
		_mid = to
		_place()
	else:
		_slide(to, maxf(1.5 * _by(), _zoom))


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
	_slide(town_at(k), maxf(1.6 * _by(), _zoom))


## Середина всієї карти. Об'ємну зсунуто трохи нижче: інакше Тоскана ховається за дошкою.
func _rest() -> Vector2:
	return VIEW.get_center() + (Vector2.ZERO if relief == null else Vector2(0, 74) * _by())


func whole() -> void:
	_home = []
	_slide(_rest(), 1.0)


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
	return to_screen(town_at(k))


func _hit(p: Vector2) -> String:
	for id in _show:                          # фігурка стоїть вище за місто: спершу вона
		if not _show[id].get("see", false):
			continue
		var f := _foot(id)
		var k := size_at(_show[id]["pos"])
		if Rect2(f + Vector2(-19, -58) * k, Vector2(38, 60) * k).has_point(p):
			return _show[id]["at"]
	for t in war.towns:
		if (spot(t) - p).length() < (15.0 if war.small(t) else 24.0) * size_at(town_at(t)):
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
				_mid += from_screen(ev.position - ev.relative) - from_screen(ev.position)      # земля йде за рукою
				_place()
		var k := _hit(ev.position)
		var spot_k := _nearest_node(ev.position) if war.free and k == "" and not way.is_empty() else ""
		if spot_k != aim:
			aim = spot_k
			_ink.queue_redraw()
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
					var send := not Look.left_up(ev)
					var k := _hit(ev.position)
					pressed.emit(k if k != "" or not war.free or not send else _nearest_node(ev.position), send)


# ---------- Малюнок ----------

func _draw_all() -> void:
	var k := scale_now()
	for r in war.d.get("land", {}).get("regions", REGIONS):
		var here := Vector2(r[1], r[2])
		var q := scale_at(here)
		if relief == null:
			_ink.draw_set_transform(to_screen(here), r[4], Vector2(q, q))
		else:                                  # напис лежить на землі, а не висить перед нею
			_ink.draw_set_transform_matrix(Transform2D(Vector2(q, 0), Vector2(0, q * relief.lie()), to_screen(here)) * Transform2D(r[4], Vector2.ZERO))
		var w := _bold.get_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, r[3]).x
		_ink.draw_string_outline(_bold, Vector2(-w / 2.0, 0), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, r[3], 5, Color(0.13, 0.08, 0.04, 0.55))
		_ink.draw_string(_bold, Vector2(-w / 2.0, 0), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, r[3], Color(0.98, 0.93, 0.80, 0.80))
	_ink.draw_set_transform(Vector2.ZERO)
	_sites()
	var own: Dictionary = war.d.get("land", {})
	for q in own.get("seas", [["Лігурійське море", 610, 700, 21], ["Адріатика", 1330, 420, 18]]):
		_sea_name(to_screen(Vector2(q[1], q[2])), q[0], q[3] * k)
	var boat := Vector2(own.get("ship", [742, 640])[0], own.get("ship", [742, 640])[1])
	_piece(SHIP, to_screen(boat), 50 * size_at(boat))
	if relief == null:
		_piece(ROSE, to_screen(Vector2(own.get("rose", [790, 712])[0], own.get("rose", [790, 712])[1])), 66 * k, Color(1, 1, 1, 0.85))
	for i in war.d["roads"].size():
		_road(i)
	if war.free: _reach_area()
	_plan(k)
	var order: Array = war.towns.keys().filter(_on)
	order.sort_custom(func(a, b): return war.towns[a]["y"] < war.towns[b]["y"])
	for t in order:
		_town(t, size_at(town_at(t)))
	for t in order:
		_smoke(t, size_at(town_at(t)))
	var ids: Array = _show.keys()
	ids.sort_custom(func(a, b): return _show[a]["pos"].y < _show[b]["pos"].y)
	for id in ids:
		if _show[id].get("see", false):
			_army(id, size_at(_show[id]["pos"]))
	_draw_signs()
	order = order.filter(func(t): return war.small(t)) + order.filter(func(t): return not war.small(t))
	if war.free:                             # великих міст назви першими; яким забракло місця — чекають, доки наблизять
		order.sort_custom(func(a, b): return _weight(a) > _weight(b))
	_named.clear()
	for t in order:                          # назви понад усім: місто має читатись, хто б біля нього не стояв
		_name(t, size_at(town_at(t)))
	for t in war.Tale.marks(war, war.s["human"]).filter(_on):      # куди веде завдання: стяг над містом
		var p := spot(t) + Vector2(0, -(wide(t) * 0.62 + 10.0 + 3.0 * sin(_t * 2.4)) * size_at(town_at(t)))
		var u := clampf(size_at(town_at(t)), 0.8, 1.4)
		_ink.draw_colored_polygon(PackedVector2Array([p + Vector2(-9, -16) * u, p + Vector2(9, -16) * u, p + Vector2(9, -5) * u, p, p + Vector2(-9, -5) * u]), S.INK)
		_ink.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -14) * u, p + Vector2(7, -14) * u, p + Vector2(7, -6) * u, p + Vector2(0, -2.5) * u, p + Vector2(-7, -6) * u]), S.GOLD.lightened(0.25))
	for t in flash:
		var q: float = flash[t][1]
		var c := spot(t)
		if flash[t][0] == "fight":
			_piece(SWORDS, c + Vector2(0, -30 * k), (74 + 10 * sin(q * 9.0)) * k, Color(1, 1, 1, minf(1.0, q * 2.0)))
		var wide := fposmod(1.0 - q, 1.0)
		_ink.draw_arc(c, (24 + 44 * wide) * k, 0, TAU, 48, Color(S.RED if flash[t][0] != "fall" else S.GOLD, (1.0 - wide) * minf(1.0, q)), 4.0 * k, true)


## Мирне життя на об'ємній карті: вози на відкритих дорогах, димок над цілими містами, зграї птахів. Лише для ока.
func _draw_life() -> void:
	if relief == null:
		return
	_draw_air()
	var human: int = war.s["human"]
	for i in war.d["roads"].size():
		var r: Dictionary = war.d["roads"][i]
		if war.road_shut(r.get("kind", "")) or war.s["towns"][r["a"]]["siege"] > 0 or war.s["towns"][r["b"]]["siege"] > 0 or not war.sees_town(human, r["a"]) or not war.sees_town(human, r["b"]) or not _on(r["a"]) and not _on(r["b"]):
			continue
		var l := bend(i)
		for n in 1 + i % 2:
			var q := fposmod(_t * 0.011 + i * 0.37 + n * 0.5, 2.0)
			q = clampf((q if q < 1.0 else 2.0 - q) * 1.2 - 0.1, 0.0, 1.0)      # туди й назад, біля брам стоїть
			var j := mini(int(q * 16.0), 15)
			var w := l[j].lerp(l[j + 1], q * 16.0 - j)
			if q > 0.06 and q < 0.94 and relief.high(w) > 0.02:      # берегова дорога подекуди йде затокою
				_wagon(to_screen(w), signf((l[j + 1].x - l[j].x) * (1.0 if fposmod(_t * 0.011 + i * 0.37 + n * 0.5, 2.0) < 1.0 else -1.0)), scale_at(w))
	for t in war.towns:
		var town: Dictionary = war.s["towns"][t]
		if town["looted"] > 0 or town["siege"] > 0 or not war.sees_town(human, t) or not _on(t):
			continue
		var k := size_at(town_at(t)) * (0.6 if war.small(t) else 1.0)
		var c := spot(t)
		for n in 4:
			var life := fposmod(_t * 0.09 + n / 4.0 + float(war.towns[t]["x"]) * 0.1, 1.0)
			var p := c + Vector2(-6 + 11 * (n % 2) + life * 16.0, -16.0 - life * 34.0) * k
			var w := (7.0 + life * 20.0) * k
			piece(_life, PUFF, Rect2(p - Vector2(w, w) / 2.0, Vector2(w, w)), Color(0.93, 0.91, 0.88, 0.34 * sin(life * PI)))
	for t in war.towns:
		if war.s["towns"][t]["siege"] > 0:
			_works(t)
	for q in war.s["sites"]:                 # над свіжим полем кружляє вороння
		if war.s["turn"] - q["turn"] > 2:
			continue
		var at := town_at(q["at"]) + Vector2(-46, -4)
		var k := scale_at(at)
		for b in 5:
			var a := _t * (0.5 + b * 0.05) + b * 1.3
			var p := to_screen(at) + Vector2(cos(a) * (12.0 + b * 2.0), sin(a) * 5.0 - 26.0 - b * 3.0) * k
			var flap := sin(_t * 6.0 + b * 2.0) * 1.3
			_life.draw_polyline(PackedVector2Array([p + Vector2(-2.4, -flap) * k, p, p + Vector2(2.4, -flap) * k]), Color(0.06, 0.05, 0.05, 0.9), maxf(1.0, 0.9 * k), true)
	for n in 4:                              # зграя летить над картою клином, тінь — під нею
		var way_n := fposmod(_t * (13.0 + n * 2.0) + n * 610.0, 1900.0)
		var at := Vector2(-250.0 + way_n, 130.0 + n * 150.0 + sin(way_n * 0.006 + n) * 60.0)
		var k := scale_at(at)
		var c := to_screen(at)
		for b in 7:
			var side := (b + 1) / 2 * (1 if b % 2 == 0 else -1)
			var p := c + Vector2(-absf(side) * 7.0, side * 4.2 - 46.0) * k
			var flap := sin(_t * 9.0 + b * 1.7 + n) * 1.6
			_life.draw_circle(p + Vector2(20, 58) * k, 1.1 * k, Color(0, 0, 0, 0.12))
			_life.draw_polyline(PackedVector2Array([p + Vector2(-2.6, -flap) * k, p, p + Vector2(2.6, -flap) * k]), Color(0.10, 0.09, 0.08, 0.8), maxf(1.0, 0.8 * k), true)


## Облога: намети табору, а як є гармати — дві батареї за турами, що б'ють по мурах.
func _works(t: String) -> void:
	var c := town_at(t)
	var k := size_at(c)
	for i in 5:
		var a := PI * (0.76 + i * 0.09)
		var p := to_screen(c + Vector2.from_angle(a) * (55.0 + 6.0 * (i % 2)) * (0.55 if war.small(t) else 0.78))
		piece(_life, TENT, Rect2(p - Vector2(9, 12) * k, Vector2(18, 18) * k))
	var guns: bool = war.at(t).any(func(a): return a["side"] != war.owner(t) and a["squads"].any(func(q): return war.troop(q)["type"] == "battery"))
	if not guns:
		return
	for i in 2:
		var a := 0.42 if i == 0 else 2.75
		var p := to_screen(c + Vector2.from_angle(a) * 41.0 * (0.55 if war.small(t) else 0.78))
		var to := (spot(t) + Vector2(0, -8) * k - p).normalized()
		for j in 3:
			var g := p + Vector2((j - 1) * 6.0, 0) * k
			_life.draw_line(g, g + to * 5.5 * k, Color("#2c2a28"), 2.0 * k, true)
			_life.draw_circle(g, 1.7 * k, Color("#4a2f1a"), true, -1.0, true)
		for j in 4:                            # тури: плетені кошики із землею
			var g := p + Vector2((j - 1.5) * 6.0, 1.5) * k + to * 2.5 * k
			_life.draw_rect(Rect2(g - Vector2(1.9, 2.4) * k, Vector2(3.8, 4.4) * k), Color("#7d6038"))
			_life.draw_rect(Rect2(g - Vector2(1.9, 2.4) * k, Vector2(3.8, 1.1) * k), Color("#5a4124"))
		var beat := fposmod(_t * 0.28 + i * 0.5 + c.x * 0.01, 1.0)
		var gun := p + Vector2((int(_t * 0.28 + i * 0.5 + c.x * 0.01) % 3 - 1) * 6.0, 0) * k + to * 7.0 * k
		if beat < 0.03:
			_life.draw_circle(gun, 3.4 * k, Color("#ffd58a"), true, -1.0, true)
		if beat < 0.6:
			var w := (6.0 + beat * 34.0) * k
			piece(_life, PUFF, Rect2(gun + to * beat * 16.0 * k + Vector2(beat * 8.0, -beat * 12.0) * k - Vector2(w, w) / 2.0, Vector2(w, w)), Color(0.93, 0.91, 0.87, 0.85 * (1.0 - beat / 0.6)))


func _wagon(p: Vector2, to: float, k: float) -> void:
	if k < 1.1:                              # здалеку — сама цятка
		return
	k = 1.1 + (k - 1.1) * 0.35               # зблизька віз росте повільніше за місто
	var side := 1.0 if to >= 0.0 else -1.0
	var jolt := sin(_t * 8.0 + p.x) * 0.25
	var at := func(x: float, y: float) -> Vector2: return p + Vector2(x * side, y + jolt) * k
	_life.draw_colored_polygon(PackedVector2Array([at.call(-5, 1.4), at.call(8, 1.4), at.call(7, 2.6), at.call(-5, 2.6)]), Color(0, 0, 0, 0.22))
	_life.draw_colored_polygon(PackedVector2Array([at.call(-4.6, -1.0), at.call(-4.2, -4.4), at.call(-2.0, -5.4), at.call(0.6, -4.4), at.call(1.0, -1.0)]), Color("#e6d8b6"))
	_life.draw_line(at.call(-4.8, -0.6), at.call(1.2, -0.6), Color("#4a2f1a"), 1.2 * k, true)
	for x in [-3.2, -0.2]:
		_life.draw_circle(at.call(x, 0.6), 1.3 * k, Color("#33210f"), true, -1.0, true)
	_life.draw_line(at.call(1.2, -0.8), at.call(4.0, -1.4), Color("#4a2f1a"), 0.6 * k, true)
	_life.draw_colored_polygon(PackedVector2Array([at.call(3.4, -2.8), at.call(6.4, -2.9), at.call(7.2, -4.6), at.call(8.2, -4.0), at.call(7.0, -1.4), at.call(6.6, 1.4), at.call(5.9, 1.4), at.call(5.8, -1.0), at.call(4.2, -1.0), at.call(4.1, 1.4), at.call(3.4, 1.4)]), Color("#5b3a22"))


## Де недавно бились: схрещені мечі коло міста, за рік вицвітають.
func _sites() -> void:
	for q in war.s["sites"]:
		var age: int = war.s["turn"] - q["turn"]
		if age < 24:
			_piece(SWORDS, to_screen(town_at(q["at"]) + Vector2(-46, -4)), 26 * size_at(town_at(q["at"])), Color(1, 1, 1, 0.85 * (1.0 - age / 24.0)))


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


func _road(i: int) -> void:
	var kind: String = war.d["roads"][i].get("kind", "")
	if war.free and not _on(war.d["roads"][i]["a"]) and not _on(war.d["roads"][i]["b"]):
		return
	var way_i := bend(i)
	var k := size_at(way_i[8])
	var l := trace(way_i)
	if war.road_shut(kind):                  # перевал під снігом
		_dots(l, 9.0 * k, 2.2 * k, Color(0.25, 0.35, 0.5, 0.8))
		var c := l[8]
		_ink.draw_circle(c, 8.0 * k, Color("#eef1f4"), true, -1.0, true)
		_ink.draw_arc(c, 8.0 * k, 0, TAU, 24, Color("#4a5f7a"), 1.6 * k, true)
		for q in 3:
			var d := Vector2.from_angle(q * PI / 3.0 + 0.5) * 5.0 * k
			_ink.draw_line(c - d, c + d, Color("#4a5f7a"), 1.5 * k, true)
		return
	if relief != null:                       # на об'ємній дорогу вже намальовано на самій землі
		if kind == "river":
			_bridge(l[8], (l[9] - l[7]).normalized(), k)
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
func _plan(k: float) -> void:
	var to := over if over != "" and way.has(over) else aim
	if to == "" or not way.has(to) or way[to].has("full"):
		return
	var l := trace(plan(to))
	if l.size() < 2:
		return
	var red: bool = war.owner(to) == 1 - war.s["human"] or not war.known_foe(to, war.s["human"]).is_empty()
	if war.free: k = clampf(k, 0.8, 1.6)
	if to == aim and to != over:
		_ink.draw_arc(l[-1], 9.0 * k, 0, TAU, 28, S.INK, 4.4 * k, true)
		_ink.draw_arc(l[-1], 9.0 * k, 0, TAU, 28, S.GOLD.lightened(0.25), 2.6 * k, true)
	_dots(l, 11.0 * k, 4.2 * k, S.INK, 26.0 * k)
	_dots(l, 11.0 * k, 3.0 * k, S.RED.lightened(0.15) if red else S.GOLD.lightened(0.25), 26.0 * k)


## Завширшки малюнок міста, у точках світу.
func wide(t: String) -> float:
	return (34.0 if war.open_place(t) else 40.0) if war.small(t) else [54.0, 62.0, 74.0, 92.0][look_of(t)]


func look_of(t: String) -> int:
	if war.small(t):
		return 0 if war.open_place(t) else 1
	return 3 if t == war.d.get("land", {}).get("tall", "milan") else (2 if t in BIG or t in war.d.get("land", {}).get("big", []) or t in war.d["goal"]["towns"] or int(war.towns[t]["walls"]) >= 8 else (1 if int(war.towns[t]["walls"]) >= 4 or war.owner(t) < 0 else 0))


func _town(t: String, k: float) -> void:
	var c := spot(t)
	var q := look_of(t)
	var w := wide(t) * k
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
	if war.owner(t) >= 0 and clear and not (war.open_place(t) and scale_now() < 1.0):           # чий прапор над вежею
		var top := c + Vector2([-0.09, 0.0, 0.0, -0.13][q], [-0.25, -0.24, -0.30, -0.36][q]) * w
		_ink.draw_line(top + Vector2(0, 7) * k, top - Vector2(0, 13) * k, S.INK, 1.4 * k, true)
		flag(_ink, Rect2(top + Vector2(0, -13) * k, Vector2(13, 8.5) * k), war.d["sides"][war.owner(t)]["flag"])
	if town["siege"] > 0 and relief == null:
		for p in [Vector2(-0.55, 0.12), Vector2(0.5, 0.2)]:
			_piece(TENT, c + p * w, 40 * k)


var _named: Array[Rect2] = []      # де вже стоять назви

func _weight(t: String) -> float:
	var q: Dictionary = war.towns[t]
	return (1000.0 if t == over else 0.0) + (500.0 if war.s["towns"][t]["siege"] > 0 else 0.0) + (100.0 if t in war.d["goal"]["towns"] or t in BIG or t in war.d.get("land", {}).get("big", []) else 0.0) \
		+ float(q["gold"]) * 4.0 + float(q["walls"]) - (50.0 if war.small(t) else 0.0) + (int(q["x"]) % 97) * 0.001


func _name(t: String, k: float) -> void:
	var c := spot(t)
	var key: bool = t in war.d["goal"]["towns"]
	var w := wide(t) * k
	var little: bool = war.small(t)
	if little and scale_now() < 1.7 and t != over and not way.has(t) and war.s["towns"][t]["siege"] == 0:
		return                               # здалеку назви застав лише рябіли б
	if relief != null and k > 1.2:           # зблизька табличка росте повільніше за місто
		k = 1.2 + (k - 1.2) * 0.6
	var h := int((17.0 if key else (11.0 if little else 13.5)) * maxf(k, 0.85))
	var f: Font = _bold if key else _font
	var text: String = war.towns[t].get("gate", war.title(t))
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, h).x
	var y := c.y + w * 0.24
	if war.free:
		var room := Rect2(c.x - tw / 2.0 - 12 * k, y, tw + 24 * k, h * 1.28)
		if t != over and _named.any(func(q): return q.intersects(room)):
			return
		_named.append(room)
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
	if war.d.has("feed") and not little and s["siege"] == 0 and war.sees_town(war.s["human"], t):      # ситість краю — смужкою під назвою
		var fat := Rect2(c.x - 20 * k, r.end.y + 2 * k, 40 * k, 3.5 * k)
		var full := int(s.get("store", 1000)) / 1000.0
		_ink.draw_rect(fat.grow(1.0), Color(S.INK, 0.8))
		_ink.draw_rect(Rect2(fat.position, Vector2(fat.size.x * full, fat.size.y)), Color("#9dbb55") if full > 0.45 else (Color("#dca63a") if full > 0.18 else Color("#b8402c")))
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
	return to_screen(q["pos"] + Vector2(side, 6.0 if side == 0.0 else 8.0) * size_at(q["pos"]) / scale_at(q["pos"]))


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
	return {"shot": "shot", "cav": "gendarmes", "gun": "gun"}.get(Bridge.arm(type), "pike")


func _army(id: int, k: float) -> void:
	var a := war.army(id)
	if a.is_empty():
		return
	var p := _foot(id)
	var col := Color(war.d["sides"][a["side"]]["color"])
	var on := id == picked
	var ghost := 0.72 if a["shut"] else 1.0
	k *= 1.12 if on else 1.0
	if not _show[id]["line"].is_empty():     # у дорозі щит погойдується
		p.y -= absf(sin(_t * 9.0 + id)) * 2.2 * k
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
	elif look[2] == "triband":               # низ синій, як і на прапорі в бою
		on.draw_colored_polygon(strip.call(Vector2(0, 0.5), Vector2(1, 0.5), 0.167), Color(look[1]))
		on.draw_colored_polygon(strip.call(Vector2(0, 0.833), Vector2(1, 0.833), 0.167), Color("#2d4a86"))
	else:
		on.draw_colored_polygon(strip.call(Vector2(0, 0.5), Vector2(1, 0.5), 0.12), Color(look[1]))
		on.draw_colored_polygon(strip.call(Vector2(0.5, 0), Vector2(0.5, 1), 0.09), Color(look[1]))
	on.draw_polyline(cloth + PackedVector2Array([cloth[0]]), S.INK, 1.3, true)
