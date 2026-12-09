extends SceneTree
## Статистика війн для балансу 0.8: скільки війн, як довго, облоги, бої, взяті міста.
## godot --headless --path . --script res://tools/war_stats.gd -- [партій] [бот]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 40
	var bot := str(args[1]) if args.size() > 1 else "smart"
	var d := GameData.new()
	d.load_all()
	var sim: Object = load("res://tools/balance_sim.gd").new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var c := {"games": 0, "wars": 0, "war_seasons": 0, "sieges": 0, "fallen": 0, "battles": 0, "won": 0, "lost": 0, "peace": 0, "lost_games": 0, "weariness_max": 0.0}
	var caps := ["chyhyryn", "kyiv", "pereiaslav", "poltava"]
	for i in n:
		var ch: Dictionary = d.characters[i % d.characters.size()]
		var g := RuinaGame.new(d)
		g.start(ch["id"], caps[i % 4], 5000 + i)
		g.set_meta("want_path", "auto")
		var safety := 0
		var wmax := 0.0
		while not g.game_over and safety < 900:
			safety += 1
			if g.phase() == "events":
				sim._answer(g, bot, rng)
			else:
				sim._orders(g, bot, rng)
				if not g.active_wars().is_empty():
					c["war_seasons"] += 1
				wmax = maxf(wmax, g.war_weariness)
				g.end_turn()
		c["games"] += 1
		c["weariness_max"] += wmax
		if not g.victory and not g.result_title.begins_with("Державність"):
			c["lost_games"] += 1
		for line: String in g.chronicle:
			if line.contains("[b]Війна![/b]"):
				c["wars"] += 1
			if line.contains("[b]Облога![/b]"):
				c["sieges"] += 1
			if line.contains("[b]Окупація![/b]"):
				c["fallen"] += 1
			if line.contains("[b]Мир.[/b]"):
				c["peace"] += 1
			if line.begins_with("[b]Бій"):
				c["battles"] += 1
				if line.contains("перемога") or line.contains("розгром ворога"):
					c["won"] += 1
	print(c)
	print("на партію: війн %.1f, сезонів війни %.1f, облог %.1f, окупацій %.1f, боїв %.1f, мирів %.1f, макс. втома %.0f" % [
		float(c["wars"]) / n, float(c["war_seasons"]) / n, float(c["sieges"]) / n, float(c["fallen"]) / n, float(c["battles"]) / n, float(c["peace"]) / n, c["weariness_max"] / n])
	quit(0)
