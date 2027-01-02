extends PanelContainer
## Права панель редактора: вибрана річ або, коли не вибрано нічого, сама битва.

const Style := preload("res://scripts/ui/style.gd")
const Doc := preload("res://scripts/editor/map_doc.gd")
const Lib := preload("res://scripts/sim/library.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const MOODS := {"overcast": "Похмурий день", "morning": "Ранок", "clear": "Ясний день", "evening": "Надвечір'я", "dusk": "Захід сонця"}
const SKIES := {"": "Суха", "rain": "Дощ", "fog": "Ранковий туман", "change": "Мінлива", "dusk": "Смеркає", "night": "Ніч"}
const XP := ["Новобранці", "Звичайні", "Бувалі", "Ветерани"]
var ed: MapEditor
var _v: VBoxContainer
var _sc: ScrollContainer
var _spec = null                # той самий словник: після «скасувати» він уже інший, хоч би й рівний
var _busy := false              # тягнуть повзунок: панель не чіпати
var _shown = null               # що саме показано: перебудовуємо, лише коли змінилось


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -318
	offset_right = -8
	offset_top = 58
	offset_bottom = -46
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_sc)


## Наступного разу перемалювати, хоч би й нічого не змінилось: змінились файли.
func forget() -> void:
	_shown = null


func fill() -> void:
	var o = ed.doc.of(ed.sel)
	var now := [ed.sel.duplicate(), ed.doc.spec.hash(), ed.doc.key]
	if _busy or now == _shown and is_same(_spec, ed.doc.spec):
		return
	var at := _sc.scroll_vertical if _shown != null and _shown[0] == ed.sel else 0
	_shown = now
	_spec = ed.doc.spec
	if _v != null:
		_sc.remove_child(_v)
		_v.queue_free()
	_v = VBoxContainer.new()
	_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_v.add_theme_constant_override("separation", 6)
	_sc.add_child(_v)
	if o == null:
		_battle()
	else:
		_head(ed.doc.title(ed.sel, Battle.FORMS))
		call("_" + str(ed.sel[0]), o)
		_v.add_child(HSeparator.new())
		var h := HBoxContainer.new()
		_v.add_child(h)
		if not ed.sel[0] in Doc.ONE:
			ed._button(h, "Ще одна така", "⌘D", ed.twin_sel).size_flags_horizontal = SIZE_EXPAND_FILL
		ed._button(h, "Прибрати", "Delete", ed.remove_sel).size_flags_horizontal = SIZE_EXPAND_FILL
	(func(): _sc.scroll_vertical = at).call_deferred()


# ---------- Рядки ----------

func _head(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 20)
	_v.add_child(l)


func _small(t: String, col := Style.INK) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", col)
	_v.add_child(l)
	return l


## put(значення) пише в карту; what — які шари поля зачеплено.
func _num(t: String, val: float, lo: float, hi: float, step: float, what: int, put: Callable, unit := "") -> void:
	var l := _small("")
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.set_value_no_signal(clampf(val, lo, hi))
	s.scrollable = false
	s.focus_mode = Control.FOCUS_NONE
	var say := func(x: float): l.text = "%s: %s%s" % [t, str(snappedf(x, 0.1)).trim_suffix(".0"), unit]
	say.call(val)
	s.value_changed.connect(func(x: float):
		say.call(x)
		put.call(x)
		if what & MapField.ARMY == 0:
			ed.field.live(ed.doc.spec, what))
	s.drag_started.connect(func():
		_busy = true
		get_viewport().gui_release_focus())
	s.drag_ended.connect(func(_c):
		_busy = false
		ed.done.call_deferred(what))
	_v.add_child(s)


func _text(t: String, val: String, what: int, put: Callable, tall := false) -> void:
	_small(t)
	var e: Control = TextEdit.new() if tall else LineEdit.new()
	e.text = val
	for k in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#f7eed6")
		sb.border_color = Style.INK if k == "normal" else Style.GOLD
		sb.set_border_width_all(1 if k == "normal" else 2)
		sb.set_corner_radius_all(3)
		sb.set_content_margin_all(6)
		e.add_theme_stylebox_override(k, sb)
	for k in ["font_color", "caret_color"]:
		e.add_theme_color_override(k, Style.INK)
	e.add_theme_font_size_override("font_size", 15)
	if tall:
		e.custom_minimum_size.y = 84
		e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	else:
		e.text_submitted.connect(func(_x): e.release_focus())
	e.focus_exited.connect(func():
		if e.is_inside_tree() and e.text != val:
			put.call(e.text.strip_edges())
			ed._commit()
			ed.done.call_deferred(what))
	_v.add_child(e)


func _pick(t: String, names: Array, ids: Array, now, what: int, put: Callable) -> void:
	_small(t)
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.fit_to_longest_item = false
	b.clip_text = true
	for n in names:
		b.add_item(str(n))
	b.select(ids.find(now))
	b.item_selected.connect(func(i: int):
		get_viewport().gui_release_focus()
		put.call(ids[i])
		ed.done.call_deferred(what))
	_v.add_child(b)


# ---------- Що можна міняти ----------

func _hill(o: Dictionary) -> void:
	_num("Висота", o["h"], -12, 30, 0.5, MapField.LAND, func(x): o["h"] = x, " м")
	_num("Широчінь", o["r"], 12, 160, 1, MapField.LAND, func(x): o["r"] = x, " м")
	if float(o["h"]) < 0.0:
		_small("Від'ємна висота — улоговина.")


func _ravine(o: Dictionary) -> void:
	_num("Ширина", o["w"], 4, 25, 0.5, MapField.LAND, func(x): o["w"] = x, " м")
	_num("Глибина", o["d"], 1, 8, 0.1, MapField.LAND, func(x): o["d"] = x, " м")
	_small("Стрій у яру ламається й сповільнюється. Води нема: це сухе річище з осокою.")


func _river(o: Dictionary) -> void:
	_num("Ширина", float(o["w"]) * 2.0, 12, 50, 1, MapField.LAND, func(x): o["w"] = x / 2.0, " м")
	if not o.has("fords"): o["fords"] = []
	_num("Бродів", o["fords"].size(), 0, 5, 1, MapField.LAND, func(x):
		while o["fords"].size() > int(x): o["fords"].pop_back()
		while o["fords"].size() < int(x):
			var a: Array = o["pts"][0]
			var b: Array = o["pts"][-1]
			var k: float = (o["fords"].size() + 0.5) / 5.0
			o["fords"].append([roundf(lerpf(a[0], b[0], k)), roundf(lerpf(a[1], b[1], k)), 26]))
	_small("Поза бродом вода глибока: кіннота й гармати майже не пройдуть, піхота розсиплеться. Броди комп'ютер шукає сам.")


func _ditch(o: Dictionary) -> void:
	_num("Ширина", o["w"], 2, 12, 0.5, MapField.LAND, func(x): o["w"] = x, " м")
	_small("Вал насипано з нижнього боку: рів для тих, хто знизу. На полі він один.")


func _village(o: Dictionary) -> void:
	_num("Розмір", o["r"], 14, 70, 1, MapField.LAND, func(x): o["r"] = x, " м")
	var n := [o["houses"].size()]
	_num("Хат", n[0], 1, 16, 1, MapField.LAND, func(x):
		n[0] = int(x)
		ed.doc.settle(ed.sel, n[0]))
	ed._button(_v, "Розставити хати наново", "Щоразу інакше", func():
		ed.doc.settle(ed.sel, n[0])
		ed.done(MapField.LAND))
	_small("Кожну хату можна посунути окремо.")


func _house(o: Array) -> void:
	_num("Поворот", fposmod(float(o[2]), 360.0), 0, 359, 1, MapField.THINGS, func(x): o[2] = x, "°")
	_pick("Що це", ["Хата", "Церква"], ["house", "church"], o[3] if o.size() > 3 else "house", MapField.THINGS, func(x):
		o.resize(3)
		if x == "church": o.append("church"))


func _forest(o: Dictionary) -> void:
	_num("Розмір", o["r"], 6, 90, 1, MapField.LAND, func(x): o["r"] = x, " м")


func _marsh(o: Dictionary) -> void:
	_num("Розмір", o["r"], 12, 90, 1, MapField.LAND, func(x): o["r"] = x, " м")
	_small("Мокре й без дощу. Кіннота й гармати майже не проходять, піхота йде вдвічі повільніше, стрій розладнується. Комп'ютер його обходить. Кілька поруч зливаються в одне.")


func _work(o: Dictionary) -> void:
	_pick("Що це", Doc.WORKS.values(), Doc.WORKS.keys(), o["kind"], MapField.THINGS, func(x): o["kind"] = x)
	_small({"wall": "Добре закриває від куль.", "gabions": "Закривають від куль, поставлені для гармат.", "hedge": "Трохи закриває від куль.", "stakes": "Спиняють кіннотний удар."}.get(o["kind"], ""))


func _sea(o: Array) -> void:
	_num("Приплив або відплив", float(o[1]) - float(o[0]), -90, 90, 5, MapField.LAND, func(x):
		o[1] = float(o[0]) + x
		o[2] = 420 if x != 0.0 else 1, " м")
	_small("Вода завжди ліворуч. Більше нуля — море наступає, менше — відходить, за сім хвилин бою.")


func _goal(o: Dictionary) -> void:
	_text("Назва", o["name"], 0, func(x): o["name"] = x if x != "" else "Мета")
	_pick("Чия на початку", ["Нічия"] + ed.doc.spec["sides"], [-1, 0, 1], int(o["owner"]), 0, func(x): o["owner"] = x)
	_num("Радіус", o["r"], 10, 60, 1, 0, func(x): o["r"] = x, " м")
	_num("Бій триває щонайбільше", float(o.get("limit", 480)) / 60.0, 3, 20, 1, 0, func(x): o["limit"] = x * 60.0, " хв бою")


## Додаткова мета. Вага: 100 % — досить самої її, 50 % — удвічі повільніше за головну; мети в одних руках додаються.
func _aim(o: Dictionary) -> void:
	_text("Назва", o["name"], 0, func(x): o["name"] = x if x != "" else "Мета")
	_pick("Чия на початку", ["Нічия"] + ed.doc.spec["sides"], [-1, 0, 1], int(o.get("owner", -1)), 0, func(x): o["owner"] = x)
	_num("Радіус", o["r"], 10, 60, 1, 0, func(x): o["r"] = x, " м")
	_num("Вага", float(o.get("w", 0.5)) * 100.0, 10, 100, 5, 0, func(x): o["w"] = x / 100.0, " %")


func _prop(o: Array) -> void:
	while o.size() < 5:
		o.append(1.0 if o.size() == 4 else 0.0)
	_num("Поворот", fposmod(float(o[3]), 360.0), 0, 359, 1, MapField.THINGS, func(x): o[3] = x, "°")
	_num("Розмір", o[4], 0.2, 5, 0.1, MapField.THINGS, func(x): o[4] = x, "×")


func _unit(o: Dictionary) -> void:
	var fo: Dictionary = Battle.era(o["type"], int(ed.doc.spec.get("year", 0)))
	var ts: Array = Battle.FORMS.keys().filter(func(k): return not str(k).begins_with("_"))
	_text("Назва", o.get("name", ""), MapField.ARMY, func(x):
		if x == "": o.erase("name")
		else: o["name"] = x)
	_pick("Рід війська", ts.map(func(k): return Battle.FORMS[k]["name"]), ts, o["type"], MapField.ARMY, func(x):
		o["type"] = x
		for k in ["mode", "morale", "disc", "pikes", "pic", "tongue", "set"]: o.erase(k))
	var ns: Array = Doc.NATIONS.keys()
	var mine = null if o.has("flag") or o.has("color") else ""
	for n in ns:
		if o.get("flag") == Doc.NATIONS[n][1] and o.get("color") == Doc.NATIONS[n][0]:
			mine = n
	_pick("Чиї прапори", ["Звичні для цього роду"] + ns, [""] + ns, mine, MapField.ARMY, func(x):
		if x == "":
			o.erase("color")
			o.erase("flag")
			return
		o["color"] = Doc.NATIONS[x][0]
		o["flag"] = Doc.NATIONS[x][1].duplicate()
		ed.doc.nation[ed.sel[1]] = x)
	_pick("Сторона", ed.doc.spec["sides"], [0, 1], ed.sel[1], MapField.ARMY, func(x):
		ed.doc.spec["army%d" % ed.sel[1]].erase(o)
		ed.doc.spec["army%d" % x].append(o)
		ed.sel = ["unit", x, ed.doc.spec["army%d" % x].size() - 1])
	_pick("Шикування", fo["modes"].values().map(func(m): return m["name"]), fo["modes"].keys(), o.get("mode", fo.get("mode", "battle")), MapField.ARMY, func(x): o["mode"] = x)
	_pick("Що робить на початку", ["Наступає", "Стоїть на місці"], ["advance", "hold"], o.get("stance", "advance"), MapField.ARMY, func(x): o["stance"] = x)
	_num("Куди стоїть: від ворога праворуч", float(o.get("turn", 0)), -180, 180, 15, MapField.ARMY, func(x):
		o["turn"] = x
		if x == 0.0: o.erase("turn"), "°")
	_num("Підкріплення: надходить на секунді (0 — стоїть від початку)", float(o.get("later", 0)), 0, 400, 5, MapField.ARMY, func(x):
		o["later"] = x
		if x == 0.0: o.erase("later"), " с")
	_pick("Досвід", XP, [0, 1, 2, 3], int(o.get("xp", 1)), MapField.ARMY, func(x): o["xp"] = x)
	_num("Бойовий дух", o.get("morale", fo["morale"]), 20, 180, 1, MapField.ARMY, func(x): o["morale"] = x)
	# люди: однакові частини (чотири рукави) міняємо разом
	var full: Dictionary = Lib.patch(fo, o.get("set", {}))
	var same := {}
	for b in full["blocks"]:
		var q := "%s %d" % [b["role"], b["n"]]
		same[q] = same.get(q, []) + [b]
	for q in same:
		var ids: Array = same[q].map(func(b): return b["id"])
		var n := int(same[q][0]["n"])
		var called: String = {"cav": "Вершники", "gun": "Гармати"}.get(same[q][0]["role"], Battle.FORMS["_parts"].get(same[q][0]["role"], {}).get("name", same[q][0]["role"]))
		_num(called + ("" if ids.size() == 1 else ", %d по" % ids.size()), n, 1, maxf(12.0, n * 2.5), 1, MapField.ARMY, func(x): Doc.set_men(o, ids, int(x)))
	if o.has("set"):
		ed._button(_v, "Вернути звичайну кількість", "Прибрати поправки цього загону", func():
			o.erase("set")
			ed.done(MapField.ARMY))
	ed._button(_v, "Зробити окремим родом війська…", "Новий файл у data/units: з'явиться в списку ліворуч і годиться для інших битв", ed.unit_as_new)


const FAR := {1.0: "Гори", 0.45: "Пагорби", 0.15: "Рівнина"}

## Що видно за краєм поля.
func _far(s: Dictionary) -> void:
	var now: float = s.get("peaks", 1.0)
	var near: float = FAR.keys().reduce(func(a, b): return b if absf(b - now) < absf(a - now) else a)
	_pick("Обрій", FAR.values(), FAR.keys(), near, MapField.LAND, func(x): s["peaks"] = x)


const WORDS := {"walls": "мури", "mine": "порохова міна", "lanes": "дороги", "peaks": "обрій", "hills": "пагорби", "ravines": "яри", "rivers": "річки", "ditch": "рів", "sea": "море", "villages": "села", "forests": "гаї", "marshes": "болота", "works": "укриття", "props": "речі"}

## Лише поле: без військ і сторін.
func _field_only() -> void:
	var s: Dictionary = ed.doc.spec
	_head("Поле")
	_text("Назва", s["name"], 0, func(x): s["name"] = x if x != "" else "Поле")
	_text("Нотатка", s.get("desc", ""), 0, func(x): s["desc"] = x, true)
	_far(s)
	_small("Це місцевість без битви. Військо тут можна поставити лише на пробу: у файл поля воно не пишеться.")
	if ed.doc.key != "":
		var on: Array = Lib.users(ed.doc.key)
		_small("Битви на ньому: " + (", ".join(on.map(func(k): return Lib.title("battles", k))) if not on.is_empty() else "поки жодної"))
		if not on.is_empty():
			_small("Збережеш — земля зміниться в усіх.", Color("#8a5a10"))
		ed._button(_v, "Нова битва на цьому полі", "", func(): ed._safe(func(): ed.battle_on(ed.doc.key)))
		ed._button(_v, "Видалити файл", "У кошик", ed.delete_map)


## На якому полі стоїть битва.
func _ground(s: Dictionary) -> void:
	var ks: Array = Lib.sorted("maps", Battle.BATTLES.get("_order", []))
	_pick("Поле", ["Своє, лише в цій битві"] + ks.map(func(k): return Lib.title("maps", k)), [""] + ks, s.get("map", ""), MapField.ALL, func(x): ed.doc.stand_on(x))
	var odd: Array = ed.doc.strays()
	if not odd.is_empty():
		_small("Тут не так, як у полі: %s. Це збережеться лише в цій битві." % ", ".join(odd.map(func(k): return WORDS[k])), Color("#8a5a10"))
		ed._button(_v, "Записати зміни в саме поле", "Земля зміниться в усіх битвах на ньому", ed.push_field)
		ed._button(_v, "Вернути, як у полі", "", func():
			ed.doc.stand_on(s["map"])
			ed.done(MapField.ALL))
	ed._button(_v, "Зберегти землю як нове поле…", "Щоб ставити на ній інші битви", ed.field_as_new)


func _battle() -> void:
	if ed.doc.kind == "maps":
		_field_only()
		return
	var s: Dictionary = ed.doc.spec
	_head("Битва")
	_ground(s)
	_text("Назва", s["name"], 0, func(x): s["name"] = x if x != "" else "Без назви")
	_text("Про що вона", s.get("desc", ""), 0, func(x): s["desc"] = x, true)
	_num("Рік", s.get("year", 1520), 1490, 1650, 1, MapField.ARMY, func(x): s["year"] = x)
	_small("Від року залежить, як вишикувані й озброєні загони.")
	_pick("Швейцарці й ландскнехти", ["Як усі", "«Погана війна»: без пощади"], [false, true], bool(s.get("bad_war", false)), 0, func(x):
		s["bad_war"] = x
		if not x: s.erase("bad_war"))
	_pick("Заскочені зненацька", ["Ніхто"] + s["sides"], [-1, 0, 1], int(s.get("surprise", -1)), 0, func(x):
		s["surprise"] = x
		if x < 0: s.erase("surprise"))
	_small("Заскоченим нема часу розставлятись: бій починається, як стояли.")
	_pick("Час дня", MOODS.values(), MOODS.keys(), s.get("mood", "overcast"), MapField.SKY, func(x): s["mood"] = x)
	_far(s)
	var sky = null
	for k in SKIES:
		if JSON.stringify(s.get("weather", [])) == JSON.stringify(_sky(k)):
			sky = k
	_pick("Погода", SKIES.values(), SKIES.keys(), sky, MapField.SKY, func(x):
		s["weather"] = _sky(x)
		if x == "": s.erase("weather"))
	for i in 2:
		_v.add_child(HSeparator.new())
		_text("Сторона %s" % ("знизу" if i == 0 else "згори"), s["sides"][i], 0, func(x): s["sides"][i] = x if x != "" else "Сторона %d" % (i + 1))
		_text("Порада гравцеві за неї", s["hints"][i], 0, func(x): s["hints"][i] = x, true)
		var z: Array = s.get("deploy%d" % i, [62, 235])
		_num("Розстановка: від середини", z[0], 5, 150, 1, 0, func(x): s["deploy%d" % i] = [x, maxf(x + 40.0, float(z[1]))], " м")
		_num("Розстановка: углиб до", z[1], 60, 285, 1, 0, func(x): s["deploy%d" % i] = [minf(float(z[0]), x - 40.0), x], " м")
		_num("Укріплень у запасі", s.get("works%d" % i, 0), 0, 6, 1, 0, func(x):
			s["works%d" % i] = x
			if x == 0.0: s.erase("works%d" % i))
		_num("Додати всім духу", s.get("spirit", [0, 0])[i], 0, 60, 1, 0, func(x):
			if not s.has("spirit"): s["spirit"] = [0, 0]
			s["spirit"][i] = x)
	_v.add_child(HSeparator.new())
	var bad: Array = ed.doc.errors(Battle.FORMS)
	var odd: Array = ed.doc.warnings(ed.field.sim)
	for l in bad:
		_small(l, Style.RED)
	for l in odd:
		_small(l, Color("#8a5a10"))
	if bad.is_empty() and odd.is_empty():
		_small("Усе гаразд: можна в бій.", Style.GREEN)
	if ed.doc.key != "":
		ed._button(_v, "Видалити файл битви", "Файл — у кошик", ed.delete_map)


func _sky(k: String) -> Array:
	return [] if k == "" else Battle.WEATHERS[k]
