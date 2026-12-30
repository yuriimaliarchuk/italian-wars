class_name ViewLens
extends ViewPart
## Камера: WASD/стрілки — рух, колесо або щипок — наближення (аж до рівня солдата),
## середня кнопка або Q/E — обертати, два пальці на трекпаді — рух, із Shift — обертати.

var cam: Camera3D
var target := Vector2.ZERO
var yaw := 0.0
var pitch := 0.62
var dist := 170.0
var shake := 0.0
var kick := 0.0                 # поштовх від удару: камеру підкидає, і вона вертається, мов на пружині
var _kick_v := 0.0


func build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 48.0
	cam.far = 1500.0
	cam.near = 0.3
	add_child(cam)
	yaw = 0.0 if player_side == 0 else PI
	var c := Vector2.ZERO
	var fs: Array = sim.side_forms(player_side)
	for f in fs:
		c += f.c / fs.size()
	target = c * 0.55
	place_cam()


func place_cam() -> void:
	target = target.clamp(Vector2(-310, -310), Vector2(310, 310))
	dist = clampf(dist, 7.0, 380.0)
	pitch = clampf(pitch, 0.08, 1.5)
	var t3 := to3(target, 1.2)
	var off := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, -pitch) * Vector3(0, 0, dist))
	var p := t3 + off
	p.y = maxf(p.y, ground(Vector2(p.x, p.z)) + 1.6)
	# над хатою камера підіймається понад дах, а не застрягає в ньому
	for h in sim.houses:
		var r: float = float(h["l"]) * (0.8 if h["kind"] == "church" else 0.6)
		var near := 1.0 - smoothstep(r, r + 9.0, Vector2(p.x, p.z).distance_to(h["p"]))
		if near > 0.0:
			p.y = maxf(p.y, ground(h["p"]) + (float(h["h"]) * (2.6 if h["kind"] == "church" else 1.7) + 3.0) * near)
	cam.look_at_from_position(p, t3)
	# здригається плавно, а не стрибає щокадру; зблизька слабше
	var k: float = shake * shake * clampf(dist * 0.012, 0.04, 0.6)
	var w := Time.get_ticks_msec() * 0.001
	cam.h_offset = (sin(w * 31.0) + 0.6 * sin(w * 47.0 + 1.3)) * k * 0.6
	cam.v_offset = (sin(w * 37.0 + 0.7) + 0.6 * sin(w * 53.0)) * k * 0.6 + kick * clampf(dist * 0.02, 0.12, 1.2)


## near — з якої віддалі ще відчутно, power — сила.
func hit(p: Vector2, power: float, near: float) -> void:
	_kick_v -= power * clampf(1.0 - cam.position.distance_to(to3(p)) / near, 0.0, 1.0)


func frame_lens(dt: float) -> void:
	var m := Vector2.ZERO
	if not Input.is_key_pressed(KEY_META) and not Input.is_key_pressed(KEY_CTRL):
		if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): m.y -= 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): m.y += 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): m.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): m.x += 1
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q): turn -= 1.4
	if Input.is_physical_key_pressed(KEY_E): turn += 1.4
	glide(m.limit_length(1.0), turn, dt)
	shake = maxf(0.0, shake - dt * 1.2)
	for i in 2:
		var h := minf(dt, 0.05) * 0.5
		_kick_v += (-190.0 * kick - 15.0 * _kick_v) * h
		kick += _kick_v * h
	place_cam()


var follow = null               # за ким іде камера (End); рушив камеру сам — відпустила
var _cam_v := Vector2.ZERO         # швидкість камери: розганяється й гальмує, а не вмикається
var _turn_v := 0.0
var _zoom := 0.0                # скільки наближення ще не відіграно (логарифм)
var _zoom_at := Vector2.ZERO
var _dt := 0.016                # згладжений час кадру: один довгий кадр не смикає камеру


const HIGH := Vector2(235.0, 320.0)       # з якої віддалі починається вигляд полководця й де він уже повний
var _low := 0.62                # нахил, з яким дивились знизу
var _fly := {}                  # перехід, що триває: to, dist, pitch, up
var _back := [Vector2.ZERO, 170.0, 0.62]


func glide(m: Vector2, turn: float, dt: float) -> void:
	if not _fly.is_empty():
		var q := 1.0 - exp(-clampf(dt, 0.004, 0.05) * 7.0)
		target = target.lerp(_fly["to"], q)
		dist = lerpf(dist, _fly["dist"], q)
		pitch = lerpf(pitch, _fly["pitch"], q)
		if absf(dist - _fly["dist"]) < 1.0 or m != Vector2.ZERO or _zoom != 0.0:
			_fly = {}
	_dt = lerpf(_dt, clampf(dt, 0.004, 0.05), 0.15)
	var k := 1.0 - exp(-_dt * (11.0 if m != Vector2.ZERO else 15.0))
	_cam_v = _cam_v.lerp(m * (18.0 + dist * 0.8), k)
	_turn_v = lerpf(_turn_v, turn, 1.0 - exp(-_dt * 14.0))
	if follow != null:
		if m != Vector2.ZERO or not follow.active():
			follow = null
		else:
			target = target.lerp(follow.c, 1.0 - exp(-_dt * 6.0))
	if _cam_v.length_squared() > 0.0025:
		pan(_cam_v * _dt)
	elif m == Vector2.ZERO:
		_cam_v = Vector2.ZERO
	if absf(_turn_v) > 0.004:
		yaw += _turn_v * _dt
	if absf(_zoom) > 0.0005:
		var part := _zoom * (1.0 - exp(-_dt * 16.0))
		_zoom -= part
		zoom_at(_zoom_at, exp(part))


## Колесо дає сходинки — розтягуємо кожну на кілька кадрів.
func zoom_soft(screen: Vector2, k: float) -> void:
	_zoom = clampf(_zoom + log(k), -0.9, 0.9)
	_zoom_at = screen


func pan(v: Vector2) -> void:
	follow = null
	target += v.rotated(-yaw)


func zoom_at(screen: Vector2, k: float) -> void:
	var w := pick(screen)
	var d0 := dist
	if dist < HIGH.x:
		_low = pitch
	dist = clampf(dist / k, 7.0, 380.0)
	if dist > HIGH.x or d0 > HIGH.x:          # угорі камера сама хилиться просто вниз: поле читається, мов мапа
		pitch = lerpf(_low, 1.28, smoothstep(HIGH.x, HIGH.y, dist))
	if k > 1.0:
		target = target.lerp(w, 1.0 - dist / d0)
		pitch = lerpf(pitch, 0.30 if dist < 30.0 else pitch, 0.12)


## 0 — уся битва згори, ще раз 0 — назад, де були. Летить, а не стрибає.
func general_view() -> void:
	if height() > 0.5 or not _fly.is_empty():
		if _fly.is_empty() or _fly["up"]:
			_fly = {"to": _back[0], "dist": _back[1], "pitch": _back[2], "up": false}
			return
	if height() < 0.5:
		_back = [target, dist, pitch]
	_low = _back[2]
	follow = null
	_fly = {"to": target * 0.25, "dist": 372.0, "pitch": 1.28, "up": true}


## Наскільки ми вже «полководець»: 0 — видно людей, 1 — самі прямокутники (overlay._map).
func height() -> float:
	return smoothstep(HIGH.x + 20.0, HIGH.y, dist)


## Точка землі під курсором.
func pick(screen: Vector2) -> Vector2:
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if d.y > -0.01:
		return target
	var h := 0.0
	var p := Vector3.ZERO
	for i in 5:
		p = o + d * ((h - o.y) / d.y)
		h = ground(Vector2(p.x, p.z).clamp(Vector2(-440, -440), Vector2(440, 440)))
	return Vector2(p.x, p.z)


func on_screen(p: Vector2, up := 0.0) -> Vector2:
	var w := to3(p, up)
	if cam.is_position_behind(w):
		return Vector2(-9999, -9999)
	return cam.unproject_position(w)
