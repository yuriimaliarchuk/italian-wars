extends RefCounted
## Формація (терція, баталія, бригада…): кілька частин, спільні дух, втома, наказ і шикування.

const Block := preload("res://scripts/sim/block.gd")

var id := 0
var side := 0
var type := ""
var def := {}
var name := ""
var blocks: Array = []
var c := Vector2.ZERO
var face := Vector2(0, -1)
var mode := "battle"
var stance := "advance"
var n0 := 0

var order := "idle"            # idle, move, attack, hold
var dest := Vector2.ZERO
var dest_face := Vector2.ZERO
var target                      # ворожа формація
var run := false
var close_in := false           # атака врукопашну, а не вогнем
var fire := true

var morale := 90.0
var morale0 := 90.0
var fatigue := 0.0
var moved := 0.0                # секунди безперервного розгону
var charge_t := 0.0
var engaged := false
var flanked := 0.0             # наскільки боляче б'ють у бік чи тил: 0…1
var engage_t := 0.0
var think_t := 0.0
var free := true                # частини діють самі (battle_react.gd)
var routed := false
var gone := false
var radius := 20.0

var ai_t := 0.0
var ai_mode_t := 0.0
var ai_state := ""
var ai_side := 1.0
var ai_wait := 0.0             # скільки вже перестрілюємось
var salvos := 0
var quality := 1.0              # вишкіл цього дня: трохи краще чи гірше
var losses := {}                # причина → скільки впало
var kills := 0


func setup(i: int, s: int, spec: Dictionary, d: Dictionary) -> void:
	id = i
	side = s
	type = spec["type"]
	def = d.duplicate()
	for k in ["color", "flag"]:
		if spec.has(k):
			def[k] = spec[k]
	name = spec.get("name", d["name"])
	if spec.has("name"):
		def["short"] = name.left(3).to_upper()
	stance = spec.get("stance", "advance")
	c = Vector2(float(spec["x"]), float(spec["y"]) * (1.0 if s == 0 else -1.0))
	face = Vector2(0, -1.0 if s == 0 else 1.0)
	dest = c
	morale0 = float(spec.get("morale", d["morale"]))
	quality = randf_range(0.9, 1.1)
	morale = morale0
	for bd in d["blocks"]:
		var b := Block.new()
		b.setup(self, bd)
		blocks.append(b)
		n0 += b.n0
	set_mode(spec.get("mode", "battle"))
	for b in blocks:
		b.snap()


func set_mode(m: String) -> void:
	if not def["modes"].has(m):
		return
	mode = m
	var at: Dictionary = def["modes"][m]["at"]
	radius = 8.0
	for b in blocks:
		b.set_layout(at[b.id])
		b.react = ""
		b.foe = null
		b.flank = 0.0
		b.fire_t = maxf(b.fire_t, 2.0)
		radius = maxf(radius, b.off.length() + Vector2(b.hw, b.hd).length())


func md() -> Dictionary:
	return def["modes"][mode]


func men() -> int:
	var s := 0
	for b in blocks:
		s += b.n
	return s


func active() -> bool:
	return not routed and not gone


func is_cav() -> bool:
	return blocks[0].role == "cav"


func is_guns() -> bool:
	return blocks[0].role == "gun"


func right() -> Vector2:
	return Vector2(-face.y, face.x)


func has_shot() -> bool:
	for b in blocks:
		if b.role in ["shot", "musket"] and b.n > 0 and b.ammo > 0:
			return true
	return false


## Лад формації: середній по частинах, зважений людьми.
func cohesion() -> float:
	var s := 0.0
	var m := 0
	for b in blocks:
		s += b.order * b.n
		m += b.n
	return s / maxf(1.0, m)


func ranged_frac() -> float:
	var s := 0
	for b in blocks:
		if b.role in ["shot", "musket"]:
			s += b.n
	return float(s) / maxf(1.0, men())


func has_mode(m: String) -> bool:
	return def["modes"].has(m)


func state_label() -> String:
	if gone:
		return "утекли"
	if routed:
		return "тікають!"
	if engaged:
		return "у рукопашній"
	match order:
		"move": return "марш"
		"attack": return "атака" if close_in else "наступ"
		"hold": return "стоять"
	return "чекають"
