extends PanelContainer
## Дошка (або аркуш) у латунній рамці, за взірцем Empire: Total War. Однакова в бою й на карті кампанії.
## Картинки — assets/campaign/ui_*, малює tools/campaign_ui.py.

const S := preload("res://scripts/ui/style.gd")
const WOOD := preload("res://assets/campaign/ui_wood.webp")
const FRAME := preload("res://assets/campaign/ui_frame.png")

@export var paper := false
@export var pad := 16

static var _frame: StyleBoxTexture


static func frame() -> StyleBoxTexture:
	if _frame == null:
		_frame = StyleBoxTexture.new()
		_frame.texture = FRAME
		_frame.set_texture_margin_all(44)
	return _frame


func _ready() -> void:
	var e := StyleBoxEmpty.new()
	e.set_content_margin_all(pad)
	add_theme_stylebox_override("panel", e)
	mouse_filter = MOUSE_FILTER_STOP
	texture_repeat = TEXTURE_REPEAT_ENABLED
	resized.connect(queue_redraw)


func _draw() -> void:
	var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	draw_rect(Rect2(Vector2(0, 5), size).grow(-1), Color(0, 0, 0, 0.35))
	if paper:
		draw_rect(r, S.PAPER)
		for i in 14:
			draw_rect(r.grow(-i), Color(0.42, 0.27, 0.10, 0.10 - i * 0.007), false, 1.0)
	else:
		draw_texture_rect(WOOD, r, true)
		for i in 18:                          # до країв темніше
			draw_rect(r.grow(-i), Color(0.05, 0.02, 0.0, 0.22 - i * 0.012), false, 1.0)
	draw_style_box(frame(), Rect2(Vector2.ZERO, size))
