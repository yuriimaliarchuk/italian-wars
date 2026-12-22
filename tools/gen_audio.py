"""Фонові звуки бою: барабанний марш і шум рукопашної. Запуск: python3 tools/gen_audio.py (потрібен ffmpeg)."""
import numpy as np, os, subprocess, tempfile, wave
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/audio")
SR = 32000; rng = np.random.default_rng(7)

def save(name, x, q):
	x = x / np.abs(x).max() * .85
	with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f: p = f.name
	with wave.open(p, "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", p, "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], check=True); os.unlink(p)

def lowpass(x, fc):
	F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(F / (1 + (f / fc) ** 4), len(x))

def band(x, lo, hi):
	F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(F * np.exp(-np.maximum(0, lo - f) / lo * 5) * np.exp(-np.maximum(0, f - hi) / hi * 4), len(x))

def drum(v, deep):
	"""Великий полковий барабан: бій шкіри, що швидко сідає тоном, і брязкіт жильних струн."""
	n = int(SR * .7); t = np.arange(n) / SR; f0 = 72 if deep else 118
	ph = 2 * np.pi * np.cumsum(f0 * (1 + .7 * np.exp(-t * 38))) / SR
	body = np.sin(ph) * np.exp(-t * (6.5 if deep else 12)) + .35 * np.sin(ph * 1.59) * np.exp(-t * 15)
	snare = band(rng.normal(size=n), 700, 3600) * np.exp(-t * 26) * (.25 if deep else .8)
	return v * (body + snare)

beat = .56; bars = 8; N = int(SR * beat * 4 * bars); x = np.zeros(N + SR)
for b in range(bars):
	pat = [(0, 1, True), (1, .55, False), (1.5, .4, False), (2, .85, True), (3, .55, False), (3.25, .35, False), (3.5, .45, False), (3.75, .4, False)]
	if b % 4 == 3: pat = [(0, 1, True), (1, .6, True)] + [(2 + i / 6, .25 + i * .05, False) for i in range(12)]
	for at, v, deep in pat:
		for man in range(3):       # трохи врізнобій: барабанять кілька людей
			i = int((b * 4 + at) * beat * SR + rng.normal(0, .006) * SR) % N; d = drum(v * rng.uniform(.8, 1), deep); x[i:i + len(d)] += d[:len(x) - i]
x[:SR] += x[N:N + SR]; x = x[:N]
wet = np.roll(x, int(.09 * SR)) * .3 + np.roll(x, int(.19 * SR)) * .18
save("drums", lowpass(x + wet, 3800), 3)

# шум рукопашної: лише шуми й удари, жодних тривалих тонів — інакше натовп дзижчить, мов рій
T = 16; N = SR * T; t = np.arange(N) / SR; x = np.zeros(N)
def put(v): idx = (rng.integers(0, N) + np.arange(len(v))) % N; np.add.at(x, idx, v)
def swell(k): v = rng.normal(size=k); return np.interp(t, np.linspace(0, T, k + 1), np.r_[v, v[0]])
x += band(rng.normal(size=N), 90, 420) * (1 + .3 * swell(24)) * .035          # далекий рокіт
x += band(rng.normal(size=N), 350, 1500) * (1 + .4 * swell(40)) * .014        # шерех людей і одягу
for i in range(420):             # тупіт
	n = int(SR * .12); q = np.arange(n) / SR
	put(band(rng.normal(size=n), 60, 260) * np.exp(-q * 45) * rng.uniform(.1, .4))
for i in range(170):             # ратища об ратища: короткий сухий тріск
	n = int(SR * .09); q = np.arange(n) / SR; c = rng.uniform(500, 1300)
	put(band(rng.normal(size=n), c * .8, c * 1.3) * np.exp(-q * 85) * rng.uniform(.15, .6))
for i in range(60):              # залізо: глухий удар і дуже коротке дзенькання
	n = int(SR * .16); q = np.arange(n) / SR; f0 = rng.uniform(1500, 3200)
	v = band(rng.normal(size=n), 1200, 4500) * np.exp(-q * 110) * .5
	v += sum(np.sin(2 * np.pi * f0 * r * q + j) * np.exp(-q * (42 + 18 * j)) for j, r in enumerate((1, 1.52, 2.17, 2.83))) * .07
	put(v * rng.uniform(.1, .5))
for i in range(46):              # вигуки: шум крізь «голосові» смуги, без тону
	n = int(SR * rng.uniform(.18, .45)); q = np.arange(n) / SR; k = rng.uniform(.85, 1.2)
	v = band(rng.normal(size=n), 480 * k, 760 * k) + .5 * band(rng.normal(size=n), 1000 * k, 1400 * k)
	put(v * np.abs(np.sin(np.pi * q / q[-1])) ** 1.5 * rng.uniform(.03, .10))
save("melee", lowpass(np.tanh(x * 1.6), 4200), 3)
