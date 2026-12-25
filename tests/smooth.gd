extends Node
## Чи рухаються бійці, як люди: стрибки, тремтіння на місці, дзиґа, біг спиною. Міряє кожного бійця щотика, причини розкладає за станом.
## godot --headless --path . res://tests/smooth.tscn [-- --battle=rocroi,pavia --till=200]
const Battle := preload("res://scripts/sim/battle.gd")

func _ready() -> void:
	Battle.load_data()
	var ids := "cerignola,ravenna,marignano,bicocca,pavia,ceresole,nieuwpoort,breitenfeld,rocroi,doc_dutch,doc_swiss"
	var till := 200.0
	for q in OS.get_cmdline_user_args():
		if q.begins_with("--battle="): ids = q.trim_prefix("--battle=")
		if q.begins_with("--till="): till = float(q.trim_prefix("--till="))
	for id in ids.split(","):
		var r := run(id, till)
		print("== %s, бійцесекунд %d" % [id, r["ms"]])
		for k in ["стрибок", "тремтить", "дзиґа", "задкує бігом", "обрив руху", "старт-стоп", "ноги навпаки", "метушня"]:
			var a: Array = r[k].keys()
			a.sort_custom(func(x, y): return r[k][x] > r[k][y])
			var sum: int = r[k].values().reduce(func(x, y): return x + y, 0)
			print("  %-13s %6d  на 1000 бійцесекунд %.2f   %s" % [k, sum, 1000.0 * sum / r["ms"], ", ".join(a.slice(0, 7).map(func(x): return "%s %d" % [x, r[k][x]]))])
	get_tree().quit()


static func why(b) -> String:
	var f = b.f
	return "%s/%s/%s" % [b.role if b.staff == "" else b.staff, "тікає" if f.routed else ("рукопашна" if b.contact else ("бій" if f.engaged else ("відхід" if f.evading else ("марш" if f.order in ["move", "attack"] and f.moved > 0.2 else "стоїть")))), b.react if b.react != "" else ("розсип" if b.scat > 0.0 else ("збір" if f.gather_t > 0.0 else "-"))]


static func run(id: String, till: float) -> Dictionary:
	seed(4)
	var s = Battle.new()
	s.ai_sides = [true, true]
	s.setup(id)
	var out := {"ms": 0, "стрибок": {}, "тремтить": {}, "дзиґа": {}, "задкує бігом": {}, "обрив руху": {}, "старт-стоп": {}, "ноги навпаки": {}, "метушня": {}}
	var was := {}
	var ticks := 0
	while s.t < till and not s.done:
		s.tick()
		s.events.clear()
		ticks += 1
		for f in s.forms:
			for b in f.blocks + s.crew.staff.filter(func(q): return q.f == f and q.staff != "afoot"):
				if b.n == 0: continue
				var fast: float = 2.0 if b.role == "cav" else 1.1      # метрів за тик: ніхто так не бігає (рахунок іде вдвічі швидше за екран)
				var w: Dictionary = was.get(b, {})
				var now := {}
				var cause := ""
				for i in b.n:
					var id_n: float = b.seeds[i]          # зернятко йде за бійцем, хоч би де він став у строю
					var p: Vector2 = b.pos[i]
					var o = w.get(id_n)
					var rec := [p, Vector2.ZERO, 0, b.st[i].x, 0.0, ticks, b.buf[i * 16 + 13], 0, 0, 0.0, 0, -99]
					if o != null and o[5] == ticks - 1:
						var d: Vector2 = p - o[0]
						rec[1] = d
						rec[2] = o[2]
						rec[4] = o[4]
						if d.length() > fast:
							if cause == "": cause = why(b)
							out["стрибок"][cause] = int(out["стрибок"].get(cause, 0)) + 1
						# тремтить: раз у раз змінює напрям, майже не сходячи з місця
						if d.length() > 0.012 and o[1].length() > 0.012 and d.dot(o[1]) < -0.3 * d.length() * o[1].length():
							rec[2] = o[2] + 4
							if rec[2] > 14:
								rec[2] = 0
								if cause == "": cause = why(b)
								out["тремтить"][cause] = int(out["тремтить"].get(cause, 0)) + 1
						else:
							rec[2] = maxi(0, o[2] - 1)
						var da := wrapf(b.st[i].x - o[3], -PI, PI)
						# дзиґа: повертається то туди, то сюди помітними ривками
						if absf(da) > 0.06 and signf(da) != signf(o[4]) and absf(o[4]) > 0.06:
							if cause == "": cause = why(b)
							out["дзиґа"][cause] = int(out["дзиґа"].get(cause, 0)) + 1
						if absf(da) > 0.06 or absf(o[4]) < 0.01: rec[4] = da
						# обрив: рух (удар, відбив) не догравши, змінився іншим
						var act: float = b.buf[i * 16 + 13]
						var a0: float = o[6]
						if floorf(a0) >= 3.0 and floorf(act) != floorf(a0) and fposmod(a0, 1.0) > 0.08 and fposmod(a0, 1.0) < 0.80:
							var c := "%d→%d %s" % [int(a0), int(act), b.role]
							out["обрив руху"][c] = int(out["обрив руху"].get(c, 0)) + 1
						# пішов — став — пішов за мить
						var sp := d.length() * 20.0
						var go: bool = sp > 0.6 if o[7] == 0 else sp > 0.2
						rec[7] = 1 if go else 0
						rec[8] = o[8]
						rec[10] = o[10]
						rec[11] = o[11]
						if rec[7] != o[7]:
							if ticks - o[8] < 12:
								if cause == "": cause = why(b)
								out["старт-стоп"][cause] = int(out["старт-стоп"].get(cause, 0)) + 1
							# один крок — це теж «пішов і став»; метушня — коли вдруге й утретє за секунду
							rec[10] = o[10] + 1 if ticks - o[8] < 14 else 0
							if rec[10] >= 2:
								if cause == "": cause = why(b)
								out["метушня"][cause] = int(out["метушня"].get(cause, 0)) + 1
							rec[8] = ticks
						# ходить туди-сюди: ноги щоразу перевертають цикл
						var fwd := d.normalized().dot(Vector2.from_angle(b.st[i].x)) if sp > 0.5 else 0.0
						rec[9] = o[9] if absf(fwd) < 0.4 else signf(fwd)
						if rec[9] * o[9] < 0.0:
							if cause == "": cause = why(b)
							out["ноги навпаки"][cause] = int(out["ноги навпаки"].get(cause, 0)) + 1
							if ticks - o[11] < 20: out["метушня"][cause] = int(out["метушня"].get(cause, 0)) + 1
							rec[11] = ticks
						if d.length() * 20.0 > 2.6 and d.normalized().dot(Vector2.from_angle(b.st[i].x)) < -0.4 and b.pk[i] == 0:
							if cause == "": cause = why(b)
							out["задкує бігом"][cause] = int(out["задкує бігом"].get(cause, 0)) + 1
					now[id_n] = rec
				was[b] = now
				if ticks % 20 == 0: out["ms"] += b.n
	return out
