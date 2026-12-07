extends Node
## Автозавантаження «Session»: живе весь час, поки працює гра,
## і передає вибір гравця між екранами.

const CHARACTER_SELECT := "res://scenes/character_select.tscn"
const CAPITAL_SELECT := "res://scenes/capital_select.tscn"
const GAME := "res://scenes/game.tscn"

var data := GameData.new()
var game: RuinaGame
var character_id: String = ""
var capital_id: String = ""


## Шрифти гри й запасний шрифт зі значками (●▲★✘…): у браузері системних шрифтів немає,
## тож без запасного значки показуються квадратиками.
const FONTS := ["res://fonts/OldStandard-Regular.ttf", "res://fonts/OldStandard-Bold.ttf", "res://fonts/OldStandard-Italic.ttf",
	"res://fonts/RuslanDisplay-Regular.ttf", "res://fonts/Kurale-Regular.ttf", "res://fonts/MarckScript-Regular.ttf"]
const SYMBOLS_FONT := "res://fonts/DejaVuSans-Symbols.ttf"


func _ready() -> void:
	add_symbol_fallback()
	data.load_all()


## Шрифти тримаємо в пам'яті: інакше незадіяний поки шрифт вивантажиться
## й завантажиться знову вже без запасного.
var _fonts: Array = []


func add_symbol_fallback() -> void:
	var sym: Font = load(SYMBOLS_FONT)
	for path: String in FONTS:
		var f: Font = load(path)
		_fonts.append(f)
		if f != null and not f.fallbacks.has(sym):
			var list := f.fallbacks.duplicate()
			list.append(sym)
			f.fallbacks = list


func new_game() -> void:
	game = RuinaGame.new(data)
	game.start(character_id, capital_id)
	get_tree().change_scene_to_file(GAME)


func go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
