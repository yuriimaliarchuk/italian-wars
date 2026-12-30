class_name Hurt
extends RefCounted

const Gfx := preload("res://scripts/view/gfx.gd")
## Кого б'ють просто зараз: скільки людей утратили за останні секунди й скільки духу щойно злетіло. Лише для показу.

const WINDOW := 4.0        # с бою (на звичайній швидкості — вісім на годиннику гравця)
const FADE := 1.3          # як швидко світлий слід наздоганяє смужку
const LEAST := 3           # менше — не пишемо: одного-двох убивають завжди

var _t := 0.0
var _past := {}            # частина → [[мить, скільки людей], …]
var _lag := {}             # загін → де ще світиться смужка


static func spirit(f) -> float:
	return f.resolve_share() if Gfx.simple else f.spirit_share()


func step(sim) -> void:
	var dt: float = sim.t - _t
	if dt == 0.0 and not _past.is_empty():
		return
	if dt < 0.0:           # повтор відмотали назад
		_past = {}
		_lag = {}
		dt = 0.0
	_t = sim.t
	for f in sim.forms:
		var v := spirit(f)
		var was: float = _lag.get(f.id, v)
		_lag[f.id] = maxf(v, lerpf(was, v, 1.0 - exp(-FADE * dt)))
		for b in f.blocks:
			var q: Array = _past.get_or_add(b, [])
			if q.is_empty() or _t - q[-1][0] >= 0.25:
				q.append([_t, b.n])
			while q.size() > 1 and _t - q[1][0] >= WINDOW:
				q.pop_front()


## Утрати за WINDOW секунд; дрібне не рахуємо.
func lost(b) -> int:
	var q: Array = _past.get(b, [])
	var n: int = int(q[0][1]) - b.n if not q.is_empty() else 0
	return n if n >= LEAST else 0


## Де смужка духу була мить тому. Дрібне сповзання від утоми не блимає.
func trail(f) -> float:
	var v := spirit(f)
	var w: float = _lag.get(f.id, v)
	return w if w - v > 0.012 else v
