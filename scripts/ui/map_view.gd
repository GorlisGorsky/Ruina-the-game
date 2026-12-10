class_name MapView
extends Control
## Карта Гетьманщини в стилі гравюри.
## Шари: тло (map_base.jpg) → полки зі штрихуванням → річки й кордон (map_rivers.png)
## → полкові міста з підписами. Геометрія — з data/map.json (tools/art/map_geo.py).
## Торкання полку випускає regiment_pressed(id).

signal regiment_pressed(id: String)
## Дотик у карту поза полками (закрити картку полку).
signal empty_pressed
## Дотик до знака розколу на Дніпрі (0.16): відкрити вкладку «Розкол».
signal split_pressed

const SPLIT_ICON := preload("res://ui/icons/tab_split.svg")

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
## Колір і підпис окупанта на карті.
const OCCUPIER_COLORS := {"moscow": Color("6e1f6a"), "poland": Color("b02a2a"), "crimea": Color("2e6b3a"), "ottomans": Color("1d5a7a")}
const OCCUPIER_SHORT := {"moscow": "Моск.", "poland": "Корона", "crimea": "Крим", "ottomans": "Порта"}
## Розмальовка меж полків, як на старих гравірованих картах (номер — поле tint у map.json).
const TINTS := [Color("c8796b"), Color("8fa86a"), Color("d4a84b"), Color("7f9fb5"), Color("a38bb0"), Color("d08c4e")]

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
## Резиденція гетьмана іншого берега й підпис під нею («Гетьман Дорошенко»).
var rival_capital: String = "":
	set(v):
		rival_capital = v
		queue_redraw()
var rival_name: String = "":
	set(v):
		rival_name = v
		queue_redraw()
var owners: Dictionary = {}:
	set(v):
		owners = v
		queue_redraw()
## Стан полку в owners: player, rival, rebel (чорний прапор) або occupied:<держава> (прапор окупанта).
## Полки, на які цього року наступає ворог (позначка схрещених шабель).
var threatened: Array = []:
	set(v):
		threatened = v
		queue_redraw()

## Війська на карті (Campaign.map_forces): гетьманське військо, загін, ворожі армії
## зі стрілкою на ціль і лічильником облоги.
var forces: Array = []:
	set(v):
		forces = v
		queue_redraw()

## Знак розколу на Дніпрі: {"sub": "терези +24", "war": bool}. Порожньо — розколу немає.
var split_mark: Dictionary = {}:
	set(v):
		split_mark = v
		queue_redraw()

var _geo: Dictionary = {}
var _town: Dictionary = {}
var _bank: Dictionary = {}
## Полігони полків у координатах карти (PackedVector2Array).
var _polys: Dictionary = {}

## Наближення карти: 1 — уся карта, до MAX_ZOOM. Зсув — у пікселях екрана.
const MAX_ZOOM := 3.0
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _base_k: float = 1.0
## Жест: дотики (індекс → позиція), чи палець уже тягнув карту.
var _touches: Dictionary = {}
var _dragged: bool = false
var _press_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(func() -> void:
		_clamp_pan()
		queue_redraw())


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
		_town[r["id"]] = Vector2(r["town_pos"][0], r["town_pos"][1])
	queue_redraw()


## Масштаб і зсув: карта вписується в контрол, зберігаючи пропорції.
func _fit() -> Transform2D:
	var view: Array = _geo.get("view", [0, 0, 800, 600])
	var vs := Vector2(view[2], view[3])
	var k := minf(size.x / vs.x, size.y / vs.y)
	var offset := (size - vs * k) / 2.0 - Vector2(view[0], view[1]) * k
	_base_k = k
	var base := Transform2D(0.0, Vector2(k, k), 0.0, offset)
	var zoom := Transform2D(0.0, Vector2(_zoom, _zoom), 0.0, size / 2.0 * (1.0 - _zoom) + _pan)
	return zoom * base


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
		var tint: Color = TINTS[int(r.get("tint", 0)) % TINTS.size()]
		draw_polyline(closed, Color(tint, 0.5), 8.0 * t.get_scale().x, true)
		for i in closed.size() - 1:
			draw_dashed_line(closed[i], closed[i + 1], Color(INK, 0.7), 1.0, 4.0)
		var status := str(owners.get(id, "player"))
		if status.begins_with("occupied:"):
			draw_colored_polygon(pts, Color(OCCUPIER_COLORS.get(status.trim_prefix("occupied:"), INK), 0.33))
		elif status == "rebel":
			draw_colored_polygon(pts, Color(0.1, 0.05, 0.02, 0.28))
	draw_texture_rect(RIVERS, map_rect, false)
	if not split_mark.is_empty():
		# Землі суперника обведено темно-червоним — видно, де кінчається ваша булава.
		for id: String in _polys:
			if str(owners.get(id, "")) == "rival":
				var rp: PackedVector2Array = t * (_polys[id] as PackedVector2Array)
				rp.append(rp[0])
				draw_polyline(rp, Color("5a1410", 0.75), 3.0 * t.get_scale().x, true)

	for r: Dictionary in _geo.get("regiments", []):
		var id: String = r["id"]
		var pos: Vector2 = t * Vector2(r["town_pos"][0], r["town_pos"][1])
		# Знаки й підписи ростуть повільніше за карту: при наближенні міста розходяться.
		var k := _base_k * sqrt(_zoom)
		var is_capital := id == capital
		if is_capital:
			_draw_capital(pos, k)
		elif id == rival_capital:
			_draw_capital(pos, k, INK)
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
		if is_capital or id == rival_capital:
			at += Vector2(4, -2) * k
		if str(spec[2]) == "right_edge":
			at.x -= font.get_string_size(town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, at, town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(4 * k)), PAPER)
		draw_string(font, at, town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if id == rival_capital and rival_name != "":
			# Другим рядком під назвою міста, тим самим краєм.
			var rfs := roundi(15.0 * k)
			var rat := at + Vector2(0, 18) * k
			if str(spec[2]) == "right_edge":
				rat.x += font.get_string_size(town, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x - FONT_TOWN_BOLD.get_string_size(rival_name, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs).x
			draw_string_outline(FONT_TOWN_BOLD, rat, rival_name, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs, maxi(2, roundi(4 * k)), PAPER)
			draw_string(FONT_TOWN_BOLD, rat, rival_name, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs, INK)
		if threatened.has(id):
			_draw_sabres(pos + Vector2(0, -22) * k, k)
		var st := str(owners.get(id, "player"))
		if st == "rebel":
			_draw_flag(pos + Vector2(-14, -20) * k, k, Color("1a0f08"), "")
		elif st.begins_with("occupied:"):
			var occ := st.trim_prefix("occupied:")
			_draw_flag(pos + Vector2(-14, -20) * k, k, OCCUPIER_COLORS.get(occ, INK), str(OCCUPIER_SHORT.get(occ, "")))
	_draw_forces(t)
	if not split_mark.is_empty():
		_draw_split_mark(t)


## Де стоїть знак розколу: посередині між містами двох берегів (у координатах карти).
func _split_anchor() -> Vector2:
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var na := 0
	var nb := 0
	for id: String in _town:
		var st := str(owners.get(id, "player"))
		if st == "rival":
			b += _town[id]
			nb += 1
		elif _bank.get(id, "") != "" and st == "player":
			a += _town[id]
			na += 1
	if na == 0 or nb == 0:
		return Vector2.ZERO
	# Посередині між берегами, але подалі від міст: пробуємо зсуви й беремо найвільніше місце.
	var base := (a / na + b / nb) / 2.0
	var best := base
	var best_d := -1.0
	for off: Vector2 in [Vector2.ZERO, Vector2(0, 40), Vector2(0, -40), Vector2(30, 60), Vector2(-30, -60), Vector2(40, 20), Vector2(-40, -20), Vector2(20, 90)]:
		var c := base + off
		var dmin := 1e9
		for id: String in _town:
			dmin = minf(dmin, c.distance_to(_town[id]))
		if dmin > best_d + 4.0:
			best_d = dmin
			best = c
	return best


func _split_screen_pos() -> Vector2:
	var p := _split_anchor()
	return Vector2(-1000, -1000) if p == Vector2.ZERO else _fit() * p


## Печатка «Розкол» на Дніпрі: зламана булава над рікою, підпис і терези (або рахунок війни).
func _draw_split_mark(t: Transform2D) -> void:
	var pos := _split_screen_pos()
	if pos.x < -500.0:
		return
	var k := _base_k * sqrt(_zoom)
	var r := 24.0 * k
	draw_circle(pos + Vector2(2, 3) * k, r + 4.0 * k, Color(0, 0, 0, 0.25))
	draw_circle(pos, r + 4.0 * k, Color("5a1410"))
	draw_circle(pos, r, PAPER)
	draw_arc(pos, r - 4.0 * k, 0, TAU, 40, GOLD, 2.0 * k, true)
	var isz := Vector2(32, 32) * k
	draw_texture_rect(SPLIT_ICON, Rect2(pos - isz / 2.0, isz), false)
	var title := "РОЗКОЛ"
	var fs := roundi(15.0 * k)
	var tw := FONT_TOWN_BOLD.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tp := pos + Vector2(-tw / 2.0, r + 20.0 * k)
	draw_string_outline(FONT_TOWN_BOLD, tp, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, roundi(5 * k)), PAPER)
	draw_string(FONT_TOWN_BOLD, tp, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("5a1410"))
	var sub := str(split_mark.get("sub", ""))
	if sub != "":
		var sfs := roundi(15.0 * k)
		var sw := FONT_TOWN_BOLD.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
		var sp := tp + Vector2((tw - sw) / 2.0, 18.0 * k)
		draw_string_outline(FONT_TOWN_BOLD, sp, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, maxi(3, roundi(5 * k)), PAPER)
		draw_string(FONT_TOWN_BOLD, sp, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, RED if bool(split_mark.get("war", false)) else INK)
	if bool(split_mark.get("war", false)):
		_draw_sabres(pos + Vector2(r * 0.85, -r * 0.85), k)


func _hatch_kind(id: String) -> String:
	if id == selected:
		return "selected"
	var st := str(owners.get(id, "player"))
	if st == "rival" or st.begins_with("occupied:"):
		return "rival"
	return "right" if _bank.get(id, "right") == "right" else "left"


## Столиця: вежа в колі й золота булава навскіс.
func _draw_capital(pos: Vector2, k: float, ink: Color = RED) -> void:
	draw_circle(pos, 11.0 * k, PAPER)
	draw_arc(pos, 11.0 * k, 0, TAU, 32, ink, 2.0 * k, true)
	draw_line(pos + Vector2(-11, -13) * k, pos + Vector2(11, 13) * k, GOLD, 2.0 * k, true)
	draw_circle(pos + Vector2(-11, -13) * k, 2.6 * k, GOLD)
	var tower := PackedVector2Array([
		Vector2(-6, 5), Vector2(-6, -2), Vector2(-3, -2), Vector2(-3, -6), Vector2(0, -9),
		Vector2(3, -6), Vector2(3, -2), Vector2(6, -2), Vector2(6, 5)])
	for i in tower.size():
		tower[i] = pos + tower[i] * k
	draw_colored_polygon(tower, ink)


func _gui_input(event: InputEvent) -> void:
	# Коліщатко миші й жест на тачпаді — наближення; тягнення — зсув; дотик — вибір полку.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, 1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, 1.0 / 1.15)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.double_click:
				reset_view()
			elif mb.pressed:
				_dragged = false
				_press_pos = mb.position
			elif not _dragged and _touches.size() < 2:
				if not split_mark.is_empty() and mb.position.distance_to(_split_screen_pos()) < 38.0 * _base_k * sqrt(_zoom):
					split_pressed.emit()
					accept_event()
					return
				var id := regiment_at(mb.position)
				if id != "":
					regiment_pressed.emit(id)
				else:
					empty_pressed.emit()
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT and _touches.size() < 2:
			if _dragged or mm.position.distance_to(_press_pos) > 10.0:
				_dragged = true
				pan_by(mm.relative)
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom_at(mg.position, mg.factor)
	elif event is InputEventPanGesture:
		pan_by(-(event as InputEventPanGesture).delta * 10.0)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() >= 2:
			_dragged = true
	elif event is InputEventScreenDrag:
		# Два пальці: щипок наближає навколо середини між пальцями.
		var sd := event as InputEventScreenDrag
		if _touches.size() >= 2 and _touches.has(sd.index):
			var other: Vector2 = Vector2.ZERO
			for i: int in _touches:
				if i != sd.index:
					other = _touches[i]
					break
			var before: float = (_touches[sd.index] as Vector2).distance_to(other)
			var after := sd.position.distance_to(other)
			if before > 1.0:
				zoom_at((sd.position + other) / 2.0, after / before)
		_touches[sd.index] = sd.position


## Де на екрані (у координатах цього контрола) полкове місто: для спливної картки полку.
func town_position(id: String) -> Vector2:
	if not _town.has(id):
		return size / 2.0
	return _fit() * (_town[id] as Vector2)


## Наближує карту в factor разів так, щоб точка focus лишилася на місці.
func zoom_at(focus: Vector2, factor: float) -> void:
	var new_zoom := clampf(_zoom * factor, 1.0, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom):
		return
	var center := size / 2.0
	# Точка екрана p = center + (q - center) * zoom + pan; тримаємо q під focus.
	var q := (focus - center - _pan) / _zoom + center
	_zoom = new_zoom
	_pan = focus - center - (q - center) * _zoom
	_clamp_pan()
	queue_redraw()


func pan_by(delta: Vector2) -> void:
	_pan += delta
	_clamp_pan()
	queue_redraw()


## Уся карта знову в кадрі (подвійний дотик).
func reset_view() -> void:
	_zoom = 1.0
	_pan = Vector2.ZERO
	queue_redraw()


func _clamp_pan() -> void:
	var limit := size * (_zoom - 1.0) / 2.0
	_pan = _pan.clamp(-limit, limit)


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


## Прапорець над полком: чорний — бунт, кольоровий із підписом — окупант.
func _draw_flag(at: Vector2, k: float, color: Color, label: String) -> void:
	draw_line(at, at + Vector2(0, 18) * k, INK, 2.0 * k, true)
	var cloth := PackedVector2Array([at, at + Vector2(14, 3) * k, at + Vector2(0, 8) * k])
	draw_colored_polygon(cloth, color)
	if label != "":
		var fs := roundi(15.0 * k)
		var pos := at + Vector2(-4, -4) * k
		pos.x -= FONT_TOWN_BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(FONT_TOWN_BOLD, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(3 * k)), PAPER)
		draw_string(FONT_TOWN_BOLD, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


## Війська: стрілки руху (наші — чорнилом, ворожі — кольором держави), далі знаки з числом.
func _draw_forces(t: Transform2D) -> void:
	var k := _base_k * sqrt(_zoom)
	for f: Dictionary in forces:
		var kind := str(f.get("kind", ""))
		var from := _force_pos(f, t, k)
		if from == Vector2.INF:
			continue
		var to_id := str(f.get("dest", "")) if kind in ["hetman", "detachment"] else str(f.get("target", ""))
		if to_id == "" or not _town.has(to_id) or to_id == str(f.get("at", "")):
			continue
		var col: Color = INK if kind in ["hetman", "detachment"] else OCCUPIER_COLORS.get(kind, RED)
		_draw_arrow(from, t * (_town[to_id] as Vector2) + Vector2(0, -6) * k, col, k)
	for f: Dictionary in forces:
		var pos := _force_pos(f, t, k)
		if pos == Vector2.INF:
			continue
		var kind := str(f.get("kind", ""))
		if kind == "hetman":
			_draw_banner(pos, k, GOLD, RED, "%d" % roundi(float(f.get("strength", 0))))
		elif kind == "detachment":
			_draw_banner(pos, k * 0.85, PAPER, INK, "%d" % roundi(float(f.get("strength", 0))))
		else:
			_draw_enemy(pos, k, OCCUPIER_COLORS.get(kind, RED), str(f.get("label", "")), roundi(float(f.get("strength", 0))), int(f.get("siege", 0)), int(f.get("siege_need", 0)), str(f.get("at", "")) == "")


## Де малювати знак: біля полкового міста; ворог за кордоном — відсунутий від прикордонного полку назовні.
func _force_pos(f: Dictionary, t: Transform2D, k: float) -> Vector2:
	var kind := str(f.get("kind", ""))
	var at := str(f.get("at", ""))
	if at == "":
		var entry := str(f.get("entry", ""))
		if not _town.has(entry):
			return Vector2.INF
		var c := Vector2(400, 300)
		var p: Vector2 = _town[entry]
		var out := (p - c).normalized()
		return t * (p + out * 70.0)
	if not _town.has(at):
		return Vector2.INF
	var off := Vector2(-28, -2)
	if kind == "detachment":
		off = Vector2(-58, -2)
	elif kind not in ["hetman"]:
		off = Vector2(0, 30)
	return t * (_town[at] as Vector2) + off * k


func _draw_arrow(a: Vector2, b: Vector2, col: Color, k: float) -> void:
	var dir := (b - a)
	if dir.length() < 8.0:
		return
	var n := dir.normalized()
	var end := b - n * 10.0 * k
	draw_dashed_line(a, end, Color(col, 0.9), 3.0 * k, 9.0 * k, true)
	var side := Vector2(-n.y, n.x)
	draw_colored_polygon(PackedVector2Array([end + n * 10.0 * k, end + side * 6.0 * k, end - side * 6.0 * k]), Color(col, 0.95))


## Наш прапор-корогва з числом тисяч.
func _draw_banner(pos: Vector2, k: float, cloth: Color, edge: Color, text: String) -> void:
	draw_line(pos + Vector2(-11, -14) * k, pos + Vector2(-11, 14) * k, INK, 2.5 * k, true)
	var rect := Rect2(pos + Vector2(-10, -14) * k, Vector2(26, 17) * k)
	draw_rect(rect, cloth)
	draw_rect(rect, edge, false, 2.0 * k)
	var fs := roundi(15.0 * k)
	var w := FONT_TOWN_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(FONT_TOWN_BOLD, Vector2(rect.position.x + (rect.size.x - w) / 2.0, rect.position.y + 13.0 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, edge)


## Ворожа армія: коло кольору держави з числом тисяч і підписом; облога — «облога 1/2».
func _draw_enemy(pos: Vector2, k: float, col: Color, label: String, strength: int, siege: int, need: int, abroad: bool) -> void:
	var rad := 13.0 * k
	draw_circle(pos, rad, Color(col, 0.92))
	draw_arc(pos, rad, 0, TAU, 28, PAPER if not abroad else INK, 2.0 * k, true)
	var fs := roundi(15.0 * k)
	var s := str(strength)
	var w := FONT_TOWN_BOLD.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(FONT_TOWN_BOLD, pos + Vector2(-w / 2.0, 5.0 * k), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PAPER)
	var cap := label
	if need > 0:
		cap += " · облога %d з %d" % [siege, need]
	elif abroad:
		cap += " · на кордоні"
	var cfs := roundi(14.0 * k)
	var cw := FONT_TOWN_BOLD.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x
	var at := pos + Vector2(-cw / 2.0, rad + 14.0 * k)
	draw_string_outline(FONT_TOWN_BOLD, at, cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, maxi(2, roundi(4 * k)), PAPER)
	draw_string(FONT_TOWN_BOLD, at, cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, col)
