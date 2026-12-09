class_name Grip
extends RefCounted
## Булава (stat grip, 0–100): наскільки міцно гетьман тримає булаву (rules.grip).
##
## Шкала не рахується з нуля щосезону, а тягнеться до цілі на rules.grip.pull частку
## різниці. Ціль складають п'ять джерел (rules.grip.sources, ваги разом 1,0):
##   starshyna  — середня вірність генеральної старшини (Council.avg_loyalty);
##   estates    — зважений настрій усіх станів (rules.estate_weights);
##   legitimacy — stat legitimacy: обрання, затвердження царем чи королем, порушені присяги;
##   glory      — stat glory: перемоги й поразки, взяті й утрачені полки (повільно забувається);
##   treasury   — скарбниця: порожня — 20, повна (treasury_full) — 100.
## Понад джерела ціль зсувають вдача гетьмана (rules.grip.hetman) і негаразди (rules.grip.crisis):
## програні війни, бунтівні й окуповані полки, низька єдність, розлючені стани, порожня скарбниця.
## Пороги (rules.grip.levels): тверда рука дає очки влади, хитка й безвладдя — лихі
## звістки й листи; нижче rada_below щосезону лист «Рада проти гетьмана».
## У суперника за Дніпром своя булава (game.rival_grip), див. rival_target.


static func rules(game: RuinaGame) -> Dictionary:
	return game.data.rules.get("grip", {})


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return rules(game).get(key, default_value)


## Внесок кожного джерела в ціль: [[назва, значення 0–100, вага], …].
static func sources(game: RuinaGame) -> Array:
	var w: Dictionary = r(game, "sources", {})
	var est := 0.0
	var wsum := 0.0
	var weights: Dictionary = game.data.rules.get("estate_weights", {})
	for e: String in weights:
		est += float(weights[e]) * game.stat(e)
		wsum += float(weights[e])
	est /= maxf(wsum, 0.01)
	var full := float(r(game, "treasury_full", 80))
	var treasury := clampf(20.0 + 80.0 * game.stat("money") / full, 0.0, 100.0)
	return [
		["вірність урядників", Council.avg_loyalty(game), float(w.get("starshyna", 0.3))],
		["стани", est, float(w.get("estates", 0.25))],
		["легітимність", game.stat("legitimacy"), float(w.get("legitimacy", 0.15))],
		["військова слава", game.stat("glory"), float(w.get("glory", 0.15))],
		["скарбниця", treasury, float(w.get("treasury", 0.15))],
	]


## Вдача гетьмана й негаразди, що тиснуть на ціль понад п'ять джерел (rules.grip.hetman, rules.grip.crisis):
## [[назва, зсув цілі], …]. Усі залежать від поточного стану, тож прогноз точний.
static func pressures(game: RuinaGame) -> Array:
	var out: Array = []
	var hm := float((r(game, "hetman", {}) as Dictionary).get(str(game.character.get("id", "")), 0))
	if hm != 0.0:
		out.append(["вдача гетьмана", hm])
	for cnd: Dictionary in game.active_conditionals():
		if float(cnd.get("grip", 0)) != 0.0:
			out.append([str(cnd.get("label", "гетьман")), float(cnd["grip"])])
	var cap := float(game.char_rule("grip_bonus", 0.0))
	if cap != 0.0:
		out.append(["столиця", cap])
	var c: Dictionary = r(game, "crisis", {})
	var losing := 0
	for w: String in game.active_wars():
		if game.war_score_of(w) < 0:
			losing += 1
	if losing > 0:
		out.append(["програна війна", -float(c.get("losing_war", 6)) * losing])
	var rebels := game._count_where("rebel")
	if rebels > 0:
		out.append(["бунтівні полки", -float(c.get("rebel_regiment", 6)) * rebels])
	var occ := game._count_where("occupied")
	if occ > 0:
		out.append(["окуповані полки", -minf(float(c.get("occupied_regiment", 3)) * occ, float(c.get("occupied_max", 12)))])
	var ub := float(c.get("unity_below", 40))
	if game.stat("unity") < ub:
		out.append(["Руїна (низька єдність)", -(ub - game.stat("unity")) * float(c.get("unity_k", 0.4))])
	var eb := float(c.get("estate_below", 25))
	var angry := 0.0
	for e: String in game.data.rules.get("estate_weights", {}):
		if game.stat(e) < eb:
			angry += (eb - game.stat(e)) * float(c.get("estate_k", 0.3))
	if angry > 0.0:
		out.append(["розлючені стани", -angry])
	var priv := Estates.grip_shift(game)
	if priv != 0.0:
		out.append(["привілеї станів", priv])
	if game.stat("money") < float(c.get("broke_below", 5)):
		out.append(["платні не плачено", -float(c.get("broke", 6))])
	return out


static func target(game: RuinaGame) -> float:
	var t := 0.0
	for s: Array in sources(game):
		t += float(s[1]) * float(s[2])
	for p: Array in pressures(game):
		t += float(p[1])
	return clampf(t, 0.0, 100.0)


## Зсув за сезон (те саме число показує прогноз).
static func season_delta(game: RuinaGame) -> float:
	return (target(game) - game.stat("grip")) * float(r(game, "pull", 0.2))


## Рівень: id і назва за rules.grip.levels (від найвищого порогу).
static func level(game: RuinaGame, value: float = -1.0) -> Dictionary:
	if value < 0.0:
		value = game.stat("grip")
	for lv: Dictionary in r(game, "levels", []):
		if value >= float(lv.get("from", 0)):
			return lv
	return {}


static func level_name(game: RuinaGame, value: float = -1.0) -> String:
	return str(level(game, value).get("name", ""))


## Множник ваги лихих звісток.
static func bad_news_mult(game: RuinaGame) -> float:
	return float(level(game).get("bad_news", 1.0))


## Додаткові очки влади цього сезону (тверда рука).
static func bonus_pp(game: RuinaGame) -> int:
	var ok := false
	for x: Variant in r(game, "bonus_pp_seasons", [1, 3]):
		if int(x) == game.season:
			ok = true
	if not ok:
		return 0
	return int(level(game).get("bonus_pp", 0))


## Пояснення шкали для підказок і розкладу.
static func breakdown_text(game: RuinaGame) -> String:
	var lines: PackedStringArray = []
	for s: Array in sources(game):
		lines.append("%s %d (вага %d %%)" % [s[0], roundi(float(s[1])), roundi(float(s[2]) * 100.0)])
	for p: Array in pressures(game):
		var v := roundi(float(p[1]))
		lines.append("%s %s%d" % [p[0], "+" if v >= 0 else "−", absi(v)])
	return "Булава %d (%s), за сезон наближається до %d. Складники: %s." % [roundi(game.stat("grip")), level_name(game).to_lower(),
		roundi(target(game)), "; ".join(lines)]


## Що дає поточний рівень, одним реченням.
static func effects_text(game: RuinaGame) -> String:
	return str(level(game).get("text", ""))


# ---------------------------------------------------------------- щосезону

static func season_tick(game: RuinaGame, delta: float) -> void:
	game.add_stat("grip", delta)
	# Слава повільно забувається: тягнеться до 50.
	var g := game.stat("glory")
	game.add_stat("glory", (50.0 - g) * float(r(game, "glory_fade", 0.04)))


static func queue_events(game: RuinaGame) -> void:
	if game.stat("grip") < float(r(game, "rada_below", 15)) and game.season_turns > 0:
		game.event_queue.append(_rada_event(game))


## Лист «Рада проти гетьмана»: три виходи й ризик утратити булаву.
static func _rada_event(game: RuinaGame) -> Dictionary:
	var rd: Dictionary = r(game, "rada", {})
	var bribe := bribe_cost(game)
	return {
		"id": "grip_rada", "kind": "special", "title": "Рада проти гетьмана",
		"letter": {"from": "Генеральний осавул", "signature": "Осавул генеральний", "place": "Писано в {capital_loc}", "seal": "secret"},
		"text": "Ясновельможний гетьмане! Полковники й значне товариство з'їжджаються на раду й кличуть її не на вашу честь: кажуть, що булава в руці вашої милості ослабла й держава гине. Булава слабне: лишилося %d. Якщо не вдіяти нічого, раду скличуть, а з неї гетьманом можна й не вийти." % roundi(game.stat("grip")),
		"history": "Гетьманів Руїни частіше скидала власна старшина, ніж вороги: Брюховецького 1668 року вбили власні козаки під Опішнею, Многогрішного 1672-го старшина заарештувала й видала Москві, Самойловича 1687-го скинули доносом старшини, а на Коломацькій раді гетьманом обрали Мазепу.",
		"options": [
			{"text": "Відкупитися: маєтності й гроші полковникам (%d тис. зл.)" % roundi(bribe),
				"requires": [["money", ">=", bribe]],
				"effects": {"money": -bribe, "starshyna": 8, "commoners": -4, "grip": float(rd.get("bribe_grip", 14))}, "special": "grip_bribe",
				"hint": "Кожен наступний відкуп дорожчий у %s раза." % str(rd.get("bribe_growth", 1.5)).replace(".", ",")},
			{"text": "Розігнати раду надвірним військом",
				"effects": {"legitimacy": -10, "cossacks": -5, "unity": -3}, "special": "grip_force",
				"hint": "Успіх залежить від війська й моралі (зараз %d %%): удасться — булава +%d; ні — втрата булави." % [roundi(force_chance(game) * 100.0), int(rd.get("force_grip", 16))]},
			{"text": "Поступитися: присягнути на права й вольності",
				"effects": {"starshyna": 6, "cossacks": 6, "legitimacy": 6, "authority": -4, "grip": float(rd.get("concede_grip", 10))}, "special": "grip_concede",
				"hint": "Сезонів без очок влади: %d — справами правитиме старшина." % int(rd.get("concede_seasons", 2))},
			{"text": "Покластися на вірних людей",
				"effects": {}, "special": "grip_gamble",
				"hint": "Один шанс із двох, що рада вас скине."},
		],
	}


## Ціна відкупу: кожен наступний дорожчий (rada.bribe_growth).
static func bribe_cost(game: RuinaGame) -> float:
	var rd: Dictionary = r(game, "rada", {})
	return roundf(float(rd.get("bribe_money", 20)) * pow(float(rd.get("bribe_growth", 1.5)), game.rada_bribes))


## Шанс розігнати раду силою.
static func force_chance(game: RuinaGame) -> float:
	var rd: Dictionary = r(game, "rada", {})
	var c := float(rd.get("force_base", 0.35)) + game.stat("army") * float(rd.get("force_per_army", 0.01)) + (game.stat("morale") - 50.0) / 200.0
	return clampf(c, 0.1, 0.9)


static func resolve(game: RuinaGame, special: String) -> void:
	var rd: Dictionary = r(game, "rada", {})
	match special:
		"grip_force":
			if game.rng.randf() < force_chance(game):
				game.add_stat("grip", float(rd.get("force_grip", 16)))
				game.log_line("Надвірне військо розігнало раду. Полковники роз'їхалися, та образу затаїли.")
			else:
				game._lose("Булаву втрачено", "Надвірне військо не встояло проти полків, і рада, скликана проти гетьмана, обрала іншого.")
		"grip_bribe":
			game.rada_bribes += 1
		"grip_concede":
			game.concession_seasons = int(rd.get("concede_seasons", 2))
			game.power_points = 0
			game.log_line("Гетьман присягнув на права станів: справами правитиме старшина.")
		"grip_gamble":
			if game.rng.randf() < float(rd.get("gamble_lose", 0.5)):
				game._lose("Булаву втрачено", "Рада зібралася, і вірних людей виявилося замало: старшина позбавила вас булави.")
			else:
				game.add_stat("grip", float(rd.get("gamble_grip", 6)))
				game.log_line("Рада не зібралася: полковники не наважилися виступити першими.")


# ---------------------------------------------------------------- суперник за Дніпром

## Ціль булави суперника: його вдача, залежність, терези, військова слава.
static func rival_target(game: RuinaGame) -> float:
	var rv: Dictionary = r(game, "rival", {})
	var t := float(rv.get("base", 60)) + float(TwoBanks.rival_trait(game).get("grip", 0))
	t -= maxf(game.rival_dependency - 40.0, 0.0) * float(rv.get("dependency_k", 0.3))
	t -= (game.stat("other_bank") - 50.0) * float(rv.get("scales_k", 0.4))
	t += (game.rival_glory - 50.0) * float(rv.get("glory_k", 0.3))
	t += Council.rival_grip_shift(game)
	return clampf(t, 0.0, 100.0)


static func rival_season(game: RuinaGame) -> void:
	if not TwoBanks.active(game):
		return
	var rv: Dictionary = r(game, "rival", {})
	game.rival_grip = clampf(game.rival_grip + (rival_target(game) - game.rival_grip) * float(r(game, "pull", 0.2)), 0.0, 100.0)
	game.rival_glory += (50.0 - game.rival_glory) * float(r(game, "glory_fade", 0.04))
	if game.rival_grip < float(rv.get("weak_below", 30)):
		game.add_stat("other_bank", float(rv.get("weak_scales", 1.5)))


## Слабкий суперник — дії з його берегом діють сильніше.
static func rival_action_mult(game: RuinaGame) -> float:
	var rv: Dictionary = r(game, "rival", {})
	return float(rv.get("weak_action_mult", 1.25)) if game.rival_grip < float(rv.get("weak_below", 30)) else 1.0


## Нижче overthrow_below суперника скидають: кличуть вас (терези високі) або обирають іншого.
static func rival_check(game: RuinaGame) -> void:
	if not TwoBanks.active(game):
		return
	var rv: Dictionary = r(game, "rival", {})
	if game.rival_grip >= float(rv.get("overthrow_below", 15)):
		return
	var old := str(game.rival_character.get("name", "Суперник"))
	if game.stat("other_bank") >= float(rv.get("overthrow_reunite_at", 60)):
		game.log_line("[b]%s утратив булаву:[/b] тамтешня старшина кличе вашу милість під одну булаву." % old)
		TwoBanks.reunite(game, "revolt")
		return
	game.flags["gone_" + str(game.rival_character.get("id", ""))] = true
	game.split_rival_id = ""
	game.rival_character = TwoBanks.pick_rival(game)
	game.rival_path = TwoBanks.rival_path_for(game, str(game.rival_character.get("id", "")))
	game.rival_army *= float(rv.get("overthrow_army", 0.7))
	game.rival_grip = float(rv.get("new_grip", 45))
	game.rival_glory = 50.0
	game.add_stat("other_bank", float(rv.get("overthrow_scales", 8)))
	game.log_line("[b]За Дніпром скинуто гетьмана: %s утратив булаву.[/b] Новий гетьман тамтешнього берега — %s." % [old, game.rival_character.get("name", "?")])
