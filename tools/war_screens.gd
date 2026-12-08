extends SceneTree
## Знімки війни 0.8: армії на карті, облога, загін, бій.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/war_screens.gd -- <тека>

var out_dir := "user://screenshots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _answer_all(game: RuinaGame) -> void:
	var guard := 0
	while game.phase() == "events" and guard < 40:
		guard += 1
		var ev := game.current_event()
		if str(ev.get("id", "")) in ["siege", "battle"]:
			return
		game.choose_option(0) if game.option_available(ev, 0) else game.event_queue.pop_front()


func _run() -> void:
	var session: Node = root.get_node("Session")
	var game := RuinaGame.new(session.data)
	game.start("vyhovsky", "chyhyryn", 11)
	session.game = game
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	_answer_all(game)
	game.stats["poland"] = 5.0
	game.set_flag("war_poland")
	game.war_goal["poland"] = "defend"
	game.event_queue.clear()
	screen._letter_hidden = true
	screen._refresh()
	screen._on_regiment_pressed(str(game.armies[0]["target"]))
	await _shot("16a-armiia-bilia-kordonu")
	Campaign.split_off(game, 0.33)
	screen._on_regiment_pressed(game.hetman_at)
	await _shot("16b-zahin")
	# Кілька сезонів: гетьман лишається, ворог іде й облягає.
	for i in 3:
		_answer_all(game)
		if game.phase() == "events":
			break
		game.end_turn()
		_answer_all(game)
		if game.phase() == "events":
			break
	screen._letter_hidden = false
	screen._refresh()
	await _shot("16c-lyst-oblohy")
	screen._letter_hidden = true
	screen._refresh_letter(game.phase())
	var spot := ""
	for a: Dictionary in game.armies:
		spot = str(a.get("at", ""))
	if spot != "":
		screen._on_regiment_pressed(spot)
	await _shot("16d-karta-obloha")
	while game.phase() == "events":
		game.choose_option(0)
	if spot != "":
		Campaign.order_move(game, "hetman", spot)
		screen._on_regiment_pressed(spot)
	await _shot("16e-nakaz-hetmanu")
	game.end_turn()
	screen._letter_hidden = false
	screen._refresh()
	await _shot("16f-bii")
	quit()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("знімок: ", name)
