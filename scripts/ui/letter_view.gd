class_name LetterView
extends Control
## Подія у вигляді листа: аркуш з відправником, звертанням, текстом, підписом,
## восковою печаткою й відповідями. Дані листа — поле "letter" події (data/events.json).
## Накриває весь екран; «Згорнути» ховає лист, щоб глянути на карту.

signal option_chosen(index: int)
signal closed

const PAPER := preload("res://ui/art/letter_paper.png")
const SEAL := preload("res://ui/art/seal.png")
const FONT_TITLE := preload("res://fonts/RuslanDisplay-Regular.ttf")
const FONT_LETTER := preload("res://fonts/Kurale-Regular.ttf")
const FONT_HAND := preload("res://fonts/MarckScript-Regular.ttf")
const INK := Color("3b2410")
const RED := Color("8b1a10")
## Кольори воску за відправником.
const SEAL_COLORS := {
	"starshyna": Color("a8231a"), "chancery": Color("8b1a10"), "poland": Color("9c1c4c"),
	"moscow": Color("8a6420"), "crimea": Color("2e6b3e"), "porte": Color("1f5e7b"),
	"church": Color("5a3a7a"), "commoners": Color("6b5a40"), "secret": Color("2a2a2a"),
}

var _box: VBoxContainer


## drawer = true: лист у лівій шухляді (0.11) — без затемнення й центрування, аркуш на всю шухляду.
func _init(drawer: bool = false) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sheet := PanelContainer.new()
	if drawer:
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(sheet)
	else:
		var dim := ColorRect.new()
		dim.color = Color(0.12, 0.07, 0.02, 0.55)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(dim)
		# Аркуш по центру, на всю висоту між HUD і печатками.
		sheet.anchor_left = 0.5
		sheet.anchor_right = 0.5
		sheet.anchor_bottom = 1.0
		sheet.offset_left = -420
		sheet.offset_right = 420
		sheet.offset_top = 6
		sheet.offset_bottom = -6
		add_child(sheet)
	var style := StyleBoxTexture.new()
	style.texture = PAPER
	style.set_texture_margin_all(48)
	style.content_margin_left = 44 if drawer else 54
	style.content_margin_right = 40 if drawer else 54
	style.content_margin_top = 26
	style.content_margin_bottom = 18
	sheet.add_theme_stylebox_override("panel", style)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	sheet.add_child(_box)


## Заповнює лист подією. hetman — ім'я гравця для звертання не потрібне:
## звертання загальне, як у тогочасних листах до гетьмана.
func show_event(game: RuinaGame, ev: Dictionary) -> void:
	for c in _box.get_children():
		c.queue_free()
	var letter: Dictionary = ev.get("letter", {})
	var sender := str(letter.get("from", "Генеральна канцелярія"))

	var head := HBoxContainer.new()
	var title := _label(game.fill(str(ev.get("title", ""))), FONT_TITLE, 26, RED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var hide_button := Button.new()
	hide_button.text = "◀ Згорнути"
	hide_button.theme_type_variation = &"LetterSmallButton"
	hide_button.tooltip_text = "Сховати лист і глянути на карту"
	hide_button.pressed.connect(func() -> void: closed.emit())
	_box.add_child(head)

	var more := game.event_queue.size() - 1
	var from_text := "Лист од: " + sender
	if more > 0:
		from_text += "   ·   ще %d %s" % [more, RuinaGame.plural(more, "лист", "листи", "листів")]
	var from_label := _label(from_text, FONT_LETTER, 18, INK)
	from_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	from_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var from_row := HBoxContainer.new()
	from_row.add_child(from_label)
	from_row.add_child(hide_button)
	_box.add_child(from_row)
	_box.add_child(_rule())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 8)
	scroll.add_child(inner)
	var addr := _label("Ясновельможному панові гетьманові Війська Запорозького — здоров'я і щастя од Бога.", FONT_LETTER, 17, Color("5a4325"))
	addr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inner.add_child(addr)
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.add_theme_font_override("normal_font", FONT_LETTER)
	body.add_theme_font_size_override("normal_font_size", 23)
	body.add_theme_color_override("default_color", Color("2a1a0c"))
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text := game.fill(str(ev.get("text", "")))
	# Буквиця: перша літера більша й червона, як у стародруках.
	if text.length() > 1:
		text = "[font_size=34][color=#8b1a10]%s[/color][/font_size]%s" % [text.left(1), text.substr(1)]
	body.text = text
	if str(ev.get("kind", "")) == "news" and ev.has("cards"):
		# Звістки — як картки з колоди: рамка кольору тону, назва, текст і наслідки.
		for p: Dictionary in ev["cards"]:
			inner.add_child(_news_card(game, p))
	else:
		inner.add_child(body)
	_box.add_child(scroll)

	var place := _label(game.fill(str(letter.get("place", ""))) + (", року %d" % game.year), null, 15, Color("5a4325"))
	inner.add_child(place)

	# Підпис від руки й печатка.
	var sign_row := HBoxContainer.new()
	sign_row.add_theme_constant_override("separation", 12)
	var hand := _label(str(letter.get("signature", sender)), FONT_HAND, 24, Color("1f2a44"))
	hand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sign_row.add_child(hand)
	var seal := TextureRect.new()
	seal.texture = SEAL
	seal.custom_minimum_size = Vector2(58, 58)
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.self_modulate = seal_color(str(letter.get("seal", "chancery")))
	sign_row.add_child(seal)
	inner.add_child(sign_row)

	var options: Array = ev.get("options", [])
	for i in options.size():
		var opt: Dictionary = options[i]
		var details := "" if str(ev.get("kind", "")) == "news" else game.describe_option(opt)
		if details != "":
			details += "."
		if str(opt.get("hint", "")) != "":
			details += (" " if details != "" else "") + str(opt["hint"])
		var why := game.option_block_reason(ev, i)
		var b := _answer(game.fill(str(opt.get("text", ""))), details)
		b.disabled = why != ""
		b.pressed.connect(func() -> void: option_chosen.emit(i))
		inner.add_child(b)
		if why != "":
			var why_label := _label(why, FONT_LETTER, 19, RED)
			why_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			inner.add_child(why_label)
	if str(ev.get("history", "")) != "":
		var hist := RichTextLabel.new()
		hist.bbcode_enabled = true
		hist.fit_content = true
		hist.scroll_active = false
		hist.add_theme_font_size_override("italics_font_size", 19)
		hist.text = "[i][color=#6b5233]Як було насправді: %s[/color][/i]" % ev["history"]
		inner.add_child(hist)


## Кольори рамки картки-звістки за тоном.
const TONE_COLORS := {"good": Color("2e6b3e"), "bad": Color("8b1a10"), "neutral": Color("6b5a40")}


func _news_card(game: RuinaGame, p: Dictionary) -> Control:
	var tone := str(p.get("tone", "neutral"))
	var color: Color = TONE_COLORS.get(tone, TONE_COLORS["neutral"])
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 0.97, 0.88, 0.55)
	st.border_color = color
	st.set_border_width_all(2)
	st.border_width_left = 8
	st.set_corner_radius_all(6)
	st.content_margin_left = 16
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(col)
	var head := _label("%s %s" % [NewsDeck.tone_mark(tone), str(p.get("title", ""))], FONT_LETTER, 22, color)
	col.add_child(head)
	var body := _label(str(p.get("text", "")), FONT_LETTER, 20, Color("2a1a0c"))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	var eff := game.describe_effects(p.get("effects", {}), false)
	if not eff.is_empty():
		var e := _label(", ".join(eff), FONT_LETTER, 18, color)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(e)
	return panel


static func seal_color(kind: String) -> Color:
	return SEAL_COLORS.get(kind, SEAL_COLORS["chancery"])


func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## Подвійна лінія під заголовком.
func _rule() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 8)
	c.draw.connect(func() -> void:
		var w := c.size.x
		c.draw_line(Vector2(w * 0.12, 1), Vector2(w * 0.88, 1), INK, 1.0)
		c.draw_line(Vector2(w * 0.12, 5), Vector2(w * 0.88, 5), INK, 2.0))
	return c


## Відповідь: назва рішення, під нею наслідки іконками (дрібніше).
func _answer(title: String, details: String) -> Button:
	var text := "[b]%s[/b]" % title
	if details != "":
		text += "\n[font_size=18]%s[/font_size]" % UiUtil.iconize(details, 22)
	var b := UiUtil.rich_button(text, &"LetterAnswer", 20)
	b.set_meta("sfx", "seal_stamp")
	b.custom_minimum_size = Vector2(0, 52)
	return b
