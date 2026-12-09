class_name Coach
extends Control
## Порадник: затемнює екран, лишаючи світлим лише вікно навколо частини інтерфейсу,
## і показує поруч картку з поясненням. Кроки — data/tutorial.json, ціль кроку дає target_rect.

signal finished

const PAD := 8.0
const GOLD := Color("e8c46b")

## Callable(target: String) -> Rect2 у координатах екрана; порожній Rect2 — без підсвітки.
var target_rect: Callable
var _steps: Array = []
var _i: int = 0
var _hole := Rect2()
var _card: PanelContainer
var _title: Label
var _text: RichTextLabel
var _count: Label
var _next: Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_card = PanelContainer.new()
	_card.theme_type_variation = &"MapCard"
	_card.custom_minimum_size = Vector2(560, 0)
	add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_card.add_child(box)
	var head := HBoxContainer.new()
	_title = Label.new()
	_title.add_theme_font_override("font", preload("res://fonts/RuslanDisplay-Regular.ttf"))
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", Color("8b1a10"))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_count = Label.new()
	_count.add_theme_font_size_override("font_size", 17)
	_count.add_theme_color_override("font_color", Color("6b5233"))
	head.add_child(_count)
	box.add_child(head)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.add_theme_font_size_override("normal_font_size", 21)
	_text.add_theme_font_size_override("bold_font_size", 21)
	box.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var skip := Button.new()
	skip.text = "Без порад"
	skip.tooltip_text = "Більше не показувати поради (увімкнути знову — у налаштуваннях)"
	skip.theme_type_variation = &"SecondaryButton"
	skip.custom_minimum_size = Vector2(160, 52)
	skip.pressed.connect(func() -> void:
		Session.settings["tutorial"] = false
		Session.save_settings()
		_close())
	row.add_child(skip)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_next = Button.new()
	_next.custom_minimum_size = Vector2(180, 52)
	_next.pressed.connect(_advance)
	row.add_child(_next)
	box.add_child(row)
	resized.connect(_layout)


func start(steps: Array) -> void:
	_steps = steps
	_i = 0
	_show()


func _show() -> void:
	var st: Dictionary = _steps[_i]
	_title.text = str(st.get("title", ""))
	_text.text = str(st.get("text", ""))
	_count.text = "%d / %d" % [_i + 1, _steps.size()]
	_next.text = "Далі" if _i < _steps.size() - 1 else "Зрозуміло"
	_hole = Rect2()
	if target_rect.is_valid():
		_hole = target_rect.call(str(st.get("target", "")))
	if _hole.size != Vector2.ZERO:
		_hole = _hole.grow(PAD).intersection(get_viewport_rect())
	_card.reset_size()
	_layout.call_deferred()
	queue_redraw()


func _advance() -> void:
	_i += 1
	if _i >= _steps.size():
		_close()
	else:
		_show()


func _close() -> void:
	finished.emit()
	queue_free()


## Картка — там, де найбільше місця поза підсвіченою ціллю.
func _layout() -> void:
	var vp := get_viewport_rect().size
	var cs := _card.get_combined_minimum_size()
	_card.size = cs
	var pos := (vp - cs) / 2.0
	if _hole.size != Vector2.ZERO:
		var space := {
			"below": vp.y - _hole.end.y, "above": _hole.position.y,
			"right": vp.x - _hole.end.x, "left": _hole.position.x}
		var best := "below"
		var best_room := -INF
		for k: String in space:
			var need: float = cs.y if k in ["below", "above"] else cs.x
			var room: float = space[k] - need
			if room > best_room:
				best_room = room
				best = k
		match best:
			"below":
				pos = Vector2(_hole.get_center().x - cs.x / 2.0, _hole.end.y + 14.0)
			"above":
				pos = Vector2(_hole.get_center().x - cs.x / 2.0, _hole.position.y - cs.y - 14.0)
			"right":
				pos = Vector2(_hole.end.x + 14.0, _hole.get_center().y - cs.y / 2.0)
			"left":
				pos = Vector2(_hole.position.x - cs.x - 14.0, _hole.get_center().y - cs.y / 2.0)
	pos.x = clampf(pos.x, 8.0, vp.x - cs.x - 8.0)
	pos.y = clampf(pos.y, 8.0, vp.y - cs.y - 8.0)
	_card.position = pos


func _draw() -> void:
	var vp := get_viewport_rect()
	var dim := Color(0.08, 0.04, 0.01, 0.62)
	if _hole.size == Vector2.ZERO:
		draw_rect(vp, dim)
		return
	var h := _hole
	draw_rect(Rect2(0, 0, vp.size.x, h.position.y), dim)
	draw_rect(Rect2(0, h.end.y, vp.size.x, vp.size.y - h.end.y), dim)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dim)
	draw_rect(Rect2(h.end.x, h.position.y, vp.size.x - h.end.x, h.size.y), dim)
	draw_rect(h, GOLD, false, 3.0)
