extends SceneTree
## Знімки 0.11: шухляда листів, язичок, звіт, картка полку, аркуш розділу, печатки знизу.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_011.gd -- <тека>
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
	session.capital_id = "chyhyryn"
	var game := RuinaGame.new(session.data)
	game.start("vyhovsky", "chyhyryn", 7)
	session.game = game
	session.settings["tutorial"] = true
	session.settings["tutorial_seen"] = []
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	for k in 3:
		await _shot("00-coach-letters-%d" % k)
		if screen._coach != null: screen._coach._advance()
	await _shot("01-letter-drawer")
	for sc in screen._letter.find_children("*", "ScrollContainer", true, false):
		sc.scroll_vertical = 10000
	await _shot("01b-letter-answers")
	screen._letter.closed.emit()
	await _shot("02-letter-folded")
	screen._on_regiment_pressed("kyiv")
	await _shot("03-card-events")
	while game.phase() == "events":
		var ev := game.current_event()
		if game.option_available(ev, 0): game.choose_option(0)
		else: game.event_queue.pop_front()
	for k in 4:
		await _shot("00-coach-orders-%d" % k)
		if screen._coach != null: screen._coach._advance()
	await _shot("04-report")
	screen._toggle_info_panel()
	await _shot("04b-stats")
	screen._toggle_info_panel()
	screen._on_regiment_pressed("chyhyryn")
	await _shot("05-card-capital")
	screen._on_regiment_pressed("poltava")
	await _shot("06-card-poltava")
	screen.get_node("%CardMore").emit_signal("pressed")
	await _shot("07-card-more")
	for i in [1, 2, 3, 4, 5, 6]:
		screen.tabs.current_tab = i
		await _shot("08-tab-%d" % i)
	screen.tabs.current_tab = 0
	screen._on_end_year()
	await _shot("09-end-confirm")
	quit()
func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
