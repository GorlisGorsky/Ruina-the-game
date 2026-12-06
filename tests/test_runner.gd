extends SceneTree
## Тести без вікна. Запуск:
##   godot --headless --path . --script res://tests/test_runner.gd
## Код виходу 0 — усе гаразд, 1 — щось зламалось.

var passed := 0
var failed := 0


func _initialize() -> void:
	for t: String in ["test_data_loads", "test_start_values", "test_actions", "test_full_games", "test_split_and_union", "test_windows"]:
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
	check(g.power_points == 4, "Виговський має 4 ОВ")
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
	var money := g.stat("money")
	check(g.do_action("sich_pay"), "жалування Січі виконано")
	check(is_equal_approx(g.stat("money"), money - 4.0), "жалування коштує 4")
	check(g.do_action("both_banks_council"), "рада обох берегів")
	check(not g.do_action("both_banks_council"), "рада обох берегів лише раз на рік")
	check(g.do_action("embassy", "poland"), "посольство до РП")
	check(not g.do_action("embassy", "other_bank"), "до іншого берега — лише після розколу")
	check(g.power_points == 0, "очки влади витрачено")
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
			while not g.game_over and safety < 500:
				safety += 1
				if g.phase() == "events":
					_choose_first_available(g)
				else:
					_simple_ai(g)
					g.end_year()
			games += 1
			check(safety < 500, "%s: партія не зациклилась" % c["id"])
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
	g.stats["army"] = 40.0
	var united := false
	for i in 20:
		if g.flags.has("united"):
			break
		g.stats["other_bank"] = 100.0
		g.stats["authority"] = 60.0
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
	var forecast := float(g.income_breakdown()["total"])
	var money := g.stat("money")
	g.end_year()
	check(absf(g.stat("money") - money - forecast) < 0.01, "прогноз скарбниці збігся з підсумком року")
	return true
