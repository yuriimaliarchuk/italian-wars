class_name ViewSigns
extends ViewPart
## Великі прапори над загонами. Місце й розмір кожного рахує накладка (overlay.gd) у точках екрана — так вони не лізуть одне на одного, —
## а полотнище й древко стоять у світі: мають глибину, гойдаються і темніють разом із битвою.
## Кожен прапор — дві сітки 1×1 у площині екрана: одиниця вузла дорівнює одній точці на відстані загону.

const Look := {"cross": 0.0, "saltire": 1.0, "swiss": 2.0, "triband": 3.0}
## Одного загону — один прапор. Ближче NEAR метрів — той, що в руках прапороносця, далі FAR — великий над загоном; між ними один згортається, другий розгортається.
const NEAR := 62.0
const FAR := 84.0
var live := false        # чи стоять великі прапори зараз: інтерфейс сховано або вид простий — справжні видно здалеку, як завжди
var _of := {}            # id загону → {root, cloth, pole, mat, pmat}
var _mesh: PlaneMesh


func _ready() -> void:
	_mesh = PlaneMesh.new()
	_mesh.orientation = PlaneMesh.FACE_Z
	_mesh.size = Vector2.ONE
	_mesh.subdivide_width = 16
	_mesh.subdivide_depth = 3
	_mesh.center_offset = Vector3(0.5, -0.5, 0.0)       # лівий верхній кут — у нулі


func _make(f) -> Dictionary:
	var q := {"root": Node3D.new()}
	add_child(q["root"])
	for k: String in ["pole", "cloth"]:
		var m := MeshInstance3D.new()
		m.mesh = _mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 16.0
		m.sorting_offset = 60.0 + (0.5 if k == "cloth" else 0.0)      # понад дим і понад своє древко
		var mat := _shader_mat("sign")
		m.material_override = mat
		q["root"].add_child(m)
		q[k] = m
		q[k + "_m"] = mat
	q["pole_m"].set_shader_parameter("kind", 9.0)
	var look: Array = f.def["flag"]
	q["cloth_m"].set_shader_parameter("tint", Color(look[0]))
	q["cloth_m"].set_shader_parameter("field", Color(look[1]))
	q["cloth_m"].set_shader_parameter("phase", float(f.id % 17) * 1.9)
	_of[f.id] = q
	return q


## rect — полотнище на екрані, foot — низ древка; edge — облямівка; white — загін тікає.
func put(f, rect: Rect2, foot: Vector2, edge: Color, edge_w: float, white: bool, alpha: float) -> void:
	var q: Dictionary = _of[f.id] if _of.has(f.id) else _make(f)
	var cam: Camera3D = lens.cam
	var basis := cam.global_transform.basis.orthonormalized()
	var d := maxf(1.0, -(cam.global_transform.affine_inverse() * to3(f.blocks[0].c, 1.0)).z)
	var per := 2.0 * d * tan(deg_to_rad(cam.fov) * 0.5) / get_viewport().get_visible_rect().size.y      # метрів в одній точці
	var root: Node3D = q["root"]
	root.global_transform = Transform3D(basis.scaled(Vector3.ONE * per), cam.project_position(rect.position, d))
	var pw := maxf(2.2, rect.size.y * 0.07)
	q["cloth"].transform = Transform3D(Basis.from_scale(Vector3(rect.size.x, rect.size.y, 1.0)), Vector3.ZERO)
	q["pole"].transform = Transform3D(Basis.from_scale(Vector3(pw, maxf(rect.size.y, foot.y - rect.position.y) + pw * 2.0, 1.0)), Vector3(-pw * 0.6, pw * 2.0, 0.0))
	var lum: float = snappedf(1.15 / maxf(0.5, scene.env.tonemap_exposure), 0.01)
	var now := [4.0 if white else Look.get(str(f.def["flag"][2]), 0.0), edge, edge_w, snappedf(rect.size.x / rect.size.y, 0.01), lum, alpha]
	if q.get("was") != now:          # матеріал чіпаємо, лише коли щось змінилось: прапорів десятки, а кадрів сотня на секунду
		q["was"] = now
		var m: ShaderMaterial = q["cloth_m"]
		m.set_shader_parameter("kind", now[0])
		m.set_shader_parameter("edge", edge)
		m.set_shader_parameter("edge_w", edge_w)
		m.set_shader_parameter("aspect", now[3])
		for k: String in ["cloth_m", "pole_m"]:
			q[k].set_shader_parameter("lum", lum)
			q[k].set_shader_parameter("alpha", alpha)
	root.visible = true
	root.set_meta("seen", true)
	for n: Node3D in [root, q["cloth"], q["pole"]]:
		n.force_update_transform()


## Справжній прапор у полі: здалеку його заступає великий. Той, що лежить на землі чи в руках ворога, видно завжди.
func furl(fl: Node3D, eye: Vector3) -> void:
	var k := 1.0
	if live and fl.rotation.x < 0.5:
		k = 1.0 - smoothstep(NEAR, FAR, fl.position.distance_to(eye))
	if k < 0.03:
		fl.visible = false
	var cloth: Node3D = fl.get_child(1)
	if absf(cloth.scale.x - k) > 0.01 and k >= 0.03:
		cloth.scale.x = k


## Кого цього кадру не поклали — того ховаємо.
func sweep() -> void:
	for id in _of:
		var root: Node3D = _of[id]["root"]
		root.visible = root.has_meta("seen")
		if root.visible:
			root.remove_meta("seen")
