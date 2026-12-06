extends Control
## Екран 3: рік правління. Ліворуч — показники, посередині — події
## або розпорядження, праворуч — літопис.

@onready var year_label: Label = %YearLabel
@onready var ruler_label: Label = %RulerLabel
@onready var power_label: Label = %PowerLabel
@onready var stats_label: RichTextLabel = %Stats
@onready var phase_box: VBoxContainer = %PhaseBox
@onready var scroll: ScrollContainer = %Scroll
@onready var chronicle: RichTextLabel = %Chronicle
@onready var hint_label: Label = %HintLabel
@onready var end_year_button: Button = %EndYearButton
@onready var new_game_button: Button = %NewGameButton

var game: RuinaGame
var data: GameData
## Обрані цілі для розпоряджень: id дії -> id цілі.
var _targets: Dictionary = {}


func _ready() -> void:
	data = Session.data
	game = Session.game
	if game == null:
		# Сцену відкрито напряму з редактора (F6): стартуємо пробну партію.
		game = RuinaGame.new(data)
		game.start("vyhovsky", "chyhyryn")
		Session.game = game
	for line in game.chronicle:
		chronicle.append_text(line + "\n")
	game.logged.connect(func(text: String) -> void: chronicle.append_text(text + "\n"))
	game.changed.connect(_refresh)
	end_year_button.pressed.connect(game.end_year)
	new_game_button.pressed.connect(func() -> void:
		Session.game = null
		Session.go_to(Session.CHARACTER_SELECT))
	_refresh()


func _refresh() -> void:
	year_label.text = "%d рік" % game.year
	ruler_label.text = "Ясновельможний гетьман %s · хід %d з %d" % [game.character.get("name", ""), mini(game.turn, game.max_turns), game.max_turns]
	power_label.text = "Очки влади: %d" % game.power_points
	stats_label.text = _stats_text()
	for child in phase_box.get_children():
		child.queue_free()
	match game.phase():
		"events":
			_show_event(game.current_event())
		"orders":
			_show_orders()
		"over":
			_show_result()
	scroll.scroll_vertical = 0


# ---------------------------------------------------------------- показники

func _stats_text() -> String:
	var t: PackedStringArray = []
	t.append("[b]Держава[/b]")
	t.append(_line("money", "%.1f" % game.stat("money")))
	t.append(_line("unity", _num("unity")))
	t.append(_line("population", _num("population")))
	t.append(_line("authority", _num("authority")))
	var tax: Dictionary = (data.rules.get("tax_rates", {}) as Dictionary).get(game.tax_rate, {})
	t.append("Ставка податку: %s" % tax.get("name", game.tax_rate))
	t.append("Полків під булавою: %d з %d" % [game.own_regiment_count(), game.regiments.size()])
	t.append("")
	t.append("[b]Стани[/b]")
	for key in ["starshyna", "gentry", "cossacks", "commoners"]:
		t.append(_line(key, _num(key)))
	t.append("")
	t.append("[b]Сусіди[/b]")
	for key in ["sich", "moscow", "poland", "crimea", "ottomans"]:
		t.append(_line(key, _num(key)))
	if game.flags.has("split"):
		var other := "%s (%s)" % [_num("other_bank"), game.rival_character.get("name", "?")]
		t.append(_line("other_bank", other))
	t.append("")
	t.append("[b]Військо[/b]")
	t.append(_line("army", _num("army")))
	t.append(_line("morale", _num("morale")))
	if game.stat("mercenaries") > 0:
		t.append(_line("mercenaries", _num("mercenaries")))
	if game.flags.has("war_moscow"):
		t.append("[color=#7a1f1a]Війна з Москвою[/color]")
	if game.flags.has("split") and not game.flags.has("united"):
		t.append("Військо суперника: %d тис." % roundi(game.rival_army))
	return "\n".join(t)


func _line(key: String, value: String) -> String:
	var scales: Array = data.rules.get("scales_0_100", [])
	var low: bool = scales.has(key) and not key in ["tension", "authority", "other_bank"] and game.stat(key) < 30
	if low:
		return "%s: [color=#a01010][b]%s[/b][/color]" % [data.stat_name(key), value]
	return "%s: %s" % [data.stat_name(key), value]


func _num(key: String) -> String:
	return str(roundi(game.stat(key)))


# ---------------------------------------------------------------- події

func _show_event(ev: Dictionary) -> void:
	end_year_button.disabled = true
	hint_label.text = "Подій цього року: %d. Оберіть рішення." % game.event_queue.size()
	_add_header(str(ev.get("title", "")))
	_add_text(str(ev.get("text", "")))
	if str(ev.get("history", "")) != "":
		_add_text("[i][color=#6b5233]Як було насправді: %s[/color][/i]" % ev["history"], 16)
	var options: Array = ev.get("options", [])
	for i in options.size():
		var opt: Dictionary = options[i]
		var b := UiUtil.make_button(_option_text(opt))
		b.disabled = not game.option_available(ev, i)
		b.pressed.connect(game.choose_option.bind(i))
		phase_box.add_child(b)


func _option_text(opt: Dictionary) -> String:
	var text := str(opt.get("text", ""))
	var effects: Dictionary = opt.get("effects", {})
	if not effects.is_empty():
		text += "\n" + UiUtil.effects_text(data, effects)
	if opt.has("battle"):
		text += "\nБій: ворог ~%d тис." % int(opt["battle"].get("enemy", 0))
	return text


# ---------------------------------------------------------------- розпорядження

func _show_orders() -> void:
	end_year_button.disabled = false
	hint_label.text = "Витратьте очки влади на розпорядження або завершіть рік."
	_add_header("Розпорядження гетьмана")
	if game.flags.has("split") and not game.flags.has("united"):
		var cond := game.union_conditions()
		_add_text("Умови унії: відносини з іншим берегом ≥ 80 %s, авторитет ≥ 40 %s, перевага у війську або протектор ≥ 70 %s. Потім чекайте нагоди." % [
			_mark(cond["relations"]), _mark(cond["authority"]), _mark(cond["army_or_protector"])], 16)
	for a: Dictionary in data.actions:
		_add_action_row(a)


func _mark(ok: bool) -> String:
	return "✔" if ok else "✘"


func _add_action_row(a: Dictionary) -> void:
	var id: String = a["id"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var cost := "%d ОВ" % int(a.get("pp", 0))
	if float(a.get("money", 0)) > 0:
		cost += ", %d тис. зл." % int(a["money"])
	var details := str(a.get("note", ""))
	var effects: Dictionary = a.get("effects", {})
	if game.flags.has("split") and a.has("effects_after_split"):
		effects = a["effects_after_split"]
	if not effects.is_empty():
		details = UiUtil.effects_text(data, effects) + (". " + details if details != "" else "")
	var button := UiUtil.make_button("%s (%s)\n%s" % [a["name"], cost, details])
	row.add_child(button)

	var target_kind := str(a.get("target", ""))
	if target_kind != "":
		var picker := OptionButton.new()
		picker.custom_minimum_size = Vector2(200, 56)
		var ids: Array = _target_ids(target_kind)
		for target_id: String in ids:
			picker.add_item(_target_name(target_kind, target_id))
		var current := str(_targets.get(id, ids[0] if not ids.is_empty() else ""))
		_targets[id] = current
		picker.select(maxi(0, ids.find(current)))
		picker.item_selected.connect(func(index: int) -> void:
			_targets[id] = ids[index]
			_refresh())
		row.add_child(picker)

	var target := str(_targets.get(id, ""))
	var reason := game.action_block_reason(id, target)
	button.disabled = reason != ""
	button.tooltip_text = reason
	button.pressed.connect(func() -> void: game.do_action(id, str(_targets.get(id, ""))))
	phase_box.add_child(row)


func _target_ids(kind: String) -> Array:
	var ids: Array = []
	match kind:
		"power":
			for key: String in data.powers:
				if key == "other_bank" and not game.flags.has("split"):
					continue
				ids.append(key)
		"regiment":
			for r: Dictionary in data.regiments:
				if game.regiments[r["id"]]["owner"] == RuinaGame.PLAYER:
					ids.append(r["id"])
		"tax_rate":
			for key: String in data.rules.get("tax_rates", {}):
				ids.append(key)
	return ids


func _target_name(kind: String, id: String) -> String:
	match kind:
		"power":
			return str(data.powers.get(id, id))
		"regiment":
			var r: Dictionary = game.regiments[id]
			return "%s (розор. %d, лоял. %d)" % [data.regiment(id).get("name", id), int(r["ruin"]), int(r["loyalty"])]
		"tax_rate":
			return str((data.rules.get("tax_rates", {}) as Dictionary).get(id, {}).get("name", id))
	return id


# ---------------------------------------------------------------- кінець

func _show_result() -> void:
	end_year_button.disabled = true
	hint_label.text = "Партію завершено."
	_add_header(game.result_title)
	_add_text(game.result_text)
	_add_text("Рік: %d. Єдність: %s. Полків під булавою: %d." % [game.year, _num("unity"), game.own_regiment_count()])
	var again := UiUtil.make_button("Почати нову партію")
	again.pressed.connect(func() -> void:
		Session.game = null
		Session.go_to(Session.CHARACTER_SELECT))
	phase_box.add_child(again)


# ---------------------------------------------------------------- допоміжне

func _add_header(text: String) -> void:
	var l := Label.new()
	l.theme_type_variation = &"HeaderLabel"
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phase_box.add_child(l)


func _add_text(bbcode: String, font_size: int = 20) -> void:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_size_override("normal_font_size", font_size)
	r.add_theme_font_size_override("italics_font_size", font_size)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phase_box.add_child(r)
