extends Control
## Екран 3: рік правління з вікнами управління у вкладках.
## Угорі — основні ресурси. Вкладки: Карта (полки, листи й звіт канцелярії),
## Внутрішня політика, Зовнішня політика, Військо, Економіка, Літопис.
## Події року приходять листами (LetterView) поверх екрана.
## У кожному вікні ліворуч показники, праворуч його розпорядження.

## Цілі-полки: такі розпорядження віддають з карти, а не з вкладок.
const MAP_TARGETS := ["regiment", "rival_regiment", "rebel_regiment", "occupied_regiment"]
const WINDOW_TABS := ["internal", "foreign", "military", "economy"]
## Порядок показників у прогнозі кінця року.
const FORECAST_KEYS := ["grip", "unity", "money", "population", "starshyna", "gentry", "cossacks", "commoners", "sich",
	"authority", "moscow", "poland", "crimea", "ottomans", "other_bank", "dependency", "tension"]

@onready var year_label: Label = %YearLabel
@onready var resources_label: RichTextLabel = %Resources
@onready var ruler_label: Label = %RulerLabel
@onready var ruler_portrait: TextureRect = %RulerPortrait
var _hetman_panel: Control = null
@onready var power_label: Label = %PowerLabel
@onready var tabs: TabContainer = %Tabs
@onready var year_box: VBoxContainer = %YearBox
@onready var year_scroll: ScrollContainer = %Scroll
@onready var chronicle: RichTextLabel = %Chronicle
@onready var hint_label: Label = %HintLabel
@onready var end_year_button: Button = %EndYearButton
@onready var new_game_button: Button = %NewGameButton
@onready var map_view: MapView = %MapView
@onready var regiment_info: RichTextLabel = %RegimentInfo
@onready var letter_layer: Control = %LetterLayer
@onready var regiment_card: PanelContainer = %RegimentCard
@onready var card_title: RichTextLabel = %CardTitle
@onready var card_scroll: ScrollContainer = %CardScroll
@onready var sheet: Control = %Sheet
@onready var drawer: PanelContainer = %Drawer
@onready var drawer_box: VBoxContainer = %DrawerBox
@onready var report_panel: PanelContainer = %ReportPanel
@onready var drawer_handle: Button = %DrawerHandle
@onready var seal_tabs: HBoxContainer = %SealTabs

@onready var infos := {
	"internal": %InternalInfo, "foreign": %ForeignInfo,
	"military": %MilitaryInfo, "economy": %EconomyInfo,
}
@onready var action_boxes := {
	"internal": %InternalActions, "foreign": %ForeignActions,
	"military": %MilitaryActions, "economy": %EconomyActions,
}

var game: RuinaGame
var data: GameData
## Обрані цілі для розпоряджень: id дії -> id цілі.
var _targets: Dictionary = {}
var _last_phase: String = ""
## Полк, обраний на карті.
var _selected_regiment: String = ""
## Відкритий лист події та чи гравець його згорнув.
var _letter: Control  # LetterView або BattleView
var _letter_event_id: String = ""
var _letter_hidden: bool = false
var _letter_sound_id: String = ""  # лист, для якого вже шурхнув папір
var _end_pulse: Tween
## Кнопки розпоряджень під карткою обраного полку.
var _regiment_actions: VBoxContainer
## 0.11: шухляда листів/звіту зліва, картка полку над картою, розділи аркушем знизу.
const SEAL_TABS := [
	["Карта", "tab_map", "Карта Гетьманщини"],
	["Держава", "tab_internal", "Внутрішня політика"],
	["Рада", "tab_council", "Старшинська рада"],
	["Посольства", "tab_foreign", "Зовнішня політика"],
	["Військо", "tab_military", "Військо"],
	["Скарб", "tab_economy", "Економіка"],
	["Літопис", "tab_chronicle", "Літопис"],
	["Розкол", "tab_split", "Розкол по Дніпру"],
]
const TAB_WINDOWS := ["", "internal", "", "foreign", "military", "economy", "", ""]
## 0.16: вкладка «Розкол» — остання в TabContainer, а її печатка стоїть перед «Літописом».
const SPLIT_TAB := 7
const CARD_W := 420.0
var _seal_buttons: Array[SealTab] = []
var _drawer_open: bool = true
var _drawer_tween: Tween
var _sheet_tween: Tween
var _card_full: bool = false
var _coach: Coach
var _hud_prev := {}
## Тон карти за порою року: зима (0) холодна, весна свіжа, літо тепле, осінь бурштинова.
const SEASON_TINT := [Color(0.88, 0.93, 1.0), Color(0.95, 1.0, 0.93), Color(1.0, 0.98, 0.9), Color(1.0, 0.92, 0.8)]
## Перше натискання «Завершити рік» з невитраченою владою лише попереджає.
var _confirm_end: bool = false
## Графік партії над літописом.
var _chart: HistoryChart
## Рекорд уже записано (щоб не писати двічі).
var _record_saved: bool = false
## Карта зовнішньої політики й обрана на ній держава ("hetmanate" — огляд).
var _dip_map: DiplomacyMap
var _dip_selected: String = "hetmanate"
var _dip_strip: HFlowContainer
## Відкрите меню партії.
var _menu: Control
## Розклад показників для верхньої панелі й відкрита панель із ним.
var _resources_help: String = ""
var _info_panel: Control


func _ready() -> void:
	data = Session.data
	game = Session.game
	if game == null:
		# Сцену відкрито напряму з редактора (F6): стартуємо пробну партію.
		game = RuinaGame.new(data)
		game.start("vyhovsky", "chyhyryn")
		Session.game = game
	_build_council_tab()
	var tab_list: Array = data.windows.get("tabs", [])
	for i in mini(tab_list.size(), tabs.get_tab_count()):
		tabs.set_tab_title(i, str(tab_list[i].get("title", "")))
	tabs.set_tab_title(tabs.get_tab_count() - 1, "Літопис")
	_build_split_tab()
	_selected_regiment = game.capital_id
	map_view.setup(data)
	_regiment_actions = %RegimentActions
	_build_layout()
	# Ціль для пальця — портрет разом із датою: сам портрет надто малий для телефона.
	ruler_portrait.custom_minimum_size = Vector2(44, 48)
	year_label.tooltip_text = "Торкніться — біографія й правління гетьмана."
	for c: Control in [year_label, ruler_portrait, ruler_label]:
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		c.gui_input.connect(func(ev: InputEvent) -> void:
			# Лише миша: на телефоні дотик приходить і як ScreenTouch, і як емульована миша,
			# тож вікно відкривалося й одразу закривалося.
			if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				Audio.play_sfx("ui_tap")
				UiFeel.bump(ruler_portrait, 0.9)
				_show_hetman_panel())
	map_view.regiment_pressed.connect(_on_regiment_pressed)
	map_view.split_pressed.connect(func() -> void: _on_seal_tab(SPLIT_TAB))
	map_view.empty_pressed.connect(func() -> void:
		if _drawer_open and game.phase() != "events":
			_set_drawer(false)
		_hide_card())
	_build_foreign_tab()
	var chron_panel := chronicle.get_parent()
	var chron_box := VBoxContainer.new()
	chron_panel.remove_child(chronicle)
	_chart = HistoryChart.new()
	chron_box.add_child(_chart)
	chronicle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chron_box.add_child(chronicle)
	chron_panel.add_child(chron_box)
	for line in game.chronicle:
		chronicle.append_text(line + "\n")
	game.logged.connect(_on_logged)
	game.changed.connect(_refresh)
	end_year_button.pressed.connect(_on_end_year)
	end_year_button.theme_type_variation = &"SealButton"
	end_year_button.icon = preload("res://ui/icons/power.svg")
	end_year_button.add_theme_constant_override("icon_max_width", 34)
	end_year_button.custom_minimum_size = Vector2(270, 60)
	end_year_button.set_meta("sfx", "season_end")
	Audio.music_for("game_peace")
	resources_label.mouse_filter = Control.MOUSE_FILTER_STOP
	resources_label.gui_input.connect(_on_resources_input)
	new_game_button.pressed.connect(_on_menu)
	new_game_button.text = "Меню"
	_refresh()


func _on_end_year() -> void:
	if game.phase() == "events":
		_letter_hidden = false
		_refresh_letter("events")
		return
	var left := _available_total()
	if not _confirm_end and game.power_points > 0 and left > 0:
		_confirm_end = true
		end_year_button.text = "Ще %d ОВ. Завершити?" % game.power_points
		hint_label.text = "Лишилось очок влади: %d, доступних розпоряджень: %d (до %d перейде на наступний сезон). Натисніть ще раз, щоб завершити сезон." % [game.power_points, left, int(data.rules.get("seasons", {}).get("carry_max", 2))]
		UiFeel.show_hint(end_year_button, hint_label.text)
		return
	_confirm_end = false
	var money_before := game.stat("money")
	game.end_year()
	if game.stat("money") > money_before + 0.5:
		Audio.play_sfx("coins", -3.0)
	Session.autosave()


func _available_total() -> int:
	var n := 0
	for w: String in WINDOW_TABS:
		n += _available_count(w)
	return n


func _on_logged(text: String) -> void:
	chronicle.append_text(text + "\n")


func _on_new_game() -> void:
	Session.start_new_game_flow()


func _on_main_menu() -> void:
	Session.autosave()
	Session.game = null
	Session.go_to(Session.MAIN_MENU)


## Дотик до показників угорі: панель із повним розкладом (на телефоні спливних підказок немає).
func _on_resources_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		_toggle_info_panel()


func _toggle_info_panel() -> void:
	if _info_panel != null:
		_info_panel.queue_free()
		_info_panel = null
		return
	_info_panel = Control.new()
	_info_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_info_panel)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not ev.pressed:
			_toggle_info_panel())
	_info_panel.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"MapCard"
	panel.custom_minimum_size = Vector2(minf(1200.0, size.x - 30.0), 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var head := Label.new()
	head.text = "Показники держави · %s" % game.date_label().to_lower()
	head.add_theme_font_override("font", preload("res://fonts/RuslanDisplay-Regular.ttf"))
	head.add_theme_font_size_override("font_size", 24)
	head.add_theme_color_override("font_color", Color("8b1a10"))
	box.add_child(head)
	var sub := Label.new()
	sub.text = "Стрілка — зміна до кінця сезону, якщо нічого не робити. Нижче — чому."
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color("6b5233"))
	box.add_child(sub)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, minf(540.0, size.y - 170.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var fc := game.forecast()
	var keys := ["power", "grip", "money", "unity", "population", "authority", "regiments"]
	if TwoBanks.active(game):
		keys.append_array(["scales", "dependency"])
	for k: String in keys:
		grid.add_child(_stat_card(k, fc))
	var close_b := UiUtil.make_button("Закрити", 52)
	close_b.pressed.connect(_toggle_info_panel)
	box.add_child(close_b)


## Картка показника у вікні показників: іконка, назва, число й зміна, що це, як змінюється, небезпека,
## а нижче — з чого складається зміна цього сезону.
func _stat_card(key: String, fc: Dictionary) -> Control:
	var help: Dictionary = (data.windows.get("stat_help", {}) as Dictionary).get(key, {})
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = load("res://ui/icons/%s.svg" % key)
	icon.custom_minimum_size = Vector2(52, 52)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("normal_font_size", 18)
	t.add_theme_font_size_override("bold_font_size", 18)
	t.add_theme_font_size_override("italics_font_size", 18)
	t.add_theme_color_override("default_color", Color(0.17, 0.11, 0.05))
	var fkey := "other_bank" if key == "scales" else key
	var value := ""
	match key:
		"power":
			value = str(game.power_points)
		"regiments":
			value = "%d з %d" % [game.controlled_count(), game.regiments.size()]
		"scales":
			value = "%+d" % roundi((game.stat("other_bank") - 50.0) * 2.0)
		"money":
			value = "%.0f" % game.stat("money")
		_:
			value = str(roundi(game.stat(key)))
	var lines: PackedStringArray = []
	var top := "[font_size=22][b]%s[/b]  [color=#8b1a10]%s[/color][/font_size]" % [str(help.get("title", data.stat_name(key))), value]
	if fc.has(fkey):
		var d := game.forecast_change(fkey, fc)
		var good := d >= 0.0 if fkey != "dependency" else d <= 0.0
		if absf(d) >= 0.05:
			top += "  [color=%s][b]%s %s[/b][/color]" % [UiUtil.GOOD if good else UiUtil.BAD, "▲" if d > 0 else "▼", _signed_num(d)]
	if key == "grip":
		top += "  [i](%s)[/i]" % Grip.level_name(game).to_lower()
	lines.append(top)
	if str(help.get("what", "")) != "":
		lines.append(str(help["what"]))
	if str(help.get("how", "")) != "":
		lines.append("[i]%s[/i]" % help["how"])
	if str(help.get("danger", "")) != "":
		lines.append("[color=#a8321b][b]Небезпека:[/b] %s[/color]" % help["danger"])
	if key == "grip":
		var parts: PackedStringArray = []
		for src: Array in Grip.sources(game):
			parts.append("%s %d" % [src[0], roundi(float(src[1]))])
		lines.append("[font_size=16]Складники цілі (зараз %d): %s. [i]Легітимність[/i] — визнання гетьмана законним: обрання, затвердження царем чи королем, дотримані присяги.[/font_size]" % [roundi(Grip.target(game)), ", ".join(parts)])
		var eff := Grip.effects_text(game)
		if eff != "":
			lines.append("[font_size=16]%s[/font_size]" % eff)
	if fc.has(fkey) and not (fc[fkey] as Array).is_empty():
		var reasons: PackedStringArray = []
		for p: Array in fc[fkey]:
			reasons.append("%s %s" % [str(p[0]), _signed_num(float(p[1]))])
		lines.append("[font_size=16][color=#5a4325]За сезон: %s[/color][/font_size]" % UiUtil.iconize(", ".join(reasons), 16))
	t.text = "\n".join(lines)
	row.add_child(t)
	return card


## Вікно гетьмана (торкання портрета або імені вгорі): правління, столиця, мета й розширена біографія.
func _show_hetman_panel() -> void:
	if _hetman_panel != null:
		_hetman_panel.queue_free()
		_hetman_panel = null
		return
	_hetman_panel = Control.new()
	_hetman_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_hetman_panel)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not ev.pressed:
			_show_hetman_panel())
	_hetman_panel.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hetman_panel.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(1150.0, size.x - 40.0), 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var tex := UiUtil.portrait(str(game.character.get("id", "")))
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.custom_minimum_size = Vector2(150, 190)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(pic)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, minf(540.0, size.y - 150.0))
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_color_override("default_color", Color(0.17, 0.11, 0.05))
	text.text = hetman_text(game)
	scroll.add_child(text)
	var close_b := UiUtil.make_button("Закрити", 52)
	close_b.pressed.connect(_show_hetman_panel)
	box.add_child(close_b)


## Текст вікна гетьмана: правління (переваги й вади), столиця, мета, біографія.
static func hetman_text(g: RuinaGame) -> String:
	var c := g.character
	var d := g.data
	var lines: PackedStringArray = []
	lines.append("[font_size=28][b]%s[/b][/font_size]" % c.get("name", ""))
	lines.append("[i]%s, %s. %s[/i]" % [c.get("title", ""), c.get("years", ""), c.get("style", "")])
	lines.append("")
	lines.append("[b]Правління[/b]")
	lines.append(str(c.get("special", "")))
	for t: String in c.get("pros", []):
		lines.append("[color=#2f5a1a]▲ %s[/color]" % t)
	for t: String in c.get("cons", []):
		lines.append("[color=#8b1a10]▼ %s[/color]" % t)
	var dl := g.difficulty_info()
	lines.append("[i]Рівень складності: %s. %s[/i]" % [dl.get("name", g.difficulty), dl.get("desc", "")])
	var active: PackedStringArray = []
	for cnd: Dictionary in g.active_conditionals():
		active.append(str(cnd.get("label", "")))
	if not active.is_empty():
		lines.append("[b]Зараз діє:[/b] %s." % ", ".join(active))
	var pp_year := roundi(int(c.get("power_points", 3)) * float(d.rules.get("seasons", {}).get("pp_year_mult", 1.0)))
	lines.append("[b]Очки влади:[/b] %d на рік." % pp_year)
	var unique := d.action(str(c.get("unique_action", "")))
	if not unique.is_empty():
		lines.append("[b]Власне розпорядження «%s»:[/b] %s" % [unique.get("name", ""), unique.get("desc", "")])
	var cap := d.regiment(g.capital_id)
	lines.append("")
	lines.append("[b]Столиця — %s.[/b] %s" % [cap.get("city", ""), cap.get("capital_text", "")])
	var goal: Dictionary = c.get("goal", {})
	if not goal.is_empty():
		lines.append("")
		var state := {"done": " — досягнуто", "failed": " — не вдалося"}.get(g.goal_state, "") as String
		lines.append("[b]Особиста мета «%s»%s:[/b] %s Нагорода: %s" % [goal.get("title", ""), state, goal.get("text", ""), goal.get("reward_text", "")])
		for item: Array in g.goal_progress():
			lines.append(("✔ " if bool(item[1]) else "○ ") + str(item[0]))
	lines.append("")
	lines.append("[b]Життєпис[/b]")
	lines.append(str(c.get("bio_long", c.get("bio", ""))))
	return "\n".join(lines)


## Меню партії: зберегти в слот, завантажити, нова гра.
func _on_menu() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null
		return
	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_menu)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var head := Label.new()
	head.text = "Партія: %s" % Session.describe(game)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var note := Label.new()
	note.text = "Гра сама зберігається після кожного сезону."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	for slot: String in ["1", "2", "3"]:
		var info := Session.slot_info(slot)
		var row := HBoxContainer.new()
		var save_b := UiUtil.make_button("Зберегти в слот %s" % slot, 52)
		save_b.disabled = game.game_over
		save_b.pressed.connect(func() -> void:
			Session.save_to(slot)
			_on_menu()
			_on_menu())
		row.add_child(save_b)
		var load_b := UiUtil.make_button(("Завантажити: %s" % info.get("label", "")) if not info.is_empty() else "Слот %s порожній" % slot, 52)
		load_b.disabled = info.is_empty()
		load_b.pressed.connect(func() -> void: Session.continue_from(slot))
		row.add_child(load_b)
		box.add_child(row)
	var new_b := UiUtil.make_button("Нова гра", 52)
	new_b.pressed.connect(_on_new_game)
	box.add_child(new_b)
	var menu_b := UiUtil.make_button("Головне меню", 52)
	menu_b.pressed.connect(_on_main_menu)
	box.add_child(menu_b)
	var close_b := UiUtil.make_button("Повернутися до гри", 52)
	close_b.pressed.connect(_on_menu)
	box.add_child(close_b)


func _refresh() -> void:
	year_label.text = game.date_label()
	var fc := game.forecast()
	var hud: PackedStringArray = [
		_hud("power", str(game.power_points), "#e8c56a"),
		_hud("grip", str(roundi(game.stat("grip"))), "#f08a72" if game.stat("grip") < 30.0 else "#e8c56a", _delta_mark("grip", fc)),
		_hud("money", "%.0f" % game.stat("money"), "#e8c56a", _delta_mark("money", fc)),
		_hud("unity", str(roundi(game.stat("unity"))), "#e8c56a", _delta_mark("unity", fc)),
		_hud("population", str(roundi(game.stat("population"))), "#e8c56a"),
		_hud("authority", str(roundi(game.stat("authority"))), "#e8c56a"),
		_hud("regiments", "%d/%d" % [game.controlled_count(), game.regiments.size()], "#e8c56a")]
	if TwoBanks.active(game):
		hud.append(_hud("scales", "%+d" % roundi((game.stat("other_bank") - 50.0) * 2.0), "#e8c56a", _delta_mark("other_bank", fc)))
		hud.append(_hud("dependency", str(roundi(game.stat("dependency"))), "#e8c56a", _delta_mark("dependency", fc)))
	resources_label.text = "   ".join(hud)
	_resources_help = "Зліва направо: очки влади, булава, скарбниця, єдність, люд, авторитет, полки під булавою.\nСтрілки — зміна до кінця сезону, якщо нічого не робити.\n\n%s\n\n%s %s\n\nАвторитет — міжнародний авторитет. %s" % [
		_forecast_plain(fc), Grip.breakdown_text(game), Grip.effects_text(game), str(data.windows.get("authority_help", ""))]
	resources_label.tooltip_text = UiUtil.wrap_text(_resources_help + "\n\n(Торкніться, щоб відкрити розклад.)", 90)
	ruler_portrait.texture = UiUtil.portrait(str(game.character.get("id", "")))
	ruler_label.text = str(game.character.get("name", ""))
	ruler_label.visible = false  # ім'я — у вікні гетьмана (торкніться портрета): у смузі воно обрізалося
	ruler_label.tooltip_text = "Столиця — %s" % data.regiment(game.capital_id).get("city", "")
	ruler_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ruler_label.tooltip_text += ". Торкніться портрета чи імені — біографія й правління гетьмана."
	power_label.visible = false  # очки влади — печаткою на початку смуги показників
	var y0 := int(data.rules.get("start_year", 1657))
	_chart.set_history(game.history, y0, y0 + game.max_turns - 1)
	_refresh_map()

	var phase := game.phase()
	_fill_year_tab(phase)
	_fill_internal()
	_fill_council_tab()
	_fill_split_tab()
	_fill_foreign()
	_fill_military()
	_fill_economy()
	for w: String in WINDOW_TABS:
		if w != "foreign":
			_fill_actions(w)

	# Нові листи сезону: лист по центру, шухляда схована. Після останнього листа в шухляді — звіт канцелярії.
	if phase != _last_phase:
		if phase == "events":
			_letter_hidden = false
			_set_drawer(false, true)
		elif tabs.current_tab == 0:
			_set_drawer(true)
	_last_phase = phase
	_update_seal_tabs(phase)
	_refresh_letter(phase)
	_maybe_coach.call_deferred()
	_hud_float()
	var tint: Color = SEASON_TINT[clampi(game.season, 0, 3)]
	if not map_view.modulate.is_equal_approx(tint):
		create_tween().tween_property(map_view, "modulate", tint, 1.2)
	# Під час листів печатка не завершує сезон, а відкриває шухляду з листами.
	end_year_button.disabled = phase == "over"
	_confirm_end = false
	end_year_button.text = "Завершити сезон"
	end_year_button.set_meta("sfx", "season_end" if phase == "orders" else "letter_open")
	if phase == "events":
		end_year_button.text = "Листів: %d" % game.event_queue.size()
		end_year_button.tooltip_text = "Спершу дайте відповідь на листи сезону."
	else:
		end_year_button.tooltip_text = ""
	_pulse_end_button(phase == "orders")
	match phase:
		"events":
			hint_label.text = "Листів цього сезону: %d. Дайте відповідь на кожен." % game.event_queue.size()
		"orders":
			hint_label.text = "Розпорядження — у вкладках вікон. Коли закінчите, завершіть сезон."
		"over":
			hint_label.text = "Партію завершено."


# ---------------------------------------------------------------- вкладка «Рік»

func _fill_year_tab(phase: String) -> void:
	_clear(year_box)
	if phase != "events":
		var fold := Button.new()
		fold.text = "◀ Згорнути"
		fold.theme_type_variation = &"SecondaryButton"
		fold.size_flags_horizontal = Control.SIZE_SHRINK_END
		fold.custom_minimum_size = Vector2(150, 44)
		fold.tooltip_text = "Сховати звіт і глянути на карту"
		fold.pressed.connect(func() -> void: _set_drawer(false))
		year_box.add_child(fold)
	match phase:
		"events":
			_show_event(game.current_event())
		"orders":
			_show_overview()
		"over":
			_show_result()
	year_scroll.scroll_vertical = 0


## Скринька листів року: перший відкривається, решта чекає черги.
func _show_event(_ev: Dictionary) -> void:
	_add_header(year_box, "Листи до канцелярії")
	for i in game.event_queue.size():
		var ev: Dictionary = game.event_queue[i]
		var letter: Dictionary = ev.get("letter", {})
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var seal := TextureRect.new()
		seal.texture = LetterView.SEAL
		seal.custom_minimum_size = Vector2(40, 40)
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.self_modulate = LetterView.seal_color(str(letter.get("seal", "chancery")))
		row.add_child(seal)
		var caption := "[b]%s[/b]\n[i]%s[/i]" % [str(letter.get("from", "Генеральна канцелярія")), game.fill(str(ev.get("title", "")))]
		if i == 0:
			caption = "[color=#8b1a10]%s[/color]" % caption
		var text := RichTextLabel.new()
		text.bbcode_enabled = true
		text.fit_content = true
		text.scroll_active = false
		text.text = caption
		text.add_theme_font_size_override("normal_font_size", 20)
		text.add_theme_font_size_override("bold_font_size", 20)
		text.add_theme_font_size_override("italics_font_size", 19)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		year_box.add_child(row)
	var open := UiUtil.make_button("Читати лист")
	open.pressed.connect(func() -> void:
		_letter_hidden = false
		_refresh_letter(game.phase()))
	year_box.add_child(open)


## Лист поточної події — по центру над картою (HUD і печатки видно). «Згорнути» ховає його
## в язичок біля лівого краю: можна пройтися вкладками й повернутися до листа.
func _refresh_letter(phase: String) -> void:
	var ev := game.current_event() if phase == "events" else {}
	var id := str(ev.get("id", ""))
	if id != _letter_event_id and id != "":
		_letter_hidden = false
	_letter_event_id = id
	report_panel.visible = true
	if ev.is_empty() or _letter_hidden:
		if _letter != null:
			_letter.queue_free()
			_letter = null
		_update_handle()
		_update_sound()
		return
	if id != _letter_sound_id:
		_letter_sound_id = id
		Audio.play_sfx("drums" if str(ev.get("style", "")) != "" else "letter_open")
	var want_battle := BattleView.handles(ev)
	if _letter != null and (_letter is BattleView) != want_battle:
		_letter.queue_free()
		_letter = null
	if _letter == null:
		_hide_card()
		_letter = BattleView.new() if want_battle else LetterView.new()
		_letter.connect("option_chosen", _on_letter_option)
		_letter.connect("closed", func() -> void:
			_letter_hidden = true
			_refresh_letter(game.phase()))
		letter_layer.add_child(_letter)
	_letter.call("show_event", game, ev)
	_update_handle()
	_update_sound()


const SEASON_AMBIENCE := ["winter", "spring", "summer", "autumn"]


## Музика за станом держави, атмосфера за сезоном; під листом музика тихіша.
func _update_sound() -> void:
	var battle := _letter is BattleView
	var mood := "peace"
	if battle:
		mood = "battle"
	elif not game.active_wars().is_empty():
		mood = "war"
	elif game.deposition_warning() != "" or game.stat("unity") < 30.0:
		mood = "crisis"
	Audio.music_for("game_" + mood)
	Audio.play_ambience("camp" if battle or mood == "war" else SEASON_AMBIENCE[clampi(game.season, 0, 3)])
	Audio.duck(_letter != null and not battle)


func _on_letter_option(index: int) -> void:
	_letter_event_id = ""
	game.choose_option(index)


# ---------------------------------------------------------------- карта

func _on_regiment_pressed(id: String) -> void:
	if id != _selected_regiment:
		Audio.play_sfx("reg_select")
	_selected_regiment = id
	_card_full = false
	if _drawer_open and game.phase() != "events":
		_set_drawer(false)
	regiment_card.visible = true
	_refresh_map()


func _refresh_map() -> void:
	var owners := {}
	for id: String in game.regiments:
		var st: Dictionary = game.regiments[id]
		if game.occupier(id) != "":
			owners[id] = "occupied:" + game.occupier(id)
		elif st["owner"] == RuinaGame.RIVAL:
			owners[id] = "rival"
		elif bool(st.get("rebel", false)):
			owners[id] = "rebel"
		else:
			owners[id] = "player"
	map_view.owners = owners
	map_view.capital = game.capital_id
	map_view.rival_capital = TwoBanks.rival_capital(game)
	map_view.rival_name = "Гетьман %s" % str(game.rival_character.get("name", "")).get_slice(" ", 1) if TwoBanks.active(game) else ""
	map_view.selected = _selected_regiment
	map_view.threatened = game.threatened_regiments()
	var mark := {}
	if TwoBanks.active(game):
		var war := game.at_war("other_bank")
		mark = {"war": war, "sub": ("війна %+d %%" % game.war_score_of("other_bank")) if war else ("терези %+d" % SplitTab.signed_scales(game))}
	map_view.split_mark = mark
	map_view.forces = Campaign.map_forces(game)
	card_title.text = _card_title(_selected_regiment)
	regiment_info.text = _regiment_card(_selected_regiment) if _card_full else _regiment_brief(_selected_regiment)
	_fill_regiment_actions()
	if regiment_card.visible:
		_place_card.call_deferred()
		get_tree().process_frame.connect(_place_card, CONNECT_ONE_SHOT)


## Розпорядження для полку, обраного на карті: свій полк — полковник, відбудова;
## полк суперника — похід чи переманювання. Кнопки-картуші з наслідками іконками.
func _fill_regiment_actions() -> void:
	if _regiment_actions == null:
		return
	_clear(_regiment_actions)
	var id := _selected_regiment
	if id == "" or not game.regiments.has(id) or game.phase() != "orders":
		return
	_fill_army_buttons(id)
	var kinds: Array = []
	if game.occupier(id) != "":
		kinds = ["occupied_regiment"]
	elif game.regiments[id]["owner"] == RuinaGame.RIVAL:
		kinds = ["rival_regiment"]
	elif bool(game.regiments[id].get("rebel", false)):
		kinds = ["rebel_regiment"]
	else:
		kinds = ["regiment"]
	var head_done := false
	for a: Dictionary in data.actions:
		if not kinds.has(str(a.get("target", ""))) or not game.action_relevant(a):
			continue
		var reason := game.action_block_reason(a["id"], id)
		if reason.begins_with("Цей полк не розорений"):
			continue
		if not head_done:
			_card_head("Розпорядження")
			head_done = true
		var cost := "%d ОВ" % game.action_pp(a)
		if game.action_money(a) > 0:
			cost += " · %s зл." % _num(game.action_money(a))
		_card_action(str(a["name"]), cost, ", ".join(game.describe_effects(a.get("effects", {}), false)), reason,
			_on_regiment_action.bind(str(a["id"]), id), str(a.get("note", "")))
	if kinds == ["regiment"]:
		_fill_building_buttons(id)


## Заголовок групи дій у картці полку.
func _card_head(text: String) -> void:
	var head := Label.new()
	head.text = text
	head.add_theme_font_override("font", preload("res://fonts/RuslanDisplay-Regular.ttf"))
	head.add_theme_font_size_override("font_size", 17)
	head.add_theme_color_override("font_color", Color("8b1a10"))
	_regiment_actions.add_child(head)


## Дія в картці полку: назва й ціна, нижче наслідки іконками; причина недоступності — червоним рядком.
func _card_action(title: String, cost: String, effects: String, reason: String, cb: Callable, note: String = "") -> void:
	var text := "[b]%s[/b]" % title
	if cost != "":
		text += "  [color=#e8c56a][font_size=16]%s[/font_size][/color]" % cost if reason == "" else "  [font_size=16]%s[/font_size]" % cost
	if effects != "":
		text += "\n[font_size=17]%s[/font_size]" % UiUtil.iconize(effects, 20, reason == "")
	if reason != "":
		text += "\n[font_size=16][color=#8b1a10]%s[/color][/font_size]" % reason
	var b := UiUtil.rich_button(text, &"", 18)
	b.disabled = reason != ""
	b.tooltip_text = reason if reason != "" else note
	b.pressed.connect(cb)
	_regiment_actions.add_child(b)


## Накази війську з картки полку (без очок влади): вести гетьманське військо, загін.
func _fill_army_buttons(id: String) -> void:
	_card_head("Військо · без очок влади")
	var rows: Array = []
	if game.hetman_at != id:
		var reason := Campaign.move_reason(game, "hetman", id)
		var eta := Campaign.eta(game, "hetman", id) if reason == "" else 0
		var label := "Вести гетьманське військо сюди (%s тис.)" % Campaign.tis(Campaign.hetman_strength(game))
		if game.hetman_dest == id:
			label = "Гетьманське військо вже йде сюди"
			reason = "Наказ уже дано."
		rows.append([label, "дійде за %d %s" % [eta, RuinaGame.plural(eta, "сезон", "сезони", "сезонів")] if reason == "" else "", reason,
			func() -> void: Campaign.order_move(game, "hetman", id)])
	else:
		for share: float in Campaign.sub(game, "detachment", "shares", [0.33]):
			if not game.detachment.is_empty():
				break
			var reason2 := Campaign.split_reason(game, share)
			rows.append(["Виділити загін: %s тис. (%s)" % [Campaign.tis(game.stat("army") * share), Campaign.share_name(share)],
				"веде %s; у бою діє сам" % Campaign.commander_name(game, Campaign.commander_office(game)), reason2,
				func() -> void: Campaign.split_off(game, share)])
	if not game.detachment.is_empty():
		if str(game.detachment["at"]) != id:
			var reason3 := Campaign.move_reason(game, "detachment", id)
			var eta3 := Campaign.eta(game, "detachment", id) if reason3 == "" else 0
			rows.append(["Послати загін сюди (%s тис.)" % Campaign.tis(Campaign.detachment_strength(game)),
				"дійде за %d %s" % [eta3, RuinaGame.plural(eta3, "сезон", "сезони", "сезонів")] if reason3 == "" else "", reason3,
				func() -> void: Campaign.order_move(game, "detachment", id)])
		else:
			rows.append(["Повернути загін до гетьмана", "загін іде до гетьмана й вливається у військо", "",
				func() -> void: Campaign.recall_detachment(game)])
	for row: Array in rows:
		_card_action(str(row[0]), "", "", str(row[2]), row[3] as Callable)
		if str(row[1]) != "":
			var rb: Button = _regiment_actions.get_child(_regiment_actions.get_child_count() - 1)
			var rl: RichTextLabel = rb.get_node("Rich")
			rl.text += "\n[font_size=16][i]%s[/i][/font_size]" % row[1]


## Будови полку: без очок влади, за гроші й робочі руки.
func _fill_building_buttons(id: String) -> void:
	var first := true
	for t: Dictionary in Buildings.types(game):
		var tid := str(t["id"])
		var reason := Buildings.build_reason(game, id, tid)
		if reason.begins_with("Уже"):
			continue
		if first:
			_card_head("Будувати · без очок влади")
			first = false
		var secs := int(t.get("seasons", 2))
		var cost := "%d тис. зл. · %d тис. рук · %d %s" % [int(t.get("cost", 0)), int(t.get("hands", 0)), secs, RuinaGame.plural(secs, "сезон", "сезони", "сезонів")]
		_card_action(str(t["title"]), cost, "щороку: " + Council.effects_text(game, t.get("per_year", {})), reason,
			func() -> void: Buildings.build(game, id, tid), str(t.get("text", "")))


func _on_regiment_action(action_id: String, regiment_id: String) -> void:
	game.do_action(action_id, regiment_id)


## Картка полку: назва полку, полкове місто, стан.
func _regiment_card(id: String) -> String:
	var r := data.regiment(id)
	if r.is_empty():
		return "Торкніться полку на карті."
	var state: Dictionary = game.regiments.get(id, {})
	var notes: PackedStringArray = ["полкове місто — %s" % r["city"]]
	if id == game.capital_id:
		notes.append("гетьманська столиця")
	notes.append("Правобережжя" if r["bank"] == "right" else "Лівобережжя")
	var lines: PackedStringArray = []
	lines.append("[i]%s[/i]" % " · ".join(notes))
	if game.occupier(id) != "":
		lines.append("[color=#a01010][b]Окуповано: %s.[/b][/color] Податків і козаків немає, єдність −1 щороку. Повернути: мир, договір із окупантом, облога чи викуп." % data.powers.get(game.occupier(id), ""))
	elif state.get("owner", RuinaGame.PLAYER) == RuinaGame.RIVAL:
		lines.append("[color=#a01010][b]Під булавою гетьмана іншого берега[/b][/color]")
	elif bool(state.get("rebel", false)):
		lines.append("[color=#a01010][b]Бунтівний полк.[/b][/color] Не платить податків, не дає козаків, єдність −2 щороку. Замирити грошима чи силою; з часом може вщухнути сам або перейти до ворога.")
	var camp := Campaign.regiment_lines(game, id)
	lines.append_array(camp)
	if camp.is_empty() and game.threatened_regiments().has(id):
		lines.append("[color=#a01010][b]На полк наступає ворог![/b][/color]")
	var ruin := int(state.get("ruin", 0))
	lines.append("[b]Люд:[/b] %d тис.   [b]Податок:[/b] %d   [b]Реєстровців:[/b] %d" % [int(r["population"]), maxi(0, int(r["tax"]) - ruin), int(r["registered_cossacks"])])
	lines.append("[b]Лояльність полковника:[/b] %d   [b]Розорення:[/b] %s   [b]Фортеця:[/b] %s" % [
		int(state.get("loyalty", 0)), str(ruin) if ruin > 0 else "немає", "є" if r["fortress"] else "немає"])
	var built := Buildings.summary(game, id)
	if built != "":
		lines.append("[b]Будови:[/b] %s%s" % [built, "" if Buildings.working(game, id) or not game.is_controlled(id) else " — [color=#a01010]полк розорений, будови не діють[/color]"])
	if str(r.get("feature", "")) != "":
		lines.append("[i]%s[/i]" % r["feature"])
	if id == game.capital_id and str(r.get("capital_text", "")) != "":
		lines.append("[b]Столиця:[/b] %s" % r["capital_text"])
	return "\n".join(lines)


## Назва полку в шапці картки.
func _card_title(id: String) -> String:
	var r := data.regiment(id)
	if r.is_empty():
		return ""
	var t := "[font_size=24][color=#8b1a10]%s полк[/color][/font_size]" % r["name"]
	if id == game.capital_id:
		t += " [img=22x22]res://ui/icons/power.svg[/img]"
	return t


## Коротка картка полку: стан, військо поруч і три числа іконками. Решта — під «Більше».
func _regiment_brief(id: String) -> String:
	var r := data.regiment(id)
	if r.is_empty():
		return "Торкніться полку на карті."
	var state: Dictionary = game.regiments.get(id, {})
	var lines: PackedStringArray = []
	var where := "%s · %s" % [r["city"], "Правобережжя" if r["bank"] == "right" else "Лівобережжя"]
	if id == game.capital_id:
		where += " · столиця"
	lines.append("[i]%s[/i]" % where)
	if game.occupier(id) != "":
		lines.append("[color=#a01010][b]Окуповано: %s[/b][/color]" % data.powers.get(game.occupier(id), ""))
	elif state.get("owner", RuinaGame.PLAYER) == RuinaGame.RIVAL:
		lines.append("[color=#a01010][b]Під булавою гетьмана іншого берега[/b][/color]")
	elif bool(state.get("rebel", false)):
		lines.append("[color=#a01010][b]Бунтівний полк[/b][/color]")
	var camp := Campaign.regiment_lines(game, id)
	lines.append_array(camp)
	if camp.is_empty() and game.threatened_regiments().has(id):
		lines.append("[color=#a01010][b]На полк наступає ворог![/b][/color]")
	var ruin := int(state.get("ruin", 0))
	var nums := "[img=22x22]res://ui/icons/population.svg[/img] [b]%d[/b] тис.    [img=22x22]res://ui/icons/money.svg[/img] [b]%d[/b] податку    [img=22x22]res://ui/icons/regiments.svg[/img] вірність [b]%d[/b]" % [
		int(r["population"]), maxi(0, int(r["tax"]) - ruin), int(state.get("loyalty", 0))]
	lines.append(nums)
	if ruin > 0:
		lines.append("[color=#a01010]Розорення: %d[/color]" % ruin)
	return "\n".join(lines)


# ---------------------------------------------------------------- розкладка 0.11

## Нижня панель печаток, шухляда, картка полку, аркуш розділів.
func _build_layout() -> void:
	for i in SEAL_TABS.size():
		var spec: Array = SEAL_TABS[i]
		var st := SealTab.new(str(spec[0]), "res://ui/icons/%s.svg" % spec[1])
		st.tooltip_text = str(spec[2])
		st.set_meta("sfx", "ui_tab")
		st.pressed.connect(_on_seal_tab.bind(i))
		seal_tabs.add_child(st)
		_seal_buttons.append(st)
		if i == SPLIT_TAB:
			seal_tabs.move_child(st, SPLIT_TAB - 1)
			st.visible = false
	tabs.tab_changed.connect(_on_tab_changed)
	drawer_handle.icon = LetterView.SEAL
	drawer_handle.add_theme_constant_override("icon_max_width", 46)
	drawer_handle.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	drawer_handle.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drawer_handle.set_meta("sfx", "letter_open")
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		drawer_handle.add_theme_color_override(k, LetterView.seal_color("chancery").lightened(0.15))
	card_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	drawer_handle.pressed.connect(func() -> void:
		_hide_card()
		if game.phase() == "events":
			_letter_hidden = false
			_refresh_letter("events")
		else:
			_set_drawer(true))
	%CardClose.pressed.connect(_hide_card)
	%CardClose.tooltip_text = "Закрити картку полку"
	%CardMore.tooltip_text = "Усе про полк: будови, особливості, столиця"
	%CardMore.pressed.connect(func() -> void:
		_card_full = not _card_full
		%CardMore.text = "Менше" if _card_full else "Більше"
		_refresh_map())
	_on_tab_changed(tabs.current_tab)


func _on_seal_tab(i: int) -> void:
	if _letter != null:
		# Під час листа печатка відкриває розділ, а лист згортається в язичок.
		_letter_hidden = true
		_refresh_letter(game.phase())
	if i == 0 and tabs.current_tab == 0:
		if game.phase() == "events":
			_letter_hidden = false
			_refresh_letter("events")
			return
		# Повторний дотик до «Карти» — шухляда то відкривається, то ховається.
		_set_drawer(not _drawer_open)
		return
	tabs.current_tab = i


func _on_tab_changed(i: int) -> void:
	for k in _seal_buttons.size():
		_seal_buttons[k].selected = k == i
	var show := i != 0
	if show:
		_hide_card()
		_set_drawer(false, true)
		if not sheet.visible:
			sheet.visible = true
			sheet.modulate.a = 0.0
			var t: Control = tabs
			t.position.y = 10.0 + 60.0
			if _sheet_tween != null:
				_sheet_tween.kill()
			_sheet_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_sheet_tween.tween_property(sheet, "modulate:a", 1.0, 0.16)
			_sheet_tween.tween_property(t, "position:y", 10.0, 0.22)
	else:
		sheet.visible = false
	_update_handle()


## Відкриває чи ховає ліву шухляду (листи або звіт канцелярії). quick — без анімації.
func _set_drawer(open: bool, quick: bool = false) -> void:
	_drawer_open = open
	if open:
		_hide_card()
	if _drawer_tween != null:
		_drawer_tween.kill()
	var w := drawer.size.x if drawer.size.x > 10.0 else 704.0
	var target := 0.0 if open else -w - 24.0
	if open:
		drawer.visible = true
	if quick or not is_inside_tree():
		drawer.position.x = target
		drawer.visible = open
	else:
		_drawer_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_drawer_tween.tween_property(drawer, "position:x", target, 0.24)
		if not open:
			_drawer_tween.tween_callback(func() -> void: drawer.visible = false)
	_update_handle()


## Язичок шухляди: печатка й число листів (або «Звіт»), видно, коли шухляда схована на карті.
func _update_handle() -> void:
	if drawer_handle == null or game == null:
		return
	if game.phase() == "events":
		drawer_handle.visible = _letter == null
	else:
		drawer_handle.visible = not _drawer_open and tabs.current_tab == 0
	if game.phase() == "events":
		var n := game.event_queue.size()
		drawer_handle.text = "%d\n%s" % [n, RuinaGame.plural(n, "лист", "листи", "листів")]
		drawer_handle.tooltip_text = "Листи сезону"
	else:
		drawer_handle.text = "Звіт"
		drawer_handle.tooltip_text = "Звіт канцелярії: прогноз і тривожні вісті"


## Бейджі на печатках: скільки розпоряджень доступно в розділі.
func _update_seal_tabs(phase: String) -> void:
	for i in _seal_buttons.size():
		var w: String = TAB_WINDOWS[i]
		_seal_buttons[i].set_badge(_available_count(w) if w != "" and phase == "orders" else 0)
	if _seal_buttons.size() > SPLIT_TAB:
		_seal_buttons[SPLIT_TAB].set_badge(SplitTab.available_count(game, data))


func _hide_card() -> void:
	regiment_card.visible = false


## Ставить картку полку поруч із полковим містом, щоб не закривала сам полк.
func _place_card() -> void:
	if not regiment_card.visible:
		return
	var area := Rect2(map_view.global_position, map_view.size)
	var want := regiment_info.get_content_height() + _regiment_actions.get_combined_minimum_size().y \
		+ maxf(44.0, card_title.get_content_height()) + 58.0
	if _regiment_actions.get_child_count() > 0:
		want += 6.0
	var h := clampf(want, 160.0, area.size.y - 16.0)
	regiment_card.size = Vector2(CARD_W, h)
	var p := map_view.global_position + map_view.town_position(_selected_regiment)
	var x := p.x + 44.0
	if x + CARD_W > area.end.x - 8.0:
		x = p.x - 44.0 - CARD_W
	x = clampf(x, area.position.x + 8.0, area.end.x - CARD_W - 8.0)
	var y := clampf(p.y - h * 0.35, area.position.y + 8.0, area.end.y - h - 8.0)
	regiment_card.global_position = Vector2(x, y)



func _show_overview() -> void:
	_add_header(year_box, "Звіт канцелярії: %s (рік %d з %d)" % [game.date_label().to_lower(), mini(game.turn, game.max_turns), game.max_turns])
	var lines: PackedStringArray = []
	lines.append("Ясновельможний гетьмане! На всі листи цього сезону дано відповідь. Час розпорядитися державою.")
	var sdesc: Array = data.rules.get("seasons", {}).get("desc", [])
	if sdesc.size() == 4:
		lines.append("[i]%s[/i]" % sdesc[game.season])
	lines.append("")
	lines.append("[b]Очок влади:[/b] %d. Розпорядження — у розділах (печатки внизу):" % game.power_points)
	var tab_list: Array = data.windows.get("tabs", [])
	for i in range(1, tab_list.size()):
		var id: String = tab_list[i]["id"]
		if id == "council":
			lines.append("• %s — урядники й доручення, без очок влади" % _tab_caption(i))
			continue
		lines.append("• %s — доступно %d" % [_tab_caption(i), _available_count(id)])
	lines.append("")
	lines.append("[b]Прогноз на кінець сезону[/b] [i](якщо нічого не робити)[/i]:")
	var fc := game.forecast()
	for key: String in FORECAST_KEYS:
		if not fc.has(key):
			continue
		lines.append(_forecast_line(key, fc))
	var warnings := _warnings()
	if not warnings.is_empty():
		lines.append("")
		lines.append("[b][color=#a01010]Тривожні вісті:[/color][/b]")
		for w in warnings:
			lines.append("• " + w)
	_add_text(year_box, "\n".join(lines))


## Назва розділу так, як на печатці внизу (і повна в дужках).
func _tab_caption(i: int) -> String:
	if i < SEAL_TABS.size():
		return "[b]%s[/b] (%s)" % [SEAL_TABS[i][0], str(SEAL_TABS[i][2]).to_lower()]
	return ""


func _warnings() -> PackedStringArray:
	var w: PackedStringArray = []
	var dep := game.deposition_warning()
	if dep != "":
		w.append("[b]%s[/b]" % dep)
	for key in ["unity", "starshyna", "gentry", "cossacks", "commoners", "sich"]:
		if game.stat(key) < 30:
			w.append("%s: лише %d" % [data.stat_name(key), roundi(game.stat(key))])
	if float(game.income_breakdown()["total"]) < 0:
		w.append("Скарбниця порожніє")
	for p: String in game.active_wars():
		w.append("Триває війна: %s" % data.powers.get(p, p))
	var occ := game._count_where("occupied")
	var reb := game._count_where("rebel")
	if occ > 0:
		w.append("Окупованих полків: %d" % occ)
	if reb > 0:
		w.append("Бунтівних полків: %d" % reb)
	var min_regs := int(data.rules.get("defeat", {}).get("min_regiments", 3))
	if game.controlled_count() <= min_regs + 1:
		w.append("Під булавою лише %d полків: менше %d — кінець гри" % [game.controlled_count(), min_regs])
	return w


func _available_count(window: String) -> int:
	var n := 0
	for a: Dictionary in data.actions:
		if game.action_window(a) != window or not game.action_relevant(a):
			continue
		var kind := str(a.get("target", ""))
		var ids: Array = [""] if kind == "" else _target_ids(kind)
		for t: String in ids:
			if game.action_block_reason(a["id"], t) == "":
				n += 1
				break
	return n


func _show_result() -> void:
	_add_header(year_box, game.result_title)
	_add_text(year_box, game.result_text)
	_add_text(year_box, "%s. Єдність: %d. Полків під булавою: %d." % [game.date_label(), roundi(game.stat("unity")), game.controlled_count()])
	var sc := game.score()
	var cid := str(game.character.get("id", ""))
	var best := _best_score(cid)
	var old_title := Finale.best_title(data, cid)
	var new_title := false
	if not _record_saved:
		_record_saved = true
		if int(sc["total"]) > best:
			_save_best(cid, int(sc["total"]))
		new_title = Finale.save_title(game)
	# 0.19: титул і літопис.
	var t := Finale.title(game)
	var tc := PanelContainer.new()
	var tst := StyleBoxFlat.new()
	tst.bg_color = Color("3a2414") if game.victory else Color("4a1c14")
	tst.border_color = Color("c9a040")
	tst.set_border_width_all(3)
	tst.set_corner_radius_all(8)
	tst.set_content_margin_all(16)
	tc.add_theme_stylebox_override("panel", tst)
	var tl := RichTextLabel.new()
	tl.bbcode_enabled = true
	tl.fit_content = true
	tl.scroll_active = false
	tl.add_theme_color_override("default_color", Color("f3e6c8"))
	tl.add_theme_font_size_override("normal_font_size", 18)
	tl.add_theme_font_size_override("bold_font_size", 30)
	var badge := ""
	if new_title and old_title.is_empty():
		badge = "\n[color=#e8c860]Перший титул за цього гетьмана![/color]"
	elif new_title:
		badge = "\n[color=#e8c860]Новий найвищий титул (був «%s»)![/color]" % old_title.get("title", "")
	elif not old_title.is_empty() and str(old_title.get("id", "")) != str(t.get("id", "")):
		badge = "\n[color=#bfae8a]Найвищий титул за цього гетьмана — «%s».[/color]" % old_title.get("title", "")
	tl.text = "[center][color=#c9a040]ТИТУЛ[/color]\n[b]«%s»[/b]\n[i]%s[/i]%s[/center]" % [t.get("title", ""), t.get("text", ""), badge]
	tc.add_child(tl)
	year_box.add_child(tc)
	_add_header(year_box, "Літопис %d року" % game.year)
	_add_text(year_box, "\n\n".join(Finale.epilogue(game)))
	var lines: PackedStringArray = []
	lines.append("[b]Підсумковий бал: %d[/b]%s" % [int(sc["total"]), "  [color=#2f6b1f][b]Новий рекорд за цього гетьмана![/b][/color]" if int(sc["total"]) > best else "  (рекорд — %d)" % best])
	var parts: PackedStringArray = []
	for k: String in sc["parts"]:
		if int(sc["parts"][k]) != 0:
			parts.append("%s %d" % [k, int(sc["parts"][k])])
	lines.append("[i]%s[/i]" % ", ".join(parts))
	var sb: Array = Finale.speed_bonus(game)
	if str(sb[1]) != "":
		lines.append("[i]%s.[/i]" % ("Бонус за швидкість: " + str(sb[1]) if int(sb[0]) > 0 else str(sb[1]).left(1).to_upper() + str(sb[1]).substr(1)))
	lines.append("")
	lines.append("[b]А в історії:[/b] %s гетьманував %s. %s" % [game.character.get("name", ""), game.character.get("years", ""), _history_note()])
	_add_text(year_box, "\n".join(lines))
	var again := UiUtil.make_button("Почати нову партію")
	again.pressed.connect(_on_new_game)
	year_box.add_child(again)


# ---------------------------------------------------------------- вікна: показники

func _fill_internal() -> void:
	var box := _info_box("internal")
	var t: PackedStringArray = []
	_append_goal(t)
	_tile(box, "", "Гетьман і мета", "", -1.0, "\n".join(t).strip_edges())
	var g := game.stat("grip")
	var rada := float(Grip.r(game, "rada_below", 15))
	_tile(box, "grip", "Булава", "%d · %s" % [roundi(g), Grip.level_name(game).to_lower()], g / 100.0,
		"[i]%s[/i]\nЦіль: %d — до неї булава тягнеться щосезону." % [Grip.effects_text(game), roundi(Grip.target(game))],
		Color("a8321b") if g < rada + 10.0 else Color("c9a040"))
	var parts: PackedStringArray = []
	for src: Array in Grip.sources(game):
		parts.append("• %s — %d (вага %d %%)" % [src[0], roundi(float(src[1])), roundi(float(src[2]) * 100.0)])
	for pr: Array in Grip.pressures(game):
		parts.append("• %s %s" % [pr[0], UiUtil.signed(float(pr[1]))])
	_details(box, "З чого складається булава", "\n".join(parts) + "\n\n[i]Легітимність — визнання гетьмана законним: дають обрання на раді й затвердження царем чи королем, забирають порушені присяги й розігнані ради. Військова слава росте з перемог і взятих полків, падає з поразок і з часом забувається. Вірність генеральної старшини — середня по урядниках (вакантний уряд рахується як %d); урядники — у розділі «Рада».[/i]" % int(Council.r(game, "vacant_loyalty", 20)))
	_tile(box, "unity", "Єдність", str(roundi(game.stat("unity"))), game.stat("unity") / 100.0,
		"Щороку зсувається від настрою станів і падає через Руїну. На нулі держава розпадається.", Color("a8321b") if game.stat("unity") < 30 else Color("4e7a3a"))
	_section(box, "Стани")
	var weights: Dictionary = data.rules.get("estate_weights", {})
	for e: Dictionary in data.windows.get("estates", []):
		var key: String = e["id"]
		var v := game.stat(key)
		_tile(box, "", data.stat_name(key).get_slice(" (", 0), "настрій %d · вага %d %%" % [roundi(v), roundi(float(weights.get(key, 0)) * 100.0)], v / 100.0,
			"[font_size=16][color=#4e7a3a]Хоче:[/color] %s\n[color=#a8321b]Злить:[/color] %s[/font_size]" % [e["wants"], e["angers"]], _mood_color(v))
	var sich: Dictionary = data.windows.get("sich", {})
	var sv := game.stat("sich")
	_tile(box, "", "Запорозька Січ", "приязнь %d" % roundi(sv), sv / 100.0,
		"[font_size=16][i]%s %s[/i][/font_size]" % [sich.get("text", ""), sich.get("drift", "")], _mood_color(sv))


func _fill_foreign() -> void:
	ForeignCard.fill(self, action_boxes["foreign"], _dip_selected)
	if _dip_map != null:
		_dip_map.selected = _dip_selected
		_dip_map.queue_redraw()
	_fill_dip_strip()


## Вкладка «Зовнішня політика»: ліворуч карта держав, праворуч картка обраної.
func _build_foreign_tab() -> void:
	var info_label: RichTextLabel = infos["foreign"]
	var panel := info_label.get_parent()
	panel.remove_child(info_label)
	info_label.queue_free()
	infos.erase("foreign")
	(panel as Control).size_flags_stretch_ratio = 1.25
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	_dip_map = DiplomacyMap.new()
	_dip_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dip_map.custom_minimum_size = Vector2(300, 240)
	_dip_map.setup(game)
	_dip_map.power_pressed.connect(_on_power_pressed)
	vb.add_child(_dip_map)
	_dip_strip = HFlowContainer.new()
	_dip_strip.add_theme_constant_override("h_separation", 4)
	_dip_strip.add_theme_constant_override("v_separation", 4)
	vb.add_child(_dip_strip)
	var actions_panel := (action_boxes["foreign"] as Control).get_parent().get_parent() as Control
	actions_panel.size_flags_stretch_ratio = 1.0


func _fill_dip_strip() -> void:
	if _dip_strip == null:
		return
	_clear(_dip_strip)
	for pid: String in _dip_map.visible_powers():
		var b := Button.new()
		var label := _dip_map.short_name(pid)
		if pid == "other_bank":
			label += " %+d" % roundi((game.stat(pid) - 50.0) * 2.0)
		elif pid != "hetmanate":
			label += " %d" % roundi(game.stat(pid))
		if game.at_war(pid):
			label += " ⚔"
		b.text = label
		b.custom_minimum_size = Vector2(0, 46)
		b.add_theme_font_size_override("font_size", 18)
		b.theme_type_variation = &"SelectedButton" if pid == _dip_selected else &""
		b.pressed.connect(_on_power_pressed.bind(pid))
		_dip_strip.add_child(b)


func _on_power_pressed(pid: String) -> void:
	if pid == "other_bank" and SplitTab.visible(game):
		# Розкол — окрема вкладка: щит «Іншого берега» веде туди.
		_on_seal_tab(SPLIT_TAB)
		return
	_dip_selected = pid
	_fill_foreign()
	var scroll := (action_boxes["foreign"] as Control).get_parent() as ScrollContainer
	scroll.scroll_vertical = 0


func _power_status(p: Dictionary) -> String:
	for pair: Array in p.get("statuses", []):
		var flag := str(pair[0])
		if flag == "" or game.flags.has(flag):
			return str(pair[1])
	return ""


func _fill_military() -> void:
	var box := _info_box("military")
	var mt := int(data.rules.get("max_training", 6))
	_tile(box, "regiments", "Військо", "%s тис." % _num(snappedf(game.stat("army"), 0.1)), -1.0,
		"Найманців: %d загонів" % roundi(game.stat("mercenaries")))
	_tile(box, "", "Мораль", str(roundi(game.stat("morale"))), game.stat("morale") / 100.0, "", _mood_color(game.stat("morale")))
	_tile(box, "", "Вишкіл", "%d з %d" % [roundi(game.stat("training")), mt], game.stat("training") / maxf(1.0, mt), "", Color("c9a040"))
	var wars := game.active_wars()
	if wars.is_empty():
		_tile(box, "", "Війни немає", "", -1.0, "[i]Мир — час вишколу, найму й будов.[/i]")
	for p: String in wars:
		var sc := float(game.war_score_of(p))
		_tile(box, "", "Війна: %s" % data.powers.get(p, p), "рахунок %+d %%" % roundi(sc), (sc + 100.0) / 200.0,
			game.war_summary(p), Color("4e7a3a") if sc >= 0 else Color("a8321b"))
	if game.flags.has("split") and not game.flags.has("united"):
		var rt := "Військо суперника: ~%d тис.%s" % [roundi(game.rival_army), (" + корпус покровителя %d тис." % roundi(TwoBanks.rival_corps(game))) if TwoBanks.rival_corps(game) > 0.0 else ""]
		if TwoBanks.patron_corps(game, "other_bank") > 0.0:
			rt += "\nНаш покровитель дає в бої корпус ~%d тис. (залежність %d)." % [roundi(TwoBanks.patron_corps(game, "other_bank")), roundi(game.stat("dependency"))]
		_tile(box, "", "Суперник за Дніпром", "", -1.0, rt)
	_section(box, "Полковники · вірність")
	for r: Dictionary in data.regiments:
		var state: Dictionary = game.regiments[r["id"]]
		if state["owner"] != RuinaGame.PLAYER:
			continue
		var loyalty := float(state["loyalty"])
		var note := "фортеця" if r["fortress"] else ""
		if bool(state.get("rebel", false)):
			note = "[color=#a8321b][b]бунтує[/b][/color]"
		_mini_row(box, "%s полк" % r["name"], str(roundi(loyalty)), loyalty / 100.0, _mood_color(loyalty), note)


func _fill_economy() -> void:
	var box := _info_box("economy")
	var b := game.income_breakdown()
	var tax: Dictionary = (data.rules.get("tax_rates", {}) as Dictionary).get(game.tax_rate, {})
	_tile(box, "money", "Скарбниця", "%s тис. зл." % _num(snappedf(game.stat("money"), 0.1)), -1.0,
		"Цього сезону: %s\nСтавка податку: %s (×%s)" % [_money(game.forecast_change("money")), tax.get("name", ""), str(tax.get("mult", 1))])
	_section(box, "Річний розклад · податки здебільшого восени")
	var rows := [["Податки з полків", "taxes"], ["Оренди й мито", "base"], ["Утримання полків і старшини", "upkeep"],
		["Найманці", "mercenaries"], ["Війна", "war"], ["Договори", "treaties"], ["Дружба держав", "relations"], ["Бонус гетьмана й столиці", "bonus"]]
	var biggest := 1.0
	for rw: Array in rows:
		biggest = maxf(biggest, absf(float(b.get(rw[1], 0))))
	for rw: Array in rows:
		var v := float(b.get(rw[1], 0))
		if v == 0.0 and rw[1] not in ["taxes", "upkeep"]:
			continue
		_mini_row(box, str(rw[0]), _num(snappedf(v, 0.1)), absf(v) / biggest, Color("4e7a3a") if v >= 0 else Color("a8321b"))
	var total := float(b["total"])
	_mini_row(box, "[b]Разом за рік[/b]", "[b]%s[/b]" % _num(snappedf(total, 0.1)), -1.0, Color.WHITE)
	_tile(box, "population", "Люд", "%d тис." % roundi(game.stat("population")), -1.0, "")
	var bl: PackedStringArray = []
	for r: Dictionary in data.regiments:
		var sm := Buildings.summary(game, str(r["id"]))
		if sm != "":
			bl.append("%s полк: %s" % [r["name"], sm])
	_tile(box, "", "Будови", "", -1.0, ("\n".join(bl) if not bl.is_empty() else "[i]Поки нічого не збудовано.[/i]") +
		"\n[font_size=16][i]Будують з картки полку на карті, без очок влади; водночас — до %d.[/i][/font_size]" % int(Buildings.r(game, "max_projects", 2)))
	_section(box, "Полки · податок")
	for r: Dictionary in data.regiments:
		var state: Dictionary = game.regiments[r["id"]]
		if state["owner"] != RuinaGame.PLAYER:
			continue
		var ruin := int(state["ruin"])
		var note := "розорення %d" % ruin if ruin > 0 else ""
		if bool(state.get("rebel", false)):
			note = "[color=#a8321b]бунтує — податку немає[/color]"
		_mini_row(box, "%s полк" % r["name"], str(maxi(0, int(r["tax"]) - ruin)), float(maxi(0, int(r["tax"]) - ruin)) / 6.0, Color("c9a040"), note)


func _regiment_label(r: Dictionary) -> String:
	var city := str(r.get("city", ""))
	if r["id"] == game.capital_id:
		city += ", столиця"
	return "%s (%s)" % [r["name"], city]


func _line(key: String, value: String = "") -> String:
	if value == "":
		value = str(roundi(game.stat(key)))
	var scales: Array = data.rules.get("scales_0_100", [])
	var low: bool = scales.has(key) and not key in ["tension", "authority", "other_bank", "dependency"] and game.stat(key) < 30
	if low:
		return "%s: [color=#a01010][b]%s[/b][/color]" % [data.stat_name(key), value]
	return "%s: %s" % [data.stat_name(key), value]


func _money(value: Variant) -> String:
	var v := float(value)
	return "%+.1f" % v if absf(v) >= 0.05 else "0"


func _mark(ok: bool) -> String:
	return "✔" if ok else "✘"


# ---------------------------------------------------------------- вікна: розпорядження

func _fill_actions(window: String) -> void:
	var box: VBoxContainer = action_boxes[window]
	_clear(box)
	if window == "internal":
		_fill_estates(box)
	_add_header(box, "Розпорядження")
	if game.phase() == "events":
		_add_text(box, "[i]Спершу дайте відповідь на листи року (вкладка «Карта»).[/i]", 20)
	# Дії з полками (призначити полковника, відбудувати, похід…) — лише на карті, у картці полку.
	var on_map := false
	# Власне розпорядження гетьмана — першим.
	for own: bool in [true, false]:
		for a: Dictionary in data.actions:
			if game.action_window(a) == window and game.action_relevant(a) and own != (a.get("characters", []) as Array).is_empty():
				if str(a.get("target", "")) in MAP_TARGETS:
					on_map = true
					continue
				_add_action_row(box, a)
	if on_map:
		_add_text(box, "[i]Дії з окремими полками — на вкладці «Карта»: торкніться полку.[/i]", 19)


## Вкладка «Розкол» (0.16): ліворуч картки розколу, праворуч дії з іншим берегом.
var _split_info: VBoxContainer
var _split_box: VBoxContainer


func _build_split_tab() -> void:
	var tab := HBoxContainer.new()
	tab.name = "Split"
	tab.add_theme_constant_override("separation", 8)
	var boxes: Array[VBoxContainer] = []
	for ratio: float in [1.35, 1.0]:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_stretch_ratio = ratio
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 8)
		scroll.add_child(vb)
		panel.add_child(scroll)
		tab.add_child(panel)
		boxes.append(vb)
	_split_info = boxes[0]
	_split_box = boxes[1]
	tabs.add_child(tab)
	tabs.set_tab_title(tabs.get_tab_count() - 1, "Розкол")


func _fill_split_tab() -> void:
	var show := SplitTab.visible(game)
	if _seal_buttons.size() > SPLIT_TAB:
		var seal := _seal_buttons[SPLIT_TAB]
		if show and not seal.visible:
			seal.visible = true
			UiFeel.bump(seal, 1.25)
		seal.visible = show
		seal._caption.text = "Єдність" if game.flags.has("united") else "Розкол"
	if not show:
		if tabs.current_tab == SPLIT_TAB:
			tabs.current_tab = 0
		return
	SplitTab.fill_info(self, _split_info)
	SplitTab.fill_actions(self, _split_box)


## Вкладка «Старшинська рада» (третя): ліворуч огляд, праворуч урядники.
var _council_info: RichTextLabel
var _council_box: VBoxContainer


func _build_council_tab() -> void:
	var src: Control = tabs.get_node("Internal")
	var tab := HBoxContainer.new()
	tab.name = "Council"
	tab.add_theme_constant_override("separation", 8)
	var info_panel := PanelContainer.new()
	info_panel.custom_minimum_size = Vector2(340, 0)
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var info_scroll := ScrollContainer.new()
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_council_info = RichTextLabel.new()
	_council_info.bbcode_enabled = true
	_council_info.fit_content = true
	_council_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_council_info.add_theme_font_size_override("normal_font_size", 21)
	_council_info.add_theme_font_size_override("bold_font_size", 21)
	_council_info.add_theme_font_size_override("italics_font_size", 20)
	info_scroll.add_child(_council_info)
	info_panel.add_child(info_scroll)
	tab.add_child(info_panel)
	var act_panel := PanelContainer.new()
	act_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_panel.size_flags_stretch_ratio = 1.3
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_council_box = VBoxContainer.new()
	_council_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_council_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_council_box)
	act_panel.add_child(scroll)
	tab.add_child(act_panel)
	tabs.add_child(tab)
	tabs.move_child(tab, src.get_index() + 1)


func _fill_council_tab() -> void:
	var t: PackedStringArray = []
	var avg := Council.avg_loyalty(game)
	var w := float((Grip.r(game, "sources", {}) as Dictionary).get("starshyna", 0.3))
	t.append("[b]Генеральна старшина[/b]")
	t.append("Середня вірність урядників: %d → у цілі булави %s (вага %d %%; вакантний уряд зараховується як %d)." % [roundi(avg), Council.signed1((avg - 50.0) * w), roundi(w * 100.0), int(Council.r(game, "vacant_loyalty", 20))])
	t.append("Настрій стану «старшина»: %d — до нього тягнеться вірність урядників." % roundi(game.stat("starshyna")))
	t.append("")
	t.append("[b]Як це працює[/b]")
	t.append("• Доручення діють щосезону без очок влади й видні в прогнозі; змінюють їх раз на рік.")
	t.append("• Нагорода — %d тис. зл., вірність +%d, раз на рік. Зміщення — старшина %s, булава %s." % [int(Council.r(game, "reward_money", 5)), int(Council.r(game, "reward_loyalty", 20)),
		UiUtil.signed(float(Council.r(game, "dismiss_starshyna", -4))), UiUtil.signed(float(Council.r(game, "dismiss_grip", -2)))])
	t.append("• Вакантний уряд обсаджують без очок влади, обравши з трьох кандидатів; ★ — історична постать.")
	t.append("• Урядник із вірністю нижче %d саботує доручення, а нижче %d кілька сезонів поспіль — іде на змову." % [int(Council.r(game, "sabotage_below", 30)), int(CouncilEvents.er(game, "plot_below", 20))])
	if game.council_debt > 0.0:
		t.append("")
		t.append("[b]Борг купцям:[/b] %d тис. зл.; щосезону сплачуєте %s тис. зл." % [roundi(game.council_debt), Council.signed1(CouncilEvents.debt_payment(game)).trim_prefix("+")])
	if TwoBanks.active(game) and not game.rival_council.is_empty():
		t.append("")
		t.append("[b]Старшина суперника[/b] (гетьман %s): середня вірність %d → його булава %s." % [game.rival_character.get("name", ""), roundi(Council.rival_avg_loyalty(game)), Council.signed1(Council.rival_grip_shift(game))])
	_council_info.text = "\n".join(t)
	_clear(_council_box)
	_fill_council(_council_box)


## Урядники: доручення без очок влади, нагорода, зміщення, призначення; старшина суперника.
func _fill_council(box: VBoxContainer) -> void:
	_add_header(box, "Генеральна старшина")
	if game.phase() == "events":
		_add_text(box, "[i]Спершу дайте відповідь на листи сезону (вкладка «Карта»).[/i]", 20)
	var orders := game.phase() == "orders"
	for oid: String in Council.office_ids(game):
		var frame := PanelContainer.new()
		frame.theme_type_variation = &"MapCard"
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 5)
		frame.add_child(card)
		var o := Council.officer(game, oid)
		var title := Council.office_title(game, oid)
		if o.is_empty():
			_add_text(card, "[b]%s[/b] — [color=#8c1a10]уряд вакантний[/color]. [i]%s[/i]" % [title, Council.office(game, oid).get("about", "")], 21)
			var why := Council.appoint_reason(game, oid)
			var cands := Council.candidates(game, oid)
			for i in cands.size():
				var c: Dictionary = cands[i]
				var tr := Council.trait_info(game, str(c.get("trait", "")))
				var b := _action_button("Призначити: %s%s" % [Council.officer_line(game, c), " ★" if str(c.get("figure", "")) != "" else ""],
					"без ОВ", "", str(tr.get("text", "")), "", &"SecondaryButton")
				b.disabled = not orders or why != ""
				b.tooltip_text = why
				b.pressed.connect(func() -> void: Council.appoint(game, oid, i))
				card.add_child(b)
			if why != "" and orders:
				_add_text(card, "[color=#8c1a10]Недоступно. %s[/color]" % why, 19)
		else:
			var ld := Council.loyalty_delta(game, o)
			var arrow := " ▲" if ld >= 0.3 else (" ▼" if ld <= -0.3 else "")
			var tr := Council.trait_info(game, str(o.get("trait", "")))
			var term := int(o.get("to", 0))
			var lines: PackedStringArray = ["[b]%s[/b] — %s%s%s" % [title, Council.officer_line(game, o), arrow,
				(", на уряді до %d р." % term) if term > 0 else ""]]
			if str(tr.get("text", "")) != "":
				lines.append("[i]%s[/i]" % tr["text"])
			if Council.sabotaging(game, o):
				lines.append("[color=#8c1a10]Невірний: доручення виконує абияк (×%s).[/color]" % str(Council.r(game, "sabotage_mult", 0.4)).replace(".", ","))
			var lp: PackedStringArray = []
			for p: Array in Council.loyalty_parts(game, o):
				lp.append("%s %s" % [p[0], Council.signed1(float(p[1]))])
			if not lp.is_empty():
				lines.append("[i]Вірність за сезон: %s.[/i]" % "; ".join(lp))
			_add_text(card, "\n".join(lines), 20)
			var loy := float(o.get("loyalty", 50))
			var lrow := HBoxContainer.new()
			var ll := Label.new()
			ll.text = "Вірність %d" % roundi(loy)
			ll.add_theme_font_size_override("font_size", 17)
			ll.custom_minimum_size = Vector2(120, 0)
			lrow.add_child(ll)
			var lb := _bar(loy / 100.0, _mood_color(loy))
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lrow.add_child(lb)
			card.add_child(lrow)
			var picker := OptionButton.new()
			picker.custom_minimum_size = Vector2(0, 52)
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			picker.fit_to_longest_item = false
			picker.clip_text = true  # довге доручення не розпирає вкладку вшир
			picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			var list := Council.tasks(game, oid)
			var ids: Array = []
			for t: Dictionary in list:
				var probe := o.duplicate()
				probe["task"] = t["id"]
				var fx := Council.task_effects(game, probe)
				var txt := "%s: %s" % [t["title"], Council.effects_text(game, fx)]
				if str(t.get("text", "")) != "":
					txt += ". " + str(t["text"])
				picker.add_item(txt)
				ids.append(str(t["id"]))
			picker.select(maxi(0, ids.find(str(o.get("task", "")))))
			var tw := Council.task_change_reason(game, oid)
			picker.disabled = not orders or tw != ""
			picker.tooltip_text = tw if tw != "" else "Доручення змінюють раз на рік; у цьому сезоні ще можна передумати."
			picker.item_selected.connect(func(idx: int) -> void: Council.set_task(game, oid, ids[idx]))
			card.add_child(picker)
			if tw != "" and orders:
				_add_text(card, "[i]%s[/i]" % tw, 19)
			var row := HBoxContainer.new()
			var rw := Council.reward_reason(game, oid)
			var rb := _action_button("Нагородити", "%d тис. зл." % int(Council.r(game, "reward_money", 6)), "вірність +%d" % int(Council.r(game, "reward_loyalty", 15)), "", "", &"SecondaryButton")
			rb.disabled = not orders or rw != ""
			rb.tooltip_text = rw if rw != "" else "Маєтність і гроші. Раз на рік, без очок влади."
			rb.pressed.connect(func() -> void: Council.reward(game, oid))
			row.add_child(rb)
			var db := _action_button("Змістити", "", UiUtil.effects_text(data, Council.dismiss_effects(game, oid)), "", "", &"SecondaryButton")
			db.disabled = not orders
			db.tooltip_text = "Уряд стане вакантним; змістений більше не повернеться."
			db.pressed.connect(func() -> void:
				if db.has_meta("armed"):
					Council.dismiss(game, oid)
				else:
					db.set_meta("armed", true)
					_set_action_button(db, "Справді змістити?", "", "", "%s. Торкніться ще раз" % o.get("name", ""), ""))
			row.add_child(db)
			card.add_child(row)
		box.add_child(frame)
	if TwoBanks.active(game) and not game.rival_council.is_empty():
		_add_text(box, "[b]Генеральна старшина суперника (гетьман %s)[/b]\n[i]Переманений урядник ослабить булаву суперника й схилить терези до вас; якщо такий уряд у вас вакантний, він його обійме. Невдача коштує авторитету.[/i]" % game.rival_character.get("name", ""), 21)
		for oid: String in game.rival_council:
			var ro: Dictionary = game.rival_council[oid]
			var why := CouncilEvents.lure_reason(game, oid)
			var b := UiUtil.make_button("Переманити (1 ОВ, %d тис. зл., успіх %d %%): %s — %s" % [roundi(CouncilEvents.lure_cost(game)), roundi(CouncilEvents.lure_chance(game, oid) * 100.0),
				Council.office_title(game, oid), Council.officer_line(game, ro)])
			b.disabled = not orders or why != ""
			b.tooltip_text = why
			b.pressed.connect(func() -> void: CouncilEvents.lure(game, oid))
			box.add_child(b)
	if game.council_debt > 0.0:
		_add_text(box, "[i]Борг купцям: %d тис. зл. Щосезону сплачуєте купцям %s тис. зл.[/i]" % [roundi(game.council_debt), Council.signed1(-CouncilEvents.debt_payment(game)).trim_prefix("−")], 19)


## Ласка й привілеї станів: прохання без очок влади, надання й скасування привілеїв.
func _fill_estates(box: VBoxContainer) -> void:
	_add_header(box, "Стани: ласка й привілеї")
	_add_text(box, "[i]Поки стан задоволений (настрій понад %d), копиться його ласка. Її витрачають на прохання без очок влади. Привілей дає стану постійні вигоди й ласку, але часто послаблює булаву; надати можна один на рік, скасувати — за очко влади й ціною гніву.[/i]" % int(Estates.r(game, "favour_from", 50)), 19)
	var orders := game.phase() == "orders"
	for e: String in Estates.ids(game):
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 4)
		_add_text(card, "[b]%s[/b]: настрій %d, ласка %d (%s за сезон)" % [data.stat_name(e).get_slice(" (", 0), roundi(game.stat(e)), roundi(Estates.favour(game, e)), Council.signed1(Estates.favour_delta(game, e))], 21)
		for q: Dictionary in Estates.requests(game, e):
			var why := Estates.request_reason(game, str(q["id"]))
			var fx := UiUtil.effects_text(data, q.get("effects", {}))
			if str(q.get("special", "")) == "rebuild":
				fx = "найрозореніший полк відбудовано на ступінь"
			var b := _action_button("Попросити: %s" % q.get("title", ""), "ласка %d" % int(q.get("cost", 0)),
				"%s, настрій %s" % [fx, UiUtil.signed(float(Estates.r(game, "request_mood", -5)))], "", why if orders else "", &"SecondaryButton")
			b.disabled = not orders or why != ""
			var qid := str(q["id"])
			b.pressed.connect(func() -> void: Estates.ask(game, qid))
			card.add_child(b)
		for p: Dictionary in Estates.privileges(game, e):
			var pid := str(p["id"])
			var on := Estates.granted(game, pid)
			var lines: PackedStringArray = []
			lines.append("щороку: " + UiUtil.effects_text(data, p.get("per_year", {})))
			if float(p.get("grip", 0)) != 0.0:
				lines.append("ціль булави %s" % UiUtil.signed(float(p["grip"])))
			var why2 := Estates.revoke_reason(game, pid) if on else Estates.grant_reason(game, pid)
			var pb: Button
			if on:
				pb = _action_button("✔ Скасувати привілей «%s»" % p.get("title", ""), "1 ОВ",
					"зараз %s; скасування: настрій %s, ласку втрачено" % ["; ".join(lines), UiUtil.signed(float(Estates.r(game, "revoke_mood", -20)))],
					str(p.get("text", "")), why2 if orders else "", &"SecondaryButton")
			else:
				pb = _action_button("Надати привілей «%s»" % p.get("title", ""), "",
					"%s; одразу %s" % ["; ".join(lines), UiUtil.effects_text(data, p.get("grant", {}))], str(p.get("text", "")), why2 if orders else "")
			pb.disabled = not orders or why2 != ""
			pb.pressed.connect(func() -> void:
				if Estates.granted(game, pid):
					Estates.revoke(game, pid)
				else:
					Estates.grant(game, pid))
			card.add_child(pb)
		card.add_child(HSeparator.new())
		box.add_child(card)


func _add_action_row(box: VBoxContainer, a: Dictionary, fixed_target: String = "", use_fixed: bool = false) -> void:
	var id: String = a["id"]
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var cost := "%d ОВ" % game.action_pp(a)
	if game.action_money(a) > 0:
		cost += ", %s тис. зл." % _num(game.action_money(a))
	if float(a.get("authority", 0)) > 0:
		cost += ", авторитет %d" % int(a["authority"])
	var details := str(a.get("note", ""))
	var effects: Dictionary = a.get("effects", {})
	if game.flags.has("split") and a.has("effects_after_split"):
		effects = a["effects_after_split"]
	var effects_line := ", ".join(game.describe_effects(effects))
	if effects_line != "":
		details = effects_line + (". " + details if details != "" else "")
	var snote := game.season_action_note(a)
	if snote != "":
		details += ("\n" if details != "" else "") + "❄ " + snote if game.season == 0 else ("\n" if details != "" else "") + "☀ " + snote
	var title := str(a["name"])
	if not (a.get("characters", []) as Array).is_empty():
		title = "★ " + title + " — лише ваш гетьман"
	var button := UiUtil.rich_button("", &"", 19)
	row.add_child(button)

	var target_kind := str(a.get("target", ""))
	if target_kind != "" and not use_fixed:
		var picker := OptionButton.new()
		picker.custom_minimum_size = Vector2(0, 48)
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.fit_to_longest_item = false
		var ids := _target_ids(target_kind)
		for target_id: String in ids:
			picker.add_item(_target_name(target_kind, target_id))
		var current := str(_targets.get(id, _default_target(a, ids)))
		if not ids.has(current) and not ids.is_empty():
			current = ids[0]
		_targets[id] = current
		if not ids.is_empty():
			picker.select(maxi(0, ids.find(current)))
		picker.item_selected.connect(_on_target_selected.bind(id, ids))
		row.add_child(picker)

	var target := fixed_target if use_fixed else str(_targets.get(id, ""))
	var reason := game.action_block_reason(id, target)
	_set_action_button(button, title, cost, details, str(a.get("desc", "")), reason if game.phase() == "orders" else "", reason != "")
	button.disabled = reason != ""
	button.tooltip_text = reason
	if use_fixed:
		button.pressed.connect(func() -> void: game.do_action(id, fixed_target))
	else:
		button.pressed.connect(_on_action_pressed.bind(id))
	box.add_child(row)


## Кнопка-картка розпорядження: назва й ціна, наслідки іконками, опис дрібно, причина недоступності червоним.
func _action_button(title: String, cost: String, effects: String, desc: String, reason: String, variation: StringName = &"") -> Button:
	var b := UiUtil.rich_button("", variation, 19)
	_set_action_button(b, title, cost, effects, desc, reason, reason != "")
	b.disabled = reason != ""
	b.tooltip_text = reason
	return b


func _set_action_button(b: Button, title: String, cost: String, effects: String, desc: String, reason: String, disabled: bool = false) -> void:
	var dark := not disabled and b.theme_type_variation == &""
	var text := "[b]%s[/b]" % title
	if cost != "":
		text += "  [font_size=16][color=%s]%s[/color][/font_size]" % ["#f0d27a" if dark else "#6b5233", cost]
	if effects != "":
		text += "\n[font_size=17]%s[/font_size]" % UiUtil.iconize(effects, 20, dark)
	if desc != "":
		text += "\n[font_size=16][i]%s[/i][/font_size]" % desc
	if reason != "":
		text += "\n[font_size=16][color=#8b1a10]%s[/color][/font_size]" % reason
	(b.get_node("Rich") as RichTextLabel).text = text


## Ціль за замовчуванням: для відбудови — перший розорений полк.
func _default_target(a: Dictionary, ids: Array) -> String:
	if ids.is_empty():
		return ""
	if a.get("special", "") == "rebuild":
		for id: String in ids:
			if int(game.regiments[id]["ruin"]) > 0:
				return id
	return str(ids[0])


func _on_target_selected(index: int, action_id: String, ids: Array) -> void:
	_targets[action_id] = ids[index]
	_refresh()


func _on_action_pressed(action_id: String) -> void:
	game.do_action(action_id, str(_targets.get(action_id, "")))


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
		"rival_regiment":
			for r: Dictionary in data.regiments:
				if game.regiments[r["id"]]["owner"] == RuinaGame.RIVAL:
					ids.append(r["id"])
		"war_power":
			ids = game.active_wars()
		"occupied_regiment":
			for r: Dictionary in data.regiments:
				if game.occupier(r["id"]) != "":
					ids.append(r["id"])
		"rebel_regiment":
			for r: Dictionary in data.regiments:
				if bool(game.regiments[r["id"]].get("rebel", false)):
					ids.append(r["id"])
	return ids


func _target_name(kind: String, id: String) -> String:
	match kind:
		"power":
			return str(data.powers.get(id, id))
		"war_power":
			return "%s (рахунок війни %+d %%)" % [data.powers.get(id, id), game.war_score_of(id)]
		"occupied_regiment":
			return "%s полк (%s)" % [data.regiment(id).get("name", id), data.powers.get(game.occupier(id), "")]
		"rebel_regiment":
			return "%s полк (вірність %d)" % [data.regiment(id).get("name", id), int(game.regiments[id]["loyalty"])]
		"rival_regiment":
			var reg := data.regiment(id)
			return "%s (%s)%s" % [reg.get("name", id), reg.get("city", ""), ", фортеця" if reg.get("fortress", false) else ""]
		"regiment":
			var r: Dictionary = game.regiments[id]
			return "%s (%s): розор. %d, лоял. %d" % [data.regiment(id).get("name", id), data.regiment(id).get("city", ""), int(r["ruin"]), int(r["loyalty"])]
		"tax_rate":
			return str((data.rules.get("tax_rates", {}) as Dictionary).get(id, {}).get("name", id))
	return id


# ---------------------------------------------------------------- допоміжне

func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _add_header(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.theme_type_variation = &"HeaderLabel"
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)


func _add_text(box: VBoxContainer, bbcode: String, font_size: int = 22) -> void:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_size_override("normal_font_size", font_size)
	r.add_theme_font_size_override("bold_font_size", font_size)
	r.add_theme_font_size_override("italics_font_size", font_size)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(r)


## Коротка назва ворога для рядка про союзні війська.
func _enemy_short(side: String) -> String:
	var names := {"moscow": "Москви", "poland": "Корони", "crimea": "орди", "ottomans": "турків", "rival": "суперника з-за Дніпра"}
	return str(names.get(side, side))


# ---------------------------------------------------------------- прогноз

## Стрілка зміни показника до кінця року для верхньої панелі.
func _delta_mark(key: String, fc: Dictionary) -> String:
	if game.game_over:
		return ""
	var d := game.forecast_change(key, fc) * _scale_k(key)
	if absf(d) < 0.5:
		return ""
	var up := d > 0
	return " [font_size=18][color=%s]%s%d[/color][/font_size]" % ["#9fd08a" if up else "#f08a72", "▲" if up else "▼", absi(roundi(d))]


## Рядок прогнозу: «Єдність 65 → 61 (−4): настрій станів +1, Руїна −3, ...».
func _forecast_line(key: String, fc: Dictionary) -> String:
	var k := _scale_k(key)
	var d := game.forecast_change(key, fc) * k
	var now := game.stat(key) if k == 1.0 else (game.stat(key) - 50.0) * k
	var good := d >= 0.0
	if key == "tension":
		good = d <= 0.0
	var reasons: PackedStringArray = []
	for p: Array in fc[key]:
		reasons.append("%s %s" % [str(p[0]), _signed_num(float(p[1]) * k)])
	return "• %s %d → %d ([color=%s]%s[/color]): %s" % [data.stat_name(key).get_slice(",", 0), roundi(now), roundi(now + d),
		"#2f6b1f" if good else "#a01010", _signed_num(d), ", ".join(reasons)]


func _forecast_plain(fc: Dictionary) -> String:
	var out: PackedStringArray = []
	for key: String in FORECAST_KEYS:
		if not fc.has(key):
			continue
		var reasons: PackedStringArray = []
		for p: Array in fc[key]:
			reasons.append("%s %s" % [str(p[0]), _signed_num(float(p[1]) * _scale_k(key))])
		out.append("%s %s: %s" % [data.stat_name(key).get_slice(",", 0), _signed_num(game.forecast_change(key, fc) * _scale_k(key)), ", ".join(reasons)])
	return "\n".join(out)


## Терези в сирих даних 0–100, а гравцеві показуємо −100…+100: зміни подвоюються.
static func _scale_k(key: String) -> float:
	return 2.0 if key == "other_bank" else 1.0


static func _signed_num(v: float) -> String:
	var r := roundi(v)
	if absf(v - r) > 0.05 and absf(v) < 10.0:
		return ("+%.1f" % v if v > 0 else "−%.1f" % absf(v)).replace(".", ",")
	return "+%d" % r if r > 0 else ("−%d" % absi(r) if r < 0 else "0")


## Гетьман: стиль, особливість, слабкість і особиста мета з поступом.
func _append_goal(t: PackedStringArray) -> void:
	var c := game.character
	t.append("[b]Гетьман: %s[/b] — %s" % [c.get("name", ""), c.get("style", "")])
	t.append("[i]%s[/i]" % c.get("special", ""))
	if str(c.get("weakness", "")) != "":
		t.append("[color=#a01010]Слабкість:[/color] %s" % c["weakness"])
	var goal: Dictionary = c.get("goal", {})
	if not goal.is_empty():
		var state := ""
		match game.goal_state:
			"done":
				state = " [color=#2f6b1f][b]— досягнуто![/b][/color]"
			"failed":
				state = " [color=#a01010][b]— не вдалося[/b][/color]"
		t.append("[b]Особиста мета: «%s»[/b]%s" % [goal.get("title", ""), state])
		t.append("%s Нагорода: %s" % [goal.get("text", ""), goal.get("reward_text", "")])
		if game.goal_state == "":
			for item: Array in game.goal_progress():
				t.append("%s %s" % [_mark(bool(item[1])), item[0]])
	t.append("")


static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(roundi(v))
	return ("%.1f" % v).replace(".", ",")


# ---------------------------------------------------------------- рекорди

const RECORDS_PATH := "user://records.cfg"


func _best_score(cid: String) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(RECORDS_PATH) != OK:
		return 0
	return int(cfg.get_value("best", cid, 0))


func _save_best(cid: String, value: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(RECORDS_PATH)
	cfg.set_value("best", cid, value)
	cfg.save(RECORDS_PATH)


## Коротке порівняння з історією: скільки ви протрималися проти історичного гетьмана.
func _history_note() -> String:
	var years := str(game.character.get("years", ""))
	var last := 0
	for part in years.replace("–", " ").replace(",", " ").replace("(", " ").split(" ", false):
		if part.is_valid_int() and int(part) > 1600:
			last = maxi(last, int(part))
	if last == 0:
		return ""
	if game.year > last:
		return "Ви втримали булаву на %d р. довше, ніж він в історії." % (game.year - last)
	return "Історія й до нього не була ласкавішою."


## Показник у смузі: іконка, число, стрілка прогнозу.
func _hud(icon: String, value: String, color: String, delta: String = "") -> String:
	return "[img=30x30]res://ui/icons/%s.svg[/img] [b][color=%s]%s[/color][/b]%s" % [icon, color, value, delta]


## «Завершити сезон» м'яко пульсує, коли листи прочитано й можна йти далі.
func _pulse_end_button(on: bool) -> void:
	if _end_pulse != null:
		_end_pulse.kill()
		_end_pulse = null
	end_year_button.scale = Vector2.ONE
	if not on:
		return
	end_year_button.pivot_offset = end_year_button.size / 2.0
	_end_pulse = end_year_button.create_tween().set_loops()
	_end_pulse.tween_property(end_year_button, "scale", Vector2(1.04, 1.04), 0.7).set_trans(Tween.TRANS_SINE)
	_end_pulse.tween_property(end_year_button, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)
	_end_pulse.tween_interval(1.2)


# ---------------------------------------------------------------- порадник

## Поради першої партії (data/tutorial.json): листи — коли відкрито перший лист, розпорядження — у першу фазу наказів.
func _maybe_coach() -> void:
	if _coach != null or not bool(Session.settings.get("tutorial", true)):
		return
	var group := ""
	match game.phase():
		"events":
			if _letter != null:
				group = "letters"
		"orders":
			group = "orders"
	var seen: Array = Session.settings.get("tutorial_seen", [])
	if group == "" or seen.has(group):
		return
	var steps: Array = data.tutorial.get("groups", {}).get(group, [])
	if steps.is_empty():
		return
	seen = seen.duplicate()
	seen.append(group)
	Session.settings["tutorial_seen"] = seen
	Session.save_settings()
	if group == "orders":
		tabs.current_tab = 0
		_set_drawer(true, true)
	_coach = Coach.new()
	_coach.target_rect = _coach_rect
	_coach.finished.connect(func() -> void: _coach = null)
	add_child(_coach)
	_coach.start(steps)


## Що підсвітити для кроку порадника (у координатах екрана).
func _coach_rect(target: String) -> Rect2:
	match target:
		"letter":
			if _letter != null and _letter.get_child_count() > 1:
				return (_letter.get_child(1) as Control).get_global_rect().intersection(letter_layer.get_global_rect())
		"hud":
			return resources_label.get_global_rect().merge(%RulerPortrait.get_global_rect()).grow_individual(0, 4, 0, 4)
		"portrait":
			return year_label.get_global_rect().merge(ruler_portrait.get_global_rect())
		"report":
			return Rect2(Vector2(0, drawer.global_position.y), drawer.size)
		"tabs":
			return seal_tabs.get_global_rect()
		"map":
			_set_drawer(false, true)
			return map_view.get_global_rect()
		"end":
			return end_year_button.get_global_rect()
	return Rect2()


# ---------------------------------------------------------------- картки розділів (0.12)

var _info_boxes := {}
var _details_open := {}


## Колонка карток замість стіни тексту: лівий стовпчик розділу.
func _info_box(window: String) -> VBoxContainer:
	if not _info_boxes.has(window):
		var label: RichTextLabel = infos[window]
		label.visible = false
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 8)
		scroll.add_child(vb)
		label.get_parent().add_child(scroll)
		_info_boxes[window] = vb
	var box: VBoxContainer = _info_boxes[window]
	_clear(box)
	return box


func _mood_color(v: float) -> Color:
	if v < 30.0:
		return Color("a8321b")
	if v < 50.0:
		return Color("c9a040")
	return Color("4e7a3a")


## Заголовок групи карток.
func _section(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", preload("res://fonts/RuslanDisplay-Regular.ttf"))
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color("8b1a10"))
	box.add_child(l)


## Картка: іконка, назва, значення праворуч, шкала (frac 0..1; −1 — без шкали) і пояснення дрібно.
func _tile(box: VBoxContainer, icon: String, title: String, value: String, frac: float, sub: String, bar_color: Color = Color("c9a040")) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"MapCard"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	if icon != "":
		var ic := TextureRect.new()
		ic.texture = load("res://ui/icons/%s.svg" % icon)
		ic.custom_minimum_size = Vector2(44, 44)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(ic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)
	var head := RichTextLabel.new()
	head.bbcode_enabled = true
	head.fit_content = true
	head.scroll_active = false
	head.add_theme_font_size_override("normal_font_size", 20)
	head.add_theme_font_size_override("bold_font_size", 20)
	head.text = "[b]%s[/b]%s" % [title, ("   [color=#8b1a10]%s[/color]" % value) if value != "" else ""]
	col.add_child(head)
	if frac >= 0.0:
		col.add_child(_bar(frac, bar_color))
	if sub != "":
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.fit_content = true
		t.scroll_active = false
		for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
			t.add_theme_font_size_override(k, 17)
		t.add_theme_color_override("default_color", Color("3b2410"))
		t.text = sub
		col.add_child(t)
	box.add_child(card)


## Рядок у списку: назва, число й коротка шкала.
func _mini_row(box: VBoxContainer, title: String, value: String, frac: float, color: Color, note: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size = Vector2(250, 0)
	l.add_theme_font_size_override("normal_font_size", 18)
	l.add_theme_font_size_override("bold_font_size", 18)
	l.text = title
	row.add_child(l)
	var v := RichTextLabel.new()
	v.bbcode_enabled = true
	v.fit_content = true
	v.scroll_active = false
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.custom_minimum_size = Vector2(56, 0)
	v.add_theme_font_size_override("normal_font_size", 18)
	v.add_theme_font_size_override("bold_font_size", 18)
	v.text = "[right]%s[/right]" % value
	row.add_child(v)
	if frac >= 0.0:
		var b := _bar(frac, color)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	else:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sp)
	if note != "":
		var n := RichTextLabel.new()
		n.bbcode_enabled = true
		n.fit_content = true
		n.scroll_active = false
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.custom_minimum_size = Vector2(110, 0)
		n.add_theme_font_size_override("normal_font_size", 16)
		n.add_theme_font_size_override("bold_font_size", 16)
		n.text = note
		row.add_child(n)
	box.add_child(row)


## Шкала: темний жолоб і кольорове заповнення.
func _bar(frac: float, color: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 12)
	var f := clampf(frac, 0.0, 1.0)
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.23, 0.14, 0.06, 0.18))
		c.draw_rect(Rect2(Vector2.ZERO, Vector2(c.size.x * f, c.size.y)), color)
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.23, 0.14, 0.06, 0.6), false, 1.0))
	return c


## «▸ Докладніше»: формули й довгі пояснення сховано, доки гравець не попросить.
func _details(box: VBoxContainer, title: String, bbcode: String) -> void:
	var b := Button.new()
	b.theme_type_variation = &"SecondaryButton"
	b.text = "▸ " + title
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 44)
	box.add_child(b)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.visible = bool(_details_open.get(title, false))
	b.text = ("▾ " if t.visible else "▸ ") + title
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		t.add_theme_font_size_override(k, 17)
	t.text = bbcode
	box.add_child(t)
	b.pressed.connect(func() -> void:
		t.visible = not t.visible
		_details_open[title] = t.visible
		b.text = ("▾ " if t.visible else "▸ ") + title)


## Мікроанімація: після рішення зміни показників спливають під смугою HUD («[іконка] +10») і тануть.
func _hud_float() -> void:
	var keys := ["grip", "money", "unity", "population", "authority"]
	var now := {}
	for k: String in keys:
		now[k] = game.stat(k)
	var parts: PackedStringArray = []
	if not _hud_prev.is_empty():
		for k: String in keys:
			var d := float(now[k]) - float(_hud_prev.get(k, now[k]))
			if absf(d) >= 0.5:
				parts.append("[img=26x26]res://ui/icons/%s.svg[/img] [color=%s][b]%s[/b][/color]" % [k,
					"#b9e48c" if d > 0 else "#ffb39c", _signed_num(d)])
	_hud_prev = now
	if parts.is_empty() or not is_inside_tree():
		return
	var chip := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.2, 0.12, 0.05, 0.92)
	st.border_color = Color(0.79, 0.63, 0.25)
	st.set_border_width_all(2)
	st.set_corner_radius_all(16)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", st)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", 22)
	l.add_theme_font_size_override("bold_font_size", 22)
	l.add_theme_color_override("default_color", Color(0.95, 0.9, 0.78))
	l.text = "    ".join(parts)
	chip.add_child(l)
	add_child(chip)
	chip.reset_size()
	await get_tree().process_frame
	if not is_instance_valid(chip):
		return
	chip.reset_size()
	chip.position = Vector2(resources_label.global_position.x, 92)
	chip.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(chip, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(chip, "position:y", 62.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.4)
	tw.tween_property(chip, "modulate:a", 0.0, 0.5)
	tw.tween_callback(chip.queue_free)
