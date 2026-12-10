class_name Union
extends RefCounted
## 0.17 «Ціна єдності»: що стається після Возз'єднання (rules.union).
##
## Шви (stat seams, 0–100) — наскільки міцно зшито два береги. Старт залежить від того,
## як і коли об'єднали: силою й рано — слабкі шви, радою й пізно — міцні. Щосезону шви
## гояться з часом і від вірності полків з-за Дніпра, рвуться від війни, слабкої булави й
## низької єдності. Низькі шви — полки того берега тягнуться до претендента, податки звідти менші.
##
## Претендент (game.pretender) — скинутий гетьман з-за Дніпра при чужому дворі: має військо
## й прихильників (support тягнеться до 100 − шви). Коли прихильників багато, він іде походом;
## перемога над ним його послаблює, поразка рве шви, а при слабких швах — знову розкол.
##
## Тривога сусідів (game.alarm: держава → 0–100): об'єднана Гетьманщина лякає Москву, Корону й
## Порту. Спершу посли з вимогами (поступитися чи відмовити), далі таємні перемовини про поділ,
## і якщо їх не розладнати — спільна війна двох держав.

const POWERS := ["moscow", "poland", "ottomans"]


static func rules(game: RuinaGame) -> Dictionary:
	return game.data.rules.get("union", {})


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return rules(game).get(key, default_value)


## Після Возз'єднання, поки гра не скінчилася «швидкою перемогою».
static func active(game: RuinaGame) -> bool:
	return game.flags.has("united")


# ---------------------------------------------------------------- початок

## Викликає TwoBanks.reunite: старт швів, претендент, тривога сусідів.
static func start(game: RuinaGame, kind: String) -> void:
	var base := float((r(game, "seams_start", {}) as Dictionary).get(kind, 50))
	var late := clampf(float(game.year - int(r(game, "late_from", 1661))) * float(r(game, "late_per_year", 2.0)), 0.0, float(r(game, "late_max", 20)))
	game.stats["seams"] = clampf(base + late, 5.0, 95.0)
	game.seams_strong_seasons = 0
	# Претендент — скинутий суперник; його військо — частина того, що він мав.
	var court := game.rival_patron()
	game.pretender = {
		"id": str(game.rival_character.get("id", "")), "name": str(game.rival_character.get("name", "Скинутий гетьман")),
		"court": court, "army": maxf(game.rival_army * float(r(game, "pretender_army_share", 0.4)), 4.0),
		"support": 100.0 - game.stat("seams"), "active": true, "tries": 0,
	}
	# Тривога: за способом і за тим, наскільки рано.
	var add := float((r(game, "alarm_start", {}) as Dictionary).get(kind, 20))
	var early := clampf(float(int(r(game, "alarm_early_until", 1672)) - game.year) * float(r(game, "alarm_early_per_year", 1.5)), 0.0, 20.0)
	for p: String in POWERS:
		var k := 1.0
		if p == court:
			k = float(r(game, "alarm_court_mult", 1.3))
		game.alarm[p] = clampf(float(game.alarm.get(p, 0.0)) + (add + early) * k, 0.0, 100.0)
	game.log_line("[b]Ціна єдності.[/b] Шви між берегами — %d з 100. %s утік до двору «%s» і чекає нагоди повернутися. Сусіди насторожилися." % [
		roundi(game.stat("seams")), game.pretender["name"], game.data.powers.get(court, court)])


# ---------------------------------------------------------------- шви

## Полки з-за Дніпра (колишні суперникові), що зараз під булавою.
static func other_bank_regiments(game: RuinaGame) -> Array:
	var out: Array = []
	for id: String in game.regiments:
		if str(game.data.regiment(id).get("bank", "")) != game.player_bank and game.regiments[id]["owner"] == RuinaGame.PLAYER:
			out.append(id)
	return out


static func other_bank_loyalty(game: RuinaGame) -> float:
	var ids := other_bank_regiments(game)
	if ids.is_empty():
		return 50.0
	var s := 0.0
	for id: String in ids:
		s += float(game.regiments[id]["loyalty"])
	return s / ids.size()


## Зміна швів за сезон (у прогноз і в кінець сезону через RuinaGame.season_parts).
static func season_parts(game: RuinaGame, out: Dictionary) -> void:
	if not active(game):
		return
	var sp: Dictionary = r(game, "seams_season", {})
	game._part(out, "seams", "час гоїть", float(sp.get("base", 1.0)))
	var loy := other_bank_loyalty(game)
	game._part(out, "seams", "полки з-за Дніпра (вірність %d)" % roundi(loy), (loy - 50.0) / float(sp.get("loyalty_div", 25)))
	var u := game.stat("unity")
	if absf(u - 50.0) >= 5.0:
		game._part(out, "seams", "єдність", (u - 50.0) / float(sp.get("unity_div", 40)))
	if not game.active_wars().is_empty():
		game._part(out, "seams", "війна тисне на обидва береги", float(sp.get("war", -1.0)))
	if game.stat("grip") < float(sp.get("weak_grip_below", 30)):
		game._part(out, "seams", "слабка булава", float(sp.get("weak_grip", -1.0)))
	if game.tax_rate == "high":
		game._part(out, "seams", "високий податок за Дніпром", float(sp.get("high_tax", -1.0)))
	var p: Dictionary = game.pretender
	if bool(p.get("active", false)) and float(p.get("support", 0)) >= 50.0:
		game._part(out, "seams", "листи претендента", float(sp.get("pretender", -0.5)))


## Податки: слабкі шви — з того берега збирають менше.
static func tax_mult(game: RuinaGame) -> float:
	if not active(game):
		return 1.0
	var s := game.stat("seams")
	if s < float(r(game, "weak_below", 30)):
		return float(r(game, "weak_tax_mult", 0.85))
	return 1.0


static func level_name(game: RuinaGame, v: float = -1.0) -> String:
	var s := game.stat("seams") if v < 0.0 else v
	for pair: Array in r(game, "levels", []):
		if s >= float(pair[0]):
			return str(pair[1])
	return ""


# ---------------------------------------------------------------- щосезону

static func season_tick(game: RuinaGame) -> void:
	if not active(game):
		return
	var s := game.stat("seams")
	# Закріплена єдність: шви ≥ 90 вісім сезонів поспіль.
	if not game.flags.has("union_sealed"):
		if s >= float(r(game, "sealed_at", 90)):
			game.seams_strong_seasons += 1
			if game.seams_strong_seasons >= int(r(game, "sealed_seasons", 8)):
				game.set_flag("union_sealed")
				game.apply_effects(r(game, "sealed_reward", {}))
				game.pretender["support"] = minf(float(game.pretender.get("support", 0)), 10.0)
				game.log_line("[b]Єдність закріплено![/b] Обидва береги вже не пам'ятають, що колись слухали різних гетьманів.")
		else:
			game.seams_strong_seasons = 0
	# Слабкі шви: полки з-за Дніпра хитаються.
	if s < float(r(game, "weak_below", 30)):
		for id: String in other_bank_regiments(game):
			game.regiments[id]["loyalty"] = maxi(0, int(game.regiments[id]["loyalty"]) - int(r(game, "weak_loyalty", 2)))
	_pretender_season(game)
	_alarm_season(game)


static func _pretender_season(game: RuinaGame) -> void:
	var p: Dictionary = game.pretender
	if not bool(p.get("active", false)):
		return
	if not game.figure_alive(str(p.get("id", ""))):
		p["active"] = false
		game.log_line("Претендент %s помер на чужині: прихильників за Дніпром лишилося без вождя." % p.get("name", ""))
		return
	var pr: Dictionary = r(game, "pretender", {})
	var target := 100.0 - game.stat("seams")
	p["support"] = clampf(float(p["support"]) + (target - float(p["support"])) * float(pr.get("support_pull", 0.25)), 0.0, 100.0)
	var court := str(p.get("court", ""))
	var fed := game.stat(court) < float(pr.get("court_feeds_below", 50)) or game.at_war(court)
	p["army"] = minf(float(p["army"]) + float(pr.get("growth_fed" if fed else "growth", 0.6 if fed else 0.2)), float(pr.get("army_cap", 25)))


# ---------------------------------------------------------------- тривога сусідів

static func _alarm_season(game: RuinaGame) -> void:
	var al: Dictionary = r(game, "alarm", {})
	var at_peace := game.active_wars().is_empty()
	for p: String in POWERS:
		var v := float(game.alarm.get(p, 0.0))
		var d := 0.0
		if at_peace:
			d += float(al.get("peace_decay", -1.5))
		for t: String in game.active_treaties():
			if game.treaty_partner(t) == p:
				d += float(al.get("treaty_decay", -1.0))
		if game.stat("army") > float(al.get("big_army", 30)):
			d += float(al.get("big_army_add", 1.0))
		if game.flags.has("union_sealed"):
			d += float(al.get("sealed_add", 0.5))
		game.alarm[p] = clampf(v + d, 0.0, 100.0)


## Перемога в бою чи війні лякає сусідів.
static func on_victory(game: RuinaGame, amount: float) -> void:
	if not active(game):
		return
	for p: String in POWERS:
		game.alarm[p] = clampf(float(game.alarm.get(p, 0.0)) + amount, 0.0, 100.0)


static func alarm_level(game: RuinaGame, p: String) -> String:
	var v := float(game.alarm.get(p, 0.0))
	var al: Dictionary = r(game, "alarm", {})
	if v >= float(al.get("pact_at", 60)):
		return "шукає союзників проти вас"
	if v >= float(al.get("demand_at", 40)):
		return "висуває вимоги"
	if v >= 20.0:
		return "стежить"
	return "спокійна"


# ---------------------------------------------------------------- листи

static func queue_events(game: RuinaGame) -> void:
	if not active(game):
		return
	var p: Dictionary = game.pretender
	var pr: Dictionary = r(game, "pretender", {})
	# Похід претендента: раз на рік (влітку), коли прихильників досить.
	if bool(p.get("active", false)) and game.season == 2 and not game.flags.has("pretender_cd") \
			and float(p["support"]) >= float(pr.get("invade_support", 45)) \
			and game.rng.randf() < (float(p["support"]) - float(pr.get("invade_support", 45)) + 15.0) / 100.0:
		game.set_timed_flag("pretender_cd", int(pr.get("cooldown_years", 2)))
		game.tally_add("union_pretender_invasion")
		game.event_queue.append(_invasion_event(game))
	# Шви: листи «два береги — одна булава».
	if game.stat("seams") < float(r(game, "letters_below", 85)) and game.rng.randf() < float(r(game, "letter_chance", 0.3)):
		var ev := _seams_letter(game)
		if not ev.is_empty():
			game.event_queue.append(ev)
	# Тривога: вимоги послів (навесні) і перемовини про поділ (восени).
	var al: Dictionary = r(game, "alarm", {})
	if game.season == 1:
		var worst := ""
		for pw: String in POWERS:
			if game.at_war(pw) or game.flags.has("alarm_cd_" + pw):
				continue
			if float(game.alarm.get(pw, 0)) >= float(al.get("demand_at", 40)) and (worst == "" or float(game.alarm[pw]) > float(game.alarm[worst])):
				worst = pw
		if worst != "":
			game.set_timed_flag("alarm_cd_" + worst, int(al.get("demand_cooldown_years", 2)))
			game.tally_add("union_demand")
			game.event_queue.append(_demand_event(game, worst))
	if game.season == 3 and not game.flags.has("partition_cd"):
		var pact := pact_powers(game)
		if pact.size() >= 2:
			game.set_timed_flag("partition_cd", int(al.get("pact_cooldown_years", 3)))
			if game.flags.has("partition_pact"):
				_partition_war(game, pact)
			else:
				game.event_queue.append(_pact_event(game, pact))


## Дві держави з найвищою тривогою понад поріг змови.
static func pact_powers(game: RuinaGame) -> Array:
	var al: Dictionary = r(game, "alarm", {})
	var list: Array = []
	for p: String in POWERS:
		if float(game.alarm.get(p, 0)) >= float(al.get("pact_at", 60)) and not game.at_war(p):
			list.append(p)
	list.sort_custom(func(a: String, b: String) -> bool: return float(game.alarm[a]) > float(game.alarm[b]))
	return list.slice(0, 2)


static func _invasion_event(game: RuinaGame) -> Dictionary:
	var p: Dictionary = game.pretender
	var court := str(p.get("court", ""))
	var corps := 0.0
	if not game.at_war(court) and game.stat(court) < 50.0:
		corps = float((r(game, "pretender", {}) as Dictionary).get("court_corps", 6))
	var army := float(p["army"]) + corps
	return {
		"id": "pretender_invasion", "kind": "special", "title": "%s іде за булавою" % p.get("name", ""),
		"letter": {"from": "Прикордонний сотник", "signature": "Сотник", "place": "З переправи", "seal": "starshyna"},
		"text": "Скинутий гетьман %s перейшов кордон із військом (~%d тис.%s). Прихильники за Дніпром — %d з 100 — чекають, чия візьме. Розбийте його — і претендент надовго ослабне; програйте — шви між берегами тріснуть, а якщо вони вже слабкі, той берег знову відпаде." % [
			p.get("name", ""), roundi(army), (", з них %d тис. — корпус двору «%s»" % [roundi(corps), game.data.powers.get(court, court)]) if corps > 0.0 else "", roundi(float(p["support"]))],
		"history": "Скинуті гетьмани Руїни не раз поверталися з чужими арміями: Юрій Хмельницький з турками 1677 року, Ханенко з поляками.",
		"options": [
			{"text": "Зустріти й розбити", "battle": {"enemy": army, "enemy_side": "rival", "pretender": true,
				"win": {"authority": 4, "unity": 3}, "draw": {"unity": -2}, "loss": {"unity": -4}}},
			{"text": "Відкупитися (%d тис. зл.)" % int((r(game, "pretender", {}) as Dictionary).get("ransom", 15)), "requires": [["money", ">=", float((r(game, "pretender", {}) as Dictionary).get("ransom", 15))]],
				"effects": {"money": -float((r(game, "pretender", {}) as Dictionary).get("ransom", 15)), "authority": -5, "seams": -5}, "hint": "Претендент відійде, але прихильники вирішать, що ви слабкий."},
		],
	}


## Наслідок бою з претендентом (викликає RuinaGame._resolve_battle).
static func after_pretender_battle(game: RuinaGame, key: String) -> void:
	var p: Dictionary = game.pretender
	var pr: Dictionary = r(game, "pretender", {})
	p["tries"] = int(p.get("tries", 0)) + 1
	if key in ["win", "rout"]:
		p["army"] = float(p["army"]) * float(pr.get("win_army_mult", 0.3))
		p["support"] = maxf(0.0, float(p["support"]) - float(pr.get("win_support", 30)))
		game.add_stat("seams", float(pr.get("win_seams", 8)))
		game.log_line("Військо претендента %s розбито: прихильники за Дніпром притихли." % p.get("name", ""))
		return
	if key == "draw":
		game.add_stat("seams", -4)
		return
	game.add_stat("seams", float(pr.get("loss_seams", -15)))
	if game.stat("seams") < float(pr.get("resplit_below", 20)):
		resplit(game)
	else:
		game.log_line("Претендент %s побив наше військо, та шви втримали: той берег не відпав." % p.get("name", ""))


## Шви не втримали: претендент знову гетьман за Дніпром.
static func resplit(game: RuinaGame) -> void:
	var p: Dictionary = game.pretender
	var cid := str(p.get("id", ""))
	if cid != "" and not game.data.character(cid).is_empty():
		game.rival_character = game.data.character(cid)
		game.split_rival_id = cid
	game.rival_army = maxf(float(p.get("army", 8)), float(TwoBanks.r(game, "min_rival_army", 8)) / 0.6)
	p["active"] = false
	game.tally_add("union_resplit")
	game.stats["seams"] = 0.0
	game._resplit()
	game.split_since = game.date_label()
	game.split_log = [{"label": game.date_label(), "year": game.year, "season": game.season, "scales": game.stat("other_bank"), "war": null}]


static func _seams_letter(game: RuinaGame) -> Dictionary:
	var pool: Array = r(game, "letters", [])
	var avail: Array = []
	for l: Dictionary in pool:
		if not game.flags.has("seams_letter_" + str(l.get("id", ""))):
			avail.append(l)
	if avail.is_empty():
		return {}
	var l: Dictionary = (avail[game.rng.randi_range(0, avail.size() - 1)] as Dictionary).duplicate(true)
	game.set_timed_flag("seams_letter_" + str(l.get("id", "")), int(r(game, "letter_repeat_years", 6)))
	l["id"] = "seams_" + str(l.get("id", ""))
	l["kind"] = "special"
	if not l.has("letter"):
		l["letter"] = {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "Писано в {capital_loc}", "seal": "starshyna"}
	return l


static func _demand_event(game: RuinaGame, power: String) -> Dictionary:
	var list: Array = (r(game, "demands", {}) as Dictionary).get(power, [])
	if list.is_empty():
		return {}
	var d: Dictionary = list[game.rng.randi_range(0, list.size() - 1)]
	var al: Dictionary = r(game, "alarm", {})
	var accept: Dictionary = (d.get("accept", {}) as Dictionary).duplicate()
	var refuse: Dictionary = (d.get("refuse", {}) as Dictionary).duplicate()
	var seal: String = {"moscow": "moscow", "poland": "poland", "ottomans": "porte"}.get(power, "chancery")
	return {
		"id": "alarm_demand", "kind": "special", "title": str(d.get("title", "Вимога послів")),
		"letter": {"from": "Посли: %s" % game.data.powers.get(power, power), "signature": "Посли", "place": "З чужого двору", "seal": seal},
		"text": str(d.get("text", "")) + " Тривога двору — %d з 100: %s." % [roundi(float(game.alarm.get(power, 0))), alarm_level(game, power)],
		"options": [
			{"text": str(d.get("accept_text", "Поступитися")), "effects": accept, "special": "alarm_accept", "power": power,
				"hint": "Тривога двору −%d." % int(al.get("accept_calm", 15))},
			{"text": str(d.get("refuse_text", "Відмовити")), "effects": refuse, "special": "alarm_refuse", "power": power,
				"hint": "Тривога двору +%d." % int(al.get("refuse_add", 8))},
		],
	}


static func _pact_event(game: RuinaGame, pact: Array) -> Dictionary:
	var a := str(pact[0])
	var b := str(pact[1])
	var na := str(game.data.powers.get(a, a))
	var nb := str(game.data.powers.get(b, b))
	var al: Dictionary = r(game, "alarm", {})
	return {
		"id": "partition_pact", "kind": "special", "style": "split", "title": "Таємні перемовини про поділ",
		"letter": {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "secret"},
		"text": "Ясновельможний гетьмане! Наші люди при дворах доносять: посли держав «%s» і «%s» таємно з'їжджаються й ділять Україну по Дніпру, як колись в Андрусові. Якщо змову не розладнати, наступного року вони підуть на нас разом." % [na, nb],
		"history": "Андрусівське перемир'я 1667 року Москва й Річ Посполита уклали без гетьманів: Лівобережжя — цареві, Правобережжя — королеві, Київ — на два роки Москві.",
		"options": [
			{"text": "Розсварити їх посольствами (авторитет %d)" % int(al.get("break_authority", 15)), "requires": [["authority", ">=", float(al.get("break_authority", 15))]],
				"effects": {"authority": -float(al.get("break_authority", 15))}, "special": "pact_break", "power": a,
				"hint": "2d6 + авторитет/10 ≥ %d: змову розладнано, тривога обох −20. Інакше змова лишається." % int(al.get("break_target", 9))},
			{"text": "Підкупити вельмож (%d тис. зл.)" % int(al.get("bribe_money", 20)), "requires": [["money", ">=", float(al.get("bribe_money", 20))]],
				"effects": {"money": -float(al.get("bribe_money", 20))}, "special": "pact_bribe", "power": a,
				"hint": "Тривога обох −12; змову відкладено на рік."},
			{"text": "Укласти договір з одним із них", "effects": {"authority": -5}, "special": "pact_split", "power": a,
				"hint": "Держава «%s» вийде зі змови: відносини +15, тривога −25, але залежність +10." % na},
			{"text": "Готуватися до війни", "effects": {"morale": 4}, "special": "pact_ignore", "power": a,
				"hint": "Змова лишається: наступної осені можлива спільна війна."},
		],
	}


static func _partition_war(game: RuinaGame, pact: Array) -> void:
	game.flags.erase("partition_pact")
	game.tally_add("union_partition_war")
	var names: PackedStringArray = []
	for p: String in pact:
		var wars: Dictionary = game.data.diplomacy.get("wars", {})
		if not wars.has(p) or game.at_war(p):
			continue
		game.set_flag(str((wars[p] as Dictionary).get("flag", "war_" + p)))
		game.pending_war_news.append(p)
		names.append(str(game.data.powers.get(p, p)))
	if not names.is_empty():
		game.log_line("[b]Війна за поділ![/b] %s разом рушили на Гетьманщину." % " і ".join(names))


## Відповіді на листи тривоги й змови (RuinaGame.choose_option).
static func resolve(game: RuinaGame, opt: Dictionary) -> void:
	var p := str(opt.get("power", ""))
	var al: Dictionary = r(game, "alarm", {})
	match str(opt.get("special", "")):
		"alarm_accept":
			_add_alarm(game, p, -float(al.get("accept_calm", 15)))
		"alarm_refuse":
			_add_alarm(game, p, float(al.get("refuse_add", 8)))
		"pact_break":
			var pact := pact_powers(game)
			if game.roll("2d6") + game.stat("authority") / 10.0 >= float(al.get("break_target", 9)):
				for q: String in pact:
					_add_alarm(game, q, -20.0)
				game.log_line("Посли розсварили змовників: про поділ поки не говорять.")
			else:
				game.set_flag("partition_pact")
				game.log_line("Посольства не допомогли: змова про поділ лишається.")
		"pact_bribe":
			for q: String in pact_powers(game):
				_add_alarm(game, q, -12.0)
		"pact_split":
			game.add_stat(p, 15)
			_add_alarm(game, p, -25.0)
			game.add_stat("dependency", 10)
		"pact_ignore":
			game.set_flag("partition_pact")


static func _add_alarm(game: RuinaGame, p: String, d: float) -> void:
	if p == "":
		return
	game.alarm[p] = clampf(float(game.alarm.get(p, 0.0)) + d, 0.0, 100.0)


# ---------------------------------------------------------------- розпорядження

static func action_reason(game: RuinaGame, a: Dictionary) -> String:
	if not bool(a.get("union_only", false)):
		return ""
	if not active(game):
		return "Лише після Возз'єднання."
	match str(a.get("special", "")):
		"pretender_ransom", "pretender_extradite", "pretender_assassins":
			if not bool(game.pretender.get("active", false)):
				return "Претендента вже немає."
			if str(a.get("special", "")) == "pretender_extradite":
				var court := str(game.pretender.get("court", ""))
				if game.stat(court) < 60.0:
					return "Двір «%s» видасть його лише за відносин ≥ 60 (зараз %d)." % [game.data.powers.get(court, court), roundi(game.stat(court))]
	return ""


static func do_special(game: RuinaGame, special: String) -> void:
	var p: Dictionary = game.pretender
	var court := str(p.get("court", ""))
	match special:
		"pretender_ransom":
			p["active"] = false
			game.log_line("Претендент %s узяв золото й маєтність далеко від кордону: за булаву він більше не змагатиметься." % p.get("name", ""))
		"pretender_extradite":
			if game.roll("2d6") + (game.stat(court) - 60.0) / 10.0 >= 8.0:
				p["active"] = false
				game.add_stat("seams", 6)
				game.log_line("Двір «%s» видав претендента: його заслано до монастиря." % game.data.powers.get(court, court))
			else:
				game.add_stat(court, -5)
				game.log_line("Двір «%s» відмовив: претендент — їхня карта проти вас." % game.data.powers.get(court, court))
		"pretender_assassins":
			if game.roll("1d6") >= 5:
				p["active"] = false
				game.set_flag("dead_" + str(p.get("id", "")))
				game.log_line("Претендента %s знайшли мертвим. Офіційно — від гарячки." % p.get("name", ""))
			else:
				game.add_stat(court, -20)
				game.add_stat("seams", -5)
				game.add_stat("authority", -5)
				p["support"] = minf(100.0, float(p["support"]) + 10.0)
				game.log_line("Найманців схопили при дворі «%s»: скандал на всю Європу." % game.data.powers.get(court, court))
