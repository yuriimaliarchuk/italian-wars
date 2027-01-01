extends Node
## Звуки бою. Файли кладемо в assets/sounds за назвою зі списку: shot.ogg або кілька варіантів shot_1.ogg, shot_2.ogg …
## Годиться ogg, wav, mp3. Коли варіантів кілька, щоразу грає інший. Нема файла — грає запасний звук або тиша.
## Список із поясненнями — assets/sounds/СПИСОК.md.

const DIR := "res://assets/sounds/"
const OLD := "res://assets/audio/"
const VOICES := "res://assets/voices/"      # відгуки загонів: scripts/view/voices.gd
const VOICE := -2.0                         # їхня гучність, дБ
## назва → [гучність у дБ, запасний звук: інша назва зі списку або старий файл "audio:…"]
const SFX := {
	"shot": [-9.0, "audio:shot"], "salvo": [1.0, "shot"], "cannon": [-2.0, "audio:cannon"], "bow": [-8.0, ""], "clash": [-11.0, "audio:clash"],
	"shout": [-7.0, ""], "groan": [-10.0, ""], "panic": [-6.0, ""], "cheer": [-6.0, ""], "neigh": [-9.0, ""], "horn": [-8.0, ""],
	"win": [-5.0, "audio:built"], "lose": [-5.0, "audio:sad"], "click": [-14.0, "audio:click"],
}
## Без файла фоновий звук мовчить. Чернетки для них синтезує tools/make_sounds.py, у грі вони вимкнені.
const LOOPS := {"drums": "audio:drums", "march": "", "melee": "", "crowd": "", "hooves": "", "trot": "", "field": "", "rain": ""}

## Записи з різних джерел мають різну гучність: рівняємо, щоб один постріл не губився поруч з іншим (заміри 29.12.2026).
const EVEN := {"shot_4": 7.0, "shot_5": 3.0, "clash_3": 2.5, "clash_9": 3.0}
## Уся гра була тиха (бій — близько −33 дБ), тож піднята; обмежувач не дає найгучнішому хрипіти.
const LOUD := 6.0

var on := true
var _streams := {}          # назва → варіанти
var _was := {}
var _pool: Array = []
var _last := {}
var _voices := {}           # відгуки: назва → варіанти, читаються з диска при першій потребі
var _mouth: AudioStreamPlayer      # гукає лише один загін: новий голос перебиває старий
var _loops := {}            # фонові звуки: назва → плеєр


## Шина, що пропускає лише низ: з того самого запису виходить глухий удар.
const LOW := "Low"
const SFX_BUS := "Sfx"
const MUSIC_BUS := "Music"
const VOICE_BUS := "Voice"
const Gfx := preload("res://scripts/view/gfx.gd")

## Музика: assets/music/<назва>.ogg, зроблена tools/make_music.py. Своя мелодія з тією самою назвою заступить її.
const MUSIC := "res://assets/music/"
const MUSIC_DB := -7.0
const FADE := 2.5             # за скільки секунд одна мелодія переходить в іншу
var tune := ""                # що грає зараз
var _decks: Array = []        # два плеєри: один стихає, другий наростає
var _deck := 0

func _ready() -> void:
	for n in [SFX_BUS, MUSIC_BUS, VOICE_BUS]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	if AudioServer.get_bus_index(LOW) < 0:
		var bus := AudioServer.bus_count
		AudioServer.add_bus(bus)
		AudioServer.set_bus_name(bus, LOW)
		AudioServer.set_bus_send(bus, SFX_BUS)
		var cut := AudioEffectLowPassFilter.new()
		cut.cutoff_hz = 260.0
		AudioServer.add_bus_effect(bus, cut)
	if AudioServer.get_bus_effect_count(0) == 0:
		var top := AudioEffectHardLimiter.new()
		top.pre_gain_db = LOUD
		top.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, top)
	for s in SFX:
		_streams[s] = _find(s)
	for s in SFX:
		var alt: String = SFX[s][1]
		if _streams[s].is_empty() and alt != "":
			_streams[s] = [load(OLD + alt.trim_prefix("audio:") + ".ogg")] if alt.begins_with("audio:") else _streams[alt]
	for i in 28:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_mouth = AudioStreamPlayer.new()
	_mouth.bus = VOICE_BUS
	add_child(_mouth)
	for i in 2:
		var d := AudioStreamPlayer.new()
		d.bus = MUSIC_BUS
		d.volume_db = -60.0
		add_child(d)
		_decks.append(d)
	Gfx.load_settings()
	set_levels()
	for n in LOOPS:
		var v := _find(n)
		if v.is_empty() and n == "trot":
			v = _find("hooves")          # свій тупіт годиться й на рись
		if v.is_empty() and LOOPS[n] != "":
			v = [load(OLD + str(LOOPS[n]).trim_prefix("audio:") + ".ogg")]
		if v.is_empty():
			continue
		var st: AudioStream = v[0]
		if st is AudioStreamWAV:
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_begin = 0
			st.loop_end = int(st.get_length() * st.mix_rate)
		else:
			st.set("loop", true)
		var l := AudioStreamPlayer.new()
		l.stream = st
		l.volume_db = -60.0
		l.bus = SFX_BUS
		add_child(l)
		_loops[n] = l


func _find(n: String, dir := DIR) -> Array:
	var out: Array = []
	for i in 13:
		for e in ["ogg", "wav", "mp3"]:
			var p: String = dir + (n if i == 0 else "%s_%d" % [n, i]) + "." + e
			if ResourceLoader.exists(p):
				out.append(load(p))
	return out


## Повзунки гравця → шини. Квадрат, бо вухо чує гучність не лінійно: половина повзунка й на слух половина.
func set_levels() -> void:
	for q in [["music", MUSIC_BUS], ["sfx", SFX_BUS], ["voice", VOICE_BUS]]:
		var v := float(Gfx.sound[q[0]])
		var b := AudioServer.get_bus_index(q[1])
		AudioServer.set_bus_mute(b, v < 0.01)
		AudioServer.set_bus_volume_db(b, linear_to_db(maxf(0.0001, v * v)))


## Чи чути музику: тоді барабани бою стихають, щоб два ритми не сперечались.
func has_music() -> bool:
	return tune != "" and float(Gfx.sound["music"]) > 0.01


## Грати мелодію; "" — тиша. Та сама назва нічого не міняє, тож кликати можна щокадру.
func music(n: String) -> void:
	if n == tune or not on or _decks.is_empty():
		return
	tune = n
	_deck = 1 - _deck
	var d: AudioStreamPlayer = _decks[_deck]
	d.stop()
	if n == "":
		return
	var v := _find(n, MUSIC)
	if v.is_empty():
		return
	d.stream = v[0]
	if "loop" in d.stream:
		d.stream.loop = true
	d.volume_db = -40.0
	d.play()


func _process(dt: float) -> void:
	for i in _decks.size():
		var d: AudioStreamPlayer = _decks[i]
		if not d.playing:
			continue
		var want: float = MUSIC_DB if i == _deck and tune != "" else -60.0
		d.volume_db = move_toward(d.volume_db, want, dt * 40.0 / FADE)
		if want < -50.0 and d.volume_db <= -50.0:
			d.stop()


## Фоновий звук плавно йде до потрібної гучності; нижче −55 дБ — мовчить.
func loop(n: String, db: float, delta: float) -> void:
	if not _loops.has(n):
		return
	var l: AudioStreamPlayer = _loops[n]
	l.volume_db = move_toward(l.volume_db, db if on else -60.0, delta * 28.0)
	if l.volume_db > -55.0 and not l.playing:
		l.play(randf() * l.stream.get_length())
	elif l.volume_db <= -55.0 and l.playing:
		l.stop()


## Той самий звук, але лише його низ.
func low(n: String, gain: float, pitch: float) -> void:
	var v: Array = _streams[n]
	if not on or gain < -24.0 or v.is_empty():
		return
	for p in _pool:
		if not p.playing:
			_start(p, v[randi() % v.size()], float(SFX[n][0]) + gain, pitch, LOW)
			return


func _start(p: AudioStreamPlayer, s: AudioStream, db: float, pitch: float, bus: String) -> void:
	p.stream = s
	p.bus = bus
	p.volume_db = db + float(EVEN.get(s.resource_path.get_file().get_basename(), 0.0))
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


## Відгук загону: перша назва зі списку, для якої є запис. Повертає її або "", коли нема жодного.
func say(names: Array) -> String:
	if not on or _mouth == null:
		return ""
	for n: String in names:
		if not _voices.has(n):
			_voices[n] = _find(n, VOICES)
		var v: Array = _voices[n]
		if v.is_empty():
			continue
		var k := randi() % v.size()
		if v.size() > 1 and k == int(_was.get(n, -1)):
			k = (k + 1) % v.size()
		_was[n] = k
		_mouth.stream = v[k]
		_mouth.volume_db = VOICE
		_mouth.play()
		return n
	return ""


## gain — поправка гучності в дБ (далекі звуки тихіші).
func play(n: String, gain := 0.0, pitch := 1.0) -> void:
	var v: Array = _streams[n]
	if not on or gain < -30.0 or v.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -1000)) < 45:
		return
	_last[n] = now
	# не той самий варіант двічі поспіль
	var k := randi() % v.size()
	if v.size() > 1 and k == int(_was.get(n, -1)):
		k = (k + 1) % v.size()
	_was[n] = k
	for p in _pool:
		if not p.playing:
			_start(p, v[k], float(SFX[n][0]) + gain, pitch, SFX_BUS)
			return
