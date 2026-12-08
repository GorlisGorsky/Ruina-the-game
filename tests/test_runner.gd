extends SceneTree
## Тести без вікна. Запуск:
##   godot --headless --path . --script res://tests/test_runner.gd
## Код виходу 0 — усе гаразд, 1 — щось зламалось.

var passed := 0
var failed := 0


func _initialize() -> void:
	for t: String in ["test_data_loads", "test_start_values", "test_actions", "test_full_games", "test_split_and_union", "test_windows", "test_event_variety", "test_battles", "test_campaign_and_authority", "test_wars_and_treaties", "test_rival_turn", "test_reasons", "test_descriptions", "test_occupation", "test_rebellion", "test_consistency_rules", "test_event_consistency", "test_forecast", "test_hetmans", "test_history_and_score", "test_diplomacy", "test_same_year_peace", "test_war_goals_and_terms", "test_seasons", "test_saves", "test_news_rules", "test_news_deck", "test_two_banks"]:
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
	check(d.regiments.size() == 16, "16 полків")
	check(d.events.size() >= 14, "щонайменше 14 подій")
	check(not d.event("split").is_empty(), "є подія розколу")
	var banks := {"right": 0, "left": 0}
	for r: Dictionary in d.regiments:
		banks[r["bank"]] += 1
	check(banks["right"] == 9 and banks["left"] == 7, "9 полків правого берега, 7 лівого")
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
	var g2 := RuinaGame.new(_data())
	g2.start("samoilovych", "nizhyn", 1)
	check(is_equal_approx(float(g2.per_year_bonus.get("money", 0)), 8.0), "Самойлович +5 і Ніжин +3 грошей щороку")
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
	var g := RuinaGame.new(_data())
	g.start("vyhovsky", "kyiv", 5)
	g.pending_split = true
	g.event_queue.clear()
	g.begin_year()
	check(g.current_event().get("id", "") == "split", "розкол стоїть першим у черзі")
	g.choose_option(0)
	check(g.flags.has("split"), "розкол стався")
	check(g.own_regiment_count() == 9, "Київ — правий берег: 9 полків")
	check(is_equal_approx(g.stat("other_bank"), 40.0), "визнання де-факто: інший берег 40")
	check(not g.rival_character.is_empty() and g.rival_character["id"] != "vyhovsky", "суперник — інший персонаж")
	# Умови унії виконано — рада має шанс
	g.stats["other_bank"] = 100.0
	g.stats["authority"] = 60.0
	g.stats["moscow"] = 80.0
	var united := false
	for i in 20:
		if g.flags.has("united"):
			break
		g.stats["other_bank"] = 100.0
		g.stats["authority"] = 60.0
		g.stats["moscow"] = 80.0
		g.event_queue = [g.data.event("union_chance")]
		g.choose_option(0)
	united = g.flags.has("united")
	check(united, "унія можлива за виконаних умов")
	check(g.own_regiment_count() == 16, "після унії всі 16 полків під булавою")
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
	var plan := ["general_council", "both_banks_council", "sich_pay", "commoners_decree", "elders_council"]
	for id: String in plan:
		g.do_action(id)
	if g.flags.has("split"):
		g.do_action("embassy", "other_bank")
	g.do_action("embassy", "poland")


func test_windows() -> bool:
	var d := _data()
	var windows := ["internal", "foreign", "military", "economy"]
	for a: Dictionary in d.actions:
		check(windows.has(a.get("window", "")), "%s розкладено по вікну" % a["id"])
	check((d.windows.get("tabs", []) as Array).size() == 5, "5 вкладок")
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
	# Тактика, що б'є задум ворога, зсуває лінію на нашу користь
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
	check(g.do_action("campaign", rival_ids[0]), "похід на полк суперника")
	check(g.current_event().get("id", "") == "battle", "похід — це бій")
	_fight(g, 0)
	if g.last_battle["outcome"] == "win":
		check(g.regiments[rival_ids[0]]["owner"] == RuinaGame.PLAYER, "перемога — полк наш")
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
	var rivals: Array = []
	for id: String in g3.regiments:
		if g3.regiments[id]["owner"] == RuinaGame.RIVAL:
			rivals.append(id)
	for i in rivals.size():
		if g3.flags.has("united"):
			break
		g3.apply_effects({"gain_regiment": rivals[i]})
	check(g3.flags.has("united"), "більше половини полків — суперник падає")
	check(g3.own_regiment_count() == 16, "після унії силою всі полки наші")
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
	var offensive := false
	for i in 10:
		g.event_queue.clear()
		g._queue_war_events()
		if not g.event_queue.is_empty() and g.current_event().get("id", "") == "battle":
			offensive = true
			break
	check(offensive, "ворог наступає листом із наказами")
	var target := str(g.current_event()["battle"].get("target", ""))
	check(g.threatened_regiments().has(target), "полк під ударом позначено на карті")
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
	check(g.action_block_reason("lure_colonel", "poltava") != "", "переманювати — лише після розколу")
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
	var defected := false
	for i in 20:
		g.regiments[own]["loyalty"] = 0
		g.apply_effects({"defect_check": own})
		if g.regiments[own]["owner"] == RuinaGame.RIVAL:
			defected = true
			break
	check(defected, "невірний полковник переходить до суперника")
	# Переманити полковника
	g.power_points = 5
	g.stats["money"] = 50.0
	var before := g.sway(own)
	check(g.do_action("lure_colonel", own), "переманити полковника можна")
	check(g.sway(own) > before, "шкала «чий полк» зросла після переманювання (%d → %d)" % [before, g.sway(own)])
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
						for k: String in ["unity", "starshyna", "cossacks"]:
							g.stats[k] = maxf(g.stat(k), 35.0)
						for rid: String in g.regiments:
							if g.regiments[rid]["owner"] == RuinaGame.PLAYER:
								g.regiments[rid]["loyalty"] = maxi(int(g.regiments[rid]["loyalty"]), 40)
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
	g2.stats["starshyna"] = 8.0
	check(g2.deposition_warning().contains("два роки"), "попередження про скинення при старшині < 10")
	g2.low_estate_years = 1
	check(g2.deposition_warning().begins_with("Останнє попередження"), "останнє попередження на другий рік")
	g2.stats["starshyna"] = 15.0
	g2.low_estate_years = 0
	check(g2.deposition_warning().contains("ремствує"), "старшина ремствує при < 20")
	g2.event_queue.clear()
	g2.begin_year()
	var ids: Array = []
	for ev: Dictionary in g2.event_queue:
		ids.append(ev.get("id", ""))
	check(ids.has("starshyna_grumble"), "лист «Старшина ремствує» при старшині < 20")
	g2.stats["starshyna"] = 50.0
	g2.stats["cossacks"] = 50.0
	check(g2.deposition_warning() == "", "немає попередження, коли стани спокійні")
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
	check(is_equal_approx(dr.union_relations_needed(), 55.0), "Дорошенкові для унії досить відносин 55")
	# Юрій: єдність падає на 1 повільніше.
	var y := RuinaGame.new(d)
	y.start("yurii_khmelnytsky", "chyhyryn", 1)
	var parts := y.year_parts()
	check(RuinaGame._sum_parts(parts["unity"]) > RuinaGame._sum_parts(RuinaGame.new(d).year_parts().get("unity", [])) - 5.0, "Юрій: правило єдності в прогнозі")
	var has_name := false
	for p: Array in parts["unity"]:
		if str(p[0]) == "ім'я гетьмана":
			has_name = true
	check(has_name, "Юрій: «ім'я гетьмана» в прогнозі єдності")
	# Самойлович: відбудова вдвічі дешевша.
	var s := RuinaGame.new(d)
	s.start("samoilovych", "chyhyryn", 1)
	check(is_equal_approx(s.action_money(d.action("rebuild_regiment")), 2.5), "Самойлович відбудовує за 2,5")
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
	check(int(sc["total"]) > 0 and (sc["parts"] as Dictionary).has("унія"), "бал рахується з частин")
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
		g2.end_year()
	check(g2.game_over and g2.season_turns == 117, "партія — 117 сезонів (%d)" % g2.season_turns)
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


## 0.6 «Два береги»: шкала «чий полк», дії на полки суперника, суперник як сторона, шляхи до унії.
func _split_game(character_id: String, capital: String, seed_value: int) -> RuinaGame:
	var g := RuinaGame.new(_data())
	g.start(character_id, capital, seed_value)
	_resolve_events(g)
	g.pending_split = true
	g.begin_year()
	g.choose_option(0)
	_resolve_events(g)
	return g


func test_two_banks() -> bool:
	var g := _split_game("vyhovsky", "chyhyryn", 61)
	check(g.split_active(), "розкол триває")
	check(g.rival_strategy != "" and g.rival_strategy_name() != "?", "у суперника є стратегія (%s)" % g.rival_strategy)
	var rival_reg := ""
	var own_reg := ""
	for id: String in g.regiments:
		var sw := g.sway(id)
		if g.regiments[id]["owner"] == RuinaGame.RIVAL:
			rival_reg = id
			check(sw >= 20 and sw <= 65, "полк суперника стартує посередині шкали (%s: %d)" % [id, sw])
		elif id != g.capital_id:
			own_reg = id
	check(g.sway(g.capital_id) >= 0, "шкала є й для столиці")
	# Дії на полк суперника: кожна б'є по своєму стану.
	var hits := {"lure_colonel": "starshyna", "universal_commoners": "gentry", "bribe_starshyna": "cossacks", "promise_liberties": "commoners"}
	for act: String in hits:
		g.power_points = 5
		g.stats["money"] = 50.0
		g.regiments[rival_reg]["loyalty"] = 70
		var st := g.stat(hits[act])
		var before := g.sway(rival_reg)
		check(g.do_action(act, rival_reg), "%s доступне" % act)
		check(g.sway(rival_reg) > before, "%s зсуває шкалу до нас (%d → %d)" % [act, before, g.sway(rival_reg)])
		check(g.stat(hits[act]) < st, "%s коштує стану «%s»" % [act, hits[act]])
		check(g.describe_effects({"sway": {rival_reg: 5}}).size() == 1, "наслідок sway описано")
	# Перехід на 75: полк стає нашим, шкала безперервна.
	g.regiments[rival_reg]["loyalty"] = 30
	g.power_points = 5
	g.stats["money"] = 50.0
	g.actions_used.clear()
	g.do_action("bribe_starshyna", rival_reg)
	check(g.regiments[rival_reg]["owner"] == RuinaGame.PLAYER, "від 75 полк суперника переходить до нас")
	check(g.sway(rival_reg) >= 75, "після переходу шкала лишається ≥ 75 (%d)" % g.sway(rival_reg))
	# Перехід нижче 25: наш полк відпадає.
	g.regiments[own_reg]["loyalty"] = 30
	g.apply_effects({"sway": {own_reg: -10}})
	check(g.regiments[own_reg]["owner"] == RuinaGame.RIVAL, "нижче 25 наш полк відпадає до суперника")
	check(g.sway(own_reg) < 25, "відпалий полк лишається на боці суперника (%d)" % g.sway(own_reg))
	# Столиця не відпадає ніколи.
	g.regiments[g.capital_id]["loyalty"] = 0
	g._sway_check()
	check(g.regiments[g.capital_id]["owner"] == RuinaGame.PLAYER, "столиця не відпадає")
	g.regiments[g.capital_id]["loyalty"] = 60
	# Суперник діє щосезону й платить зі скарбниці.
	var moves := 0
	for i in 30:
		var money_before := g.rival_money
		g._rival_season()
		if not g.rival_moves.is_empty():
			moves += 1
			check(g.rival_money <= money_before + g.rival_regiment_count() * 0.7 + 0.01, "дія суперника коштує грошей")
	check(moves >= 10, "суперник діє в більшості сезонів (%d з 30)" % moves)
	# Похід суперника: лист бою наступного сезону.
	g.pending_rival_attack = own_reg if g.is_controlled(own_reg) else ""
	if g.pending_rival_attack == "":
		for id: String in g.regiments:
			if g.is_controlled(id) and id != g.capital_id:
				g.pending_rival_attack = id
	var target := g.pending_rival_attack
	check(g.threatened_regiments().has(target), "полк, на який іде суперник, позначено на карті")
	g.event_queue.clear()
	g.begin_season()
	var found := false
	for ev: Dictionary in g.event_queue:
		if (ev.get("battle", {}) as Dictionary).get("target", "") == target:
			found = true
	check(found, "похід суперника приходить листом-боєм")
	_resolve_events(g)
	# Шляхи до унії: чотири, з поступом.
	var paths := g.union_paths()
	check(paths.size() == 4, "чотири шляхи до унії")
	for p: Dictionary in paths:
		check(float(p["progress"]) >= 0.0 and float(p["progress"]) <= 1.0 and str(p["name"]) != "", "шлях %s має назву й поступ" % p["id"])
	# Господар: 12 полків.
	var g2 := _split_game("samoilovych", "poltava", 62)
	var n := g2.controlled_count()
	for id: String in g2.regiments:
		if n >= 12:
			break
		if g2.regiments[id]["owner"] == RuinaGame.RIVAL:
			g2.regiments[id]["loyalty"] = 10
			n += 1
	g2._sway_check()
	check(g2.flags.has("united") and g2.union_path == "master", "шлях «Господар»: 12 полків — унія")
	check(g2.own_regiment_count() == 16, "після унії всі полки наші")
	# Булава і шабля: здобуті походами.
	var g3 := _split_game("bohun", "chyhyryn", 63)
	g3.captured_by_force = g3.sabre_need() - 1
	var tgt := ""
	for id: String in g3.regiments:
		if g3.regiments[id]["owner"] == RuinaGame.RIVAL:
			tgt = id
	g3.captured_by_force += 1
	g3._gain_regiment(tgt)
	check(g3.flags.has("united") and g3.union_path == "sabre", "шлях «Булава і шабля» (%d з 7)" % g3.sabre_need())
	# Гетьман черні.
	var g4 := _split_game("briukhovetsky", "pereiaslav", 64)
	for k: String in ["cossacks", "commoners", "sich"]:
		g4.stats[k] = 85.0
	g4._sway_check()
	check(not g4.flags.has("united"), "«Гетьман черні» — не одразу, а після року поспіль")
	g4.black_seasons = 4
	g4._sway_check()
	check(g4.flags.has("united") and g4.union_path == "black", "шлях «Гетьман черні»")
	# Перо і печатка: рада — розпорядження з картки іншого берега.
	var g5 := _split_game("teteria", "chyhyryn", 65)
	g5.power_points = 5
	g5.stats["money"] = 50.0
	check(g5.action_block_reason("union_council").contains("не збереться"), "рада не збирається без умов")
	var ok := false
	for i in 20:
		g5.stats["other_bank"] = 100.0
		g5.stats["authority"] = 60.0
		g5.stats["poland"] = 80.0
		g5.power_points = 5
		g5.actions_used.clear()
		g5.do_action("union_council")
		if g5.flags.has("united"):
			ok = true
			break
	check(ok and g5.union_path == "pen", "шлях «Перо і печатка»: рада про унію")
	# Смерть суперника — переломний момент.
	var g6 := _split_game("doroshenko", "chyhyryn", 66)
	g6.rival_character = g6.data.character("briukhovetsky")
	g6.year = 1669
	var rr := ""
	for id: String in g6.regiments:
		if g6.regiments[id]["owner"] == RuinaGame.RIVAL:
			rr = id
	g6.regiments[rr]["loyalty"] = 70
	var sw_before := g6.sway(rr)
	g6.event_queue.clear()
	g6._rival_death_check()
	check(g6.flags.has("dead_briukhovetsky"), "суперник помер")
	check(g6.rival_character.get("id", "") != "briukhovetsky", "обрано нового гетьмана з-за Дніпра")
	check(g6.sway(rr) > sw_before, "після смерті суперника його полки хиляться до нас")
	check(not g6.event_queue.is_empty() and g6.event_queue[-1]["id"] == "rival_death", "лист про смерть суперника")
	# Збереження зберігає стан суперника.
	var saved := g6.to_save()
	var g7 := RuinaGame.new(_data())
	g7.load_save(saved)
	check(g7.rival_strategy == g6.rival_strategy and is_equal_approx(g7.rival_money, g6.rival_money), "збереження зберігає суперника")
	return true
