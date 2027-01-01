#!/usr/bin/env python3
"""Музика гри: мелодії 16 століття (суспільне надбання), аранжування своє.

python3 tools/make_music.py [назва …]  → assets/music/<назва>.ogg
Треба: pip install mido, fluidsynth, ffmpeg, FluidR3_GM.sf2 (apt install fluid-soundfont-gm; ліцензія MIT).

menu   — «Belle qui tiens ma vie», Арбо, «Orchésographie», 1588 (ноти: Mutopia, CC0)
field  — Павана Луїса Мілана, 1536 (ноти: Mutopia, CC0) і вершницька пісня зі збірки Петера Шеффера, 1513
march  — марш ландскнехтів «Unser liebe Frau vom kalten Bronnen», Форстер, 1556
fight  — «Frisch auf, ihr Landsknecht alle!», близько 1550, і «Der Schwartenhals», Форстер, 1549
"""
import json, os, random, re, subprocess, sys, tempfile
import mido

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.environ.get("SF2", "/usr/share/sounds/sf2/FluidR3_GM.sf2")
SCORES = json.load(open(os.path.join(ROOT, "tools/music_scores.json")))
# інструменти General MIDI
LUTE, VIOL, STRINGS, SACKBUT, SHAWM, BASSOON, FIFE, RECORDER, TIMP, CHOIR, HORN = 24, 42, 48, 57, 68, 70, 72, 74, 47, 52, 60

# мелодія: abc без тактових рисок; довжина «1» — чверть такту маршу
MARCH = "G2G2_B2B2 G4=F2 F2 _B2B2c4 d4z2 d2 d2d2d2d2 _e4d2 d2 d2d2d2c2 _B4z4 d2d2d2c2 _B4G2 G2 _B2B2c2c2 d4z2 d2 d2d2d2d2 _e4d2 dd c2c2_B3A G4d3d c2c2A2A2 G8"
FRISCH = "d4d4e2d2 c4B2c4 c2 d4d4g2d2 d4z2 d2 d4d4e2d2 c4B2c4 c2 d4d4A2G2 =F4z2 F2G2A2 _B2d2c2B2A2G2 =F4z2 F2 _B2c2d4 e2=f2d2e2 d4z2 d2 c2_B2c2d2 _B4G4 d4 =f4e2d4d2 _B4G4 d4 =f4e2d4_B2 c3_BAGA6 G8"
SCHWART = "_B4B4 c4c4 d4d4 d4z2 e2 =f6e2 d4c4 _B2AGA4 G4z2 G2 A4d4 d2c2_B2A2 G6=FE D4z2 _B2 =f6_e2 d4c4 _B2AGA4 G8"
REITER = "_B4A2B4c2 d6G4 g2 =f4ed^c4d2 =f2e4d4 G2 _B4A2B4c2 d6G4 g2 =f4ed^c4d2 =f2e4d4 c2 d4_e2=f4g2 =f4d2_B2c4 _B4 c2d4B2 c2A4G4 G2 d4_B3AB2c2 d4d2 d4c2 d4e2=f4 a2 g4=fed4^c2 d4e2 =f2g2e2 d8"


def abc(s, unit):
	"""→ [(початок, довжина, висота)], довжина всього. Знаки альтерації діють до кінця «слова» (такту)."""
	at, out = 0.0, []
	for bar in s.split():
		acc = {}
		for a, n, o, d in re.findall(r"([_^=]?)([A-Ga-gz])([,']*)(\d*)", bar):
			l = float(d or 1) * unit
			if n != "z":
				if a: acc[n.upper()] = {"_": -1, "^": 1, "=": 0}[a]
				p = 60 + {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[n.upper()] + (12 if n.islower() else 0) + acc.get(n.upper(), 0)
				out.append((at, l, p + 12 * o.count("'") - 12 * o.count(",")))
			at += l
	return out, at


def chords(mel, total, step, root):
	"""Прості тризвуки під мелодію: що довше звучить нота акорду, то краще; зміна акорду краща за тупцювання, кінець — на основі."""
	base = {0: (0, 3, 7), 2: (2, 6, 9), 3: (3, 7, 10), 5: (5, 8, 0), 7: (7, 10, 2), 8: (8, 0, 3), 10: (10, 2, 5)}
	n = int(total / step + 0.5)
	best = {None: (0.0, [])}
	for i in range(n):
		now = {}
		heard = {}
		for s, l, p in mel:
			w = min(s + l, (i + 1) * step) - max(s, i * step)
			if w > 0: heard[(p - root) % 12] = heard.get((p - root) % 12, 0) + w * (1.3 if s <= i * step + 1e-6 else 1.0)
		for r, tri in base.items():
			fit = sum(w if k in tri else -0.9 * w for k, w in heard.items()) / step + (0.3 if r == 0 else 0.0) + (0.15 if r in (10, 3) else 0.0) - (0.6 if r == 2 else 0.0)
			if i in (0, n - 1): fit += 2.0 if r == 0 else 0.0
			prev = max(((v + (0.0 if q != r else -0.1) + (0.15 if q is not None and (q - r) % 12 in (5, 7, 2) else 0.0), path) for q, (v, path) in best.items()), key=lambda e: e[0])
			now[r] = (prev[0] + fit, prev[1] + [r])
		best = now
	path = max(best.values(), key=lambda e: e[0])[1]
	out = []
	for i, r in enumerate(path):
		tri = list(base[r])
		near = {(p - root) % 12 for t, l, p in mel if t < (i + 1) * step - 1e-6 and t + l > i * step + 1e-6}
		for d in (1, -1):          # мелодія бере мі замість мі-бемоль — і терція в акорді така сама, інакше ріже вухо
			if tri[1] not in near and (tri[1] + d) % 12 in near and (tri[1] + d - r) % 12 in (3, 4): tri[1] = (tri[1] + d) % 12
		out.append((i * step, step, [(root + k) % 12 for k in tri]))
	return out


class Song:
	def __init__(self, bpm):
		self.bpm, self.ev, self.ch, self.rng = bpm, [], {}, random.Random(7)

	def voice(self, name, prog, vol=90, pan=64, verb=70):
		c = len(self.ch) + (1 if len(self.ch) >= 9 else 0)
		self.ch[name] = c
		for m in (("program_change", {"program": prog}), ("control_change", {"control": 7, "value": vol}), ("control_change", {"control": 10, "value": pan}), ("control_change", {"control": 91, "value": verb})):
			self.ev.append((0.0, mido.Message(m[0], channel=c, **m[1])))

	def note(self, ch, t, l, p, v, slack=0.012):
		c = self.ch[ch] if isinstance(ch, str) else ch
		t = max(0.0, t + self.rng.uniform(-slack, slack))
		v = max(1, min(127, int(v + self.rng.uniform(-6, 6))))
		self.ev.append((t, mido.Message("note_on", channel=c, note=p, velocity=v)))
		self.ev.append((t + max(0.05, l), mido.Message("note_off", channel=c, note=p)))

	def tune(self, ch, mel, at, v=85, up=0, hold=0.93):
		for s, l, p in mel:
			self.note(ch, at + s, l * hold, p + up, v + (6 if abs(s % 4) < 0.01 else 0))

	def bass(self, ch, cs, at, v=75, low=36, fifth=False, short=1.0):
		for s, l, tri in cs:
			p = low + (tri[0] - low) % 12
			self.note(ch, at + s, l * 0.95 * short, p, v)
			if fifth: self.note(ch, at + s, l * 0.95 * short, p + 7, v - 8)

	def pad(self, ch, cs, at, v=55, low=55):
		for s, l, tri in cs:
			for k in tri: self.note(ch, at + s, l * 0.98, low + (k - low) % 12, v)

	def drum(self, at, beats, pattern, v=90):
		"""pattern: [(удар у долях, нота, сила)] на стільки долей, скільки каже останній елемент."""
		size = pattern[-1]
		t = 0.0
		while t < beats - 0.01:
			for s, n, k in pattern[:-1]:
				if t + s < beats: self.note(9, at + t + s, 0.3, n, v * k, 0.008)
			t += size

	def save(self, name, gain=0.0):
		f = mido.MidiFile(ticks_per_beat=480)
		t = mido.MidiTrack()
		f.tracks.append(t)
		t.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(self.bpm)))
		was = 0
		for at, m in sorted(self.ev, key=lambda e: (e[0], e[1].type == "note_on")):
			now = int(at * 480)
			t.append(m.copy(time=now - was))
			was = now
		tmp = tempfile.mkdtemp()
		f.save(tmp + "/a.mid")
		subprocess.run(["fluidsynth", "-ni", "-g", "0.6", "-R", "1", "-C", "0", "-o", "synth.reverb.room-size=0.72", "-o", "synth.reverb.level=0.55", "-F", tmp + "/a.wav", "-r", "44100", FONT, tmp + "/a.mid"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
		out = os.path.join(ROOT, "assets/music", name + ".ogg")
		os.makedirs(os.path.dirname(out), exist_ok=True)
		subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp + "/a.wav", "-af", f"silenceremove=stop_periods=-1:stop_duration=1.5:stop_threshold=-55dB,loudnorm=I=-20:TP=-2:LRA=9,volume={gain}dB", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "2", out], check=True)
		print(name, os.path.getsize(out) // 1024, "КБ")


# польовий барабан ландскнехтів: важкий крок і дріб до нього (низькі томи, бо барабан був майже метр заввишки)
DEEP, MID, RIM, SNARE, TAMB = 41, 45, 37, 38, 54
STEP = [(0, DEEP, 1.0), (1, DEEP, 0.55), (2, DEEP, 0.9), (2.5, MID, 0.45), (3, DEEP, 0.6), (3.5, MID, 0.4), 4]
ROLL = [(0, DEEP, 1.0), (0.5, MID, 0.4), (1, DEEP, 0.7), (1.5, MID, 0.45), (2, DEEP, 1.0), (2.25, MID, 0.35), (2.5, MID, 0.45), (2.75, MID, 0.5), (3, DEEP, 0.85), (3.5, MID, 0.6), 4]
CHARGE = [(0, DEEP, 1.0), (0.5, DEEP, 0.55), (0.75, MID, 0.45), (1, DEEP, 0.8), (1.5, DEEP, 0.55), (1.75, MID, 0.5), (2, DEEP, 1.0), (2.25, MID, 0.5), (2.5, DEEP, 0.6), (2.75, MID, 0.5), (3, DEEP, 0.9), (3.25, MID, 0.55), (3.5, MID, 0.65), (3.75, MID, 0.7), 4]


def menu():
	s = Song(66)
	s.voice("rec", RECORDER, 84, 50); s.voice("lute", LUTE, 92, 76); s.voice("viol", VIOL, 74, 40); s.voice("str", STRINGS, 52, 64, 90); s.voice("sh", SHAWM, 60, 80); s.voice("tb", SACKBUT, 50, 46)
	b = SCORES["belle"]
	size = 64.0
	for k in range(3):
		at = k * size
		for v in ("T", "B", "Tr"):
			for t, l, p in b[v]: s.note("lute", at + t, l * 1.3, p - 12, 62)
		if k == 0:
			for t, l, p in b["D"]: s.note("rec", at + t, l, p, 74)
		elif k == 1:
			for t, l, p in b["D"]: s.note("viol", at + t, l, p - 12, 80)
			for v in ("T", "B"):
				for t, l, p in b[v]: s.note("str", at + t, l, p - 12, 58)
			s.drum(at, size, [(0, DEEP, 0.55), (1, MID, 0.25), (1.5, MID, 0.25), 2], 80)
		else:
			for t, l, p in b["D"]: s.note("sh", at + t, l, p - 12, 84); s.note("rec", at + t, l, p, 60)
			for v in ("Tr", "T", "B"):
				for t, l, p in b[v]: s.note("tb", at + t, l, p - 12, 70)
			s.drum(at, size, [(0, DEEP, 0.75), (1, MID, 0.4), (1.5, MID, 0.4), (1, TAMB, 0.25), 2], 85)
	s.save("menu")


def field():
	s = Song(104)
	s.voice("lute", LUTE, 100, 58); s.voice("rec", RECORDER, 74, 78); s.voice("viol", VIOL, 66, 44); s.voice("str", STRINGS, 40, 64, 95)
	m = SCORES["milan"]
	g = next(iter(m.values()))
	end = max(t + l for t, l, _ in g)
	for t, l, p in g: s.note("lute", t, l * 1.2, p - 2, 72)
	mel, size = abc(REITER, 1.0)
	cs = chords(mel, size, 3.0, 55)
	at = end + 4
	for k in range(2):
		for t, l, tri in cs:
			p = 40 + (tri[0] - 40) % 12
			for i, q in enumerate([p, p + 12 + (tri[2] - tri[0]) % 12 - 12, 55 + (tri[1] - 55) % 12]): s.note("lute", at + t + i, 1.6, q, 62)
		s.tune("rec" if k == 0 else "viol", mel, at, 78, 0 if k == 0 else -12)
		if k == 1:
			s.pad("str", cs, at, 46); s.tune("rec", mel, at, 50, 0)
			s.drum(at, size, [(0, DEEP, 0.5), (2, MID, 0.3), 3], 70)
		at += size
	s.save("field")


def march():
	s = Song(92)
	s.voice("fife", FIFE, 62, 84); s.voice("sh", SHAWM, 84, 46); s.voice("tb", SACKBUT, 78, 70); s.voice("bn", BASSOON, 74, 54); s.voice("str", STRINGS, 46, 64, 90); s.voice("ch", CHOIR, 60, 64, 100)
	mel, size = abc(MARCH, 0.5)
	cs = chords(mel, size, 2.0, 55)
	s.drum(0, 16, STEP, 96)
	at = 16.0
	for k in range(4):
		s.drum(at, size, STEP if k < 2 else ROLL, 88 + 4 * k)
		if k == 0: s.tune("fife", mel, at, 86, 12)
		if k == 1: s.tune("sh", mel, at, 92); s.bass("bn", cs, at, 80, 41)
		if k == 2: s.tune("ch", mel, at, 92, -12); s.bass("tb", cs, at, 82, 36, True); s.pad("str", cs, at, 52)
		if k == 3: s.tune("sh", mel, at, 98); s.tune("fife", mel, at, 78, 12); s.tune("tb", mel, at, 78, -12); s.bass("bn", cs, at, 88, 36, True); s.pad("str", cs, at, 58)
		at += size
		s.drum(at, 8, STEP, 92)
		at += 8
	s.save("march")


def fight():
	s = Song(132)
	s.voice("sh", SHAWM, 78, 46); s.voice("tb", SACKBUT, 88, 72); s.voice("hn", HORN, 74, 54); s.voice("str", STRINGS, 66, 64, 90); s.voice("vc", VIOL, 86, 40); s.voice("ti", TIMP, 92, 60); s.voice("ch", CHOIR, 66, 64, 100)
	at = 0.0
	s.drum(0, 16, CHARGE, 92)
	for i in range(16): s.note("vc", i, 0.45, 43, 70 + i); s.note("vc", i + 0.5, 0.4, 43 if i % 4 != 3 else 46, 60 + i)
	at = 16.0
	for k, (src, unit) in enumerate([(FRISCH, 0.5), (SCHWART, 0.5), (FRISCH, 0.5)]):
		mel, size = abc(src, unit)
		size = (int((size + 3.99) / 4)) * 4.0
		cs = chords(mel, size, 2.0, 55)
		s.drum(at, size, CHARGE, 88 + 3 * k)
		for t, l, tri in cs:          # гострий поспіх у басі: вісімки на основі акорду
			p = 36 + (tri[0] - 36) % 12
			for i in range(int(l * 2)): s.note("vc", at + t + i * 0.5, 0.38, p + (12 if i % 4 == 3 else 0), 82 if i % 2 == 0 else 66)
			s.note("ti", at + t, 0.8, p, 80)
		s.pad("str", cs, at, 62 + 4 * k)
		if k == 0: s.tune("tb", mel, at, 92, -12)
		if k == 1: s.tune("sh", mel, at, 96); s.bass("hn", cs, at, 74, 43, True)
		if k == 2: s.tune("tb", mel, at, 96, -12); s.tune("sh", mel, at, 88); s.tune("ch", mel, at, 80, -12)
		if k == 3: s.tune("hn", mel, at, 98, -12); s.tune("ch", mel, at, 92); s.bass("tb", cs, at, 84, 36, True)
		at += size
		s.drum(at, 8, CHARGE, 94)
		for i in range(16): s.note("vc", at + i * 0.5, 0.38, 43, 78 if i % 2 == 0 else 62)
		at += 8
	s.save("fight")


if __name__ == "__main__":
	for n in sys.argv[1:] or ["menu", "field", "march", "fight"]: globals()[n]()
