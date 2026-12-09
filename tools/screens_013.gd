extends SceneTree
## Знімки 0.13: екран бою (раунди, анімація зіткнення, канат), звіт про бій.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_013.gd -- <тека>
var out_dir := "user://screenshots"
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()
func _run() -> void:
	var session: Node = root.get_node("Session")
	session.settings["tutorial"] = false
	var game := RuinaGame.new(session.data)
	game.start("vyhovsky", "chyhyryn", 7)
	session.game = game
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	game.event_queue.clear()
	game.power_points += 3
	game.do_action("declare_war", "crimea")
	game.choose_option(1)
	game.event_queue.clear()
	var bw := game._war_offensive_battle("crimea")
	game.event_queue.push_front(game.battle_event(bw, "Набіг орди"))
	screen._refresh()
	await _shot("01-bii-raund-1", 40)
	var view: Control = screen._letter
	view._on_order(0, true)
	await _shot("02-zitknennia", 12)
	for i in 40:
		await process_frame
	await _shot("03-bii-raund-2", 30)
	var n := 0
	while game.phase() == "events" and game.current_event().get("id", "") == "battle" and n < 5:
		game.choose_option(0)
		n += 1
	screen._refresh()
	await _shot("04-zvit-boiu", 40)
	screen._letter.emit_signal("option_chosen", 0)
	await _shot("05-hud-float", 25)
	quit()
func _shot(name: String, frames: int = 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
