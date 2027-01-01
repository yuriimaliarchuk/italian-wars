extends Control
## Накладка на полі: прапорці над загонами, хто куди йде й кого б'є, рамка вибору, підпис ворожої частини під курсором.
## Прапорець читається здалеку: герб — чиї, табличка — рід військ, крапки — скільки людей, смужка — дух, стрілка — наказ. Білий — тікають.

const Style := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
const MINE := Color("#2f6b2c")
const FOE := Color("#8f1f16")
var view: BattleView
var _spots: Array = []          # [Rect2, загін] — щоб вибирати кліком по прапорцю


var _spot := {}                 # id загону → де зараз стоїть його прапор
var _lift := {}                 # id загону → на скільки точок піднятий, щоб не лізти на сусідній
var _dt := 0.0
var _high := 0.0                # 0 — звичайний вигляд, 1 — вигляд полководця


func _process(d: float) -> void:
	_dt = d
	queue_redraw()
	if view != null and not is_visible_in_tree():
		view.signs.sweep()      # інтерфейс сховано — прапори теж
		view.signs.live = false


## Чий прапорець під курсором.
func banner_at(p: Vector2):
	for q in _spots:
		if q[0].has_point(p):
			return q[1]
	return null


func _last(n: String) -> String:
	var w := n.split(" ")
	return w[-1] if w[-1].length() > 2 or w.size() < 2 else w[-2] + " " + w[-1]


func _draw() -> void:
	_spots = []
	if view == null or view.sim == null:
		return
	_high = view.lens.height()
	if _high > 0.0:
		_map()
	_lines()
	_sways()
	for m in view.hand.marks:
		var s: Vector2 = view.lens.on_screen(m["p"], 0.3)
		draw_arc(s, 8.0 + m["t"] * 26.0, 0, TAU, 28, Color(Style.RED if m["foe"] else Style.PAPER, 1.0 - m["t"] / 0.9), 3.0, true)
	for f in view.hand.selected + view.hand.parts.map(func(b): return b.f):
		for b in f.blocks:
			if b.mark != null and b.n > 0 and b.mark.n > 0 and b.mark.f.active() and view.shown(b.mark.f):
				_arc_line(b.c, b.mark.c, Color(1.0, 0.45, 0.2, 0.75), 2.0, 0.05, true)
	if view.hand.box_from != Vector2.INF and view.hand.box_from.distance_to(view.hand.box_to) > view.hand.DRAG:
		var r := Rect2(view.hand.box_from, Vector2.ZERO).expand(view.hand.box_to)
		draw_rect(r, Color(1, 0.95, 0.7, 0.12))
		draw_rect(r, Color(1, 0.95, 0.7, 0.8), false, 1.5)
	var font := get_theme_font("font", "Label")
	_banners(font)
	for g in view.sim.goals:
		var gs: Vector2 = view.lens.on_screen(Vector2(g["x"], g["y"]) + Vector2(0, float(g["r"])).rotated(-view.lens.yaw), 0.3)
		if gs.x > -5000 and gs.y > 60 and gs.y < size.y - 150:
			var gt := str(g["name"]) + ("  %d%%" % int(float(g["p"]) * 100.0) if float(g["p"]) > 0.01 else "")
			var gw := font.get_string_size(gt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_rect(Rect2(gs - Vector2(gw / 2 + 7, 13), Vector2(gw + 14, 20)), Color(0.08, 0.055, 0.035, 0.7))
			draw_string(font, gs + Vector2(-gw / 2, 2), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE if int(g["now"]) < 0 else (Color("#a5ef9a") if int(g["now"]) == view.player_side else Color("#ff9c8a")))
	_depth_note(font)
	if view.hand.hover != null and view.hand.hover.n > 0:
		# у кого саме влучить наказ
		var h = view.hand.hover
		_note(font, get_local_mouse_position() + Vector2(18, 26), "%s · %s, %d" % [h.f.name, str(view.sim.FORMS["_parts"][h.role]["name"]).to_lower(), h.n] if view.sim.FORMS["_parts"].has(h.role) and h.f.blocks.size() > 1 else "%s, %d" % [h.f.name, h.n], Color(0.29, 0.13, 0.1, 0.92))
		_guess(font, h.f)
	else:
		var f = banner_at(get_local_mouse_position())
		if f != null and get_viewport().gui_get_hovered_control() == null:
			_note(font, get_local_mouse_position() + Vector2(18, 26), "%s, %d · %s" % [f.name, f.men(), f.state_label()], Color(0.08, 0.055, 0.035, 0.88))
			if f.side != view.player_side:
				_guess(font, f)


## Під назвою ворога — чого чекати, якщо кинути на нього вибраних.
func _guess(font: Font, foe) -> void:
	if view.sim.phase.deploying:
		return
	var us: Array = view.hand.selected.duplicate()
	for b in view.hand.parts:
		if not b.f in us: us.append(b.f)
	var g := Forecast.look(view.sim, us, foe)
	if not g.is_empty():
		_note(font, get_local_mouse_position() + Vector2(18, 48), str(g["word"]) + (": " + g["why"] if g["why"] != "" else ""), Color(0.08, 0.055, 0.035, 0.92), g["col"])


## Поки тягнуть лінію: скільки людей у ряд і скільки рядів вийде в кожного загону.
func _depth_note(font: Font) -> void:
	var h: ViewHand = view.hand
	if h.drag_from == Vector2.INF or h.drag_from.distance_to(h.drag_to) <= h.DRAG or h.selected.is_empty():
		return
	for p in h.line_plan(view.lens.pick(h.drag_from), view.lens.pick(h.drag_to), Input.is_key_pressed(KEY_ALT)):
		var q: Vector2i = p[0].grid(p[3])
		var txt := "%d × %d" % [q.x, q.y] if h.selected.size() > 1 else "%d у ряд, %d %s" % [q.x, q.y, "ряд" if q.y % 10 == 1 and q.y % 100 != 11 else ("ряди" if q.y % 10 in [2, 3, 4] and not q.y % 100 in [12, 13, 14] else "рядів")]
		var s: Vector2 = view.lens.on_screen(p[1], 3.0)
		if s.x > -5000:
			_note(font, s - Vector2(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 2.0, 0), txt, Color(0.08, 0.055, 0.035, 0.8))


func _note(font: Font, at: Vector2, txt: String, bg: Color, ink := Style.PAPER) -> void:
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	at.x = minf(at.x, size.x - tw - 14)
	draw_rect(Rect2(at - Vector2(6, 15), Vector2(tw + 12, 21)), bg)
	draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)


# ---------- Хто куди ----------

## Кома перемикає: свої вибрані й ті, що б'ються; усі, кого видно; нічого. Пробіл — показати всіх, доки тримаєш.
func _lines() -> void:
	var top: bool = _high > 0.5          # згори — накази всіх своїх, грубими стрілками
	var all: bool = Gfx.lines == 1 or view.hand.show_all() or top
	if Gfx.lines == 2 and not top and not view.hand.show_all():
		return
	var n := {}
	for f in view.sim.forms:
		if not f.active() or f.is_gen and not f in view.hand.selected or not view.shown(f):
			continue
		var mine: bool = f.side == view.player_side
		var sel: bool = f in view.hand.selected
		if not mine and (not all or top and Gfx.lines != 1 and not view.hand.show_all()):
			continue
		var foe = f.target if f.order == "attack" else null
		if Gfx.full and mine and (sel or all) and not top:
			pass             # шлях своїх лежить стрічкою на траві (battle_ground.show_ways)
		elif f.order == "move" and (sel or all and mine):
			var pts: Array = [f.c] + f.route + [f.dest]
			for w in f.path:
				pts.append(w[0])
			for i in pts.size() - 1:
				_arc_line(pts[i], pts[i + 1], Color(1.0, 0.93, 0.62, (0.45 if all else 0.12 + 0.45 * view.hand.fresh) + 0.45 * _high), 1.6 + 2.0 * _high, 0.0, false)
		elif foe != null and foe.active() and view.shown(foe) and not f.engaged:
			# кілька загонів б'ють одного — лінії розходяться віялом
			var k: int = n.get(foe, 0)
			n[foe] = k + 1
			var to: Vector2 = foe.c if f.tpart == null else f.tpart.c
			var col := Color(1.0, 0.62, 0.20) if mine else Color(0.95, 0.22, 0.14)
			_arc_line(f.c, to, Color(col, (0.5 if sel else 0.22) + 0.4 * _high), (1.8 if sel else 1.2) + 2.0 * _high, 0.03 + 0.03 * k, not f.close_in or not f.moved > 0.0)
		# хто в кого стріляє — лише коли гравець сам попросив показати все: постріли й так видно
		if all and (not top or view.hand.show_all()):
			for b in f.blocks:
				if b.is_shooter() and b.n > 0 and view.sim.t - b.last_fire < 5.0 and b.target != null and b.target.n > 0 and view.shown(b.target.f):
					_arc_line(b.c, b.target.c, Color(1.0, 0.95, 0.75, 0.5) if mine else Color(1.0, 0.45, 0.35, 0.5), 1.2, 0.04, true)


func _arc_line(a: Vector2, z: Vector2, col: Color, w: float, bend: float, dash: bool) -> void:
	var l := a.distance_to(z)
	if l < 4.0:
		return
	var pts := PackedVector2Array()
	var m := 18
	for i in m + 1:
		var u := float(i) / m
		var s: Vector2 = view.lens.on_screen(a.lerp(z, u), 0.6 + l * bend * 4.0 * u * (1.0 - u))
		if s.x < -5000:
			return
		pts.append(s)
	for i in m:
		if not dash or i % 2 == 0:
			draw_line(pts[i], pts[i + 1], col, w, true)
	var d := (pts[m] - pts[m - 1]).normalized()
	if d != Vector2.ZERO:
		draw_colored_polygon(PackedVector2Array([pts[m] + d * 5.0, pts[m] - d * 6.0 + d.orthogonal() * 5.0, pts[m] - d * 6.0 - d.orthogonal() * 5.0]), col)


## Де зійшлась наша піхота: кутики показують, у який бік сунеться сутичка. Зелені — тиснемо ми, червоні — нас.
## Один, два чи три — наскільки дужче. Стоять рівно — нічого.
var _sway := {}

func _sways() -> void:
	if Gfx.lines == 2 and not view.hand.show_all():
		return
	var best := {}
	for ct in view.sim.contacts:
		var a = ct[0] if ct[0].f.side == view.player_side else ct[1]
		var b = ct[1] if a == ct[0] else ct[0]
		if a.n == 0 or b.n == 0 or a.f.is_cav() or b.f.is_cav() or not view.shown(b.f):
			continue
		var k := Vector2i(a.f.id, b.f.id)
		var w: int = mini(a.n, b.n)
		if not best.has(k) or w > best[k][0]:
			best[k] = [w, a, b]
	for k in best:
		var a = best[k][1]
		var b = best[k][2]
		var v: float = lerpf(_sway.get(k, 0.0), view.sim.combat.sway(a, b), 0.03)      # не блимає: показує те, що тримається
		_sway[k] = v
		if absf(v) < 0.2:
			continue
		var d: Vector2 = (b.c - a.c).normalized()
		var p: Vector2 = a.c + d * (absf(d.dot(a.face)) * a.hd + absf(d.cross(a.face)) * a.hw + 1.0)
		var col := Color(0.55, 0.95, 0.45, 0.9) if v > 0.0 else Color(1.0, 0.42, 0.32, 0.95)
		var go := d * signf(v)
		var n := 1 if absf(v) < 0.45 else (2 if absf(v) < 0.75 else 3)
		for i in n:
			var tip: Vector2 = p + go * ((i - (n - 1) / 2.0) * 2.2 + 1.0)
			var s := PackedVector2Array()
			for q in [tip - go * 1.8 + go.orthogonal() * 2.6, tip, tip - go * 1.8 - go.orthogonal() * 2.6]:
				s.append(view.lens.on_screen(q, 2.6))
			if s[0].x > -5000 and s[1].x > -5000 and s[2].x > -5000:
				draw_polyline(s, Color(0.05, 0.04, 0.03, 0.6), 6.0, true)
				draw_polyline(s, col, 3.0, true)
	for k in _sway.keys():
		if not best.has(k):
			_sway.erase(k)


# ---------- Вигляд полководця ----------

## З найвищої камери людей не видно, тож кожна частина — прямокутник, як на старих схемах битв: суцільний — піки й зброя
## ближнього бою, зі світлою серединою — стрільці, навскоси поділений — кіннота, з ядром — гармати. Товстий край — фронт.
func _map() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.80, 0.70, 0.50, 0.20 * _high))          # поле блідне, мов папір
	for f in view.sim.forms:
		if not f.active() or f.men() == 0 or not view.shown(f):
			continue
		var on: bool = f in view.hand.selected
		var dye: Color = view.units.side_color(f.side).lerp(Color("#d8c9a4"), 0.12)
		for b in f.blocks:
			if b.n == 0:
				continue
			var r: Vector2 = b.face.orthogonal()
			var hw: float = maxf(b.hw, 3.0) + 0.8
			var hd: float = maxf(b.hd, 2.6) + 0.8
			var q := PackedVector2Array()
			for k: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				q.append(view.lens.on_screen(b.c + r * hw * k.x + b.face * hd * k.y, 0.5))
			if q[0].x < -5000 or q[1].x < -5000 or q[2].x < -5000 or q[3].x < -5000 or absf((q[1] - q[0]).cross(q[2] - q[0])) < 6.0:
				continue
			var a := 0.92 * _high
			draw_colored_polygon(q, Color(dye, a))
			var pale := Color(0.93, 0.87, 0.72, a)
			var mid := (q[0] + q[2]) / 2.0
			if b.role in ["shot", "musket"]:
				var inn := PackedVector2Array()
				for p in q: inn.append(mid + (p - mid) * 0.52)
				draw_colored_polygon(inn, pale)
			elif b.role == "cav":
				draw_line(q[0], q[2], pale, 1.8, true)
			elif b.is_single() or b.role in ["gun", "lightgun"]:
				draw_circle(mid, clampf(q[0].distance_to(q[1]) * 0.2, 2.0, 5.0), pale)
			var rim := Color(Style.GOLD if on else Style.INK, _high)
			for i in 4:
				draw_line(q[i], q[(i + 1) % 4], rim, (2.6 if on else 1.3) + (1.6 if i == 0 else 0.0), true)


# ---------- Прапорці ----------

## Повна картинка: велике полотнище у світі (battle_signs.gd), під ним табличка. Проста: малий вимпел, намальований тут.
func _banners(font: Font) -> void:
	if not Gfx.full:
		_pennants(font)
		return
	var list: Array = []
	for f in view.sim.forms:
		var runs: bool = f.routed and not f.gone and not f.merged and f.men() > 5
		if not (f.active() or runs) or f.men() == 0 or not view.shown(f):
			continue
		var c := _glide(f)
		var foot: Vector2 = view.lens.on_screen(c, 0.4)
		var top: Vector2 = view.lens.on_screen(c, 9.0)
		if foot.x < -5000 or top.x < -5000 or foot.x < 0 or foot.x > size.x or foot.y < 40 or top.y > size.y - 130:
			continue
		var d: float = view.lens.cam.position.distance_to(view.relief.to3(c))
		# здалеку менший, та не дрібний; зблизька не затуляє поля
		var h := clampf(4600.0 / maxf(1.0, d), 22.0, 50.0) * (0.8 if f.parent != null or runs else 1.0) * (1.12 if f in view.hand.selected else 1.0)
		# зблизька над загоном видно його справжній прапор: великий згортається, лишається сама табличка
		var open := 1.0 if runs else smoothstep(view.signs.NEAR, view.signs.FAR, d)
		var lift := maxf(18.0, foot.y - top.y)      # згори прапор стояв би просто на людях
		var r := Rect2(Vector2(foot.x, foot.y - lift - h * open), Vector2(h * 1.5, h) * open)
		r.position.y = maxf(r.position.y, 48.0)
		list.append([foot, f, d, r, h / 34.0, runs])
	list.sort_custom(func(a, b): return a[2] < b[2])
	var used: Array = []
	for q in list:
		var r: Rect2 = q[3]
		var k: float = q[4]
		var w := maxf(r.size.x, 52.0 * k)          # згорнутий прапор — сама табличка, а місце їй теж треба
		for i in 5:
			var hit := false
			for u in used:
				if u.intersects(Rect2(r.position + Vector2(3, 0), Vector2(w - 6.0, r.size.y + 17.0 * k))):
					r.position.y = u.position.y - r.size.y - 14.0 * k
					hit = true
			if not hit:
				break
		used.append(Rect2(r.position, Vector2(w, r.size.y + 17.0 * k)))
		# розступаються плавно, а не перескакують одне через одного
		var up: float = r.position.y - (q[3] as Rect2).position.y
		var was: float = _lift.get(q[1].id, up)
		_lift[q[1].id] = lerpf(was, up, 1.0 - exp(-9.0 * _dt))
		r.position.y += _lift[q[1].id] - up
		q[3] = r
	for i in range(list.size() - 1, -1, -1):
		var q: Array = list[i]
		var f = q[1]
		var r: Rect2 = q[3]
		if r.position.y < 30.0:
			continue
		var on: bool = f in view.hand.selected
		var team := MINE if f.side == view.player_side else FOE
		var blink: bool = f.shaky and int(Time.get_ticks_msec() / 260) % 2 == 0
		var edge := Style.GOLD if on or f.is_gen else team
		if r.size.y > 3.0:
			view.signs.put(f, r, q[0], Color.WHITE if blink else edge, 0.085 if on or blink else 0.05, q[5], 0.75 if q[5] else 1.0)
		if not q[5]:
			_plate(font, r, f, q[4], team, on)
			_spots.append([Rect2(r.position, Vector2(maxf(r.size.x, 62.0 * q[4]), r.size.y)).grow_individual(4, 3, 4, 15 * q[4]), f])
	_spots.reverse()          # під курсором — ближчий
	view.signs.live = true
	view.signs.sweep()


## Де стоїть прапор: бій рахується десять разів на секунду, а кадрів більше, тож місце доганяє загін плавно.
func _glide(f) -> Vector2:
	var to: Vector2 = f.blocks[0].c
	var at: Vector2 = _spot.get(f.id, to)
	at = to if at.distance_to(to) > 30.0 else at.lerp(to, 1.0 - exp(-10.0 * _dt))
	_spot[f.id] = at
	return at


## Табличка під полотнищем: рід військ, сила крапками, смужка духу, наказ.
func _plate(font: Font, r: Rect2, f, k: float, team: Color, on: bool) -> void:
	k = clampf(k * 1.3, 0.95, 1.5)          # дух має читатись здалеку (варіант B, 29.12.2026)
	var p := Rect2(r.position.x + 2, r.end.y + 2.0 + r.size.y * 0.05, 50 * k, 13 * k)
	draw_rect(p.grow(1.2), Style.GOLD if on else Color(0.05, 0.035, 0.02, 0.85))
	draw_rect(p, team.darkened(0.25))
	var o := Vector2(p.position.x + 7 * k, p.get_center().y)
	draw_circle(o, 6.6 * k, Style.PAPER)
	_role(o, f, k * 0.82)
	var x := p.position.x + 17 * k
	var share := clampf(float(f.men()) / maxf(1.0, f.n0), 0.0, 1.0)
	for i in 6:
		draw_circle(Vector2(x + i * 3.6 * k, p.position.y + 3.6 * k), 1.5 * k, Style.PAPER if share * 6.0 > i + 0.15 else Color(Style.PAPER, 0.25))
	var v: float = f.resolve_share() if Gfx.simple else f.spirit_share()
	draw_rect(Rect2(x - 1.4 * k, p.position.y + 7.0 * k, 21 * k, 4.6 * k), Color(0.05, 0.035, 0.02, 0.8))
	var w: float = view.hurt.trail(f)        # щойно втрачений дух ще світиться: видно, кого б'ють просто зараз
	if w > v:
		draw_rect(Rect2(x - 1.4 * k, p.position.y + 7.0 * k, 21 * k * w, 4.6 * k), Style.LOST)
	draw_rect(Rect2(x - 1.4 * k, p.position.y + 7.0 * k, 21 * k * v, 4.6 * k), Style.bar_color(v).lightened(0.15))
	_order(Vector2(p.end.x - 6 * k, p.get_center().y), f, k * 0.82, team)
	var br := braced(f)
	if br > 0.05:
		_brace(Vector2(p.position.x - 9 * k, p.get_center().y), br, k)
	var gr: int = view.hand.squad_of(f)
	if gr > 0:         # номер групи — його клавіша
		var g := Vector2(p.end.x + 8 * k, p.get_center().y)
		draw_circle(g, 6.8 * k, Style.INK)
		draw_string(font, g + Vector2(-6 * k, 4.2 * k), str(gr), HORIZONTAL_ALIGNMENT_CENTER, 12 * k, int(11 * k), Style.GOLD)
	if f.is_gen:
		var txt := "★ " + _last(f.name)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_rect(Rect2(p.position.x, p.end.y + 2, tw + 8, 14), Color(0.08, 0.055, 0.035, 0.72))
		draw_string(font, Vector2(p.position.x + 4, p.end.y + 13), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.PAPER if f.side == view.player_side else Color("#ffb8a4"))


## Наскільки піки вже вперлись проти кінноти: 0 — ні, 1 — готові. Те саме число, від якого залежить, чи спиниться кінь.
static func braced(f) -> float:
	var v := 0.0
	for b in f.blocks:
		if b.role == "pike" and b.n > 0:
			v = maxf(v, b.brace)
	return v


## Значок «уперлись»: три піки навскоси від землі. Поки стають — блідий і росте, готові — золотий.
func _brace(o: Vector2, v: float, k: float) -> void:
	var done: bool = v > 0.85
	k *= 1.25
	o.x -= 2.0 * k
	draw_circle(o, 7.8 * k, Style.GOLD if done else Style.INK)
	draw_circle(o, 6.7 * k, Color("#27401d") if done else Color("#3a342b"))
	var col := Color("#fff3c9") if done else Color(Style.PAPER, 0.7)
	for i in 2:
		var a := o + Vector2(-4.6 + i * 4.2, 3.0) * k
		var z := a + Vector2(4.4, -6.2) * k * (0.35 + 0.65 * v)
		draw_line(a, z, col, 1.7 * k, true)
	draw_line(o + Vector2(-5.2, 3.6) * k, o + Vector2(4.8, 3.6) * k, col, 1.4 * k, true)


func _pennants(font: Font) -> void:
	var list: Array = []
	for f in view.sim.forms:
		if not f.active() or f.men() == 0 or not view.shown(f):
			continue
		var s: Vector2 = view.lens.on_screen(_glide(f), 9.5)
		if s.x < -5000 or s.x < -30 or s.x > size.x + 30 or s.y < 40 or s.y > size.y - 130:
			continue
		list.append([s, f, view.lens.cam.position.distance_to(view.relief.to3(f.c))])
	# ближчі стоять на місці, дальші підіймаються, щоб не ховатись одне за одним
	list.sort_custom(func(a, b): return a[2] < b[2])
	var used: Array = []
	for q in list:
		var f = q[1]
		var k := clampf(1.18 - float(q[2]) * 0.0014, 0.72, 1.0) * (1.0 if f.parent == null else 0.78) * (1.15 if f in view.hand.selected else 1.0)
		var sz := Vector2(26, 34) * k
		var r := Rect2(q[0] - Vector2(sz.x / 2.0, sz.y), sz)
		for i in 6:
			var hit := false
			for u in used:
				if u.intersects(r.grow(1.0)):
					r.position.y = u.position.y - sz.y - 17.0 * k
					hit = true
			if not hit:
				break
		used.append(r.grow_individual(0, 15 * k, 0, 8 * k))
		q.append(r)
		q.append(k)
	for i in range(list.size() - 1, -1, -1):
		var q: Array = list[i]
		_banner(font, q[3], q[1], q[4], q[0])
	for q in list:
		_spots.append([(q[3] as Rect2).grow_individual(3, 16 * q[4], 3, 8 * q[4]), q[1]])


func _banner(font: Font, r: Rect2, f, k: float, foot: Vector2) -> void:
	var mine: bool = f.side == view.player_side
	var on: bool = f in view.hand.selected
	var team := MINE if mine else FOE
	var blink: bool = f.shaky and int(Time.get_ticks_msec() / 260) % 2 == 0
	var look: Array = f.def["flag"]
	var cloth := Color.WHITE if blink else Color(look[0])
	var mark := Color("#c9c0ae") if blink else Color(look[1])
	var c := r.get_center()
	# тичка донизу
	draw_line(Vector2(c.x, r.end.y - 4), foot + Vector2(0, 9), Color(Style.INK, 0.55), 1.4, true)
	# полотнище з роздвоєним хвостом
	var tail := r.size.y * 0.20
	var shape := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(c.x, r.end.y - tail), Vector2(r.position.x, r.end.y)])
	var back := PackedVector2Array()
	var g := 2.6 if on else 1.8
	for p in shape:
		back.append(p + Vector2(signf(p.x - c.x) * g, g if p.y > c.y else -g))
	draw_colored_polygon(back, Style.GOLD if on else (team if not f.is_gen else Style.GOLD.darkened(0.15)))
	draw_colored_polygon(shape, cloth)
	# хрест: прямий, косий або швейцарський
	var h := Rect2(r.position, Vector2(r.size.x, r.size.y - tail))
	var w := 4.2 * k
	match str(look[2]):
		"saltire":
			draw_line(h.position + Vector2(1, 1), h.end - Vector2(1, 1), mark, w * 0.8, true)
			draw_line(Vector2(h.end.x - 1, h.position.y + 1), Vector2(h.position.x + 1, h.end.y - 1), mark, w * 0.8, true)
		"triband":
			draw_rect(Rect2(h.position + Vector2(0, h.size.y / 3.0), Vector2(h.size.x, h.size.y / 3.0)), mark)
			draw_rect(Rect2(h.position + Vector2(0, h.size.y / 1.5), Vector2(h.size.x, h.size.y / 3.0)), Color("#2d4a86"))
		"swiss":
			var m := h.get_center()
			draw_rect(Rect2(m - Vector2(w * 0.6, h.size.y * 0.32), Vector2(w * 1.2, h.size.y * 0.64)), mark)
			draw_rect(Rect2(m - Vector2(h.size.y * 0.32, w * 0.6), Vector2(h.size.y * 0.64, w * 1.2)), mark)
		_:
			draw_rect(Rect2(h.get_center().x - w / 2, h.position.y, w, h.size.y), mark)
			draw_rect(Rect2(h.position.x, h.get_center().y - w / 2, h.size.x, w), mark)
	# рід військ — кружальце над полотнищем
	var o := Vector2(c.x, r.position.y - 6.5 * k)
	draw_circle(o, 9.0 * k, Style.GOLD if on else team)
	draw_circle(o, 7.6 * k, Style.PAPER)
	_role(o, f, k)
	# наказ — праворуч
	_order(Vector2(r.end.x + 9 * k, r.position.y + 6 * k), f, k, team)
	# сила: шість крапок, і смужка духу
	var share := clampf(float(f.men()) / maxf(1.0, f.n0), 0.0, 1.0)
	var y := r.end.y + 4.5 * k
	draw_rect(Rect2(c.x - 15 * k, y - 3 * k, 30 * k, 9.5 * k), Color(0.08, 0.055, 0.035, 0.72))
	for i in 6:
		draw_circle(Vector2(c.x + (i - 2.5) * 4.6 * k, y), 1.6 * k, Style.PAPER if share * 6.0 > i + 0.15 else Color(Style.PAPER, 0.22))
	var v: float = f.resolve_share() if Gfx.simple else f.spirit_share()
	draw_rect(Rect2(c.x - 13 * k, y + 3 * k, 26 * k * v, 2.4 * k), Style.bar_color(v).lightened(0.15))
	# підпис лише в полководця: число й назва решти — на картці внизу й під курсором
	if f.is_gen:
		var txt := "★ " + _last(f.name)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_rect(Rect2(c.x - tw / 2 - 4, y + 8 * k, tw + 8, 14), Color(0.08, 0.055, 0.035, 0.72))
		draw_string(font, Vector2(c.x - tw / 2, y + 8 * k + 11), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.PAPER if mine else Color("#ffb8a4"))


## Значок роду військ: навскісні піки, аркебуза, меч, алебарда, кінська голова, гармата, корона.
func _role(o: Vector2, f, k: float) -> void:
	var ink := Style.INK
	var own := Look.tex("icons/role_" + ("general" if f.is_gen else ("gun" if f.is_guns() else ("cav" if f.is_cav() else (f.core_role() if f.core_role() != "" else "shot")))))
	if own != null:
		draw_texture_rect(own, Look.fit(own, Rect2(o - Vector2(6, 6) * k, Vector2(12, 12) * k)), false)
		return
	if f.is_gen:
		draw_colored_polygon(_pts(o, k, [-5, 3.5, -5, -3, -2.4, 0, 0, -4.5, 2.4, 0, 5, -3, 5, 3.5]), Style.GOLD.darkened(0.25))
		return
	if f.is_guns():
		draw_line(o + Vector2(-5, -2) * k, o + Vector2(4, 0.5) * k, ink, 3.0 * k, true)
		draw_arc(o + Vector2(1.5, 2) * k, 2.6 * k, 0, TAU, 14, ink, 1.3 * k, true)
		return
	if f.is_cav():
		draw_colored_polygon(_pts(o, k, [-3.6, 5, -3.4, -1, -0.6, -5, 0.4, -5.6, 1.0, -4, 4.8, 0.2, 3.8, 2.2, 0.8, 1.2, 1.8, 5]), ink)
		return
	match f.core_role():
		"pike":
			for x in [-3.0, 0.0, 3.0]:
				draw_line(o + Vector2(x - 1.6, 5) * k, o + Vector2(x + 1.4, -5) * k, ink, 1.3 * k, true)
				draw_circle(o + Vector2(x + 1.5, -5) * k, 1.1 * k, ink)
		"sword":
			draw_line(o + Vector2(0, 5.5) * k, o + Vector2(0, -5.5) * k, ink, 1.8 * k, true)
			draw_line(o + Vector2(-3, 2) * k, o + Vector2(3, 2) * k, ink, 1.6 * k, true)
		"halberd":
			draw_line(o + Vector2(0, 6) * k, o + Vector2(0, -6) * k, ink, 1.4 * k, true)
			draw_colored_polygon(_pts(o, k, [0.4, -4, 4.4, -4.6, 4.4, 0.4, 0.4, -0.6]), ink)
		_:
			draw_line(o + Vector2(-5.5, 2.6) * k, o + Vector2(5.5, -2.6) * k, ink, 1.7 * k, true)
			draw_line(o + Vector2(-5.5, 2.6) * k, o + Vector2(-2.6, 3.2) * k, ink, 3.0 * k, true)


## Що робить: іде (стрілка в той бік), б'ється, стріляє, стоїть на місці, відходить.
func _order(o: Vector2, f, k: float, team: Color) -> void:
	var col := team.lightened(0.35)
	var dir := Vector2.ZERO
	if f.engaged:
		for s in [-1.0, 1.0]:
			draw_line(o + Vector2(-4 * s, 4) * k, o + Vector2(4 * s, -4) * k, Style.INK, 3.6 * k, true)
			draw_line(o + Vector2(-4 * s, 4) * k, o + Vector2(4 * s, -4) * k, Color("#ffd98a"), 1.8 * k, true)
		return
	if f.order in ["move", "give"] or f.evading:
		dir = (f.dest - f.c) if f.order == "move" else -f.face
	elif f.order == "attack" and f.target != null and f.moved > 0.2:
		dir = f.target.c - f.c
	if dir != Vector2.ZERO:
		var a: Vector2 = view.lens.on_screen(f.c, 0.0)
		var z: Vector2 = view.lens.on_screen(f.c + dir.normalized() * 6.0, 0.0)
		var d := (z - a).normalized() if a.x > -5000 and z.x > -5000 else Vector2.UP
		var n := d.orthogonal()
		var n2 := 2 if f.run else 1
		for i in n2:
			var q := o - d * (i * 4.5 * k)
			var tri := PackedVector2Array([q + d * 6.0 * k, q - d * 3.0 * k + n * 4.4 * k, q - d * 3.0 * k - n * 4.4 * k])
			draw_colored_polygon(tri, col)
			tri.append(tri[0])
			draw_polyline(tri, Style.INK, 1.0, true)
		return
	for b in f.blocks:
		if (b.is_shooter() or b.pistol) and b.n > 0 and view.sim.t - b.last_fire < 4.0:
			for i in 6:
				var d2 := Vector2.from_angle(i * TAU / 6.0)
				draw_line(o + d2 * 1.5 * k, o + d2 * 5.0 * k, Color("#ffcf5a"), 1.8 * k, true)
			return
	if f.order == "hold":
		draw_colored_polygon(_pts(o, k, [-3.6, -4, 3.6, -4, 3.6, 0.6, 0, 4.6, -3.6, 0.6]), col)
		var ps := _pts(o, k, [-3.6, -4, 3.6, -4, 3.6, 0.6, 0, 4.6, -3.6, 0.6, -3.6, -4])
		draw_polyline(ps, Style.INK, 1.0, true)


func _pts(o: Vector2, k: float, a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(o + Vector2(a[i], a[i + 1]) * k)
	return out
