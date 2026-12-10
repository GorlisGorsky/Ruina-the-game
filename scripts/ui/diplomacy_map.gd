class_name DiplomacyMap
extends Control
## Карта зовнішньої політики: Гетьманщина в центрі, довкола сусідні держави.
## Кожна держава — область зі штрихуванням її кольору, щит з відносинами й станом
## (війна, договір, перемир'я). Нитки від Гетьманщини показують відносини кольором.
## Торкання області випускає power_pressed(id); "hetmanate" — огляд Гетьманщини.

signal power_pressed(id: String)

const PARCHMENT := preload("res://ui/art/parchment.jpg")
const HATCH := preload("res://ui/art/hatch_right.png")
const HATCH_LEFT := preload("res://ui/art/hatch_left.png")
const FONT := preload("res://fonts/OldStandard-Regular.ttf")
const FONT_BOLD := preload("res://fonts/OldStandard-Bold.ttf")
const INK := Color("3b2410")
const RED := Color("8b1a10")
const GREEN := Color("2e6b3a")
const OCHRE := Color("a8761c")
const PAPER := Color("f1e4c6")
const SEA := Color("7f9fb5")

## Полотно 1000x620: схема, а не точна мапа.
const CANVAS := Vector2(1000, 620)
const REGIONS := {
	"poland": [[0, 0], [430, 0], [420, 120], [380, 200], [330, 260], [300, 380], [250, 440], [0, 440]],
	"moscow": [[430, 0], [1000, 0], [1000, 330], [820, 300], [700, 230], [600, 170], [520, 150], [500, 125], [420, 120]],
	"crimea": [[1000, 330], [1000, 620], [760, 620], [700, 560], [640, 520], [615, 470], [640, 400], [720, 330], [820, 300]],
	"ottomans": [[0, 440], [250, 440], [300, 380], [400, 420], [520, 430], [600, 400], [615, 470], [640, 520], [560, 620], [0, 620]],
	"right": [[420, 120], [500, 125], [530, 210], [560, 300], [600, 400], [520, 430], [400, 420], [300, 380], [330, 260], [380, 200]],
	"left": [[500, 125], [520, 150], [600, 170], [700, 230], [720, 330], [640, 400], [600, 400], [560, 300], [530, 210]],
}
const SEA_POLY := [[420, 620], [450, 585], [520, 560], [600, 565], [650, 590], [700, 620]]
const CRIMEA_PENINSULA := [[640, 575], [690, 560], [740, 575], [735, 605], [700, 620], [655, 615]]
const DNIPRO := [[495, 0], [500, 125], [530, 210], [560, 300], [600, 400], [615, 470], [600, 530], [560, 575]]
## Де стоїть щит держави (і куди тягнеться нитка від Гетьманщини).
const ANCHORS := {
	"poland": [170, 210], "moscow": [790, 120], "crimea": [850, 450], "ottomans": [250, 530],
	"sich": [652, 470], "hetmanate": [470, 300], "other_bank": [640, 290],
}
const COLORS := {
	"poland": Color("b02a2a"), "moscow": Color("6e1f6a"), "crimea": Color("2e6b3a"),
	"ottomans": Color("1d5a7a"), "sich": Color("7a4a1a"), "hetmanate": Color("c9a040"), "other_bank": Color("5b5b5b"),
}

var game: RuinaGame
var selected: String = "hetmanate":
	set(v):
		selected = v
		queue_redraw()

var _press_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	resized.connect(queue_redraw)


func setup(g: RuinaGame) -> void:
	game = g
	queue_redraw()


func _xf() -> Transform2D:
	var k := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	var offset := (size - CANVAS * k) / 2.0
	return Transform2D(0.0, Vector2(k, k), 0.0, offset)


func _pts(list: Array, t: Transform2D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in list:
		out.append(t * Vector2(p[0], p[1]))
	return out


## Береги: правий — "right", лівий — "left". Що з них наше, а що в суперника.
func _bank_owner(bank: String) -> String:
	if game == null or not game.flags.has("split") or game.flags.has("united"):
		return "hetmanate"
	return "hetmanate" if bank == game.player_bank else "other_bank"


func _region_ids() -> Array:
	return ["poland", "moscow", "crimea", "ottomans", "right", "left"]


func _region_power(region: String) -> String:
	if region in ["right", "left"]:
		return _bank_owner(region)
	return region


func _draw() -> void:
	if game == null or size.x < 50 or size.y < 50:
		return
	var t := _xf()
	var k := t.get_scale().x
	draw_texture_rect(PARCHMENT, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 1))
	# Області держав.
	for region: String in _region_ids():
		var pid := _region_power(region)
		var pts := _pts(REGIONS[region], t)
		var col: Color = COLORS.get(pid, INK)
		var tex: Texture2D = HATCH_LEFT if pid == "other_bank" else HATCH
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append(p / tex.get_size())
		draw_colored_polygon(pts, Color(col, 0.16 if pid != "hetmanate" else 0.22))
		draw_polygon(pts, PackedColorArray([Color(col, 0.55)]), uvs, tex)
		if game.at_war(pid):
			draw_colored_polygon(pts, Color(RED, 0.12))
	# Море з хвильками.
	var sea := _pts(SEA_POLY, t)
	draw_colored_polygon(sea, Color(SEA, 0.55))
	for i in 3:
		var y := (585.0 + i * 12.0)
		for x in range(470, 660, 40):
			var a := t * Vector2(x, y)
			draw_arc(a + Vector2(6 * k, 0), 6 * k, PI, TAU, 6, Color(INK, 0.35), 1.0)
	var cr := _pts(CRIMEA_PENINSULA, t)
	draw_colored_polygon(cr, Color(COLORS["crimea"], 0.25))
	draw_polyline(_closed(cr), Color(INK, 0.6), 1.5, true)
	# Межі.
	for region: String in _region_ids():
		var pts := _pts(REGIONS[region], t)
		var pid := _region_power(region)
		var width := 2.0 if pid != "hetmanate" else 3.0
		draw_polyline(_closed(pts), Color(INK, 0.75), width, true)
	# Дніпро.
	draw_polyline(_pts(DNIPRO, t), Color("3f6f8f"), 4.0 * k + 1.0, true)
	# Обрана область — червоний обвід.
	for region: String in _region_ids():
		if _region_power(region) == selected:
			draw_polyline(_closed(_pts(REGIONS[region], t)), RED, 5.0, true)
	if selected == "sich":
		draw_arc(t * Vector2(ANCHORS["sich"][0], ANCHORS["sich"][1]), 34 * k, 0, TAU, 32, RED, 4.0)
	# Нитки відносин.
	var home := t * Vector2(ANCHORS["hetmanate"][0], ANCHORS["hetmanate"][1])
	for pid: String in visible_powers():
		if pid == "hetmanate":
			continue
		var to := t * Vector2(ANCHORS[pid][0], ANCHORS[pid][1])
		var c := _rel_color(pid)
		if game.at_war(pid):
			draw_dashed_line(home, to, Color(RED, 0.9), 3.0, 10.0)
		else:
			draw_line(home, to, Color(c, 0.55), 2.0 + 3.0 * game.stat(pid) / 100.0, true)
	# Щити держав.
	for pid: String in visible_powers():
		_draw_shield(pid, t * Vector2(ANCHORS[pid][0], ANCHORS[pid][1]), k)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var c := pts.duplicate()
	c.append(pts[0])
	return c


## Держави на карті зараз (інший берег — лише після розколу).
func visible_powers() -> Array:
	var list := ["hetmanate", "poland", "moscow", "crimea", "ottomans", "sich"]
	if game != null and game.flags.has("split") and not game.flags.has("united"):
		list.append("other_bank")
	return list


## Зелений — приязнь і дружба, вохра — холод, червоний — неприязнь і ворожнеча.
static func relation_color(value: float) -> Color:
	if value >= 50.0:
		return GREEN
	if value >= 35.0:
		return OCHRE
	return RED


func _rel_color(pid: String) -> Color:
	return relation_color(game.stat(pid))


func _draw_shield(pid: String, at: Vector2, k: float) -> void:
	var name := short_name(pid)
	var fs := maxi(14, roundi(24 * k))
	var big := pid == "hetmanate"
	var r := (30.0 if not big else 34.0) * maxf(k, 0.6)
	var ring: Color = COLORS.get(pid, INK) if big else _rel_color(pid)
	draw_circle(at, r + 3, Color(INK, 0.85))
	draw_circle(at, r, PAPER)
	draw_arc(at, r - 3, 0, TAU, 32, ring, 4.0, true)
	# Інший берег — не відносини, а терези −100…+100, як у смузі показників.
	var inner := "★" if big else (("%+d" % roundi((game.stat(pid) - 50.0) * 2.0)) if pid == "other_bank" else str(roundi(game.stat(pid))))
	var ifs := maxi(16, roundi((28 if not big else 30) * k))
	var isz := FONT_BOLD.get_string_size(inner, HORIZONTAL_ALIGNMENT_LEFT, -1, ifs)
	draw_string(FONT_BOLD, at + Vector2(-isz.x / 2.0, isz.y * 0.32), inner, HORIZONTAL_ALIGNMENT_LEFT, -1, ifs, INK if big else ring.darkened(0.1))
	# Назва під щитом і стан.
	var nsz := FONT_BOLD.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var np := at + Vector2(-nsz.x / 2.0, r + fs + 2)
	draw_string_outline(FONT_BOLD, np, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, PAPER)
	draw_string(FONT_BOLD, np, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, RED if pid == selected else INK)
	var status := status_word(pid)
	if status != "":
		var sfs := maxi(13, roundi(19 * k))
		var ssz := FONT.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs)
		var sp := np + Vector2((nsz.x - ssz.x) / 2.0, sfs + 4)
		draw_string_outline(FONT, sp, status, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, 4, PAPER)
		draw_string(FONT, sp, status, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, RED if game.at_war(pid) else INK)
	if game.at_war(pid):
		_draw_sabres(at + Vector2(r * 0.9, -r * 0.9), k)


func _draw_sabres(at: Vector2, k: float) -> void:
	var s := 14.0 * maxf(k, 0.7)
	draw_circle(at, s * 1.1, PAPER)
	draw_line(at + Vector2(-s, -s), at + Vector2(s, s), RED, 3.0, true)
	draw_line(at + Vector2(s, -s), at + Vector2(-s, s), RED, 3.0, true)


func short_name(pid: String) -> String:
	match pid:
		"hetmanate":
			return "Гетьманщина"
		"poland":
			return "Корона"
		"moscow":
			return "Москва"
		"crimea":
			return "Крим"
		"ottomans":
			return "Порта"
		"sich":
			return "Січ"
		"other_bank":
			return "Інший берег"
	return pid


## Коротке слово стану під назвою: «війна», «договір», «перемир'я».
func status_word(pid: String) -> String:
	if pid == "other_bank":
		return "війна, терези" if game.at_war(pid) else "терези"
	if pid in ["hetmanate", "sich"]:
		return ""
	if game.at_war(pid):
		return "війна"
	for t: String in game.active_treaties():
		if game.treaty_partner(t) == pid:
			return "договір"
	if game.flags.has("truce_" + pid):
		return "перемир'я"
	return game.relation_level(pid)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_press_pos = mb.position
		elif mb.position.distance_to(_press_pos) < 20.0:
			var id := power_at(mb.position)
			if id != "":
				selected = id
				power_pressed.emit(id)
			accept_event()


## Яка держава під точкою: спершу щити, потім області.
func power_at(pos: Vector2) -> String:
	if game == null:
		return ""
	var t := _xf()
	var k := t.get_scale().x
	var best := ""
	var best_d := 50.0 * maxf(k, 0.6)
	for pid: String in visible_powers():
		var d := pos.distance_to(t * Vector2(ANCHORS[pid][0], ANCHORS[pid][1]))
		if d < best_d:
			best_d = d
			best = pid
	if best != "":
		return best
	for region: String in _region_ids():
		if Geometry2D.is_point_in_polygon(pos, _pts(REGIONS[region], t)):
			return _region_power(region)
	return ""
