class_name UiUtil
extends RefCounted
## Спільні дрібниці для екранів.


## Кнопка, зручна для пальця: висота щонайменше 56 пікселів.
static func make_button(text: String, min_height: int = 56) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_height)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Підсвічує обрану кнопку в групі.
static func mark_selected(buttons: Array, selected: Button) -> void:
	for b: Button in buttons:
		b.theme_type_variation = &"SelectedButton" if b == selected else &""


## «+5», «−10»: знак мінус, як у прототипі.
static func signed(value: float) -> String:
	var n := roundi(value)
	if n > 0:
		return "+%d" % n
	if n < 0:
		return "−%d" % absi(n)
	return "0"


## Перелік змін показників: «Січ −15, РП +10».
static func effects_text(data: GameData, effects: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key: String in effects:
		if key == "tension":
			continue  # напруга між берегами — прихована шкала
		var name := data.stat_name(key).get_slice(",", 0)
		parts.append("%s %s" % [name, signed(float(effects[key]))])
	return ", ".join(parts)


## Гравірований портрет персонажа (ui/art/portraits/<id>.jpg) або null, якщо його ще немає.
static func portrait(character_id: String) -> Texture2D:
	var path := "res://ui/art/portraits/%s.jpg" % character_id
	return load(path) if ResourceLoader.exists(path) else null


## Складність гетьмана: «●●○○ Середньо» (рівень 1–4 з data/characters.json, difficulty).
static func difficulty(c: Dictionary) -> String:
	var level := int((c.get("difficulty", {}) as Dictionary).get("level", 0))
	if level <= 0:
		return ""
	var names := ["", "Легко", "Середньо", "Важко", "Дуже важко"]
	return "●".repeat(level) + "○".repeat(4 - level) + " " + str(names[mini(level, 4)])


## Переносить довгі рядки (для спливних підказок: самі вони не переносяться й вилазять за екран).
static func wrap_text(text: String, width: int = 80) -> String:
	var out: PackedStringArray = []
	for line in text.split("\n"):
		var cur := ""
		for word in line.split(" "):
			if cur != "" and cur.length() + 1 + word.length() > width:
				out.append(cur)
				cur = word
			else:
				cur = word if cur == "" else cur + " " + word
		out.append(cur)
	return "\n".join(out)


## Бонус столиці числами: «На старті: єдність +5; щороку: гроші +2».
static func capital_bonus_parts(data: GameData, r: Dictionary) -> PackedStringArray:
	var start := {}
	var yearly := {}
	var bonus: Dictionary = r.get("capital_bonus", {})
	for key: String in bonus:
		if key.ends_with("_per_year"):
			yearly[key.trim_suffix("_per_year")] = bonus[key]
		else:
			start[key] = bonus[key]
	var out: PackedStringArray = []
	if not start.is_empty():
		out.append("На старті: " + effects_text(data, start))
	if not yearly.is_empty():
		out.append("Щороку: " + effects_text(data, yearly))
	return out


# ---------------------------------------------------------------- наслідки іконками

## Показники, що мають іконку в HUD: назва в тексті наслідків → файл іконки.
const STAT_ICONS := {
	"Булава": "grip", "Скарбниця": "money", "Єдність": "unity",
	"Населення": "population", "Авторитет": "authority",
}
## Показники, для яких «плюс» — це погано (червоним).
const BAD_UP := ["Утома від війни", "Залежність від покровителя", "Напруга між берегами", "розорення"]
const GOOD := "#3f6e2e"
const BAD := "#a8321b"
## На темному (кіноварному) тлі кнопок.
const GOOD_LIGHT := "#b9e48c"
const BAD_LIGHT := "#ffb39c"

static var _re_effect: RegEx


## Текст наслідків («Скарбниця +10 (44 → 54), Старшина −5») → BBCode з іконками й кольором:
## знайомі показники — іконкою, плюс зеленим, мінус червоним, «→ 54» дрібно сірим.
static func iconize(text: String, icon_px: int = 24, dark_bg: bool = false) -> String:
	if _re_effect == null:
		_re_effect = RegEx.new()
		_re_effect.compile("([А-ЯҐЄІЇA-Za-zа-яґєії'’ ()]+?) ([+−-]\\d+(?:[.,]\\d+)?)(?: \\((-?\\d+) → (-?\\d+)\\))?(?=$|[,;.]|\\s)")
	var out := ""
	var pos := 0
	for m: RegExMatch in _re_effect.search_all(text):
		out += text.substr(pos, m.get_start() - pos)
		var name := m.get_string(1).strip_edges()
		var lead := m.get_string(1).substr(0, m.get_string(1).length() - m.get_string(1).lstrip(" ").length())
		var num := m.get_string(2)
		var up := not num.begins_with("−") and not num.begins_with("-")
		var bad := false
		for b: String in BAD_UP:
			if name.ends_with(b) or name == b:
				bad = true
		var color := (GOOD_LIGHT if dark_bg else GOOD) if up != bad else (BAD_LIGHT if dark_bg else BAD)
		var label := name
		var cap := name.left(1).to_upper() + name.substr(1)
		if STAT_ICONS.has(cap):
			label = "[img=%dx%d]res://ui/icons/%s.svg[/img]" % [icon_px, icon_px, STAT_ICONS[cap]]
		out += "%s%s [color=%s][b]%s[/b][/color]" % [lead, label, color, num]
		if m.get_string(4) != "":
			out += "[color=%s][font_size=%d] →%s[/font_size][/color]" % ["#d8c8a8" if dark_bg else "#7a6a50", maxi(12, icon_px - 8), m.get_string(4)]
		pos = m.get_end()
	out += text.substr(pos)
	return out


## Кнопка з багатим текстом (BBCode, іконки): звичайна Button не вміє [img] і кольорів.
## Колір тексту йде за станом кнопки (звичайна, під пальцем, натиснута, неактивна).
static func rich_button(bbcode: String, variation: StringName = &"", font_size: int = 20) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	var l := RichTextLabel.new()
	l.name = "Rich"
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		l.add_theme_font_size_override(k, font_size)
	l.text = bbcode
	b.add_child(l)
	var pad := Vector2(16, 9)
	var layout := func() -> void:
		var sb := b.get_theme_stylebox("normal")
		if sb != null:
			pad = Vector2(maxf(14.0, sb.content_margin_left), maxf(8.0, sb.content_margin_top))
		l.position = pad
		l.size.x = maxf(10.0, b.size.x - pad.x * 2.0)
		var h := l.get_content_height() + pad.y * 2.0 + 4.0
		if absf(b.custom_minimum_size.y - h) > 1.0:
			b.custom_minimum_size.y = maxf(52.0, h)
	b.resized.connect(layout)
	l.finished.connect(layout)
	var recolor := func() -> void:
		var key := "font_color"
		match b.get_draw_mode():
			BaseButton.DRAW_DISABLED:
				key = "font_disabled_color"
			BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED:
				key = "font_pressed_color"
			BaseButton.DRAW_HOVER:
				key = "font_hover_color"
		var c := b.get_theme_color(key)
		if not l.has_theme_color_override("default_color") or l.get_theme_color("default_color") != c:
			l.add_theme_color_override("default_color", c)
	b.mouse_entered.connect(recolor)
	b.mouse_exited.connect(recolor)
	b.button_down.connect(recolor)
	b.button_up.connect(recolor)
	b.draw.connect(recolor)
	b.ready.connect(func() -> void:
		recolor.call()
		layout.call_deferred())
	return b
