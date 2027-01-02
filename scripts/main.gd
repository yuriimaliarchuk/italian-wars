extends Node
## Меню ↔ бій. Для перевірок: аргументи після «--»: --battle=push --side=0.

const DataCheck := preload("res://scripts/sim/data_check.gd")
const Lib := preload("res://scripts/sim/library.gd")
const View := preload("res://scripts/view/battle_view.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
var view: BattleView
var _key := ""
var _side := 0
var editor: MapEditor
var _again := false             # «Спочатку»: слово полководця вже чули
var _trial := false             # пробний бій із редактора: звідси вертаємось туди ж
var map: CampaignView           # стратегічна карта; під час бою схована
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")


func _ready() -> void:
	if not View.Battle.ready():
		OS.alert("Не завантажився модуль бою (тека bin, файл для %s %s).\n\nНа Mac найчастіше його тримає захист системи. У Терміналі, в теці гри:\nxattr -dr com.apple.quarantine bin\n\nПотім відкрий гру ще раз." % [OS.get_name(), Engine.get_architecture_name()], "Бій не почнеться")
	_stamp = Lib.stamp()
	_complain(DataCheck.run())
	Gfx.load_settings()
	Gfx.apply_window()
	%Menu.play.connect(start)
	%Menu.edit.connect(edit)
	%Menu.campaign.connect(campaign)
	%Hud.menu.connect(func():
		if map != null: from_battle()
		elif _trial: edit()
		else: to_menu())
	%Hud.again.connect(func():
		_again = true
		start(_key, _side))
	%Hud.hide()
	Snd.music("menu")
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("weather"):
		View.Battle.weather_pick = args["weather"]
	if args.has("campaign"):
		campaign(int(args["campaign"]) if args["campaign"] != "" else 0)
	if args.has("battle"):
		start(args["battle"], int(args.get("side", "0")))


var _stamp := 0                 # якими були файли data, коли їх читали востаннє

func _complain(wrong: Array) -> void:
	if wrong.is_empty():
		return
	for l in wrong:
		push_warning(l)
	if DisplayServer.get_name() != "headless":
		OS.alert("\n".join(wrong.slice(0, 8)) + ("" if wrong.size() <= 8 else "\n…і ще %d" % (wrong.size() - 8)), "Помилка в data")


## Поправив JSON в іншому вікні, вернувся в гру — вона вже все перечитала. Бій, що йде, не чіпаємо: йому — «Спочатку».
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready() and view == null:
		reread()


func reread() -> bool:
	var now := Lib.stamp()
	if now == _stamp:
		return false
	_stamp = now
	_complain(DataCheck.run())
	View.Battle.load_data()
	if editor != null:
		editor.reread()
	else:
		%Menu.refill()
	return true


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and (ev.keycode == KEY_F11 or ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and ev.alt_pressed):
		Gfx.toggle_window()
		get_viewport().set_input_as_handled()


func start(key: String, side: int) -> void:
	_clear()
	reread()
	var d: Dictionary = View.Battle.BATTLES.get(key, {})
	if d.is_empty() or not DataCheck.map(d, View.Battle.FORMS).is_empty():
		to_menu()                # що саме не так, reread() уже сказав
		return
	_key = key
	_side = side
	view = View.new()
	add_child(view)
	move_child(view, 0)
	view.start(key, side)
	%Menu.hide()
	%Hud.show()
	%Hud.get_node("%ResAgain").visible = map == null       # бій кампанії — один раз
	%Hud.get_node("%Again").visible = map == null
	%Hud.get_node("%ResMenu").text = "Меню" if map == null else "На карту"
	%Hud.get_node("%Menu").text = "Меню" if map == null else "На карту"
	view.deploy()
	%Hud.bind(view)
	if int(d.get("surprise", -1)) == side:          # заскочені: розстановки нема, але хвилину на роздум даємо паузою
		view.begin()
		view.paused = true
	if key == Lesson.KEY:
		Lesson.open(%Hud, view)
	elif map != null and map.war.s["fight"].has("told"):
		pass                                 # вийшов на карту й вернувся: слово полководця вже чули
	elif Gfx.intro and Gfx.full and view.sim.phase.deploying and not _trial and not _again and DisplayServer.get_name() != "headless" and not "--nointro" in OS.get_cmdline_user_args() and get_tree().current_scene == self:
		view.intro.play(%Hud)
		if map != null: map.war.s["fight"]["told"] = true
	_again = false


## Редактор карт. key: битва, яку відкрити; порожньо — що було відкрито.
func edit(key := "") -> void:
	_clear()
	_trial = false
	%Hud.hide()
	%Menu.hide()
	editor = MapEditor.new()
	editor.play.connect(func(side: int):
		_drop_editor()
		_trial = true
		start("_draft", side))
	editor.leave.connect(to_menu)
	$Ui.add_child(editor)
	if key != "" and (key != MapEditor.doc.key or MapEditor.doc.kind != "battles"):
		editor.ask_open(key)


func _drop_editor() -> void:
	if editor != null:
		$Ui.remove_child(editor)
		editor.queue_free()
		editor = null


## Стратегічна карта. side: розділ хроніки × 10 + сторона, ще +1000 — зі спадком минулої війни; -1 — продовжити збережену.
func campaign(side: int) -> void:
	var w := Campaign.new()
	var heir: Variant = null if side >= 1000 else {}
	if side >= 1000: side -= 1000
	if side >= 0 or not w.restore():
		w.start(Campaign.Chronicle.parts()[maxi(0, side) / 10]["key"], maxi(0, side) % 10, -1, heir)
		w.save()
	_clear()
	%Menu.hide()
	%Hud.hide()
	map = CampaignView.new(w)
	map.leave.connect(to_menu)
	map.onward.connect(func(id: int): to_menu(); campaign(1000 + id))
	map.fight.connect(func():
		View.Battle.BATTLES[Bridge.KEY] = Bridge.spec(w)
		View.Battle.weather_pick = ""           # погоду дає карта, а не меню
		map.hide()
		map.process_mode = PROCESS_MODE_DISABLED
		start(Bridge.KEY, Bridge.side_of(w, w.s["human"])))
	$Ui.add_child(map)


## З поля назад на карту. Недограний бій лишається чекати.
func from_battle() -> void:
	if view != null and view.sim.done:
		Bridge.take(map.war, view.sim)
		map.war.save()
	elif view != null and view.sim.t > 1.0:      # пішов серед бою — доб'ються без нього
		map.war.s["fight"]["left"] = true
		map.war.save()
	if view != null:
		view.process_mode = PROCESS_MODE_DISABLED      # до кінця кадру він ще живий, а панель уже без нього
	_clear()
	%Hud.hide()
	map.process_mode = PROCESS_MODE_INHERIT
	map.show()
	map.refresh()


func to_menu() -> void:
	if map != null:
		$Ui.remove_child(map)
		map.queue_free()
		map = null
	_trial = false
	_drop_editor()
	_clear()
	%Menu.refill()
	%Hud.hide()
	%Menu.show()
	Snd.music("menu")


func _clear() -> void:
	if view != null:
		%Hud.unbind()
		view.queue_free()
		view = null
