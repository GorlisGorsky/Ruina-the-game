extends SceneTree
## Перевірка прокрутки пальцем по кнопках (потрібен дисплей: xvfb-run).
##   godot --path . --script res://tools/touch_test.gd

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(e)


func _motion(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)


func _run() -> void:
	var session: Node = root.get_node("Session")
	var game := RuinaGame.new(session.data)
	game.start("vyhovsky", "chyhyryn", 7)
	session.game = game
	game.power_points = 4  # з сезонами на перший хід лише 1 ОВ, а тесту треба кілька доступних кнопок
	while game.phase() == "events":
		var ev := game.current_event()
		var idx := 0
		for i in (ev["options"] as Array).size():
			if game.option_available(ev, i):
				idx = i
				break
		game.choose_option(idx)
	change_scene_to_file("res://scenes/game.tscn")
	await _frames(5)
	var screen := current_scene
	screen.tabs.current_tab = 1
	await _frames(5)
	var box: VBoxContainer = screen.action_boxes["internal"]
	var scroll := box.get_parent() as ScrollContainer
	var button: Button = null
	for b in box.find_children("*", "Button", true, false):
		var r := (b as Button).get_global_rect()
		if not (b as Button).disabled and r.position.y > scroll.get_global_rect().position.y + 200 and r.end.y < scroll.get_global_rect().end.y:
			button = b
			break
	_check(button != null, "є доступна кнопка в списку")
	if button == null:
		quit(1)
		return
	var pp: int = game.power_points
	var start := button.get_global_rect().get_center()
	_mouse(start, true)
	await _frames()
	for i in 1:
		pass
	var pos := start
	for i in 10:
		pos += Vector2(0, -15)
		_motion(pos, Vector2(0, -15))
		await _frames(1)
	_check(scroll.scroll_vertical > 50, "список прокрутився на %d" % scroll.scroll_vertical)
	_mouse(pos, false)
	await _frames()
	_check(game.power_points == pp, "кнопка не спрацювала після гортання")
	# Звичайний дотик — кнопка спрацьовує.
	await _frames(30)
	var b2: Button = null
	for b in box.find_children("*", "Button", true, false):
		var r := (b as Button).get_global_rect()
		if not (b as Button).disabled and scroll.get_global_rect().encloses(r):
			b2 = b
			break
	var c := b2.get_global_rect().get_center()
	_motion(c, Vector2.ZERO)
	_mouse(c, true)
	await _frames()
	_mouse(c, false)
	await _frames()
	_check(game.power_points < pp, "звичайний дотик спрацював (ОВ %d → %d)" % [pp, game.power_points])
	print("fails: %d" % fails)
	quit(1 if fails > 0 else 0)
