"""Голоси натовпу: гомін, клич перед натиском, стогін після залпу, тупіт кінноти. python3 tools/gen_crowd.py (потрібні numpy й ffmpeg).
Кожен вигук — окрема людина: власна висота, вимова й мить. Десятки різних голосів зливаються в натовп і не дзижчать."""
import numpy as np, os, subprocess, tempfile, wave
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/audio")
SR = 32000; rng = np.random.default_rng(11)
VOW = {"a": (730, 1150, 2500), "o": (520, 880, 2450), "e": (530, 1750, 2500), "u": (330, 800, 2300), "y": (420, 1450, 2350)}

def save(name, x, q=3):
	x = x / np.abs(x).max() * .85
	with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f: p = f.name
	with wave.open(p, "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", p, "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], check=True); os.unlink(p)

def filt(x, g): F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(F * g(f), len(x))
def voice(dur, f0, v1, v2, rough=.5, rise=.1, fall=.25, glide=(1., 1.25, .85)):
	"""Один голос: зв'язки (імпульси з тремтінням) + подих крізь три форманти, що перетікають від v1 до v2."""
	n = int(SR * dur); t = np.linspace(0, 1, n)
	jit = np.interp(t, np.linspace(0, 1, max(4, int(dur * 28))), rng.normal(0, .05 * (.4 + rough), max(4, int(dur * 28))))
	pit = f0 * np.interp(t, [0, .35, 1], glide) * (1 + jit); ph = np.cumsum(pit) / SR
	src = (1 - (ph % 1)) ** 3 - .25 + rng.normal(0, .22 + .5 * rough, n) * (.35 + .65 * (1 - ph % 1))
	k = rng.uniform(.88, 1.12); out = 0
	for V, w in ((v1, 1 - t), (v2, t)):
		f1, f2, f3 = (q * k for q in VOW[V])
		out = out + w * filt(src, lambda f: 1 / (1 + ((f - f1) / 95) ** 2) + .55 / (1 + ((f - f2) / 130) ** 2) + .22 / (1 + ((f - f3) / 210) ** 2))
	env = np.minimum(1, t * dur / rise) * np.minimum(1, (1 - t) * dur / fall)
	return out * env ** 1.3 / (np.abs(out).max() + 1e-9)
def far(v, d): return filt(v, lambda f: 1 / (1 + (f / (4200 - 2600 * d)) ** 2)) * (1 - .75 * d)
def room(x, wet=.35):
	n = int(SR * .9); ir = rng.normal(size=n) * np.exp(-np.arange(n) / SR * 6.5); ir = filt(ir, lambda f: 1 / (1 + (f / 1700) ** 2)); L = len(x) + n
	y = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)[:len(x)]; return x + wet * y * np.abs(x).max() / np.abs(y).max()

def shout(name, dur, men, lead):
	"""Клич: один починає, решта підхоплює врізнобій."""
	N = int(SR * dur); x = np.zeros(N)
	for i in range(men):
		at = 0 if i < 2 else lead + abs(rng.normal(0, .16)); d = rng.uniform(.6, 1.25) * min(1, (dur - at) / 1.6)
		v = far(voice(d, rng.uniform(120, 235), *rng.choice(["a", "o", "e"], 2), rough=rng.uniform(.5, 1), rise=.07, fall=.4), rng.uniform(0, .9)); j = int(at * SR)
		m = min(len(v), N - j); x[j:j + m] += v[:m] * rng.uniform(.5, 1)
	save(name, np.tanh(room(x) / np.abs(x).max() * 1.7))
shout("shout", 2.6, 60, .16); shout("shout2", 2.2, 44, .28)

N = int(SR * 2.4); x = np.zeros(N)      # стогін і скрики
for i in range(15):
	d = rng.uniform(.35, 1.1); v = far(voice(d, rng.uniform(110, 260), *rng.choice(["a", "o", "u", "y"], 2), rough=rng.uniform(.3, .9), rise=.03, fall=.35, glide=(1.25, 1.05, .6)), rng.uniform(.1, .9))
	j = int(rng.uniform(0, .9) ** 1.4 * SR); m = min(len(v), N - j); x[j:j + m] += v[:m] * rng.uniform(.4, 1)
save("groan", room(x))

T = 18; N = SR * T; x = np.zeros(N)     # гомін строю: уривки розмов, команди здалеку, брязкіт спорядження; кільцем
def put(v, g): j = rng.integers(0, N); np.add.at(x, (j + np.arange(len(v))) % N, v * g)
for i in range(900): put(far(voice(rng.uniform(.1, .32), rng.uniform(95, 190), *rng.choice(list("aoeuy"), 2), rough=rng.uniform(.3, .9), rise=.03, fall=.07), rng.uniform(.45, 1)), rng.uniform(.1, .4))
for i in range(9): put(far(voice(rng.uniform(.4, .8), rng.uniform(150, 220), *rng.choice(["a", "o", "e"], 2), rough=.6, rise=.05, fall=.25), .75), rng.uniform(.5, .8))
for i in range(260):
	n = int(SR * .07); q = np.arange(n) / SR; c = rng.uniform(1200, 3400); put(filt(rng.normal(size=n), lambda f: np.exp(-((f - c) / 700) ** 2)) * np.exp(-q * 90), rng.uniform(.1, .5))
save("crowd", x)

T = 8; N = SR * T; x = np.zeros(N)      # тупіт кінноти: сотні окремих копит трійками, глухо
for i in range(260):
	at = rng.uniform(0, T); g = rng.uniform(.2, 1); c = rng.uniform(70, 150)
	for h, a in ((0, .7), (.10, .8), (.19, 1)):
		n = int(SR * .13); q = np.arange(n) / SR; v = filt(rng.normal(size=n), lambda f: 1 / (1 + ((f - c) / 60) ** 2) + .05 / (1 + ((f - 700) / 400) ** 2)) * np.exp(-q * 42); v /= np.abs(v).max()
		np.add.at(x, (int((at + h) * SR) + np.arange(n)) % N, v * g * a)
save("hooves", x)
