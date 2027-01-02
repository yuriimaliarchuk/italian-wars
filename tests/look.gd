extends Node
## Оглядини: ті самі точки в кожній битві, щоб порівнювати картинку «було — стало».
## --battle=ceresole --t=55 --views=far,mid,near,sun --out=/tmp/look_a → /tmp/look_a_ceresole_far.png. --hud — із панеллю. --unit=croats — камера на цьому загоні, --at=34,40 — на цій точці.
const VIEWS := {          # відстань, нахил, поворот від «своєї» сторони, за ким дивимось
	"far": [170.0, 0.55, 0.0, "field"],
	"mid": [70.0, 0.35, 0.35, "own"],
	"near": [22.0, 0.18, -0.5, "own"],
	"sun": [95.0, 0.16, INF, "own"],          # проти сонця: промені, довгі тіні, дим
	"side": [48.0, 0.22, 1.35, "foe"],
	"clash": [15.0, 0.20, 0.9, "clash"],          # найгарячіша сутичка, зблизька
	"duel": [6.5, 0.16, 1.1, "clash"],            # двобій упритул: обличчя й удари
	"ride": [17.0, 0.16, 0.8, "cav"],             # кіннота в русі
	"body": [7.0, 0.35, 0.5, "dead"],            # де лежить найбільше полеглих
	"high": [260.0, 0.95, 0.0, "field"],
}

func _ready() -> void:
	var a := {"battle": "ceresole", "t": "55", "views": "far,mid,near,sun", "out": "/tmp/look"}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	load("res://scripts/view/gfx.gd").quality = a.get("quality", "high")      # інакше без відеокарти картинка сама сповзає на найнижчу якість
	seed(7)                       # та сама вдача — той самий бій у кожному прогоні
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	if m.view == null:
		m.start(a["battle"], 0)
	await get_tree().process_frame
	var v = m.view
	v.sim.ai_sides = [true, true]
	v.set_process(false)
	v.begin()
	v.paused = false          # заскочені починають на паузі (Ландріано)
	RenderingServer.render_loop_enabled = false
	while v.sim.t < float(a["t"]) and not v.sim.done:
		v._process(0.05)
	m.get_node("%Hud").visible = a.has("hud")
	for n: String in a["views"].split(","):
		var q: Array = VIEWS[n]
		var side: int = v.player_side if q[3] != "foe" else 1 - v.player_side
		var list: Array = v.sim.forms.filter(func(f): return f.side == side and f.active() and f.blocks.size() > 1)
		list.sort_custom(func(x, y): return absf(x.c.x) < absf(y.c.x))
		v.lens.target = Vector2.ZERO if q[3] == "field" or list.is_empty() else list[0].c
		if q[3] == "clash" and not v.sim.contacts.is_empty():
			var cts: Array = v.sim.contacts.duplicate()
			cts.sort_custom(func(x, y): return mini(x[0].n, x[1].n) > mini(y[0].n, y[1].n))
			v.lens.target = (cts[0][0].c + cts[0][1].c) / 2.0
		if q[3] == "dead":
			var gs: Array = v.units._graves.values()
			gs.sort_custom(func(x, y): return x["n"] > y["n"])
			if not gs.is_empty(): v.lens.target = gs[0]["at"]
		if q[3] == "cav":
			var rs: Array = v.sim.forms.filter(func(f): return f.active() and f.is_cav() and not f.is_gen)
			rs.sort_custom(func(x, y): return x.pace > y.pace)
			if not rs.is_empty(): v.lens.target = rs[0].c
		if a.has("unit"):          # --unit=dragoons: камера на цьому загоні, чий би він не був
			for f in v.sim.forms:
				if f.unit == a["unit"]:
					v.lens.target = f.c
					v.player_side = f.side
		v.lens.dist = q[0]
		v.lens.pitch = q[1]
		if a.has("at"):            # --at=x,y: камера саме сюди (мур, пролом, міст)
			v.lens.target = Vector2(float(a["at"].split(",")[0]), float(a["at"].split(",")[1]))
		var home: float = 0.0 if v.player_side == 0 else PI
		if is_inf(q[2]):
			var to: Vector3 = v.scene.day["sun"].global_basis.z          # звідки світить
			v.lens.yaw = atan2(-to.x, -to.z) + 0.25
		else:
			v.lens.yaw = home + q[2]
		for i in 14: v._process(0.0001)          # полеглі міняють докладність раз на 0,2 с
		RenderingServer.render_loop_enabled = true
		for i in 5: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s_%s.png" % [a["out"], a["battle"], n])
		RenderingServer.render_loop_enabled = false
	print("LOOK готово ", a["battle"])
	get_tree().quit()
