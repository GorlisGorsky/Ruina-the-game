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


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.07, 0.02, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var sheet := PanelContainer.new()
	sheet.custom_minimum_size = Vector2(760, 660)
	var style := StyleBoxTexture.new()
	style.texture = PAPER
	style.set_texture_margin_all(48)
	style.content_margin_left = 54
	style.content_margin_right = 54
	style.content_margin_top = 34
	style.content_margin_bottom = 22
	sheet.add_theme_stylebox_override("panel", style)
	center.add_child(sheet)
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
	hide_button.text = "Згорнути"
	hide_button.theme_type_variation = &"LetterSmallButton"
	hide_button.tooltip_text = "Сховати лист і глянути на карту"
	hide_button.pressed.connect(func() -> void: closed.emit())
	head.add_child(hide_button)
	_box.add_child(head)

	var from_label := _label("Лист од: " + sender, FONT_LETTER, 18, INK)
	from_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(from_label)
	_box.add_child(_rule())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_box.add_child(sign_row)

	var options: Array = ev.get("options", [])
	for i in options.size():
		var opt: Dictionary = options[i]
		var details := UiUtil.effects_text(game.data, opt.get("effects", {}))
		if opt.has("battle"):
			var enemy: Variant = opt["battle"].get("enemy", 0)
			var n := roundi(game.rival_army) if str(enemy) == "rival" else roundi(float(enemy))
			details += ("; " if details != "" else "") + ("бій: ворог ~%d тис." if details != "" else "Бій: ворог ~%d тис.") % n
		if str(opt.get("hint", "")) != "":
			details += ("; " if details != "" else "") + str(opt["hint"])
		var why := game.option_block_reason(ev, i)
		if why != "":
			details += ("\n" if details != "" else "") + why
		var b := _answer(game.fill(str(opt.get("text", ""))), details)
		b.disabled = why != ""
		b.pressed.connect(func() -> void: option_chosen.emit(i))
		_box.add_child(b)
	if str(ev.get("history", "")) != "":
		var hist := RichTextLabel.new()
		hist.bbcode_enabled = true
		hist.fit_content = true
		hist.scroll_active = false
		hist.add_theme_font_size_override("italics_font_size", 19)
		hist.text = "[i][color=#6b5233]Як було насправді: %s[/color][/i]" % ev["history"]
		_box.add_child(hist)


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


## Відповідь: назва рішення й наслідки дрібнішим шрифтом.
func _answer(title: String, details: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = &"LetterAnswer"
	b.text = title if details == "" else "%s\n%s" % [title, details]
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b
