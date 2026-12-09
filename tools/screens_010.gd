extends SceneTree
## Знімки 0.10: меню й налаштування (звук), HUD з іконками, кнопки-картуші, підказка недоступної дії.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --script res://tools/screens_010.gd -- <тека>
var out_dir := "user://screenshots"
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()
func _run() -> void:
	var session: Node = root.get_node("Session")
	change_scene_to_file("res://scenes/main_menu.tscn")
	await process_frame
	await _shot("01-menu")
	current_scene.show_settings()
	await _shot("01b-settings")
	session.character_id = "vyhovsky"
	session.capital_id = "chyhyryn"
	var game := RuinaGame.new(session.data)
	game.start("vyhovsky", "chyhyryn", 7)
	session.game = game
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	await process_frame
	var screen := current_scene
	await _shot("04-start-letter")
	screen._letter_hidden = true
	screen._refresh()
	await _shot("05-map-events")
	var tabs: TabContainer = screen.tabs
	tabs.current_tab = 1
	await _shot("07-internal-events")
	for b in tabs.get_current_tab_control().find_children("*", "Button", true, false):
		if b.disabled and b.is_visible_in_tree():
			if b.tooltip_text == "":
				b.tooltip_text = "Спершу дайте відповідь на листи сезону."
			root.get_node("UiFeel").show_hint(b, b.tooltip_text)
			break
	await _shot("08-hint")
	while game.phase() == "events":
		var ev := game.current_event()
		if game.option_available(ev, 0): game.choose_option(0)
		else: game.event_queue.pop_front()
	screen._refresh()
	tabs.current_tab = 0
	await _shot("05b-map-orders")
	for i in [1, 2, 4, 5]:
		tabs.current_tab = i
		await _shot("07-tab-%d" % i)
	# підказка недоступної кнопки
	tabs.current_tab = 2
	await process_frame
	var dis: Button = null
	for b in tabs.get_current_tab_control().find_children("*", "Button", true, false):
		if b.disabled and b.tooltip_text != "" and b.is_visible_in_tree():
			dis = b
			break
	if dis != null:
		root.get_node("UiFeel").show_hint(dis, dis.tooltip_text)
		await _shot("08-hint")
	quit()
func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)
