extends "res://tools/balance_sim.gd"
## Масова симуляція для глобального ребалансу: боти-тестери п'яти стилів і двох рівнів.
##   godot --headless --path . --script res://tools/mass_sim.gd -- <партій_на_комбінацію> <файл.csv> [гетьмани через кому] [зерно] [easy|normal|hard]
## Комбінація = гетьман × стиль × рівень; столиці йдуть по колу. Рядок CSV — одна партія.
##
## Стилі (що бот цінує в листах і що робить першим у розпорядженнях):
##   aggressive — військо, слава, війни (сам оголошує війну слабшому сусідові), після розколу — шабля;
##   economist  — гроші, будови, оренди й податки, уникає воєн, після розколу — терези;
##   diplomat   — авторитет, посольства, дарунки, договори, після розколу — покровитель;
##   politician — стани, старшина, булава, ради й привілеї, після розколу — терези;
##   balanced   — нинішній «розумний» бот.
## Рівні:
##   novice  — у третині листів обирає навмання, у бою — навмання в половині раундів, витрачає
##             лише частину очок влади, через сезон забуває про армії на карті, не будує;
##   veteran — розумний бот зі стилем.

const STYLES := ["aggressive", "economist", "diplomat", "politician", "balanced"]
const SKILLS := ["novice", "veteran"]
const STYLE_PATH := {"aggressive": "war", "economist": "scales", "diplomat": "patron", "politician": "scales", "balanced": "auto"}
## Ваги стилю до наслідків варіантів листа (додаються до оцінки розумного бота).
const STYLE_W := {
	"aggressive": {"army": 2.0, "glory": 1.5, "morale": 0.8, "training": 3.0, "cavalry": 2.0, "cannons": 1.0, "money": -0.1},
	"economist": {"money": 0.9, "population": 0.04, "commoners": 0.5, "army": -0.5},
	"diplomat": {"authority": 1.5, "moscow": 0.5, "poland": 0.5, "crimea": 0.5, "ottomans": 0.5, "legitimacy": 0.8},
	"politician": {"starshyna": 1.0, "cossacks": 1.0, "gentry": 0.8, "commoners": 0.8, "sich": 0.6, "grip": 1.5, "legitimacy": 1.0},
	"balanced": {},
}
const COLS := ["hetman", "capital", "style", "skill", "difficulty", "seed", "result", "cause", "end_year", "union", "union_year", "split_year", "path",
	"score", "goal", "unity", "money", "grip", "legitimacy", "glory", "authority", "army", "population", "min_grip", "rada_letters",
	"battle", "battle_win", "battle_rout", "battle_draw", "battle_loss", "battle_crushed", "battle_retreat",
	"battle_hetman_win", "battle_hetman_lose", "battle_detachment_win", "battle_detachment_lose", "battle_our_losses",
	"war", "war_end_won", "war_end_lost", "war_end_even", "siege", "city_lost", "city_regained", "rebellion", "incident",
	"vs_moscow_win", "vs_moscow_lose", "vs_poland_win", "vs_poland_lose", "vs_crimea_win", "vs_crimea_lose",
	"vs_ottomans_win", "vs_ottomans_lose", "vs_rival_win", "vs_rival_lose", "vs_rebels_win", "vs_rebels_lose",
	"union_pretender_invasion", "union_resplit", "union_partition_war", "union_demand", "seams_start", "seams_min", "seams_end", "alarm_max", "great_goal", "goal_steps", "goal_done_year", "letters", "top_letters"]

var style := "balanced"
var skill := "veteran"
var diff := "normal"
var letters := {}
var rada_letters := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 4
	var out_path := str(args[1]) if args.size() > 1 else "user://mass_sim.csv"
	var only: Array = str(args[2]).split(",") if args.size() > 2 and str(args[2]) != "all" else []
	var seed_base := int(args[3]) if args.size() > 3 else 1
	diff = str(args[4]) if args.size() > 4 else "normal"
	var d := GameData.new()
	d.load_all()
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_line(",".join(COLS))
	var rng := RandomNumberGenerator.new()
	var done := 0
	for c: Dictionary in d.characters:
		if not only.is_empty() and not only.has(c["id"]):
			continue
		for st: String in STYLES:
			for sk: String in SKILLS:
				style = st
				skill = sk
				for s in n:
					var seed_value := seed_base * 100000 + done * 13 + s
					rng.seed = seed_value
					var row := _play(d, str(c["id"]), CAPITALS[(s + done) % CAPITALS.size()], seed_value, rng)
					f.store_line(",".join(row))
				done += 1
		f.flush()
		print("готово: ", c["id"])
	f.close()
	quit(0)


func _play(d: GameData, cid: String, cap: String, seed_value: int, rng: RandomNumberGenerator) -> PackedStringArray:
	letters = {}
	rada_letters = 0
	var g := RuinaGame.new(d)
	g.difficulty = diff
	g.start(cid, cap, seed_value)
	g.set_meta("want_path", STYLE_PATH[style])
	var bot := "smart"
	var safety := 0
	var min_grip := 100.0
	var split_year := 0
	var union_year := 0
	var seams_start := -1.0
	var seams_min := 101.0
	var alarm_max := 0.0
	while not g.game_over and safety < 900:
		safety += 1
		min_grip = minf(min_grip, g.stat("grip"))
		if split_year == 0 and g.flags.has("split"):
			split_year = g.year
		if union_year == 0 and g.flags.has("united"):
			union_year = g.year
			seams_start = g.stat("seams")
		if g.flags.has("united"):
			seams_min = minf(seams_min, g.stat("seams"))
			for p: String in g.alarm:
				alarm_max = maxf(alarm_max, float(g.alarm[p]))
		if g.phase() == "events":
			var id := str(g.current_event().get("id", "?"))
			letters[id] = int(letters.get(id, 0)) + 1
			if id == "grip_rada":
				rada_letters += 1
			_answer(g, bot, rng)
		else:
			_orders(g, bot, rng)
			g.end_year()
	var result := "lost"
	if g.victory:
		result = "win"
	elif g.result_title.begins_with("Державність збережено"):
		result = "kept"
	var cause := "" if result != "lost" else g.result_text.get_slice(":", 0).get_slice(".", 0).replace(",", " ")
	var t := g.tally
	var top: Array = letters.keys()
	top.sort_custom(func(a: String, b: String) -> bool: return int(letters[a]) > int(letters[b]))
	var top_s: PackedStringArray = []
	for k: String in top.slice(0, 12):
		top_s.append("%s:%d" % [k, letters[k]])
	var row: Dictionary = {
		"hetman": cid, "capital": cap, "style": style, "skill": skill, "difficulty": diff, "seed": seed_value, "result": result, "cause": cause,
		"end_year": g.year, "union": 1 if g.flags.has("united") else 0, "union_year": union_year, "split_year": split_year,
		"path": g.split_path, "score": g.score()["total"], "goal": g.goal_state, "unity": roundi(g.stat("unity")),
		"money": roundi(g.stat("money")), "grip": roundi(g.stat("grip")), "legitimacy": roundi(g.stat("legitimacy")),
		"glory": roundi(g.stat("glory")), "authority": roundi(g.stat("authority")), "army": roundi(g.stat("army")),
		"population": roundi(g.stat("population")), "min_grip": roundi(min_grip), "rada_letters": rada_letters,
		"battle_hetman_lose": _t(t, "battle_hetman_loss") + _t(t, "battle_hetman_retreat"),
		"battle_detachment_lose": _t(t, "battle_detachment_loss") + _t(t, "battle_detachment_retreat"),
		"battle_our_losses": snappedf(float(t.get("battle_our_losses", 0.0)), 0.1),
		"seams_start": roundi(seams_start), "seams_min": roundi(seams_min) if seams_min <= 100.0 else -1,
		"seams_end": roundi(g.stat("seams")) if g.flags.has("united") else -1, "alarm_max": roundi(alarm_max), "great_goal": str(g.great_goal.get("id", "")), "goal_steps": GreatGoal.step_index(g), "goal_done_year": int(g.great_goal.get("done_year", 0)),
		"letters": letters.values().reduce(func(a, x): return a + int(x), 0), "top_letters": " ".join(top_s),
	}
	for k: String in ["battle", "battle_win", "battle_rout", "battle_draw", "battle_loss", "battle_crushed", "battle_retreat",
			"battle_hetman_win", "battle_detachment_win", "war", "war_end_won", "war_end_lost", "war_end_even", "siege",
			"city_lost", "city_regained", "rebellion", "incident", "union_pretender_invasion", "union_resplit", "union_partition_war", "union_demand"]:
		row[k] = _t(t, k)
	for side: String in ["moscow", "poland", "crimea", "ottomans", "rebels"]:
		row["vs_%s_win" % side] = _t(t, "battle_vs_%s_win" % side)
		row["vs_%s_lose" % side] = _t(t, "battle_vs_%s_loss" % side) + _t(t, "battle_vs_%s_retreat" % side)
	row["vs_rival_win"] = _t(t, "battle_vs_rival_win") + _t(t, "battle_vs_other_bank_win")
	row["vs_rival_lose"] = _t(t, "battle_vs_rival_loss") + _t(t, "battle_vs_other_bank_loss") + _t(t, "battle_vs_rival_retreat") + _t(t, "battle_vs_other_bank_retreat")
	var out: PackedStringArray = []
	for col: String in COLS:
		out.append(str(row.get(col, "")))
	return out


func _t(t: Dictionary, k: String) -> int:
	return roundi(float(t.get(k, 0.0)))


# ---------------------------------------------------------------- листи

func _answer(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
	var ev := g.current_event()
	var opts: Array = ev.get("options", [])
	var avail: Array = []
	for i in opts.size():
		if g.option_available(ev, i):
			avail.append(i)
	if avail.is_empty():
		g.event_queue.pop_front()
		return
	var id := str(ev.get("id", ""))
	if id == "split":
		super._answer(g, bot, rng)
		return
	if id == "battle":
		if skill == "novice" and rng.randf() < 0.5:
			g.choose_option(avail[rng.randi_range(0, avail.size() - 1)])
			return
		var pick: int = _battle_order(g, ev, avail)
		if style == "aggressive":
			var retreat := opts.size() - 1
			if pick == retreat and avail.size() > 1:
				pick = avail[0]
		g.choose_option(pick)
		return
	if skill == "novice" and rng.randf() < 0.33:
		g.choose_option(avail[rng.randi_range(0, avail.size() - 1)])
		return
	var best: int = avail[0]
	var best_sc := -1e9
	for i: int in avail:
		var sc := _score_option(g, opts[i]) + _style_score(g, opts[i])
		if sc > best_sc:
			best_sc = sc
			best = i
	g.choose_option(best)


func _style_score(g: RuinaGame, opt: Dictionary) -> float:
	var w: Dictionary = STYLE_W[style]
	var e: Dictionary = opt.get("effects", {})
	var sc := 0.0
	for k: String in e:
		if typeof(e[k]) in [TYPE_INT, TYPE_FLOAT] and w.has(k):
			sc += float(e[k]) * float(w[k])
	# Бувалий гравець знає: війна з великою державою без союзників — біда.
	if skill == "veteran" and style != "aggressive":
		for f: String in opt.get("set_flags", []):
			if f in ["war_moscow", "war_poland", "war_ottomans"]:
				sc -= 12.0
	if style == "aggressive":
		if opt.has("battle") or str(opt.get("special", "")) == "pursue":
			sc += 4.0
		if str(opt.get("special", "")) == "peace" and str(opt.get("power", "")) != "other_bank":
			sc -= 6.0
	elif style in ["economist", "diplomat"]:
		if opt.has("battle"):
			sc -= 3.0
		if str(opt.get("special", "")) == "peace":
			sc += 6.0
	return sc


# ---------------------------------------------------------------- розпорядження

func _orders(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
	_estate_orders(g, bot, rng)
	if skill == "veteran" or style == "economist":
		_build_orders(g, bot, rng)
	_council_orders(g, "smart" if skill == "veteran" else "simple", rng)
	if style == "politician" and skill == "veteran":
		for oid: String in g.council:
			if float(g.council[oid]["loyalty"]) < 55.0 and g.stat("money") > 12.0:
				Council.reward(g, oid)
	if skill == "veteran" or g.season % 2 == 0:
		Campaign.bot_orders(g)
	# Новачок лишає частину очок влади невитраченими.
	var keep: int = 0
	if skill == "novice":
		keep = rng.randi_range(0, maxi(g.power_points - 1, 0))
	var guard := 0
	while g.power_points > keep and guard < 12:
		guard += 1
		var plan := _style_plan(g) + _smart_plan(g)
		if skill == "novice" and rng.randf() < 0.3:
			plan.shuffle()
		var done := false
		for step: Array in plan:
			var ok := false
			if str(step[0]) == "@sign":
				ok = g.sign_treaty(str(step[1]))
			else:
				ok = g.do_action(str(step[0]), str(step[1]))
			if ok:
				done = true
				break
		if not done:
			break


## Що робить стиль першим, ще до загальних справ розумного бота.
func _style_plan(g: RuinaGame) -> Array:
	var plan: Array = []
	var urgent := g.stat("unity") < 35 or g.stat("grip") < 30 or g.stat("money") < 5
	if urgent:
		return plan
	match style:
		"aggressive":
			plan.append(["recruit", ""])
			plan.append(["drill", ""])
			if g.stat("money") > 25:
				plan.append(["hire_cavalry", ""])
			plan.append([str(g.character.get("unique_action", "")), ""])
			# Війна слабшому сусідові, коли миру вистачає й військо велике.
			if g.active_wars().is_empty() and g.stat("army") >= 22 and g.stat("unity") > 50 and g.season in [1, 2]:
				var weakest := ""
				for p: String in ["crimea", "poland", "moscow", "ottomans"]:
					if g.stat(p) < 30 and (weakest == "" or g.stat(p) < g.stat(weakest)):
						weakest = p
				if weakest != "":
					plan.append(["declare_war", weakest])
			for w: String in g.active_wars():
				plan.append(["campaign_war", w])
		"economist":
			plan.append([str(g.character.get("unique_action", "")), ""])
			for rid: String in g.regiments:
				if g.is_controlled(rid) and int(g.regiments[rid]["ruin"]) > 0:
					plan.append(["rebuild_regiment", rid])
			if g.stat("money") < 20:
				plan.append(["emergency_tax", ""])
			for w: String in g.active_wars():
				if w != "other_bank":
					plan.append(["peace_talks", w])
		"diplomat":
			var order: Array = ["moscow", "poland", "crimea", "ottomans"]
			order.sort_custom(func(a: String, b: String) -> bool: return g.stat(a) < g.stat(b))
			for p: String in order:
				if not g.at_war(p) and g.stat(p) < 60:
					plan.append(["embassy", p])
					plan.append(["court_gift", p])
			for w: String in g.active_wars():
				if w != "other_bank":
					plan.append(["peace_talks", w])
		"politician":
			var low := "starshyna"
			for e: String in ["starshyna", "cossacks", "commoners", "gentry"]:
				if g.stat(e) < g.stat(low):
					low = e
			match low:
				"starshyna", "gentry":
					plan.append(["elders_council", ""])
				"cossacks":
					plan.append(["general_council", ""])
				"commoners":
					plan.append(["commoners_decree", ""])
			if g.stat("sich") < 45:
				plan.append(["sich_pay", ""])
			plan.append([str(g.character.get("unique_action", "")), ""])
	return plan
