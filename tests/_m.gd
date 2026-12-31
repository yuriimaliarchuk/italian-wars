extends Node
const M := preload("res://scripts/view/soldier_mesh.gd")
func _ready():
	for k in ["pike","shot","halberd","gendarme"]:
		var a := []
		for l in 4:
			var m: ArrayMesh = M.make(k,l)
			var n := 0
			for s in m.get_surface_count():
				var r = m.surface_get_arrays(s)
				n += (r[Mesh.ARRAY_INDEX].size() if r[Mesh.ARRAY_INDEX] != null and r[Mesh.ARRAY_INDEX].size()>0 else r[Mesh.ARRAY_VERTEX].size())/3
			a.append(n)
		print("M ",k," ",a)
	get_tree().quit()
