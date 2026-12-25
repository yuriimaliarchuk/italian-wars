class_name ViewScars
extends ViewPart
## Поле пам'ятає бій: де ходили — витоптано, де вбивали — кров, а хто тікав, той кинув піку.
## wear — карта 600×600 м по метру: червоний канал — витоптане, зелений — кров. Її читають ground.gdshader і grass.gdshader.

const Gfx := preload("res://scripts/view/gfx.gd")
const PIKES := 1800
const TOSS := 0.30              # яку частку пік кидають за секунду втечі
var _litter: MultiMesh
var _litter_n := 0
var _toss := {}                 # частина → яку частку пік уже кинули
var _tread := 0                 # чия черга топтати
var _tread_t := 0.0
var _wear_t := 0.0


func build_scars() -> void:
	if not Gfx.full:
		return
	var st := SurfaceTool.new()
	var wood := CylinderMesh.new()
	wood.top_radius = 0.018
	wood.bottom_radius = 0.022
	wood.height = 5.1
	wood.radial_segments = 5
	wood.rings = 0
	st.append_from(wood, 0, Transform3D.IDENTITY)
	st.set_material(_mat("#4d3219"))
	var mesh := st.commit()
	var tip := CylinderMesh.new()
	tip.top_radius = 0.004
	tip.bottom_radius = 0.03
	tip.height = 0.26
	tip.radial_segments = 5
	tip.rings = 0
	st.clear()
	st.append_from(tip, 0, Transform3D(Basis.IDENTITY, Vector3(0, 2.68, 0)))
	var steel := _mat("#8b9097")
	steel.metallic = 0.8
	steel.roughness = 0.35
	st.set_material(steel)
	st.commit(mesh)
	_litter = _mm(mesh, null, PIKES)
	_litter.visible_instance_count = 0


## Піка лягає на землю за схилом: обидва кінці торкаються трави.
func drop_pike(p: Vector2, ang: float) -> void:
	if _litter == null:
		return
	var u := Vector2.from_angle(ang)
	var a := to3(p - u * 2.6, 0.05)
	var b := to3(p + u * 2.6, 0.05)
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP).normalized()
	_litter.set_instance_transform(_litter_n % PIKES, Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2.0))
	_litter_n += 1
	_litter.visible_instance_count = mini(_litter_n, PIKES)


func bleed(p: Vector2, role: String, much := 1.0) -> void:
	if not Gfx.full:
		return
	var k := much * (1.5 if role == "cav" else 1.0)
	_stain(p, 1, int(58 * k))
	for q in 4:
		_stain(p + Vector2.from_angle(randf() * TAU) * randf_range(0.7, 1.6), 1, int(randf_range(10, 34) * k))


func _stain(p: Vector2, ch: int, add: int) -> void:
	var i := int(p.x + 300.0)
	var j := int(p.y + 300.0)
	if i < 0 or j < 0 or i >= nature.WEAR or j >= nature.WEAR:
		return
	var at := (j * nature.WEAR + i) * 2 + ch
	nature.wear[at] = mini(255, nature.wear[at] + add)
	nature.wear_new = true


func clear_scars() -> void:
	nature.wear.fill(0)
	nature.wear_new = true
	_litter_n = 0
	_toss.clear()
	if _litter != null:
		_litter.visible_instance_count = 0


func frame_scars(delta: float, running: bool) -> void:
	if not Gfx.full or sim.forms.is_empty():
		return
	_tread_t += delta if running else 0.0
	if running:
		_drop_pikes(delta)
	if _tread_t > 0.1:
		# по одному загону за раз: топчуть однаково, хоч скільки кадрів і хоч скільки загонів
		_tread_t = 0.0
		_tread = (_tread + 1) % sim.forms.size()
		var f = sim.forms[_tread]
		var many: float = sim.forms.size() / 14.0
		if not f.gone:
			for b in f.blocks:
				var add: int = maxi(1, int((16.0 if b.role == "cav" else (8.0 if b.near else 5.0)) * many))
				for i in range(randi() % 6, b.n, 6):
					if b.pos[i].distance_squared_to(b.prev[i]) > 0.0002 or b.near:
						_stain(b.pos[i], 0, add)
	_wear_t += delta
	if nature.wear_new and _wear_t > 0.4:
		_wear_t = 0.0
		nature.wear_new = false
		nature.wear_tex.update(Image.create_from_data(nature.WEAR, nature.WEAR, false, Image.FORMAT_RG8, nature.wear))


## З пікою не втечеш: хто побіг, той її кидає. Зібрались — підібрали, що трапилось.
func _drop_pikes(delta: float) -> void:
	for v in units.vis:
		var b = v["b"]
		if b.role != "pike" or b.n == 0:
			continue
		var was: float = _toss.get(b, 0.0)
		if not b.f.routed:
			if was > 0.0:
				_toss[b] = 0.0
				for m: ShaderMaterial in [v["mats"][1], v["mats"][2]]:
					m.set_shader_parameter("tossed", 0.0)
			continue
		var now := minf(1.0, was + delta * TOSS)
		if now == was:
			continue
		_toss[b] = now
		for m: ShaderMaterial in [v["mats"][1], v["mats"][2]]:
			m.set_shader_parameter("tossed", now)
		for i in b.n:
			if b.seeds[i] >= was and b.seeds[i] < now and randf() < 0.5:
				drop_pike(b.pos[i], randf() * TAU)
