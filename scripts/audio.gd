extends Node
## Звуки бою з невеликого пулу плеєрів.

const SFX := {"shot": -9.0, "cannon": -2.0, "clash": -11.0, "battle": -5.0, "click": -14.0, "shout": -9.0, "shout2": -9.0, "groan": -12.0, "sad": -5.0, "built": -5.0}

var on := true
var _streams := {}
var _pool: Array = []
var _last := {}
var _loops := {}            # фонові звуки: назва → плеєр


func _ready() -> void:
	for s in SFX:
		_streams[s] = load("res://assets/audio/%s.ogg" % s)
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for n in ["drums", "melee", "crowd", "hooves"]:
		var st: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % n)
		st.loop = true
		var l := AudioStreamPlayer.new()
		l.stream = st
		l.volume_db = -60.0
		add_child(l)
		_loops[n] = l


## Фоновий звук плавно йде до потрібної гучності; нижче −55 дБ — мовчить.
func loop(n: String, db: float, delta: float) -> void:
	var l: AudioStreamPlayer = _loops[n]
	l.volume_db = move_toward(l.volume_db, db if on else -60.0, delta * 28.0)
	if l.volume_db > -55.0 and not l.playing:
		l.play()
	elif l.volume_db <= -55.0 and l.playing:
		l.stop()


## gain — поправка гучності в дБ (далекі звуки тихіші).
func play(n: String, gain := 0.0, pitch := 1.0) -> void:
	if not on or gain < -30.0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -1000)) < 45:
		return
	_last[n] = now
	for p in _pool:
		if not p.playing:
			p.stream = _streams[n]
			p.volume_db = float(SFX[n]) + gain
			p.pitch_scale = pitch * randf_range(0.88, 1.12)
			p.play()
			return
