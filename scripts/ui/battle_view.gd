class_name BattleView
extends Control
## Екран бою (0.13): гравюрне поле з фішками військ, «канат» лінії бою, накази картками.
## Подія та сама, що й у листі (kind "battle", поле "battle"), тож рушій гри не змінюється:
## вибір наказу — option_chosen(index), як у LetterView. Перед наказом — коротка анімація зіткнення;
## новий раунд тягне вузол каната від попередньої лінії до нової.
## Звіт про бій (id "battle_report") показується тут же: прапор наслідку й підсумок.

signal option_chosen(index: int)
signal closed

const PAPER := preload("res://ui/art/letter_paper.png")
const FONT_TITLE := preload("res://fonts/RuslanDisplay-Regular.ttf")
const FONT_LETTER := preload("res://fonts/Kurale-Regular.ttf")
const ICONS := {"inf": preload("res://ui/icons/unit_inf.svg"), "cav": preload("res://ui/icons/unit_cav.svg"), "gun": preload("res://ui/icons/unit_gun.svg")}
const OURS := Color("9c2016")
const ENEMY_COLORS := {
	"moscow": Color("2f5a3a"), "poland": Color("6a2a5a"), "crimea": Color("6b5a1e"), "ottomans": Color("1f5e7b"),
	"rival": Color("2a3a6a"), "other_bank": Color("2a3a6a"), "rebels": Color("5a4a3a"),
}
const INK := Color("3b2410")

var _game: RuinaGame
var _ev: Dictionary = {}
var _box: VBoxContainer
var _field: Control
var _rope: Control
var _line_shown: float = 0.0  # що зараз малює канат (анімується до нової лінії)
var _last_battle_key: String = ""
var _last_side: String = "rival"
var _tokens: Array = []  # [{kind, side, pos, color}]
var _lunge: float = 0.0  # 0..1 — фішки зійшлися в центрі
var _flash: float = 0.0
var _busy: bool = false
var _detail: RichTextLabel


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.07, 0.02, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var sheet := PanelContainer.new()
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet.offset_left = 14
	sheet.offset_right = -14
	sheet.offset_top = 4
	sheet.offset_bottom = -4
	var style := StyleBoxTexture.new()
	style.texture = PAPER
	style.set_texture_margin_all(48)
	style.content_margin_left = 34
	style.content_margin_right = 34
	style.content_margin_top = 20
	style.content_margin_bottom = 16
	sheet.add_theme_stylebox_override("panel", style)
	add_child(sheet)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	sheet.add_child(_box)


## Чи показувати цю подію екраном бою.
static func handles(ev: Dictionary) -> bool:
	return ev.has("battle") or str(ev.get("id", "")) == "battle_report"


func show_event(game: RuinaGame, ev: Dictionary) -> void:
	_game = game
	_ev = ev
	_busy = false
	_lunge = 0.0
	for c in _box.get_children():
		c.queue_free()
	var report := str(ev.get("id", "")) == "battle_report"
	var b: Dictionary = ev.get("battle", {})
	var line := float(b.get("line", game.last_battle.get("line", 0.0) if report else 0.0))
	var key := str(b.get("title", ev.get("title", "")))
	var new_battle := key != _last_battle_key and not report
	if new_battle:
		_line_shown = 0.0
	_last_battle_key = key if not report else _last_battle_key

	# Шапка: назва, раунд, «Докладніше», «Згорнути».
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = game.fill(str(ev.get("title", "Бій")))
	title.add_theme_font_override("font", FONT_TITLE)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("8b1a10"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	var sub := Label.new()
	if not report:
		var rounds := int((game.data.battles.get("rules", {}) as Dictionary).get("rounds", 3))
		var tname := str(((game.data.battles.get("terrain", {}) as Dictionary).get("names", {}) as Dictionary).get(str(b.get("terrain", "field")), ""))
		sub.text = "%s · %s · раунд %d з %d" % [tname, game.season_name().to_lower(), int(b.get("round", 1)), rounds]
	sub.add_theme_font_override("font", FONT_LETTER)
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", INK)
	head.add_child(sub)
	var more := Button.new()
	more.text = "Докладніше"
	more.theme_type_variation = &"LetterSmallButton"
	more.tooltip_text = "Увесь звіт про сили, місцевість і ставки бою"
	head.add_child(more)
	var fold := Button.new()
	fold.text = "◀ Згорнути"
	fold.theme_type_variation = &"LetterSmallButton"
	fold.pressed.connect(func() -> void: closed.emit())
	head.add_child(fold)
	_box.add_child(head)

	# Поле бою з фішками.
	_field = Control.new()
	_field.custom_minimum_size = Vector2(0, 120)
	_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field.clip_contents = true
	_field.draw.connect(_draw_field.bind(_field, b))
	_box.add_child(_field)
	_build_tokens(b, report)

	# Канат лінії бою.
	_rope = Control.new()
	_rope.custom_minimum_size = Vector2(0, 42)
	_rope.draw.connect(_draw_rope.bind(_rope))
	_box.add_child(_rope)

	# Сили, розвідка, несподіванка — коротко; решта під «Докладніше».
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.add_theme_font_override("normal_font", FONT_LETTER)
	for k in ["normal_font_size", "bold_font_size"]:
		info.add_theme_font_size_override(k, 18)
	info.add_theme_color_override("default_color", Color("2a1a0c"))
	info.text = _report_text(ev) if report else _info_text(b)
	var lower_scroll := ScrollContainer.new()
	lower_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lower_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lower_scroll.size_flags_stretch_ratio = 1.6
	var lower := VBoxContainer.new()
	lower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lower.add_theme_constant_override("separation", 6)
	lower_scroll.add_child(lower)
	_box.add_child(lower_scroll)
	lower.add_child(info)

	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.fit_content = true
	_detail.scroll_active = false
	_detail.visible = false
	_detail.add_theme_font_override("normal_font", FONT_LETTER)
	_detail.add_theme_font_size_override("normal_font_size", 17)
	_detail.add_theme_color_override("default_color", Color("2a1a0c"))
	_detail.text = game.fill(str(ev.get("text", "")))
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.custom_minimum_size = Vector2(0, 120)
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.visible = false
	detail_scroll.add_child(_detail)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.visible = true
	_box.add_child(detail_scroll)
	more.pressed.connect(func() -> void:
		detail_scroll.visible = not detail_scroll.visible
		_field.visible = not detail_scroll.visible
		more.text = "Поле бою" if detail_scroll.visible else "Докладніше")

	# Накази картками.
	var grid := GridContainer.new()
	var options: Array = ev.get("options", [])
	grid.columns = mini(4, maxi(1, options.size()))
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for i in options.size():
		grid.add_child(_order_card(game, ev, i))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lower.add_child(grid)

	# Вузол каната: від показаної лінії до нової.
	if not is_equal_approx(_line_shown, line):
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(v: float) -> void:
			_line_shown = v
			if is_instance_valid(_rope):
				_rope.queue_redraw(), _line_shown, line, 0.8).set_delay(0.15)
	else:
		_line_shown = line
	if new_battle:
		Audio.play_sfx("drums")


## Картка наказу: назва, «б'є / боїться», мітка ★ чи ✘ від розвідки.
func _order_card(game: RuinaGame, ev: Dictionary, i: int) -> Button:
	var opt: Dictionary = ev["options"][i]
	var hint := str(opt.get("hint", ""))
	var mark := ""
	if hint.contains("★"):
		mark = " [color=#2f6b1f]★[/color]"
	elif hint.contains("✘"):
		mark = " [color=#a8321b]✘[/color]"
	var short := hint
	# Коротко: перше речення-підказка («б'є: …; боїться: …») і поправки місцевості/роду.
	short = short.replace("★ б'є задум ворога", "[color=#2f6b1f]б'є задум ворога[/color]").replace("✘ програє задуму ворога", "[color=#a8321b]програє задуму ворога[/color]")
	var text := "[b]%s[/b]%s" % [game.fill(str(opt.get("text", ""))), mark]
	if short != "":
		text += "\n[font_size=15]%s[/font_size]" % short
	var why := game.option_block_reason(ev, i)
	if why != "":
		text += "\n[font_size=15][color=#8b1a10]%s[/color][/font_size]" % why
	var variation := &"LetterAnswer"
	if opt.has("order") or str(ev.get("id", "")) == "battle_report":
		variation = &"SecondaryButton"
	var b := UiUtil.rich_button(text, variation, 18)
	b.custom_minimum_size = Vector2(0, 64)
	b.set_meta("sfx", "seal_stamp")
	b.disabled = why != ""
	b.tooltip_text = why
	b.pressed.connect(_on_order.bind(i, opt.has("tactic") or opt.has("incident_order")))
	return b


## Наказ: фішки сходяться, спалах, брязкіт — і лише тоді рушій рахує раунд.
func _on_order(i: int, clash: bool) -> void:
	if _busy:
		return
	_busy = true
	if not clash:
		option_chosen.emit(i)
		return
	Audio.play_sfx("clash")
	var tw := create_tween()
	tw.tween_method(_set_lunge, 0.0, 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float) -> void:
		_flash = v
		_field.queue_redraw(), 1.0, 0.0, 0.3)
	tw.tween_method(_set_lunge, 1.0, 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: option_chosen.emit(i))


func _set_lunge(v: float) -> void:
	_lunge = v
	if is_instance_valid(_field):
		_field.queue_redraw()


func _info_text(b: Dictionary) -> String:
	var g := _game
	var ours := g.our_strength(b)
	var enemy := float(b.get("enemy_value", 10))
	var side := str(b.get("enemy_side", ""))
	var ename := str((g.data.battles.get("enemy_names", {}) as Dictionary).get(side, "ворог"))
	var parts: PackedStringArray = []
	parts.append("[color=#9c2016][b]Наші: %d тис.[/b][/color] (мораль %d, вишкіл %d%s)  ·  [b]%s: ~%d тис.[/b]  ·  сили %.1f : 1" % [
		roundi(float(b.get("our_army", g.stat("army")))), roundi(g.stat("morale")), roundi(g.stat("training")),
		(", союзники %d тис." % roundi(float(b.get("ally", 0)))) if float(b.get("ally", 0)) > 0.5 else "",
		ename.substr(0, 1).to_upper() + ename.substr(1), roundi(enemy), ours / maxf(enemy, 0.1)])
	var intel: Array = b.get("intel", [])
	var tn: PackedStringArray = []
	for id: String in intel:
		tn.append("«%s»" % g._tactic(id).get("name", id))
	if not tn.is_empty():
		parts.append("[i]Розвідка: ворог готує %s.[/i]" % " або ".join(tn) if tn.size() > 1 else "[i]Розвідка: ворог готує %s.[/i]" % tn[0])
	var hist: Array = b.get("history", [])
	if not hist.is_empty():
		parts.append(str((hist[-1] as Dictionary).get("text", "")))
	var inc: Dictionary = b.get("incident", {})
	if not inc.is_empty():
		parts.append("[b]Несподіванка — %s.[/b] %s" % [str(inc.get("title", "")).to_lower(), inc.get("text", "")])
	return "\n".join(parts)


func _report_text(ev: Dictionary) -> String:
	var lb := _game.last_battle
	var key := str(lb.get("key", ""))
	var name := str((_game.data.battles.get("outcome_names", {}) as Dictionary).get(key, key))
	var good := key in ["rout", "win"]
	var col := "#2f6b1f" if good else ("#6b5233" if key in ["draw", "retreat"] else "#a8321b")
	var eff := _game.describe_option((ev.get("options", [{}]) as Array)[0])
	return "[font_size=24][color=%s][b]%s[/b][/color][/font_size]   Втрати: наші %.1f тис., ворожі %.1f тис.%s" % [
		col, name.substr(0, 1).to_upper() + name.substr(1), float(lb.get("losses", 0)), float(lb.get("enemy_losses", 0)),
		("\n" + UiUtil.iconize(eff, 20)) if eff != "" else ""]


## Фішки: піхота, кіннота, гармати за складом військ; кількість — за силою (2–9 на бік).
func _build_tokens(b: Dictionary, report: bool) -> void:
	_tokens.clear()
	var g := _game
	var side := str(b.get("enemy_side", _last_side))
	if not report:
		_last_side = side
	var ours_n := 0
	var enemy_n := 0
	var ours_cav := 0.0
	var ours_guns := 0.0
	var enemy_cav := 0.2
	var enemy_guns := 4.0
	if report:
		ours_n = 5
		enemy_n = 5
		var k := str(g.last_battle.get("key", ""))
		if k in ["rout", "win"]:
			enemy_n = 2
		elif k in ["loss", "crushed"]:
			ours_n = 2
	else:
		ours_n = clampi(roundi(g.our_strength(b) / 4.0), 2, 9)
		enemy_n = clampi(roundi(float(b.get("enemy_value", 10)) / 4.0), 2, 9)
		var ao := Campaign.arms_of(g, "ours")
		ours_cav = float(ao["cavalry"])
		ours_guns = float(ao["cannons"])
		var ae := Campaign.arms_of(g, side)
		enemy_cav = float(ae["cavalry"])
		enemy_guns = float(ae["cannons"])
	_add_side("ours", ours_n, ours_cav, ours_guns, OURS)
	_add_side("enemy", enemy_n, enemy_cav, enemy_guns, ENEMY_COLORS.get(side, Color("3a3a3a")))


func _add_side(side: String, n: int, cav: float, guns: float, color: Color) -> void:
	var n_gun := mini(2, ceili(guns / 6.0)) if guns > 0.5 else 0
	var n_cav := clampi(roundi(n * cav), 0, n - 1)
	var n_inf := maxi(1, n - n_cav)
	var kinds: Array = []
	for i in n_gun:
		kinds.append("gun")
	for i in n_inf:
		kinds.append("inf")
	for i in n_cav:
		kinds.append("cav")
	for i in kinds.size():
		# Шикування: гармати позаду, піхота в центрі, кіннота на крилах — сітка 3 ряди.
		var col := i / 3
		var row := i % 3
		_tokens.append({"kind": kinds[i], "side": side, "col": col, "row": row, "color": color})


func _draw_field(c: Control, b: Dictionary) -> void:
	var sz := c.size
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.93, 0.87, 0.72))
	var terrain := str(b.get("terrain", "field"))
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = hash(str(b.get("title", "")))
	var ink := Color(0.35, 0.24, 0.12, 0.55)
	# Пагорби обрію й трава штрихами — як на гравюрі.
	var hz := sz.y * 0.28
	var pts := PackedVector2Array()
	for i in 21:
		var x := sz.x * i / 20.0
		pts.append(Vector2(x, hz + sin(i * 0.9) * 6.0 + seed_rng.randf_range(-3, 3)))
	c.draw_polyline(pts, ink, 1.5)
	for i in 70:
		var p := Vector2(seed_rng.randf_range(0, sz.x), seed_rng.randf_range(hz + 8, sz.y - 6))
		c.draw_line(p, p + Vector2(-2, -6), ink, 1.0)
		c.draw_line(p, p + Vector2(2, -6), ink, 1.0)
	match terrain:
		"forest":
			for i in 26:
				var p := Vector2(seed_rng.randf_range(0, sz.x), seed_rng.randf_range(hz - 10, hz + 30))
				if absf(p.x - sz.x / 2.0) < 120:
					continue
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -22), p + Vector2(10, 0), p + Vector2(-10, 0)]), Color(0.33, 0.4, 0.22, 0.85))
				c.draw_line(p, p + Vector2(0, 6), ink, 2.0)
		"river":
			var rp := PackedVector2Array()
			for i in 13:
				var y := sz.y * i / 12.0
				rp.append(Vector2(sz.x / 2.0 + sin(i * 0.8) * 18.0, y))
			c.draw_polyline(rp, Color(0.25, 0.4, 0.55, 0.55), 26.0)
			c.draw_polyline(rp, Color(0.18, 0.3, 0.45, 0.8), 2.0)
		"fortress":
			var wx := sz.x * 0.12
			c.draw_rect(Rect2(wx - 10, hz - 4, 20, sz.y - hz), Color(0.55, 0.45, 0.32))
			for k in 4:
				var ty := hz + k * (sz.y - hz) / 4.0
				c.draw_rect(Rect2(wx - 16, ty, 32, 20), Color(0.48, 0.38, 0.26))
				c.draw_rect(Rect2(wx - 16, ty, 32, 20), ink, false, 1.5)
		"steppe":
			for i in 5:
				var p := Vector2(seed_rng.randf_range(0, sz.x), hz - 4)
				c.draw_circle(p + Vector2(0, -6), 6.0, Color(0.6, 0.5, 0.32, 0.6))  # кургани
	# Фішки.
	var mid := sz.x / 2.0
	var push := clampf(_line_shown / 100.0, -1.0, 1.0) * sz.x * 0.08
	var step := Vector2(58, (sz.y - hz) / 3.4)
	for t: Dictionary in _tokens:
		var ours := str(t["side"]) == "ours"
		var dir := 1.0 if ours else -1.0
		var front := mid - dir * 90.0 + push
		var x := front - dir * int(t["col"]) * step.x
		x += dir * _lunge * 70.0
		var y := hz + 22.0 + int(t["row"]) * step.y + (int(t["col"]) % 2) * 10.0
		_draw_token(c, Vector2(x, y), t, ours)
	if _flash > 0.0:
		var fc := Vector2(mid + push, hz + (sz.y - hz) / 2.0)
		for k in 9:
			var a := k * TAU / 9.0
			c.draw_circle(fc + Vector2(cos(a), sin(a)) * 40.0 * (1.2 - _flash), 18.0 * _flash, Color(0.95, 0.9, 0.8, 0.7 * _flash))
		c.draw_circle(fc, 30.0 * _flash, Color(1.0, 0.85, 0.5, 0.5 * _flash))
	c.draw_rect(Rect2(Vector2.ZERO, sz), INK, false, 2.0)


func _draw_token(c: Control, p: Vector2, t: Dictionary, ours: bool) -> void:
	var col: Color = t["color"]
	var r := 21.0
	c.draw_circle(p + Vector2(2, 3), r, Color(0.1, 0.05, 0.02, 0.35))
	c.draw_circle(p, r, col)
	c.draw_arc(p, r - 3.0, 0, TAU, 32, Color("e8c46b") if ours else Color(0.9, 0.85, 0.75, 0.8), 2.0)
	var tex: Texture2D = ICONS[str(t["kind"])]
	var s := 28.0
	var rect := Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s))
	if not ours:
		# Ворожі фішки дивляться вліво.
		c.draw_set_transform(p, 0.0, Vector2(-1, 1))
		c.draw_texture_rect(tex, Rect2(-Vector2(s, s) / 2.0, Vector2(s, s)), false)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		c.draw_texture_rect(tex, rect, false)


## Канат: лівий кінець наш, правий ворожий; вузол — нинішня лінія бою.
func _draw_rope(c: Control) -> void:
	var w := c.size.x
	var y := c.size.y - 12.0
	var x0 := 120.0
	var x1 := w - 120.0
	var font := FONT_LETTER
	c.draw_string(font, Vector2(0, y + 6), "Наші", HORIZONTAL_ALIGNMENT_LEFT, 110, 18, OURS)
	c.draw_string(font, Vector2(x1 + 10, y + 6), "Ворог", HORIZONTAL_ALIGNMENT_LEFT, 110, 18, INK)
	c.draw_line(Vector2(x0, y), Vector2(x1, y), Color(0.45, 0.32, 0.16), 6.0)
	var i := x0
	while i < x1:
		c.draw_line(Vector2(i, y - 3), Vector2(i + 6, y + 3), Color(0.3, 0.2, 0.1), 1.5)
		i += 9.0
	var mid := (x0 + x1) / 2.0
	c.draw_line(Vector2(mid, y - 12), Vector2(mid, y + 12), INK, 2.0)
	var kx := lerpf(x0, x1, (clampf(_line_shown, -100.0, 100.0) + 100.0) / 200.0)
	kx = clampf(kx, x0, x1)
	var good := _line_shown >= 0.0
	c.draw_circle(Vector2(kx, y), 11.0, Color("4e7a3a") if good else Color("a8321b"))
	c.draw_arc(Vector2(kx, y), 11.0, 0, TAU, 24, Color("e8c46b"), 2.0)
	var word := _game.battle_line_text(_line_shown).get_slice("— ", 1).trim_suffix(".") if _game != null else ""
	c.draw_string(font, Vector2(mid - 150, y - 16), "%+d · %s" % [roundi(_line_shown), word], HORIZONTAL_ALIGNMENT_CENTER, 300, 15, INK)
