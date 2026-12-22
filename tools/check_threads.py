"""Перевірка, що код у потоках повністю типізований (чому це важливо — scripts/sim/men_shared.gd).
Запуск: python3 tools/check_threads.py [шлях до godot]

Копіює проєкт, вмикає в Godot суворі попередження про типи як помилки й дивиться рядки block.gd,
які виконуються в потоках: від run_job() до кінця файлу."""
import os, re, shutil, subprocess, sys, tempfile
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
godot = sys.argv[1] if len(sys.argv) > 1 else "godot"
F = "scripts/sim/block.gd"
lines = open(os.path.join(root, F), encoding="utf-8").read().split("\n")
start = next(i for i, l in enumerate(lines, 1) if l.startswith("func run_job"))
bad = []
# у потоці не можна чіпати формацію й бій напряму, викликати нетипізоване й користуватись словниками
for i, l in enumerate(lines[start - 1:], start):
	code = re.sub(r'#.*', '', l)
	if re.search(r'\b(f|foe|sim|layout)\.|\brole\b\s*(==|in)|\bfor \w+ in \[|\{', code):
		bad.append((i, "нетипізоване звертання: " + code.strip()))
with tempfile.TemporaryDirectory() as t:
	d = os.path.join(t, "p")
	shutil.copytree(root, d, ignore=shutil.ignore_patterns(".git", "build"))
	with open(os.path.join(d, "project.godot"), "a", encoding="utf-8") as p:
		p.write("\n[debug]\n\n" + "".join("gdscript/warnings/%s=2\n" % w for w in
			("untyped_declaration", "unsafe_property_access", "unsafe_method_access", "unsafe_cast", "unsafe_call_argument")))
	# кожна помилка зупиняє розбір файлу не одразу: Godot друкує їх усі
	out = subprocess.run([godot, "--headless", "--path", d, "--check-only", "--script", "res://" + F], capture_output=True, text=True, timeout=120)
	txt = out.stdout + out.stderr
	for m in re.finditer(r'(?:Parse Error|Warning treated as error): *(.*)\n.*?block\.gd:(\d+)', txt):
		if int(m.group(2)) >= start:
			bad.append((int(m.group(2)), m.group(1)))
	print("Godot перевірив типи, усього зауважень у файлі: %d" % len(re.findall(r'block\.gd:\d+', txt)))
for i, m in sorted(set(bad)):
	print("%s:%d  %s" % (F, i, m))
print("Потоковий код (рядки %d–%d): %s" % (start, len(lines), "є нетипізоване" if bad else "усе типізовано"))
sys.exit(1 if bad else 0)
