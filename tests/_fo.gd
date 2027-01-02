extends Node
const Battle := preload("res://scripts/sim/battle.gd")
func _ready():
	Battle.load_data()
	var b := Battle.new()
	b.ai_sides=[true,true]
	var t0=Time.get_ticks_msec()
	b.setup("padua", int(OS.get_cmdline_user_args()[0]))
	print("setup ",Time.get_ticks_msec()-t0)
	var k:=0
	t0=Time.get_ticks_msec()
	while not b.done and b.t < float(OS.get_cmdline_user_args()[1]):
		b.tick(); b.events.clear(); k+=1
		if k%400==0:
			print("== t",int(b.t)," мс/тик ",(Time.get_ticks_msec()-t0)/400.0, " мета ",b.goal["now"]," ",snappedf(b.goal["score"],0.1), " мур ",b.fort.walls[0]["gaps"].map(func(g): return g["hp"]))
			for f in b.forms:
				if not f.gone:
					var out=0; 
					for q in f.blocks:
						for i in q.n: out+=int(b.fort.inside(q.pos[i]))
					print("  %d %-26s %s→%s %s %s %d/%d дух%d %s усер.%d" % [f.side,f.name,Vector2i(f.c),Vector2i(f.dest),f.order,f.duty+(" б'ється" if f.engaged else "")+(" біжить" if f.routed else ""),f.men(),f.n0,f.morale, f.target.name if f.target!=null else "-",out])
			t0=Time.get_ticks_msec()
	for l in b.log: print(int(l["t"])," ",l["text"])
	print("виграла ",b.winner," ",b.why_end)
	get_tree().quit()
