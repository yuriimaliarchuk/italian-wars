extends RefCounted
## Повтор бою. Кожен другий тик стискаємо в кадр: люди (модуль native), стан загонів, кулі, події.
## Перегляд нічого не рахує: він кладе записане назад у ту саму симуляцію, а показ малює її, як завжди.

const LIMIT := 7000             # більші битви не пишемо: забракне пам'яті
const FF := ["c", "face", "morale", "morale0", "fatigue", "moved", "charge_t", "engaged", "routed", "gone", "shaky", "run", "gallop", "order", "target", "tpart", "mode", "def", "breaking", "evading", "fire", "led", "kills", "xp", "merged", "close_in", "dest", "wide", "pack"]
const BF := ["f", "n", "c", "face", "aim", "hw", "hd", "lowered", "brace", "carry", "fear", "turn", "contact", "near", "react", "ammo", "gone_n", "last_fire", "target", "order", "cols", "flag_s", "flag_p"]
const SF := ["t", "rain", "fog", "night", "mud", "done"]

var sim
var ok := false                 # чи можна писати цей бій
var blocks: Array = []          # усі частини: їх склад за бій не міняється, лише загони, до яких вони належать
var frames: Array = []          # [стиснуті люди, розмір, лічильники, загони, частини, гармати, кулі, поле, мета, журнал]
var events: Array = []          # [тик, подія]
var tick := 0
var bytes := 0


func _init(s) -> void:
	sim = s
	ok = s.late.everyone().reduce(func(a, f): return a + f.men(), 0) <= LIMIT
	for f in s.late.everyone():
		blocks.append_array(f.blocks)
	blocks.append_array(s.late.everyone_staff())


func seconds() -> float:
	return frames.size() * 2 * sim.TICK


## Викликати після кожного тику, поки події ще не розібрані.
func add() -> void:
	if not ok:
		return
	for e in sim.events:
		events.append([tick, e])
	tick += 1
	if tick % 2 == 1:
		return
	var raw: PackedByteArray = sim.nat.pack(blocks)
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	bytes += z.size()
	var cnt := PackedInt32Array()
	var bl: Array = []
	var gn: Array = []
	for b in blocks:
		cnt.append(b.n)
		var r: Array = []
		for k in BF:
			r.append(b.get(k))
		bl.append(r)
		if not b.guns.is_empty():
			gn.append([b, b.guns.map(func(g): return float(g["yaw"]))])
	var fl: Array = []
	for f in sim.forms:
		var r: Array = [f, f.blocks.duplicate()]
		for k in FF:
			r.append(f.get(k))
		fl.append(r)
	var sf: Array = []
	for k in SF:
		sf.append(sim.get(k))
	frames.append([z, raw.size(), cnt, fl, bl, gn, sim.nat.shots_buffer(), sf, sim.goals.duplicate(true), sim.log.size()])


## Показати тик k: парний — просто кадр, непарний захований у наступному.
func show_tick(k: int) -> void:
	k = clampi(k, 1, frames.size() * 2)
	var i := (k + 1) / 2 - 1
	var fr: Array = frames[i]
	for r in fr[4].size():
		var b = blocks[r]
		for j in BF.size():
			b.set(BF[j], fr[4][r][j])
	sim.nat.unpack(blocks, fr[2], fr[0].decompress(fr[1], FileAccess.COMPRESSION_ZSTD), k % 2 == 1)
	sim.forms = []
	for r in fr[3]:
		var f = r[0]
		sim.forms.append(f)
		f.blocks = r[1].duplicate()
		for j in FF.size():
			f.set(FF[j], r[j + 2])
	for g in fr[5]:
		for q in g[1].size():
			g[0].guns[q]["yaw"] = g[1][q]
	for j in SF.size():
		sim.set(SF[j], fr[7][j])
	sim.goals = fr[8].duplicate(true)
	sim.goal = sim.goals[0] if not sim.goals.is_empty() else {}


func shots(k: int) -> PackedFloat32Array:
	return frames[clampi((k + 1) / 2 - 1, 0, frames.size() - 1)][6]


func log_size(k: int) -> int:
	return frames[clampi((k + 1) / 2 - 1, 0, frames.size() - 1)][9]
