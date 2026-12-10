extends SceneTree
## Знімки 0.17: вкладка «Єдність» (шви, претендент, тривога), похід претендента, змова про поділ.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_017.gd -- <тека>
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
	game.start("bohun", "vinnytsia", 11)
	session.game = game
	game.event_queue.clear()
	TwoBanks.apply_split(game, "war")
	for i in 6:
		game.event_queue.clear()
		game.end_turn()
	game.event_queue.clear()
	game._make_peace("other_bank", true, "reunite")
	TwoBanks.reunite(game, "force")
	game.event_queue.clear()
	for i in 5:
		game.event_queue.clear()
		game.end_turn()
	game.event_queue.clear()
	game.power_points = 3
	game.stats["money"] = 30.0
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	screen._refresh()
	screen._on_seal_tab(7)
	await _shot("01-iednist", 30)
	var scroll: ScrollContainer = screen._split_info.get_parent()
	scroll.scroll_vertical = 600
	await _shot("02-iednist-tryvoha", 10)
	game.event_queue.push_front(Union._invasion_event(game))
	screen._refresh()
	await _shot("03-pokhid-pretendenta", 30)
	game.event_queue.clear()
	game.alarm = {"moscow": 72.0, "poland": 66.0, "ottomans": 30.0}
	game.event_queue.push_front(Union._pact_event(game, Union.pact_powers(game)))
	screen._refresh()
	await _shot("04-zmova-podil", 30)
	game.event_queue.clear()
	game.event_queue.push_front(Union._demand_event(game, "moscow"))
	screen._refresh()
	await _shot("05-vymoha-posliv", 30)
	game.event_queue.clear()
	var l := Union._seams_letter(game)
	game.event_queue.push_front(l)
	screen._refresh()
	await _shot("06-lyst-shvy", 30)
	quit()
func _shot(name: String, frames: int = 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
