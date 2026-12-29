extends RefCounted
## Кольори й дрібні помічники інтерфейсу.

const PAPER := Color("#efe2c0")
const PAPER_D := Color("#dcc99a")
const INK := Color("#2a1d12")
const RED := Color("#a33327")
const GREEN := Color("#5f7a35")
const GOLD := Color("#c8932b")
const BLUE := Color("#3b6ea5")
const LOST := Color("#fff6d8")          # слід на смужці: щойно втрачене
const ROLE := {"pike": Color("#a33327"), "shot": Color("#3b6ea5"), "musket": Color("#3b6ea5"), "sword": Color("#c8932b"),
	"halberd": Color("#c8932b"), "cav": Color("#6b4a8a"), "gun": Color("#3a3a3e"), "lightgun": Color("#3a3a3e")}


static func bar_color(v: float) -> Color:
	return RED.lerp(GOLD, clampf(v * 2.0, 0.0, 1.0)) if v < 0.5 else GOLD.lerp(GREEN, clampf(v * 2.0 - 1.0, 0.0, 1.0))
