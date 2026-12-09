extends SceneTree
## Знімки 0.9.1: головне меню, завантаження, налаштування, вступ.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_091.gd -- <тека>

var out_dir := "user://screenshots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await process_frame
	await process_frame
	await _shot("18a-holovne-menyu")
	current_scene.show_load()
	await _shot("18b-zavantazhyty")
	current_scene.show_settings()
	await _shot("18c-nalashtuvannia")
	change_scene_to_file("res://scenes/intro.tscn")
	await process_frame
	await process_frame
	await _shot("18d-vstup-1")
	current_scene._advance()
	current_scene._advance()
	current_scene._advance()
	await _shot("18e-vstup-ostannia")
	quit(0)


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("Знімок: %s/%s.png" % [out_dir, name])
