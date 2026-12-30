extends RefCounted
## Насос бою: рахує тик на своєму потоці, доки малюється картинка. Тик має три частини (battle.gd):
## head — міняє бій (накази, рух, стрільба), think — лише читає його й рахує бійців на копіях, tail — кладе пораховане.
## Доки йдуть head чи tail, показ у бій не заглядає. think — найдовша частина — нікому не заважає: кадри йдуть собі далі.
## Порядок: ввід і _process — бій можна читати (stop) → frame_pre_draw — go: в одному кадрі head і think, у наступному tail.
## Накази посеред тика дораховують його до кінця (finish), тож бій не залежить від того, скільки було кадрів.

const WARN := 12.0              # мс: довші тики йдуть у лічильник «важких»

static var threaded := true     # false — усе в головному потоці (для порівняння)

var work: Array = []            # [head, think, tail]
var ready := false              # тик пораховано наперед, картинка його ще не показала
var last_ms := 0.0
var avg_ms := 0.0
var worst_ms := 0.0             # найгірший за останні секунди
var wait_ms := 0.0              # найдовше за останні секунди, скільки головний потік простояв, чекаючи
var waited := 0.0               # і скільки всього, мс
var heavy := 0
var ahead := 0                  # тиків, порахованих поза кадром
var inline := 0                 # тиків, порахованих у кадрі
var _th: Thread
var _go := Semaphore.new()
var _fin := Semaphore.new()     # head чи tail скінчено: бій можна читати
var _mid := Semaphore.new()     # think скінчено: можна класти
var _hold := false              # потік міняє бій просто зараз
var _half := false              # head був, tail ще ні
var _tail_next := false
var _sum := 0.0
var _end := false


func _init(w: Array) -> void:
	work = w


func _do(i: int) -> void:
	var a := Time.get_ticks_usec()
	work[i].call()
	_sum += (Time.get_ticks_usec() - a) / 1000.0
	if i < 2:
		return
	last_ms = _sum
	_sum = 0.0
	avg_ms = lerpf(avg_ms, last_ms, 0.05) if avg_ms > 0.0 else last_ms
	worst_ms = maxf(last_ms, worst_ms * 0.985)
	if last_ms > WARN:
		heavy += 1


func _loop() -> void:
	while true:
		_go.wait()
		if _end:
			return
		if _tail_next:
			_do(2)
			_fin.post()
		else:
			_do(0)
			_fin.post()
			_do(1)
			_mid.post()


## Чи є початий або готовий тик, якого картинка ще не показала.
func begun() -> bool:
	return _half or ready


## Кадр прочитав бій: до наступного кадру потік може його міняти.
func go() -> void:
	if _hold or ready or not threaded:
		return
	if _th == null:
		_th = Thread.new()
		_th.start(_loop)
	if _half and not _mid.try_wait():
		return                  # ще думає — хай; покладемо в наступному кадрі
	_push()


func _push() -> void:
	_tail_next = _half
	_half = true
	_hold = true
	_go.post()


func _wait(s: Semaphore) -> void:
	var a := Time.get_ticks_usec()
	s.wait()
	var ms := (Time.get_ticks_usec() - a) / 1000.0
	waited += ms
	wait_ms = maxf(ms, wait_ms * 0.985)


## Дочекатися, доки потік перестане міняти бій: після цього його можна читати (але не міняти — на те finish).
func stop() -> void:
	if not _hold:
		return
	_wait(_fin)
	_hold = false
	if _tail_next:
		_half = false
		ready = true


## Дорахувати початий тик до кінця: після цього бій можна й міняти.
func finish() -> void:
	stop()
	if not _half:
		return
	_wait(_mid)
	_push()
	stop()


## Наступний тик: готовий наперед або порахований тут-таки.
func take() -> void:
	finish()
	if ready:
		ready = false
		ahead += 1
	else:
		for i in 3:
			_do(i)
		inline += 1


func close() -> void:
	finish()
	if _th != null:
		_end = true
		_go.post()
		_th.wait_to_finish()
		_th = null
