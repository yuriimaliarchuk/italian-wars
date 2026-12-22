"""Фонові звуки бою: барабанний марш і гул натовпу. Запуск: python3 tools/gen_audio.py (потрібен ffmpeg)."""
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

# гул рукопашної: голоси натовпу, крики, брязкіт заліза
T = 12; N = SR * T; t = np.arange(N) / SR
crowd = np.zeros(N)
for f in (210, 330, 470, 690, 980, 1350):
	m = 1 + .6 * np.interp(t, np.linspace(0, T, 40), np.r_[(r := rng.normal(size=39)), r[0]])
	crowd += band(rng.normal(size=N), f * .85, f * 1.12) * m * (300 / f) ** .5
crowd /= np.abs(crowd).max()
for i in range(70):              # окремі крики
	n = int(SR * rng.uniform(.25, .8)); q = np.arange(n) / SR; f0 = rng.uniform(170, 380)
	ph = 2 * np.pi * np.cumsum(f0 * (1 + .25 * np.sin(np.pi * q / q[-1]) + .02 * np.sin(2 * np.pi * 6 * q))) / SR
	v = sum(np.sin(ph * k) / k ** 1.1 * np.exp(-((f0 * k - 750) / 700) ** 2) for k in range(1, 9)) * np.abs(np.sin(np.pi * q / q[-1])) ** .7
	idx = (rng.integers(0, N) + np.arange(n)) % N; np.add.at(crowd, idx, v * rng.uniform(.05, .22))
for i in range(130):             # брязкіт
	n = int(SR * .35); q = np.arange(n) / SR; f0 = rng.uniform(1700, 4200)
	v = sum(np.sin(2 * np.pi * f0 * r * q) * np.exp(-q * (14 + 9 * j)) for j, r in enumerate((1, 1.47, 2.09, 2.56)))
	idx = (rng.integers(0, N) + np.arange(n)) % N; np.add.at(crowd, idx, v * rng.uniform(.02, .10))
save("melee", lowpass(crowd, 5200), 3)
