extends RefCounted
## Моделі, зліплені руками (Nomad Sculpt): файли models/<назва>.glb. Як ліпити — models/ЧИТАЙ.md.
## Колір беремо з точок моделі; чистий пурпур (#FF00FF) стає кольором загону. Одиниця — метр, лицем до +Z, як у models/mannequin.glb.

const DIR := "res://models/"
static var dir := DIR             # тести підставляють свою теку
static var _kept := {}


static func has(what: String) -> bool:
	return not points(what).is_empty()


## Усі варіанти речі: спершу зліплене для формації, далі для роду зброї, далі спільне. «head», «head_2», «head_3» — різні люди в одному строю.
static func variants(slot: String, folk: String, kind: String, most: int) -> Array:
	for tail: String in [folk, kind, ""]:
		var base := slot + ("_" + tail if tail != "" else "")
		if not has(base):
			continue
		var out: Array = [points(base)]
		for i in range(2, most + 1):
			if has("%s_%d" % [base, i]):
				out.append(points("%s_%d" % [base, i]))
		return out
	return []


## Чи є для цієї формації хоч щось своє (тоді їй потрібні окремі сітки).
static func for_folk(folk: String) -> bool:
	return folk != "" and ["head", "hat", "morion", "cabasset", "body"].any(func(q): return has("%s_%s" % [q, folk]))


## Файл — убір чи тіло бійця, а не річ на полі.
static func worn(what: String) -> bool:
	return what in ["mannequin", "hat", "morion", "cabasset"] or ["head", "body", "hat_", "morion_", "cabasset_"].any(func(q): return what.begins_with(q))


## {v, n, c, lods: [індекси, …]} — точки, нормалі, кольори (альфа — частка кольору загону) і чотири докладності. Нема файлу — порожньо.
static func points(what: String) -> Dictionary:
	if not _kept.has(what):
		_kept[what] = _read(what)
	return _kept[what]


static func forget() -> void:
	_kept = {}


static func _open(path: String) -> Node:
	if ResourceLoader.exists(path):
		return (load(path) as PackedScene).instantiate()
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	return doc.generate_scene(st) if doc.append_from_file(path, st) == OK else null


static func _read(what: String) -> Dictionary:
	var root := _open(dir + what + ".glb")
	if root == null:
		return {}
	var im := ImporterMesh.new()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for q: Node in [root] + root.find_children("*", "", true, false):
		var m: Mesh = null
		if q is MeshInstance3D:
			m = q.mesh
		elif q is ImporterMeshInstance3D:
			m = q.mesh.get_mesh()
		if m == null:
			continue
		var at := Transform3D.IDENTITY
		var up: Node = q
		while up is Node3D:
			at = up.transform * at
			up = up.get_parent()
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var base := v.size()
			var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var mat := m.surface_get_material(s) as BaseMaterial3D
			var paint: Color = mat.albedo_color if mat != null else Color.WHITE
			for i in pv.size():
				v.append(at * pv[i])
				n.append((at.basis * a[Mesh.ARRAY_NORMAL][i]).normalized() if a[Mesh.ARRAY_NORMAL] != null else Vector3.UP)
				# у glTF колір точок лінійний, у нас — як на екрані
				c.append(_dye((a[Mesh.ARRAY_COLOR][i] as Color).linear_to_srgb() if a[Mesh.ARRAY_COLOR] != null else paint))
			if a[Mesh.ARRAY_INDEX] == null:
				for i in pv.size(): ix.append(base + i)
			else:
				for i in a[Mesh.ARRAY_INDEX]: ix.append(base + i)
	root.free()
	if ix.is_empty():
		return {}
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(60.0, 25.0, [])
	# забагато трикутників — зблизька теж беремо спрощену: таких бійців на полі тисячі
	var lods: Array = [ix]
	for i in im.get_surface_lod_count(0):
		lods.append(im.get_surface_lod_indices(0, i))
	return {"v": v, "n": n, "c": c, "all": lods}


## Пурпур → сіре з часткою кольору загону: що світліший пурпур, то світліше сукно. Блакить (#00FFFF) → сталь: частка −1.
static func _dye(q: Color) -> Color:
	var top := maxf(q.g, q.b)
	if top > 0.15 and q.r < top * 0.25 and absf(q.g - q.b) < top * 0.25:
		return Color(top * 0.70, top * 0.72, top * 0.75, -1.0)
	var t := clampf((minf(q.r, q.b) - q.g) * 1.6 - 0.1, 0.0, 1.0)
	if t < 0.35:
		return Color(q.r, q.g, q.b, 0.0)
	var k := maxf(q.r, q.b) * 0.72
	return Color(k, k, k, t)


## Найдокладніша зі спрощених, що вкладається в стільки трикутників; нема такої — найгрубіша.
static func fit(m: Dictionary, most: int) -> PackedInt32Array:
	for l in m["all"]:
		if l.size() / 3 <= most:
			return l
	return m["all"][-1]


## Готова сітка для речі на полі.
static func prop(what: String) -> ArrayMesh:
	var m := points(what)
	if m.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = m["v"]
	arr[Mesh.ARRAY_NORMAL] = m["n"]
	arr[Mesh.ARRAY_COLOR] = m["c"]
	arr[Mesh.ARRAY_INDEX] = fit(m, 4000)
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return me
