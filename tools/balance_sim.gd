extends SceneTree
## Бот-симуляція балансу: сотні партій за кожного гетьмана трьома ботами.
## Запуск (без вікна, ~1–3 хв):
##   godot --headless --path . --script res://tools/balance_sim.gd -- [партій_на_персонажа] [бот] [шлях]
## шлях після розколу: war | patron | scales | auto (за гетьманом) | all (кожен по черзі).
## Друкує таблицю: перемога (єдина держава), державність без єдності, поразка,
## Возз'єднання, середній рік поразки — загалом і за кожного гетьмана.
## Боти:
##   random — випадкові рішення в листах і розпорядження;
##   simple — ради й посольства щороку, перший доступний варіант у листах;
##   smart  — читає прогноз і загрози: латає найслабший стан, гальмує напругу,
##            після розколу йде до Возз'єднання (шлях за розпорядженням гетьмана).

const CAPITALS := ["chyhyryn", "kyiv", "pereiaslav", "poltava", "cherkasy", "kaniv", "korsun", "bila_tserkva",
	"uman", "bratslav", "vinnytsia", "kropyvna", "myrhorod", "pryluky", "lubny", "nizhyn", "chernihiv"]
## Підсумки за столицями: id → {win, lost, games}.
var by_capital := {}
const PATHS_ALL := ["war", "patron", "scales"]
const PATH_BY_STYLE := {"bohun": "war", "sirko": "war", "doroshenko": "war", "briukhovetsky": "war",
	"teteria": "patron", "samoilovych": "patron", "mnohohrishny": "patron", "somko": "patron",
	"vyhovsky": "scales", "yurii_khmelnytsky": "scales"}

var games_per_character := 40
var force_path := "auto"
## Підсумки за шляхами після розколу.
var by_path := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		games_per_character = int(args[0])
	var d := GameData.new()
	d.load_all()
	if args.size() > 2:
		force_path = str(args[2])
	for bot: String in ([str(args[1])] if args.size() > 1 else ["random", "simple", "smart"]):
		by_path = {}
		_run_bot(d, bot)
		_print_paths()
	quit(0)


func _run_bot(d: GameData, bot: String) -> void:
	var total := {"win": 0, "kept": 0, "lost": 0, "union": 0, "games": 0}
	var by_char := {}
	var defeat_years: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for c: Dictionary in d.characters:
		var row := {"win": 0, "kept": 0, "lost": 0, "union": 0, "games": 0, "causes": {}}
		for s in games_per_character:
			var g := RuinaGame.new(d)
			g.start(c["id"], CAPITALS[s % CAPITALS.size()], 1000 + s * 7)
			g.set_meta("want_path", PATHS_ALL[s % 3] if force_path == "all" else force_path)
			var safety := 0
			var min_grip := 100.0
			while not g.game_over and safety < 900:
				safety += 1
				min_grip = minf(min_grip, g.stat("grip"))
				if g.phase() == "events":
					_answer(g, bot, rng)
				else:
					_orders(g, bot, rng)
					g.end_year()
			var key := "lost"
			if g.victory:
				key = "win"
			elif g.result_title.begins_with("Державність збережено"):
				key = "kept"
			else:
				defeat_years.append(g.year)
				var ck := g.result_text.substr(0, 14)
				row["causes"][ck] = int(row["causes"].get(ck, 0)) + 1
			row[key] += 1
			row["games"] += 1
			var cap: Dictionary = by_capital.get(g.capital_id, {"win": 0, "lost": 0, "games": 0})
			cap["games"] = int(cap["games"]) + 1
			if key == "win" or key == "lost":
				cap[key] = int(cap[key]) + 1
			by_capital[g.capital_id] = cap
			if min_grip < 15.0:
				row["rada"] = int(row.get("rada", 0)) + 1
			row["grip_end"] = float(row.get("grip_end", 0.0)) + g.stat("grip")
			row["loyal_end"] = float(row.get("loyal_end", 0.0)) + Council.avg_loyalty(g)
			row["vacant_end"] = int(row.get("vacant_end", 0)) + 6 - g.council.size()
			if g.flags.has("united"):
				row["union"] += 1
			_count_path(g, key)
		by_char[c["id"]] = row
		for k in ["win", "kept", "lost", "union", "games"]:
			total[k] += row[k]
	print("\n=== Бот «%s»: %d партій" % [bot, total["games"]])
	print("  перемога %s · без єдності %s · поразка %s · возз. %s · рік поразки ≈ %d" % [
		_pct(total["win"], total["games"]), _pct(total["kept"], total["games"]), _pct(total["lost"], total["games"]),
		_pct(total["union"], total["games"]), roundi(_avg(defeat_years))])
	for cid: String in by_char:
		var r: Dictionary = by_char[cid]
		var n := maxf(float(r["games"]), 1.0)
		print("  %-18s перемога %5s  без єдності %5s  поразка %5s  возз. %5s  рада %5s  булава ≈%d  вірність ≈%d  вакансій ≈%.1f  %s" % [cid,
			_pct(r["win"], r["games"]), _pct(r["kept"], r["games"]), _pct(r["lost"], r["games"]), _pct(r["union"], r["games"]),
			_pct(int(r.get("rada", 0)), r["games"]), roundi(float(r.get("grip_end", 0.0)) / n), roundi(float(r.get("loyal_end", 0.0)) / n),
			float(r.get("vacant_end", 0)) / n, str(r["causes"])])
	print("  — за столицями:")
	for cap_id: String in by_capital:
		var cr: Dictionary = by_capital[cap_id]
		print("  %-14s партій %3d  перемога %5s  поразка %5s" % [cap_id, cr["games"], _pct(cr["win"], cr["games"]), _pct(cr["lost"], cr["games"])])
	by_capital = {}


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
	var pick: int = avail[0]
	if str(ev.get("id", "")) == "split" and bot != "random":
		var want := str(g.get_meta("want_path", "auto"))
		if want == "auto" or want == "all":
			want = str(PATH_BY_STYLE.get(str(g.character.get("id", "")), "scales")) if want == "auto" else want
		for i: int in avail:
			if str(opts[i].get("path", "")) == want:
				pick = i
		g.choose_option(pick)
		return
	if bot == "random":
		pick = avail[rng.randi_range(0, avail.size() - 1)]
	elif bot == "smart":
		if str(ev.get("id", "")) == "battle":
			pick = _battle_order(g, ev, avail)
		else:
			var best := -1e9
			for i: int in avail:
				var sc := _score_option(g, opts[i])
				if sc > best:
					best = sc
					pick = i
	g.choose_option(pick)


func _battle_order(g: RuinaGame, ev: Dictionary, avail: Array) -> int:
	var b: Dictionary = ev.get("battle", {})
	var opts: Array = ev.get("options", [])
	var intel: Array = b.get("intel", [])
	var retreat := opts.size() - 1
	var enemy := maxf(float(b.get("enemy_value", 10)) - float(b.get("enemy_losses", 0)), 1.0)
	var ratio := g.our_strength(b) / enemy
	# Безнадійно — відступити.
	if ratio < 0.55 and avail.has(retreat):
		return retreat
	# Найкраща тактика: б'є якомога більше можливих задумів ворога, не програє їм, і місцевість сприяє.
	var best := -1
	var best_score := -1e9
	for i: int in avail:
		if opts[i].has("incident_order"):
			if 1.0 > best_score:
				best_score = 1.0
				best = i
			continue
		var tid := str(opts[i].get("tactic", ""))
		if tid == "":
			continue
		var t := g._tactic(tid)
		var sc := 0.0
		for e: String in intel:
			if (t.get("beats", []) as Array).has(e):
				sc += 2.0 / intel.size()
			elif g.loses_to(tid, e):
				sc -= 2.0 / intel.size()
		sc += (g._terrain_mult(t, b) - 1.0) * 3.0
		if sc > best_score:
			best_score = sc
			best = i
	return best if best >= 0 else avail[0]


## Оцінка варіанта листа: що слабший стан, то дорожче кожне очко для нього.
func _score_option(g: RuinaGame, opt: Dictionary) -> float:
	if str(opt.get("special", "")) == "deposition_risk":
		return -30.0
	if str(opt.get("special", "")) == "grip_gamble":
		return -60.0
	if str(opt.get("special", "")) == "grip_force":
		return -80.0 + 120.0 * Grip.force_chance(g)
	if str(opt.get("special", "")) == "great_goal":
		return g.rng.randf() * 10.0
	if str(opt.get("special", "")) in ["union_council", "force_reunion"]:
		return 200.0
	if str(opt.get("special", "")) == "rival_revolt":
		return 50.0 + float((opt.get("effects", {}) as Dictionary).get("other_bank", 0))
	if str(opt.get("special", "")) == "pursue":
		return 3.0 if g.stat("army") > 12 else -1.0
	if str(opt.get("special", "")) == "bank_lost":
		return -500.0
	if str(opt.get("special", "")) == "peace" and str(opt.get("power", "")) == "other_bank":
		var long_war := g.year - int(g.war_started.get("other_bank", g.year)) >= 4
		if g.war_score_of("other_bank") <= -30 or (long_war and g.war_score_of("other_bank") < 50) or g.stat("unity") < 35:
			return 15.0
		return -50.0
	if str(opt.get("special", "")) == "peace":
		var bonus := 12.0 + (6.0 if bool(opt.get("return_land", false)) else 0.0)
		var pe: Dictionary = opt.get("effects", {})
		return bonus + float(pe.get("authority", 0)) * 0.6 + float(pe.get("money", 0)) * 0.5 + float(pe.get("unity", 0)) * 2.0
	var e: Dictionary = opt.get("effects", {})
	var sc := 0.0
	for k: String in e:
		if not (typeof(e[k]) in [TYPE_INT, TYPE_FLOAT]):
			continue
		var v := float(e[k])
		match k:
			"starshyna", "cossacks":
				sc += v * (3.0 if g.stat(k) < 30 else 1.2)
			"commoners", "gentry", "sich":
				sc += v * (1.5 if g.stat(k) < 25 else 0.6)
			"unity":
				sc += v * 2.0
			"tension":
				sc -= v * (1.5 if not g.flags.has("split") else 0.0)
			"money":
				sc += v * (0.8 if g.stat("money") < 15 else 0.3)
			"other_bank":
				sc += v * (2.5 if g.stat("other_bank") < 25 else 1.0)
			"seams":
				sc += v * (2.5 if g.stat("seams") < 35 else 0.8)
			"dependency":
				sc -= v * (3.0 if g.stat("dependency") >= 55 else 0.4)
			"authority":
				sc += v * 0.6
			"grip":
				sc += v * (3.0 if g.stat("grip") < 30 else 0.8)
			"legitimacy", "glory":
				sc += v * 0.4
			"army":
				sc += v * 1.0
			_:
				sc += v * 0.2
	if opt.has("battle"):
		sc -= 2.0
	return sc


# ---------------------------------------------------------------- розпорядження

func _orders(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
	_estate_orders(g, bot, rng)
	_build_orders(g, bot, rng)
	_council_orders(g, OS.get_environment("COUNCIL_BOT") if OS.get_environment("COUNCIL_BOT") != "" else bot, rng)
	match bot:
		"random":
			for k in 6:
				var a: Dictionary = g.data.actions[rng.randi_range(0, g.data.actions.size() - 1)]
				if a.get("special", "") == "declare_war":
					continue
				g.do_action(a["id"], _any_target(g, a, rng))
		"simple":
			for id: String in ["general_council", "both_banks_council", "sich_pay", "commoners_decree", "elders_council"]:
				g.do_action(id)
			if g.flags.has("split"):
				g.do_action("embassy", "other_bank")
			g.do_action("embassy", "poland")
		"smart":
			if OS.get_environment("NOCAMPAIGN") == "":
				Campaign.bot_orders(g)
			_smart_orders(g)


## Генеральна старшина: random — випадкові доручення й нагороди; simple — лише заповнює вакансії;
## smart — доручення за потребою, нагороди невірним, найкращий кандидат.
func _council_orders(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
	for oid: String in Council.office_ids(g):
		if Council.officer(g, oid).is_empty():
			var c := Council.candidates(g, oid)
			var best := 0
			if bot == "smart":
				for i in c.size():
					if float(c[i]["skill"]) * 10.0 + float(c[i]["loyalty"]) > float(c[best]["skill"]) * 10.0 + float(c[best]["loyalty"]):
						best = i
			elif bot == "random":
				best = rng.randi_range(0, c.size() - 1)
			Council.appoint(g, oid, best)
	if bot == "random":
		for oid: String in g.council:
			var ts := Council.tasks(g, oid)
			if rng.randf() < 0.3 and not ts.is_empty():
				Council.set_task(g, oid, str(ts[rng.randi_range(0, ts.size() - 1)]["id"]))
			if rng.randf() < 0.1:
				Council.reward(g, oid)
			if rng.randf() < 0.01:
				Council.dismiss(g, oid)
		return
	if bot != "smart":
		return
	var split := TwoBanks.active(g)
	var want := {
		"treasurer": "tolls" if g.stat("money") < 25 and g.stat("commoners") > 35 else ("merchants" if g.stat("money") < 10 and g.council_debt < 6.0 and OS.get_environment("NOMERCH") == "" else ("save" if g.stat("cossacks") > 50 else "tolls")),
		"suddia": "judge_willful" if g.stat("commoners") < 40 else ("land_disputes" if g.stat("gentry") < 35 or g.stat("starshyna") < 40 else "audit_estates"),
		"pysar": "hunt_plotters" if g.stat("grip") < 40 or Council.avg_loyalty(g) < 45 else ("watch_rival" if split else ("calm_banks" if not g.flags.has("split") else "correspondence")),
		"obozny": "fortify" if g.stat("ruined_regiments") > 0 and g.stat("money") > 15 else ("train_camp" if g.stat("glory") < 45 else "cannons"),
		"osaul": "drill" if g.stat("training") < float(g.data.rules.get("max_training", 6)) else "border",
		"khorunzhyi": "guard" if g.stat("grip") < 45 and g.stat("money") > 10 else ("tame" if g.stat("unity") < 45 else "hire"),
	}
	var skip := OS.get_environment("SKIP_OFFICES").split(",")
	for oid: String in want:
		if not skip.has(oid):
			Council.set_task(g, oid, str(want[oid]))
	if OS.get_environment("NOLURE") == "" and TwoBanks.active(g) and g.power_points >= 2 and g.stat("money") > 25.0:
		for oid: String in g.rival_council.keys():
			if CouncilEvents.lure_chance(g, oid) >= 0.4:
				CouncilEvents.lure(g, oid)
				break
	for oid: String in g.council:
		if OS.get_environment("NOREWARD") == "" and float(g.council[oid]["loyalty"]) < 40.0 and g.stat("money") > 18.0:
			Council.reward(g, oid)


## Ласка: прохання за потребою; привілеї — найдешевші для булави, коли стан незадоволений.
func _estate_orders(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
	if OS.get_environment("NOESTATES") != "":
		return
	if bot == "random":
		for e: String in Estates.ids(g):
			for q: Dictionary in Estates.requests(g, e):
				if rng.randf() < 0.3:
					Estates.ask(g, str(q["id"]))
			for p: Dictionary in Estates.privileges(g, e):
				if rng.randf() < 0.05:
					Estates.grant(g, str(p["id"]))
		return
	if bot != "smart":
		return
	var want: Array = []
	if g.stat("money") < 15:
		want += ["gentry_loan", "starshyna_loan", "commoners_carts"]
	if g.stat("grip") < 40:
		want += ["starshyna_vouch", "cossack_rada"]
	if g.stat("ruined_regiments") > 0:
		want.append("commoners_rebuild")
	if not g.active_wars().is_empty():
		want.append("cossack_volunteers")
	if g.stat("poland") < 50:
		want.append("gentry_envoys")
	for id: String in want:
		Estates.ask(g, id)
	for e: String in Estates.ids(g):
		if g.stat(e) < 35 and OS.get_environment("NOPRIV") == "":
			for p: Dictionary in Estates.privileges(g, e):
				if float(p.get("grip", 0)) >= -1.0 and g.stat("grip") > 45.0 and Estates.grant(g, str(p["id"])):
					return


## Будови: smart — млини й ярмарки, коли є запас грошей; потім вали на прикордонні й монастирі.
func _build_orders(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
	if OS.get_environment("NOBUILD") != "" or bot == "simple":
		return
	var ids: Array = g.regiments.keys()
	if bot == "random":
		if rng.randf() < 0.2:
			var t: Dictionary = Buildings.types(g)[rng.randi_range(0, Buildings.types(g).size() - 1)]
			Buildings.build(g, str(ids[rng.randi_range(0, ids.size() - 1)]), str(t["id"]))
		return
	if g.stat("money") < 30.0:
		return
	for tid: String in ["mills", "monastery", "fair", "school", "ramparts"]:
		for rid: String in ids:
			if Buildings.build(g, rid, tid):
				return


func _smart_orders(g: RuinaGame) -> void:
	var guard := 0
	while g.power_points > 0 and guard < 12:
		guard += 1
		var done := false
		for step: Array in _smart_plan(g):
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


## Черга бажаних розпоряджень цього моменту, від найнагальнішого.
func _smart_plan(g: RuinaGame) -> Array:
	var plan: Array = []
	var split := g.flags.has("split") and not g.flags.has("united")
	for rid: String in g.regiments:
		if bool(g.regiments[rid].get("rebel", false)):
			plan.append(["pacify_regiment", rid])
	for w: String in g.active_wars():
		if w != "other_bank" and g.year - int(g.war_started.get(w, g.year)) >= 2:
			plan.append(["peace_talks", w])
	if g.stat("starshyna") < 30 or g.stat("grip") < 30:
		plan.append(["elders_council", ""])
	if g.stat("cossacks") < 30:
		plan.append(["general_council", ""])
	if g.stat("commoners") < 25:
		plan.append(["commoners_decree", ""])
	if g.stat("money") < 6:
		plan.append(["emergency_tax", ""])
	if g.stat("unity") < (55 if split else 45):
		plan.append(["general_council", ""])
		if split:
			plan.append(["elders_council", ""])
			plan.append(["both_banks_council", ""])
	var unique := str(g.character.get("unique_action", ""))
	if unique != "":
		plan.append([unique, ""])
	if not g.flags.has("split"):
		plan.append(["both_banks_council", ""])
	if split:
		plan.append(["reunion_council", ""])
		if g.stat("dependency") >= 65:
			plan.append(["assert_independence", ""])
		if g.at_war("other_bank"):
			var ours := g.our_strength({"enemy_side": "other_bank", "ally": float(g.treaty_allies_for("other_bank")["total"])})
			var theirs := TwoBanks.rival_strength(g)
			if g.war_score_of("other_bank") >= 60 and ours >= theirs * 1.1:
				plan.append(["siege_rival_capital", ""])
			if g.war_score_of("other_bank") >= 85 or g.war_score_of("other_bank") <= -30 or g.stat("unity") < 35 \
					or (g.year - int(g.war_started.get("other_bank", g.year)) >= 4 and g.war_score_of("other_bank") < 50):
				plan.append(["peace_talks", "other_bank"])
			if ours >= theirs * 0.95 and g.season in [1, 2, 3]:
				plan.append(["campaign_war", "other_bank"])
			plan.append(["recruit", ""])
		if g.split_path == "patron" or g.stat("dependency") >= 40:
			plan.append(["patron_claim", ""])
			if g.stat(TwoBanks.patron(g)) < 65:
				plan.append(["embassy", TwoBanks.patron(g)])
		if g.stat("money") < 12:
			return plan + [["elders_council", ""]]
		if g.stat("authority") >= 15:
			plan.append(["bank_envoys", ""])
		plan.append(["bank_universal", ""])
		plan.append(["bank_metropolitan", ""])
		plan.append(["bank_sich", ""])
		plan.append(["both_banks_council", ""])
		if not g.patron_won_over() and g.stat(g.rival_patron()) >= 45 and not g.at_war(g.rival_patron()):
			plan.append(["embassy", g.rival_patron()])
	if g.flags.has("united"):
		# 0.17: зшити береги, позбутися претендента, гасити тривогу сусідів.
		if g.stat("seams") < 75:
			plan.append(["seams_tour", ""])
			plan.append(["seams_amnesty", ""])
			if g.stat("money") > 15:
				plan.append(["seams_privileges", ""])
		if bool(g.pretender.get("active", false)) and float(g.pretender.get("support", 0)) >= 40:
			if g.stat("money") > 30:
				plan.append(["pretender_ransom", ""])
			plan.append(["pretender_extradite", ""])
		for p: String in Union.POWERS:
			if float(g.alarm.get(p, 0)) >= 50 and not g.at_war(p):
				plan.append(["embassy", p])
		# 0.18: велика мета — розпорядження поточного кроку й прості кроки до умов.
		if GreatGoal.chosen(g) and not GreatGoal.done(g):
			for a: Dictionary in g.data.actions:
				if a.has("goal_only") and GreatGoal.action_current(g, a):
					plan.push_front([str(a["id"]), ""])
			match str(g.great_goal.get("id", "")):
				"black_sea":
					plan.append(["sich_pay", ""])
					plan.append(["crimea_raid", ""])
				"ruthenia":
					plan.append(["embassy", "poland"])
					plan.append(["embassy_honor", "poland"])
				"independent":
					plan.append(["assert_independence", ""])
				"hereditary":
					plan.append(["elders_council", ""])
	if g.stat("sich") < 30:
		plan.append(["sich_pay", ""])
	var losing := false
	for w: String in g.active_wars():
		if g.war_score_of(w) < 0:
			losing = true
	if losing:
		for p: String in ["moscow", "poland", "crimea", "ottomans"]:
			plan.append(["incite", p])
			plan.append(["ask_aid", p])
	# Дипломатія: не дати сусідам скотитися до війни, укладати вигідні договори.
	for p: String in ["crimea", "poland", "moscow", "ottomans"]:
		if not g.at_war(p) and g.stat(p) < 30:
			plan.append(["truce", p])
			plan.append(["court_gift", p])
	if g.stat("authority") < 40:
		var best := "moscow"
		for p: String in ["moscow", "poland", "ottomans"]:
			if g.stat(p) > g.stat(best):
				best = p
		plan.append(["embassy", best])
	plan.append(["recruit", ""])
	plan.append(["drill", ""])
	plan.append(["elders_council", ""])
	if not g.active_wars().is_empty() and g.stat("cavalry") < g.stat("army") * 0.15 and g.stat("money") > 40 and g.stat("unity") > 50:
		plan.append(["hire_cavalry", ""])
	return plan


func _any_target(g: RuinaGame, a: Dictionary, rng: RandomNumberGenerator) -> String:
	match str(a.get("target", "")):
		"power":
			return ["moscow", "poland", "crimea", "ottomans", "sich", "other_bank"][rng.randi_range(0, 5)]
		"regiment", "occupied_regiment", "rebel_regiment":
			var ks: Array = g.regiments.keys()
			return ks[rng.randi_range(0, ks.size() - 1)]
		"war_power":
			var aw := g.active_wars()
			return aw[0] if not aw.is_empty() else ""
		"tax_rate":
			return ["low", "normal", "high"][rng.randi_range(0, 2)]
	return ""


func _pct(n: int, total: int) -> String:
	return "%d%%" % roundi(100.0 * n / maxf(total, 1))


func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x in a:
		s += float(x)
	return s / a.size()


func _count_path(g: RuinaGame, key: String) -> void:
	var p := g.split_path_first if g.flags.has("split") else "без розколу"
	if not by_path.has(p):
		by_path[p] = {"games": 0, "win": 0, "kept": 0, "lost": 0, "union": 0, "union_years": [], "causes": {}, "kinds": {}}
	var row: Dictionary = by_path[p]
	row["games"] += 1
	row[key] += 1
	if g.flags.has("united"):
		row["union"] += 1
		for i in g.chronicle.size():
			var line: String = g.chronicle[i]
			if line.contains("Возз'єднання!") or line.contains("Возз'єднання силою!"):
				var kind := "сила" if line.contains("силою") else ("договір" if line.contains("договором") else ("повстання" if line.contains("Повсталі") else "рада"))
				row["kinds"][kind] = int(row["kinds"].get(kind, 0)) + 1
				for j in range(i, -1, -1):
					var m := RegEx.create_from_string("(Зима|Весна|Літо|Осінь) (\\d{4})").search(g.chronicle[j])
					if m:
						row["union_years"].append(int(m.get_string(2)))
						break
				break
	if key == "lost":
		var ck := g.result_text.substr(0, 22) + ("/після Возз." if g.flags.has("united") else "") + ("/%d" % (g.year / 5 * 5))
		row["causes"][ck] = int(row["causes"].get(ck, 0)) + 1


func _print_paths() -> void:
	print("  — за шляхом, обраним у листі про розкол:")
	for p: String in by_path:
		var r: Dictionary = by_path[p]
		print("  %-12s партій %4d  перемога %5s  без єдності %5s  поразка %5s  Возз'єднання %5s (≈%d р.; %s)" % [p, r["games"],
			_pct(r["win"], r["games"]), _pct(r["kept"], r["games"]), _pct(r["lost"], r["games"]), _pct(r["union"], r["games"]), roundi(_avg(r["union_years"])), str(r["kinds"])])
		print("               поразки: %s" % str(r["causes"]))
