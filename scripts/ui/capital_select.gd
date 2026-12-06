extends Control
## Екран 2: вибір столиці серед 16 полків.

@onready var title_label: Label = %Title
@onready var grid: GridContainer = %RegimentGrid
@onready var info: RichTextLabel = %Info
@onready var start_button: Button = %StartButton
@onready var back_button: Button = %BackButton

var _buttons: Array = []


func _ready() -> void:
	var data := Session.data
	var c := data.character(Session.character_id)
	title_label.text = "%s: оберіть столицю" % c.get("name", "Гетьмане")
	for r: Dictionary in data.regiments:
		var bank := "правий берег" if r["bank"] == "right" else "лівий берег"
		var b := UiUtil.make_button("%s\n%s полк" % [r["city"], r["name"]], 68)
		b.tooltip_text = bank
		b.pressed.connect(_on_regiment_pressed.bind(str(r["id"]), b))
		grid.add_child(b)
		_buttons.append(b)
	back_button.pressed.connect(func() -> void: Session.go_to(Session.CHARACTER_SELECT))
	start_button.pressed.connect(Session.new_game)
	(_buttons[0] as Button).grab_focus()


func _on_regiment_pressed(id: String, button: Button) -> void:
	Session.capital_id = id
	UiUtil.mark_selected(_buttons, button)
	start_button.disabled = false
	var data := Session.data
	var r := data.regiment(id)
	var lines: PackedStringArray = []
	lines.append("[font_size=28][b]%s[/b][/font_size]" % r["city"])
	lines.append("[i]Полкове місто %s полку, %s[/i]" % [_genitive(str(r["name"])), "Правобережжя" if r["bank"] == "right" else "Лівобережжя"])
	if str(r.get("feature", "")) != "":
		lines.append(str(r["feature"]))
	lines.append("")
	lines.append("[b]Полк[/b]")
	lines.append("[b]Населення:[/b] %d тис. душ" % int(r["population"]))
	lines.append("[b]Податок:[/b] %d тис. злотих на рік" % int(r["tax"]))
	lines.append("[b]Козаків у реєстрі 1649:[/b] %d" % int(r["registered_cossacks"]))
	lines.append("[b]Фортеця:[/b] %s" % ("так" if r["fortress"] else "ні"))
	lines.append("[b]Розорення:[/b] %d з 3" % int(r["ruin"]))
	lines.append("[b]Лояльність полковника:[/b] %d" % int(r["loyalty"]))
	var bonus: Dictionary = r.get("capital_bonus", {})
	if bonus.is_empty():
		lines.append("[b]Бонус столиці:[/b] немає")
	else:
		var parts: PackedStringArray = []
		for key: String in bonus:
			if key == "money_per_year":
				parts.append("гроші %s на рік" % UiUtil.signed(float(bonus[key])))
			else:
				parts.append("%s %s" % [data.stat_name(key), UiUtil.signed(float(bonus[key]))])
		lines.append("[b]Бонус столиці:[/b] " + ", ".join(parts))
	info.text = "\n".join(lines)


## «Чигиринський» → «Чигиринського».
func _genitive(adjective: String) -> String:
	return adjective.trim_suffix("ий") + "ого" if adjective.ends_with("ий") else adjective
