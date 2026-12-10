extends Node
## Автозавантаження «Session»: живе весь час, поки працює гра,
## передає вибір гравця між екранами і зберігає партії.

const MAIN_MENU := "res://scenes/main_menu.tscn"
const INTRO := "res://scenes/intro.tscn"
const CHARACTER_SELECT := "res://scenes/character_select.tscn"
const CAPITAL_SELECT := "res://scenes/capital_select.tscn"
const GAME := "res://scenes/game.tscn"
## Слоти збереження: auto — автозбереження після кожного ходу, 1–3 — ручні.
const SLOTS := ["auto", "1", "2", "3"]
const SAVE_VERSION := 1

var data := GameData.new()
var game: RuinaGame
var character_id: String = ""
var capital_id: String = ""
## Тека збережень (тести підміняють її).
var save_dir: String = "user://"
## Налаштування гравця (user://settings.cfg): рівень складності, показ вступу, гучність (0..1).
var settings := {"difficulty": "normal", "show_intro": true, "quick_game": false,
	"music_volume": 0.7, "sfx_volume": 0.8, "ambience_volume": 0.6, "mute": false,
	"tutorial": true, "tutorial_seen": []}


## Шрифти гри й запасний шрифт зі значками (●▲★✘…): у браузері системних шрифтів немає,
## тож без запасного значки показуються квадратиками.
const FONTS := ["res://fonts/OldStandard-Regular.ttf", "res://fonts/OldStandard-Bold.ttf", "res://fonts/OldStandard-Italic.ttf",
	"res://fonts/RuslanDisplay-Regular.ttf", "res://fonts/Kurale-Regular.ttf", "res://fonts/MarckScript-Regular.ttf"]
const SYMBOLS_FONT := "res://fonts/DejaVuSans-Symbols.ttf"


func _ready() -> void:
	add_symbol_fallback()
	data.load_all()
	load_settings()


func settings_path() -> String:
	return save_dir.path_join("settings.cfg")


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path()) != OK:
		return
	for k: String in settings:
		settings[k] = cfg.get_value("game", k, settings[k])


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k: String in settings:
		cfg.set_value("game", k, settings[k])
	cfg.save(settings_path())


## Назва рівня складності для підписів.
func difficulty_name(id: String = "") -> String:
	if id == "":
		id = str(settings.get("difficulty", "normal"))
	var levels: Dictionary = (data.rules.get("difficulty", {}) as Dictionary).get("levels", {})
	return str((levels.get(id, {}) as Dictionary).get("name", id))


## «Нова гра» з меню: вступ (якщо не вимкнено), далі вибір гетьмана.
func start_new_game_flow() -> void:
	game = null
	character_id = ""
	capital_id = ""
	go_to(INTRO if bool(settings.get("show_intro", true)) else CHARACTER_SELECT)


## Чи є що продовжувати: незавершена автозбережена партія.
func has_continue() -> bool:
	var info := slot_info("auto")
	return not info.is_empty() and not bool(info.get("over", false))


func _notification(what: int) -> void:
	# Телефон згортає гру або вікно закривають: зберегти партію.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave()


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
	game.difficulty = str(settings.get("difficulty", "normal"))
	game.quick_game = bool(settings.get("quick_game", false))
	game.start(character_id, capital_id)
	autosave()
	get_tree().change_scene_to_file(GAME)


func go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)


func slot_path(slot: String) -> String:
	return save_dir.path_join("save_%s.sav" % slot)


## Короткий підпис партії для списку слотів.
static func describe(g: RuinaGame) -> String:
	return "%s, %s" % [g.character.get("name", "?"), g.date_label()]


func save_to(slot: String, g: RuinaGame = null) -> bool:
	if g == null:
		g = game
	if g == null:
		return false
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	var meta := {"label": describe(g), "saved": Time.get_datetime_string_from_system(false, true), "over": g.game_over}
	f.store_string(encode({"version": SAVE_VERSION, "meta": meta, "state": g.to_save()}))
	f.close()
	return true


## Збереження як текст: двійковий Variant у base64 (числа без утрати точності).
static func encode(v: Variant) -> String:
	return Marshalls.raw_to_base64(var_to_bytes(v))


static func decode(text: String) -> Variant:
	var raw := Marshalls.base64_to_raw(text.strip_edges())
	return bytes_to_var(raw) if raw.size() > 0 else null


func autosave() -> void:
	if game != null and not game.game_over:
		save_to("auto")
	elif game != null and game.game_over and FileAccess.file_exists(slot_path("auto")):
		DirAccess.remove_absolute(slot_path("auto"))


func _read(slot: String) -> Dictionary:
	if not FileAccess.file_exists(slot_path(slot)):
		return {}
	var f := FileAccess.open(slot_path(slot), FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = decode(f.get_as_text())
	f.close()
	if typeof(v) != TYPE_DICTIONARY or int((v as Dictionary).get("version", 0)) != SAVE_VERSION:
		return {}
	return v


## {label, saved} збереження в слоті, або порожньо, якщо слот вільний.
func slot_info(slot: String) -> Dictionary:
	var d := _read(slot)
	return d.get("meta", {}) if not d.is_empty() else {}


## Завантажити партію зі слота (без переходу на екран гри).
func load_from(slot: String) -> RuinaGame:
	var d := _read(slot)
	if d.is_empty():
		return null
	var g := RuinaGame.new(data)
	g.load_save(d["state"])
	character_id = str(g.character.get("id", ""))
	capital_id = g.capital_id
	return g


func continue_from(slot: String) -> bool:
	var g := load_from(slot)
	if g == null:
		return false
	game = g
	get_tree().change_scene_to_file(GAME)
	return true
