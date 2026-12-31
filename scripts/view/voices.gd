class_name Voices
extends RefCounted
## Відгуки голосом: кого вибрали чи кому наказали, той гукає своєю мовою. Файли — assets/voices, список і репліки — ЧИТАЙ.md там само.
## Нема файла — мовчать. Бій про це нічого не знає: лише показ.

const BY_STAFF := {"spanish": "es", "swiss": "de", "landsknecht": "de", "reiter": "de", "french": "fr", "dutch": "nl", "swedish": "sv"}
## Гармаші, полководці й важка кіннота говорять мовою війська: її видно з прапора полководця.
const BY_FLAG := {"#efe2c0": "es", "#33489a": "fr", "#2f5f9a": "sv", "#d9781e": "nl"}
const HIRED := ["battery", "general", "gendarmes", "stradiots", "mounted_arquebus"]
const AGAIN := 4000        # мс: той самий загін тим самим не гукає частіше
const BREATH := 900        # мс: стільки попередній голос договорює, перш ніж його переб'ють

static var _last := {}
static var _at := -100000
static var _order := false      # останній голос був на наказ


## Мова загону: ключ "tongue" у битві чи в роді війська, далі військо, далі сам рід.
static func tongue(sim, f) -> String:
	if f.tongue != "":
		return f.tongue
	var root = f.parent if f.parent != null else f
	if root.unit in HIRED:
		for g in sim.forms:
			if g.side == f.side and g.is_gen:
				return BY_FLAG.get(str(g.def["flag"][0]) if g.def.get("flag") is Array else "", "de")
		if not root.def.has("staff"):
			for g in sim.forms:
				if g.side == f.side and g.def.has("staff"):
					return BY_STAFF.get(g.def["staff"], "de")
	return BY_STAFF.get(str(root.def.get("staff", "")), "de")


## Назви файлів від найточнішої: es_tercio_select, тоді спільна для роду — es_foot_select.
static func names(sim, f, what: String) -> Array:
	var root = f.parent if f.parent != null else f
	var kind := "guns" if f.is_guns() else ("horse" if f.is_cav() else "foot")
	var l := tongue(sim, f)
	return ["%s_%s_%s" % [l, root.unit, what], "%s_%s_%s" % [l, kind, what]]


## what: select, move, attack. Із кількох вибраних гукає найчисельніший. Повертає назву зіграного або "".
static func hail(sim, list: Array, what: String) -> String:
	var f = null
	for g in list:
		if g.active() and (f == null or g.men() > f.men()):
			f = g
	if f == null:
		return ""
	var now := Time.get_ticks_msec()
	var k := "%d %s" % [f.id, what]
	var order := what != "select"
	# наказ перебиває «хто тут?», а не навпаки
	if now - _at < BREATH and (_order or not order) or now - int(_last.get(k, -AGAIN)) < AGAIN:
		return ""
	var said: String = Snd.say(names(sim, f, what))
	if said != "":
		_at = now
		_order = order
		_last[k] = now
	return said


static func hush() -> void:
	_last = {}
	_at = -100000
