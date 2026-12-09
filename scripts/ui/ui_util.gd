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
		out.append("на старті: " + effects_text(data, start))
	if not yearly.is_empty():
		out.append("щороку: " + effects_text(data, yearly))
	return out
