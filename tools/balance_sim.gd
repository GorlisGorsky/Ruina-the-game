extends SceneTree
## Бот-симуляція балансу: сотні партій за кожного гетьмана трьома ботами.
## Запуск (без вікна, ~1–3 хв):
##   godot --headless --path . --script res://tools/balance_sim.gd -- [партій_на_персонажа]
## Друкує таблицю: перемога (єдина держава), державність без єдності, поразка,
## унія, середній рік поразки — загалом і за кожного гетьмана.
## Боти:
##   random — випадкові рішення в листах і розпорядження;
##   simple — ради й посольства щороку, перший доступний варіант у листах;
##   smart  — читає прогноз і загрози: латає найслабший стан, гальмує напругу,
##            після розколу йде до унії (посольства, переманювання, походи).

const CAPITALS := ["chyhyryn", "kyiv", "pereiaslav", "poltava"]

var games_per_character := 40


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		games_per_character = int(args[0])
	var d := GameData.new()
	d.load_all()
	for bot: String in ([str(args[1])] if args.size() > 1 else ["random", "simple", "smart"]):
		_run_bot(d, bot)
	quit(0)


func _run_bot(d: GameData, bot: String) -> void:
	var total := {"win": 0, "kept": 0, "lost": 0, "union": 0, "games": 0}
	var by_char := {}
	var defeat_years: Array = []
	var paths := {}
	var flips := {"до нас": 0, "відпало": 0, "походом": 0, "дій суперника": 0, "наших дій на полки": 0, "смертей суперника": 0}
	var union_years: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for c: Dictionary in d.characters:
		var row := {"win": 0, "kept": 0, "lost": 0, "union": 0, "games": 0, "causes": {}}
		for s in games_per_character:
			var g := RuinaGame.new(d)
			g.start(c["id"], CAPITALS[s % CAPITALS.size()], 1000 + s * 7)
			var safety := 0
			while not g.game_over and safety < 900:
				safety += 1
				if g.phase() == "events":
					_answer(g, bot, rng)
				else:
					_orders(g, bot, rng)
					g.end_year()
			for line: String in g.chronicle:
				if line.contains("Полк перейшов до нас"):
					flips["до нас"] += 1
				elif line.contains("Полк відпав"):
					flips["відпало"] += 1
				elif line.contains("З-за Дніпра:"):
					flips["дій суперника"] += 1
				elif line.contains("хилиться до нас"):
					flips["наших дій на полки"] += 1
				elif line.contains("Помер гетьман з-за Дніпра"):
					flips["смертей суперника"] += 1
			flips["походом"] += g.captured_by_force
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
			if g.flags.has("united"):
				row["union"] += 1
				paths[g.union_path] = int(paths.get(g.union_path, 0)) + 1
		by_char[c["id"]] = row
		for k in ["win", "kept", "lost", "union", "games"]:
			total[k] += row[k]
	print("\n=== Бот «%s»: %d партій" % [bot, total["games"]])
	print("  перемога %s · без єдності %s · поразка %s · унія %s · рік поразки ≈ %d" % [
		_pct(total["win"], total["games"]), _pct(total["kept"], total["games"]), _pct(total["lost"], total["games"]),
		_pct(total["union"], total["games"]), roundi(_avg(defeat_years))])
	print("  шляхи до унії: %s" % str(paths))
	print("  за партію в середньому: %s" % ", ".join(flips.keys().map(func(k: String) -> String: return "%s %.1f" % [k, flips[k] / float(total["games"])])))
	for cid: String in by_char:
		var r: Dictionary = by_char[cid]
		print("  %-18s перемога %5s  без єдності %5s  поразка %5s  унія %5s  %s" % [cid,
			_pct(r["win"], r["games"]), _pct(r["kept"], r["games"]), _pct(r["lost"], r["games"]), _pct(r["union"], r["games"]), str(r["causes"])])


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
	if str(opt.get("special", "")) == "union_council":
		return 100.0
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
				sc += v * 1.0
			"authority":
				sc += v * 0.6
			"army":
				sc += v * 1.0
			_:
				sc += v * 0.2
	if opt.has("battle"):
		sc -= 2.0
	return sc


# ---------------------------------------------------------------- розпорядження

func _orders(g: RuinaGame, bot: String, rng: RandomNumberGenerator) -> void:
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
			_smart_orders(g)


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
const FOCUS := {"vyhovsky": "pen", "teteria": "pen", "doroshenko": "pen", "bohun": "sabre", "sirko": "sabre",
	"briukhovetsky": "black", "mnohohrishny": "black", "samoilovych": "master", "somko": "master", "yurii_khmelnytsky": "master"}


func _smart_plan(g: RuinaGame) -> Array:
	var plan: Array = []
	var split := g.flags.has("split") and not g.flags.has("united")
	for rid: String in g.regiments:
		if bool(g.regiments[rid].get("rebel", false)):
			plan.append(["pacify_regiment", rid])
	if split:
		for rid: String in g.regiments:
			if g.is_controlled(rid) and rid != g.capital_id and g.sway(rid) >= 0 and g.sway(rid) < 35:
				plan.append(["appoint_colonel", rid])
	for w: String in g.active_wars():
		if g.year - int(g.war_started.get(w, g.year)) >= 2:
			plan.append(["peace_talks", w])
	if g.stat("starshyna") < 30:
		plan.append(["elders_council", ""])
	if g.stat("cossacks") < 30:
		plan.append(["general_council", ""])
	if g.stat("commoners") < 25:
		plan.append(["commoners_decree", ""])
	if g.stat("money") < 6:
		plan.append(["emergency_tax", ""])
	if g.stat("unity") < 45:
		plan.append(["general_council", ""])
	# Кожен гетьман іде своїм шляхом до унії (щоб перевірити всі чотири).
	var focus := str(FOCUS.get(str(g.character.get("id", "")), "master"))
	if split:
		match focus:
			"sabre":
				var weakest := ""
				for rid: String in g.regiments:
					if g.regiments[rid]["owner"] == RuinaGame.RIVAL and not g.data.regiment(rid).get("fortress", false):
						weakest = rid
				if weakest != "" and g.our_strength({"enemy_side": "rival"}) >= g.rival_army * 1.1:
					if g.power_points < 2 and g.season in [0, 1]:
						return plan  # беремо очки влади на літній похід
					plan.append(["campaign", weakest])
				plan.append(["recruit", ""])
				plan.append(["drill", ""])
			"black":
				for k: String in ["cossacks", "commoners", "sich"]:
					if g.stat(k) < 75:
						plan.append({"cossacks": ["general_council", ""], "commoners": ["commoners_decree", ""], "sich": ["sich_pay", ""]}[k])
			"pen":
				var prot := "moscow"
				for p: String in ["moscow", "poland", "ottomans"]:
					if g.stat(p) > g.stat(prot) and not g.at_war(p):
						prot = p
				if g.stat(prot) < 72:
					plan.append(["embassy", prot])
				if g.stat("other_bank") < 70:
					plan.append(["embassy", "other_bank"])
	if split:
		# Полк суперника, що найближчий до переходу, — дотиснути першим.
		var ripe := ""
		for rid: String in g.regiments:
			if g.regiments[rid]["owner"] == RuinaGame.RIVAL and (ripe == "" or g.sway(rid) > g.sway(ripe)):
				ripe = rid
		var sway_used := 0
		for act: String in ["promise_liberties", "universal_commoners", "lure_colonel", "bribe_starshyna"]:
			sway_used += int(g.actions_used.get(act, 0))
		if ripe != "" and sway_used < (3 if focus == "master" else 1):
			for act: String in ["promise_liberties", "universal_commoners", "lure_colonel", "bribe_starshyna"]:
				plan.append([act, ripe])
	var unique := str(g.character.get("unique_action", ""))
	if unique != "":
		plan.append([unique, ""])
	if not g.flags.has("split"):
		plan.append(["both_banks_council", ""])
	if split:
		if g.stat("other_bank") < 80:
			plan.append(["both_banks_council", ""])
			if not g.patron_won_over() and g.stat(g.rival_patron()) >= 45:
				plan.append(["embassy", g.rival_patron()])
			plan.append(["embassy", "other_bank"])
		# Хиткі наші полки — спершу втримати.
		for rid: String in g.regiments:
			if g.is_controlled(rid) and rid != g.capital_id and g.sway(rid) >= 0 and g.sway(rid) < 38:
				plan.append(["appoint_colonel", rid])
		var cond := g.union_conditions()
		plan.append(["union_council", ""])
		if not cond["protector"]:
			var prot := "moscow"
			for p: String in ["moscow", "poland", "ottomans"]:
				if g.stat(p) > g.stat(prot) and not g.at_war(p):
					prot = p
			for t: String in g.treaties_with(prot):
				if str(g.data.diplomacy["treaties"][t].get("kind", "")) == "protectorate":
					plan.append(["@sign", t])
			plan.append(["embassy", prot])
		# Полк суперника, найближчий до переходу.
		var best := ""
		var targets: Array = []
		for rid: String in g.regiments:
			if g.regiments[rid]["owner"] == RuinaGame.RIVAL:
				targets.append(rid)
				if best == "" or g.sway(rid) > g.sway(best):
					best = rid
		if best != "":
			if g.our_strength({"enemy_side": "rival"}) >= g.rival_army * 1.25:
				plan.append(["campaign", targets[0]])
			for act: String in ["promise_liberties", "universal_commoners", "lure_colonel", "bribe_starshyna"]:
				plan.append([act, best])
			plan.append(["recruit", ""])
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
	return plan


func _any_target(g: RuinaGame, a: Dictionary, rng: RandomNumberGenerator) -> String:
	match str(a.get("target", "")):
		"power":
			return ["moscow", "poland", "crimea", "ottomans", "sich", "other_bank"][rng.randi_range(0, 5)]
		"regiment", "occupied_regiment", "rebel_regiment", "rival_regiment":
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
