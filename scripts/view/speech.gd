class_name Speech
extends RefCounted
## Слово полководця перед боєм: три рядки про те, що він справді бачить, — хто навпроти, чия земля, небо, сили.
## Слова вигадано для гри, це не цитати. Вдача — з прапора й мови (tongue): іспанець сухий, француз про честь, німець про платню, швейцарець про жорстокість.

const OPEN := {
	"es": ["Сеньйори солдати. Говоритиму коротко.", "Діти мої, сьогодні без зайвих слів."],
	"fr": ["Панове, на нас дивиться вся Франція.", "Друзі, кращого дня для битви я не бачив."],
	"de": ["Ланцкнехти, платню ви вже порахували. Тепер її треба заробити.", "Брати, хто боїться, хай дивиться в спину сусідові."],
	"ch": ["Кантони з нами. Молитва сказана, далі говорять піки.", "Ми не беремо полонених і самі в полон не йдемо."],
	"it": ["Синьйори, це наша земля. Вони тут гості.", "Знаю кожного з вас. Не підведіть своїх сусідів."],
	"nl": ["Робіть те, що робили на муштрі. Більше нічого не треба.", "Тримайте ряди, і ряди втримають вас."],
	"sv": ["З нами Бог. Хай він побачить добрий стрій.", "Хлопці, порох сухий, то й помолимось."],
	"cz": ["Позаду нас Прага. Далі відступати нікуди.", "Це наш гребінь, і ми на ньому стоїмо."],
	"": ["Солдати, час настав.", "Ну що ж, почнемо."],
}
const LAST := {
	"es": ["Сантьяго, і вперед!", "Тримайте піки рівно, решту зроблять стрільці."],
	"fr": ["Монжуа! За мною!", "Хай сурмачі не шкодують горла!"],
	"de": ["Барабани! Повільний крок.", "Піки вгору, і з Богом."],
	"ch": ["Ріг чуєте? То йдемо.", "Не спиняйтесь, хоч би хто впав."],
	"it": ["Прапори наперед!", "Нехай сьогодні запам'ятають наші імена."],
	"nl": ["Перша шеренга, готуйсь.", "Ґноти запалити. Чекати наказу."],
	"sv": ["Ґноти до полиць. Мушкети до залпу.", "Вперед, жовті й сині!"],
	"cz": ["Стояти, доки стоїть прапор!", "За нашу віру й наше право!"],
	"": ["До зброї!", "По місцях!"],
}


## Три-чотири рядки. side — хто говорить. Слова — із зерна бою: та сама битва починається щоразу трохи інакше.
static func lines(sim, side: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([sim.dice_seed, sim.key, side, "слово"])
	var t := tongue(sim, side)
	var out: Array = [pick(r, OPEN[t])]
	# спершу земля, далі щось одне з решти
	var rest: Array = [foes(sim, side), sky(sim), odds(sim, side), late(sim, side)].filter(func(q): return q != "")
	if ground(sim, side) != "":
		out.append(ground(sim, side))
	elif rest.size() > 1:
		out.append(rest.pop_at(r.randi() % rest.size()))
	if not rest.is_empty():
		out.append(pick(r, rest))
	out.append(pick(r, LAST[t]))
	return out


static func pick(r: RandomNumberGenerator, a: Array) -> String:
	return a[r.randi() % a.size()]


static func chief(sim, side: int):
	for f in sim.forms:
		if f.side == side and f.is_gen:
			return f
	return null


static func tongue(sim, side: int) -> String:
	var g = chief(sim, side)
	var name: String = str(sim.spec["sides"][side]).to_lower()
	for q in [["швейцар", "ch"], ["швед", "sv"], ["чех", "cz"], ["нідерланд", "nl"], ["голланд", "nl"], ["республік", "nl"], ["франц", "fr"], ["венец", "it"], ["флоренц", "it"], ["сієн", "it"], ["ліга", "it"], ["іспан", "es"], ["імпер", "de"]]:
		if name.begins_with(q[0]):
			return q[1]
	var t: String = g.tongue if g != null else ""
	return t if OPEN.has(t) else ""


## Про землю: мури, рів, мету.
static func ground(sim, side: int) -> String:
	if sim.fort.on:
		if sim.fort.ours(side):
			return "Мур пробито, але пролом вузький. Хто в нього полізе, той муситиме пройти через нас."
		return "Он пролом. Хто перший стане на ньому, тому подвійна платня."
	if not sim.ditch.is_empty():
		var mid: Vector2 = (sim.ditch[0] + sim.ditch[1]) * 0.5
		var ours: bool = (mid.y > 0.0) == (side == 0)
		return "Перед нами рів. Хай вони його переходять, а ми постоїмо." if ours else "Бачите рів? Не товптесь на краю. Униз, угору, і вже наверху."
	if not sim.goal.is_empty():
		var g: Dictionary = sim.goal
		if int(g["owner"]) == side:
			return "Ось що ми бережемо: «%s». Звідси ні кроку." % g["name"]
		if int(g["owner"]) == 1 - side:
			return "Ось що нам треба: «%s». Візьмемо, і день наш." % g["name"]
		return "Бачите? «%s». Хто там утримається, той і переможе." % g["name"]
	if not sim.spec.get("rivers", []).is_empty():
		return "Річка не стіна. Шукайте броду й тримайтесь разом."
	return ""


## Про ворога: чим він найстрашніший.
static func foes(sim, side: int) -> String:
	var n := {"swiss": 0, "land": 0, "horse": 0, "guns": 0, "shot": 0, "all": 1}
	for f in sim.forms:
		if f.side == side or f.is_gen:
			continue
		n["all"] += f.men()
		if f.is_guns(): n["guns"] += 1
		elif f.is_cav(): n["horse"] += f.men() * 3
		elif f.type == "battaglia" and f.pike_school == "swiss": n["swiss"] += f.men()
		elif f.type == "landsknecht": n["land"] += f.men()
		for b in f.blocks:
			if b.is_shooter(): n["shot"] += b.n
	if n["swiss"] > n["all"] * 0.3:
		return "Швейцарці йдуть швидко й лише вперед. Не давайте їм битись у чоло: б'ємо з боків."
	if n["land"] > n["all"] * 0.4:
		return "Ландскнехтів багато, та їх теж наймали за гроші. Втрата прапора їх ламає."
	if n["horse"] > n["all"] * 0.45:
		return "Коней у них багато. Побачите, що скачуть, — ставайте тісніше, і кінь на піку не піде."
	if n["guns"] > 1:
		return "Гармати в них добрі. Не стійте під ними: ближче до ворога безпечніше."
	if n["shot"] > n["all"] * 0.4:
		return "Стрільців у них сила. Доходьте швидко: зблизька рушниця — лише палиця."
	return ""


static func sky(sim) -> String:
	if sim.fog > 0.4:
		return "Туман. Тримайтесь прапора й не стріляйте у власну тінь."
	if sim.rain > 0.3:
		return "Дощ. Бережіть ґноти під капелюхом, а піка не мокне."
	if sim.night > 0.4:
		return "Темніє. Бийте тих, хто йде назустріч, і кричіть своє гасло."
	return ""


static func odds(sim, side: int) -> String:
	var p: float = sim.phase.power(side)
	if p < 0.43:
		return "Їх більше. То й що: усім одразу до нас не дістати."
	if p > 0.57:
		return "Нас більше, але кількість б'ється лише тоді, коли тримає стрій."
	return ""


static func late(sim, side: int) -> String:
	var l: Array = sim.late.awaited(side)
	return "" if l.is_empty() else "До нас ідуть: %s. Треба протриматись." % l[0].name
