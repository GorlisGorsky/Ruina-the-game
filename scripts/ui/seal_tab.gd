class_name SealTab
extends Button
## Вкладка-печатка нижньої панелі: кругла воскова печатка з іконкою розділу, підпис під нею
## й червоний бейдж із числом (скільки там доступних розпоряджень).

const DISC := preload("res://ui/art/kit/tab_disc.png")
const DISC_ON := preload("res://ui/art/kit/tab_disc_on.png")
const DISC_PX := 58.0

var _disc: TextureRect
var _icon: TextureRect
var _caption: Label
var _badge: Label
var selected: bool = false:
	set(v):
		selected = v
		_update()


func _init(caption: String = "", icon_path: String = "") -> void:
	theme_type_variation = &"SealTab"
	custom_minimum_size = Vector2(104, 88)
	focus_mode = Control.FOCUS_NONE
	clip_contents = false
	_disc = TextureRect.new()
	_disc.texture = DISC
	_disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_disc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.size = Vector2(DISC_PX, DISC_PX)
	add_child(_disc)
	_icon = TextureRect.new()
	if icon_path != "":
		_icon.texture = load(icon_path)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.size = Vector2(32, 32)
	add_child(_icon)
	_caption = Label.new()
	_caption.text = caption
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_theme_font_size_override("font_size", 16)
	_caption.add_theme_constant_override("outline_size", 4)
	_caption.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.02))
	add_child(_caption)
	_badge = Label.new()
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_font_size_override("font_size", 15)
	_badge.add_theme_color_override("font_color", Color(1, 0.96, 0.86))
	var st := StyleBoxFlat.new()
	st.bg_color = Color("b8321f")
	st.border_color = Color("f1e2bf")
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.content_margin_left = 6
	st.content_margin_right = 6
	_badge.add_theme_stylebox_override("normal", st)
	_badge.visible = false
	add_child(_badge)
	tooltip_text = caption
	resized.connect(_layout)
	mouse_entered.connect(_update)
	mouse_exited.connect(_update)
	_update()


## Число на бейджі; 0 ховає бейдж.
func set_badge(n: int) -> void:
	_badge.visible = n > 0
	_badge.text = str(n) if n < 10 else "9+"
	_layout()


func _layout() -> void:
	var cx := size.x / 2.0
	_disc.position = Vector2(cx - DISC_PX / 2.0, 2)
	_icon.position = Vector2(cx - 16, 2 + DISC_PX / 2.0 - 16)
	_caption.position = Vector2(0, DISC_PX + 2)
	_caption.size = Vector2(size.x, 24)
	_badge.reset_size()
	_badge.size = Vector2(maxf(26.0, _badge.get_minimum_size().x), 24)
	_badge.position = Vector2(cx + DISC_PX / 2.0 - 16, 0)


func _update() -> void:
	if _disc == null:
		return
	_disc.texture = DISC_ON if selected else DISC
	var hi := selected or is_hovered()
	_caption.add_theme_color_override("font_color", Color(0.98, 0.9, 0.62) if hi else Color(0.8, 0.7, 0.5))
	_icon.modulate = Color.WHITE if hi else Color(0.85, 0.8, 0.72)
	_disc.scale = Vector2.ONE
