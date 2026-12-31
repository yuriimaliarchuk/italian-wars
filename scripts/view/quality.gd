extends RefCounted
## Якість картинки під комп'ютер. Мета — рівні 60 кадрів: 45 на екрані 60 Гц виглядають рваніше за чесні 30.
## auto: на Retina одразу малюємо 3D не дрібніше, ніж бачить око; кадрів замало — сходинка вниз. Угору — обережно: лише коли запас
## тримається кілька секунд і його вистачить на дорожчу сходинку. Не вистачило — наступна спроба вдвічі пізніше, тож туди-сюди не гойдає. high — усе ввімкнено й нічого не міняється, fast — найлегше.

const Gfx := preload("res://scripts/view/gfx.gd")
const NAMES := {"auto": "сама", "high": "найкраща", "fast": "швидка"}
const PIXELS := 3.2e6           # стільки точок сцени досить: далі око різниці не бачить, а відеокарта бачить
# сходинки: [частка роздільності, затінення в складках, шарів тіні, розкіш]. Розкіш — для сильних відеокарт (RTX 4070 і поруч):
# чотири шари тіні на вдвічі більшій карті, край у вісім проб, промені крізь серпанок. Mac починає одразу з другої сходинки
const STEPS := [[1.0, true, 4, true], [1.0, true, 2], [1.0, false, 2], [0.86, false, 2], [0.86, false, 1], [0.72, false, 1], [0.6, false, 1]]
const SCALE_MIN := 0.5
const STEP_COST := 1.55         # у стільки разів дорожчим вважаємо кадр сходинкою вище, із запасом
const AO_NEAR := 45.0           # затінення видно лише зблизька: далі його просто не рахуємо
const AO_FAR := 60.0

static var step := first()            # пам'ятаємо між боями, доки гра відкрита

static func first() -> int:
	return 1 if OS.get_name() == "macOS" else 0


var vp: Viewport
var sun: DirectionalLight3D
var env: Environment
var _rich := false
var haze := 0.0                 # густина серпанку, крізь який видно промені
var frozen := false             # іде замір: нічого не чіпати
var _slow := 0.0
var _n := 0
var _sum := 0.0
var _rest := 2.0                # після старту й кожної сходинки даємо кадрам устоятись
var _ao := true
var _spare := 0.0               # скільки секунд поспіль є запас
var _wait := 6.0                # скільки його чекати перед сходинкою вгору
var _since_up := 1e9


func _init(v: Viewport, s: DirectionalLight3D, e: Environment) -> void:
	vp = v
	sun = s
	env = e
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	apply()


func level() -> int:
	return {"high": 0, "fast": 5}.get(Gfx.quality, step)


func scale() -> float:
	if Gfx.quality == "high":
		return 1.0
	var px: float = float(vp.size.x) * vp.size.y if vp is Window else 2.0e6
	return clampf(minf(1.0, sqrt(PIXELS / maxf(1.0, px))) * STEPS[level()][0], SCALE_MIN, 1.0)


func apply() -> void:
	var s: Array = STEPS[level()]
	var k := snappedf(scale(), 0.02)
	if absf(vp.scaling_3d_scale - k) > 0.005:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if k < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.fsr_sharpness = 0.35
		vp.scaling_3d_scale = k
	var m: int = {4: DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, 2: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS}.get(s[2], DirectionalLight3D.SHADOW_ORTHOGONAL)
	if sun.directional_shadow_mode != m:
		sun.directional_shadow_mode = m
		sun.directional_shadow_split_1 = 0.10 if s[2] == 4 else 0.28
		sun.directional_shadow_split_2 = 0.25
		sun.directional_shadow_split_3 = 0.55
	var rich: bool = s.size() > 3
	if rich != _rich:
		_rich = rich
		RenderingServer.directional_shadow_atlas_set_size(8192 if rich else 4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if rich else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	if vp.msaa_3d != Viewport.MSAA_DISABLED:          # гравюра згладжування вимикає
		vp.msaa_3d = Viewport.MSAA_4X if rich else Viewport.MSAA_2X
	env.volumetric_fog_enabled = rich and haze > 0.0
	sun.shadow_contact_shadows_allow = rich          # тінь просто під підошвою й під полою: лише для сильних відеокарт
	# тінь одним шаром груба, і розмиття лягає на людей сіткою: там край лишаємо різким
	sun.shadow_blur = 0.8 if s[2] >= 2 else 0.0
	_shade(_ao)


func _shade(near: bool) -> void:
	_ao = near
	var on: bool = near and STEPS[level()][1]
	if env.ssao_enabled != on:
		env.ssao_enabled = on


func frame(delta: float, dist: float, busy: bool) -> void:
	if frozen:
		return
	if _ao and dist > AO_FAR or not _ao and dist < AO_NEAR:
		_shade(not _ao)
	if Gfx.quality != "auto" or busy or delta > 0.25:
		_sum = 0.0
		_n = 0
		return
	_rest -= delta
	if _rest > 0.0:
		return
	_sum += delta
	_n += 1
	if _sum < 1.5:
		return
	var fps := _n / _sum
	_sum = 0.0
	_n = 0
	var to := judge(fps, gpu_ms(), DisplayServer.screen_get_refresh_rate(), 1.5)
	if to != step:
		step = to
		_rest = 1.0
		apply()


## Скільки кадр справді коштує відеокарті; 0 — драйвер не каже.
func gpu_ms() -> float:
	return RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())


## Якою має бути сходинка: fps за останні dt секунд, ms — час відеокарти на кадр, hz — частота екрана.
func judge(fps: float, ms: float, hz: float, dt: float) -> int:
	# екран може бути й на 50 Гц: тоді 50 — це вже рівно
	var goal := (minf(60.0, hz) if hz > 20.0 else 60.0) * 0.93
	_since_up += dt
	if fps < goal:
		_spare = 0.0
		if _since_up < 20.0:
			_wait = minf(_wait * 2.0, 120.0)      # поспішили: наступного разу чекаємо довше
		_since_up = 1e9
		return mini(step + 1, STEPS.size() - 1)
	# на екрані 60 Гц кадрів більше за 60 не буде, скільки б запасу не було: тоді питаємо відеокарту
	var can := fps
	if ms > 0.1 and fps > hz * 0.93:
		can = maxf(fps, 1000.0 / ms)
	_spare = _spare + dt if can > goal * STEP_COST else 0.0
	if step > 0 and _spare >= _wait:
		_spare = 0.0
		_since_up = 0.0
		return step - 1
	return step


func note() -> String:
	return "якість %s, сходинка %d з %d · 3D %d%% · затінення %s · шарів тіні %d" % [NAMES.get(Gfx.quality, "?"), level(), STEPS.size() - 1, roundi(vp.scaling_3d_scale * 100.0), "є" if env.ssao_enabled else "нема", STEPS[level()][2]]
