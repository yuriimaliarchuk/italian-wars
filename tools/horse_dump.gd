extends SceneTree
## Перший крок запікання коня: суглоби обох скелетів по кадрах → JSON. Далі tools/bake_horse.py, а наприкінці цей же файл із --save пише текстуру.
## Запуск — із bake_horse.py, окремо не потрібен.
# вимір коня: суглоби по кадрах, метри, морда в +z
var sk; var ap; var glob = []
func f(n, c):
	if n.is_class(c): return n
	for k in n.get_children():
		var r = f(k, c)
		if r: return r
	return null
func pose(an, t):
	var a = ap.get_animation(an); var loc = []
	for b in sk.get_bone_count(): loc.append(sk.get_bone_rest(b))
	for i in a.get_track_count():
		var b = sk.find_bone(a.track_get_path(i).get_concatenated_subnames())
		if b < 0: continue
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D: loc[b].origin = a.position_track_interpolate(i, t)
		elif a.track_get_type(i) == Animation.TYPE_ROTATION_3D: loc[b].basis = Basis(a.rotation_track_interpolate(i, t)) * Basis.from_scale(sk.get_bone_rest(b).basis.get_scale())
	glob.resize(loc.size())
	for b in loc.size():
		var p = sk.get_bone_parent(b); glob[b] = loc[b] if p < 0 else glob[p] * loc[b]
func _init():
	var ar = OS.get_cmdline_user_args()
	if ar[0] == "--save":
		var rows = JSON.parse_string(FileAccess.get_file_as_string(ar[1]))
		var im := Image.create(6, rows.size(), false, Image.FORMAT_RGBAH)
		for y in rows.size():
			for x in 6: im.set_pixel(x, y, Color(rows[y][x][0], rows[y][x][1], rows[y][x][2], 0.0))
		ResourceSaver.save(ImageTexture.create_from_image(im), "res://assets/anim/horse.res", ResourceSaver.FLAG_COMPRESS)
		quit()
		return
	var out = {}
	for q in [[ar[0], "w"], [ar[1], "q"]]:
		var g = q[0].ends_with("glb")
		var d = GLTFDocument.new() if g else FBXDocument.new(); var s = GLTFState.new() if g else FBXState.new()
		d.append_from_file(q[0], s); var n = d.generate_scene(s, 30.0); root.add_child(n)
		sk = f(n, "Skeleton3D"); ap = f(n, "AnimationPlayer")
		var X = Transform3D.IDENTITY; var p = sk
		while p and p is Node3D and p != root: X = p.transform * X; p = p.get_parent()
		var names = []
		for i in sk.get_bone_count(): names.append(sk.get_bone_name(i))
		var o = {"names": names, "clips": {}}
		var rest = []
		for i in sk.get_bone_count(): rest.append(_a(X * sk.get_bone_global_rest(i).origin))
		o["rest"] = rest
		for an in ap.get_animation_list():
			if "|" in an: continue
			var L = ap.get_animation(an).length; var fr = []
			for k in int(round(L * 30.0)) + 1:
				pose(an, k / 30.0); fr.append(range(glob.size()).map(func(j): return _a(X * glob[j].origin) + [_ang(X.basis.orthonormalized() * glob[j].basis.orthonormalized() * sk.get_bone_global_rest(j).basis.orthonormalized().inverse() * X.basis.orthonormalized().inverse())]))
			o["clips"][an] = {"len": L, "fr": fr}
		out[q[1]] = o; n.queue_free()
	FileAccess.open(ar[2], FileAccess.WRITE).store_string(JSON.stringify(out))
	quit()
func _a(v): return [v.x, v.y, v.z]
func _ang(b): return atan2(-b.z.y, b.z.z)
