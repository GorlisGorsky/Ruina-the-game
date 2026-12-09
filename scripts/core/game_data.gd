class_name GameData
extends RefCounted
## Завантажує всі ігрові дані з JSON у теці res://data/.
## Код нічого не знає про конкретні числа: баланс правиться лише в JSON.

const DATA_DIR := "res://data/"

var rules: Dictionary = {}
var characters: Array = []
var regiments: Array = []
var events: Array = []
var actions: Array = []
var powers: Dictionary = {}
## Тексти вкладок: стани, Січ, держави (data/windows.json).
var windows: Dictionary = {}
## Геометрія карти: межі полків, міста, річки (data/map.json, малює MapView).
var map: Dictionary = {}
## Накази й тексти боїв (data/battles.json).
var battles: Dictionary = {}
## Війни, договори й поведінка суперника (data/diplomacy.json).
var diplomacy: Dictionary = {}
## Історичні постаті з подій: смерть, імена (data/figures.json).
var figures: Array = []
## Колода звісток — випадкових подій без вибору (data/news.json).
var news: Dictionary = {}
## Генеральна старшина: уряди, риси, історичні постаті (data/starshyna.json).
var starshyna: Dictionary = {}
## Ласка й привілеї станів (data/estates.json).
var estates: Dictionary = {}
## Будови в полках (data/buildings.json).
var buildings: Dictionary = {}
## Кампанії: сусідство полків, ворожі армії, облоги, втома (data/war.json).
var war: Dictionary = {}
var intro: Dictionary = {}
## Порадник першої партії (data/tutorial.json).
var tutorial: Dictionary = {}
var errors: PackedStringArray = []


func load_all() -> bool:
	errors.clear()
	rules = _read("rules.json")
	characters = _read("characters.json").get("characters", [])
	regiments = _read("regiments.json").get("regiments", [])
	events = _read("events.json").get("events", [])
	var actions_file := _read("actions.json")
	actions = actions_file.get("actions", [])
	powers = actions_file.get("powers", {})
	windows = _read("windows.json")
	map = _read("map.json")
	battles = _read("battles.json")
	diplomacy = _read("diplomacy.json")
	figures = _read("figures.json").get("figures", [])
	news = _read("news.json")
	starshyna = _read("starshyna.json")
	estates = _read("estates.json")
	buildings = _read("buildings.json")
	war = _read("war.json")
	intro = _read("intro.json")
	tutorial = _read("tutorial.json")
	for e in errors:
		push_error(e)
	return errors.is_empty()


func character(id: String) -> Dictionary:
	return _find(characters, id)


func regiment(id: String) -> Dictionary:
	return _find(regiments, id)


func figure(id: String) -> Dictionary:
	return _find(figures, id)


func event(id: String) -> Dictionary:
	return _find(events, id)


func action(id: String) -> Dictionary:
	return _find(actions, id)


func stat_name(key: String) -> String:
	var names: Dictionary = rules.get("stat_names", {})
	return str(names.get(key, key))


func _find(list: Array, id: String) -> Dictionary:
	for item: Dictionary in list:
		if item.get("id", "") == id:
			return item
	return {}


func _read(file_name: String) -> Dictionary:
	var path := DATA_DIR + file_name
	if not FileAccess.file_exists(path):
		errors.append("Немає файлу даних: " + path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("Не вдалося прочитати JSON: " + path)
		return {}
	return parsed
