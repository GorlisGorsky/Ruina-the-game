extends Control
## Екран 1: вибір персонажа.

@onready var character_list: VBoxContainer = %CharacterList
@onready var info: RichTextLabel = %Info
@onready var portrait: TextureRect = %Portrait
@onready var next_button: Button = %NextButton

var _buttons: Array = []


func _ready() -> void:
	var data := Session.data
	for c: Dictionary in data.characters:
		var b := UiUtil.make_button("%s\nСкладність: %s" % [c["name"], UiUtil.difficulty(c)], 72)
		b.icon = UiUtil.portrait(str(c["id"]))
		b.add_theme_constant_override("icon_max_width", 54)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_character_pressed.bind(str(c["id"]), b))
		character_list.add_child(b)
		_buttons.append(b)
	next_button.pressed.connect(func() -> void: Session.go_to(Session.CAPITAL_SELECT))
	_add_continue_buttons()
	if Session.character_id != "":
		var index := 0
		for c: Dictionary in data.characters:
			if c["id"] == Session.character_id:
				_on_character_pressed(Session.character_id, _buttons[index])
			index += 1
	elif not _buttons.is_empty():
		(_buttons[0] as Button).grab_focus()


func _on_character_pressed(id: String, button: Button) -> void:
	Session.character_id = id
	UiUtil.mark_selected(_buttons, button)
	next_button.disabled = false
	var data := Session.data
	var c := data.character(id)
	portrait.texture = UiUtil.portrait(id)
	portrait.visible = portrait.texture != null
	var lines: PackedStringArray = []
	lines.append("[font_size=28][b]%s[/b][/font_size]" % c["name"])
	lines.append("[i]%s, %s[/i]" % [c["title"], c["years"]])
	var diff: Dictionary = c.get("difficulty", {})
	if not diff.is_empty():
		lines.append("[b]Складність: %s.[/b] %s" % [UiUtil.difficulty(c), diff.get("note", "")])
	lines.append("")
	lines.append(str(c["bio"]))
	lines.append("")
	var pp_year := roundi(int(c["power_points"]) * float(data.rules.get("seasons", {}).get("pp_year_mult", 1.0)))
	lines.append("[b]Очки влади:[/b] %d на рік, розкладено по чотирьох сезонах" % pp_year)
	var bonuses: Dictionary = c.get("bonuses", {})
	if not bonuses.is_empty():
		lines.append("[b]На старті:[/b] " + UiUtil.effects_text(data, bonuses))
	var per_year: Dictionary = c.get("per_year", {})
	if not per_year.is_empty():
		lines.append("[b]Щороку:[/b] " + UiUtil.effects_text(data, per_year))
	if float(c.get("tension_per_year", 0)) != 0.0:
		lines.append("[b]Розкол:[/b] напруга між берегами росте швидше")
	if float(c.get("morale", 0)) != 0.0:
		lines.append("[b]Мораль війська:[/b] " + UiUtil.signed(float(c["morale"])))
	if str(c.get("style", "")) != "":
		lines.append("[b]Стиль гри:[/b] " + str(c["style"]))
	lines.append("[b]Особливість:[/b] " + str(c["special"]))
	var unique := data.action(str(c.get("unique_action", "")))
	if not unique.is_empty():
		lines.append("[b]Власне розпорядження:[/b] %s — %s" % [unique.get("name", ""), unique.get("desc", "")])
	if str(c.get("weakness", "")) != "":
		lines.append("[b][color=#8b1a10]Слабкість:[/color][/b] " + str(c["weakness"]))
	var goal: Dictionary = c.get("goal", {})
	if not goal.is_empty():
		lines.append("[b]Особиста мета «%s»:[/b] %s Нагорода: %s" % [goal.get("title", ""), goal.get("text", ""), goal.get("reward_text", "")])
	lines.append("[b]Особисті події:[/b] " + str(c["personal_events"]))
	info.text = "\n".join(lines)
	info.scroll_to_line(0)


## «Продовжити» (автозбереження) і ручні слоти — перед кнопкою «Далі».
func _add_continue_buttons() -> void:
	var footer := next_button.get_parent()
	var idx := next_button.get_index()
	for slot: String in Session.SLOTS:
		var info := Session.slot_info(slot)
		if info.is_empty() or bool(info.get("over", false)):
			continue
		var title := ("Продовжити: %s" if slot == "auto" else "Слот " + slot + ": %s") % str(info.get("label", ""))
		var b := Button.new()
		b.text = title
		b.custom_minimum_size = Vector2(0, 60)
		b.theme_type_variation = &"SelectedButton" if slot == "auto" else &""
		b.pressed.connect(func() -> void: Session.continue_from(slot))
		footer.add_child(b)
		footer.move_child(b, idx)
		idx += 1
