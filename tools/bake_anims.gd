extends SceneTree
## Запікає анімації Mixamo (FBX) у текстуру для шейдера бійців: 12 кісток нашої ляльки × кадри, по два тексели на кістку
## (поворот-кватерніон і місце суглоба). Сирі FBX у репозиторій не кладемо: Adobe дозволяє лише вшивати їх у гру.
## Запуск: godot --headless --path . -s tools/bake_anims.gd -- --src=<тека з розпакованими FBX>
## Які кліпи брати й де в них удар — data/anims.json. Кістки й розміри — як у scripts/view/soldier_mesh.gd.

const B := ["Hips", "Spine", "Neck", "Head", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
var sk: Skeleton3D
var ap: AnimationPlayer
var ix := {}
var an := "mixamo_com"           # у збірках (ключ "anim") кліпів кілька в одному файлі


func _find(n: Node, c: String) -> Node:
	if n.is_class(c):
		return n
	for k in n.get_children():
		var r := _find(k, c)
		if r != null:
			return r
	return null


func _files(d: String, out: Dictionary) -> Dictionary:
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".fbx"):
			out[d.get_file().get_slice("-", 1).left(5) + "/" + f.get_basename()] = d + "/" + f
	for k in DirAccess.get_directories_at(d):
		_files(d + "/" + k, out)
	return out


# Mixamo: ліва рука на +x. У нашій моделі праворуч — +x, тож дзеркалимо
func _v(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, p.z)


func _m(b: Basis) -> Basis:
	var s := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return s * b * s


func _pt(k: String) -> Vector3:
	return _v(glob[ix[k]].origin)


## Поставити скелет у мить t. Поза скелета поза сценою не оновлюється, тож ланцюжок кісток рахуємо самі.
var glob: Array[Transform3D] = []

func _pose(t: float) -> void:
	var a := ap.get_animation(an)
	var loc: Array[Transform3D] = []
	for b in sk.get_bone_count():
		loc.append(sk.get_bone_rest(b))
	for i in a.get_track_count():
		var b := sk.find_bone(a.track_get_path(i).get_concatenated_subnames())
		if b < 0:
			continue
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D:
			loc[b].origin = a.position_track_interpolate(i, t)
		elif a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			loc[b].basis = Basis(a.rotation_track_interpolate(i, t))
	glob.resize(loc.size())
	for b in loc.size():
		var p := sk.get_bone_parent(b)
		glob[b] = loc[b] if p < 0 else glob[p] * loc[b]


## Наскільки кістка повернулась від Т-пози.
func _dl(k: String) -> Basis:
	return _m((glob[ix[k]].basis.orthonormalized() * sk.get_bone_global_rest(ix[k]).basis.orthonormalized().inverse())).orthonormalized()


static func along(d: Vector3, hint: Vector3) -> Basis:
	var x := (d.cross(hint) + Vector3(1e-5, 0, 0)).normalized()
	return Basis(x, d, x.cross(d))


func _init() -> void:
	var src := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.trim_prefix("--src=")
	var files := _files(src, {})
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/anims.json"))
	var rows: Array = []
	var table := {}
	for name in spec["clips"]:
		var q: Dictionary = spec["clips"][name]
		if not files.has(q["file"]):
			print("НЕМА ", q["file"], " серед ", files.keys().slice(0, 6))
			quit(1)
			return
		var r0 := rows.size()
		var tip := _clip(files[q["file"]], q, rows)
		table[name] = [r0, rows.size() - r0, float(q.get("hit", tip)), 1 if q.get("loop", false) else 0]
		print("%-14s %3d кадрів, найшвидша мить %.2f" % [name, rows.size() - r0, tip])
	var im := Image.create(24, rows.size(), false, Image.FORMAT_RGBAH)
	for y in rows.size():
		for x in 24:
			im.set_pixel(x, y, rows[y][x])
	DirAccess.make_dir_recursive_absolute("res://assets/anim")
	ResourceSaver.save(ImageTexture.create_from_image(im), "res://assets/anim/men.res", ResourceSaver.FLAG_COMPRESS)
	# де який кліп у текстурі — одразу сталими для шейдера: рядок, кадрів, частка удару, чи кругова
	var f := FileAccess.open("res://shaders/anim_clips.gdshaderinc", FileAccess.WRITE)
	f.store_string("// Пише tools/bake_anims.gd з data/anims.json, руками не правити.\n")
	for k in table:
		var q: Array = table[k]
		f.store_string("const vec4 %s = vec4(%d.0, %d.0, %.3f, %d.0);\n" % [k.to_upper(), q[0], q[1], q[2], q[3]])
	print("рядків ", rows.size())
	quit()


func _clip(path: String, q: Dictionary, rows: Array) -> float:
	var d := FBXDocument.new()
	var s := FBXState.new()
	d.append_from_file(path, s)
	var n := d.generate_scene(s, 30.0)
	root.add_child(n)
	sk = _find(n, "Skeleton3D")
	ap = _find(n, "AnimationPlayer")
	ix = {}
	for b in B:
		ix[b] = maxi(sk.find_bone("mixamorig_" + b), sk.find_bone("mixamorig" + b))
	an = q.get("anim", "mixamo_com")
	var len := ap.get_animation(an).length
	var t0 := float(q.get("from", 0.0))
	var t1 := float(q.get("to", len))
	var loop: bool = q.get("loop", false)
	var cnt := maxi(2, int(round((t1 - t0) * 30.0)) + (0 if loop else 1))
	var k := 0.95 / _v(sk.get_bone_global_rest(ix["Hips"]).origin).y      # їхній зріст → наш
	var ankle := sk.get_bone_global_rest(ix["LeftFoot"]).origin.y * k
	# де стегна спершу й наприкінці: зсув, який робить симуляція, прибираємо
	_pose(t0)
	var h0 := _pt("Hips") * k
	_pose(t1)
	var h1 := _pt("Hips") * k
	var keep: bool = q.get("travel", false)
	var best := 0.0
	var hit := 0.5
	var was := Vector3.INF
	for i in cnt:
		var u := float(i) / (cnt if loop else cnt - 1)
		_pose(t0 + (t1 - t0) * u)
		var row: Array = []
		var hip := _pt("Hips") * k
		var drift := h0.lerp(h1, u) if not keep else h0
		hip -= Vector3(drift.x, 0.0, drift.z)
		var lunge := float(q.get("lunge", 1.0))
		hip = Vector3(hip.x * lunge, hip.y, hip.z * lunge)
		var pel := _dl("Hips")
		# тулуб: від стегон до шиї, розворот — за плечима
		var y := (_pt("Neck") - _pt("Hips")).normalized()
		var x := (_pt("RightArm") - _pt("LeftArm")).normalized()
		x = (x - y * x.dot(y)).normalized()
		var tor := Basis(x, y, x.cross(y))
		var joints: Array = [[tor, hip]]
		joints.append([_dl("Head"), hip + tor * Vector3(0, 0.55, 0)])
		# ноги нашої довжини; кістки нашої ноги дивляться вниз
		var legs: Array = []
		var low := INF
		for sd in ["Left", "Right"]:
			var hj := hip + pel * Vector3(-0.105 if sd == "Left" else 0.105, -0.02, 0)
			var a := (_pt(sd + "Leg") - _pt(sd + "UpLeg")).normalized()
			var b := (_pt(sd + "Foot") - _pt(sd + "Leg")).normalized()
			var za: Vector3 = _dl(sd + "UpLeg") * Vector3(0, 0, 1)
			var zb: Vector3 = _dl(sd + "Leg") * Vector3(0, 0, 1)
			var kn := hj + a * 0.41
			legs.append([along(-a, za), hj, along(-b, zb), kn])
			low = minf(low, (kn + b * 0.42).y)
		# ступні — на землі там, де вони на землі в записі
		var srclow := minf(_pt("LeftFoot").y, _pt("RightFoot").y) * k - ankle + 0.10
		var fix := (maxf(srclow, 0.06) - low) * smoothstep(0.35, 0.6, hip.y)
		for j in joints:
			j[1].y += fix
		for l in legs:
			joints.append([l[0], l[1] + Vector3(0, fix, 0)])
			joints.append([l[2], l[3] + Vector3(0, fix, 0)])
		var hand := {}
		for sd in ["Left", "Right"]:
			var sh: Vector3 = joints[0][1] + tor * Vector3(-0.205 if sd == "Left" else 0.205, 0.46, 0)
			var a := (_pt(sd + "ForeArm") - _pt(sd + "Arm")).normalized()
			var b := (_pt(sd + "Hand") - _pt(sd + "ForeArm")).normalized()
			var el := sh + a * 0.285
			var fw: Vector3 = _dl(sd + "Hand") * Vector3(0, 0, 1)
			joints.append([along(-a, fw), sh])
			joints.append([along(-b, fw), el])
			hand[sd] = el + b * 0.275
		# зброя виходить із кулака з боку великого пальця; рушниця лежить від правої руки до лівої
		var wd: Vector3 = _dl("RightHand") * Vector3(0, 0, 1)
		if q.get("weapon", "") == "gun":
			wd = (_pt("LeftHand") - _pt("RightHand")).normalized()
		elif q.get("weapon", "") == "up":
			wd = Vector3(-0.06, 1.0, 0.10)
		elif q.get("weapon", "") == "two":
			var two := (_pt("RightHand") - _pt("LeftHand"))
			if two.length() * k < 0.45:
				wd = (two.normalized() * 1.5 + wd).normalized()
		wd = wd.normalized()
		# полеглий: клинок лягає на землю, а не крізь неї
		if keep and hand["Right"].y + wd.y * 0.95 < 0.04:
			wd = Vector3(wd.x, 0.0, wd.z).normalized() * sqrt(1.0 - pow(minf(0.9, absf((0.04 - hand["Right"].y) / 0.95)), 2.0)) + Vector3.UP * clampf((0.04 - hand["Right"].y) / 0.95, -0.9, 0.9)
		joints.append([along(wd, Vector3.UP if absf(wd.y) < 0.75 else Vector3(0, 0, 1)), hand["Right"]])
		# щит на передпліччі, лицем від нього
		var out: Vector3 = (_dl("LeftForeArm") * Vector3(0, 1, 0)).normalized()
		var fa: Vector3 = (_pt("LeftHand") - _pt("LeftForeArm")).normalized()
		var sx := fa.cross(out).normalized()
		joints.append([Basis(sx, out.cross(sx), out), hand["Left"]])
		var yaw := Basis(Vector3.UP, deg_to_rad(float(q.get("yaw", 0.0))))
		for j in joints:
			j[0] = yaw * j[0]
			j[1] = yaw * j[1]
			var qt := Quaternion((j[0] as Basis).orthonormalized())
			var p: Vector3 = j[1]
			row.append(Color(qt.x, qt.y, qt.z, qt.w))
			row.append(Color(p.x, p.y, p.z, 0.0))
		rows.append(row)
		var tp: Vector3 = hand["Right"] + wd * 0.8
		if was != Vector3.INF and tp.distance_to(was) > best and u > 0.1 and u < 0.9:
			best = tp.distance_to(was)
			hit = u
		was = tp
	n.queue_free()
	return hit
