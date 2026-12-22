extends "res://scripts/view/battle_world.gd"
## Бійці, піки, тіні, корогви, гармати, полеглі, дим. Кожна частина формації — свій MultiMesh.

const UNITS := preload("res://assets/battle/units.png")
const RIDERS := preload("res://assets/battle/riders.png")
const CORPSES := preload("res://assets/battle/corpses.png")
const SMOKE := preload("res://assets/battle/smoke.png")
const ROW := {"pike": 0, "shot": 1, "musket": 1, "sword": 2, "halberd": 3, "gun": 0, "lightgun": 0}
const PUFFS := 1800
const DEAD := 6000

var vis: Array = []             # {b, mms, mats} на кожну частину
var flags := {}                 # id формації → вузол
var guns := {}                  # id частини → [вузли]
var clock := 0.0                # час картинки: стоїть на паузі
var _puffs: MultiMesh
var _puff_mat: ShaderMaterial
var _puff_i := 0
var _dead: MultiMesh
var _dead_i := 0
var _dead_mat: ShaderMaterial
var _ghost: MultiMesh           # крапки: де стане кожен боєць
var _ghost_mat: ShaderMaterial
const GHOSTS := 6000


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % path)
	return m


func _mm(mesh: PrimitiveMesh, mat: Material, count: int, colors := false, order := 0) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = colors
	mm.mesh = mesh
	mesh.material = mat
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-460, -20, -460), Vector3(920, 80, 920))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.sorting_offset = order
	add_child(n)
	return mm


func form_color(f) -> Color:
	var c := Color(f.def["color"])
	# однакові формації з різних боків не мають зливатись
	return c if f.side == 0 else c.lerp(Color("#4a2f2a"), 0.28)


func _build_units() -> void:
	for f in sim.forms:
		var col := form_color(f)
		for b in f.blocks:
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
				m.set_shader_parameter("hmap", hmap)
			vis.append({"b": b, "mms": mms, "mats": mats})
			if b.role in ["gun", "lightgun"]:
				guns[b] = []
				for i in (4 if b.role == "gun" else 1):
					var g := _cannon_model(0.62 if b.role == "lightgun" else 1.0)
					add_child(g)
					guns[b].append(g)
		flags[f.id] = _flag_model(f.def["flag"], f.is_cav())
		add_child(flags[f.id])
	_puff_mat = _shader_mat("puff")
	_puff_mat.set_shader_parameter("tex", SMOKE)
	_puffs = _mm(QuadMesh.new(), _puff_mat, PUFFS, false, 30)
	for i in PUFFS:
		_puffs.set_instance_transform(i, Transform3D(Basis(Vector3(-999, 0, 0), Vector3.UP, Vector3.BACK), Vector3.ZERO))
	_ghost_mat = _shader_mat("shadow")
	_ghost_mat.set_shader_parameter("hmap", hmap)
	_ghost_mat.set_shader_parameter("sel", Color(0.75, 1.0, 0.55, 0.9))
	_ghost_mat.set_shader_parameter("dot_size", 0.7)
	_ghost = _mm(QuadMesh.new(), _ghost_mat, GHOSTS, false, -10)
	_ghost.visible_instance_count = 0
	var pl := PlaneMesh.new()
	pl.size = Vector2.ONE
	_dead_mat = _shader_mat("corpse")
	_dead_mat.set_shader_parameter("atlas", CORPSES)
	_dead = _mm(pl, _dead_mat, DEAD, true)
	_dead.visible_instance_count = 0


func _flag_model(look: Array, cav: bool) -> Node3D:
	var n := Node3D.new()
	var pole := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.07
	cy.height = 7.5
	cy.material = _mat("#5b4128")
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
	m.set_shader_parameter("kind", {"saltire": 1.0, "cross": 0.0, "swiss": 2.0}[look[2]])
	m.set_shader_parameter("phase", randf() * 6.0)
	q.material = m
	cloth.mesh = q
	cloth.position.y = 7.4 - q.size.y / 2.0
	n.add_child(cloth)
	return n


func _cannon_model(k: float) -> Node3D:
	var g := Node3D.new()
	var bronze := _mat("#8a6a35")
	bronze.metallic = 0.5
	bronze.roughness = 0.45
	var wood := _mat("#6a4a2a")
	var parts := [[CylinderMesh.new(), bronze, Vector3(0, 1.0, -0.5), Vector3(-84, 0, 0)], [BoxMesh.new(), wood, Vector3(0, 0.62, 0.7), Vector3(14, 0, 0)],
		[CylinderMesh.new(), wood, Vector3(-0.6, 0.62, -0.1), Vector3(0, 0, 90)], [CylinderMesh.new(), wood, Vector3(0.6, 0.62, -0.1), Vector3(0, 0, 90)]]
	parts[0][0].top_radius = 0.17
	parts[0][0].bottom_radius = 0.27
	parts[0][0].height = 3.0
	parts[1][0].size = Vector3(0.55, 0.3, 2.8)
	for i in [2, 3]:
		parts[i][0].top_radius = 0.66
		parts[i][0].bottom_radius = 0.66
		parts[i][0].height = 0.14
	for p in parts:
		var mi := MeshInstance3D.new()
		p[0].material = p[1]
		mi.mesh = p[0]
		mi.position = p[2]
		mi.rotation_degrees = p[3]
		g.add_child(mi)
	g.scale = Vector3.ONE * k * 1.25
	return g


## Після кожного тику: нові позиції — на відеокарту.
func _upload() -> void:
	for v in vis:
		var b = v["b"]
		for mm in v["mms"]:
			mm.visible_instance_count = b.n
			if b.n > 0:
				mm.buffer = b.buf


## Крапки на землі там, де стануть бійці. plan: [[формація, центр, обличчя, ширина], …]
func show_ghosts(plan: Array) -> void:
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
			buf[o + 3] = w.x
			buf[o + 8] = w.y
			buf[o + 11] = w.y
			buf[o + 15] = 0.5
			k += 1
	_ghost.visible_instance_count = k
	if k > 0:
		_ghost.buffer = buf


## Колір позначок під частиною: свої вибрані, ворог під курсором чи під ударом.
func mark_color(_b) -> Color:
	return Color(0, 0, 0, 0)


## Щокадру: частка тику, опущені піки, пози.
func _frame_units(alpha: float) -> void:
	for v in vis:
		var b = v["b"]
		if b.n == 0:
			continue
		var mats: Array = v["mats"]
		for m in mats:
			m.set_shader_parameter("alpha", alpha)
			m.set_shader_parameter("now", clock)
		mats[0].set_shader_parameter("sel", mark_color(b))
		var um: ShaderMaterial = mats[1]
		if b.role in ["shot", "musket"]:
			# у рукопашній — мечі замість аркебуз
			um.set_shader_parameter("row", 4.0 if b.f.active() and (b.react == "melee" or b.contact) else 1.0)
			mats[2].set_shader_parameter("show", 0.0 if b.f.active() and (b.react == "melee" or b.contact) else 1.0)
			mats[2].set_shader_parameter("aim", 1.0 if b.f.active() and b.aim != Vector2.ZERO else 0.0)
		var live: bool = b.f.active()
		var acts := 0.0
		if live and b.role == "pike" and b.lowered > 0.5:
			acts = 4.0
		if live and b.role == "cav" and b.f.moved > 1.0 and b.f.run:
			acts = 0.0
		um.set_shader_parameter("act_ranks", acts)
		um.set_shader_parameter("aim", 1.0 if live and b.aim != Vector2.ZERO and b.role in ["shot", "musket"] else 0.0)
		if b.role == "pike":
			mats[2].set_shader_parameter("lowered", b.lowered if live else 0.0)
		if guns.has(b):
			var gf: Vector2 = b.face
			var rt := Vector2(-gf.y, gf.x)
			for i in guns[b].size():
				var g: Node3D = guns[b][i]
				var p: Vector2 = b.c + gf * 2.5 + rt * ((i - 1.5) * 8.0 if b.role == "gun" else 0.0)
				var kick: float = maxf(0.0, 0.4 - (sim.t - b.last_fire)) * 2.0 if live else 0.0
				if live:
					g.position = to3(p - gf * kick)
					g.rotation.y = atan2(-(b.aim if b.aim != Vector2.ZERO else gf).x, -(b.aim if b.aim != Vector2.ZERO else gf).y)
	for f in sim.forms:
		if not flags.has(f.id) or f.blocks.is_empty():
			continue
		var fl: Node3D = flags[f.id]
		var pb = f.blocks[0]
		if not f.active():
			# корогва падає на землю
			fl.rotation.x = move_toward(fl.rotation.x, 1.45, 0.03)
			continue
		fl.rotation.x = move_toward(fl.rotation.x, 0.0, 0.05)       # зібрались — корогву підняли
		var tp := to3(pb.c - f.face * pb.hd * 0.3)
		fl.position = fl.position.lerp(tp, 0.15) if fl.position != Vector3.ZERO else tp
		fl.visible = f.men() > 0


# ---------- Дим, спалахи, полеглі ----------

## kind: 0 дим, 1 спалах, 2 пил, 3 чорний дим.
func puff(p: Vector3, size: float, life: float, kind := 0, delay := 0.0) -> void:
	_puffs.set_instance_transform(_puff_i, Transform3D(Basis(Vector3(clock + delay, 0, 0), Vector3.UP, Vector3.BACK), p))
	_puffs.set_instance_custom_data(_puff_i, Color(size, life, kind, randf()))
	_puff_i = (_puff_i + 1) % PUFFS


## v — швидкість, з якою відкидає тіло (y — вгору).
func corpse(p: Vector2, role: String, fid: int, v := Vector3.ZERO) -> void:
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
