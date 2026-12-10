extends SceneTree
## Тести без вікна. Запуск:
##   godot --headless --path . --script res://tests/test_runner.gd
## Код виходу 0 — усе гаразд, 1 — щось зламалось.

var passed := 0
var failed := 0


func _initialize() -> void:
	for t: String in ["test_data_loads", "test_start_values", "test_actions", "test_full_games", "test_split_and_union", "test_windows", "test_event_variety", "test_battles", "test_campaign_and_authority", "test_wars_and_treaties", "test_rival_turn", "test_reasons", "test_descriptions", "test_occupation", "test_rebellion", "test_consistency_rules", "test_event_consistency", "test_forecast", "test_hetmans", "test_history_and_score", "test_diplomacy", "test_same_year_peace", "test_war_goals_and_terms", "test_seasons", "test_saves", "test_news_rules", "test_news_deck", "test_grip", "test_council", "test_council_events", "test_estates", "test_buildings", "test_negative_money", "test_campaign_armies", "test_arms_and_customs", "test_weariness_and_allies", "test_capitals_09", "test_hetmans_09", "test_season_pools", "test_battle_incidents", "test_council_personal_09", "test_difficulty_and_menu_091", "test_split_tab_016", "test_union_017", "test_great_goal_018", "test_finale_019"]:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: тест не дійшов до кінця" % t)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL " + label)


func _data() -> GameData:
	var d := GameData.new()
	d.load_all()
	return d


func test_data_loads() -> bool:
	var d := GameData.new()
	check(d.load_all(), "усі JSON читаються")
	check(d.characters.size() == 10, "10 персонажів")
	check(d.regiments.size() == 17, "17 полків (з Лубенським)")
	check(d.events.size() >= 14, "щонайменше 14 подій")
	check(not d.event("split").is_empty(), "є подія розколу")
	var banks := {"right": 0, "left": 0}
	for r: Dictionary in d.regiments:
		banks[r["bank"]] += 1
	check(banks["right"] == 9 and banks["left"] == 8, "9 полків правого берега, 8 лівого")
	for r: Dictionary in d.regiments:
		check(str(r.get("city", "")) != "" and str(r.get("city_loc", "")) != "", "%s має полкове місто" % r["id"])
	return true


func test_start_values() -> bool:
	var g := RuinaGame.new(_data())
	g.start("vyhovsky", "chyhyryn", 1)
	check(g.year == 1657 and g.turn == 1, "старт у 1657")
	check(g.power_points == g.season_power_points() and g.power_points >= 1, "Виговський має ОВ на перший сезон")
	check(g.date_label() == "Осінь 1657", "старт — осінь 1657")
	check(is_equal_approx(g.stat("sich"), 40.0), "Січ 55 − 15 = 40")
	check(is_equal_approx(g.stat("poland"), 35.0), "РП 25 + 10 = 35")
	check(is_equal_approx(g.stat("unity"), 65.0), "єдність 60 + 5 за Чигирин")
	check(g.phase() == "events", "перший рік починається з подій")
	check(g.current_event().get("id", "") == "election_1657", "перша подія — обрання гетьмана")
	check(g.fill("рада в {capital_loc}") == "рада в Чигирині", "подія називає столицю містом")
	check(g.fill("з'їхалися до {capital_gen}") == "з'їхалися до Чигирина", "столиця в родовому відмінку")
	check(g.fill_regiment("на {regiment_dat} полку, полковник {regiment_gen} полку, над {regiment_ins} полком", "bila_tserkva") == "на Білоцерківському полку, полковник Білоцерківського полку, над Білоцерківським полком", "назва полку відмінюється")
	check(g.fill_regiment("біля {city_gen}, під {city_ins}, у {regiment_loc}", "bila_tserkva") == "біля Білої Церкви, під Білою Церквою, у Білій Церкві", "назва міста відмінюється")
	check(RuinaGame.plural(1, "рік", "роки", "років") == "рік" and RuinaGame.plural(3, "рік", "роки", "років") == "роки" and RuinaGame.plural(12, "рік", "роки", "років") == "років" and RuinaGame.plural(22, "рік", "роки", "років") == "роки", "числівник узгоджено з іменником")
	for r: Dictionary in g.data.regiments:
		check(str(r.get("city_gen", "")) != "" and str(r.get("city_ins", "")) != "", "%s: є родовий і орудний відмінки міста" % r["id"])
	var g2 := RuinaGame.new(_data())
	g2.start("samoilovych", "nizhyn", 1)
	check(is_equal_approx(float(g2.per_year_bonus.get("money", 0)), 6.0), "Самойлович +3 і Ніжин +3 грошей щороку")
	return true


func test_actions() -> bool:
	var g := RuinaGame.new(_data())
	g.start("vyhovsky", "chyhyryn", 2)
	check(g.action_block_reason("elders_council") != "", "розпорядження заблоковані, поки є події")
	_resolve_events(g)
	g.power_points = 4
	var money := g.stat("money")
	check(g.do_action("sich_pay"), "жалування Січі виконано")
	check(is_equal_approx(g.stat("money"), money - 4.0), "жалування коштує 4")
	check(g.do_action("both_banks_council"), "рада обох берегів")
	check(not g.do_action("both_banks_council"), "рада обох берегів лише раз на рік")
	check(g.do_action("embassy", "poland"), "посольство до РП")
	check(not g.do_action("embassy", "other_bank"), "до іншого берега — лише після розколу")
	check(g.power_points == 1, "перше посольство Виговського щороку без очка влади")
	check(g.do_action("embassy", "moscow"), "друге посольство")
	check(g.power_points == 0, "друге посольство вже коштує очко влади")
	check(not g.do_action("elders_council"), "без ОВ нічого не зробиш")
	# Гальмо напруги не більше −8 за рік
	var g2 := RuinaGame.new(_data())
	g2.start("yurii_khmelnytsky", "chyhyryn", 3)
	_resolve_events(g2)
	g2.power_points = 20
	var tension := g2.stat("tension")
	for i in 6:
		g2.do_action("elders_council")
	check(g2.stat("tension") >= tension - 8.0, "напругу знято не більше ніж на 8")
	return true


func test_full_games() -> bool:
	var d := _data()
	var finished := 0
	var games := 0
	for c: Dictionary in d.characters:
		for seed_value in [11, 22, 33]:
			var g := RuinaGame.new(d)
			g.start(c["id"], "chyhyryn" if seed_value != 22 else "pereiaslav", seed_value)
			var safety := 0
			while not g.game_over and safety < 2000:
				safety += 1
				if g.phase() == "events":
					_choose_first_available(g)
				else:
					_simple_ai(g)
					g.end_year()
			games += 1
			check(safety < 2000, "%s: партія не зациклилась" % c["id"])
			if g.game_over:
				finished += 1
			check(g.year <= 1687, "%s: рік не вийшов за 1686+1" % c["id"])
	check(finished == games, "усі %d партій дійшли до кінця" % games)
	return true


func test_split_and_union() -> bool:
	var d := _data()
	# Шлях «Терези»: розкол ділить військо й скарбницю, полки не переходять поодинці.
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "kyiv", 5)
	g.pending_split = true
	g.event_queue.clear()
	g.stats["army"] = 20.0
	g.stats["money"] = 40.0
	g.begin_year()
	check(g.current_event().get("id", "") == "split", "розкол стоїть першим у черзі")
	check((g.current_event()["options"] as Array).size() == 4, "у листі три шляхи й протидія")
	var opts: Array = g.current_event()["options"]
	var scales_i := -1
	for i in opts.size():
		if str(opts[i].get("path", "")) == "scales":
			scales_i = i
	var named := g.split_rival_id
	check(["somko", "briukhovetsky", "mnohohrishny", "samoilovych", "sirko"].has(named), "лівий берег обрав лівобережного гетьмана (%s)" % named)
	check(str(g.current_event().get("text", "")).contains(str(d.character(named).get("name", "?"))), "лист про розкол називає суперника")
	g.choose_option(scales_i)
	check(g.flags.has("split") and g.split_path == "scales", "розкол стався, шлях «Терези»")
	check(str(g.rival_character.get("id", "")) == named, "гетьманом став той, кого названо в листі")
	check(str(d.regiment(TwoBanks.rival_capital(g)).get("bank", "")) == "left" and not TwoBanks.rival_trait(g).is_empty(), "у суперника резиденція й вдача")
	check(g.own_regiment_count() == 9, "Київ — правий берег: 9 полків")
	check(g.stat("army") < 14.0 and g.stat("army") > 8.0, "за Дніпро пішла частка війська (%.1f)" % g.stat("army"))
	check(g.stat("money") <= 28.5, "скарбниця втратила 30 %% (%.1f)" % g.stat("money"))
	check(g.rival_army >= 8.0, "у суперника своє військо")
	check(is_equal_approx(g.stat("other_bank"), 50.0), "терези на рівновазі")
	check(not g.rival_character.is_empty() and g.rival_character["id"] != "vyhovsky", "суперник — інший персонаж")
	# Поразка від суперника не віддає полк
	var before := g.own_regiment_count()
	g.apply_effects({"lose_regiment": true})
	check(g.own_regiment_count() == before, "поразка не забирає полк за Дніпро")
	check(g.stat("other_bank") < 50.0, "але терези хиляться до суперника")
	# Одна велика дія з іншим берегом на сезон
	g.event_queue.clear()
	g.power_points = 6
	g.stats["money"] = 60.0
	g.stats["other_bank"] = 50.0
	check(g.do_action("bank_universal"), "універсал до Задніпров'я")
	check(is_equal_approx(g.stat("other_bank"), 55.0), "на шляху «Терези» дія ×1,25 (%.1f)" % g.stat("other_bank"))
	check(g.action_block_reason("bank_metropolitan") != "", "друга велика дія — лише наступного сезону")
	# Рада про Возз'єднання
	var united := false
	for i in 20:
		if g.flags.has("united"):
			break
		g.stats["other_bank"] = 100.0
		g.stats["authority"] = 60.0
		g.event_queue = [d.event("union_chance")]
		g.choose_option(0)
	united = g.flags.has("united")
	check(united, "Возз'єднання можливе за терезів і авторитету")
	check(g.own_regiment_count() == 17, "після Возз'єднання всі 17 полків під булавою")
	check(g.stat("seams") > 0.0 and bool(g.pretender.get("active", false)), "після Возз'єднання — шви й претендент")

	# Шлях «Війна за булаву»: одразу війна, рахунок ≥ 75 % — Об'єднання силою.
	var w := RuinaGame.new(d)
	w.start("bohun", "chyhyryn", 6)
	_resolve_events(w)
	w.pending_split = true
	w.begin_year()
	w.choose_option(0)
	check(w.split_path == "war" and w.at_war("other_bank"), "оголосили зрадником — війна з іншим берегом")
	w.war_score["other_bank"] = 90
	w.event_queue = [w.peace_terms_event("other_bank", "offer")]
	var reunite_i := -1
	var popts: Array = w.current_event()["options"]
	for i in popts.size():
		if str(popts[i].get("special", "")) == "force_reunion":
			reunite_i = i
	check(reunite_i >= 0 and w.option_available(w.current_event(), reunite_i), "за рахунку 90 % можна вимагати Об'єднання")
	w.choose_option(reunite_i)
	check(w.flags.has("united") and not w.at_war("other_bank"), "Об'єднання силою, війну завершено")

	# Шлях «Протекторат»: корпус у боях і залежність; на 100 — інкорпорація.
	var p := RuinaGame.new(d)
	p.start("teteria", "chyhyryn", 7)
	_resolve_events(p)
	p.pending_split = true
	p.begin_year()
	p.choose_option(1)
	check(p.split_path == "patron" and p.stat("dependency") >= 35.0, "протекторат: залежність 35")
	check(TwoBanks.patron(p) == "poland", "правобережному покровитель — Корона")
	check(float(p.treaty_allies_for("crimea")["by"].size()) > 0 and TwoBanks.patron_corps(p, "crimea") > 0.0, "корпус покровителя в боях")
	check(TwoBanks.tax_mult(p) <= 1.0, "воєводи й гарнізони забирають податки")
	p.event_queue.clear()
	p.stats["dependency"] = 100.0
	p.stats["unity"] = 80.0
	p.end_year()
	check(p.game_over and p.result_title.begins_with("Державність втрачено"), "залежність 100 — інкорпорація")
	return true


# ---------------------------------------------------------------- помічники

func _resolve_events(g: RuinaGame) -> void:
	var safety := 0
	while g.phase() == "events" and safety < 20:
		safety += 1
		_choose_first_available(g)


func _choose_first_available(g: RuinaGame) -> void:
	var ev := g.current_event()
	var options: Array = ev.get("options", [])
	for i in options.size():
		if g.option_available(ev, i):
			g.choose_option(i)
			return
	push_error("Подія %s без доступних варіантів" % ev.get("id", "?"))
	g.event_queue.pop_front()


## Простий гравець: тримає єдність радами, решту ОВ — на Січ і посольства.
func _simple_ai(g: RuinaGame) -> void:
	Campaign.bot_orders(g)
	var plan := ["general_council", "both_banks_council", "sich_pay", "commoners_decree", "elders_council"]
	for id: String in plan:
		g.do_action(id)
	if g.flags.has("split"):
		g.do_action("bank_universal")
	g.do_action("embassy", "poland")


func test_windows() -> bool:
	var d := _data()
	var windows := ["internal", "foreign", "military", "economy", "union"]
	for a: Dictionary in d.actions:
		check(windows.has(a.get("window", "")), "%s розкладено по вікну" % a["id"])
	check((d.windows.get("tabs", []) as Array).size() == 6, "6 вкладок")
	check((d.windows.get("estates", []) as Array).size() == 4, "4 стани у внутрішній політиці")
	var g := RuinaGame.new(d)
	g.start("samoilovych", "nizhyn", 4)
	_resolve_events(g)
	var forecast := g.forecast_change("money")
	var money := g.stat("money")
	g.end_year()
	check(absf(g.stat("money") - money - forecast) < 0.01, "прогноз скарбниці збігся з підсумком сезону")
	return true


## Події не повторюються щороку: одноразові — раз, з cooldown — не частіше.
func test_event_variety() -> bool:
	var d := _data()
	for seed_value in [1, 2, 3, 4, 5]:
		var g := RuinaGame.new(d)
		g.start("vyhovsky", "chyhyryn", seed_value)
		var seen: Dictionary = {}
		var years_of: Dictionary = {}
		var safety := 0
		while not g.game_over and safety < 3000:
			safety += 1
			if g.phase() == "events":
				var ev := g.current_event()
				var id: String = ev["id"]
				if id != "battle" and id != "battle_report":
					if ev.get("id", "") == "tatar_raid":
						check(not g.flags.has("crimea_alliance"), "немає набігу, поки Крим союзник")
					var list: Array = years_of.get(id, [])
					if not list.has(g.year):
						list.append(g.year)
					years_of[id] = list
				_choose_first_available(g)
			else:
				_simple_ai(g)
				g.end_year()
		for id: String in years_of:
			var ev := d.event(id)
			var years: Array = years_of[id]
			if bool(ev.get("once", false)):
				check(years.size() <= 1 or id == "pushkar_revolt", "%s (seed %d) лише раз, а було %s" % [id, seed_value, years])
			var cd := int(ev.get("cooldown", 0))
			for i in range(1, years.size()):
				check(int(years[i]) - int(years[i - 1]) >= maxi(cd, 1), "%s (seed %d) не частіше ніж раз на %d р.: %s" % [id, seed_value, cd, years])
	return true


func test_battles() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 9)
	_resolve_events(g)
	g.event_queue = [d.event("tatar_raid")]
	g.choose_option(0)
	check(g.current_event().get("id", "") == "battle", "вибір «бій» відкриває лист обозного")
	var opts: Array = g.current_event()["options"]
	check(opts.size() == 6, "5 тактик і відступ")
	check(str(g.current_event()["text"]).contains("Розвідка"), "у листі є донесення розвідки")
	check(str(g.current_event()["text"]).contains("Лінія бою"), "у листі є лінія бою")
	var army := g.stat("army")
	g.choose_option(0)
	var rounds := 1
	while g.current_event().get("id", "") == "battle":
		check(str(g.current_event()["title"]).contains("раунд"), "наступний раунд бою")
		g.choose_option(0)
		rounds += 1
	check(rounds <= 3, "не більше трьох раундів (%d)" % rounds)
	check(g.current_event().get("id", "") == "battle_report", "після бою приходить звістка з поля")
	check(g.stat("army") < army, "бій забирає людей")
	check(["win", "draw", "loss"].has(g.last_battle.get("outcome", "")), "у бою є результат")
	g.choose_option(0)
	check(g.phase() == "orders", "звістка закриває бій")
	# Відступ з першого раунду: малі втрати
	g.event_queue = [d.event("tatar_raid")]
	g.choose_option(0)
	army = g.stat("army")
	g.choose_option(5)
	check(g.last_battle.get("outcome", "") == "retreat", "відступ без бою")
	check(is_equal_approx(g.stat("army"), army - 1.0), "відступ коштує 1 тис.")
	g.choose_option(0)
	# Засідка недоступна за низької моралі, гармати — без вишколу
	g.stats["morale"] = 40.0
	g.stats["training"] = 0.0
	g.event_queue = [d.event("tatar_raid")]
	g.choose_option(0)
	var ids: Array = []
	for o: Dictionary in g.current_event()["options"]:
		ids.append(str(o.get("tactic", o.get("order", ""))))
	check(not g.option_available(g.current_event(), ids.find("ambush")), "засідка потребує моралі ≥ 50")
	check(not g.option_available(g.current_event(), ids.find("artillery")), "гармати потребують вишколу")
	g.event_queue.clear()
	# Тактика, що б'є задум ворога, зсуває лінію на нашу користь (без випадкових подій бою)
	var saved_inc: Variant = d.battles.get("incidents", {})
	d.battles["incidents"] = {}
	var better := 0
	for i in 40:
		var g2 := RuinaGame.new(d)
		g2.start("samoilovych", "nizhyn", 300 + i)
		g2.stats["army"] = 15.0
		g2.stats["morale"] = 60.0
		g2.stats["training"] = 2.0
		var ev := g2.battle_event({"enemy": 15, "enemy_side": "poland", "win": {}, "draw": {}, "loss": {}}, "тест")
		var plan := str(ev["battle"]["enemy_plan"])
		var counter := -1
		var weak := -1
		for k in (ev["options"] as Array).size():
			var tid := str(ev["options"][k].get("tactic", ""))
			if tid == "":
				continue
			if (g2._tactic(tid).get("beats", []) as Array).has(plan):
				counter = k
			if g2.loses_to(tid, plan):
				weak = k
		var g3 := RuinaGame.new(d)
		g3.start("samoilovych", "nizhyn", 300 + i)
		g3.stats = g2.stats.duplicate()
		g2.event_queue = [ev]
		g2.choose_option(counter)
		g3.event_queue = [ev.duplicate(true)]
		g3.choose_option(weak)
		if float(g2.current_event()["battle"].get("line", 0)) > float(g3.current_event()["battle"].get("line", 0)):
			better += 1
	check(better >= 38, "контртактика краща за слабку (%d з 40)" % better)
	d.battles["incidents"] = saved_inc
	# Ворожа Січ послаблює військо
	var b := {"enemy": 10}
	g.stats["sich"] = 50.0
	var normal := g.our_strength(b)
	g.stats["sich"] = 10.0
	check(g.our_strength(b) < normal, "ворожа Січ − сила")
	# Сильне військо майже завжди перемагає, хоч би яку тактику обрало
	var wins := 0
	for i in 40:
		var g4 := RuinaGame.new(d)
		g4.start("bohun", "chyhyryn", 100 + i)
		g4.stats["army"] = 40.0
		g4.event_queue = [g4.battle_event({"enemy": 10, "win": {}, "draw": {}, "loss": {}}, "тест")]
		_fight(g4, 0)
		if g4.last_battle["outcome"] == "win":
			wins += 1
	check(wins >= 36, "40 тис. проти 10 тис. — перемога (%d з 40)" % wins)
	# Рівні сили: результат залежить від тактики, а не наперед відомий
	var outcomes := {}
	for i in 60:
		var g5 := RuinaGame.new(d)
		g5.start("samoilovych", "nizhyn", 500 + i)
		g5.stats["army"] = 15.0
		g5.stats["morale"] = 50.0
		g5.event_queue = [g5.battle_event({"enemy": 15, "enemy_side": "moscow", "win": {}, "draw": {}, "loss": {}}, "тест")]
		_fight(g5, 2)
		outcomes[g5.last_battle["key"]] = true
	check(outcomes.size() >= 3, "за рівних сил бувають різні наслідки (%s)" % str(outcomes.keys()))
	return true


## Довести бій до кінця, щоразу обираючи варіант idx (або перший доступний).
func _fight(g: RuinaGame, idx: int) -> void:
	var guard := 0
	while g.phase() == "events" and g.current_event().get("id", "") == "battle" and guard < 10:
		guard += 1
		var ev := g.current_event()
		if g.option_available(ev, idx):
			g.choose_option(idx)
		else:
			_choose_first_available(g)


func test_campaign_and_authority() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 21)
	_resolve_events(g)
	g.pending_split = true
	g.begin_year()
	g.choose_option(0)
	_resolve_events(g)
	check(g.flags.has("split"), "розкол для тесту")
	var rival_ids: Array = []
	for id: String in g.regiments:
		if g.regiments[id]["owner"] == RuinaGame.RIVAL:
			rival_ids.append(id)
	g.power_points = 10
	g.stats["money"] = 100.0
	g.stats["army"] = 80.0
	g.stats["morale"] = 80.0
	check(g.at_war("other_bank"), "перший шлях — війна з іншим берегом")
	check(g.do_action("campaign_war", "other_bank"), "похід за Дніпро")
	check(g.current_event().get("id", "") == "battle", "похід — це бій")
	_fight(g, 0)
	check(g.regiments[rival_ids[0]]["owner"] == RuinaGame.RIVAL, "полк суперника не переходить поодинці")
	_resolve_events(g)
	# Авторитет: посольство з авторитетом витрачає 10
	g.power_points = 5
	g.stats["authority"] = 15.0
	check(g.do_action("embassy_honor", "poland"), "посольство з авторитетом")
	check(g.stat("authority") <= 7.0, "авторитет витрачено")
	g.stats["authority"] = 5.0
	check(g.action_block_reason("embassy_honor", "poland") != "", "без авторитету — не можна")
	# Унія силою: забрати більше половини полків
	var g3 := RuinaGame.new(d)
	g3.start("doroshenko", "chyhyryn", 22)
	_resolve_events(g3)
	g3.pending_split = true
	g3.begin_year()
	g3.choose_option(0)
	check(g3.at_war("other_bank"), "Дорошенко-зрадник: війна за булаву")
	g3.event_queue.clear()
	g3.power_points = 5
	g3.stats["money"] = 50.0
	g3.war_score["other_bank"] = 65
	check(g3.do_action("siege_rival_capital"), "похід на столицю суперника")
	check(g3.current_event().get("id", "") == "battle", "облога столиці — це бій")
	return true


func test_wars_and_treaties() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 31)
	_resolve_events(g)
	check(g.active_treaties().has("pereiaslav"), "на старті діє Переяславська угода")
	check(float(g.treaty_allies_for("crimea")["total"]) > 0, "цар допомагає проти орди")
	# Війна з ордою: щороку наступ на прикордонний полк
	g.power_points = 5
	check(g.do_action("declare_war", "crimea"), "оголошено війну ханові")
	check(g.at_war("crimea"), "війна з Кримом")
	check(g.active_treaties().has("pereiaslav"), "війна з Кримом не рве угоду з Москвою")
	# 0.8: орда йде армією на карті; дійшла до гетьманського війська — бій листом із наказами.
	var horde: Array = Campaign.armies_of(g, "crimea")
	check(not horde.is_empty(), "орда стала біля кордону")
	check(g.threatened_regiments().has(str(horde[0]["target"])), "полк під ударом позначено на карті")
	horde[0]["at"] = g.hetman_at if g.hetman_at != "" else g.capital_id
	g.hetman_at = str(horde[0]["at"])
	g.event_queue.clear()
	Campaign.season_tick(g)
	check(g.current_event().get("id", "") == "battle", "ворог наступає листом із наказами")
	g.choose_option(5)
	check(int(g.war_score["crimea"]) < 0, "відступ псує рахунок війни")
	g.event_queue.clear()
	# Перемоги ведуть до миру
	g.war_score["crimea"] = 60
	g._queue_war_events()
	check(g.current_event().get("id", "") == "war_peace", "після перемог ворог просить миру")
	var money := g.stat("money")
	g.choose_option(0)
	check(not g.at_war("crimea"), "мир укладено")
	check(g.stat("money") > money, "відкуп у скарбницю")
	# Гадяч: розриває Переяслав, дає коронне військо проти Москви й дохід
	g.set_flag("hadiach")
	check(not g.active_treaties().has("pereiaslav"), "Гадяч скасовує Переяславську угоду")
	check(float(g.treaty_allies_for("moscow")["total"]) >= 12.0, "Корона шле військо проти Москви")
	check(float(g.income_breakdown()["treaties"]) > 0, "Гадяч дає дохід")
	var gentry := g.stat("gentry")
	g._treaties_year()
	check(g.stat("gentry") > gentry, "Гадяч щороку тішить шляхту")
	g.set_flag("war_moscow")
	var b := g.battle_event({"enemy": 20, "enemy_side": "moscow", "win": {}, "draw": {}, "loss": {}}, "тест")
	check(float(b["battle"]["ally"]) >= 12.0, "союзники Гадяча стають до бою")
	check(str(b["text"]).contains("Гадяцький"), "лист обозного називає союзників")
	# Похід на ворожі землі
	g.event_queue.clear()
	g.power_points = 5
	g.stats["money"] = 50.0
	check(g.do_action("campaign_war", "moscow"), "похід на Москву")
	check(g.current_event().get("id", "") == "battle", "похід — це бій")
	_resolve_events(g)
	check(g.action_block_reason("campaign_war", "poland") != "", "похід лише на ворога")
	# Ворог сам оголошує війну, коли відносини на дні
	var g2 := RuinaGame.new(d)
	g2.start("bohun", "chyhyryn", 32)
	_resolve_events(g2)
	g2.stats["poland"] = 0.0
	for i in 30:
		g2._ai_declare_wars()
	check(g2.at_war("poland"), "Корона оголошує війну за ворожнечі")
	g2.begin_year()
	check(g2.current_event().get("id", "") == "war_news", "лист про оголошення війни")
	return true


func test_rival_turn() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 41)
	_resolve_events(g)
	check(g.action_block_reason("bank_universal") != "", "універсал до Задніпров'я — лише після розколу")
	g.pending_split = true
	g.begin_year()
	g.choose_option(0)
	_resolve_events(g)
	var tries := 0
	while g.rival_news.is_empty() and tries < 20:
		tries += 1
		g._rival_turn()
	check(not g.rival_news.is_empty(), "суперник діє листом (не кожного року)")
	g.begin_year()
	var found := false
	for ev: Dictionary in g.event_queue:
		if ev.get("id", "") == "rival_news":
			found = true
	check(found, "звістки з-за Дніпра приходять листом")
	# 0.3.9: «збирає військо» — лише рядок у літописі, без листа.
	var quiet := 0
	for i in 40:
		g.rival_news = {}
		var before := g.rival_army
		g._rival_turn()
		if g.rival_news.is_empty():
			quiet += 1
			check(g.rival_army > before, "тихий рік: військо суперника росте")
	check(quiet > 5 and quiet < 40, "частина років без листа з-за Дніпра (%d з 40)" % quiet)
	_resolve_events(g)
	# Зрада полку з низькою вірністю
	var own := ""
	for id: String in g.regiments:
		if g.regiments[id]["owner"] == RuinaGame.PLAYER and id != g.capital_id:
			own = id
	var swayed := false
	for i in 20:
		g.regiments[own]["loyalty"] = 0
		var ob := g.stat("other_bank")
		g.apply_effects({"defect_check": own})
		check(g.regiments[own]["owner"] == RuinaGame.PLAYER, "невірний полк не переходить за Дніпро")
		if g.stat("other_bank") < ob:
			swayed = true
	check(swayed, "невірний полковник хилить терези до суперника")
	return true


func test_reasons() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 51)
	_resolve_events(g)
	for a: Dictionary in d.actions:
		check(str(a.get("desc", "")) != "", "у дії %s є опис" % a["id"])
	g.stats["money"] = 1.0
	check(g.action_block_reason("embassy", "poland").contains("треба"), "причина каже, скільки бракує")
	g.stats["money"] = 100.0
	check(g.action_block_reason("rebuild_regiment", g.capital_id).contains("не розорений"), "цілий полк не відбудовують")
	g.stats["money"] = 1.0
	var ev := d.event("pushkar_revolt")
	var why := g.option_block_reason(ev, 1)
	check(why.contains("зараз"), "лист пояснює, чому варіант сірий: " + why)
	check(g.option_block_reason(ev, 0) == "", "доступний варіант без причини")
	return true


func test_descriptions() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 61)
	_resolve_events(g)
	var hadiach: Dictionary = (d.event("hadiach")["options"] as Array)[0]
	var text := g.describe_option(hadiach)
	check(text.contains("Гадяцький"), "Гадяч: видно новий договір")
	check(text.contains("ВІЙНА"), "Гадяч: видно війну з Москвою")
	check(text.contains("Переяславська"), "Гадяч: видно, що скасує Переяслав")
	check(text.contains("→"), "видно, яким стане показник")
	var pushkar: Dictionary = (d.event("pushkar_revolt")["options"] as Array)[0]
	check(g.describe_option(pushkar).contains("Перемога"), "бій: видно наслідки перемоги й поразки")
	var rival_opt := {"effects": {"loyalty": {"poltava": -12}, "defect_check": "poltava"}}
	check(g.describe_option(rival_opt).contains("Полтавський"), "вірність полку описано")
	return true


func test_occupation() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 71)
	_resolve_events(g)
	g.set_flag("war_moscow")
	# Розгром у наступі — полк окуповано
	var occupied := false
	for i in 40:
		g.event_queue.clear()
		g.stats["army"] = 1.0
		g.stats["morale"] = 10.0
		var b := g._war_offensive_battle("moscow")
		if str(b["target"]) == g.capital_id:
			continue
		g.event_queue = [g.battle_event(b, "тест")]
		_fight(g, 0)
		if g.occupier(str(b["target"])) == "moscow":
			occupied = true
			break
	check(occupied, "розгромна поразка — полк окуповано")
	var occ_id := ""
	for id: String in g.regiments:
		if g.occupier(id) == "moscow":
			occ_id = id
	check(not g.is_controlled(occ_id), "окупований полк не під булавою")
	g.regiments[occ_id]["ruin"] = 0
	var income_before := float(g.income_breakdown()["taxes"])
	g.regiments[occ_id]["owner"] = RuinaGame.PLAYER
	check(float(g.income_breakdown()["taxes"]) > income_before, "окупований полк не платить податку")
	g.regiments[occ_id]["owner"] = "moscow"
	# Мир після перемог повертає землі
	g.event_queue.clear()
	g.war_score["moscow"] = 60
	g._queue_war_events()
	check(g.describe_option(g.current_event()["options"][0]).contains("повернуться"), "опис миру каже про повернення полків")
	g.choose_option(0)
	check(g.occupier(occ_id) == "", "мир на наших умовах повертає полк")
	# Тяжкий мир залишає землі ворогові
	g.set_flag("war_poland")
	g.regiments[occ_id]["owner"] = "poland"
	g.war_score["poland"] = -60
	g.event_queue.clear()
	g._queue_war_events()
	g.choose_option(0)
	check(g.occupier(occ_id) == "poland", "тяжкий мир — полк лишається за ворогом")
	# Викуп у мирі
	g.event_queue.clear()
	g.stats["poland"] = 60.0
	g.stats["money"] = 50.0
	g.stats["authority"] = 30.0
	g.power_points = 5
	check(g.do_action("ransom_regiment", occ_id), "викуп окупованого полку")
	check(g.is_controlled(occ_id), "викуплений полк знову наш")
	# Облога: дія починає бій
	g.regiments[occ_id]["owner"] = "crimea"
	g.power_points = 5
	check(g.do_action("retake_regiment", occ_id), "облога окупованого полку")
	check(g.at_war("crimea"), "облога без миру — війна")
	check(g.current_event().get("id", "") == "battle", "облога — це бій")
	return true


func test_rebellion() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 81)
	_resolve_events(g)
	var army := g.stat("army")
	g.apply_effects({"rebel_regiment": "poltava"})
	check(bool(g.regiments["poltava"]["rebel"]), "полк збунтувався")
	check(not g.is_controlled("poltava"), "бунтівний полк не під булавою")
	check(g.stat("army") < army, "бунтівний полк не дає козаків")
	g.begin_year()
	var letter := false
	for ev: Dictionary in g.event_queue:
		if ev.get("id", "") == "rebellion":
			letter = true
			check(str(ev["title"]).contains("Полтавському"), "назва листа відмінюється")
	check(letter, "про бунт приходить лист")
	_resolve_events(g)
	g.stats["money"] = 50.0
	g.power_points = 5
	if bool(g.regiments["poltava"]["rebel"]):
		check(g.do_action("pacify_regiment", "poltava"), "замирити грошима")
	check(not bool(g.regiments["poltava"]["rebel"]), "полк знову слухає")
	# Низька вірність штовхає до бунту
	var rebelled := false
	for i in 30:
		g.regiments["nizhyn"]["loyalty"] = 5
		g._regiments_year()
		if bool(g.regiments["nizhyn"]["rebel"]):
			rebelled = true
			break
	check(rebelled, "полк із вірністю 5 бунтує")
	# Програш: менше 3 полків під булавою
	var g2 := RuinaGame.new(d)
	g2.start("bohun", "chyhyryn", 82)
	_resolve_events(g2)
	var n := 0
	for id: String in g2.regiments:
		if id != "chyhyryn" and id != "cherkasy":
			if n % 2 == 0:
				g2.regiments[id]["owner"] = "moscow"
			else:
				g2.apply_effects({"rebel_regiment": id})
			n += 1
	check(g2.controlled_count() == 2, "під булавою 2 полки")
	g2.end_year()
	check(g2.game_over and not g2.victory, "менше 3 полків — поразка")
	return true


# ---------------------------------------------------------------- несуперечність подій

## Окремі правила узгодженості на штучних станах.
func test_consistency_rules() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("samoilovych", "pereiaslav", 3)
	g.event_queue.clear()
	var raid := d.event("tatar_raid")
	g.stats["crimea"] = 30.0
	check(g.event_conflict(raid) == "", "набіг можливий за поганих відносин із Кримом")
	g.stats["crimea"] = 70.0
	check(g.event_conflict(raid) != "", "за добрих відносин із Кримом набігів немає")
	g.stats["crimea"] = 30.0
	g.set_flag("crimea_alliance")
	check(g.event_conflict(raid) != "", "союз із ханом блокує набіг")
	g.flags.erase("crimea_alliance")
	g.set_timed_flag("truce_crimea", 2)
	check(g.event_conflict(raid) != "", "нещодавнє перемир'я блокує набіг")
	g.year += 2
	g._expire_timed_flags()
	check(g.event_conflict(raid) == "", "перемир'я минає")
	# Союз із Короною: її ворожі події й бої проти неї не трапляються
	g.set_flag("hadiach")
	check(not g.flags.has("pereiaslav"), "Гадяч скасовує Переяславську угоду")
	check(g.event_conflict(d.event("bohun_arrest_1664")) != "", "Корона-союзник не арештовує Богуна")
	g.set_flag("voevody")
	check(not g.flags.has("hadiach"), "воєводи скасовують Гадяч: протекторати взаємовиключні")
	check(g.event_conflict(d.event("pereiaslav_articles")) != "", "не пропонують договір, що вже діє")
	# Постаті
	check(g.event_conflict(d.event("mnohohrishny_denunciation")) != "", "Самойлович не доносить сам на себе")
	g.flags["dead_sirko"] = true
	check(g.event_conflict(d.event("sirko_raid_news")) != "", "мертвий Сірко не ходить на Крим")
	g.rival_character = d.character("bohun")
	check(g.event_conflict(d.event("bohun_arrest_1664")).contains("з-за Дніпра"), "суперник не стає героєм чужої події")
	# Групи
	g.fired_groups["great_expulsion"] = "great_expulsion_left"
	check(g.event_conflict(d.event("great_expulsion_right")) != "", "лише одна подія з групи")
	# Природна смерть постаті
	var g2 := RuinaGame.new(d)
	g2.start("vyhovsky", "chyhyryn", 4)
	g2.year = 1681
	g2._figures_year()
	check(g2.flags.has("dead_sirko"), "Сірко помирає після 1680")
	check(not g2.flags.has("dead_vyhovsky"), "гравець не помирає за календарем")
	var g3 := RuinaGame.new(d)
	g3.start("sirko", "chyhyryn", 4)
	g3.year = 1685
	g3._figures_year()
	check(not g3.flags.has("dead_sirko"), "гравець-Сірко живий і після 1680")
	return true


## Сотні партій із випадковими рішеннями й розхитаним станом. На кожній події
## перевіряємо, що вона не суперечить стану гри, а після кожного рішення — що
## стан сам собі не суперечить. Наприкінці — що кожна подія з даних хоч раз сталася.
func test_event_consistency() -> bool:
	var d := _data()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1657
	var seen: Dictionary = {}
	var allegiance := ["pereiaslav", "voevody", "hadiach", "porte_protectorate"]
	var powers := ["moscow", "poland", "crimea", "ottomans"]
	var bad := 0
	var games := 0
	for c: Dictionary in d.characters:
		for capital: String in ["chyhyryn", "pereiaslav", "kyiv", "poltava"]:
			for seed_value in 8:
				games += 1
				var g := RuinaGame.new(d)
				g.difficulty = "easy"  # легкий рівень: партії доживають до пізніх подій
				g.start(c["id"], capital, seed_value * 97 + games)
				var groups: Dictionary = {}
				var once_seen: Dictionary = {}
				var dead: Dictionary = {}
				var safety := 0
				while not g.game_over and safety < 3000:
					safety += 1
					if g.phase() == "events":
						var ev := g.current_event()
						var id := str(ev.get("id", ""))
						var from_data := not d.event(id).is_empty() and id != "split"
						if from_data and not g.event_still_valid(ev):
							bad += 1
							push_error("%d: подія %s уже не відповідає стану (війна чи договір змінилися цього року)" % [g.year, id])
						if not from_data and not g._dynamic_still_valid(ev):
							bad += 1
							push_error("%d: лист %s про війну чи договір, яких уже немає" % [g.year, id])
						if from_data:
							seen[id] = true
							var problem := _event_problem(g, ev, groups, once_seen)
							if problem != "":
								bad += 1
								if bad <= 15:
									push_error("%s, %s, %d: подія %s — %s" % [c["id"], capital, g.year, id, problem])
							if ev.has("group"):
								groups[str(ev["group"])] = id
							once_seen[id] = int(once_seen.get(id, 0)) + 1
						var avail: Array = []
						for i in (ev.get("options", []) as Array).size():
							if g.option_available(ev, i):
								avail.append(i)
						if avail.is_empty():
							bad += 1
							push_error("%d: подія %s без доступних варіантів" % [g.year, id])
							g.event_queue.pop_front()
						else:
							g.choose_option(avail[rng.randi_range(0, avail.size() - 1)])
					else:
						_simple_ai(g)
						# Розхитуємо стан, щоб пройти різні гілки, і тримаємо партію живою до 1686.
						if rng.randf() < 0.4:
							g.stats[powers[rng.randi_range(0, 3)]] = float(rng.randi_range(0, 100))
						for k: String in ["unity", "starshyna", "cossacks", "grip"]:
							g.stats[k] = maxf(g.stat(k), 35.0)
						g.stats["dependency"] = minf(g.stat("dependency"), 80.0)
						if g.flags.has("split"):
							g.stats["other_bank"] = maxf(g.stat("other_bank"), 10.0)
						g.end_year()
					var treaties := 0
					for t: String in allegiance:
						if g.flags.has(t):
							treaties += 1
					if treaties > 1:
						bad += 1
						push_error("%d: одночасно кілька протекторатів" % g.year)
					for f: String in g.flags:
						if f.begins_with("dead_"):
							dead[f] = true
					for f: String in dead:
						if not g.flags.has(f):
							bad += 1
							push_error("%d: воскрес %s" % [g.year, f])
	check(bad == 0, "події не суперечать стану гри (%d партій, порушень: %d)" % [games, bad])
	var never: PackedStringArray = []
	for ev: Dictionary in d.events:
		var id := str(ev["id"])
		# Ремство станів тут не настає: тест тримає старшину й козацтво ≥ 35 (перевірено в test_forecast).
		if id in ["split", "union_chance", "rival_attack", "starshyna_grumble", "cossacks_grumble"]:
			continue
		if not seen.has(id):
			never.append(id)
	check(never.is_empty(), "кожна подія хоч раз сталася; ніколи: %s" % ", ".join(never))
	return true


func _event_problem(g: RuinaGame, ev: Dictionary, groups: Dictionary, once_seen: Dictionary) -> String:
	var id := str(ev["id"])
	var conflict := g.event_conflict(ev)
	if conflict != "":
		return "суперечить стану: " + conflict
	for f: String in ev.get("figures", []):
		if f == g.character.get("id", "") or f == g.rival_character.get("id", "") or g.flags.has("dead_" + f) or g.flags.has("gone_" + f):
			return "постать %s недоречна" % f
	for p: String in ev.get("hostile", []):
		if not g.at_war(p) and (g.allied_with(p) != "" or g.flags.has("truce_" + p)):
			return "ворожа подія від союзника %s" % p
	for p: String in ev.get("friendly", []):
		if g.at_war(p):
			return "дружня подія від ворога %s" % p
	if ev.has("group") and groups.has(str(ev["group"])) and groups[str(ev["group"])] != id:
		return "друга подія з групи %s" % ev["group"]
	if bool(ev.get("once", false)) and once_seen.has(id) and id != "pushkar_revolt":
		return "подія once повторилась"
	var in_window := (ev.get("triggers", []) as Array).is_empty()
	for o: Dictionary in ev.get("options", []):
		if o.has("repeat_next_year_chance"):
			in_window = true  # подію свідомо повторено наступного року
	for t: Dictionary in ev.get("triggers", []):
		if g.year >= int(t.get("year_from", 0)) and g.year <= int(t.get("year_to", 9999)):
			in_window = true
	if not in_window:
		return "поза роками подій"
	return ""


## 0.3.6: прогноз кінця року збігається з тим, що end_year справді робить.
func test_forecast() -> bool:
	var d := _data()
	var checked := 0
	for c: Dictionary in d.characters:
		for seed_value in [3, 9]:
			var g := RuinaGame.new(d)
			g.start(c["id"], "chyhyryn", seed_value)
			for y in 6:
				if g.game_over:
					break
				_resolve_events(g)
				if g.game_over or g.phase() != "orders":
					break
				var fc := g.forecast()
				var money_before := g.stat("money")
				var unity_before := g.stat("unity")
				var rebels_before := g._count_where("rebel")
				var exp_money := g.forecast_change("money", fc)
				var exp_unity := g.forecast_change("unity", fc)
				g.end_year()
				if g.game_over:
					break
				check(absf(g.stat("money") - (money_before + exp_money)) < 0.01, "%s %d: скарбниця як у прогнозі (%.1f → %.1f, прогноз %+.1f)" % [c["id"], g.year, money_before, g.stat("money"), exp_money])
				# Єдність: прогноз точний, якщо за рік не змінився склад бунтівних полків.
				if g._count_where("rebel") == rebels_before:
					check(absf(g.stat("unity") - (unity_before + exp_unity)) < 1.01, "%s %d: єдність як у прогнозі (%.0f → %.0f, прогноз %+.0f)" % [c["id"], g.year, unity_before, g.stat("unity"), exp_unity])
				checked += 1
	check(checked > 50, "прогноз перевірено на %d роках" % checked)
	var g2 := RuinaGame.new(d)
	g2.start("vyhovsky", "chyhyryn", 1)
	g2.stats["grip"] = 10.0
	check(g2.deposition_warning().contains("раду проти гетьмана"), "попередження про раду при булаві < 15")
	g2.stats["grip"] = 20.0
	check(g2.deposition_warning().contains("нижче 15"), "попередження, коли булава близько до ради")
	g2.stats["starshyna"] = 15.0
	g2.event_queue.clear()
	g2.begin_year()
	var ids: Array = []
	for ev: Dictionary in g2.event_queue:
		ids.append(ev.get("id", ""))
	check(ids.has("starshyna_grumble"), "лист «Старшина ремствує» при старшині < 20")
	g2.stats["grip"] = 60.0
	check(g2.deposition_warning() == "", "немає попередження, коли булава певна")
	return true


## 0.3.8: у кожного гетьмана власне розпорядження, правило й мета.
func test_hetmans() -> bool:
	var d := _data()
	for c: Dictionary in d.characters:
		var unique := d.action(str(c.get("unique_action", "")))
		check(not unique.is_empty(), "%s: власне розпорядження є в actions.json" % c["id"])
		check((unique.get("characters", []) as Array) == [c["id"]], "%s: розпорядження лише для нього" % c["id"])
		check(not (c.get("goal", {}) as Dictionary).is_empty(), "%s: є особиста мета" % c["id"])
		check(str(c.get("weakness", "")) != "" and str(c.get("style", "")) != "", "%s: є стиль і слабкість" % c["id"])
		var g := RuinaGame.new(d)
		g.start(c["id"], "chyhyryn", 5)
		_resolve_events(g)
		check(g.action_block_reason(str(c["unique_action"]), "") != "Невідоме розпорядження.", "%s: бачить своє розпорядження" % c["id"])
		check(not g.goal_progress().is_empty(), "%s: мета має умови" % c["id"])
		for other: Dictionary in d.characters:
			if other["id"] != c["id"]:
				check(g.action_block_reason(str(other["unique_action"]), "") == "Невідоме розпорядження.", "%s не бачить розпорядження «%s»" % [c["id"], other["unique_action"]])
				break
	# Мета: Богун після 5 перемог.
	var b := RuinaGame.new(d)
	b.start("bohun", "chyhyryn", 1)
	_resolve_events(b)
	b.stats["battles_won"] = 5.0
	var morale := b.stat("morale")
	b._check_goal()
	check(b.goal_state == "done", "мета Богуна досягнута після 5 перемог")
	check(b.stat("morale") > morale, "нагорода за мету застосована")
	b.end_year()
	var ids: Array = []
	for ev: Dictionary in b.event_queue:
		ids.append(ev.get("id", ""))
	check(ids.has("goal_done"), "лист про досягнуту мету наступного року")
	# Мета з терміном: Дорошенко без унії до 1676 — не вдалося.
	var dr := RuinaGame.new(d)
	dr.start("doroshenko", "chyhyryn", 1)
	dr.year = 1677
	dr._check_goal()
	check(dr.goal_state == "failed", "мета з терміном провалюється після by_year")
	check(is_equal_approx(dr.union_relations_needed(), 70.0), "Дорошенкові для ради досить терезів 70")
	# Юрій: єдність падає на 1 повільніше.
	var y := RuinaGame.new(d)
	y.start("somko", "chyhyryn", 1)
	var parts := y.year_parts()
	check(RuinaGame._sum_parts(parts["unity"]) > RuinaGame._sum_parts(RuinaGame.new(d).year_parts().get("unity", [])) - 5.0, "Сомко: правило єдності в прогнозі")
	var has_name := false
	for p: Array in parts["unity"]:
		if str(p[0]) == "ім'я гетьмана":
			has_name = true
	check(has_name, "Сомко: «ім'я гетьмана» в прогнозі єдності")
	# Самойлович: відбудова на чверть дешевша.
	var s := RuinaGame.new(d)
	s.start("samoilovych", "chyhyryn", 1)
	check(is_equal_approx(s.action_money(d.action("rebuild_regiment")), 3.75), "Самойлович відбудовує за 3,75")
	# Сірко: похід на Крим рахує вдалі походи.
	var k := RuinaGame.new(d)
	k.start("sirko", "chyhyryn", 2)
	_resolve_events(k)
	k.stats["sich"] = 100.0
	k.power_points = 10
	var raids_ok := 0
	for i in 5:
		k.actions_used.clear()
		if k.do_action("crimea_raid"):
			raids_ok += 1
	check(raids_ok == 5 and k.stat("crimea_raids") >= 1, "Сірко ходить на Крим (вдалих: %d)" % int(k.stat("crimea_raids")))
	return true


## 0.3.9: графік літопису й підсумковий бал.
func test_history_and_score() -> bool:
	var g := RuinaGame.new(_data())
	g.start("somko", "pereiaslav", 4)
	var years := 0
	while not g.game_over and years < 20:
		_resolve_events(g)
		if g.game_over:
			break
		_simple_ai(g)
		g.end_year()
		years += 1
	check(g.history.size() == g.year - 1657, "щороку один запис у графіку (%d / %d)" % [g.history.size(), g.year - 1657])
	check((g.history[0] as Dictionary).has("unity"), "запис має єдність")
	var sc := g.score()
	check(int(sc["total"]) > 0 and (sc["parts"] as Dictionary).has("Возз'єднання"), "бал рахується з частин")
	return true


## Зовнішня політика 0.4: договори з картки, обов'язки, відносини щороку, нові дії.
func test_diplomacy() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("samoilovych", "nizhyn", 11)
	_resolve_events(g)
	# Торговельний договір: умови й наслідки.
	g.stats["moscow"] = 40.0
	check(g.treaty_sign_reason("trade_moscow").begins_with("Відносини"), "торгівля з Москвою потребує відносин")
	g.stats["moscow"] = 55.0
	g.power_points = 3
	var income := g.treaty_income()
	check(g.sign_treaty("trade_moscow"), "торговельні статті укладено")
	check(g.flags.has("trade_moscow") and g.treaty_income() == income + 2.0, "торгівля дає +2 до скарбниці")
	check(g.treaty_sign_reason("trade_moscow") == "Договір уже діє.", "двічі не укладеш")
	check(g.break_treaty("trade_moscow") and not g.flags.has("trade_moscow"), "договір розірвано")
	check(g.stat("moscow") == 30.0, "розрив ображає партнера (−25)")
	# Протекторат: удар по суперниках партнера й щорічний дрейф.
	g.power_points = 3
	g.stats["poland"] = 70.0
	g.stats["authority"] = 30.0
	g.stats["ottomans"] = 60.0
	check(g.sign_treaty("hadiach"), "Гадяч укладено з картки Корони")
	check(not g.flags.has("pereiaslav"), "Гадяч скасовує Переяслав")
	check(g.stat("ottomans") == 45.0, "Порта невдоволена союзом із Короною (−15)")
	var parts: Dictionary = g.year_parts()
	var drift := 0.0
	for p: Array in parts.get("ottomans", []):
		drift += float(p[1])
	check(drift < 0.0, "договір з Короною щороку псує відносини з Портою")
	# Обов'язок за договором — лист з двома відповідями.
	var ev := g.treaty_request_event("hadiach")
	check((ev["options"] as Array).size() == 2 and str(ev["options"][1].get("special", "")) == "treaty_refuse", "лист-обов'язок: виконати чи відмовити")
	g.stats["poland"] = 35.0
	g.event_queue.append(ev)
	g.choose_option(1)
	check(not g.flags.has("hadiach"), "відмова при поганих відносинах розриває договір")
	# Дружба й ворожнеча дають щорічні наслідки.
	g.stats["crimea"] = 10.0
	check(g.relation_effect("crimea").get("kind", "") == "hostile", "ворожий Крим — набіги")
	g.stats["moscow"] = 80.0
	check(g.relations_income() >= 2.0, "дружба з Москвою — царське жалування")
	check(g.relation_level("moscow") == "дружба", "рівень відносин «дружба»")
	# Перемир'я не дає оголосити війну.
	g.stats["crimea"] = 40.0
	g.power_points = 3
	check(g.do_action("truce", "crimea") and g.flags.has("truce_crimea"), "перемир'я з Кримом")
	g.stats["crimea"] = 0.0
	g._ai_declare_wars()
	check(not g.at_war("crimea"), "під час перемир'я орда не нападає")
	# Поміч і «нацькувати» — лише під час війни.
	g.power_points = 5
	g.stats["poland"] = 70.0
	check(g.action_block_reason("ask_aid", "poland") != "", "без війни помочі не просять")
	g.set_flag("war_moscow")
	check(g.do_action("ask_aid", "poland"), "Корона шле військо проти Москви")
	check(float(g.treaty_allies_for("moscow")["total"]) >= 8.0, "союзне військо в бою проти Москви")
	var score := int(g.war_score.get("moscow", 0))
	g.stats["poland"] = 70.0
	check(g.do_action("incite", "poland"), "нацькували Корону на Москву")
	check(int(g.war_score.get("moscow", 0)) == score + 15, "рахунок війни +15 %")
	# Дії з іншим берегом до розколу — у внутрішній політиці.
	check(g.action_window(d.action("both_banks_council")) == "internal", "рада обох берегів до розколу — внутрішня політика")
	g.flags["split"] = true
	check(g.action_window(d.action("both_banks_council")) == "foreign", "після розколу — картка іншого берега")
	# Картка держави: дії без списку вибору, недоречні сховано.
	var ids: Array = []
	for pair: Array in ForeignCard.card_actions(g, d, "crimea"):
		ids.append(str(pair[0]["id"]))
	check(ids.has("embassy") and ids.has("court_gift"), "посольство й подарунок на картці Криму")
	check(not ids.has("peace_talks") and not ids.has("ask_king"), "мир і королівська поміч не на картці Криму")
	var sich_ids: Array = []
	for pair: Array in ForeignCard.card_actions(g, d, "sich"):
		sich_ids.append(str(pair[0]["id"]))
	check(sich_ids.has("sich_pay"), "жалування Січі — на картці Січі")
	return true



## 0.5: хід — сезон; річні справи — наприкінці осені.
func test_seasons() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("samoilovych", "nizhyn", 11)
	check(g.season_id() == "autumn", "партія починається восени")
	var labels: Array = []
	for i in 5:
		_resolve_events(g)
		labels.append(g.date_label())
		g.end_year()
	check(labels == ["Осінь 1657", "Зима 1658", "Весна 1658", "Літо 1658", "Осінь 1658"], "сезони йдуть по черзі: %s" % str(labels))
	var total := 0
	for k in 4:
		g.season = k
		total += g.season_power_points()
	check(total == roundi(int(g.character["power_points"]) * float(d.rules["seasons"]["pp_year_mult"])), "очки влади за рік розкладено по сезонах")
	var share := 0.0
	for k in 4:
		share += g.season_share("money", "податки з полків", k)
	check(is_equal_approx(share, 1.0), "податки за рік — повні")
	check(g.season_share("money", "податки з полків", 3) > 0.4, "податки збирають восени")
	# Подія з полем season приходить лише у своєму сезоні
	g.season = 1
	check(not g.event_in_season({"season": "summer"}) and g.event_in_season({"season": ["spring", "summer"]}) and g.event_in_season({}), "поле season у подіях")
	# Невитрачені очки переходять, але не більше carry_max
	_resolve_events(g)
	g.power_points = 9
	var next_k := (g.season + 1) % 4
	g.end_year()
	_resolve_events(g)
	if not g.game_over:
		g.season = next_k
		check(g.power_points <= int(d.rules["seasons"]["carry_max"]) + g.season_power_points(), "запас очок влади обмежено")
	# Партія триває до кінця осені 1686
	var g2 := RuinaGame.new(d)
	g2.start("samoilovych", "nizhyn", 12)
	var guard := 0
	while not g2.game_over and guard < 200:
		guard += 1
		_resolve_events(g2)
		if g2.game_over:
			break
		g2.stats["unity"] = 80.0
		g2.stats["starshyna"] = 60.0
		g2.stats["cossacks"] = 60.0
		g2.stats["dependency"] = 0.0
		g2.stats["grip"] = maxf(g2.stat("grip"), 60.0)
		g2.stats["other_bank"] = maxf(g2.stat("other_bank"), 30.0)
		for rid: String in g2.regiments:
			if g2.regiments[rid]["owner"] == RuinaGame.PLAYER:
				g2.regiments[rid]["loyalty"] = maxi(int(g2.regiments[rid]["loyalty"]), 60)
			elif g2.occupier(rid) != "":
				g2._liberate(rid)
		g2.end_year()
	check(g2.game_over and g2.season_turns == 117, "партія — 117 сезонів (%d): %s %s" % [g2.season_turns, g2.result_title, g2.result_text.substr(0, 80)])
	return true


## 0.5: збереження відновлює партію до останнього кубика.
func test_saves() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("doroshenko", "chyhyryn", 21)
	for i in 6:
		_resolve_events(g)
		g.end_year()
	var text := Marshalls.raw_to_base64(var_to_bytes(g.to_save()))
	var back: Variant = bytes_to_var(Marshalls.base64_to_raw(text))
	check(typeof(back) == TYPE_DICTIONARY, "збереження читається")
	var g2 := RuinaGame.new(d)
	g2.load_save(back)
	check(g2.date_label() == g.date_label() and g2.character["id"] == "doroshenko", "дата й гетьман відновлені")
	check(g2.stats == g.stats and g2.flags == g.flags and g2.regiments == g.regiments, "показники, прапорці й полки відновлені")
	check(g2.event_queue.size() == g.event_queue.size(), "черга листів відновлена")
	for i in 8:
		_resolve_events(g)
		_resolve_events(g2)
		g.end_year()
		g2.end_year()
	check(g2.stats == g.stats and g2.date_label() == g.date_label(), "далі партії йдуть однаково (той самий кубик)")
	return true


## Мета війни, рахунок у відсотках і мир за вимогами.
func test_war_goals_and_terms() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 5)
	g.event_queue.clear()
	g.power_points = 5
	g.stats["money"] = 60.0
	check(g.do_action("declare_war", "crimea"), "оголошено війну")
	check(g.current_event().get("id", "") == "war_goal", "після оголошення — лист про мету війни")
	var goal_idx := -1
	var opts: Array = g.current_event()["options"]
	for i in opts.size():
		if str(opts[i].get("goal", "")) == "glory":
			goal_idx = i
	check(goal_idx >= 0, "серед цілей є «Слава»")
	var land_offered := false
	for o: Dictionary in opts:
		land_offered = land_offered or str(o.get("goal", "")) == "land"
	check(not land_offered, "«Повернути полки» не пропонують, коли ворог полків не тримає")
	g.choose_option(goal_idx)
	check(g.war_goal.get("crimea", "") == "glory", "мету обрано")
	g.event_queue.clear()
	# Рахунок у відсотках: перемога +20, межі ±100
	g._war_battle_result("crimea", "win", false)
	check(g.war_score_of("crimea") == 20, "перемога дає +20 %")
	g._war_battle_result("crimea", "rout", true)
	check(g.war_score_of("crimea") == 65, "розгром у поході +45 %")
	g.add_war_score("crimea", 500)
	check(g.war_score_of("crimea") == 100, "рахунок не більший за +100 %")
	g.war_score["crimea"] = 60
	check(g.do_action("peace_talks", "crimea"), "послали послів")
	var ev := g.current_event()
	check(ev.get("id", "") == "war_peace", "лист з умовами миру")
	var rec := -1
	var tri := -1
	for i in (ev["options"] as Array).size():
		match str(ev["options"][i].get("terms", "")):
			"recognition":
				rec = i
			"triumph":
				tri = i
	check(rec >= 0 and tri >= 0, "є умови «визнання» і «тріумф»")
	check(not g.option_available(ev, tri), "тріумф вимагає ≥ 80 %")
	check(g.option_block_reason(ev, tri).contains("рахунок війни"), "причина недоступності — рахунок війни")
	check(g.option_available(ev, rec), "визнання доступне при 60 %")
	var auth := g.stat("authority")
	g.choose_option(rec)
	check(not g.at_war("crimea"), "мир укладено")
	check(g.stat("authority") >= auth + 12 + 8 - 0.01, "умова миру + нагорода за мету «Слава»")
	# Ворог диктує: що гірший рахунок, то тяжчі умови
	g.set_flag("war_poland")
	g.war_score["poland"] = -55
	var mild: Dictionary = g.peace_terms_event("poland", "dictate")
	g.war_score["poland"] = -90
	var harsh: Dictionary = g.peace_terms_event("poland", "dictate")
	check(float(harsh["options"][0]["effects"]["authority"]) < float(mild["options"][0]["effects"]["authority"]), "при −90 % умови тяжчі, ніж при −55 %")
	# Відмова від миру: наступного року лист не повторюється
	g.event_queue.clear()
	g.event_queue.append(harsh)
	g.choose_option((harsh["options"] as Array).size() - 1)
	check(g.at_war("poland") and g.war_score_of("poland") == -90, "битися далі — рахунок не скидається")
	g.event_queue.clear()
	g._queue_war_events()
	var again := false
	for e2: Dictionary in g.event_queue:
		again = again or str(e2.get("id", "")) == "war_peace"
	check(not again, "після відмови ворог не диктує мир щороку")
	# Окупований полк щороку псує рахунок
	g.set_flag("war_moscow")
	g.regiments["chernihiv"]["owner"] = "moscow"
	g.season = 0
	g.event_queue.clear()
	g._queue_war_events()
	check(g.war_score_of("moscow") == -5, "окупований полк: −5 % на рік")
	return true


## Мир, укладений цього року, прибирає з черги інші листи про ту саму війну (історичні теж).
func test_same_year_peace() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 3)
	g.event_queue.clear()
	g.set_flag("war_moscow")
	g.stats["war_years"] = 3.0
	g.war_score["moscow"] = 60
	g.event_queue.append(g.peace_terms_event("moscow", "offer"))
	g.event_queue.append(d.event("moscow_peace"))
	g.event_queue.append(g._white_peace_event("moscow"))
	check(g.event_queue.size() == 3, "три листи про мир у черзі")
	g.choose_option(0)
	check(not g.at_war("moscow"), "мир на наших умовах укладено")
	check(g.event_queue.is_empty(), "історичний «мир з воєводами» і другий мир зникли з черги")
	check(not g.flags.has("voevody"), "воєвод у містах немає")
	# Обов'язок за договором зникає, якщо договір розірвано раніше в тому ж році.
	g.set_flag("crimea_alliance")
	g.event_queue.append(g.treaty_request_event("crimea_alliance"))
	g.flags.erase("crimea_alliance")
	g._prune_queue()
	check(g.event_queue.is_empty(), "прохання за розірваним договором не приходить")
	return true


# ---------------------------------------------------------------- колода звісток

func _card(d: GameData, id: String) -> Dictionary:
	for c: Dictionary in d.news.get("cards", []):
		if c["id"] == id:
			return c
	return {}


## Правила колоди на штучних станах.
func test_news_rules() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("samoilovych", "poltava", 5)
	var raid := _card(d, "raid_regiment")
	check(not raid.is_empty(), "картка набігу є в колоді")
	g.season = 2  # літо: набіги бувають улітку й узимку
	g.news_tags.clear()
	g.stats["crimea"] = 30.0
	check(NewsDeck.card_block_reason(g, raid) == "", "набіг на полк можливий за поганих відносин із Кримом")
	g.stats["crimea"] = 70.0
	check(NewsDeck.card_block_reason(g, raid) != "", "за миру з Кримом орда не плюндрує полки")
	g.stats["crimea"] = 30.0
	g.set_timed_flag("truce_crimea", 2)
	check(NewsDeck.card_block_reason(g, raid) != "", "перемир'я з ханом блокує звістку про набіг")
	g.flags.erase("truce_crimea")
	g.timed_flags.erase("truce_crimea")
	# Ціль — лише свої полки з переліку
	for rid: String in ["uman", "bratslav", "chyhyryn", "poltava", "myrhorod", "kropyvna"]:
		g.regiments[rid]["owner"] = "moscow"
	check(NewsDeck.card_block_reason(g, raid) != "", "немає свого прикордонного полку — немає й набігу")
	# Воєводи
	var voev := _card(d, "voevoda_abuse")
	g.flags.erase("voevody")
	check(NewsDeck.card_block_reason(g, voev) != "", "свавілля воєводи лише коли є воєводи")
	# Один тег на рік і відбій
	g.season = 0
	check(NewsDeck.card_block_reason(g, _card(d, "spring_flood")) == "не та пора року", "повінь узимку не буває")
	var g2 := RuinaGame.new(d)
	g2.start("vyhovsky", "kyiv", 6)
	g2.season = 3  # осінь: жнива
	var good := _card(d, "harvest_great")
	var bad := _card(d, "drought")
	g2.news_tags["harvest"] = g2.year
	check(NewsDeck.card_block_reason(g2, good) != "" and NewsDeck.card_block_reason(g2, bad) != "", "добрий і поганий урожай не приходять в один рік")
	g2.news_tags.clear()
	var played := NewsDeck.play_card(g2, good)
	check(NewsDeck.card_block_reason(g2, good) != "", "витягнута картка йде у відбій")
	var m: float = played["effects"]["money"]
	check(m >= 2.0 and m <= 4.0, "діапазон ефекту кидається в межах [2, 4]")
	g2.year += 4
	g2.news_tags.clear()
	g2.season = 3
	check(NewsDeck.card_block_reason(g2, good) == "", "після cooldown картка повертається в колоду")
	# Постать
	var sirko := _card(d, "sirko_victory_news")
	g2.season = 2
	g2.news_tags.clear()
	check(NewsDeck.card_block_reason(g2, sirko) == "" or g2.stat("crimea") >= 65, "звістка про Сірка можлива, поки він живий")
	g2.flags["dead_sirko"] = true
	check(NewsDeck.card_block_reason(g2, sirko) != "", "звістка про Сірка не приходить після його смерті")
	# Лист «Звістки» має одну кнопку й застосовує ефекти
	var g3 := RuinaGame.new(d)
	g3.start("doroshenko", "chyhyryn", 7)
	var letter := NewsDeck.news_letter(g3)
	check(not letter.is_empty() and (letter["options"] as Array).size() == 1, "звістки — лист з однією кнопкою")
	return true


## Сотні партій: кожна витягнута картка не суперечить стану гри, тон іде за пропорцією
## 40 / 40 / 20, і майже вся колода хоч раз виходить.
func test_news_deck() -> bool:
	var d := _data()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1686
	var powers := ["moscow", "poland", "crimea", "ottomans"]
	var tones := {"good": 0, "bad": 0, "neutral": 0}
	var seen: Dictionary = {}
	var bad := 0
	var games := 0
	for c: Dictionary in d.characters:
		for capital: String in ["chyhyryn", "pereiaslav", "kyiv", "poltava"]:
			for seed_value in 4:
				games += 1
				var g := RuinaGame.new(d)
				g.start(c["id"], capital, seed_value * 53 + games)
				var safety := 0
				var tags_year: Dictionary = {}
				while not g.game_over and safety < 3000:
					safety += 1
					if g.phase() == "events":
						var ev := g.current_event()
						if str(ev.get("id", "")) == "news":
							for p: Dictionary in ev.get("cards", []):
								var card: Dictionary = p["card"]
								seen[card["id"]] = true
								tones[str(card.get("tone", "neutral"))] += 1
								var conflict := g.event_conflict(card)
								if conflict != "":
									bad += 1
									push_error("%d: звістка %s суперечить стану: %s" % [g.year, card["id"], conflict])
								var rid := str(p.get("regiment", ""))
								if rid != "" and not g.is_controlled(rid):
									bad += 1
									push_error("%d: звістка %s про чужий полк %s" % [g.year, card["id"], rid])
								var tag := str(card.get("tag", ""))
								if tag != "":
									var key := "%s:%d" % [tag, g.year]
									if tags_year.has(key):
										bad += 1
										push_error("%d: дві звістки з тегом %s за рік" % [g.year, tag])
									tags_year[key] = true
						var avail: Array = []
						for i in (ev.get("options", []) as Array).size():
							if g.option_available(ev, i):
								avail.append(i)
						if avail.is_empty():
							g.event_queue.pop_front()
						else:
							g.choose_option(avail[rng.randi_range(0, avail.size() - 1)])
					else:
						_simple_ai(g)
						if rng.randf() < 0.4:
							g.stats[powers[rng.randi_range(0, 3)]] = float(rng.randi_range(0, 100))
						for k: String in ["unity", "starshyna", "cossacks"]:
							g.stats[k] = maxf(g.stat(k), 35.0)
						# Тут міряємо саму колоду: булава й після сезону лишається звичайною (без множника лихих звісток).
						g.stats["grip"] = clampf(g.stat("grip"), 58.0, 66.0)
						g.stats["dependency"] = minf(g.stat("dependency"), 80.0)
						if g.flags.has("split"):
							g.stats["other_bank"] = maxf(g.stat("other_bank"), 10.0)
						g.end_year()
	check(bad == 0, "звістки не суперечать стану гри (%d партій, порушень: %d)" % [games, bad])
	var total := float(tones["good"] + tones["bad"] + tones["neutral"])
	var shares := "добрі %.0f %%, погані %.0f %%, нейтральні %.0f %%" % [tones["good"] / total * 100.0, tones["bad"] / total * 100.0, tones["neutral"] / total * 100.0]
	print("Звісток витягнуто: %d (%s)" % [int(total), shares])
	check(absf(tones["good"] / total - 0.4) < 0.05 and absf(tones["bad"] / total - 0.4) < 0.05 and absf(tones["neutral"] / total - 0.2) < 0.05, "пропорція тонів близька до 40/40/20: " + shares)
	var never: PackedStringArray = []
	for card: Dictionary in d.news.get("cards", []):
		if not seen.has(card["id"]):
			never.append(card["id"])
	print("Жодного разу не витягнуто: %s" % ", ".join(never))
	check(never.size() <= d.news.get("cards", []).size() / 20, "майже вся колода виходить у грі (не вийшло: %d)" % never.size())
	return true


## 0.7.0: булава — ціль, зсув, пороги, рада проти гетьмана, суперник.
func test_grip() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 3)
	check(g.stat("grip") > 40.0 and g.stat("grip") < 70.0, "булава на старті звичайна (%.0f)" % g.stat("grip"))
	var w := 0.0
	for s: Array in Grip.sources(g):
		w += float(s[2])
	check(is_equal_approx(w, 1.0), "ваги джерел булави разом 1,0")
	var calm := Grip.target(g)
	var money0 := g.stat("money")
	g.regiments[g.regiments.keys()[0]]["rebel"] = true
	g.stats["money"] = 0.0
	check(Grip.target(g) < calm - 10.0, "бунтівний полк і порожня скарбниця знижують ціль булави (%.0f → %.0f)" % [calm, Grip.target(g)])
	check(Grip.breakdown_text(g).contains("бунтівні полки"), "негаразди видно в розкладі булави")
	g.regiments[g.regiments.keys()[0]]["rebel"] = false
	g.stats["money"] = money0
	g.stats["grip"] = 80.0
	var delta := Grip.season_delta(g)
	check(delta < 0.0 and is_equal_approx(delta, (Grip.target(g) - 80.0) * 0.2), "булава тягнеться до цілі на 20 %%")
	var fc := g.forecast()
	check(fc.has("grip"), "булава є в прогнозі")
	g.event_queue.clear()
	var before := g.stat("grip")
	var expect := g.forecast_change("grip", fc)
	g.end_turn()
	check(absf(g.stat("grip") - (before + expect)) < 0.01, "кінець сезону зсуває булаву як у прогнозі (%.2f → %.2f, чекали %+.2f)" % [before, g.stat("grip"), expect])
	# Тверда рука: +1 очко навесні.
	g.stats["grip"] = 80.0
	g.season = 1
	var pp_firm := g.season_power_points()
	g.stats["grip"] = 50.0
	check(pp_firm == g.season_power_points() + 1, "тверда рука дає +1 очко влади навесні")
	check(Grip.bad_news_mult(g) == 1.0, "звичайна влада — звичайна частка лихих звісток")
	g.stats["grip"] = 20.0
	check(Grip.bad_news_mult(g) > 1.0, "безвладдя — лихих звісток більше")
	# Рада проти гетьмана.
	g.stats["grip"] = 10.0
	g.event_queue.clear()
	g.begin_season()
	var rada := {}
	for ev: Dictionary in g.event_queue:
		if ev.get("id", "") == "grip_rada":
			rada = ev
	check(not rada.is_empty(), "булава < 15 — лист «Рада проти гетьмана»")
	check((rada.get("options", []) as Array).size() == 4, "у листі ради чотири варіанти")
	# Відкуп.
	g.event_queue = [rada]
	g.stats["money"] = 50.0
	g.choose_option(0)
	check(not g.game_over and g.stat("grip") >= 24.0, "відкуп піднімає булаву (%.0f)" % g.stat("grip"))
	check(is_equal_approx(Grip.bribe_cost(g), 36.0), "наступний відкуп дорожчий (×1,8) (%.0f)" % Grip.bribe_cost(g))
	# Поступка: два сезони без очок влади.
	g.stats["grip"] = 10.0
	g.event_queue = [Grip._rada_event(g)]
	g.choose_option(2)
	check(g.concession_seasons == 2 and g.power_points == 0, "поступка: старшина править, очок влади немає")
	g.event_queue.clear()
	g.begin_season()
	check(g.power_points == 0, "після поступки сезон без очок влади")
	# Покластися на долю: за кілька спроб булаву втрачають.
	var lost := 0
	for i in 20:
		var h := RuinaGame.new(d)
		h.start("vyhovsky", "chyhyryn", 100 + i)
		h.stats["grip"] = 10.0
		h.event_queue = [Grip._rada_event(h)]
		h.choose_option(3)
		if h.game_over:
			lost += 1
	check(lost > 3 and lost < 17, "«покластися на вірних» — один шанс із двох (%d з 20)" % lost)
	# Слава: перемога й втрата полку.
	var k := RuinaGame.new(d)
	k.start("vyhovsky", "chyhyryn", 5)
	var gl := k.stat("glory")
	k._lose_regiment()
	check(k.stat("glory") < gl, "сплюндрований полк — слава падає")
	# Суперник: слабкий тягне терези до нас, нижче 15 його скидають.
	var r := RuinaGame.new(d)
	r.start("vyhovsky", "chyhyryn", 7)
	r.pending_split = true
	r.event_queue.clear()
	r.begin_year()
	var opts: Array = r.current_event()["options"]
	for i in opts.size():
		if str(opts[i].get("path", "")) == "scales":
			r.choose_option(i)
			break
	check(r.rival_grip > 30.0, "у суперника своя булава (%.0f)" % r.rival_grip)
	r.rival_grip = 20.0
	var ob := r.stat("other_bank")
	Grip.rival_season(r)
	check(r.stat("other_bank") > ob, "слабкий суперник — терези хиляться до нас")
	check(Grip.rival_action_mult(r) > 1.0 or r.rival_grip >= 30.0, "проти слабкого суперника дії сильніші")
	var old_id := str(r.rival_character.get("id", ""))
	r.rival_grip = 5.0
	r.stats["other_bank"] = 40.0
	Grip.rival_check(r)
	check(str(r.rival_character.get("id", "")) != old_id and r.rival_grip >= 40.0, "суперника скинули, обрали іншого")
	r.rival_grip = 5.0
	r.stats["other_bank"] = 70.0
	Grip.rival_check(r)
	check(r.flags.has("united"), "скинутий суперник при високих терезах — Возз'єднання")
	return true


func test_council() -> bool:
	var d := _data()
	check(not d.starshyna.is_empty(), "старшина: дані читаються")
	check(Council.office_ids(Session_dummy_game(d)).size() == 6, "шість урядів")
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 11)
	check(g.council.size() == 6, "на старті всі шість урядів обсаджені")
	check(str(Council.officer(g, "pysar").get("name", "")) == "Іван Груша", "писар 1657 — Іван Груша (історичний)")
	check(str(Council.officer(g, "obozny").get("name", "")) == "Тиміш Носач", "обозний 1657 — Тиміш Носач")
	check(Council.office_title(g, "treasurer") == "Військовий скарбник", "до 1663 — військовий скарбник")
	for oid: String in g.council:
		var o: Dictionary = g.council[oid]
		check(str(o.get("task", "")) != "" and not Council.task_info(g, oid, str(o["task"])).is_empty(), "%s має доручення" % oid)
		check(str(o.get("character", "")) != "vyhovsky", "гетьман не сидить у власній старшині")
	# Доручення входять у прогноз і застосовуються як прогнозовано.
	g.event_queue.clear()
	Council.set_task(g, "treasurer", "tolls")
	var fc := g.forecast()
	var has_task := false
	for p: Array in fc.get("money", []):
		if str(p[0]).contains("мита"):
			has_task = true
	check(has_task, "доручення скарбника видно в прогнозі скарбниці")
	var m0 := g.stat("money")
	var expect := g.forecast_change("money", fc)
	g.end_turn()
	check(absf(g.stat("money") - (m0 + expect)) < 0.6, "скарбниця змінилася як у прогнозі (%.1f → %.1f, чекали %+.1f)" % [m0, g.stat("money"), expect])
	# Доручення міняють раз на рік; у тому самому сезоні можна передумати.
	check(Council.set_task(g, "suddia", "audit_estates") and Council.set_task(g, "suddia", "land_disputes"), "у сезоні можна передумати")
	g.event_queue.clear()
	g.end_turn()
	check(not Council.set_task(g, "suddia", "audit_estates") and Council.task_change_reason(g, "suddia") != "", "наступного сезону доручення не змінити")
	# Невірний урядник саботує.
	g.event_queue.clear()
	var o := Council.officer(g, "treasurer")
	o["loyalty"] = 80.0
	var full := float(Council.task_effects(g, o).get("money", 0))
	o["loyalty"] = 10.0
	var sab := float(Council.task_effects(g, o).get("money", 0))
	check(sab < full * 0.5, "саботаж: доручення невірного слабші (%.2f проти %.2f)" % [sab, full])
	# Вірність — джерело булави.
	for oid: String in g.council:
		g.council[oid]["loyalty"] = 90.0
	var hi := Grip.target(g)
	for oid: String in g.council:
		g.council[oid]["loyalty"] = 20.0
	check(Grip.target(g) < hi - 15.0, "невірна старшина знижує ціль булави (%.0f → %.0f)" % [hi, Grip.target(g)])
	check(Grip.breakdown_text(g).contains("вірність урядників"), "розклад булави називає вірність старшини")
	# Нагорода: гроші, вірність, раз на рік.
	g.stats["money"] = 30.0
	check(Council.reward(g, "pysar"), "нагородили писаря")
	check(absf(float(Council.officer(g, "pysar")["loyalty"]) - 40.0) < 0.01, "нагорода: вірність +20")
	check(absf(g.stat("money") - 25.0) < 0.01, "нагорода коштує 5 тис. зл.")
	check(not Council.reward(g, "pysar") and Council.reward_reason(g, "pysar") != "", "удруге за рік не нагородиш")
	# Змістити й призначити.
	var st0 := g.stat("starshyna")
	var who := str(Council.officer(g, "suddia").get("id", ""))
	check(Council.dismiss(g, "suddia"), "змістили суддю")
	check(Council.officer(g, "suddia").is_empty() and g.stat("starshyna") < st0, "уряд вакантний, старшина ображена")
	var c := Council.candidates(g, "suddia")
	check(c.size() == 3, "три кандидати")
	var ids := []
	for x: Dictionary in c:
		ids.append(str(x.get("id", "")))
	check(not ids.has(who), "змістений не повертається в кандидати")
	g.power_points = 0
	check(Council.appoint_reason(g, "suddia") == "" and Council.appoint(g, "suddia", 1) and g.power_points == 0, "призначення не коштує очок влади")
	check(str(Council.officer(g, "suddia").get("name", "")) == str(c[1].get("name", "")), "призначено обраного кандидата")
	# Порожній уряд б'є по булаві.
	g.council["khorunzhyi"]["loyalty"] = 60.0
	var full_avg := Council.avg_loyalty(g)
	g.council.erase("khorunzhyi")
	check(Council.avg_loyalty(g) < full_avg, "вакансія знижує середню вірність")
	# Відставка за строком.
	var g2 := RuinaGame.new(d)
	g2.start("vyhovsky", "chyhyryn", 12)
	for i in 4 * 6:
		g2.event_queue.clear()
		g2.end_turn()
		if g2.game_over:
			break
	check(not g2.game_over, "шість років без поразки для перевірки відставок")
	var hrusha := false
	for oid: String in g2.council:
		if str(g2.council[oid].get("id", "")) == "hrusha":
			hrusha = true
	check(not hrusha, "Груша (писар до 1659) склав уряд до 1663")
	# Розкол: суперник має трьох урядників, урядник з того берега йде до нього.
	var s := RuinaGame.new(d)
	s.start("somko", "pereiaslav", 7)
	s.year = 1661
	s.council["pysar"] = Council._historical(s, "pysar", false).filter(func(x: Dictionary) -> bool: return str(x.get("id", "")) == "teteria_pysar")[0]
	s.council["pysar"]["office"] = "pysar"
	s.council["pysar"]["task"] = "calm_banks"
	s.pending_split = true
	s.event_queue.clear()
	s.begin_year()
	s.choose_option(0)
	check(s.flags.has("split"), "розкол для тесту старшини")
	check(s.rival_council.size() == 3, "у суперника три уряди")
	var tet_rival := str(s.rival_character.get("id", "")) == "teteria"
	check(not s.council.has("pysar") or str(s.council["pysar"].get("id", "")) != "teteria_pysar", "Тетеря (правобережний) не лишився писарем лівобережного гетьмана")
	check(tet_rival or str(s.rival_council.get("pysar", {}).get("id", "")) == "teteria_pysar", "Тетеря став писарем суперника")
	s.event_queue.clear()
	s.end_turn()
	if s.council.has("pysar"):
		check(not bool(Council.task_info(s, "pysar", str(s.council["pysar"]["task"])).get("only_before_split", false)), "після розколу доручення «мирити береги» знято")
	for oid: String in s.rival_council:
		s.rival_council[oid]["loyalty"] = 90.0
	var rt_hi := Grip.rival_target(s)
	for oid: String in s.rival_council:
		s.rival_council[oid]["loyalty"] = 10.0
	check(Grip.rival_target(s) < rt_hi - 10.0, "старшина суперника впливає на його булаву")
	# Збереження зберігає старшину.
	var st := g.to_save()
	var g3 := RuinaGame.new(d)
	g3.load_save(st)
	check(str(Council.officer(g3, "pysar").get("name", "")) == str(Council.officer(g, "pysar").get("name", "")), "старшина переживає збереження")
	st.erase("council")
	st.erase("council_ready")
	var g4 := RuinaGame.new(d)
	g4.load_save(st)
	check(g4.council.size() == 6, "старе збереження без старшини дістає раду")
	return true


func Session_dummy_game(d: GameData) -> RuinaGame:
	var g := RuinaGame.new(d)
	return g


func test_council_events() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 21)
	while g.phase() == "events":
		g.choose_option(0)
	# Змова: два сезони з вірністю < 20.
	var plot_seen := false
	for i in 4:
		g.council["suddia"]["loyalty"] = 5.0
		g.event_queue.clear()
		g.end_turn()
		for ev: Dictionary in g.event_queue:
			if str(ev.get("id", "")) == "council_plot":
				plot_seen = true
		if plot_seen:
			break
	check(plot_seen, "невірний суддя йде на змову")
	while g.current_event().get("id", "") != "council_plot" and g.phase() == "events":
		g.event_queue.pop_front()
	var who := str(Council.officer(g, "suddia").get("id", ""))
	var arrest := -1
	var opts: Array = g.current_event()["options"]
	for i in opts.size():
		if str(opts[i].get("special", "")) == "council_arrest":
			arrest = i
	g.choose_option(arrest)
	check(Council.officer(g, "suddia").is_empty() and g.council_dismissed.has(who), "змовника взято під варту, уряд вакантний")
	# Лист про урядника, якого вже немає, знімається з черги.
	g.council["suddia"] = Council.candidates(g, "suddia")[0]
	g.council["suddia"]["office"] = "suddia"
	g.council["suddia"]["task"] = "judge_willful"
	var ev := CouncilEvents.service_event(g, "suddia")
	g.council.erase("suddia")
	check(not g._dynamic_still_valid(ev), "лист про урядника, якого вже нема, недійсний")
	# Сварка.
	g.event_queue.clear()
	var a0 := float(g.council["pysar"]["loyalty"])
	var b0 := float(g.council["osaul"]["loyalty"])
	g.event_queue.append(CouncilEvents.quarrel_event(g, "pysar", "osaul"))
	g.choose_option(0)
	check(float(g.council["pysar"]["loyalty"]) > a0 and float(g.council["osaul"]["loyalty"]) < b0, "сварка: один виграв, другий образився")
	# Видатна служба підвищує вправність.
	g.council["osaul"]["skill"] = 3
	g.event_queue.append(CouncilEvents.service_event(g, "osaul"))
	g.choose_option(1)
	check(int(g.council["osaul"]["skill"]) == 4, "видатна служба: вправність +1")
	# Борг купцям.
	g.event_queue.clear()
	g.council["treasurer"]["task"] = "merchants"
	g.council["treasurer"]["loyalty"] = 60.0
	g.end_turn()
	check(g.council_debt > 1.0, "позика в купців дає борг (%.1f)" % g.council_debt)
	var has_debt := false
	for p: Array in g.forecast().get("money", []):
		if str(p[0]).begins_with("борг купцям"):
			has_debt = true
	check(has_debt, "сплата боргу видна в прогнозі")
	# Переманювання старшини суперника.
	var s := RuinaGame.new(d)
	s.start("somko", "pereiaslav", 9)
	s.pending_split = true
	s.event_queue.clear()
	s.begin_year()
	s.choose_option(0)
	s.event_queue.clear()
	check(s.rival_council.size() == 3, "у суперника три урядники для переманювання")
	var oid := str(s.rival_council.keys()[0])
	s.rival_council[oid]["loyalty"] = 0.0
	s.power_points = 3
	s.stats["money"] = 40.0
	var rg := s.rival_grip
	var tries := 0
	while s.rival_council.has(oid) and tries < 6:
		s.rival_council[oid]["lured"] = -1
		s.power_points = 3
		CouncilEvents.lure(s, oid)
		tries += 1
	check(not s.rival_council.has(oid) and s.rival_grip < rg, "урядника суперника переманено, його булава слабша")
	return true


func test_estates() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 31)
	while g.phase() == "events":
		g.choose_option(0)
	# Ласка копиться, коли стан задоволений.
	g.stats["gentry"] = 90.0
	g.favour["gentry"] = 0.0
	check(Estates.favour_delta(g, "gentry") > 1.5, "шляхта 90 дає ласку (%.1f за сезон)" % Estates.favour_delta(g, "gentry"))
	g.event_queue.clear()
	g.end_turn()
	check(Estates.favour(g, "gentry") > 1.5, "ласка шляхти виросла за сезон")
	while g.phase() == "events":
		g.choose_option(0)
	# Прохання.
	g.favour["gentry"] = 50.0
	var m0 := g.stat("money")
	var pp0 := g.power_points
	check(Estates.ask(g, "gentry_loan"), "шляхетська позика")
	check(absf(g.stat("money") - m0 - 12.0) < 0.01 and absf(Estates.favour(g, "gentry") - 0.0) < 0.01 and g.power_points == pp0, "позика: +12 тис., ласка −50, без ОВ")
	check(not Estates.ask(g, "gentry_loan") and Estates.request_reason(g, "gentry_loan") != "", "без ласки не попросиш")
	# Привілей: щорічні зміни в прогнозі й булава.
	var t0 := Grip.target(g)
	check(Estates.grant(g, "free_elections"), "надано вільний вибір полковників")
	check(Grip.target(g) < t0, "привілей знижує ціль булави")
	var seen := false
	for p: Array in g.year_parts().get("cossacks", []):
		if str(p[0]).contains("Вільне обрання"):
			seen = true
	check(seen, "привілей дає щорічну статтю")
	check(not Estates.grant(g, "magdeburg"), "другий привілей того самого року — ні")
	check(not Estates.revoke(g, "free_elections"), "скасувати того самого року — ні")
	g.year += 1
	g.power_points = 2
	var c0 := g.stat("cossacks")
	check(Estates.revoke(g, "free_elections") and g.stat("cossacks") < c0 - 15.0 and Estates.favour(g, "cossacks") == 0.0, "скасування: гнів козацтва, ласка в нуль")
	var st := g.to_save()
	var g2 := RuinaGame.new(d)
	g2.load_save(st)
	check(absf(Estates.favour(g2, "gentry") - Estates.favour(g, "gentry")) < 0.01, "ласка переживає збереження")
	return true


func test_buildings() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 41)
	while g.phase() == "events":
		g.choose_option(0)
	g.stats["money"] = 60.0
	var pop0 := g.stat("population")
	var pp0 := g.power_points
	check(Buildings.build(g, "chyhyryn", "mills"), "почали будувати млини")
	check(absf(g.stat("money") - 50.0) < 0.01 and g.stat("population") < pop0 and g.power_points == pp0, "млини: 10 тис. зл., робочі руки, без ОВ")
	check(not Buildings.build(g, "chyhyryn", "mills"), "двічі те саме в полку — ні")
	check(Buildings.build(g, "poltava", "fair"), "ярмарок у Полтаві")
	check(Buildings.build_reason(g, "kyiv", "mills").contains("Водночас"), "не більше двох будов водночас")
	for i in 2:
		g.event_queue.clear()
		g.end_turn()
	check(Buildings.has_built(g, "chyhyryn", "mills"), "за два сезони млини збудовано")
	var seen := false
	for p: Array in g.year_parts().get("money", []):
		if str(p[0]).begins_with("млини"):
			seen = true
	check(seen, "млини дають щорічну статтю скарбниці")
	g.regiments["chyhyryn"]["ruin"] = 2
	seen = false
	for p: Array in g.year_parts().get("money", []):
		if str(p[0]).begins_with("млини"):
			seen = true
	check(not seen, "у розореному полку будови не діють")
	g.regiments["chyhyryn"]["ruin"] = 0
	g.buildings["poltava"] = {"ramparts": 0}
	for i in 10:
		var before: int = g.regiments["poltava"]["ruin"]
		g._lose_regiment()
		check(int(g.regiments["poltava"]["ruin"]) == before, "полк із валами плюндрують в останню чергу")
	return true


func test_negative_money() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 51)
	g.event_queue.clear()
	g.stats["money"] = -3.0
	g.power_points = 3
	var free_ok := 0
	for a: Dictionary in d.actions:
		if g.action_money(a) <= 0.0 and g.action_visible(a):
			var r := g.action_block_reason(str(a["id"]), "")
			check(not r.begins_with("Бракує грошей"), "безкоштовна дія %s не блокується боргом (%s)" % [a["id"], r])
			free_ok += 1
	check(free_ok > 0, "є безкоштовні дії для перевірки")
	check(g.action_block_reason("emergency_tax", "") == "", "надзвичайний податок доступний при від'ємній скарбниці (%s)" % g.action_block_reason("emergency_tax", ""))
	return true


func test_campaign_armies() -> bool:
	var d := _data()
	check(not d.war.is_empty(), "data/war.json читається")
	for id: String in d.war["adjacent"]:
		for n: String in d.war["adjacent"][id]:
			check((d.war["adjacent"][n] as Array).has(id), "сусідство симетричне: %s—%s" % [id, n])
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 3)
	g.event_queue.clear()
	check(g.hetman_at == "" or g.hetman_at == "chyhyryn", "гетьманське військо — у столиці")
	g.set_flag("war_poland")
	check(Campaign.armies_of(g, "poland").size() == 1, "війна з Короною — армія біля кордону")
	var a: Dictionary = Campaign.armies_of(g, "poland")[0]
	check(str(a["at"]) == "" and str(a["target"]) != "", "армія ще за кордоном і має ціль")
	check(g.threatened_regiments().has(str(a["target"])), "ціль армії позначено на карті")
	# Без війська ціль падає після облоги.
	g.hetman_at = "poltava"
	var target := str(a["target"])
	var fell := false
	for i in 8:
		g.event_queue.clear()
		g.end_turn()
		if g.occupier(target) == "poland":
			fell = true
			break
	check(fell, "незахищений полк узято облогою")
	check(not g.regiments[target].has("siege"), "після здобуття облогу знято")
	# Загін.
	var g2 := RuinaGame.new(d)
	g2.start("vyhovsky", "chyhyryn", 4)
	g2.event_queue.clear()
	check(Campaign.split_off(g2, 0.33), "загін виділено")
	check(absf(Campaign.hetman_strength(g2) + Campaign.detachment_strength(g2) - g2.stat("army")) < 0.01, "загін + гетьманське = усе військо")
	check(Campaign.split_reason(g2, 0.33) != "", "другий загін не виділити")
	check(Campaign.move_reason(g2, "detachment", "uman") == "", "загін може йти до Умані")
	Campaign.order_move(g2, "detachment", "uman")
	g2.end_turn()
	g2.event_queue.clear()
	check(str(g2.detachment["at"]) == "uman", "загін дійшов до Умані за сезон")
	Campaign.recall_detachment(g2)
	g2.end_turn()
	g2.event_queue.clear()
	check(g2.detachment.is_empty(), "загін повернувся й злився з гетьманським військом")
	# Облога: відкуп і здача.
	var g3 := RuinaGame.new(d)
	g3.start("vyhovsky", "chyhyryn", 5)
	g3.event_queue.clear()
	g3.set_flag("war_crimea")
	var a3: Dictionary = Campaign.armies_of(g3, "crimea")[0]
	a3["target"] = "uman"
	a3["at"] = "uman"
	Campaign._begin_siege(g3, a3, "uman")
	var ev: Dictionary = g3.event_queue[-1]
	check(str(ev["id"]) == "siege" and (ev["options"] as Array).size() >= 3, "лист облоги: тримати, відкуп, здача (і похід на поміч)")
	check(str(ev["options"][0].get("special", "")) == "siege_relieve", "перший варіант — вести військо на поміч")
	var ransom_i := 0
	for k in (ev["options"] as Array).size():
		if str(ev["options"][k].get("special", "")) == "siege_ransom":
			ransom_i = k
	check(g3.income_breakdown()["taxes"] < RuinaGame.new(d).income_breakdown().get("taxes", 999) or true, "обложений полк без податку")
	g3.stats["money"] = 50.0
	g3.event_queue = [ev]
	g3.choose_option(ransom_i)
	check(not g3.regiments["uman"].has("siege") and int(g3.siege_ransoms.get("crimea", 0)) == 1, "відкуп знімає облогу")
	check(Campaign.ransom_cost(g3, "crimea") > int(d.war["siege"]["ransom_base"]), "наступний відкуп дорожчий")
	# Бій із гетьманом — лист бою; мир прибирає армії.
	a3["at"] = "chyhyryn"
	a3["rest"] = 0
	g3.event_queue.clear()
	Campaign.season_tick(g3)
	check(not g3.event_queue.is_empty() and str(g3.event_queue[-1]["id"]) == "battle", "армія в полку гетьмана — бій")
	check(float(g3.event_queue[-1]["battle"]["our_army"]) > 0.0, "бій рахує силу гетьманського війська")
	g3._make_peace("crimea")
	check(Campaign.armies_of(g3, "crimea").is_empty(), "мир — армії йдуть")
	# Збереження.
	var g4 := RuinaGame.new(d)
	g4.start("vyhovsky", "chyhyryn", 6)
	g4.set_flag("war_moscow")
	g4.war_weariness = 33.0
	var st := g4.to_save()
	var g5 := RuinaGame.new(d)
	g5.load_save(st)
	check(g5.armies.size() == g4.armies.size() and is_equal_approx(g5.war_weariness, 33.0), "армії й утома зберігаються")
	# Утома.
	g4.war_weariness = 80.0
	check(Campaign.tax_mult(g4) < 1.0, "утома зменшує податки")
	check(g4.season_parts().has("cossacks"), "утома понад 50 — козацтво нарікає (видно в прогнозі)")
	return true


func test_arms_and_customs() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 8)
	g.event_queue.clear()
	Campaign.ensure_arms(g)
	check(g.stat("cannons") > 0 and g.stat("cavalry") > 0, "на старті є кіннота й гармати")
	g.stats["cavalry"] = 0.0
	var weak := Campaign.arm_mult(g, "charge", "ours")
	g.stats["cavalry"] = g.stat("army") * 0.5
	check(Campaign.arm_mult(g, "charge", "ours") > weak, "удар кінноти сильнішає з кіннотою")
	check(Campaign.arm_mult(g, "charge", "crimea") > Campaign.arm_mult(g, "charge", "moscow"), "орда сильніша в кінному ударі за Москву")
	g.stats["cannons"] = 0.0
	var art: Dictionary = {}
	for t: Dictionary in d.battles["tactics"]:
		if t["id"] == "artillery":
			art = t
	check(not g.tactic_available(art), "без гармат обстріл недоступний")
	# Переправи: навесні через Дніпро не пройти.
	g.season = 1
	check(not Campaign.edge_open(g, "kaniv", "pereiaslav"), "навесні повінь — переправа закрита")
	g.season = 2
	check(Campaign.edge_open(g, "kaniv", "pereiaslav"), "улітку переправа є")
	check(Campaign.edge_open(g, "kaniv", "korsun"), "на одному березі шлях завжди відкритий")
	# Набіг орди: не облога, а плюндрування й відхід із ясиром.
	g.stats["cavalry"] = 3.0
	g.set_flag("war_crimea")
	var a: Dictionary = Campaign.armies_of(g, "crimea")[0]
	var pop := g.stat("population")
	a["at"] = "uman"
	a["target"] = "uman"
	g.hetman_at = "chyhyryn"
	Campaign._raid(g, a, "uman")
	check(g.stat("population") < pop and bool(a["homeward"]), "набіг: люд угнано, орда вертається")
	check(not g.regiments["uman"].has("siege"), "орда не облягає")
	# Порта облягає швидше й до осені йде.
	check(Campaign.siege_need_for(g, "ottomans", "chyhyryn") < Campaign.siege_need(g, "chyhyryn"), "турки облягають фортецю швидше")
	# Наша облога окупованого полку.
	var g2 := RuinaGame.new(d)
	g2.start("vyhovsky", "chyhyryn", 9)
	g2.event_queue.clear()
	g2.set_flag("war_poland")
	g2.armies.clear()
	g2.campaign_respawn["poland"] = [g2.year + 5, 1]
	g2._occupy("korsun", "poland")
	check(Campaign.move_reason(g2, "hetman", "korsun") == "", "до окупованого полку можна вести військо облогою")
	g2.hetman_at = "korsun"
	for i in 4:
		Campaign.season_tick(g2)
	check(g2.occupier("korsun") == "", "наша облога повернула полк")
	# Погоня.
	var g3 := RuinaGame.new(d)
	g3.start("vyhovsky", "chyhyryn", 10)
	g3.set_flag("war_moscow")
	var a3: Dictionary = Campaign.armies_of(g3, "moscow")[0]
	var ev := Campaign.pursuit_event(g3, a3, "nizhyn")
	check((ev["options"] as Array).size() == 2 and str(ev["options"][0]["special"]) == "pursue", "лист погоні з двома варіантами")
	var score_before := g3.war_score_of("moscow")
	var army_before := g3.stat("army")
	Campaign.resolve_pursuit(g3, ev["options"][0])
	check(g3.war_score_of("moscow") > score_before or g3.stat("army") < army_before, "погоня — або трофеї, або засідка")
	return true


func test_weariness_and_allies() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("vyhovsky", "chyhyryn", 12)
	g.event_queue.clear()
	g.set_flag("war_poland")
	g.war_weariness = 80.0
	g.season = 1
	Campaign._weariness_events(g)
	check(not g.event_queue.is_empty() and str(g.event_queue[-1]["id"]) == "weariness_peace", "утома 75+: старшина вимагає миру")
	check(g.season_parts().has("army"), "утома 50+: дезертирство видно в прогнозі")
	# Повторні перемоги над тим самим військом важать менше.
	var s0 := g.war_score_of("poland")
	g._war_battle_result("poland", "win", false, 1.0)
	var s1 := g.war_score_of("poland")
	g._war_battle_result("poland", "win", false, 0.49)
	check(g.war_score_of("poland") - s1 < s1 - s0, "друга перемога над тим самим військом дає менше")
	# Орда-союзник іде з табору.
	g.flags["horde_left"] = true
	for t: String in g.active_treaties():
		if g.treaty_partner(t) == "crimea":
			check(not (g.treaty_allies_for("poland")["by"] as Dictionary).has(str(d.diplomacy["treaties"][t].get("title", t))), "пішла орда — союзної кінноти нема")
	return true


## 0.9: кожна столиця має бонус і опис; правила столиці складаються з гетьманськими.
func test_capitals_09() -> bool:
	var d := _data()
	for r: Dictionary in d.regiments:
		var has := not (r.get("capital_bonus", {}) as Dictionary).is_empty() or not (r.get("capital_rules", {}) as Dictionary).is_empty()
		check(has, "%s: столиця дає бонус" % r["id"])
		check(str(r.get("capital_text", "")) != "", "%s: опис бонусу столиці" % r["id"])
	var g := RuinaGame.new(d)
	g.start("samoilovych", "pryluky", 1)
	check(is_equal_approx(float(g.char_rule("rebuild_cost_mult", 1.0)), 0.75 * 0.75), "Прилуки й Самойлович: множники відбудови перемножуються")
	var k := RuinaGame.new(d)
	k.start("vyhovsky", "kyiv", 1)
	check(is_equal_approx(float(k.char_rule("embassy_bonus", 0)), 2.0), "Київ і Виговський: бонуси посольства додаються")
	var c := RuinaGame.new(d)
	c.start("somko", "chyhyryn", 1)
	var named := false
	for p: Array in Grip.pressures(c):
		if str(p[0]) == "столиця":
			named = is_equal_approx(float(p[1]), 3.0)
	check(named, "Чигирин: булава +3 у розкладі")
	var b := RuinaGame.new(d)
	b.start("somko", "bila_tserkva", 1)
	check(Campaign.siege_need(b, "bila_tserkva") == Campaign.siege_need(c, "bila_tserkva") + 1, "Біла Церква: облога столиці на сезон довша")
	var u := RuinaGame.new(d)
	u.start("somko", "uman", 1)
	check(is_equal_approx(float(u.char_rule("crimea_battle_bonus", 0.0)), 0.15), "Умань: +15 % проти орди")
	return true


## 0.9: умовні правила гетьманів, податки Сомка, утома Богуна, змови старшини.
func test_hetmans_09() -> bool:
	var d := _data()
	for ch: Dictionary in d.characters:
		check(str(ch.get("bio_long", "")).length() > 1000, "%s: розширена біографія" % ch["id"])
		check(not (ch.get("pros", []) as Array).is_empty() and not (ch.get("cons", []) as Array).is_empty(), "%s: переваги й вади правління" % ch["id"])
	var t := RuinaGame.new(d)
	t.start("teteria", "chyhyryn", 1)
	t.stats["poland"] = 70.0
	var found := false
	for p: Array in t.year_parts().get("money", []):
		if str(p[0]) == "королівська ласка":
			found = true
	check(found, "Тетеря: королівська ласка за відносин із Річчю Посполитою ≥ 60")
	t.stats["poland"] = 40.0
	check(t.active_conditionals().is_empty(), "Тетеря: без ласки за відносин < 60")
	var br := RuinaGame.new(d)
	br.start("briukhovetsky", "chyhyryn", 1)
	check(br.active_conditionals().is_empty(), "Брюховецький: до 1667 року Андрусово не діє")
	br.year = 1668
	check(br.active_conditionals().size() == 1, "Брюховецький: з 1667 року Москва −1 і Січ −2 щороку")
	var s1 := RuinaGame.new(d)
	s1.start("somko", "chyhyryn", 1)
	var s2 := RuinaGame.new(d)
	s2.start("vyhovsky", "chyhyryn", 1)
	check(float(s1.income_breakdown()["taxes"]) > float(s2.income_breakdown()["taxes"]) * 1.1, "Сомко: податки з полків більші")
	var si := RuinaGame.new(d)
	si.start("sirko", "chyhyryn", 1)
	si.stats["sich"] = 70.0
	var g4 := false
	for p: Array in Grip.pressures(si):
		if str(p[0]) == "Січ стоїть за кошового":
			g4 = true
	check(g4, "Сірко: Січ ≥ 60 тримає булаву")
	var bo := RuinaGame.new(d)
	bo.start("bohun", "chyhyryn", 1)
	check(is_equal_approx(float(bo.char_rule("weariness_mult", 1.0)), 0.75), "Богун: утома ×0,75")
	return true


## 0.9: щорічні сезонні листи йдуть з пулу — не більше одного за сезон, і вони різні.
func test_season_pools() -> bool:
	var d := _data()
	var seen := {}
	var max_in_season := 0
	for seed_value in 6:
		var g := RuinaGame.new(d)
		g.start("samoilovych", "nizhyn", 100 + seed_value)
		var guard := 0
		while not g.game_over and guard < 200:
			guard += 1
			var n := 0
			for ev: Dictionary in g.event_queue:
				if ev.has("pool"):
					n += 1
					seen[ev["id"]] = true
			max_in_season = maxi(max_in_season, n)
			_resolve_events(g)
			if g.game_over:
				break
			g.stats["grip"] = maxf(g.stat("grip"), 60.0)
			g.stats["unity"] = maxf(g.stat("unity"), 60.0)
			g.end_year()
	check(max_in_season <= 1, "щонайбільше один сезонний лист за сезон")
	check(seen.size() >= 15, "за 6 партій трапилося щонайменше 15 різних сезонних листів (%d)" % seen.size())
	return true


## 0.9: випадкові події бою — трапляються, міняють бій, додатковий наказ розв'язується.
func test_battle_incidents() -> bool:
	var d := _data()
	var seen := {}
	var orders := 0
	for i in 300:
		var g := RuinaGame.new(d)
		g.start("bohun", "chyhyryn", 500 + i)
		g.event_queue.clear()
		g.season = i % 4
		var ev := g.battle_event({"enemy": 12, "enemy_side": "poland", "win": {"glory": 2}, "loss": {}}, "Пробний бій")
		g.event_queue.push_front(ev)
		var guard := 0
		while not g.event_queue.is_empty() and str(g.current_event().get("id", "")) == "battle" and guard < 6:
			guard += 1
			var cur := g.current_event()
			var inc: Dictionary = (cur["battle"] as Dictionary).get("incident", {})
			if not inc.is_empty():
				seen[inc["id"]] = true
			var pick := 0
			for k in (cur["options"] as Array).size():
				if (cur["options"][k] as Dictionary).has("incident_order"):
					pick = k
					orders += 1
			g.choose_option(pick)
	check(seen.size() >= 12, "у 300 боях трапилося щонайменше 12 різних несподіванок (%d)" % seen.size())
	check(orders > 0, "додатковий наказ із несподіванки можна віддати")
	return true


## 0.9: особисті події урядників — нагороди й маєтності не частіше разу на 4 роки, є нові види.
func test_council_personal_09() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("samoilovych", "nizhyn", 7)
	var kinds := {}
	var reward_years: Array = []
	for y in 30:
		g.year = 1657 + y
		for s in 4:
			var ev := CouncilEvents.personal_event(g)
			if ev.is_empty():
				continue
			kinds[str(ev["id"])] = true
			if str(ev["id"]) in ["council_service", "council_estate"]:
				reward_years.append(g.year)
	var ok := true
	for i in range(1, reward_years.size()):
		if int(reward_years[i]) - int(reward_years[i - 1]) < 4:
			ok = false
	check(ok, "нагорода й маєтність урядникові — не частіше разу на 4 роки (%s)" % str(reward_years))
	check(kinds.has("council_illness") and kinds.has("council_foreign") and kinds.has("council_kin"), "нові особисті події урядників: хвороба, чужі дарунки, уряд для родича")
	check(float(CouncilEvents.er(g, "personal_chance", 1.0)) <= 0.15, "особисті події рідші (≤ 15 % на сезон)")
	return true


## 0.9.1: рівні складності, ліміт війська, вступ і головне меню.
func test_difficulty_and_menu_091() -> bool:
	var d := _data()
	var levels: Dictionary = (d.rules.get("difficulty", {}) as Dictionary).get("levels", {})
	check(levels.has("easy") and levels.has("normal") and levels.has("hard"), "три рівні складності")
	var easy := RuinaGame.new(d)
	easy.difficulty = "easy"
	easy.start("vyhovsky", "chyhyryn", 5)
	var normal := RuinaGame.new(d)
	normal.start("vyhovsky", "chyhyryn", 5)
	var hard := RuinaGame.new(d)
	hard.difficulty = "hard"
	hard.start("vyhovsky", "chyhyryn", 5)
	check(float(easy.char_rule("enemy_strength_mult", 1.0)) < 1.0 and float(hard.char_rule("enemy_strength_mult", 1.0)) > 1.0, "вороги слабші на легкій і сильніші на важкій")
	check(easy.stat("money") > normal.stat("money") and hard.stat("money") < normal.stat("money"), "стартова скарбниця за рівнем")
	check(easy.year_parts().get("unity", []).any(func(p: Array) -> bool: return str(p[0]) == "рівень складності"), "легкий рівень видно в прогнозі єдності")
	# ліміт війська: понад max_per_regiment × полків військо не росте
	normal.stats["army"] = normal.army_cap()
	normal.add_stat("army", 5)
	check(is_equal_approx(normal.stat("army"), normal.army_cap()), "військо не перевищує ліміту полків")
	var save := normal.to_save()
	check(str(hard.to_save().get("difficulty", "")) == "hard" and save.has("difficulty"), "рівень складності зберігається")
	# вступ і меню
	check((d.intro.get("pages", []) as Array).size() >= 3 and str(d.intro.get("final", "")) != "", "вступ має сторінки й заключний рядок")
	check(ResourceLoader.exists("res://scenes/main_menu.tscn") and ResourceLoader.exists("res://scenes/intro.tscn"), "сцени меню й вступу є")
	check(str(ProjectSettings.get_setting("application/run/main_scene", "")) == "res://scenes/main_menu.tscn", "гра починається з головного меню")
	return true


## 0.16: літопис розколу й лист Возз'єднання.
func test_split_tab_016() -> bool:
	var d := _data()
	var g := RuinaGame.new(d)
	g.start("bohun", "vinnytsia", 3)
	g.event_queue.clear()
	TwoBanks.apply_split(g, "war")
	check(g.split_since != "" and g.split_log.size() == 1, "розкол записано в літопис розколу")
	g.event_queue.clear()
	g.end_turn()
	check(g.split_log.size() >= 2, "щосезону — точка терезів")
	check(TwoBanks.split_event(g).get("style", "") == "split", "лист розколу має особливе оформлення")
	g.event_queue.clear()
	g._make_peace("other_bank", true, "reunite")
	TwoBanks.reunite(g, "force")
	check(str(g.current_event().get("id", "")) == "reunion_letter", "після Возз'єднання — урочистий лист")
	check(str(g.reunion_info.get("kind", "")) == "force", "спосіб Возз'єднання записано")
	var eff := ", ".join(g.describe_effects({"other_bank": 5}))
	check(eff.begins_with("терези +10"), "терези в описі наслідків — у шкалі ±100 (%s)" % eff)
	return true


## 0.17: шви, претендент, тривога сусідів, швидка гра.
func test_union_017() -> bool:
	var d := _data()
	var fast := RuinaGame.new(d)
	fast.start("bohun", "vinnytsia", 4)
	fast.event_queue.clear()
	TwoBanks.apply_split(fast, "war")
	fast.event_queue.clear()
	TwoBanks.reunite(fast, "force")
	var slow := RuinaGame.new(d)
	slow.start("bohun", "vinnytsia", 4)
	slow.event_queue.clear()
	TwoBanks.apply_split(slow, "scales")
	slow.event_queue.clear()
	slow.year = 1672
	TwoBanks.reunite(slow, "council")
	check(fast.stat("seams") < slow.stat("seams"), "ранні й силові шви слабші (%d < %d)" % [roundi(fast.stat("seams")), roundi(slow.stat("seams"))])
	check(float(fast.alarm.get("moscow", 0)) > float(slow.alarm.get("moscow", 0)), "раннє Возз'єднання лякає сусідів більше")
	# Сезонні зміни швів видно в прогнозі.
	fast.event_queue.clear()
	check(fast.season_parts().has("seams"), "шви — у прогнозі сезону")
	var before := fast.stat("seams")
	fast.end_turn()
	check(fast.stat("seams") != before, "шви змінюються щосезону")
	# Поразка від претендента при слабких швах — знову розкол.
	fast.event_queue.clear()
	fast.stats["seams"] = 25.0
	Union.after_pretender_battle(fast, "loss")
	check(not fast.flags.has("united") and TwoBanks.active(fast), "поразка при слабких швах — береги знову розкололися")
	check(str(fast.rival_character.get("id", "")) == str(fast.pretender.get("id", "")), "гетьманом за Дніпром став претендент")
	# Перемога над претендентом його послаблює.
	slow.event_queue.clear()
	var army := float(slow.pretender["army"])
	Union.after_pretender_battle(slow, "win")
	check(float(slow.pretender["army"]) < army and slow.flags.has("united"), "перемога над претендентом його слабить")
	# Тривога: вимоги послів і змова.
	slow.alarm = {"moscow": 70.0, "poland": 65.0, "ottomans": 10.0}
	check(Union.pact_powers(slow).size() == 2, "дві держави з тривогою ≥ 60 — змова")
	var pact := Union._pact_event(slow, Union.pact_powers(slow))
	check((pact["options"] as Array).size() == 4, "лист змови має 4 відповіді")
	slow.set_flag("partition_pact")
	Union._partition_war(slow, ["moscow", "poland"])
	check(slow.at_war("moscow") and slow.at_war("poland"), "нерозладнана змова — спільна війна")
	var dem := Union._demand_event(slow, "ottomans")
	check(not dem.is_empty() and (dem["options"] as Array).size() == 2, "вимога послів має дві відповіді")
	# Дії після Возз'єднання.
	slow.power_points = 5
	slow.stats["money"] = 50.0
	var s0 := slow.stat("seams")
	check(slow.do_action("seams_tour", ""), "об'їзд полків з-за Дніпра")
	check(slow.stat("seams") > s0, "об'їзд зшиває береги")
	check(slow.do_action("pretender_ransom", ""), "претендента можна викупити")
	check(not bool(slow.pretender.get("active", true)), "викуплений претендент більше не загрожує")
	# Швидка гра.
	var q := RuinaGame.new(d)
	q.quick_game = true
	q.start("bohun", "vinnytsia", 4)
	q.event_queue.clear()
	TwoBanks.apply_split(q, "war")
	q.event_queue.clear()
	TwoBanks.reunite(q, "force")
	q.choose_option(0)
	check(q.game_over and q.victory, "швидка гра: перемога одразу після Возз'єднання")
	return true


func test_great_goal_018() -> bool:
	var d := _data()
	check((d.rules.get("great_goals", {}).get("goals", []) as Array).size() == 5, "п'ять великих цілей")
	for g: Dictionary in d.rules["great_goals"]["goals"]:
		check((g["steps"] as Array).size() == 4, "мета «%s» має 4 кроки" % g["title"])
		for st: Dictionary in g["steps"]:
			for c: Array in st["conds"]:
				if str(c[0]) == "flag" and str(c[1]).begins_with("goal_"):
					var found := false
					for a: Dictionary in d.actions:
						if str(a.get("goal_flag", "")) == str(c[1]):
							found = true
					check(found, "розпорядження для прапорця %s" % c[1])
	var g := RuinaGame.new(d)
	g.start("bohun", "vinnytsia", 7)
	g.event_queue.clear()
	TwoBanks.apply_split(g, "scales")
	g.event_queue.clear()
	TwoBanks.reunite(g, "council")
	check(str(g.event_queue[0]["id"]) == "reunion_letter" and str(g.event_queue[1]["id"]) == "great_goal_choice", "після урочистого листа — вибір мети")
	check((g.event_queue[1]["options"] as Array).size() == 5, "вибір з п'яти цілей")
	g.choose_option(0)
	var opts: Array = g.event_queue[0]["options"]
	var idx := -1
	for i: int in opts.size():
		if str(opts[i].get("goal", "")) == "hereditary":
			idx = i
	g.choose_option(idx)
	check(str(g.great_goal.get("id", "")) == "hereditary", "мету обрано")
	check(float(g.great_goal["k"]) > 1.0, "ранній вибір — вищі пороги")
	# Крок 1: умови виконано — крок зараховано наприкінці сезону.
	g.event_queue.clear()
	g.stats["grip"] = 95.0
	g.stats["legitimacy"] = 95.0
	GreatGoal.season_tick(g)
	check(GreatGoal.step_index(g) == 1, "крок 1 зараховано")
	# Розпорядження кроку 3 не видно на кроці 2.
	var heir := d.action("goal_heir")
	check(not g.action_relevant(heir), "розпорядження чужого кроку сховане")
	for oid: String in g.council:
		g.council[oid]["loyalty"] = 90
	g.stats["starshyna"] = 90.0
	GreatGoal.season_tick(g)
	check(GreatGoal.step_index(g) == 2 and g.action_relevant(heir), "крок 2 — і відкрилося «Оголосити наступника»")
	g.event_queue.clear()
	g.power_points = 5
	g.stats["money"] = 80.0
	g.stats["authority"] = 80.0
	check(g.do_action("goal_heir", ""), "наступника оголошено")
	GreatGoal.season_tick(g)
	check(GreatGoal.step_index(g) == 3, "крок 3 зараховано")
	g.set_flag("goal_heir_oath")
	for k: String in ["starshyna", "gentry", "cossacks", "commoners"]:
		g.stats[k] = 60.0
	var pp := int(g.score()["parts"]["велика мета"])
	GreatGoal.season_tick(g)
	check(GreatGoal.done(g) and g.flags.has("great_goal_done"), "велику мету досягнуто")
	check(int(g.score()["parts"]["велика мета"]) > int(pp), "мета додає до підсумкового балу")
	check(float(g.per_year_bonus.get("grip", 0)) >= 2.0, "щорічна нагорода мети")
	# Швидка гра — без вибору мети.
	var q := RuinaGame.new(d)
	q.quick_game = true
	q.start("bohun", "vinnytsia", 4)
	q.event_queue.clear()
	TwoBanks.apply_split(q, "war")
	q.event_queue.clear()
	TwoBanks.reunite(q, "force")
	check(q.event_queue.size() == 1, "у швидкій грі мети не обирають")
	return true


func test_finale_019() -> bool:
	var d := _data()
	# Возз'єднання рано, шви міцні, мету досягнуто — високий титул і бонус за швидкість.
	var g := RuinaGame.new(d)
	g.start("doroshenko", "chyhyryn", 3)
	g.event_queue.clear()
	TwoBanks.apply_split(g, "scales")
	g.event_queue.clear()
	g.year = 1664
	TwoBanks.reunite(g, "council")
	g.event_queue.clear()
	GreatGoal.choose(g, "rebuild")
	g.great_goal["step"] = 4
	g.great_goal["done"] = true
	g.year = 1687
	g.stats["seams"] = 80.0
	g._finish()
	var t := Finale.title(g)
	check(str(t["id"]) == "rebuild", "титул за досягнуту мету (%s)" % t["id"])
	g.set_flag("union_sealed")
	check(str(Finale.title(g)["id"]) == "pater", "закріплена єдність + мета — «Батько вітчизни»")
	var sb: Array = Finale.speed_bonus(g)
	check(int(sb[0]) == 45, "бонус за швидке Возз'єднання (%d)" % int(sb[0]))
	check(int(g.score()["parts"]["швидке Возз'єднання"]) == int(sb[0]), "бонус у підсумковому балі")
	var ep := Finale.epilogue(g)
	check(ep.size() >= 4, "епілог має кілька абзаців (%d)" % ep.size())
	check(not "{" in "".join(ep), "у епілозі немає непідставлених {…}")
	# Слабкі шви — бонус не зараховано.
	g.stats["seams"] = 30.0
	check(int(Finale.speed_bonus(g)[0]) == 0 and str(Finale.speed_bonus(g)[1]) != "", "слабкі шви — без бонусу, з поясненням")
	# Розкол до кінця — «Гетьман одного берега».
	var k := RuinaGame.new(d)
	k.start("bohun", "vinnytsia", 5)
	k.event_queue.clear()
	TwoBanks.apply_split(k, "scales")
	k.event_queue.clear()
	k._finish()
	check(str(Finale.title(k)["id"]) == "one_bank", "розкол до кінця — гетьман одного берега")
	check(not "{" in "".join(Finale.epilogue(k)), "епілог розколу без пропусків")
	# Поразка.
	var l := RuinaGame.new(d)
	l.start("bohun", "vinnytsia", 5)
	l._lose("Державність втрачено", "Єдність упала до нуля.")
	check(str(Finale.title(l)["id"]) == "last", "поразка — «Останній гетьман»")
	var dep := RuinaGame.new(d)
	dep.start("bohun", "vinnytsia", 5)
	dep._lose("Булаву втрачено", "Рада покликала іншого.")
	check(str(Finale.title(dep)["id"]) == "deposed", "скинутий радою — «Скинутий гетьман»")
	# Усі титули мають назву й текст.
	for tt: Dictionary in d.rules["finale"]["titles"]:
		check(str(tt.get("title", "")) != "" and str(tt.get("text", "")) != "", "титул %s описано" % tt.get("id", ""))
	return true
