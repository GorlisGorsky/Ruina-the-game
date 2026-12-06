class_name MapView
extends Control
## Карта Гетьманщини в стилі гравюри.
## Шари: тло (map_base.jpg) → полки зі штрихуванням → річки й кордон (map_rivers.png)
## → полкові міста з підписами. Геометрія — з data/map.json (tools/art/map_geo.py).
## Торкання полку випускає regiment_pressed(id).

signal regiment_pressed(id: String)

const BASE := preload("res://ui/art/map_base.jpg")
const RIVERS := preload("res://ui/art/map_rivers.png")
const HATCH := {
	"right": preload("res://ui/art/hatch_right.png"),
	"left": preload("res://ui/art/hatch_left.png"),
	"rival": preload("res://ui/art/hatch_rival.png"),
	"selected": preload("res://ui/art/hatch_selected.png"),
}
const FONT_TOWN := preload("res://fonts/OldStandard-Regular.ttf")
const FONT_TOWN_BOLD := preload("res://fonts/OldStandard-Bold.ttf")
const INK := Color("3b2410")
const RED := Color("8b1a10")
const PAPER := Color("f1e4c6")
const GOLD := Color("c9a040")

## Обраний полк (підсвічено червоним штрихом).
var selected: String = "":
	set(v):
		selected = v
		queue_redraw()
## Полк-столиця (позначка з вежею).
var capital: String = "":
	set(v):
		capital = v
		queue_redraw()
## id полку → "player" / "rival". Порожньо — всі полки свої (до розколу).
var owners: Dictionary = {}:
	set(v):
		owners = v
		queue_redraw()
## Полки, на які цього року наступає ворог (позначка схрещених шабель).
var threatened: Array = []:
	set(v):
		threatened = v
		queue_redraw()

var _geo: Dictionary = {}
var _bank: Dictionary = {}
## Полігони полків у координатах карти (PackedVector2Array).
var _polys: Dictionary = {}


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


## Підключає дані: геометрію карти й береги полків.
func setup(data: GameData) -> void:
	_geo = data.map
	for r: Dictionary in data.regiments:
		_bank[r["id"]] = r["bank"]
	for r: Dictionary in _geo.get("regiments", []):
		var pts := PackedVector2Array()
		for p: Array in r["polygon"]:
			pts.append(Vector2(p[0], p[1]))
		_polys[r["id"]] = pts
	queue_redraw()


## Масштаб і зсув: карта вписується в контрол, зберігаючи пропорції.
func _fit() -> Transform2D:
	var view: Array = _geo.get("view", [0, 0, 800, 600])
	var vs := Vector2(view[2], view[3])
	var k := minf(size.x / vs.x, size.y / vs.y)
	var offset := (size - vs * k) / 2.0 - Vector2(view[0], view[1]) * k
	return Transform2D(0.0, Vector2(k, k), 0.0, offset)


func _draw() -> void:
	if _geo.is_empty() or size.x < 50 or size.y < 50:
		return
	var t := _fit()
	var view: Array = _geo.get("view", [0, 0, 800, 600])
	var map_rect := Rect2(t * Vector2(view[0], view[1]), Vector2(view[2], view[3]) * t.get_scale())
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	draw_texture_rect(BASE, map_rect, false)

	for r: Dictionary in _geo.get("regiments", []):
		var id: String = r["id"]
		var pts: PackedVector2Array = t * (_polys[id] as PackedVector2Array)
		var tex: Texture2D = HATCH[_hatch_kind(id)]
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append(p / tex.get_size())
		draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, tex)
		var closed := pts.duplicate()
		closed.append(pts[0])
		for i in closed.size() - 1:
			draw_dashed_line(closed[i], closed[i + 1], Color(INK, 0.7), 1.0, 4.0)
	draw_texture_rect(RIVERS, map_rect, false)

	for r: Dictionary in _geo.get("regiments", []):
		var id: String = r["id"]
		var pos: Vector2 = t * Vector2(r["town_pos"][0], r["town_pos"][1])
		var k := t.get_scale().x
		var is_capital := id == capital
		if is_capital:
			_draw_capital(pos, k)
		else:
			draw_circle(pos, 6.0 * k, PAPER)
			draw_arc(pos, 6.0 * k, 0, TAU, 24, INK, 1.5 * k, true)
			draw_circle(pos, 2.2 * k, INK)
		var font: Font = FONT_TOWN_BOLD if is_capital or id == selected else FONT_TOWN
		var fs := roundi((21.0 if is_capital else 18.0) * k)
		var col := RED if is_capital or id == selected else Color("2a1a0c")
		# Підпис: зсув від знака й край, яким текст прилягає до знака (data/map.json).
		var spec: Array = r.get("label", [10, -9, "left_edge"])
		var town := str(r["town"])
		var at := pos + Vector2(spec[0], spec[1]) * k
		if is_capital:
			at += Vector2(4, -2) * k
		if str(spec[2]) == "right_edge":
			at.x -= font.get_string_size(town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, at, town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(4 * k)), PAPER)
		draw_string(font, at, town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if threatened.has(id):
			_draw_sabres(pos + Vector2(0, -22) * k, k)


func _hatch_kind(id: String) -> String:
	if id == selected:
		return "selected"
	if owners.get(id, "player") != "player":
		return "rival"
	return "right" if _bank.get(id, "right") == "right" else "left"


## Столиця: вежа в колі й золота булава навскіс.
func _draw_capital(pos: Vector2, k: float) -> void:
	draw_circle(pos, 11.0 * k, PAPER)
	draw_arc(pos, 11.0 * k, 0, TAU, 32, RED, 2.0 * k, true)
	draw_line(pos + Vector2(-11, -13) * k, pos + Vector2(11, 13) * k, GOLD, 2.0 * k, true)
	draw_circle(pos + Vector2(-11, -13) * k, 2.6 * k, GOLD)
	var tower := PackedVector2Array([
		Vector2(-6, 5), Vector2(-6, -2), Vector2(-3, -2), Vector2(-3, -6), Vector2(0, -9),
		Vector2(3, -6), Vector2(3, -2), Vector2(6, -2), Vector2(6, 5)])
	for i in tower.size():
		tower[i] = pos + tower[i] * k
	draw_colored_polygon(tower, RED)


func _gui_input(event: InputEvent) -> void:
	# Дотик на телефоні Godot перетворює на клік мишею (emulate_mouse_from_touch).
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not pressed:
		return
	var id := regiment_at(event.position)
	if id != "":
		regiment_pressed.emit(id)
		accept_event()


## Полк під точкою контролу; найближче місто, якщо точка між полками.
func regiment_at(point: Vector2) -> String:
	if _geo.is_empty():
		return ""
	var p := _fit().affine_inverse() * point
	for id: String in _polys:
		if Geometry2D.is_point_in_polygon(p, _polys[id]):
			return id
	return ""


## Схрещені шаблі над полком, на який наступає ворог.
func _draw_sabres(at: Vector2, k: float) -> void:
	var r := 11.0 * k
	draw_circle(at, r + 3.0 * k, PAPER)
	draw_arc(at, r + 3.0 * k, 0, TAU, 24, RED, 2.0 * k, true)
	draw_line(at + Vector2(-r, -r) * 0.7, at + Vector2(r, r) * 0.7, RED, 3.0 * k, true)
	draw_line(at + Vector2(r, -r) * 0.7, at + Vector2(-r, r) * 0.7, RED, 3.0 * k, true)
