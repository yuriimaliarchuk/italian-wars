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
	%Probe.pressed.connect(_probe)
	%Step.pressed.connect(func():
		if hud.view != null and not hud.view.film.replaying: hud.view.one_tick())


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.pressed and not ev.echo and ev.keycode == KEY_F3:
		visible = not visible
		get_viewport().set_input_as_handled()


func _save() -> void:
	var p: String = hud.view.save_tape() if hud.view != null else ""
	%Note.text = "Бій ще не почався" if p == "" else "Збережено: %s" % p.get_file()


## «Що гальмує»: на паузі по черзі вимикає частини картинки й міряє кадр без вертикальної синхронізації.
var _busy := false

func _probe() -> void:
	var v: BattleView = hud.view
	if _busy or v == null or v.sim == null or v.nature.quality == null or v.film.replaying:
		return
	_busy = true
	var q = v.nature.quality
	var vp := get_viewport()
	var was := [v.paused, q.env.ssao_enabled, q.sun.shadow_enabled, vp.msaa_3d, vp.scaling_3d_scale, vp.scaling_3d_mode, DisplayServer.window_get_vsync_mode()]
	v.paused = true
	q.frozen = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var nodes := {"бійці": [], "полеглі": [], "трава й дерева": [], "земля та решта": []}
	for n in v.find_children("*", "GeometryInstance3D", true, false):
		if not n.visible:
			continue
		var sh := ""
		if n is MultiMeshInstance3D and n.material_override is ShaderMaterial:
			sh = n.material_override.shader.resource_path.get_file()
		elif n is MultiMeshInstance3D and n.multimesh.mesh != null and n.multimesh.mesh.get_surface_count() > 0 and n.multimesh.mesh.surface_get_material(0) is ShaderMaterial:
			sh = n.multimesh.mesh.surface_get_material(0).shader.resource_path.get_file()
		var k := "полеглі" if sh.begins_with("fallen") else ("бійці" if sh.get_basename() in ["soldier", "far", "pike3d", "shadow"] else ("трава й дерева" if n is MultiMeshInstance3D and not sh.begins_with("puff") else "земля та решта"))
		nodes[k].append(n)
	var hide_all := func(k: String, on: bool): for n in nodes[k]: n.visible = on
	var out: Array = []
	var base := 0.0
	var tests := [
		["усе як є", func(): pass, func(): pass],
		["затінення (SSAO)", func(): q.env.ssao_enabled = false, func(): q.env.ssao_enabled = was[1]],
		["тіні", func(): q.sun.shadow_enabled = false, func(): q.sun.shadow_enabled = was[2]],
		["згладжування (MSAA)", func(): vp.msaa_3d = Viewport.MSAA_DISABLED, func(): vp.msaa_3d = was[3]],
		["половина роздільності", func(): vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; vp.scaling_3d_scale = was[4] * 0.5, func(): vp.scaling_3d_mode = was[5]; vp.scaling_3d_scale = was[4]],
		["інтерфейс", func(): _others(false), func(): _others(true)],
		["бійці", hide_all.bind("бійці", false), hide_all.bind("бійці", true)],
		["полеглі", hide_all.bind("полеглі", false), hide_all.bind("полеглі", true)],
		["трава й дерева", hide_all.bind("трава й дерева", false), hide_all.bind("трава й дерева", true)],
		["земля та решта", hide_all.bind("земля та решта", false), hide_all.bind("земля та решта", true)],
		["код картинки", func(): v.set_process(false), func(): v.set_process(true)],
	]
	for x in tests:
		%Note.text = "Міряю: %s… Не чіпай мишу 15 секунд." % x[0]
		x[1].call()
		for i in 12: await get_tree().process_frame
		var a := Time.get_ticks_usec()
		var n := 0
		while Time.get_ticks_usec() - a < 1000000:
			await get_tree().process_frame
			n += 1
		var ms := (Time.get_ticks_usec() - a) / 1000.0 / n
		x[2].call()
		if not is_instance_valid(v) or hud.view != v:
			_busy = false
			return
		if out.is_empty():
			base = ms
			out.append("Кадр без обмежень: %.1f мс (%d/с). Скільки з нього бере:" % [ms, roundi(1000.0 / ms)])
		else:
			out.append("  %-24s %+.1f мс" % [x[0], base - ms])
	DisplayServer.window_set_vsync_mode(was[6])
	q.frozen = false
	v.paused = was[0]
	out.append("%s · %s · вікно %s" % [RenderingServer.get_video_adapter_name(), q.note(), get_window().size])
	%Note.text = "\n".join(out)
	DirAccess.make_dir_recursive_absolute("user://boi")
	var f := FileAccess.open("user://boi/zamir.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(%Note.text)
	_busy = false


func _others(on: bool) -> void:
	for c in hud.get_children():
		if c != self and c is CanvasItem:
			c.modulate.a = 1.0
			if not on:
				c.set_meta("vis", c.visible)
				c.visible = false
			elif c.has_meta("vis"):
				c.visible = c.get_meta("vis")


func _process(d: float) -> void:
	_t -= d
	if not visible or _t > 0.0 or hud.view == null or hud.view.sim == null:
		return
	_t = 0.2
	var v = hud.view
	var s = v.sim
	var men := 0
	for f in s.forms:
		men += f.men()
	var l: Array = []
	l.append("кадри %d/с · кадр %.1f мс · вікно %d×%d, екран %d Гц" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()), get_window().size.x, get_window().size.y, roundi(DisplayServer.screen_get_refresh_rate())])
	if v.nature.quality != null:
		l.append(v.nature.quality.note())
	l.append("трикутників %.1f млн · викликів %d · відеопам'ять %d МБ" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var p = v.pump
	l.append("тик %.1f мс, найгірший %.1f, важких %d · чекали %.1f мс" % [p.avg_ms, p.worst_ms, p.heavy, p.wait_ms])
	l.append("тиків поза кадром %d, у кадрі %d · %s" % [p.ahead, p.inline, "потік" if Pump.threaded else "без потоку"])
	l.append("бійців %d · тик %d (%.1f с) · зерно %d" % [men, s.ticks, s.t, s.dice_seed])
	if not v.hand.selected.is_empty():
		l.append_array(_form(s, v.hand.selected[0]))
	if v.hand.hover != null:
		l.append_array(_form(s, v.hand.hover.f))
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
