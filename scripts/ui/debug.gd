extends PanelContainer
## Діагностика (F3): кадр, тик, насос, запис бою і все, що «думає» вибраний загін і ворог під курсором.

const Pump := preload("res://scripts/view/pump.gd")
var _t := 0.0

@onready var hud = get_parent()


func _ready() -> void:
	hide()
	%Save.pressed.connect(_save)
	%Folder.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path("user://boi")))
	%Thread.pressed.connect(func(): Pump.threaded = not Pump.threaded)
	%Step.pressed.connect(func():
		if hud.view != null and not hud.view.replaying: hud.view.one_tick())


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.pressed and not ev.echo and ev.keycode == KEY_F3:
		visible = not visible
		get_viewport().set_input_as_handled()


func _save() -> void:
	var p: String = hud.view.save_tape() if hud.view != null else ""
	%Note.text = "Бій ще не почався" if p == "" else "Збережено: %s" % p.get_file()


func _process(d: float) -> void:
	_t -= d
	if not visible or _t > 0.0 or hud.view == null or hud.view.sim == null:
		return
	_t = 0.2
	var v = hud.view
	var s = v.sim
	var vp := get_viewport()
	var men := 0
	for f in s.forms:
		men += f.men()
	var l: Array = []
	l.append("кадри %d/с · кадр %.1f мс · роздільність %d%%" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()), roundi(vp.scaling_3d_scale * 100.0)])
	l.append("трикутників %.1f млн · викликів %d · відеопам'ять %d МБ" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var p = v.pump
	l.append("тик %.1f мс, найгірший %.1f, важких %d · чекали %.1f мс" % [p.avg_ms, p.worst_ms, p.heavy, p.wait_ms])
	l.append("тиків поза кадром %d, у кадрі %d · %s" % [p.ahead, p.inline, "потік" if Pump.threaded else "без потоку"])
	l.append("бійців %d · тик %d (%.1f с) · зерно %d · модуль %s" % [men, s.ticks, s.t, s.dice_seed, "C++" if s.nat != null else "НЕМА"])
	if not v.selected.is_empty():
		l.append_array(_form(s, v.selected[0]))
	if v.hover != null:
		l.append_array(_form(s, v.hover.f))
	%Text.text = "\n".join(l)


func _form(s, f) -> Array:
	var on: Array = []
	for k in ["engaged", "evading", "breaking", "routed", "shaky", "balk", "run", "gallop", "close_in", "in_place"]:
		if f.get(k):
			on.append(k)
	var l: Array = ["", "%s #%d %s" % [f.name, f.id, f.type]]
	l.append("наказ %s · стрій %s · постава %s%s" % [f.order, f.mode, f.stance, "" if f.duty == "" else " · роль " + f.duty])
	l.append("ціль %s%s" % ["нема" if f.target == null else f.target.name, "" if f.tpart == null else " / " + f.tpart.id])
	l.append("хід %.1f м/с · до місця %.1f м · поворотів %d" % [f.pace, f.c.distance_to(f.dest), f.route.size()])
	l.append("мораль %.0f/%.0f · лад %.2f · втома %.0f · збір %.1f" % [f.morale, f.morale0, f.cohesion(), f.fatigue, f.gather_t])
	if not on.is_empty():
		l.append(", ".join(on))
	for b in f.blocks:
		l.append("  %s %s %d · відстали %.1f · натиск %.2f%s%s" % [b.id, b.role, b.n, b.dev, b.press, " · б'ється" if b.contact else "", "" if b.react == "" else " · " + b.react])
	return l
