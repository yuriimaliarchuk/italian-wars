extends SceneTree
## Манекен для Nomad Sculpt: голова й тулуб бійця без убору, у тих самих метрах, що й у грі.
## godot --headless --path . -s tools/mannequin.gd   → models/mannequin.glb

func _init() -> void:
	var S = load("res://scripts/view/soldier_mesh.gd")
	var m = S.new()
	m.who = "captain"              # без убору й зброї
	m._man("shot")
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var map := {}
	for t in range(0, m.ix.size(), 3):
		# лише голова, тулуб і ноги; руки в грі висять на своїх кістках. Борода й чуприна — не в кожного
		if [0, 1, 2].any(func(k): return int(m.uv[m.ix[t + k]].x) > S.RSHIN or int(m.uv[m.ix[t + k]].y) != 0):
			continue
		for k in 3:
			var i: int = m.ix[t + k]
			if not map.has(i):
				map[i] = v.size()
				v.append(m.v[i])
				n.append(m.nn[i])
				c.append(Color(m.cc[i].r, m.cc[i].g, m.cc[i].b).srgb_to_linear())
			ix.append(map[i])
	# обхід трикутників — назовні
	for i in range(0, ix.size(), 3):
		if (v[ix[i + 1]] - v[ix[i]]).cross(v[ix[i + 2]] - v[ix[i]]).dot(n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]) > 0.0:
			var s := ix[i + 1]
			ix[i + 1] = ix[i + 2]
			ix[i + 2] = s
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	me.surface_set_material(0, mat)
	var root := Node3D.new()
	root.name = "mannequin"
	var q := MeshInstance3D.new()
	q.name = "mannequin"
	q.mesh = me
	root.add_child(q)
	q.owner = root
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_scene(root, st)
	print("манекен: %d трикутників, %s" % [ix.size() / 3, error_string(doc.write_to_filesystem(st, "res://models/mannequin.glb"))])
	root.free()
	quit()
