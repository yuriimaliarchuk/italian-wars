extends Node
## Меню ↔ бій. Для перевірок: аргументи після «--»: --battle=push --side=0.

const DataCheck := preload("res://scripts/sim/data_check.gd")
const View := preload("res://scripts/view/battle_view.gd")
var view: BattleView
var _key := ""
var _side := 0


func _ready() -> void:
	if not View.Battle.ready():
		OS.alert("Не завантажився модуль бою (тека bin, файл для %s %s).\n\nНа Mac найчастіше його тримає захист системи. У Терміналі, в теці гри:\nxattr -dr com.apple.quarantine bin\n\nПотім відкрий гру ще раз." % [OS.get_name(), Engine.get_architecture_name()], "Бій не почнеться")
	var wrong := DataCheck.run()
	if not wrong.is_empty():
		for l in wrong:
			push_warning(l)
		if DisplayServer.get_name() != "headless":
			OS.alert("\n".join(wrong.slice(0, 8)) + ("" if wrong.size() <= 8 else "\n…і ще %d" % (wrong.size() - 8)), "Помилка в data/*.json")
	%Menu.play.connect(choose)
	%Muster.go.connect(start)
	%Muster.back.connect(to_menu)
	%Muster.hide()
	%Hud.menu.connect(to_menu)
	%Hud.again.connect(func(): start(_key, _side))
	%Hud.hide()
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


## Якщо в битві є загони з доктринами, спершу обирають перки.
func choose(key: String, side: int) -> void:
	if %Muster.open(key, side):
		%Menu.hide()
	else:
		start(key, side)


func start(key: String, side: int) -> void:
	_clear()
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


func to_menu() -> void:
	_clear()
	%Hud.hide()
	%Muster.hide()
	%Menu.show()


func _clear() -> void:
	if view != null:
		%Hud.view = null
		%Hud.get_node("%Overlay").view = null
		view.queue_free()
		view = null
