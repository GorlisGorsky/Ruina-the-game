extends SceneTree
## Знімки 0.18: вибір великої мети, картка мети на вкладці «Єдність», лист кроку, лист досягнення.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_018.gd -- <тека>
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
	game.event_queue.pop_front()
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	screen._refresh()
	await _shot("01-vybir-mety", 30)
	for sc: Node in screen.find_children("*", "ScrollContainer", true, false):
		if (sc as ScrollContainer).is_visible_in_tree():
			(sc as ScrollContainer).scroll_vertical = 2000
	await _shot("01b-vybir-mety-cili", 10)
	game.event_queue.clear()
	GreatGoal.choose(game, "black_sea")
	game.stats["sich"] = 90.0
	game.stats["cossacks"] = 80.0
	GreatGoal.season_tick(game)
	await _shot_letter(screen, game, "03-lyst-kroku")
	game.event_queue.clear()
	game.tally["battle_vs_crimea_win"] = 1
	game.power_points = 3
	game.stats["money"] = 30.0
	screen._refresh()
	screen._on_seal_tab(7)
	await _shot("02-karta-mety", 30)
	game.great_goal["step"] = 3
	game.set_flag("goal_ochakiv")
	GreatGoal.season_tick(game)
	await _shot_letter(screen, game, "04-metu-dosiahnuto")
	quit()
func _shot_letter(screen: Node, game: RuinaGame, name: String) -> void:
	var ev: Dictionary = game.event_queue[game.event_queue.size() - 1] if name.begins_with("03") else game.event_queue[0]
	game.event_queue.clear()
	game.event_queue.push_front(ev)
	screen._refresh()
	await _shot(name, 30)
	game.event_queue.clear()
func _shot(name: String, frames: int = 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
