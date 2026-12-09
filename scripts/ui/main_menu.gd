extends Control
## Головне меню: продовжити, нова гра, завантажити, налаштування.

var _box: VBoxContainer
var _title: Label


func _ready() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)
	_title = Label.new()
	_title.theme_type_variation = &"TitleLabel"
	_title.add_theme_font_size_override("font_size", 56)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.text = "Руїна"
	col.add_child(_title)
	var sub := Label.new()
	sub.text = "Гетьманщина між трьома імперіями, 1657–1687"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(sub)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	col.add_child(_box)
	var ver := Label.new()
	ver.text = "Версія %s" % str(ProjectSettings.get_setting("application/config/version", ""))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 16)
	col.add_child(ver)
	show_main()


func _clear() -> void:
	for c: Node in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _button(text: String, cb: Callable, selected: bool = false) -> Button:
	var b := UiUtil.make_button(text, 60)
	if selected:
		b.theme_type_variation = &"SelectedButton"
	b.pressed.connect(cb)
	_box.add_child(b)
	return b


func show_main() -> void:
	_clear()
	if Session.has_continue():
		var b := _button("Продовжити: %s" % str(Session.slot_info("auto").get("label", "")), func() -> void: Session.continue_from("auto"), true)
		b.grab_focus.call_deferred()
	_button("Нова гра", Session.start_new_game_flow, not Session.has_continue())
	_button("Завантажити", show_load)
	_button("Налаштування", show_settings)
	if OS.get_name() not in ["Android", "iOS", "Web"]:
		_button("Вийти", func() -> void: get_tree().quit())


func show_load() -> void:
	_clear()
	var any := false
	for slot: String in Session.SLOTS:
		var info := Session.slot_info(slot)
		var name := "Автозбереження" if slot == "auto" else "Слот %s" % slot
		if info.is_empty():
			var empty := _button("%s: порожньо" % name, func() -> void: pass)
			empty.disabled = true
			continue
		any = true
		var over := " (партію завершено)" if bool(info.get("over", false)) else ""
		_button("%s: %s%s" % [name, str(info.get("label", "")), over], func() -> void: Session.continue_from(slot))
	if not any:
		var l := Label.new()
		l.text = "Збережених партій ще немає."
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_box.add_child(l)
	_button("Назад", show_main)


func show_settings() -> void:
	_clear()
	var head := Label.new()
	head.theme_type_variation = &"HeaderLabel"
	head.text = "Рівень складності"
	_box.add_child(head)
	var diff: Dictionary = Session.data.rules.get("difficulty", {})
	var levels: Dictionary = diff.get("levels", {})
	var buttons: Array = []
	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	for id: String in diff.get("order", levels.keys()):
		var b := UiUtil.make_button(str((levels[id] as Dictionary).get("name", id)), 56)
		buttons.append(b)
		row.add_child(b)
		b.pressed.connect(func() -> void:
			Session.settings["difficulty"] = id
			Session.save_settings()
			UiUtil.mark_selected(buttons, b)
			desc.text = str((levels[id] as Dictionary).get("desc", "")))
		if id == str(Session.settings.get("difficulty", "normal")):
			UiUtil.mark_selected(buttons, b)
			desc.text = str((levels[id] as Dictionary).get("desc", ""))
	_box.add_child(desc)
	var note := Label.new()
	note.text = "Рівень діє з наступної нової гри."
	note.add_theme_font_size_override("font_size", 17)
	_box.add_child(note)
	var intro := CheckButton.new()
	intro.text = "Показувати вступ перед новою грою"
	intro.button_pressed = bool(Session.settings.get("show_intro", true))
	intro.toggled.connect(func(on: bool) -> void:
		Session.settings["show_intro"] = on
		Session.save_settings())
	_box.add_child(intro)
	if OS.get_name() not in ["Android", "iOS", "Web"]:
		var fs := CheckButton.new()
		fs.text = "На весь екран"
		fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		fs.toggled.connect(func(on: bool) -> void:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED))
		_box.add_child(fs)
	_button("Назад", show_main)
