class_name HistoryChart
extends Control
## Графік партії в «Літописі»: єдність, скарбниця, сила влади, напруга між берегами
## й відносини з іншим берегом по роках (RuinaGame.history).

const SERIES := [
	{"key": "unity", "name": "Єдність", "color": Color("8b1a10")},
	{"key": "money", "name": "Скарбниця", "color": Color("b8860b")},
	{"key": "grip", "name": "Сила влади", "color": Color("2f6b1f")},
	{"key": "tension", "name": "Напруга", "color": Color("5a5a5a")},
	{"key": "other_bank", "name": "Терези берегів", "color": Color("1f5e7b")},
]
const INK := Color("3a2a1a")

var history: Array = []
var start_year: int = 1657
var end_year: int = 1686
var font: Font


func _ready() -> void:
	custom_minimum_size = Vector2(0, 190)
	font = get_theme_default_font()


func set_history(h: Array, first_year: int, last_year: int) -> void:
	history = h
	start_year = first_year
	end_year = last_year
	queue_redraw()


func _draw() -> void:
	var left := 44.0
	var right := size.x - 12.0
	var top := 30.0
	var bottom := size.y - 24.0
	var fs := 15
	draw_rect(Rect2(Vector2(left, top), Vector2(right - left, bottom - top)), Color(1, 1, 1, 0.25))
	for v in [0, 50, 100]:
		var y := lerpf(bottom, top, v / 100.0)
		draw_line(Vector2(left, y), Vector2(right, y), Color(0.3, 0.2, 0.1, 0.25), 1.0)
		draw_string(font, Vector2(4, y + 5), str(v), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
	for yr in range(start_year, end_year + 1, 5):
		var x := _x(yr, left, right)
		draw_string(font, Vector2(x - 16, size.y - 4), str(yr), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
	# Легенда
	var lx := left
	for s: Dictionary in SERIES:
		draw_line(Vector2(lx, 14), Vector2(lx + 22, 14), s["color"], 3.0)
		draw_string(font, Vector2(lx + 28, 19), str(s["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
		lx += 40 + font.get_string_size(str(s["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if history.is_empty():
		draw_string(font, Vector2(left + 12, (top + bottom) / 2.0), "Графік з'явиться наприкінці першого року.", HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, INK)
		return
	for s: Dictionary in SERIES:
		var pts := PackedVector2Array()
		for h: Dictionary in history:
			var v := float(h.get(s["key"], -1.0))
			if v < 0.0:
				if pts.size() > 1:
					draw_polyline(pts, s["color"], 2.5, true)
				pts = PackedVector2Array()
				continue
			pts.append(Vector2(_x(int(h["year"]), left, right), lerpf(bottom, top, clampf(v, 0.0, 100.0) / 100.0)))
		if pts.size() > 1:
			draw_polyline(pts, s["color"], 2.5, true)
		elif pts.size() == 1:
			draw_circle(pts[0], 3.0, s["color"])


func _x(yr: int, left: float, right: float) -> float:
	return lerpf(left, right, float(yr - start_year) / maxf(1.0, float(end_year - start_year)))
