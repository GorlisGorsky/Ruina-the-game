class_name GreatGoal
extends RefCounted
## 0.18 «Велика мета»: після Возз'єднання гравець обирає мету держави на решту партії
## (rules.great_goals). Кожна мета — 4 кроки по черзі; крок зараховано, коли виконано
## всі його умови (показники, договори, будови, перемоги, власне розпорядження кроку).
## За крок — мала нагорода, за всю мету — велика й щорічний бонус.
##
## Стан у game.great_goal: {id, step, done, year, k, base:{population, crimea}}.
## k — складність: що раніше обрано мету, то вищі пороги показників (ранній вибір =
## більше часу, але й важча мета).
##
## Умова кроку: [ключ, оператор, значення] (ключ — показник або похідний, див. value),
## або ["flag", назва] — прапорець (договір, наслідок розпорядження кроку).


static func rules(game: RuinaGame) -> Dictionary:
	return game.data.rules.get("great_goals", {})


static func goals(game: RuinaGame) -> Array:
	return rules(game).get("goals", [])


static func info(game: RuinaGame, id: String = "") -> Dictionary:
	if id == "":
		id = str(game.great_goal.get("id", ""))
	for g: Dictionary in goals(game):
		if str(g.get("id", "")) == id:
			return g
	return {}


static func chosen(game: RuinaGame) -> bool:
	return not game.great_goal.is_empty()


static func done(game: RuinaGame) -> bool:
	return bool(game.great_goal.get("done", false))


static func step_index(game: RuinaGame) -> int:
	return int(game.great_goal.get("step", 0))


static func steps(game: RuinaGame, id: String = "") -> Array:
	return info(game, id).get("steps", [])


static func current_step(game: RuinaGame) -> Dictionary:
	var list := steps(game)
	var i := step_index(game)
	return list[i] if i < list.size() else {}


## Складність за роком вибору.
static func difficulty_k(game: RuinaGame) -> float:
	var rr := rules(game)
	var early := float(int(rr.get("early_until", 1675)) - game.year) * float(rr.get("early_per_year", 0.015))
	return 1.0 + clampf(early, 0.0, float(rr.get("early_max", 0.2)))


# ---------------------------------------------------------------- вибір

## Лист вибору мети: іде слідом за урочистим листом Возз'єднання.
static func choice_letter(game: RuinaGame) -> Dictionary:
	var opts: Array = []
	for g: Dictionary in goals(game):
		var titles: PackedStringArray = []
		for s: Dictionary in g.get("steps", []):
			titles.append(str(s.get("title", "")))
		opts.append({"text": str(g.get("title", "")), "special": "great_goal", "goal": str(g.get("id", "")), "effects": {},
			"hint": "%s Кроки: %s." % [str(g.get("short", "")), " → ".join(titles)]})
	var k := difficulty_k(game)
	var hard := ""
	if k > 1.01:
		hard = " Що раніше обрано мету, то більше часу на неї, але й вимоги вищі: зараз пороги показників ×%s." % ("%.2f" % k).replace(".", ",")
	return {
		"id": "great_goal_choice", "kind": "special", "style": "reunion",
		"title": "Велика мета держави",
		"letter": {"from": "Генеральна старшина обох берегів", "signature": "Старшина й полковники", "place": "Писано на раді в Києві", "seal": "starshyna"},
		"text": "Ясновельможний гетьмане обох берегів! Тепер, коли Україна знову під однією булавою, старшина питає: куди вестимемо державу? Оберіть велику мету на решту правління — до неї буде чотири кроки, за кожен нагорода, а за всю мету — слава в літописах.%s" % hard,
		"history": "Гетьмани Руїни мріяли про різне: Виговський — про Велике князівство Руське в унії з Короною, Дорошенко — про незалежну державу обох берегів, Самойлович — про спадкову булаву, а кошовий Сірко — про волю Запоріжжя й Чорне море.",
		"options": opts,
	}


static func choose(game: RuinaGame, id: String) -> void:
	var g := info(game, id)
	if g.is_empty():
		return
	game.great_goal = {
		"id": id, "step": 0, "done": false, "year": game.year, "k": difficulty_k(game),
		"base": {"population": game.stat("population"), "crimea": crimea_blows_total(game)},
	}
	game.tally_add("great_goal_" + id)
	game.log_line("[b]Велика мета: %s.[/b] Перший крок — «%s»." % [g.get("title", ""), current_step(game).get("title", "")])


# ---------------------------------------------------------------- умови

## Перемоги над ордою: виграні бої з Кримом і вдалі походи запорожців.
static func crimea_blows_total(game: RuinaGame) -> float:
	return float(game.tally.get("battle_vs_crimea_win", 0)) + game.stat("crimea_raids")


static func value(game: RuinaGame, key: String) -> float:
	var base: Dictionary = game.great_goal.get("base", {})
	match key:
		"population_pct":
			return game.stat("population") / maxf(float(base.get("population", 1000)), 1.0) * 100.0
		"crimea_blows":
			return crimea_blows_total(game) - float(base.get("crimea", 0))
		"treaties_equal":
			var n := 0
			for t: String in game.active_treaties():
				if str((game.data.diplomacy.get("treaties", {}) as Dictionary).get(t, {}).get("kind", "")) != "protectorate":
					n += 1
			return float(n)
		"buildings_done":
			var n := 0
			for rid: String in game.buildings:
				for tid: String in game.buildings[rid]:
					if int(game.buildings[rid][tid]) == 0:
						n += 1
			return float(n)
		"schools":
			var n := 0
			for rid: String in game.buildings:
				if int((game.buildings[rid] as Dictionary).get("school", -1)) == 0:
					n += 1
			return float(n)
		"council_loyalty":
			return Council.avg_loyalty(game)
		"min_estate":
			return minf(minf(game.stat("starshyna"), game.stat("gentry")), minf(game.stat("cossacks"), game.stat("commoners")))
	return game.stat(key)


## Поріг з урахуванням складності k (лише для шкал 0–100).
static func target(game: RuinaGame, c: Array) -> float:
	var v := float(c[2])
	var key := str(c[0])
	if not key in (game.data.rules.get("scales_0_100", []) as Array):
		return v
	var k := float(game.great_goal.get("k", 1.0))
	match str(c[1]):
		">=", ">":
			return minf(roundf(v * k), 95.0)
		"<=", "<":
			return roundf(v / k)
	return v


static func cond_met(game: RuinaGame, c: Array) -> bool:
	if str(c[0]) == "flag":
		return game.flags.has(str(c[1]))
	var v := value(game, str(c[0]))
	var t := target(game, c)
	match str(c[1]):
		">=":
			return v >= t
		">":
			return v > t
		"<=":
			return v <= t
		"<":
			return v < t
	return false


static func cond_text(game: RuinaGame, c: Array) -> String:
	var names: Dictionary = rules(game).get("cond_names", {})
	if str(c[0]) == "flag":
		var f := str(c[1])
		if names.has(f):
			return str(names[f])
		var t: Dictionary = (game.data.diplomacy.get("treaties", {}) as Dictionary).get(f, {})
		if not t.is_empty():
			return "чинний договір «%s»" % str(t.get("title", f)).get_slice(" (", 0)
		return f
	var key := str(c[0])
	var label := str(names.get(key, game.data.stat_name(key).get_slice(",", 0)))
	var op := str(c[1]).replace(">=", "≥").replace("<=", "≤")
	var t := target(game, c)
	var now := value(game, key)
	if key == "population_pct":
		return "%s %s %d %% від року вибору мети (зараз %d %%)" % [label, op, roundi(t), roundi(now)]
	return "%s %s %d (зараз %d)" % [label, op, roundi(t), roundi(now)]


## Стан кроку: [[текст, виконано], ...].
static func step_progress(game: RuinaGame, step: Dictionary) -> Array:
	var out: Array = []
	for c: Array in step.get("conds", []):
		out.append([cond_text(game, c), cond_met(game, c)])
	return out


# ---------------------------------------------------------------- щосезону

## Викликає RuinaGame.end_turn після Возз'єднання (і лише поки береги разом).
static func season_tick(game: RuinaGame) -> void:
	if not chosen(game) or done(game) or not game.flags.has("united"):
		return
	var step := current_step(game)
	if step.is_empty():
		return
	for item: Array in step_progress(game, step):
		if not bool(item[1]):
			return
	_complete_step(game, step)


static func _complete_step(game: RuinaGame, step: Dictionary) -> void:
	var g := info(game)
	game.apply_effects(step.get("reward", {}))
	_add_per_year(game, step.get("reward_per_year", {}))
	game.tally_add("great_goal_steps")
	game.great_goal["step"] = step_index(game) + 1
	var n := step_index(game)
	var total := steps(game).size()
	if n >= total:
		game.great_goal["done"] = true
		game.great_goal["done_year"] = game.year
		game.set_flag("great_goal_done")
		game.apply_effects(g.get("reward", {}))
		_add_per_year(game, g.get("reward_per_year", {}))
		game.tally_add("great_goal_done")
		game.log_line("[b]Велику мету досягнуто: %s![/b] %s" % [g.get("title", ""), g.get("reward_text", "")])
		game.event_queue.push_front({
			"id": "great_goal_done", "kind": "special", "style": "reunion", "title": str(g.get("done_title", g.get("title", ""))),
			"letter": {"from": "Генеральна старшина обох берегів", "signature": "Старшина й полковники", "place": "Писано в {capital_loc}", "seal": "starshyna"},
			"text": "Ясновельможний гетьмане! %s\n\nНагорода: %s" % [g.get("done_text", ""), g.get("reward_text", "")],
			"history": str(g.get("history", "")),
			"options": [{"text": "Слава Україні обох берегів!", "effects": {}}],
		})
		return
	var next := current_step(game)
	game.log_line("[b]Велика мета — крок %d з %d: %s.[/b] %s Далі — «%s»." % [n, total, step.get("title", ""), step.get("reward_text", ""), next.get("title", "")])
	game.event_queue.append({
		"id": "great_goal_step", "kind": "special", "title": "%s: крок %d з %d" % [g.get("title", ""), n, total],
		"letter": {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "chancery"},
		"text": "Ясновельможний гетьмане! %s\n\nНагорода: %s\n\nНаступний крок — «%s»: %s" % [step.get("done_text", step.get("title", "")), step.get("reward_text", ""), next.get("title", ""), next.get("text", "")],
		"options": [{"text": "Далі!", "effects": {}}],
	})


static func _add_per_year(game: RuinaGame, d: Dictionary) -> void:
	for key: String in d:
		game.per_year_bonus[key] = float(game.per_year_bonus.get(key, 0)) + float(d[key])


# ---------------------------------------------------------------- розпорядження кроків

## Розпорядження мети (actions.json, поле goal_only = id мети, goal_step = номер кроку від 1)
## показуємо лише на своєму кроці.
static func action_current(game: RuinaGame, a: Dictionary) -> bool:
	if not a.has("goal_only"):
		return true
	return chosen(game) and not done(game) and str(game.great_goal.get("id", "")) == str(a["goal_only"]) \
		and step_index(game) + 1 == int(a.get("goal_step", 0))


static func action_reason(game: RuinaGame, a: Dictionary) -> String:
	if not a.has("goal_only"):
		return ""
	if not action_current(game, a):
		return "Лише на кроці %d великої мети «%s»." % [int(a.get("goal_step", 0)), info(game, str(a["goal_only"])).get("title", "")]
	if a.has("goal_flag") and game.flags.has(str(a["goal_flag"])):
		return "Уже зроблено — виконайте решту умов кроку."
	return ""


static func do_action(game: RuinaGame, a: Dictionary) -> void:
	match str(a.get("special", "")):
		"goal_battle":
			var b: Dictionary = (a.get("battle", {}) as Dictionary).duplicate(true)
			b["goal_flag"] = str(a.get("goal_flag", ""))
			game.event_queue.push_front(game.battle_event(b, str(a.get("battle_title", a.get("name", "")))))
		"goal_oath":
			var rr: Dictionary = a.get("oath", {})
			if game.roll("2d6") + game.stat("grip") / 20.0 >= float(rr.get("target", 9)):
				game.set_flag(str(a.get("goal_flag", "")))
				game.log_line(str(rr.get("win_text", "")))
			else:
				game.apply_effects(rr.get("fail", {}))
				game.log_line(str(rr.get("fail_text", "")))
		_:
			if a.has("goal_flag"):
				game.set_flag(str(a["goal_flag"]))


## Бій великої мети (похід на Очаків): перемога ставить прапорець кроку.
static func after_battle(game: RuinaGame, b: Dictionary, outcome: String) -> void:
	var f := str(b.get("goal_flag", ""))
	if f != "" and outcome == "win":
		game.set_flag(f)


## Бал великої мети для підсумку партії.
static func score(game: RuinaGame) -> int:
	if not chosen(game):
		return 0
	var sr: Dictionary = rules(game).get("score", {})
	var s := step_index(game) * int(sr.get("per_step", 5))
	if done(game):
		s += int(sr.get("done", 20))
	return s
