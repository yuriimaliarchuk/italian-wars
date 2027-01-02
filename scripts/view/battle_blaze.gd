class_name ViewBlaze
extends ViewPart
## Пожежа: хата, що горить (war.houses[i]["fire"] — мить, коли зайнялась): полум'я на даху, у вікнах, чорний дим за вітром і світло довкола.

const PER := 9               # язиків на хату
const MAX := 20             # хат
var _mm_f: MultiMesh
var _mat_f: ShaderMaterial
var _lamps := {}                # номер хати → ліхтар
var _next := 0.0


func frame_blaze() -> void:
	var on: Array = []
	for i in sim.houses.size():
		var t: float = sim.houses[i].get("fire", INF)
		if t <= sim.t and on.size() < MAX:
			on.append([i, sim.t - t])
	if on.is_empty():
		if _mm_f != null:
			_mm_f.visible_instance_count = 0
			for l in _lamps.values():
				l.visible = false
		return
	if _mm_f == null:
		_mat_f = _shader_mat("blaze")
		_mm_f = _mm(QuadMesh.new(), _mat_f, MAX * PER, false, 26)
	var k := 0
	for q in on:
		var h: Dictionary = sim.houses[q[0]]
		# розгоряється хвилину, горить, догоряє; зовсім не гасне до кінця бою
		var a: float = float(q[1]) * 2.0
		var hot := smoothstep(0.0, 45.0, a) * lerpf(1.0, 0.35, smoothstep(260.0, 480.0, a))
		var u := Vector2.from_angle(h["a"])
		var base := ground(h["p"])
		var rng := RandomNumberGenerator.new()
		rng.seed = 11 + int(q[0])
		for j in PER:
			var p: Vector2 = h["p"] + u * rng.randf_range(-0.48, 0.48) * float(h["l"]) + u.orthogonal() * rng.randf_range(-0.5, 0.5) * float(h["w"]) * (0.25 if j % 3 else 1.0)
			var up: float = float(h["h"]) * (rng.randf_range(1.55, 1.95) if j % 3 else rng.randf_range(0.5, 0.95))      # з-під гребеня й із вікон
			var s := rng.randf_range(3.6, 6.8) * hot * (1.0 if j < 3 + int(hot * 6.0) else 0.0)
			_mm_f.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(p.x, base + up, p.y)))
			_mm_f.set_instance_custom_data(k, Color(rng.randf(), s, 0, 0))
			k += 1
		if clock > _next:
			for j in 2:
				var p2: Vector2 = h["p"] + Vector2(randf_range(-3, 3), randf_range(-3, 3))
				units.puff(Vector3(p2.x, base + float(h["h"]) * 1.3 + randf() * 2.0, p2.y), randf_range(6.0, 11.0) * (0.4 + 0.6 * hot), randf_range(9.0, 15.0), 3)
		if not _lamps.has(q[0]) and _lamps.size() < 4:
			var l := OmniLight3D.new()
			l.light_color = Color("#ff8a3a")
			l.omni_range = 34.0
			l.position = Vector3(h["p"].x, base + float(h["h"]) + 3.0, h["p"].y)
			add_child(l)
			_lamps[q[0]] = l
		if _lamps.has(q[0]):
			_lamps[q[0]].visible = true
			_lamps[q[0]].light_energy = hot * (2.2 + 4.0 * sim.night) * (0.85 + 0.15 * sin(clock * 9.0 + q[0]))
	_mm_f.visible_instance_count = k
	if clock > _next:
		_next = clock + maxf(0.45, on.size() * 0.16)
