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


func _ready() -> void:
	data.load_all()


func new_game() -> void:
	game = RuinaGame.new(data)
	game.start(character_id, capital_id)
	get_tree().change_scene_to_file(GAME)


func go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
