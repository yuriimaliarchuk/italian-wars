class_name WarEvolve
extends WarSystem
## Ціна перебудови. План, хто куди йде, складає evolution.gd; тут — що це означає в бою:
## поки шикуються, піки вгору, стрільці не стріляють, загін ледве суне. Ворог надійшов раніше — застав зненацька.
## Тому перебудову треба почати завчасно: вона однаково довга, чи ворог далеко, чи поруч.

const NEED := 5.5         # стільки в середньому треба, щоб каре чи стіна вже трималась
const SCARE := 0.5         # за стільки секунд до удару кидають шикуватись і наставляють піки, хто де є
const MESS := 1.0          # наскільки розхитує те, що застали на ходу
const CAUGHT := 0.8       # стільки секунд у дотику, і план кинуто


func step(f, dt: float) -> void:
	for b in f.blocks:
		b.dress_t = maxf(0.0, b.dress_t - dt)
		if b.ev_left <= 0:
			if b.ev_n > 0:
				b.ev_n = 0
				b.dress_t = 1.8
			continue
		b.ev_t += dt
		b.ev_v = war.crowd.base_speed(f) * (0.95 if not f.is_cav() else 0.7) * f.drill(0.6) * (1.35 if b.ev_far else 1.0)
		b.fire_t = maxf(b.fire_t, 0.4)
		b.ev_hit = b.ev_hit + dt if b.contact else maxf(0.0, b.ev_hit - dt)
		# коні от-от налетять: хто ще не рушив, стоїть; хто в дорозі, стає в найближчу діру
		if b.role == "pike" and not b.contact and ticks_due(f) and b.ev_left > b.n * 0.12 and eta(f) < SCARE:
			_caught(f, b)
			continue
		if b.ev_hit > CAUGHT and b.ev_left > b.n * 0.12:
			_caught(f, b)
		elif b.ev_t > 40.0 or b.ev_hit > CAUGHT or b.scat > 0.0 or f.order == "move" and f.break_t > 0.0:
			b.reslot()          # решту доведе звичайний порядок


func ticks_due(f) -> bool:
	return (war.ticks + f.id) % 5 == 0


## Чи ще шикується те, що тримає формацію: доти загін майже стоїть.
func busy(f) -> bool:
	return f.blocks.any(func(b): return b.ev_left > b.n * 0.1 and not b.loose)


## За скільки секунд сюди дістанеться найближчий ворог, що справді йде.
func eta(f) -> float:
	var best := 99.0
	for o in war.forms:
		if o.side == f.side or not o.active() or o.is_guns() or not war.known(o):
			continue
		var d: Vector2 = f.c - o.c
		var l := d.length()
		if l > 160.0 + f.body or o.moved < 0.2 and l > 30.0 + f.body or o.face.dot(d / maxf(l, 0.1)) < 0.4:
			continue
		best = minf(best, maxf(0.0, l - f.body - o.blocks[0].hd) / maxf(1.0, war.crowd.base_speed(o) * (1.5 if o.is_cav() else 1.0)))
	return best


func _caught(f, b) -> void:
	# що далі люди від своїх місць саме зараз, то більша каша: щойно почали чи майже скінчили — ще тримаються
	b.shake = clampf(b.shake + MESS * (1.0 - b.order) / f.drill(1.0), 0.15, 0.75)
	b.reslot()
	f.unnerve(4.0, "caught")
	war.tell(f, "%s: застали за перешикуванням!" % f.name)
