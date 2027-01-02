#!/usr/bin/env python3
"""Таблиця балансу: docs/balance.xlsx <-> дані гри. Копія для правок лежить у Google Таблицях Юрія.

  python3 tools/balance_sheet.py fill <godot>            — записати в docs/balance.xlsx теперішні числа гри
  python3 tools/balance_sheet.py take <завантажена.xlsx>  — показати, що Юрій змінив (нічого не пише)
  python3 tools/balance_sheet.py take <завантажена.xlsx> --write  — і вписати це у файли

docs/balance.xlsx — «основа»: що було в таблиці, коли її віддали. take звіряє три сторони: основу, таблицю Юрія й файли гри.
Число, яке за цей час змінили в самій грі, не затирає, а називає. Потрібен openpyxl.
"""
import copy, json, os, re, subprocess, sys, tempfile
import openpyxl

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/"
BASE = ROOT + "docs/balance.xlsx"
FIGHT = "scripts/sim/battle_combat.gd"
ROLES = ["pike", "sword", "halberd", "shot", "musket", "cav", "gun", "lightgun"]
COLS = {3: ["pike"], 4: ["sword"], 5: ["halberd"], 6: ["shot"], 7: ["musket"], 8: ["cav"], 9: ["gun", "lightgun"]}
NOTES = {
	"SERRY_TIME": "За скільки секунд піки змикаються", "SERRY_STEP": "Метрів між сусідами в зімкненому строю", "OPEN_STEP": "Метрів між сусідами в похідному строю",
	"OPEN_RANK": "Метрів між рядами в похідному строю", "SERRY_TURN": "Зімкнений стрій: частка швидкості повороту", "SERRY_FOOT": "За скільки метрів до піхоти змикаються самі",
	"SERRY_CALM": "Скільки секунд спокою, щоб розімкнутись", "SERRY_TIRE": "Втома зімкнених за секунду", "OPEN_PUSH": "Тиск незімкнених пік", "OPEN_HOLD": "Як незімкнена піка тримає коня",
	"OPEN_BALL": "Утрати від ядра в похідному строю", "SERRY_BALL": "Утрати від ядра в зімкненому строю", "WAVE_GAP": "Через скільки секунд після ряду стріляє наступний",
	"WAVE_WAIT": "Скільки секунд рукави чекають одне на одного", "STOP_PISTOL": "За скільки метрів від ворога стає караколь", "CARBINE_SHOTS": "Набоїв у кінного аркебузира", "RANGE_BOW": "Дальність арбалета, м", "RELOAD_BOW": "Скільки секунд його накручують", "LETHAL_BOW": "Сила болта (на льоту слабшає)", "BOW_PLATE": "Частка сили болта проти лат", "STOP_CARBINE": "Те саме для кінних аркебузирів", "RANGE_CARBINE": "Дальність аркебузи з сідла, м", "ACC_CARBINE": "Влучність аркебузи з сідла",
	"RELOAD_CARBINE": "Скільки секунд її заряджають", "SPREAD_CARBINE": "Розкид кулі, радіани", "LETHAL_CARBINE": "Шанс, що влучання виведе з бою", "SPEED_BALL_CARBINE": "Швидкість кулі, м/с",
}


def read(p): return open(ROOT + p, encoding="utf-8").read()
def num(x): return int(x) if float(x) == int(float(x)) else round(float(x), 6)
## Драгуни ("mount") записані двічі, верхи й пішки, а люди ті самі: рахуємо їх раз, пішими.
def blocks(u): return {c: sum(b["n"] for b in (u["blocks"][-1:] if u.get("mount") else u["blocks"]) if b["role"] in r) for c, r in COLS.items()}

## Рід цілком: дописано все, чого він сам не каже, а бере з "base" (як patch() у scripts/sim/library.gd).
def unit(k):
	u = json.loads(read(f"data/units/{k}.json"))
	return _patch(unit(u["base"]), u) if "base" in u else u


def _patch(base, over):
	if isinstance(base, dict) and isinstance(over, dict):
		out = {**base, **{k: _patch(base[k], v) if k in base else v for k, v in over.items()}}
		return {k: v for k, v in out.items() if v is not None}
	named = lambda q: isinstance(q, list) and q and all(isinstance(e, dict) and "id" in e for e in q)
	if named(base) and named(over):
		mine = {e["id"]: e for e in over}
		return [_patch(e, mine.pop(e["id"])) if e["id"] in mine else e for e in base] + list(mine.values())
	return over



def balance():
	return {k: (sec, v) for sec, d in json.loads(read("data/balance.json")).items() if isinstance(d, dict) for k, v in d.items() if not k.startswith("_")}


def matrix():
	m = re.search(r"const M := (\{.*?\n\})", read(FIGHT), re.S)[1]
	return json.loads(re.sub(r",(\s*\})", r"\1", m))


def row_like(s, frm, to, width):
	for c in range(1, width + 1):
		s.cell(to, c)._style = copy.copy(s.cell(frm, c)._style)


def rows(s, col=2, first=5):
	return {s.cell(r, col).value: r for r in range(first, s.max_row + 1) if s.cell(r, col).value}


## Роди на аркуші «Загони»: ключ → рядок. Нижче на тому ж аркуші — припущення, там у стовпчику B числа.
def kinds(s):
	return {k: r for k, r in rows(s).items() if isinstance(k, str)}


## Кожен рід із data/units має свій рядок: нових дописуємо, а припущення під ними зсуваємо, разом із посиланнями.
def _room(s):
	have = kinds(s)
	new = [f[:-5] for f in sorted(os.listdir(os.path.join(ROOT, "data/units"))) if f.endswith(".json") and f[:-5] not in have]
	last = max(have.values())
	if new:
		s.move_range(f"A{last + 1}:P{s.max_row}", rows=len(new))
	for i, k in enumerate(new, 1):
		s.cell(last + i, 1).value, s.cell(last + i, 2).value = unit(k)["name"], k
	at = next(r for r in range(last, s.max_row + 1) if s.cell(r, 1).value == "Припущення для удару в тил")
	for r in range(5, last + len(new) + 1):
		row_like(s, 5, r, 16)
		s.cell(r, 10).value, s.cell(r, 14).value = f"=SUM(C{r}:I{r})", f"=M{r}-L{r}"
		s.cell(r, 15).value = f"=MIN(0.78,M{r}/'Числа'!$D$101)"
		s.cell(r, 16).value = f"=MAX(0,MIN(0.78,(M{r}-$B${at + 2}-$B${at + 3}-'Числа'!$D$103*$B${at + 1})/('Числа'!$D$101*(1+'Числа'!$D$104))))"


# ---------- дані гри → таблиця ----------
def fill(godot):
	tmp = tempfile.mktemp(".json")
	subprocess.run([godot, "--headless", "--path", ROOT, "res://tools/armies_dump.tscn", "--", tmp], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
	army = json.load(open(tmp))
	order = [k for k in json.loads(read("data/battles.json")).get("_order", []) if k in army]
	order += [k for k in army if k not in order]
	order = [k for k in order if k != "lesson"]          # навчальна: там рахунок ні до чого
	head = subprocess.run(["git", "log", "-1", "--format=%h, %ad", "--date=format:%d.%m.%Y", "--", "data"], cwd=ROOT, capture_output=True, text=True).stdout.strip()
	w = openpyxl.load_workbook(BASE)
	w["Інструкція"]["A2"] = f"Стан гри: гілка main, останні зміни даних {head}"
	w["Інструкція"]["B9"] = "Готово — напиши Claude «інтегруй баланс»: він сам прочитає таблицю, впише зміни в гру й на GitHub і прожене тести. «Зміни для гри» — щоб самому побачити список."
	s = w["Числа"]
	s["A2"] = "Правиш жовтий стовпчик D. Решта аркушів перераховується сама. Стовпчик C — те, що зараз у data/balance.json."
	at = rows(s)
	last = max(at.values())
	for k, (sec, v) in balance().items():
		if k not in at:
			last += 1
			row_like(s, last - 1, last, 7)
			at[k] = last
			s.cell(last, 1).value, s.cell(last, 2).value = sec, k
			s.cell(last, 5).value = f"=IF(C{last}=0,0,D{last}/C{last}-1)"
			s.cell(last, 6).value, s.cell(last, 7).value = "так", NOTES.get(k, "")
		s.cell(at[k], 3).value = s.cell(at[k], 4).value = v
	s.auto_filter.ref = f"A4:G{last}"
	w["Інструкція"]["B16"] = f"Усі {len(at)} чисел balance.json з поясненням. Де в стовпчику «Працює?» стоїть «ні», число код уже не використовує."
	s = w["Хто кого"]
	m = matrix()
	for i, a in enumerate(ROLES):
		for j, b in enumerate(ROLES):
			s.cell(6 + i, 2 + j).value = s.cell(17 + i, 2 + j).value = m[a][b]
	s = w["Загони"]
	s["A2"] = "Правиш жовте: людей, дисципліну, дух. Дух тут для досвіду 1; кожен ступінь досвіду додає 6 духу й 0,08 дисципліни. Джерело: data/units."
	names = {}
	_room(s)
	for k, r in kinds(s).items():
		u = unit(k)
		names[k] = (s.cell(r, 1).value, r)
		n = blocks(u)
		for c in COLS:
			s.cell(r, c).value = n[c]
		s.cell(r, 11).value = u.get("disc", 0.6)
		s.cell(r, 12).value = s.cell(r, 13).value = u["morale"]
	s, t = w["Битви"], w["Війська"]
	s["P4"], s["Q4"] = "Рахунок 25.12, застарів", "Рахунок, останній замір"
	s["A32"] = "Рахунок: комп'ютер проти комп'ютера. Усі історичні битви — по 80 боїв (Падуя — 56), 02.01.2027; «Тиск пік» і «Зімкнути ряди» — по 16, старі. Ті самі бої на різних машинах трохи розходяться, тож різниця в 5–6 боїв із 80 нічого не значить."
	s["A34"] = "Людей і дух загонів порахувала сама гра: доби й поправки окремих загонів уже враховано."
	score = {s.cell(r, 2).value: [s.cell(r, c).value for c in (16, 17, 18)] for r in range(5, 31)}
	for r in range(5, 31):
		if 21 < r < 5 + len(order):            # нижче за старі рядки таблиця без вигляду: беремо з сусіда
			row_like(s, 21, r, 18)
		for c in range(1, 19):
			s.cell(r, c).value = None
	for r in range(5, 301):
		for c in range(1, 13):
			t.cell(r, c).value = None
	line = 5
	assert len(order) <= 26, "битв більше, ніж рядків до приміток (A32): посунь примітки"
	for i, k in enumerate(order):
		b, r = army[k], 5 + i
		vals = [b["name"], k, *b["sides"], *b["spirit"], *b["spirit"]]
		for c, v in enumerate(vals, 1):
			s.cell(r, c).value = v
		pick = lambda col, side: f"=SUMIFS('Війська'!${col}$5:${col}$300,'Війська'!$B$5:$B$300,$B{r},'Війська'!$C$5:$C$300,{side})"
		for c, v in {9: pick("G", 1), 10: pick("G", 2), 11: pick("K", 1), 12: pick("K", 2), 13: f"=K{r}/(K{r}+L{r})", 14: f"={pick('L', 1)[1:]}/({pick('L', 1)[1:]}+{pick('L', 2)[1:]})", 15: f"=M{r}-N{r}"}.items():
			s.cell(r, c).value = v
		for c, v in zip((16, 17, 18), score.get(k, [None] * 3)):
			s.cell(r, c).value = v
		for f in b["forms"]:
			title, ur = names[f["type"]]
			own = f["morale"] - 6 * (f["xp"] - 1)
			g = "G" if f["side"] == 0 else "H"
			e = "E" if f["side"] == 0 else "F"
			total = sum(blocks(unit(f["type"])).values())
			if line > 181:          # далі 181-го рядка таблиця без вигляду: беремо з сусіда
				row_like(t, line - 1, line, 12)
			vals = [b["name"], k, f["side"] + 1, title, None if f["name"] == title else f["name"], f["xp"], f"='Загони'!$J${ur}" if f["n"] == total else f["n"],
				None if own == unit(f["type"])["morale"] else num(own),
				f"=IF(ISNUMBER(H{line}),H{line},'Загони'!$M${ur})+6*(F{line}-1)+'Битви'!${g}${r}", f"=IF(ISNUMBER(H{line}),H{line},'Загони'!$L${ur})+6*(F{line}-1)+'Битви'!${e}${r}",
				f"=G{line}*I{line}/100", f"=G{line}*J{line}/100"]
			for c, v in enumerate(vals, 1):
				t.cell(line, c).value = v
			line += 1
	t.auto_filter.ref = f"A4:L{line - 1}"
	changes(w, at, names, order)
	w.save(BASE)
	print(f"таблицю заповнено: {len(at)} чисел, {len(order)} битв, {line - 5} загонів")


## Аркуш «Зміни для гри» складаємо наново: рядок на кожну жовту клітинку.
def changes(w, at, names, order):
	s = w["Зміни для гри"]
	for r in range(8, s.max_row + 1):
		row_like(s, 7, r, 5)
		for c in range(1, 6):
			s.cell(r, c).value = None
	s["A2"] = "Тут самі з'являються рядки, які ти змінив. Напиши Claude «інтегруй баланс» — він візьме їх звідси сам."
	out = [(f"{k}", "data/balance.json", f"'Числа'!C{r}", f"'Числа'!D{r}") for k, r in sorted(at.items(), key=lambda e: e[1])]
	out += [(f"{k}: дух", f"data/units/{k}.json", f"'Загони'!L{r}", f"'Загони'!M{r}") for k, (_t, r) in names.items()]
	for i, k in enumerate(order):
		out += [(f"{k}: дух сторони {n + 1}", f"data/battles/{k}.json", f"'Битви'!{a}{5 + i}", f"'Битви'!{b}{5 + i}") for n, (a, b) in enumerate((("E", "G"), ("F", "H")))]
	for i, a in enumerate(ROLES):
		out += [(f"{a} проти {b}", FIGHT, f"'Хто кого'!{chr(66 + j)}{17 + i}", f"'Хто кого'!{chr(66 + j)}{6 + i}") for j, b in enumerate(ROLES)]
	# людей і дисципліну таблиця поруч не показує «як було», тож пишемо число сюди
	u = w["Загони"]
	for k, (_t, r) in names.items():
		for c in [*COLS, 11]:
			v = u.cell(r, c).value
			out.append((f"{k}: {'дисципліна' if c == 11 else 'люди, ' + str(u.cell(4, c).value).lower()}", f"data/units/{k}.json", str(v), f"'Загони'!{chr(64 + c)}{r}"))
	for i, (what, where, was, now) in enumerate(out):
		r = 7 + i
		row_like(s, 7, r, 5)
		s.cell(r, 1).value = f'=IF(B{r}=1,"{what}: "&D{r}&" → "&E{r},"")'
		s.cell(r, 2).value = f"=IF({now}<>{was},1,0)"
		s.cell(r, 3).value, s.cell(r, 4).value, s.cell(r, 5).value = where, f"={was}", f"={now}"
	end = 6 + len(out)
	s["A4"] = f'=SUM(B7:B{end})&" змін"'
	s.auto_filter.ref = f"A6:E{end}"


# ---------- таблиця → дані гри ----------
def collect(path):
	w = openpyxl.load_workbook(path)
	out = {("число", k): w["Числа"].cell(r, 4).value for k, r in rows(w["Числа"]).items()}
	for i, a in enumerate(ROLES):
		for j, b in enumerate(ROLES):
			out[("хто кого", a, b)] = w["Хто кого"].cell(6 + i, 2 + j).value
	s = w["Загони"]
	for k, r in kinds(s).items():
		out[("дух", k)], out[("дисципліна", k)] = s.cell(r, 13).value, s.cell(r, 11).value
		for c in COLS:
			out[("люди", k, c)] = s.cell(r, c).value
	s = w["Битви"]
	for k, r in rows(s).items():
		if r <= 21:
			out[("дух битви", k, 0)], out[("дух битви", k, 1)] = s.cell(r, 7).value, s.cell(r, 8).value
	s, nth = w["Війська"], {}
	for r in range(5, 301):
		k = s.cell(r, 2).value
		if k:
			nth[k] = nth.get(k, 0) + 1
			out[("загін", k, nth[k], str(s.cell(r, 4).value), "досвід")] = s.cell(r, 6).value
			out[("загін", k, nth[k], str(s.cell(r, 4).value), "свій дух")] = s.cell(r, 8).value
	return out


def current(key):
	if key[0] == "число": return balance()[key[1]][1]
	if key[0] == "хто кого": return matrix()[key[1]][key[2]]
	if key[0] == "дух": return unit(key[1])["morale"]
	if key[0] == "дисципліна": return unit(key[1]).get("disc", 0.6)
	if key[0] == "люди": return blocks(unit(key[1]))[key[2]]
	return json.loads(read(f"data/battles/{key[1]}.json"))["spirit"][key[2]]


def same(a, b):
	try: return abs(float(a) - float(b)) < 1e-9
	except (TypeError, ValueError): return a == b


## Міняємо саме число, не переписуючи файлу: розкладка й пояснення лишаються.
def put(path, pat, new):
	t = read(path)
	t2, n = re.subn(pat, lambda m: m[1] + str(new), t, count=1, flags=re.S)
	if n != 1:
		raise SystemExit(f"не знайшов місця в {path}: {pat}")
	open(ROOT + path, "w", encoding="utf-8").write(t2)


NUM = r"-?[\d.]+"


def write(key, v):
	v = num(v)
	if key[0] == "число": put("data/balance.json", rf'("{key[1]}": ){NUM}', v)
	elif key[0] == "хто кого": put(FIGHT, rf'(const M := \{{.*?\n\t"{key[1]}": \{{[^}}]*?"{key[2]}": ){NUM}', float(v))
	elif key[0] == "дух": put(f"data/units/{key[1]}.json", rf'("morale": ){NUM}', v)
	elif key[0] == "дисципліна":
		p = f"data/units/{key[1]}.json"
		u = unit(key[1])
		if "disc" in u: put(p, rf'("disc": ){NUM}', v)
		else: put(p, rf'("morale": {NUM})', f', "disc": {v}')
	elif key[0] == "люди":
		p, u = f"data/units/{key[1]}.json", unit(key[1])
		bl = [b for b in u["blocks"] if b["role"] in COLS[key[2]]]
		if not bl or v <= 0:
			return f"частини «{key[2]}» додати чи прибрати можна лише руками"
		own = {b["id"] for b in json.loads(read(p)).get("blocks", []) if "n" in b}
		if any(b["id"] not in own for b in bl):
			return "кількість людей цей рід бере з основи: вписати в його файл руками"
		old, left = sum(b["n"] for b in bl), int(v)
		for i, b in enumerate(bl):
			n = left if i == len(bl) - 1 else round(v * b["n"] / old)
			left -= n
			for x in ([q["id"] for q in u["blocks"]] if u.get("mount") else [b["id"]]):
				put(p, rf'("blocks": \[.*?"id": "{x}"[^}}]*?"n": )\d+', n)
		if "eras" in u:
			return "у файлі є пізніші доби (eras) зі своїм складом: їх не чіпав"
	else:
		a = json.loads(read(f"data/battles/{key[1]}.json"))["spirit"]
		a[key[2]] = v
		put(f"data/battles/{key[1]}.json", r'("spirit": )\[[^\]]*\]', "[%s, %s]" % tuple(num(x) for x in a))


def take(path, go):
	base, mine = collect(BASE), collect(path)
	done, stop = 0, 0
	for key, v in mine.items():
		if key not in base:
			print("НЕВІДОМЕ ", key, v); stop += 1; continue
		if same(v, base[key]):
			continue
		label = " · ".join(str(x) for x in key)
		if key[0] == "загін":
			print(f"РУКАМИ    {label}: {base[key]} → {v}   (data/battles/{key[1]}.json)"); stop += 1; continue
		if not isinstance(v, (int, float)):
			print(f"НЕ ЧИСЛО  {label}: {v!r}"); stop += 1; continue
		now = current(key)
		if same(now, v):
			continue
		if not same(now, base[key]):
			print(f"СУПЕРЕЧКА {label}: було {base[key]}, у таблиці {v}, а в грі вже {now} — не чіпаю"); stop += 1; continue
		note = write(key, v) if go else None
		done += 1
		print(f"{'ВПИСАНО  ' if go else 'ЗМІНА    '} {label}: {base[key]} → {v}" + (f"   ({note})" if note else ""))
	for key in base:
		if key not in mine:
			print("ЗНИКЛО   ", key); stop += 1
	print(f"змін: {done}, потребують ока: {stop}")


if __name__ == "__main__":
	a = sys.argv[1:]
	if len(a) == 2 and a[0] == "fill": fill(a[1])
	elif len(a) >= 2 and a[0] == "take": take(a[1], "--write" in a)
	else: print(__doc__)
