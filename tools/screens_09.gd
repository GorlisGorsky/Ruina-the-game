extends SceneTree
## Знімки 0.9: вибір столиці, вікно гетьмана, сезонний лист, несподіванка в бою.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_09.gd -- <тека>

var out_dir := "user://screenshots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	var session: Node = root.get_node("Session")
	session.character_id = "bohun"
	session.capital_id = "vinnytsia"
	change_scene_to_file("res://scenes/capital_select.tscn")
	await process_frame
	await process_frame
	await _shot("17a-stolytsia-bonus")
	var game := RuinaGame.new(session.data)
	game.start("bohun", "vinnytsia", 21)
	session.game = game
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	screen._show_hetman_panel()
	await _shot("17b-vikno-hetmana")
	screen._show_hetman_panel()
	# Сезонний лист із пулу.
	game.event_queue.clear()
	game.event_queue.append(session.data.event("winter_vodokhreshche"))
	screen._letter_hidden = false
	screen._refresh()
	await _shot("17c-sezonnyi-lyst")
	# Бій із несподіванкою.
	game.event_queue.clear()
	var inc: Dictionary = session.data.battles["incidents"]
	inc["chance_start"] = 1.0
	var keep: Array = inc["list"]
	inc["list"] = keep.filter(func(x: Dictionary) -> bool: return x["id"] == "defector")
	var ev := game.battle_event({"enemy": 14, "enemy_side": "poland", "win": {"glory": 3}, "loss": {"unity": -3}}, "під Монастирищем")
	inc["list"] = keep
	game.event_queue.append(ev)
	screen._refresh()
	await _shot("17d-bii-nespodivanka")
	quit()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("Знімок: %s/%s.png" % [out_dir, name])
