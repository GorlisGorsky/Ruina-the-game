class_name Council
extends RefCounted
## Генеральна старшина (data/starshyna.json): шість урядів, кожен — живий урядник.
##
## game.council: уряд -> урядник {id, name, office, skill 1–5, loyalty 0–100, trait, orient,
##   task, since, to (рік відставки; 0 — без терміну), figure (id історичної постаті або ""),
##   character (id гетьмана, якщо це та сама особа), rewarded (рік останньої нагороди)}.
## Доручення працюють щосезону без очок влади: ефекти уряду × вправність × риса,
## а невірний урядник (вірність < sabotage_below) саботує — ×sabotage_mult.
## Ці зміни входять у season_parts, тож прогноз їх показує.
## Вірність тягнеться до настрою стану «старшина», рухається від рис і від того,
## чи по дорозі гетьманові з державою, на яку урядник орієнтується.
## Середня вірність — джерело «старшина» у булаві (Grip.sources).
## game.rival_council — три уряди суперника за Дніпром: їхня вірність додає йому булави.

const MILITARY := ["obozny", "osaul", "khorunzhyi"]


static func data(game: RuinaGame) -> Dictionary:
	return game.data.starshyna


static func rules(game: RuinaGame) -> Dictionary:
	return data(game).get("rules", {})


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return rules(game).get(key, default_value)


static func office(game: RuinaGame, id: String) -> Dictionary:
	for o: Dictionary in data(game).get("offices", []):
		if str(o.get("id", "")) == id:
			return o
	return {}


static func office_ids(game: RuinaGame) -> Array:
	var out: Array = []
	for o: Dictionary in data(game).get("offices", []):
		out.append(str(o["id"]))
	return out


## Назва уряду з урахуванням року: до 1663 скарбом відав «військовий скарбник».
static func office_title(game: RuinaGame, id: String) -> String:
	var o := office(game, id)
	if o.has("title_before") and game.year < int(o.get("title_from", 0)):
		return str(o["title_before"])
	if o.has("title_after") and game.year > int(o.get("title_until", 9999)):
		return str(o["title_after"])
	return str(o.get("title", id))


## Коротка назва: «Підскарбій» лише тоді, коли уряд так і звався.
static func office_short(game: RuinaGame, id: String) -> String:
	var t := office_title(game, id)
	if t.begins_with("Генеральний підскарбій"):
		return "Підскарбій"
	return str(office(game, id).get("short", id))


static func trait_info(game: RuinaGame, id: String) -> Dictionary:
	return (data(game).get("traits", {}) as Dictionary).get(id, {})


static func task_info(game: RuinaGame, office_id: String, task_id: String) -> Dictionary:
	for t: Dictionary in office(game, office_id).get("tasks", []):
		if str(t.get("id", "")) == task_id:
			return t
	return {}


## Доручення, які можна дати зараз (only_split / only_before_split).
static func tasks(game: RuinaGame, office_id: String) -> Array:
	var out: Array = []
	for t: Dictionary in office(game, office_id).get("tasks", []):
		if bool(t.get("only_split", false)) and not TwoBanks.active(game):
			continue
		if bool(t.get("only_before_split", false)) and game.flags.has("split"):
			continue
		out.append(t)
	return out


static func officer(game: RuinaGame, office_id: String) -> Dictionary:
	return game.council.get(office_id, {})


# ---------------------------------------------------------------- сила доручень

## Множник доручень урядника: вправність, риса, саботаж, поступка старшині.
static func task_mult(game: RuinaGame, o: Dictionary) -> float:
	var m := 0.4 + 0.2 * float(o.get("skill", 3))
	var tr := trait_info(game, str(o.get("trait", "")))
	var only: Array = tr.get("offices", [])
	if only.is_empty() or only.has(str(o.get("office", ""))):
		m *= float(tr.get("mult", 1.0))
	if sabotaging(game, o):
		m *= float(r(game, "sabotage_mult", 0.4))
	if game.concession_seasons > 0:
		m *= float(r(game, "concession_mult", 1.25))
	return m


static func sabotaging(game: RuinaGame, o: Dictionary) -> bool:
	return float(o.get("loyalty", 50)) < float(r(game, "sabotage_below", 30))


static func short_name(o: Dictionary) -> String:
	var n := str(o.get("name", ""))
	var parts := n.split(" ")
	return parts[parts.size() - 1] if parts.size() > 1 else n


## Ефекти доручення урядника за сезон: {показник: зміна}.
static func task_effects(game: RuinaGame, o: Dictionary) -> Dictionary:
	var t := task_info(game, str(o.get("office", "")), str(o.get("task", "")))
	var m := task_mult(game, o) * float(game.char_rule("council_task_mult", 1.0))
	var out := {}
	for key: String in (t.get("effects", {}) as Dictionary):
		var v := float(t["effects"][key])
		# Витрати не ростуть із вправністю: платимо стільки, скільки сказано.
		out[key] = v if (key == "money" and v < 0.0) else v * m
	if str(t.get("special", "")) == "debt" and game.council_debt >= float(CouncilEvents.er(game, "debt_cap", 20)):
		out.erase("money")
	return out


## Статті сезону від старшини (додає RuinaGame.season_parts): доручення й риси.
static func season_parts(game: RuinaGame, parts: Dictionary) -> void:
	for oid: String in office_ids(game):
		var o := officer(game, oid)
		if o.is_empty():
			continue
		var t := task_info(game, oid, str(o.get("task", "")))
		if not t.is_empty():
			var label := "%s %s: %s" % [office_short(game, oid), short_name(o), str(t.get("title", "")).to_lower()]
			var fx := task_effects(game, o)
			for key: String in fx:
				var v := float(fx[key])
				if key == "training":
					v = minf(v, maxf(float(game.data.rules.get("max_training", 6)) - game.stat("training"), 0.0))
				game._part(parts, key, label, v)
		var tr := trait_info(game, str(o.get("trait", "")))
		for key: String in (tr.get("effects", {}) as Dictionary):
			game._part(parts, key, "%s %s (%s)" % [office_short(game, oid), short_name(o), str(tr.get("name", "")).to_lower()], float(tr["effects"][key]))


# ---------------------------------------------------------------- вірність

## Чи по дорозі гетьманові з державою, на яку зважає урядник.
static func orient_delta(game: RuinaGame, orient: String) -> float:
	var bonus := float(r(game, "orient_bonus", 0.6))
	var penalty := float(r(game, "orient_penalty", 0.8))
	if orient == "independent":
		if game.flags.has("voevody") or (TwoBanks.active(game) and game.stat("dependency") >= 50.0):
			return -penalty
		return bonus * 0.5 if game.stat("authority") >= 40.0 else 0.0
	if orient == "" or not game.data.powers.has(orient):
		return 0.0
	if game.at_war(orient) or game.stat(orient) < 30.0:
		return -penalty
	if game.stat(orient) >= 60.0:
		return bonus
	return 0.0


## Складники зміни вірності за сезон: [[причина, зміна], …].
static func loyalty_parts(game: RuinaGame, o: Dictionary) -> Array:
	var out: Array = []
	var pull := (game.stat("starshyna") - float(o.get("loyalty", 50))) * float(r(game, "loyalty_pull", 0.05))
	if absf(pull) >= 0.05:
		out.append(["настрій старшини", pull])
	var tr := trait_info(game, str(o.get("trait", "")))
	var tl := float(tr.get("loyalty", 0))
	if tl != 0.0 and (not tr.has("loyalty_if_grip_below") or game.stat("grip") < float(tr["loyalty_if_grip_below"])):
		out.append([str(tr.get("name", "")).to_lower(), tl])
	var od := orient_delta(game, str(o.get("orient", "")))
	if od != 0.0:
		out.append([orient_reason(str(o.get("orient", ""))), od])
	var hunt := 0.0
	for oid: String in office_ids(game):
		var h := officer(game, oid)
		if h.is_empty() or str(h.get("task", "")) == "":
			continue
		if str(task_info(game, oid, str(h["task"])).get("special", "")) == "loyalty_all":
			hunt += float(r(game, "hunt_loyalty", 0.5)) * task_mult(game, h)
	if hunt > 0.0:
		out.append(["писар шукає змовників", hunt])
	if Estates.officer_loyalty(game) > 0.0:
		out.append(["спадкові маєтності", Estates.officer_loyalty(game)])
	return out


static func loyalty_delta(game: RuinaGame, o: Dictionary) -> float:
	var s := 0.0
	for p: Array in loyalty_parts(game, o):
		s += float(p[1])
	return s


static func orient_name(orient: String) -> String:
	match orient:
		"moscow":
			return "Москву"
		"poland":
			return "Варшаву"
		"ottomans":
			return "Порту"
		"independent":
			return "самостійність"
	return orient


static func orient_reason(orient: String) -> String:
	match orient:
		"moscow":
			return "стосунки з Москвою"
		"poland":
			return "стосунки з королем"
		"ottomans":
			return "стосунки з Портою"
		"independent":
			return "стан вольностей Війська"
	return orient


static func orient_label(orient: String) -> String:
	match orient:
		"moscow":
			return "прихильник царя"
		"poland":
			return "прихильник короля"
		"ottomans":
			return "прихильник Порти"
		"independent":
			return "оборонець вольностей"
	return ""


## Середня вірність старшини (порожній уряд — vacant_loyalty): джерело «старшина» в булаві.
static func avg_loyalty(game: RuinaGame) -> float:
	if game.council.is_empty() and not game.council_ready:
		return game.stat("starshyna")
	var s := 0.0
	var n := 0
	for oid: String in office_ids(game):
		var o := officer(game, oid)
		s += float(r(game, "vacant_loyalty", 20)) if o.is_empty() else float(o.get("loyalty", 50))
		n += 1
	return s / maxf(n, 1)


# ---------------------------------------------------------------- щосезону

## Після сезонних змін: вірність, особливі доручення, відставки.
static func season_tick(game: RuinaGame) -> void:
	var deltas := {}
	for oid: String in game.council:
		deltas[oid] = loyalty_delta(game, game.council[oid])
	for oid: String in deltas:
		var o: Dictionary = game.council[oid]
		o["loyalty"] = clampf(float(o.get("loyalty", 50)) + float(deltas[oid]), 0.0, 100.0)
	if game.season == 3:
		for oid: String in game.council.keys():
			var o: Dictionary = game.council[oid]
			if str(task_info(game, oid, str(o.get("task", ""))).get("special", "")) == "repair" and not sabotaging(game, o):
				_repair_one(game, o)
	_leave_check(game)
	_fix_tasks(game)
	if TwoBanks.active(game):
		_rival_tick(game)


## Обозний щоосени зменшує розорення найрозоренішого полку на ступінь.
static func _repair_one(game: RuinaGame, o: Dictionary) -> void:
	var best := ""
	for id: String in game.regiments:
		if game.is_controlled(id) and int(game.regiments[id]["ruin"]) > 0:
			if best == "" or int(game.regiments[id]["ruin"]) > int(game.regiments[best]["ruin"]):
				best = id
	if best == "":
		return
	game.regiments[best]["ruin"] = int(game.regiments[best]["ruin"]) - 1
	game.log_line("Обозний %s відновив укріплення: %s полк потроху підводиться з руїни." % [short_name(o), game.data.regiment(best).get("name", best)])


## Хто йде з уряду: гетьманує за Дніпром, помер, скінчився строк.
static func _leave_check(game: RuinaGame) -> void:
	for oid: String in game.council.keys():
		var o: Dictionary = game.council[oid]
		var why := ""
		var ch := str(o.get("character", ""))
		if ch != "" and (ch == str(game.rival_character.get("id", "")) or ch == str(game.character.get("id", ""))):
			why = "пішов гетьманувати за Дніпро" if ch != str(game.character.get("id", "")) else ""
			if why == "":
				why = "лишив уряд"
		elif ch != "" and not game.figure_alive(ch):
			why = "помер"
		elif game.season == 0 and int(o.get("to", 0)) > 0 and game.year > int(o["to"]):
			why = "склав уряд"
		if why != "":
			game.council.erase(oid)
			game.log_line("%s %s %s. Уряд вакантний — призначте наступника (вкладка «Внутрішня політика»)." % [office_title(game, oid), o.get("name", ""), why])


## Якщо доручення стало неможливим (скажімо, після розколу) — перше доступне.
static func _fix_tasks(game: RuinaGame) -> void:
	for oid: String in game.council:
		var o: Dictionary = game.council[oid]
		var ok := false
		for t: Dictionary in tasks(game, oid):
			if str(t["id"]) == str(o.get("task", "")):
				ok = true
		if not ok:
			var list := tasks(game, oid)
			o["task"] = str(list[0]["id"]) if not list.is_empty() else ""


# ---------------------------------------------------------------- старт і кандидати

## Перша рада старшини: історичні урядники року старту, решта — вигадані.
static func seat_start(game: RuinaGame) -> void:
	game.council = {}
	game.rival_council = {}
	game.council_ready = true
	for oid: String in office_ids(game):
		var hist := _historical(game, oid, false)
		var o: Dictionary = hist[0] if not hist.is_empty() else _generated(game, oid, 0)
		_seat(game, oid, o)


static func _seat(game: RuinaGame, oid: String, o: Dictionary) -> void:
	o = o.duplicate(true)
	o["office"] = oid
	o["since"] = game.year
	var list := tasks(game, oid)
	o["task"] = str(list[0]["id"]) if not list.is_empty() else ""
	game.council[oid] = o


## Історичні постаті, які могли обійняти уряд цього року (± available_slack) на цьому березі.
static func _historical(game: RuinaGame, oid: String, rival: bool) -> Array:
	var out: Array = []
	var slack := int(data(game).get("available_slack", 2))
	var bank := game.player_bank
	if rival:
		bank = "left" if game.player_bank == "right" else "right"
	var busy := _busy_people(game)
	for f: Dictionary in data(game).get("figures", []):
		if str(f.get("office", "")) != oid:
			continue
		if game.year < int(f.get("from", 0)) - slack or game.year > int(f.get("to", 9999)) + slack:
			continue
		var fb := str(f.get("bank", ""))
		if (game.flags.has("split") or rival) and fb != "" and fb != bank:
			continue
		var person := str(f.get("same_as", f.get("id", "")))
		if busy.has(person) or game.council_dismissed.has(person):
			continue
		var ch := str(f.get("character", ""))
		if ch != "" and (ch == str(game.character.get("id", "")) or ch == str(game.rival_character.get("id", "")) or ch == game.split_rival_id or not game.figure_alive(ch)):
			continue
		out.append({"id": person, "name": f.get("name", ""), "skill": int(f.get("skill", 3)), "loyalty": float(f.get("loyalty", 50)),
			"trait": f.get("trait", ""), "orient": f.get("orient", ""), "to": int(f.get("to", 0)) + slack,
			"figure": f.get("id", ""), "character": ch, "rewarded": 0})
	return out


## Хто вже на урядах (обидва береги): за id особи.
static func _busy_people(game: RuinaGame) -> Dictionary:
	var busy := {}
	for c: Dictionary in [game.council, game.rival_council]:
		for oid: String in c:
			busy[str(c[oid].get("id", ""))] = true
	return busy


## Вигаданий кандидат: ім'я з data/starshyna.json names, вправність 1–4, риса з доречних уряду.
static func _generated(game: RuinaGame, oid: String, n: int) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = hash([game.rng.seed, game.year, game.season, oid, n, game.council_dismissed.size()])
	var names: Dictionary = data(game).get("names", {})
	var first: Array = names.get("first", ["Іван"])
	var last: Array = names.get("last", ["Безрідний"])
	var busy := _busy_people(game)
	var name := ""
	for attempt in 12:
		name = "%s %s" % [first[g.randi_range(0, first.size() - 1)], last[g.randi_range(0, last.size() - 1)]]
		if not busy.has("gen_" + name):
			break
	var pool: Array = ["oberezhnyi", "kharbar", "marnoslavnyi", "svavilnyi", "pobozhnyi", "virnyi", "ulyublenets"]
	if MILITARY.has(oid):
		pool.append("voiak")
	if oid in ["pysar", "suddia"]:
		pool.append("uchenyi")
	if oid == "pysar":
		pool.append("intryhan")
	if oid == "treasurer":
		pool.append("hospodar")
	var skill: int = [1, 2, 2, 3, 3, 3, 4][g.randi_range(0, 6)]
	var orients: Array = ["moscow", "poland", "independent", "independent"]
	if game.player_bank == "right":
		orients.append("ottomans")
	return {"id": "gen_" + name, "name": name, "skill": skill, "loyalty": float(g.randi_range(42, 62)),
		"trait": pool[g.randi_range(0, pool.size() - 1)], "orient": orients[g.randi_range(0, orients.size() - 1)],
		"to": game.year + int(r(game, "generated_years", 14)), "figure": "", "character": "", "rewarded": 0}


## Кандидати на вакантний уряд: історичні постаті, решта — вигадані (усього rules.candidates).
static func candidates(game: RuinaGame, oid: String) -> Array:
	var out: Array = _historical(game, oid, false)
	var want := int(r(game, "candidates", 3))
	if out.size() > want - 1:
		out.resize(want - 1)
	var n := 0
	while out.size() < want:
		out.append(_generated(game, oid, n))
		n += 1
	return out


# ---------------------------------------------------------------- розпорядження гравця

## Доручення змінюють раз на рік (rules.task_change_years); у тому самому сезоні можна передумати.
static func task_change_reason(game: RuinaGame, oid: String) -> String:
	var o := officer(game, oid)
	if o.is_empty():
		return "Уряд вакантний."
	var y := int(o.get("task_year", -100))
	if y == game.year * 4 + game.season:
		return ""
	var wait := int(r(game, "task_change_seasons", 4))
	var left := y + wait - (game.year * 4 + game.season)
	if left > 0:
		return "Доручення вже змінено; наступна зміна — через %d %s." % [left, RuinaGame.plural(left, "сезон", "сезони", "сезонів")]
	return ""


static func set_task(game: RuinaGame, oid: String, task_id: String) -> bool:
	var o := officer(game, oid)
	if o.is_empty() or game.game_over or str(o.get("task", "")) == task_id:
		return false
	if task_change_reason(game, oid) != "":
		return false
	for t: Dictionary in tasks(game, oid):
		if str(t["id"]) == task_id:
			o["task"] = task_id
			o["task_year"] = game.year * 4 + game.season
			game.changed.emit()
			return true
	return false


static func reward_reason(game: RuinaGame, oid: String) -> String:
	var o := officer(game, oid)
	if o.is_empty():
		return "Уряд вакантний."
	if int(o.get("rewarded", 0)) == game.year:
		return "Цього року його вже нагороджено."
	var cost := float(r(game, "reward_money", 6))
	if game.stat("money") < cost:
		return "Потрібно %d тис. зл., а в скарбниці лише %d." % [roundi(cost), floori(game.stat("money"))]
	return ""


## Нагорода маєтністю й грошима: раз на рік, без очок влади.
static func reward(game: RuinaGame, oid: String) -> bool:
	if game.game_over or game.phase() != "orders" or reward_reason(game, oid) != "":
		return false
	var o := officer(game, oid)
	game.add_stat("money", -float(r(game, "reward_money", 6)))
	game.add_stat("starshyna", float(r(game, "reward_starshyna", 1)))
	o["loyalty"] = clampf(float(o.get("loyalty", 50)) + float(r(game, "reward_loyalty", 15)), 0.0, 100.0)
	o["rewarded"] = game.year
	game.log_line("%s %s отримав маєтність і гроші; вірність тепер %d." % [office_title(game, oid), o.get("name", ""), roundi(float(o["loyalty"]))])
	game.changed.emit()
	return true


static func dismiss_effects(game: RuinaGame, oid: String) -> Dictionary:
	var fx := {"starshyna": float(r(game, "dismiss_starshyna", -4)), "grip": float(r(game, "dismiss_grip", -2))}
	var tr := trait_info(game, str(officer(game, oid).get("trait", "")))
	for key: String in (tr.get("dismiss", {}) as Dictionary):
		fx[key] = float(fx.get(key, 0)) + float(tr["dismiss"][key])
	return fx


## Змістити: уряд вакантний, старшина ображена; особа на уряд більше не вернеться.
static func dismiss(game: RuinaGame, oid: String) -> bool:
	var o := officer(game, oid)
	if o.is_empty() or game.game_over or game.phase() != "orders":
		return false
	game.apply_effects(dismiss_effects(game, oid))
	game.council_dismissed[str(o.get("id", ""))] = true
	game.council.erase(oid)
	game.log_line("%s %s позбавлений уряду." % [office_title(game, oid), o.get("name", "")])
	game.changed.emit()
	return true


static func appoint_reason(game: RuinaGame, oid: String) -> String:
	if not officer(game, oid).is_empty():
		return "Уряд не вакантний."
	var pp := int(r(game, "appoint_pp", 1))
	if game.power_points < pp:
		return "Потрібно %d %s влади." % [pp, RuinaGame.plural(pp, "очко", "очки", "очок")]
	return ""


static func appoint(game: RuinaGame, oid: String, index: int) -> bool:
	if game.game_over or game.phase() != "orders" or appoint_reason(game, oid) != "":
		return false
	var list := candidates(game, oid)
	if index < 0 or index >= list.size():
		return false
	game.power_points -= int(r(game, "appoint_pp", 1))
	_seat(game, oid, list[index])
	game.log_line("%s — %s." % [office_title(game, oid), list[index].get("name", "")])
	game.changed.emit()
	return true


# ---------------------------------------------------------------- старшина суперника

## Після розколу в суперника три уряди (rules.rival_offices): історичні постаті того берега або вигадані.
static func seat_rival(game: RuinaGame) -> void:
	game.rival_council = {}
	var other := "left" if game.player_bank == "right" else "right"
	# Урядники з того берега (за історією) переходять до суперника.
	for oid: String in game.council.keys():
		var o: Dictionary = game.council[oid]
		var f := _figure(game, str(o.get("figure", "")))
		if str(f.get("bank", "")) == other:
			game.council.erase(oid)
			game.log_line("%s %s перейшов за Дніпро, до гетьмана того берега (%s). Уряд вакантний." % [office_title(game, oid), o.get("name", ""), game.rival_character.get("name", "")])
			if (r(game, "rival_offices", []) as Array).has(oid):
				game.rival_council[oid] = o
	for oid: String in r(game, "rival_offices", ["pysar", "obozny", "osaul"]):
		if game.rival_council.has(oid):
			continue
		var hist := _historical(game, oid, true)
		var o: Dictionary = hist[0] if not hist.is_empty() else _generated(game, oid, 7)
		o = o.duplicate(true)
		o["office"] = oid
		o["since"] = game.year
		game.rival_council[oid] = o


static func _figure(game: RuinaGame, id: String) -> Dictionary:
	if id == "":
		return {}
	for f: Dictionary in data(game).get("figures", []):
		if str(f.get("id", "")) == id:
			return f
	return {}


## Вірність старшини суперника тягнеться до його булави.
static func _rival_tick(game: RuinaGame) -> void:
	if game.rival_council.is_empty():
		seat_rival(game)
	for oid: String in game.rival_council:
		var o: Dictionary = game.rival_council[oid]
		o["loyalty"] = clampf(float(o.get("loyalty", 50)) + (game.rival_grip - float(o.get("loyalty", 50))) * float(r(game, "loyalty_pull", 0.05)), 0.0, 100.0)


static func rival_avg_loyalty(game: RuinaGame) -> float:
	if game.rival_council.is_empty():
		return 50.0
	var s := 0.0
	for oid: String in game.rival_council:
		s += float(game.rival_council[oid].get("loyalty", 50))
	return s / game.rival_council.size()


## Зсув цілі булави суперника від його старшини.
static func rival_grip_shift(game: RuinaGame) -> float:
	return (rival_avg_loyalty(game) - 50.0) * float(r(game, "rival_k", 0.3))


# ---------------------------------------------------------------- тексти

static func officer_line(game: RuinaGame, o: Dictionary) -> String:
	var tr := trait_info(game, str(o.get("trait", "")))
	var bits: PackedStringArray = ["вправність %d" % int(o.get("skill", 3)), "вірність %d" % roundi(float(o.get("loyalty", 50)))]
	if str(tr.get("name", "")) != "":
		bits.append(str(tr["name"]).to_lower())
	var ol := orient_label(str(o.get("orient", "")))
	if ol != "":
		bits.append(ol)
	return "%s, %s" % [o.get("name", ""), ", ".join(bits)]


## Зміни за сезон коротко, з десятими: «скарбниця +2,0, чернь −0,6».
static func effects_text(game: RuinaGame, fx: Dictionary) -> String:
	var out: PackedStringArray = []
	for key: String in fx:
		var v := float(fx[key])
		if key == "tension":
			out.append("ворожнеча берегів слабне" if v < 0.0 else "ворожнеча берегів росте")
			continue
		var name := game.data.stat_name(key).get_slice(",", 0).get_slice(" (", 0)
		if key == "money":
			name = "скарбниця"
		out.append("%s %s" % [name.to_lower() if key != "money" else name, signed1(v)])
	return ", ".join(out)


static func signed1(v: float) -> String:
	var t := ("%.1f" % absf(v)).replace(".", ",")
	return ("+" if v >= 0.0 else "−") + t
