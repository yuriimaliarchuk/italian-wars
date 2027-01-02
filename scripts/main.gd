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


func _ready() -> void:
	if not View.Battle.ready():
		OS.alert("Не завантажився модуль бою (тека bin, файл для %s %s).\n\nНа Mac найчастіше його тримає захист системи. У Терміналі, в теці гри:\nxattr -dr com.apple.quarantine bin\n\nПотім відкрий гру ще раз." % [OS.get_name(), Engine.get_architecture_name()], "Бій не почнеться")
	_stamp = Lib.stamp()
	_complain(DataCheck.run())
	Gfx.load_settings()
	Gfx.apply_window()
	%Menu.play.connect(choose)
	%Muster.go.connect(start)
	%Muster.back.connect(to_menu)
	%Muster.hide()
	%Menu.edit.connect(edit)
	%Hud.menu.connect(func(): edit() if _trial else to_menu())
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
	if args.has("muster"):
		choose(args["battle"], int(args.get("side", "0")))
	elif args.has("battle"):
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


## Якщо в битві є загони з доктринами, спершу обирають перки.
func choose(key: String, side: int) -> void:
	if %Muster.open(key, side):
		%Menu.hide()
	else:
		start(key, side)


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
	%Muster.hide()
	%Hud.show()
	view.deploy()
	%Hud.bind(view)
	if int(d.get("surprise", -1)) == side:          # заскочені: розстановки нема, але хвилину на роздум даємо паузою
		view.begin()
		view.paused = true
	if key == Lesson.KEY:
		Lesson.open(%Hud, view)
	elif Gfx.intro and Gfx.full and view.sim.phase.deploying and not _trial and not _again and DisplayServer.get_name() != "headless" and not "--nointro" in OS.get_cmdline_user_args() and get_tree().current_scene == self:
		view.intro.play(%Hud)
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


func to_menu() -> void:
	_trial = false
	_drop_editor()
	_clear()
	%Menu.refill()
	%Hud.hide()
	%Muster.hide()
	%Menu.show()
	Snd.music("menu")


func _clear() -> void:
	if view != null:
		%Hud.unbind()
		view.queue_free()
		view = null
