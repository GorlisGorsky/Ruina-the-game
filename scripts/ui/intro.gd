extends Control
## Вступ: коротка передісторія 1648–1657 сторінками (data/intro.json). Дотик — далі.

var _page := 0
var _text: RichTextLabel
var _next: Button
var _counter: Label


func _ready() -> void:
	Audio.music_for("intro")
	Audio.play_ambience("")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 120)
	margin.add_theme_constant_override("margin_right", 120)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	margin.add_child(col)
	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = str(Session.data.intro.get("title", "Руїна"))
	col.add_child(title)
	var years := Label.new()
	years.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	years.text = "1648 — 1657"
	years.add_theme_font_size_override("font_size", 20)
	col.add_child(years)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("normal_font_size", 30)
	_text.add_theme_font_size_override("italics_font_size", 30)
	_text.add_theme_constant_override("line_separation", 10)
	_text.add_theme_color_override("default_color", Color("2b1d0e"))
	_text.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	var skip := UiUtil.make_button("Пропустити", 60)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	skip.custom_minimum_size.x = 220
	skip.pressed.connect(_finish)
	row.add_child(skip)
	_counter = Label.new()
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_counter)
	_next = UiUtil.make_button("Далі", 60)
	_next.size_flags_horizontal = Control.SIZE_SHRINK_END
	_next.custom_minimum_size.x = 280
	_next.theme_type_variation = &"SelectedButton"
	_next.pressed.connect(_advance)
	row.add_child(_next)
	_show()
	_next.grab_focus.call_deferred()


func _pages() -> Array:
	return Session.data.intro.get("pages", [])


func _show() -> void:
	var pages := _pages()
	var last := _page >= pages.size() - 1
	var body := str(pages[_page]) if _page < pages.size() else ""
	if last:
		body += "\n\n[center][i]%s[/i][/center]" % str(Session.data.intro.get("final", ""))
	_text.text = body
	_counter.text = "%d / %d" % [_page + 1, maxi(pages.size(), 1)]
	_next.text = "Обрати гетьмана" if last else "Далі"


func _advance() -> void:
	if _page >= _pages().size() - 1:
		_finish()
		return
	_page += 1
	_show()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		_advance()


func _finish() -> void:
	Session.go_to(Session.CHARACTER_SELECT)
