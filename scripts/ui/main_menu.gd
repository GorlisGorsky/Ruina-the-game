extends Control
## Головне меню: продовжити, нова гра, завантажити, налаштування.

var _box: VBoxContainer
var _title: Label
var _sub: Label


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
	_sub = Label.new()
	_sub.text = "Гетьманщина між трьома імперіями, 1657–1687"
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_sub)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	col.add_child(_box)
	var ver := Label.new()
	ver.text = "Версія %s" % str(ProjectSettings.get_setting("application/config/version", ""))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 16)
	col.add_child(ver)
	show_main()
	Audio.music_for("main_menu")
	Audio.play_ambience("")
	Audio.duck(false)


func _clear() -> void:
	# Назва гри видна всюди, крім налаштувань: там бракує місця по висоті.
	_title.visible = true
	_sub.visible = true
	_box.add_theme_constant_override("separation", 10)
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
	_title.visible = false
	_sub.visible = false
	_box.add_theme_constant_override("separation", 6)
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
	var quick := CheckButton.new()
	quick.text = "Швидка гра: перемога одразу після Возз'єднання"
	quick.button_pressed = bool(Session.settings.get("quick_game", false))
	quick.toggled.connect(func(on: bool) -> void:
		Session.settings["quick_game"] = on
		Session.save_settings())
	_box.add_child(quick)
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
	_add_sound_settings()
	_button("Назад", show_main)


## Звук: три повзунки гучності й «Без звуку»; зберігаються в user://settings.cfg.
func _add_sound_settings() -> void:
	var head := Label.new()
	head.theme_type_variation = &"HeaderLabel"
	head.text = "Звук"
	_box.add_child(head)
	for item: Array in [["Музика", "music_volume"], ["Звуки", "sfx_volume"], ["Атмосфера", "ambience_volume"]]:
		var key: String = item[1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var l := Label.new()
		l.text = item[0]
		l.custom_minimum_size = Vector2(150, 0)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = float(Session.settings.get(key, 0.8))
		s.custom_minimum_size = Vector2(0, 44)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(v: float) -> void:
			Session.settings[key] = v
			Audio.apply_settings())
		s.drag_ended.connect(func(_changed: bool) -> void:
			Session.save_settings()
			if key == "sfx_volume":
				Audio.play_sfx("ui_tap"))
		row.add_child(s)
		_box.add_child(row)
	var mute := CheckButton.new()
	mute.text = "Без звуку"
	mute.button_pressed = bool(Session.settings.get("mute", false))
	mute.toggled.connect(func(on: bool) -> void:
		Session.settings["mute"] = on
		Session.save_settings()
		Audio.apply_settings())
	_box.add_child(mute)
	var tips := CheckButton.new()
	tips.text = "Поради для новачка"
	tips.tooltip_text = "Підказки по кроках у першій партії. Увімкнути знову — поради покажуться ще раз."
	tips.button_pressed = bool(Session.settings.get("tutorial", true))
	tips.toggled.connect(func(on: bool) -> void:
		Session.settings["tutorial"] = on
		if on:
			Session.settings["tutorial_seen"] = []
		Session.save_settings())
	_box.add_child(tips)
