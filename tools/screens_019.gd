extends SceneTree
## Знімки 0.19: фінал — титул, літопис і бал (перемога з метою; розкол до кінця; поразка).
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_019.gd -- <тека>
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
	game.start("doroshenko", "chyhyryn", 11)
	session.game = game
	game.event_queue.clear()
	TwoBanks.apply_split(game, "scales")
	game.event_queue.clear()
	game.year = 1666
	TwoBanks.reunite(game, "council")
	game.event_queue.clear()
	GreatGoal.choose(game, "independent")
	game.great_goal["step"] = 4
	game.great_goal["done"] = true
	game.great_goal["done_year"] = 1679
	game.year = 1687
	game.turn = 31
	game.stats["seams"] = 82.0
	game.stats["dependency"] = 5.0
	game._finish()
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	screen._refresh()
	await _shot("01-final-peremoha", 30)
	for sc: Node in screen.find_children("*", "ScrollContainer", true, false):
		if (sc as ScrollContainer).is_visible_in_tree():
			(sc as ScrollContainer).scroll_vertical = 420
	await _shot("02-litopys", 10)
	quit()
func _shot(name: String, frames: int = 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
