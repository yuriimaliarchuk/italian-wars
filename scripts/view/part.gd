class_name ViewPart
extends Node3D
## Основа частини показу. view — сам показ (battle_view.gd): бій, час картинки, хто граємо; решта — сусідні частини.
## Частини одна одну не успадковують: чиє що, видно з виклику (units.upload(), field.show_zone()), а друкарську помилку ловить компілятор.
## Тут лише те, що треба всім: висота землі й дрібні помічники для сіток і матеріалів.

var view: BattleView
var relief: ViewRelief
var nature: ViewNature
var units: ViewUnits
var lens: ViewLens
var field: ViewField
var village: ViewVillage
var fort: ViewFort
var blaze: ViewBlaze
var intro: ViewIntro
var scene: ViewScene
var night: ViewNight
var scars: ViewScars
var signs: ViewSigns
var fx: ViewFx
var film: ViewFilm
var hand: ViewHand

var sim:
	get: return view.sim
var clock: float:
	get: return view.clock
var player_side: int:
	get: return view.player_side


func shown(f) -> bool:
	return view.shown(f)


const EXT := 450.0          # рельєф малюємо ширше, ніж поле бою


func to3(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, ground(p) + up, p.y)


func ground(p: Vector2) -> float:
	return sim.height_exact(p) + _roll(p)


## Пологі хвилі за межами поля, щоб обрій не був пласким.
func _roll(p: Vector2) -> float:
	var out := maxf(0.0, maxf(absf(p.x), absf(p.y)) - 290.0) / 160.0
	if not sim.sea.is_empty() and p.x < float(sim.sea[1]) + 60.0:
		out *= clampf((p.x - float(sim.sea[1])) / 60.0, 0.0, 1.0)
	return out * out * (9.0 + 6.0 * sin(p.x * 0.017) + 5.0 * cos(p.y * 0.021 + p.x * 0.006))


func _mat(c: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.roughness = 1.0
	return m


func _scatter_mm(mesh: Mesh, items: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	add_child(n)


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % path)
	return m


var _last_mm: MultiMeshInstance3D


func _mm(mesh: Mesh, mat: Material, count: int, colors := false, order := 0) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = colors
	mm.mesh = mesh
	if mesh is PrimitiveMesh:
		mesh.material = mat
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-460, -20, -460), Vector3(920, 80, 920))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.sorting_offset = order
	add_child(n)
	_last_mm = n
	return mm


static var flat_mats: Array = []        # матеріали позначок на землі: погода й ніч гасять їх разом

func _flat_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	flat_mats.append(weakref(m))
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = -1
	return m


## Смуга на землі вздовж відрізка.
func _strip(im: ImmediateMesh, a: Vector2, b: Vector2, w: float, col: Color, col2: Color) -> void:
	var nrm := (b - a).normalized().orthogonal() * w
	var n := maxi(1, int(a.distance_to(b) / 5.0))
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, float(i + 1) / n)
		# чотири висоти на клапоть, а не шість: кожна — окремий розрахунок рельєфу
		var a3 := to3(p, 0.16)
		var c3 := to3(q + nrm, 0.16)
		im.surface_set_color(col)
		im.surface_add_vertex(a3)
		im.surface_add_vertex(to3(q, 0.16))
		im.surface_set_color(col2)
		im.surface_add_vertex(c3)
		im.surface_set_color(col)
		im.surface_add_vertex(a3)
		im.surface_set_color(col2)
		im.surface_add_vertex(c3)
		im.surface_add_vertex(to3(p + nrm, 0.16))
