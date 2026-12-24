extends RefCounted
## Насос бою: рахує тик на своєму потоці, доки відеокарта малює кадр, а картинка цим часом нічого в бою не читає.
## Порядок у кадрі: ввід і _process — бій стоїть (stop) → frame_pre_draw — тик пішов (go) → наступний кадр чекає його кінця.
## Не встигли передбачити тик — рахуємо на місці, як раніше: на перебіг бою це не впливає.

const WARN := 12.0              # мс: довші тики йдуть у лічильник «важких»

static var threaded := true     # false — усе в головному потоці (для порівняння)

var work := Callable()          # один тик
var ready := false              # тик пораховано наперед, картинка його ще не показала
var last_ms := 0.0
var avg_ms := 0.0
var worst_ms := 0.0             # найгірший за останні секунди
var wait_ms := 0.0              # скільки головний потік простояв, чекаючи
var heavy := 0
var ahead := 0                  # тиків, порахованих поза кадром
var inline := 0                 # тиків, порахованих у кадрі
var _th: Thread
var _go := Semaphore.new()
var _fin := Semaphore.new()
var _busy := false
var _end := false


func _init(w: Callable) -> void:
	work = w


func run() -> void:
	var a := Time.get_ticks_usec()
	work.call()
	last_ms = (Time.get_ticks_usec() - a) / 1000.0
	avg_ms = lerpf(avg_ms, last_ms, 0.05) if avg_ms > 0.0 else last_ms
	worst_ms = maxf(last_ms, worst_ms * 0.985)
	if last_ms > WARN:
		heavy += 1


func _loop() -> void:
	while true:
		_go.wait()
		if _end:
			return
		run()
		_fin.post()


## Порахувати тик, поки малюється кадр.
func go() -> void:
	if _busy or ready or not threaded:
		return
	if _th == null:
		_th = Thread.new()
		_th.start(_loop)
	_busy = true
	_go.post()


## Дочекатися потоку: після цього бій можна читати й міняти.
func stop() -> void:
	if not _busy:
		return
	var a := Time.get_ticks_usec()
	_fin.wait()
	wait_ms = maxf((Time.get_ticks_usec() - a) / 1000.0, wait_ms * 0.985)
	_busy = false
	ready = true


## Наступний тик: готовий наперед або порахований тут-таки.
func take() -> void:
	stop()
	if ready:
		ready = false
		ahead += 1
	else:
		run()
		inline += 1


func close() -> void:
	stop()
	if _th != null:
		_end = true
		_go.post()
		_th.wait_to_finish()
		_th = null
