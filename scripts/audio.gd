extends Node
## Звуки бою з невеликого пулу плеєрів.

const SFX := {"shot": -9.0, "cannon": -2.0, "clash": -11.0, "battle": -5.0, "click": -14.0, "sad": -5.0, "built": -5.0}

var on := true
var _streams := {}
var _pool: Array = []
var _last := {}


func _ready() -> void:
	for s in SFX:
		_streams[s] = load("res://assets/audio/%s.ogg" % s)
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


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
