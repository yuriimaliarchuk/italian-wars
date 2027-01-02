class_name ViewUnits
extends ViewPart
## Бійці, піки, тіні, корогви, гармати, полеглі, дим. Кожна частина формації — свій MultiMesh.

const Gfx := preload("res://scripts/view/gfx.gd")
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
const UNITS := preload("res://assets/battle/units.png")
const RIDERS := preload("res://assets/battle/riders.png")
const CORPSES := preload("res://assets/battle/corpses.png")
const SMOKE := preload("res://assets/battle/smoke6.png")
const ROW := {"pike": 0, "shot": 1, "musket": 1, "sword": 2, "halberd": 3, "gun": 0, "lightgun": 0}
const HORSE := preload("res://assets/anim/horse.res")     # рухи коня, запікає tools/bake_horse.py
const MEN := preload("res://assets/anim/men.res")     # записані рухи, запікає tools/bake_anims.gd
const PUFFS := 2600
const DEAD := 6000
var vis: Array = []             # {b, mms, mats} на кожну частину
var standards := {}             # прапороносець → вузол його прапора
var flags := {}                 # id формації → вузол
var guns := {}                  # id частини → [вузли]
var puffs: MultiMesh
var puff_mat: ShaderMaterial
var _puff_i := 0
var _dead: MultiMesh
var _dead_i := 0
var _dead_mat: ShaderMaterial
var _ghost: MultiMesh           # крапки: де стане кожен боєць
var _ghost_mat: ShaderMaterial
const GHOSTS := 6000


## За турами чи возами на коліно не стають: стріляють понад ними.
func _behind_works(b) -> bool:
	return sim.works.any(func(w): return w.get("of", -1) == b.f.id and w["kind"] != "stakes")


const SIDE_RED := Color("#b3261c")
const SIDE_BLUE := Color("#2c55a8")
var _reds: Array = []


## Барва війська: шарф, перо, попона. Береться з прапора полководця, тож Франція синя, а Іспанія й Імперія червоні, хоч би за кого грали.
func side_color(side: int) -> Color:
	if _reds.is_empty():
		_reds = reds(sim.late.everyone())
	return SIDE_RED if _reds[side] else SIDE_BLUE


## Котра сторона червона: та, в чийого полководця прапор ближчий до червоного. Завжди рівно одна.
static func reds(forms: Array) -> Array:
	var far := [1.0, 1.0]
	for side in 2:
		var mine := forms.filter(func(f): return f.side == side)
		var chief := mine.filter(func(f): return f.type == "general")
		var best := Color.GRAY
		for f in (chief if not chief.is_empty() else mine):
			var fl: Array = f.def.get("flag", [])
			for k in mini(2, fl.size()):
				var c := Color(fl[k])
				if c.s * c.v > best.s * best.v:
					best = c
		if best.s > 0.0:
			far[side] = minf(best.h, 1.0 - best.h)
			# обидва прапори червоні (Біла Гора): червоний шарф — у того, хто під бургундським хрестом
			if (chief if not chief.is_empty() else mine).any(func(f): return str((f.def.get("flag", ["", "", ""]) as Array)[2]) == "saltire"):
				far[side] -= 0.02
	return [far[0] <= far[1], far[0] > far[1]]


func form_color(f) -> Color:
	var c := Color(f.def["color"])
	# темні барви війська здалеку зливаються в чорне: піднімаємо, не міняючи відтінку
	c = Color.from_hsv(c.h, minf(1.0, c.s * 1.08), maxf(c.v, 0.82))
	# однакові формації з різних боків не мають зливатись
	return c if f.side == 0 else c.lerp(Color("#4a2f2a"), 0.28)


## У що вбрані вершники загону: лати — лише в жандармів.
func _mail(f) -> bool:
	return not f.orig[0].pistol and f.orig[0].heft >= 0.9


func _kind(b) -> Array:
	if b.staff == "afoot":
		return [2, "afoot@" + ("gendarme" if _mail(b.f) else "reiter")]
	if b.staff == "led":
		return [6, "led@reiter"]
	if b.staff != "":
		# у рейтарів і кірасирів старшини одягнені, як вони, а не як жандарми
		var pistols: bool = b.role == "cav" and not _mail(b.f)
		if pistols and b.look != "trumpeter":
			return [6, b.look + "@reiter"]
		return [2 if b.role != "cav" else (6 if b.look == "trumpeter" else 5), b.look]
	match b.role:
		"pike": return [0, "pike"]
		"shot", "musket": return [1, "bow@shot" if b.xbow else "shot"]
		"sword": return [2, "sword"]
		"halberd": return [3, "halberd" if b.dress == "" else b.dress + "@halberd"]
		"cav":
			if b.pistol:
				return [6, (b.dress if b.dress != "" else "carbine") + "@reiter" if b.carbine or b.dress != "" else "reiter"]
			return [5, "gendarme" if _mail(b.f) else (b.dress if b.dress != "" else "stradiot") + "@reiter"]
	return [4, "gun"]


## Об'ємна частина: бійці (сітку міняємо за віддаллю), крапки під ногами й піки.
func _build_block3d(b, col: Color) -> void:
	var k := _kind(b)
	var sm := _shader_mat("shadow")
	sm.set_shader_parameter("ring", true)
	sm.set_shader_parameter("dot_size", 5.0 if b.role == "cav" else 3.0)
	if b.role == "cav":
		sm.set_shader_parameter("kite", Vector2(1.35, 3.0))
	var um := _shader_mat("soldier")
	um.set_shader_parameter("kind", k[0])
	um.set_shader_parameter("tint", col)
	um.set_shader_parameter("side_c", side_color(b.f.side))
	um.set_shader_parameter("anim", MEN)
	um.set_shader_parameter("horse_anim", HORSE)
	um.set_shader_parameter("loose", 0.45 if b.f.type in ["dutch", "brigade"] else 1.0)
	um.set_shader_parameter("mocap", true)
	um.set_shader_parameter("duty", {"music": 1, "flag": 2}.get(b.staff, 0))      # барабанщик не вимахує мечем
	var mms: Array = [_mm(QuadMesh.new(), sm, b.n0, false, -20)]
	var mats: Array = [sm, um]
	if b.role == "pike":
		var pm := _shader_mat("pike3d")
		mms.append(_mm(QuadMesh.new(), pm, b.n0))
		mats.append(pm)
	# тінь кидає окрема груба модель: тіні малюються до чотирьох разів, і докладна там лише гальмує
	var sh := _mm(Sculpt.make(k[1], 3, b.f.type), null, b.n0)
	_last_mm.material_override = um
	_last_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for m in mats:
		m.set_shader_parameter("hmap", relief.hmap)
	vis.append({"b": b, "mms": mms, "mats": mats, "mesh": k[1], "folk": b.f.type, "kind": k[1], "lod": 2, "sh": sh, "far": null, "col": col, "band": [null, null, null, null], "cnt": PackedInt32Array([0, 0, 0, 0])})


func build_units() -> void:
	# усі моделі наперед: інакше перше наближення камери смикає
	if Gfx.full:
		RenderingServer.global_shader_parameter_set("war_cloth", Gfx.soft(preload("res://assets/battle/cloth.png")))
		for f in sim.late.everyone():
			for b in f.blocks + ([f.spare] if f.spare != null else []) + sim.late.everyone_staff().filter(func(q): return q.f == f):
				for l in 4:
					Sculpt.make(_kind(b)[1], l, f.type)
					if b.role in ["shot", "musket"]:
						Sculpt.make("sword", l, f.type)
	for f in sim.late.everyone():
		var col := form_color(f)
		for b in f.blocks + ([f.spare] if f.spare != null else []) + sim.late.everyone_staff().filter(func(q): return q.f == f):
			if Gfx.full:
				_build_block3d(b, col)
				_add_guns(b)
				continue
			var mats: Array = []
			var mms: Array = []
			var cav: bool = b.role == "cav"
			var um := _shader_mat("unit")
			um.set_shader_parameter("atlas", RIDERS if cav else UNITS)
			um.set_shader_parameter("grid", Vector2(4, 6) if cav else Vector2(4, 15))
			um.set_shader_parameter("kinds", 1.0 if cav else 5.0)
			um.set_shader_parameter("quad", Vector2(4.3, 4.0) if cav else Vector2(2.1, 2.65))
			um.set_shader_parameter("row", (3.0 if b.pistol else 0.0) if cav else float(ROW[b.role]))
			um.set_shader_parameter("tint", col)
			um.set_shader_parameter("gait", 2.3 if cav else 2.3)
			var sm := _shader_mat("shadow")
			sm.set_shader_parameter("quad", Vector2(3.6, 1.8) if cav else Vector2(1.5, 1.0))
			mms.append(_mm(QuadMesh.new(), sm, b.n0, false, -20))
			mms.append(_mm(QuadMesh.new(), um, b.n0))
			mats = [sm, um]
			if b.role == "pike":
				var pm := _shader_mat("pike")
				mms.append(_mm(QuadMesh.new(), pm, b.n0))
				mats.append(pm)
			elif b.role in ["shot", "musket"]:
				var gm := _shader_mat("gun")
				mms.append(_mm(QuadMesh.new(), gm, b.n0))
				mats.append(gm)
			for m in mats:
				m.set_shader_parameter("hmap", relief.hmap)
			vis.append({"b": b, "mms": mms, "mats": mats})
			_add_guns(b)
		flags[f.id] = _flag_model(f.def["flag"], f.is_cav() and not f.is_gen)
		if f.is_gen:
			_gild(flags[f.id])
		add_child(flags[f.id])
		for s in f.colors:
			standards[s] = flags[f.id] if s == f.colors[0] else _flag_model(f.def["flag"], false)
			if s != f.colors[0]:
				standards[s].scale = Vector3.ONE * 0.86
				add_child(standards[s])
	puff_mat = _shader_mat("puff")
	puff_mat.set_shader_parameter("tex", Gfx.soft(SMOKE))
	puff_mat.set_shader_parameter("hmap", relief.hmap)
	puffs = _mm(QuadMesh.new(), puff_mat, PUFFS, false, 30)
	for i in PUFFS:
		puffs.set_instance_transform(i, Transform3D(Basis(Vector3(-999, 0, 0), Vector3.UP, Vector3.BACK), Vector3.ZERO))
	_ghost_mat = _shader_mat("shadow")
	_ghost_mat.set_shader_parameter("hmap", relief.hmap)
	_ghost_mat.set_shader_parameter("sel", Color(0.75, 1.0, 0.55, 0.9))
	_ghost_mat.set_shader_parameter("dot_size", 0.5)
	_ghost = _mm(QuadMesh.new(), _ghost_mat, GHOSTS, false, -10)
	_ghost.visible_instance_count = 0
	_ghost_key = [null]
	var pl := PlaneMesh.new()
	pl.size = Vector2.ONE
	if Gfx.full:
		_build_fallen()
		scars.build_scars()
		return
	_dead_mat = _shader_mat("corpse")
	_dead_mat.set_shader_parameter("atlas", CORPSES)
	_dead = _mm(pl, _dead_mat, DEAD, true)
	_dead.visible_instance_count = 0


func _add_guns(b) -> void:
	if b.role in ["gun", "lightgun"]:
		guns[b] = []
		for i in (4 if b.role == "gun" else 1):
			var g := _cannon_model(0.62 if b.role == "lightgun" else 1.0)
			add_child(g)
			guns[b].append(g)


func _flag_model(look: Array, cav: bool) -> Node3D:
	var n := Node3D.new()
	var pole := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.07
	cy.height = 7.5
	var wood := _mat("#5b4128")      # древко зникає разом із полотнищем (flag.gdshader): голий стовп перед очима ні до чого
	wood.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	wood.distance_fade_min_distance = 18.0
	wood.distance_fade_max_distance = 22.0
	cy.material = wood
	pole.mesh = cy
	pole.position.y = 3.75
	n.add_child(pole)
	var cloth := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.orientation = PlaneMesh.FACE_Z
	q.size = Vector2(2.4, 1.8) if cav else Vector2(3.4, 2.7)
	q.subdivide_width = 12
	q.subdivide_depth = 2
	q.center_offset = Vector3(q.size.x / 2.0, 0, 0)
	var m := _shader_mat("flag")
	m.set_shader_parameter("tint", Color(look[0]))
	m.set_shader_parameter("field", Color(look[1]))
	m.set_shader_parameter("kind", {"saltire": 1.0, "cross": 0.0, "swiss": 2.0, "triband": 3.0}[look[2]])
	m.set_shader_parameter("phase", randf() * 6.0)
	q.material = m
	cloth.mesh = q
	cloth.position.y = 7.4 - q.size.y / 2.0
	n.add_child(cloth)
	return n


## Штандарт полководця: золоте навершя, облямівка, більший за інші.
func _gild(n: Node3D) -> void:
	n.scale = Vector3.ONE * 1.25
	var gold := _mat("#e2b13c")
	gold.metallic = 0.7
	gold.roughness = 0.3
	var ball := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.28
	sp.height = 0.56
	sp.material = gold
	ball.mesh = sp
	ball.position.y = 7.7
	n.add_child(ball)


## Полонений стає на коліна й лишається на полі.
func kneel(p: Vector2, role: String, fid: int, who := [0.0, 0.5, 0.0]) -> void:
	if Gfx.full:
		_corpse3d(p, "sword" if role == "cav" else role, sim.by_id[fid], Vector3.ZERO, who, true)


static var _cannon: ArrayMesh

## Гармата: ствол із роструби, вінграду й чорного отвору, колеса зі шпицями, станина. Усе — одна сітка на три матеріали.
func _cannon_model(k: float) -> Node3D:
	if _cannon == null:
		_cannon = ArrayMesh.new()
		var bronze := _mat("#8a6a35")
		bronze.metallic = 0.5
		bronze.roughness = 0.45
		var cyl := func(r0: float, r1: float, h: float, seg := 16) -> Mesh:
			var c := CylinderMesh.new()
			c.top_radius = r1
			c.bottom_radius = r0
			c.height = h
			c.radial_segments = seg
			c.rings = 0
			return c
		var bar := func(s: Vector3) -> Mesh:
			var b := BoxMesh.new()
			b.size = s
			return b
		# ствол дивиться в −Z і трохи вгору; along — уздовж нього від середини
		var gun := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-84)), Vector3(0, 1.0, -0.5))
		var along := func(m: Mesh, y: float) -> Array: return [m, gun * Transform3D(Basis.IDENTITY, Vector3(0, y, 0))]
		var brass := [along.call(cyl.call(0.27, 0.17, 3.0), 0.0), along.call(cyl.call(0.17, 0.225, 0.16), 1.44), along.call(cyl.call(0.19, 0.19, 0.06), 1.05), along.call(cyl.call(0.235, 0.235, 0.07), 0.2), along.call(cyl.call(0.285, 0.285, 0.08), -1.3), along.call(cyl.call(0.05, 0.10, 0.22, 8), -1.6)]
		var hole := [along.call(cyl.call(0.115, 0.115, 0.02), 1.516)]
		var wood := [[bar.call(Vector3(0.12, 0.30, 2.8)), Transform3D(Basis(Vector3.RIGHT, 0.244), Vector3(-0.22, 0.62, 0.7))], [bar.call(Vector3(0.12, 0.30, 2.8)), Transform3D(Basis(Vector3.RIGHT, 0.244), Vector3(0.22, 0.62, 0.7))],
			[bar.call(Vector3(0.40, 0.16, 0.30)), Transform3D(Basis(Vector3.RIGHT, 0.244), Vector3(0, 0.34, 1.85))], [bar.call(Vector3(1.36, 0.14, 0.16)), Transform3D(Basis.IDENTITY, Vector3(0, 0.62, -0.1))]]
		for s in [-1.0, 1.0]:
			var at := Vector3(0.66 * s, 0.62, -0.1)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.545
			rim.outer_radius = 0.665
			rim.rings = 20
			rim.ring_segments = 6
			wood.append([rim, Transform3D(Basis(Vector3.BACK, PI / 2), at)])
			wood.append([cyl.call(0.12, 0.10, 0.26, 10), Transform3D(Basis(Vector3.BACK, PI / 2), at)])
			for q in 5:
				wood.append([bar.call(Vector3(0.05, 1.12, 0.065)), Transform3D(Basis(Vector3.RIGHT, PI * q / 5.0), at)])
		for part in [[brass, bronze], [wood, _mat("#6a4a2a")], [hole, _mat("#070605")]]:
			var st := SurfaceTool.new()
			for m in part[0]:
				st.append_from(m[0], 0, m[1])
			st.commit(_cannon)
			_cannon.surface_set_material(_cannon.get_surface_count() - 1, part[1])
	var mi := MeshInstance3D.new()
	mi.mesh = _cannon
	mi.scale = Vector3.ONE * k * 1.25
	var g := Node3D.new()
	g.add_child(mi)
	return g


## Що роблять гармаші, вирішує шейдер: йому досить знати, де гармата, коли вона вистрелила й наскільки вже заряджена.
func _serve(b, live: bool, alpha := 1.0) -> void:
	if b.role != "gun":
		return
	var at := PackedVector4Array()
	var done := Vector4(-1, -1, -1, -1)
	for i in mini(4, b.guns.size()):
		var gd: Dictionary = b.guns[i]
		var g: Node3D = guns[b][i]
		var p: Vector2 = sim.battery.gun_pos(b, i)
		at.append(Vector4(p.x, p.y, float(g.get_meta("yaw", gd["yaw"])), float(g.get_meta("kick", -99.0))))
		var left := float(gd["load"])
		if left > float(g.get_meta("left", 0.0)) + 0.5:
			g.set_meta("full", left)
			g.set_meta("was", left)
		# бій рахує десять разів на секунду, а рухи мають бути плавні: ведемо від попереднього тику до теперішнього
		if left != float(g.get_meta("left", left)):
			g.set_meta("was", maxf(left, float(g.get_meta("left"))) if left <= float(g.get_meta("left")) else left)
		g.set_meta("left", left)
		left = lerpf(float(g.get_meta("was", left)), left, alpha)
		if live and not b.contact and b.ammo > 0 and not (b.f.is_guns() and b.f.pack > 0.0):
			done[i] = 1.0 - clampf(left / float(g.get_meta("full", maxf(left, float(sim.B["RELOAD_GUN"])))), 0.0, 1.0)
	while at.size() < 4:
		at.append(Vector4(9999, 9999, 0, -99))
	for o in vis:
		if o["b"] == b:
			o["mats"][1].set_shader_parameter("crew_gun", at)
			o["mats"][1].set_shader_parameter("crew_done", done)


const FALLEN := ["pike", "shot", "sword", "halberd", "gun", "gendarme", "reiter", "afoot@gendarme", "afoot@reiter", "stradiot@reiter", "carbine@reiter", "ginete@reiter", "lancer@reiter", "croat@reiter", "bow@shot", "crossbow@reiter", "cuirass@reiter", "swede@reiter", "dopp@halberd"]
const RIDDEN := {5: 5, 6: 6, 9: 5, 10: 6, 11: 5, 12: 5, 13: 6, 15: 6, 16: 6, 17: 6}      # котрі з них верхи → рід для шейдера
var _fallen: Array = []         # матеріали за родом

## Полеглі лежать клітинками поля: далекі клітинки прості й без тіней, а ті, що поза кадром, відеокарта пропускає.
const CELL := 18.0          # дрібніші клітинки: докладно малюємо лише тих, хто справді біля камери
const CELL_MAX := 700
var _graves := {}               # Vector3i(рід, x, y) → {mm, node, n, at, lod}
var _graves_t := 0.0


func _build_fallen() -> void:
	for k in FALLEN.size():
		var m := _shader_mat("fallen")
		m.set_shader_parameter("kind", 1 if FALLEN[k] == "bow@shot" else RIDDEN.get(k, k if k < 7 else 2))
		m.set_shader_parameter("side_a", side_color(0))
		m.set_shader_parameter("side_b", side_color(1))
		m.set_shader_parameter("hmap", relief.hmap)
		m.set_shader_parameter("anim", MEN)
		m.set_shader_parameter("horse_anim", HORSE)
		m.set_shader_parameter("mocap", true)
		_fallen.append(m)


func _grave(k: int, p: Vector2) -> Dictionary:
	var key := Vector3i(k, floori(p.x / CELL), floori(p.y / CELL))
	if not _graves.has(key):
		var mid := (Vector2(key.y, key.z) + Vector2(0.5, 0.5)) * CELL
		var mm := _mm(Sculpt.make(FALLEN[k], 2), null, 48)
		_last_mm.material_override = _fallen[k]
		mm.visible_instance_count = 0
		mm.custom_aabb = AABB(Vector3(mid.x - CELL / 2.0 - 8.0, -12, mid.y - CELL / 2.0 - 8.0), Vector3(CELL + 16.0, 50, CELL + 16.0))
		_graves[key] = {"mm": mm, "node": _last_mm, "n": 0, "at": mid, "lod": 2, "k": k}
	var g: Dictionary = _graves[key]
	var mm2: MultiMesh = g["mm"]
	if g["n"] >= mm2.instance_count and mm2.instance_count < CELL_MAX:
		var old: PackedFloat32Array = mm2.buffer
		mm2.instance_count = mini(CELL_MAX, mm2.instance_count * 2)
		old.resize(mm2.instance_count * 16)
		mm2.buffer = old
	return g


func _frame_graves(eye: Vector3) -> void:
	_graves_t -= get_process_delta_time()
	if _graves_t > 0.0:
		return
	_graves_t = 0.2
	for g in _graves.values():
		var c: Vector2 = g["at"]
		var d := Vector2(maxf(0.0, absf(eye.x - c.x) - CELL / 2.0), maxf(0.0, absf(eye.z - c.y) - CELL / 2.0)).length()
		d = Vector2(d, eye.y).length()
		var l := 1 if d < 26.0 else (2 if d < (75.0 if g["k"] in RIDDEN else 42.0) else 3)      # на коні здалеку видно сідло
		if l != g["lod"]:
			g["lod"] = l
			g["mm"].mesh = Sculpt.make(FALLEN[g["k"]], l)
		g["node"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d < (75.0 if g["k"] in RIDDEN else 30.0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


const SITS := 0.07          # частка тих, хто падає на коліна й ще довго так стоїть
const CRAWLS := 0.06        # і тих, хто відповзає до своїх

func _corpse3d(p: Vector2, role: String, f, v: Vector3, who: Array, alive := false) -> void:
	var k: int = {"pike": 0, "shot": 1, "musket": 1, "sword": 2, "halberd": 3, "cav": 5, "afoot": 7}.get(role, 4)
	if role == "cav" and not _mail(f):
		k = (10 if f.orig[0].carbine else 6) if f.orig[0].pistol else 9
	if f.orig[0].dress != "" and role == "cav":
		k = FALLEN.find(f.orig[0].dress + "@reiter")
	if role == "shot" and f.orig.any(func(q): return q.xbow):
		k = FALLEN.find("bow@shot")
	if role == "halberd" and f.orig.any(func(q): return q.dress == "dopp"):
		k = FALLEN.find("dopp@halberd")
	if role == "afoot" and not _mail(f):
		k = 8
	var g := _grave(k, p)
	var mm: MultiMesh = g["mm"]
	var i: int = g["n"] % mm.instance_count
	g["n"] += 1
	mm.visible_instance_count = mini(g["n"], mm.instance_count)
	fx.drop(p + Vector2(v.x, v.z) * (maxf(0.5, 2.0 * v.y / 9.8) if v.y >= 1.0 else 0.6), role == "cav", maxf(0.5, 2.0 * v.y / 9.8) if v.y >= 1.0 else (1.15 if role == "cav" else 0.95))
	# лишається тим самим: дивиться туди ж, та сама одежа; падає від удару — назад або вперед
	var fall := maxf(0.5, 2.0 * v.y / 9.8) if v.y >= 1.0 else 1.05
	var yaw := float(who[0]) + randf_range(-0.9, 0.9) * (0.15 if role == "cav" else 1.0)        # ніхто не падає рівно в ряд
	var way_n: int = who[3] if who.size() > 3 else 0
	var push := v.x * cos(yaw) + v.z * sin(yaw)
	var way := (1.0 if push > 0.0 else -1.0) if absf(push) > 0.3 and randf() < 0.8 else (1.0 if randf() < 0.45 else -1.0)
	# не кожен гине на місці: один стоїть на колінах, тримаючись за живіт, інший повзе до своїх. Для бою обидва вже вибули
	var hurt := 0.0
	if not alive and role != "cav" and v.y < 1.0 and way_n != 4:
		var luck := randf()
		if luck < SITS:
			hurt = 2.0
		elif luck < SITS + CRAWLS:
			hurt = 3.0
			yaw = (PI / 2.0 if f.side == 0 else -PI / 2.0) + randf_range(-0.7, 0.7)
	mm.set_instance_transform(i, Transform3D(Basis(Vector3(clock, v.x, v.z), Vector3(v.y, yaw, way * (1.0 + float(who[2]))), Vector3(way_n, float(who[1]), 1.0 if alive else hurt)), to3(p + Vector2(v.x, v.z) * fall + (Vector2(fposmod(float(who[1]) * 7.3, 1.0), fposmod(float(who[1]) * 13.7, 1.0)) - Vector2(0.5, 0.5)) * 0.20)))
	var fc := form_color(f).srgb_to_linear()
	fc.a = float(f.side)          # чий він: за цим шейдер бере барву війська
	mm.set_instance_custom_data(i, fc)


## Повтор почався спочатку: поле знову чисте.
func clear_fallen() -> void:
	for g in _graves.values():
		g["n"] = 0
		(g["mm"] as MultiMesh).visible_instance_count = 0
	_dead_i = 0
	if _dead != null:
		_dead.visible_instance_count = 0


## Здалеку боєць — картинка з двох трикутників, а тінь — пляма під ногами: так робив і Medieval II.
const FAR := 90.0
const FAR_PICS := {
	"pike": preload("res://assets/battle/far_pike.png"), "shot": preload("res://assets/battle/far_shot.png"),
	"sword": preload("res://assets/battle/far_sword.png"), "halberd": preload("res://assets/battle/far_halberd.png"),
	"gun": preload("res://assets/battle/far_gun.png"), "gendarme": preload("res://assets/battle/far_gendarme.png"),
	"reiter": preload("res://assets/battle/far_reiter.png")}
var _quad: QuadMesh


## Легкі вершники здалеку — ті самі рейтари: лат не видно.
static func far_of(kind: String) -> String:
	if not "@" in kind or not kind.get_slice("@", 0) in Sculpt.EASY:
		return kind
	return kind.get_slice("@", 1)


func _far_quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
	return _quad


## Докладність вибирає кожен боєць, а не загін: 0…2 — моделі, від найдокладнішої, 3 — картинка (хто без картинки, той найпростіша модель).
## Смуги розкладає модуль (BattleNative.bands), кожна — свій MultiMesh, що з'являється, коли в ньому хтось є.
const BANDS := [12.0, 34.0, FAR]


func _band(v: Dictionary, k: int) -> MultiMesh:
	var e = v["band"][k]
	if e == null:
		var pic: bool = k == 3 and FAR_PICS.has(far_of(v["mesh"]))
		var mm := _mm(_far_quad() if pic else Sculpt.make(v["kind"], k, v["folk"]), null, v["b"].n0)
		_last_mm.material_override = _far_mat(v) if pic else v["mats"][1]
		e = {"mm": mm, "node": _last_mm}
		v["band"][k] = e
	return e["mm"]


func _far_mat(v: Dictionary) -> ShaderMaterial:
	if v["far"] == null:
		var m := _shader_mat("far")
		m.set_shader_parameter("hmap", relief.hmap)
		m.set_shader_parameter("tint", v["col"])
		m.set_shader_parameter("side_c", side_color(v["b"].f.side))
		v["far"] = m
	var kind: String = v["kind"]
	if FAR_PICS.has(far_of(kind)):
		var horse: bool = far_of(kind) in ["gendarme", "reiter"]
		v["far"].set_shader_parameter("size", Vector2(80, 72) * 0.0475 if horse else Vector2(48, 56) * 0.05)
		v["far"].set_shader_parameter("atlas", Gfx.soft(FAR_PICS[far_of(kind)]))
		v["far"].set_shader_parameter("kind", {"pike": 0, "shot": 1, "sword": 2, "halberd": 3, "gun": 4, "gendarme": 5, "reiter": 6}[far_of(kind)])
	return v["far"]


## Розкласти частину по смугах для теперішньої камери.
func _pour(v: Dictionary, eye: Vector3) -> void:
	var b = v["b"]
	# аркебузири в рукопашній — з мечами
	var kind: String = v["mesh"]
	if far_of(kind) == "shot" and b.f.active() and b.blade:
		kind = "sword"
	if kind != v["kind"]:
		v["kind"] = kind
		v["mats"][1].set_shader_parameter("kind", 2 if kind == "sword" else _kind(b)[0])
		v["sh"].mesh = Sculpt.make(kind, 3, v["folk"])
		for k in 4:
			if v["band"][k] != null and not (k == 3 and FAR_PICS.has(far_of(v["mesh"]))):
				v["band"][k]["mm"].mesh = Sculpt.make(kind, k, v["folk"])
		_far_mat(v)
	if not v.has("quad"):
		v["quad"] = true
		v["mats"][0].set_shader_parameter("quad", Vector2(3.4, 1.7) if far_of(kind) in ["gendarme", "reiter"] else Vector2(1.5, 1.0))
		v["mats"][0].set_shader_parameter("blob", FAR if FAR_PICS.has(far_of(v["mesh"])) else 9999.0)
	var on: bool = shown(b.f) and b.n > 0
	var d := eye.distance_to(to3(b.c))
	var r: float = 1000.0 if not b.f.active() else (85.0 if b.gone_n > 0 else Vector2(b.hw, b.hd).length() + (30.0 if b.near else 12.0))
	var all := -1
	if d - r > FAR * 1.07:
		all = 3
	elif d + r < BANDS[0] * 0.93:
		all = 0
	var cnt := PackedInt32Array([0, 0, 0, 0])
	if on and all >= 0:
		cnt[all] = b.n
		_band(v, all).buffer = b.buf
		if all < 3:
			v["sh"].buffer = b.buf
	elif on:
		var cut: Array = sim.nat.bands(b.buf, b.n, eye, PackedFloat32Array(BANDS))
		cnt = cut[0]
		for k in 4:
			if cnt[k] > 0:
				_band(v, k).buffer = cut[k + 1]
		if cnt[3] < b.n:
			v["sh"].buffer = cut[5]
	for k in 4:
		if v["band"][k] != null:
			v["band"][k]["mm"].visible_instance_count = cnt[k]
			v["band"][k]["node"].visible = cnt[k] > 0
	v["sh"].visible_instance_count = cnt[0] + cnt[1] + cnt[2]
	v["cnt"] = cnt
	v["lod"] = 4 if all == 3 and FAR_PICS.has(far_of(v["mesh"])) else 0
	v["eye"] = eye


var _tact := 0
var _eye := Vector3.INF
var _was := {}                  # матеріал → {параметр: останнє значення}


## Сліди бою на людях. Кров — від часу в рубанині й утрат, сажа — від вистріляних набоїв, багно — від дощу. Лише показ.
func _stain(v: Dictionary, m: ShaderMaterial, b) -> void:
	var dt: float = sim.t - float(v.get("stain_t", sim.t))
	v["stain_t"] = sim.t
	if dt < 0.0:         # повтор відмотали
		v["gore"] = 0.0
	elif b.contact:
		v["gore"] = minf(0.80, float(v.get("gore", 0.0)) + dt * 0.013)
	_put(m, "gore", float(v.get("gore", 0.0)))
	_put(m, "soot", 0.0 if b.ammo0 <= 0 or b.role == "gun" or b.xbow or b.dart else clampf(1.0 - float(b.ammo) / b.ammo0, 0.0, 1.0))
	_put(m, "mire", clampf(sim.soil.mud(b.c), 0.0, 1.0))


## Параметр шейдера — на відеокарту, лише коли він змінився: загонів сотні, а міняється за кадр кілька чисел.
func _put(m: ShaderMaterial, k: String, x) -> void:
	var c = _was.get(m)
	if c == null:
		c = {}
		_was[m] = c
	var o = c.get(k)
	if o != null and (o == x or x is float and absf(o - x) < 0.0005):
		return
	c[k] = x
	m.set_shader_parameter(k, x)


func _frame_units3d(alpha: float, eye: Vector3) -> void:
	_frame_graves(eye)
	_tact = (_tact + 1) % 4
	var jump: bool = eye.distance_to(_eye) > 6.0      # камера перескочила — оновити всіх одразу
	_eye = eye
	var turn := _tact
	var dt := get_process_delta_time()
	for v in vis:
		var b = v["b"]
		turn += 1
		# далекі — картинки: дрібниці в них можна освіжати через три кадри на четвертий
		# ближчі, коли кадрів удосталь, — через один: плавність тримає положення бійців, а не ці числа
		v["dt"] = float(v.get("dt", 0.0)) + dt
		if b.n == 0 or sim.t < b.f.late or not jump and (turn % 4 != 0 if v["lod"] == 4 else dt < 0.021 and turn % 2 != 0):
			continue
		_vdt = minf(v["dt"], 0.2)         # скільки часу минуло саме для цього загону
		v["dt"] = 0.0
		# камера рушила, а бій іще не порахував нового тику (чи стоїть пауза)
		if jump or turn % 4 == 0 and eye.distance_to(v.get("eye", Vector3.INF)) > 1.5:
			_pour(v, eye)
		var live: bool = b.f.active()
		_put(v["mats"][0], "sel", hand.mark_color(b))
		v["mms"][0].visible_instance_count = b.n if (hand.mark_color(b).a > 0.0 or v["lod"] == 4) and shown(b.f) else 0
		var um: ShaderMaterial = v["mats"][1]
		var fr := _ease(v, "fear", b.fear if live else 0.0)
		# довго стоять без ворога — дехто сідає; рушили чи загроза — підводяться
		var idle: bool = live and b.f.order in ["idle", "hold"] and b.f.moved < 0.1 and not b.near and b.aim == Vector2.ZERO and b.react == "" and b.drift.length_squared() < 0.05 and not bool(v.get("foe_near", true))
		if clock > float(v.get("look_t", 0.0)):
			v["look_t"] = clock + 1.5 + randf()
			_stain(v, um, b)
			var foe = sim.ai.nearest_foe(b.f, true, true)
			if foe != null:
				v["gaze"] = Vector2((foe.c - b.c).angle(), Vector2(v.get("gaze", Vector2.ZERO)).y)
			v["foe_near"] = foe != null and foe.c.distance_to(b.c) < 170.0 and not sim.phase.deploying
		v["rest"] = clampf(float(v.get("rest", 0.0)) + _vdt * (0.022 if idle else -0.9), 0.0, 1.0)
		_put(um, "repose", v["rest"])
		# швейцарці й ландскнехти перед боєм ставали на коліна й молились
		if sim.phase.deploying and b.f.def.get("staff", "") in ["swiss", "landsknecht"] and b.role != "cav":
			v["pray"] = move_toward(float(v.get("pray", 0.0)), 1.0, _vdt * 0.22)
			_put(um, "prayer", v["pray"])
		elif float(v.get("pray", 0.0)) > 0.0:
			v["pray"] = move_toward(v["pray"], 0.0, _vdt * 0.4)
			_put(um, "prayer", v["pray"])
		_put(um, "fear", fr)
		_put(um, "dread", _dread(v, b, live))
		if b.role == "pike":
			_put(v["mats"][2], "dread", v["dread"])
		var g: Vector2 = v.get("gaze", Vector2.ZERO)
		g.y = move_toward(g.y, 0.85 if live and bool(v.get("foe_near", false)) and not b.contact else 0.0, _vdt * 0.6)
		v["gaze"] = g
		_put(um, "gaze", g)
		if b.role == "pike":
			_put(v["mats"][2], "fear", fr)
		# ряди міняються плавно: один підіймає аркебузу, другий опускає
		var rk := 0.0 if str(b.f.md()["fire"]) == "salvo" else float(b.turn)
		if rk != float(v.get("rk1", rk)):
			v["rk0"] = v["rk1"]
			v["rkt"] = 0.0
		v["rk1"] = rk
		v["rkt"] = minf(1.0, float(v.get("rkt", 1.0)) + _vdt * 1.6)
		_put(um, "aim_rank", Vector3(float(v.get("rk0", rk)), rk, smoothstep(0.0, 1.0, float(v["rkt"]))))
		if b.role in ["shot", "musket"]:
			# три ряди разом: за мить до залпу перший стає на коліно, другий пригинається
			var ready: bool = b.fire_t < 1.3 or sim.t - b.last_fire < 0.5
			v["low"] = move_toward(float(v.get("low", 0.0)), 1.0 if ready else 0.0, _vdt * 1.3)
			v["down"] = move_toward(float(v.get("down", b.drill_n)), float(b.drill_n), _vdt * 1.4)
			# інший порядок вогню: спершу всі підводяться, тоді стають по-новому
			var way: int = v.get_or_add("way", b.drill_m)
			v["way_k"] = move_toward(float(v.get("way_k", 1.0)), 1.0 if way == b.drill_m else 0.0, _vdt * 2.5)
			if v["way_k"] <= 0.0:
				v["way"] = b.drill_m
			var kn: float = v["way_k"]
			var low := _ease(v, "works", 0.0 if _behind_works(b) else 1.0)
			_put(um, "drill", Vector4(way, float(b.vol_n) if way == 2 else float(b.turn), float(b.drill_n) if way == 1 else low * kn, float(v["down"]) * kn if way == 1 else float(v["low"])))
		if v["cnt"][3] > 0 and v["far"] != null:
			for k in ["aim", "couch", "aim_rank"]:
				var x = um.get_shader_parameter(k)
				if x != null:
					_put(v["far"], k, x)
		_put(um, "aim", _ease(v, "aim", 1.0 if live and b.aim != Vector2.ZERO and (b.role in ["shot", "musket"] or b.pistol) else 0.0))
		if b.role == "pike":
			for m in [um, v["mats"][2]]:
				_pike_look(m, b, live)
		if b.role == "cav" and not b.pistol:
			v["couch"] = move_toward(float(v.get("couch", 0.0)), 1.0 if live and b.f.run and b.f.order == "attack" and b.f.moved > 1.0 or b.contact else 0.0, 0.03)
			_put(um, "couch", v["couch"])


## Удар прокотився крізь цю частину: перші відхитуються, за ними другі й треті.
func jolt(b, power: float) -> void:
	for v in vis:
		if v["b"] == b and v.has("mats"):
			for m in [v["mats"][1]] + ([v["mats"][2]] if b.role == "pike" else []):
				if m != null:
					m.set_shader_parameter("jolt", Vector2(clock, power))


## Ядро пройшло крізь частину в точці p, летівши в бік dir: сусіди борозни сахаються (blown у soldier_pose).
func blow(b, p: Vector2, dir: Vector2) -> void:
	for v in vis:
		if v["b"] == b and v.has("mats"):
			for m in [v["mats"][1]] + ([v["mats"][2]] if b.role == "pike" else []):
				if m != null:
					m.set_shader_parameter("burst", Vector4(p.x, p.y, clock, dir.angle()))


## На нас летить кіннота: за мить до удару люди впираються. Лише картинка — на сутичку не впливає.
func _dread(v: Dictionary, b, live: bool) -> float:
	var to := 0.0
	if live and b.role != "cav" and not b.contact:
		for o in sim.forms:
			if o.side == b.f.side or not o.gallop or not o.active():
				continue
			var d: Vector2 = b.c - o.c
			var l := d.length()
			if l < 60.0 and o.face.dot(d / maxf(l, 0.1)) > 0.7 and l - b.hd - o.blocks[0].hd < 24.0:
				to = 1.0
	v["dread"] = move_toward(float(v.get("dread", 0.0)), to, _vdt * (1.6 if to > 0.0 else 1.1))
	return v["dread"]


## Числа частини симуляція міняє 10 разів на секунду; картинка веде їх плавно.
var _vdt := 0.016


func _ease(v: Dictionary, k: String, to: float) -> float:
	var x := float(v.get("e_" + k, to))
	x = lerpf(x, to, 1.0 - exp(-_vdt * 7.0))
	v["e_" + k] = x
	return x


var _pikes_eased := {}


## Хват піки: школа війська, похід на плечі, упертий тильник проти кінноти.
func _pike_look(m: ShaderMaterial, b, live: bool) -> void:
	var e: Dictionary = _pikes_eased.get_or_add(m, {})
	_put(m, "lowered", _ease(e, "low", b.lowered if live else 0.0))
	_put(m, "brace", _ease(e, "br", b.brace if live else 0.0))
	_put(m, "carry", _ease(e, "ca", b.carry if live else 0.0))
	var s: Dictionary = b.style
	if s.is_empty() or m.has_meta("styled"):
		return
	m.set_meta("styled", true)
	_put(m, "pike_st", Vector4(float(s["height"]), float(s["behind"]), float(s["tilt"]), float(s["step"])))
	_put(m, "pike_mo", Vector4(float(s["ranks"]), float(s["thrust"]), float(s["over"]), float(s["carry"])))


## Після кожного тику: нові позиції — на відеокарту.
func upload() -> void:
	for v in vis:
		var b = v["b"]
		for mm in v["mms"]:
			mm.visible_instance_count = b.n if shown(b.f) else 0
			if b.n > 0:
				mm.buffer = b.buf
		if not Gfx.full:
			continue
		_pour(v, cam_at())
		if b.n > 0:
			# малюємо лише те, що в кадрі
			var r: float = 85.0 if b.gone_n > 0 else Vector2(b.hw, b.hd).length() + (32.0 if b.near else 14.0)
			var bx := AABB(Vector3(b.c.x - r, -8, b.c.y - r), Vector3(r * 2.0, 40, r * 2.0)) if b.f.active() else AABB(Vector3(-460, -20, -460), Vector3(920, 80, 920))
			for mm in v["mms"]:
				mm.custom_aabb = bx
			v["sh"].custom_aabb = bx
			for e in v["band"]:
				if e != null:
					e["mm"].custom_aabb = bx


func cam_at() -> Vector3:
	return _eye


var _ghost_key: Array = [null]     # що вже намальовано: наказ стоїть — крапки не перемальовуємо

## Крапки на землі там, де стануть бійці. plan: [[формація, центр, обличчя, ширина], …]; a — наскільки яскраві.
func show_ghosts(plan: Array, a := 0.8) -> void:
	_ghost_mat.set_shader_parameter("sel", Color(0.86, 0.95, 0.70, a))
	var key: Array = plan.map(func(p): return [p[0].id, p[0].men(), p[0].mode, p[1], p[2].snapped(Vector2(0.01, 0.01)), p[3]])
	if key == _ghost_key:
		return
	_ghost_key = key
	var buf := PackedFloat32Array()
	buf.resize(GHOSTS * 16)
	var k := 0
	for p in plan:
		var fw: Vector2 = p[2]
		var rt := Vector2(-fw.y, fw.x)
		for s in p[0].spots(p[3]):
			if k >= GHOSTS:
				break
			var w: Vector2 = p[1] + rt * s.x + fw * s.y
			var o := k * 16
			buf[o] = w.x
			buf[o + 1] = w.x
			buf[o + 9] = w.y
			buf[o + 3] = w.x
			buf[o + 8] = w.y
			buf[o + 11] = w.y
			buf[o + 15] = 0.5
			k += 1
	_ghost.visible_instance_count = k
	if k > 0:
		_ghost.buffer = buf


## Щокадру: частка тику, опущені піки, пози.
func frame_units(alpha: float) -> void:
	RenderingServer.global_shader_parameter_set("war_alpha", alpha)
	RenderingServer.global_shader_parameter_set("war_now", clock)
	if Gfx.full:
		_frame_units3d(alpha, get_viewport().get_camera_3d().position if get_viewport().get_camera_3d() != null else Vector3.ZERO)
	_vdt = get_process_delta_time()
	for v in ([] if Gfx.full else vis):
		var b = v["b"]
		if b.n == 0:
			continue
		var mats: Array = v["mats"]
		_put(mats[0], "sel", hand.mark_color(b))
		var um: ShaderMaterial = mats[1]
		if b.role in ["shot", "musket"]:
			# у рукопашній — мечі замість аркебуз
			_put(um, "row", 4.0 if b.f.active() and (b.react == "melee" or b.contact) else 1.0)
			_put(mats[2], "show", 0.0 if b.f.active() and (b.react == "melee" or b.contact) else 1.0)
			_put(mats[2], "aim", 1.0 if b.f.active() and b.aim != Vector2.ZERO else 0.0)
		var live: bool = b.f.active()
		var acts := 0.0
		if live and b.role == "pike" and b.lowered > 0.5:
			acts = 4.0
		if live and b.role == "cav" and b.f.moved > 1.0 and b.f.run:
			acts = 0.0
		_put(um, "act_ranks", acts)
		_put(um, "aim", 1.0 if live and b.aim != Vector2.ZERO and b.role in ["shot", "musket"] else 0.0)
		if b.role == "pike":
			_pike_look(mats[2], b, live)
	for b in guns:
		var live: bool = b.f.active() and b.n > 0
		_serve(b, live, alpha)
		if true:
			# на розстановці бій гармат ще не порахував: ставимо самі, щоб гравець бачив, що й куди ставить
			for i in (guns[b].size() if b.guns.is_empty() else 0):
				var g0: Node3D = guns[b][i]
				g0.visible = shown(b.f)
				g0.position = to3(b.c + b.face * 1.8 + Vector2(-b.face.y, b.face.x) * (i - (guns[b].size() - 1) / 2.0) * sim.battery.GAP)
				g0.rotation = Vector3(0.0, atan2(-b.face.x, -b.face.y), 0.0)
			for i in mini(guns[b].size(), b.guns.size()):
				var g: Node3D = guns[b][i]
				g.visible = shown(b.f)
				var gd: Dictionary = b.guns[i]
				# кут і місце згладжуємо: симуляція рахує лише 20 разів на секунду
				var yaw := lerp_angle(float(g.get_meta("yaw", gd["yaw"])), float(gd["yaw"]), 0.25)
				g.set_meta("yaw", yaw)
				var fw := Vector2.from_angle(yaw)
				var k: float = clock - float(g.get_meta("kick", -99.0))
				# відкат рвучкий, назад на місце котять руками
				var back := (smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(1.2, 4.0, k))) * 1.3 if k < 4.0 else 0.0
				if live:
					var p: Vector2 = sim.battery.gun_pos(b, i) - fw * back
					var was: Vector3 = g.position
					g.position = to3(p) if was == Vector3.ZERO or was.distance_to(to3(p)) > 6.0 else was.lerp(to3(p), 0.5)
					g.rotation = Vector3(-0.05 * back, atan2(-fw.x, -fw.y), 0.0)
	for s in standards:
		_standard(s, standards[s], alpha)
	for f in sim.late.coming:
		flags[f.id].visible = false
	for f in sim.forms:
		if not flags.has(f.id) or f.blocks.is_empty() or not f.colors.is_empty():
			continue
		var fl: Node3D = flags[f.id]
		var pb = f.blocks[0]
		if f.merged:
			fl.visible = false
			continue
		if not f.active():
			# корогва падає на землю
			fl.rotation.x = move_toward(fl.rotation.x, 1.45, 0.03)
			continue
		fl.rotation.x = move_toward(fl.rotation.x, 0.0, 0.05)       # зібрались — корогву підняли
		var fb = pb.crew.get("flag") if pb.crew.has("flag") else (f.orig[0].crew.get("flag") if f.orig[0].f == f else null)
		if fb != null:
			if fb.n > 0:
				var h := _in_hand(fb, alpha)
				fl.position = h if fl.position == Vector3.ZERO or fl.position.distance_to(h) > 8.0 else fl.position.lerp(h, 0.5)
			else:
				fl.rotation.x = move_toward(fl.rotation.x, 1.45, 0.09)      # прапороносець упав, і прапор із ним
			fl.visible = f.men() > 0 and shown(f)
			continue
		var tp := to3(pb.c - f.face * pb.hd * 0.3)
		fl.position = fl.position.lerp(tp, 0.15) if fl.position != Vector3.ZERO else tp
		fl.visible = f.men() > 0 and shown(f)
	for s in standards:
		if standards[s].visible:
			signs.furl(standards[s], cam_at())
	for f in sim.forms:
		if flags.has(f.id) and f.colors.is_empty() and flags[f.id].visible:
			signs.furl(flags[f.id], cam_at())


## Прапор у руках прапороносця, на землі чи вже у ворога.
func _standard(s, fl: Node3D, alpha: float) -> void:
	var f = s.f
	if s.flag_s == 2 or f.merged or f.gone:
		fl.visible = false
		return
	fl.visible = shown(f)
	if s.flag_s == 1 or s.n == 0:
		if s.flag_s == 1:
			fl.position = fl.position.lerp(to3(s.flag_p), 0.3)
		fl.rotation.x = move_toward(fl.rotation.x, 1.45, 0.09)
		return
	fl.rotation.x = move_toward(fl.rotation.x, 0.0, 0.05)
	var h := _in_hand(s, alpha)
	fl.position = h if fl.position == Vector3.ZERO or fl.position.distance_to(h) > 8.0 else fl.position.lerp(h, 0.5)


## Де древко прапора: у руках прапороносця. Місце рахуємо так само, як шейдер бійця (motion.gdshaderinc).
func _in_hand(b, a: float) -> Vector3:
	var q: PackedFloat32Array = b.buf
	var p := Vector2(q[1], q[9]) * 0.5 * (1.0 - a) * (1.0 - a) + Vector2(q[0], q[8]) * (0.5 + a - a * a) + Vector2(q[3], q[11]) * 0.5 * a * a
	var s: float = q[15]
	p += (Vector2(fposmod(s * 7.3, 1.0), fposmod(s * 13.7, 1.0)) - Vector2(0.5, 0.5)) * 0.20
	var fw := Vector2.from_angle(lerp_angle(q[4], q[12], a))
	var h := to3(p + Vector2(-fw.y, fw.x) * (0.17 if b.role != "cav" else 0.30) + fw * 0.24)
	h.y += 0.0 if b.role != "cav" else 0.9
	return h


func recoil(b, i: int) -> void:
	if guns.has(b) and i < guns[b].size():
		guns[b][i].set_meta("kick", clock)


# ---------- Дим, спалахи, полеглі ----------

## kind: 0 дим, 1 спалах, 2 пил, 3 чорний дим, 4 грудка землі.
func puff(p: Vector3, size: float, life: float, kind := 0, delay := 0.0) -> void:
	puffs.set_instance_transform(_puff_i, Transform3D(Basis(Vector3(clock + delay, 0, 0), Vector3.UP, Vector3.BACK), p))
	puffs.set_instance_custom_data(_puff_i, Color(size, life, kind, randf()))
	_puff_i = (_puff_i + 1) % PUFFS


## v — швидкість, з якою відкидає тіло (y — вгору).
func corpse(p: Vector2, role: String, fid: int, v := Vector3.ZERO, who := [0.0, 0.5, 0.0]) -> void:
	if Gfx.full:
		_corpse3d(p, role, sim.by_id[fid], v, who)
		return
	var i := _dead_i % DEAD
	_dead_i += 1
	_dead.visible_instance_count = mini(_dead_i, DEAD)
	var k: int = {"pike": 0, "shot": 1, "musket": 1, "sword": 2, "halberd": 0, "cav": 3}.get(role, 1)
	var s := 1.7 if role == "cav" else 1.0
	var fall := maxf(0.5, 2.0 * v.y / 9.8)
	var land := p + Vector2(v.x, v.z) * fall
	var yaw := atan2(v.z, v.x) if v.length_squared() > 0.1 else randf() * TAU
	yaw += randf_range(-0.7, 0.7)
	_dead.set_instance_transform(i, Transform3D(Basis(Vector3(clock, v.x, v.z), Vector3(v.y, yaw, s), Vector3(k, 0, 0)), to3(land, 0.10 + randf() * 0.05)))
	_dead.set_instance_color(i, form_color(sim.by_id[fid]))
