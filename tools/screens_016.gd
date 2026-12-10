extends SceneTree
## Знімки 0.16: вкладка «Розкол» (війна за булаву й терези), «Посольства» з терезами.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_016.gd -- <тека>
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
	session.game = game
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	game.event_queue.push_front(TwoBanks.split_event(game))
	current_scene._refresh()
	await _shot("00-lyst-rozkolu", 30)
	game.event_queue.clear()
	TwoBanks.apply_split(game, "war")
	# Кілька сезонів війни: перемоги рухають терези й рахунок.
	for i in 9:
		game.event_queue.clear()
		if i % 2 == 0:
			game.add_stat("other_bank", TwoBanks.battle_scales(game, "win"))
			game.add_war_score("other_bank", 12)
		game.end_turn()
	game.event_queue.clear()
	var screen := current_scene
	screen._refresh()
	screen._on_seal_tab(0)
	await _shot("00b-karta-rozkol", 30)
	screen._on_seal_tab(7)
	await _shot("01-rozkol-viina", 30)
	var scroll: ScrollContainer = screen._split_info.get_parent()
	scroll.scroll_vertical = 700
	await _shot("02-rozkol-viina-nyz", 10)
	scroll.scroll_vertical = 5000
	await _shot("03-rozkol-hrafik", 10)
	screen._on_seal_tab(3)
	await _shot("04-posolstva-terezy", 20)
	# Мир: шлях «Терези».
	game._make_peace("other_bank", true, "white")
	TwoBanks.after_peace(game)
	game.power_points = 3
	screen._refresh()
	screen._on_seal_tab(7)
	scroll.scroll_vertical = 0
	await _shot("05-rozkol-myr", 20)
	TwoBanks.reunite(game, "council")
	screen._refresh()
	await _shot("06-lyst-vozziednannia", 30)
	game.choose_option(0)
	screen._refresh()
	screen._on_seal_tab(7)
	await _shot("07-vozziednano-vkladka", 20)
	quit()
func _shot(name: String, frames: int = 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
