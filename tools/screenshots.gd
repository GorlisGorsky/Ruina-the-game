extends SceneTree
## Знімки екранів гри для перегляду дизайну (потрібен дисплей, не --headless):
##   godot --path . --script res://tools/screenshots.gd -- <тека>
## У Linux без екрана: xvfb-run -s "-screen 0 1280x720x24" godot ...

var out_dir := "user://screenshots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	var session: Node = root.get_node("Session")
	session.character_id = "vyhovsky"
	await _open("res://scenes/character_select.tscn", "01-vybir-personazha")
	await _open("res://scenes/capital_select.tscn", "02-vybir-stolytsi")
	session.capital_id = "chyhyryn"
	await _open("res://scenes/capital_select.tscn", "03-stolytsia-obrana")

	var game := RuinaGame.new(session.data)
	game.start("vyhovsky", "chyhyryn", 7)
	session.game = game
	await _open("res://scenes/game.tscn", "04-lyst-podii")
	# Згорнути лист і глянути на карту.
	var screen := current_scene
	screen._letter_hidden = true
	screen._refresh_letter(game.phase())
	screen._on_regiment_pressed("poltava")
	await _shot("05-karta-lysty")
	screen.map_view.zoom_at(screen.map_view.size * Vector2(0.55, 0.62), 2.0)
	await _shot("05b-karta-nablyzhena")
	screen.map_view.reset_view()
	screen._letter_hidden = false
	screen._refresh_letter(game.phase())
	while game.phase() == "events":
		game.choose_option(0)
	await _shot("06-karta-zvit")
	screen.year_scroll.scroll_vertical = 400
	await _shot("06b-prognoz")
	screen._on_menu()
	await _shot("06c-menu")
	screen._on_menu()
	screen._toggle_info_panel()
	await _shot("06d-rozklad")
	screen._toggle_info_panel()
	screen.tabs.current_tab = 4
	var mv := InputEventMouseMotion.new()
	var c: Vector2 = screen.resources_label.get_global_rect().get_center()
	mv.position = c
	mv.global_position = c
	root.push_input(mv)
	for i in 90:
		await process_frame
	await _shot("06e-ekonomika")
	screen.tabs.current_tab = 0
	screen.year_scroll.scroll_vertical = 0
	screen.tabs.current_tab = 1
	await _shot("07a-vnutrishnia")
	screen.tabs.current_tab = 2
	await _shot("07-zovnishnia")
	screen._on_power_pressed("poland")
	await _shot("07b-korona")
	screen._on_power_pressed("crimea")
	await _shot("07c-krym")
	var sc: ScrollContainer = screen.action_boxes["foreign"].get_parent()
	sc.scroll_vertical = 600
	await _shot("07d-krym-dii")
	# Війна: мета, бій у кілька раундів, мир за вимогами.
	sc.scroll_vertical = 0
	game.power_points += 3
	game.do_action("declare_war", "crimea")
	screen.tabs.current_tab = 0
	screen._refresh()
	await _shot("12a-meta-viiny")
	game.choose_option(1)
	game.event_queue.clear()
	var bw := game._war_offensive_battle("crimea")
	game.event_queue.push_front(game.battle_event(bw, "Набіг орди"))
	screen._refresh()
	await _shot("12b-bii-raund-1")
	game.choose_option(0)
	screen._refresh()
	if game.current_event().get("id", "") == "battle":
		await _shot("12c-bii-raund-2")
		game.choose_option(0)
		screen._refresh()
	while game.phase() == "events" and game.current_event().get("id", "") == "battle":
		game.choose_option(0)
	screen._refresh()
	await _shot("12d-zvit-boiu")
	game.event_queue.clear()
	game.war_score["crimea"] = 60
	game.event_queue.push_front(game.peace_terms_event("crimea", "offer"))
	screen._refresh()
	await _shot("12e-umovy-myru")
	game.event_queue.clear()
	screen._refresh()
	screen.tabs.current_tab = 2
	screen._on_power_pressed("crimea")
	await _shot("12f-krym-viina")
	# 0.6 «Два береги»: шкала «чий полк» на карті, суперник і шляхи до унії.
	game.event_queue.clear()
	game._make_peace("crimea", true, "white")
	game.event_queue.clear()
	game._apply_split(40)
	game.regiments["poltava"]["loyalty"] = 32
	game.regiments["kaniv"]["loyalty"] = 30
	for i in 3:
		game._rival_season()
	game.power_points = 4
	game.stats["money"] = 40.0
	screen.tabs.current_tab = 0
	screen._on_regiment_pressed("poltava")
	screen._refresh()
	await _shot("13a-dva-berehy-karta")
	screen.map_view.zoom_at(screen.map_view.size * Vector2(0.6, 0.45), 2.0)
	await _shot("13b-karta-shkala-zblyzka")
	screen.map_view.reset_view()
	var sc2: ScrollContainer = screen.action_boxes["foreign"].get_parent()
	screen.tabs.current_tab = 2
	screen._on_power_pressed("other_bank")
	await _shot("13d-inshyi-bereh")
	sc2.scroll_vertical = 500
	await _shot("13e-shliakhy-unii")
	sc2.scroll_vertical = 0
	screen._on_power_pressed("hetmanate")
	screen.tabs.current_tab = 5
	await _shot("08-litopys")
	# Кілька років уперед — до наступних листів.
	screen.tabs.current_tab = 0
	for i in 3:
		game.end_year()
		if game.phase() == "events":
			break
	await _shot("09-lyst-%d" % game.year)
	# Ще кілька років — до графіка в «Літописі» і, якщо партія скінчиться, підсумку.
	for i in 40:
		if game.game_over:
			break
		var guard := 0
		while game.phase() == "events" and guard < 30:
			guard += 1
			var ev := game.current_event()
			var picked := false
			for k in (ev.get("options", []) as Array).size():
				if game.option_available(ev, k):
					game.choose_option(k)
					picked = true
					break
			if not picked:
				game.event_queue.pop_front()
		if game.game_over:
			break
		game.end_year()
	screen.tabs.current_tab = 5
	await _shot("10-litopys-grafik")
	screen.tabs.current_tab = 0
	screen._letter_hidden = true
	screen._refresh_letter(game.phase())
	await _shot("11-pidsumok")
	quit()


func _open(path: String, name: String) -> void:
	change_scene_to_file(path)
	await process_frame
	await process_frame
	await _shot(name)


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("знімок: ", name)
