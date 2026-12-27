extends Node
## Картинки далеких бійців (assets/battle/far_*.png): знімаємо справжні моделі з 8 боків і під двома кутами.
## Треба вікно: xvfb-run -s "-screen 0 1280x1024x24" godot --path . res://tools/bake_sprites.tscn
## Ліва половина аркуша — усе, крім барви загону, права — куди лягає барва. Рядки: кут камери × бік; стовпці — FRAMES.
const Sculpt := preload("res://scripts/view/soldier_mesh.gd")
const FRAMES := [[0.0, -1.0], [1.0, 0.0], [1.0, 0.25], [1.0, 0.5], [1.0, 0.75], [3.2, -1.0], [3.62, -1.0], [-1.0, -1.0]]      # [дія, крок]; −1 — цілиться чи опустив спис
const PITCH := [0.35, 0.95]
const DIRS := 8
const KINDS := {"pike": 0, "shot": 1, "sword": 2, "halberd": 3, "gun": 4, "gendarme": 5, "reiter": 6}
const SS := 3

static func cell(kind: String) -> Vector2i:
	return Vector2i(80, 72) if KINDS[kind] >= 5 else Vector2i(48, 56)

static func size(kind: String) -> Vector2:
	return Vector2(cell(kind)) * (0.0475 if KINDS[kind] >= 5 else 0.05)

var vp := SubViewport.new()
var cam := Camera3D.new()


func _ready() -> void:
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	vp.add_child(cam)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.5, 0)
	sun.light_energy = 0.75
	vp.add_child(sun)
	for k in KINDS:
		await _kind(k)
	get_tree().quit()


func _shoot(mm: MultiMeshInstance3D, mat: ShaderMaterial, tint: Color) -> Image:
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("side_c", tint)      # шарф і перо теж фарбуються на місці
	mm.material_override = mat
	for i in 3:
		await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _kind(kind: String) -> void:
	var c := cell(kind)
	var s := size(kind)
	var id: int = KINDS[kind]
	var W := c.x * FRAMES.size()
	var out := Image.create(W * 2, c.y * DIRS * PITCH.size(), false, Image.FORMAT_RGBA8)
	vp.size = Vector2i(c.x * SS, c.y * SS)
	cam.size = s.x
	var hm := Image.create(4, 4, false, Image.FORMAT_RF)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/soldier.gdshader")
	mat.set_shader_parameter("kind", id)
	mat.set_shader_parameter("anim", load("res://assets/anim/men.res"))
	mat.set_shader_parameter("horse_anim", load("res://assets/anim/horse.res"))
	mat.set_shader_parameter("mocap", true)
	mat.set_shader_parameter("loose", 0.0)
	mat.set_shader_parameter("hmap", ImageTexture.create_from_image(hm))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Sculpt.make(kind, 1)
	mm.instance_count = 1
	mm.custom_aabb = AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))
	var nd := MultiMeshInstance3D.new()
	nd.multimesh = mm
	vp.add_child(nd)
	var seed_n := 0.31
	var off := (Vector2(fposmod(seed_n * 7.3, 1.0), fposmod(seed_n * 13.7, 1.0)) - Vector2(0.5, 0.5)) * 0.38
	for pi in PITCH.size():
		for d in DIRS:
			for fi in FRAMES.size():
				# камера дивиться вздовж −Z (кут −90°); бік d — на скільки боєць повернутий від погляду камери
				var a := -PI / 2.0 + d * TAU / DIRS
				var fw := Vector2.from_angle(a)
				var act: float = FRAMES[fi][0]
				var ph: float = FRAMES[fi][1]
				var special := act < 0.0
				if act >= 3.0 and id == 0:
					act += 1.0
				mat.set_shader_parameter("aim", 1.0 if special and id in [1, 6] else 0.0)
				mat.set_shader_parameter("aim_rank", Vector3(0, 0, 1))
				mat.set_shader_parameter("couch", 1.0 if special and id == 5 else 0.0)
				if special:
					act = 0.0 if id < 5 else 1.0
				var v := fw * (0.0 if ph < 0.0 and not (special and id >= 5) else (0.075 if id < 5 else 0.12))
				var p1 := -v / 2.0      # швидкість у шейдері — з різниці місць
				var b := PackedFloat32Array()
				b.resize(16)
				var p2 := Vector2.ZERO
				p1 = p2 - v
				var p0 := p1 - v
				b[0] = p1.x; b[8] = p1.y; b[3] = p2.x; b[11] = p2.y; b[1] = p0.x; b[9] = p0.y
				b[4] = a; b[12] = a; b[13] = act; b[14] = 0.0; b[15] = seed_n
				b[6] = maxf(0.0, ph) * TAU; b[7] = 0.0
				b[2] = 1.0 if act >= 3.0 else 0.0; b[10] = b[2]; b[5] = 0.0
				mm.buffer = b
				# m_pos при alpha=1: p1·0.5 + p2·0.5
				var at := (p1 + p2) * 0.5 + off
				var pit: float = PITCH[pi]
				cam.rotation = Vector3(-pit, 0, 0)
				var mid := Vector3(at.x, s.y * 0.40, at.y)
				cam.position = mid + cam.basis.z * 12.0
				var dark: Image = await _shoot(nd, mat, Color.BLACK)
				var light: Image = await _shoot(nd, mat, Color.WHITE)
				var A := Image.create(vp.size.x, vp.size.y, false, Image.FORMAT_RGBA8)
				var B := Image.create(vp.size.x, vp.size.y, false, Image.FORMAT_RGBA8)
				for y in vp.size.y:
					for x in vp.size.x:
						var q := dark.get_pixel(x, y)
						var w := light.get_pixel(x, y).srgb_to_linear()
						var z := q.srgb_to_linear()
						var m := maxf(0.0, (w.r - z.r + w.g - z.g + w.b - z.b) / 3.0)
						m = Color(m, m, m).linear_to_srgb().r
						A.set_pixel(x, y, q)
						B.set_pixel(x, y, Color(m, m, m, q.a))
				A.fix_alpha_edges(); B.fix_alpha_edges()
				A.resize(c.x, c.y, Image.INTERPOLATE_LANCZOS)
				B.resize(c.x, c.y, Image.INTERPOLATE_LANCZOS)
				var row: int = (pi * DIRS + d) * c.y
				out.blit_rect(A, Rect2i(Vector2i.ZERO, c), Vector2i(fi * c.x, row))
				out.blit_rect(B, Rect2i(Vector2i.ZERO, c), Vector2i(W + fi * c.x, row))
	nd.queue_free()
	out.save_png("res://assets/battle/far_%s.png" % kind)
	print("{", kind, " ", out.get_size())
