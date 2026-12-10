class_name TwoBanks
extends RefCounted
## Розкол 2.0: що стається після розколу по Дніпру (rules.two_banks).
##
## Розкол одразу забирає все, що стоїть за Дніпром: частку війська (за реєстровими
## козаками полків), 30 % скарбниці, людей і податки. Окремі полки берег не міняють:
## інший берег стає вашим лише цілим — через Возз'єднання силою чи Возз'єднання.
##
## Шкали:
##   «Терези» (stat other_bank, 0–100): 50 — рівновага, 100 — уся Україна хилиться до вас
##   (Возз'єднання), 0 — до суперника (рада вашого берега кличе його гетьманом).
##   «Залежність» (stat dependency, 0–100) від покровителя (Ліво — Москва, Право — Корона):
##   дає гроші й корпус у боях, але забирає податки (воєводи), злить чернь і козацтво;
##   100 — інкорпорація, кінець держави. У суперника своя залежність (game.rival_dependency).
##   Щороку терези зсуваються на (залежність суперника − ваша залежність) / 10:
##   хто ближче до Москви чи Варшави, той менш привабливий для іншого берега.
##
## Шлях обирають у листі про розкол (game.split_path):
##   war    — «Оголосити зрадником»: одразу війна з іншим берегом (рахунок, бої, мир;
##            рахунок ≥ 85 % або взята столиця — Возз'єднання силою);
##   patron — «Просити помочі покровителя»: корпус і гроші зараз, залежність +45,
##            щорічні вимоги; Возз'єднання через договір покровителів або бунт за Дніпром;
##   scales — «Відкласти рішення»: велика дія з іншим берегом раз на сезон діє ×1,25;
##            Возз'єднання радою обох берегів (терези ≥ council_at) або повстанням за Дніпром.
## Шлях можна змінити пізніше: оголосити війну, укласти мир, показати самостійність.

const PATHS := ["war", "patron", "scales"]


static func rules(game: RuinaGame) -> Dictionary:
	return game.data.rules.get("two_banks", {})


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return rules(game).get(key, default_value)


static func active(game: RuinaGame) -> bool:
	return game.flags.has("split") and not game.flags.has("united")


static func path_title(game: RuinaGame, path: String) -> String:
	return str(((rules(game).get("paths", {}) as Dictionary).get(path, {}) as Dictionary).get("title", path))


## Покровитель гравця: обраний (patron) або за берегом.
static func patron(game: RuinaGame) -> String:
	if game.patron != "":
		return game.patron
	return "moscow" if game.player_bank == "left" else "poland"


static func dependency_level(game: RuinaGame, value: float = -1.0) -> String:
	var v := game.stat("dependency") if value < 0.0 else value
	for pair: Array in r(game, "dependency_levels", []):
		if v >= float(pair[0]):
			return str(pair[1])
	return ""


## Що дає залежність зараз (найвищий досягнутий поріг dependency_effects).
static func dependency_effects(game: RuinaGame, value: float = -1.0) -> Dictionary:
	var v := game.stat("dependency") if value < 0.0 else value
	var fx: Dictionary = r(game, "dependency_effects", {})
	var best := -1
	for k: String in fx:
		if k.begins_with("_"):
			continue
		if v >= float(k) and int(k) > best:
			best = int(k)
	return fx.get(str(best), {}) if best >= 0 else {}


## Корпус покровителя в бою (тис.): гравцеві — проти всіх, крім самого покровителя.
static func patron_corps(game: RuinaGame, enemy_side: String) -> float:
	if not active(game) or enemy_side == patron(game) or game.at_war(patron(game)):
		return 0.0
	return float(dependency_effects(game).get("corps", 0))


## Корпус покровителя суперника: допомагає йому в боях з нами.
static func rival_corps(game: RuinaGame) -> float:
	if not active(game) or game.patron_won_over():
		return 0.0
	return float(dependency_effects(game, game.rival_dependency).get("corps", 0))


## Полки для набору війська після розколу: різницю берегів (9 полків проти 7) згладжено shock_equalize, щоб Лівобережжя не було приречене.
static func muster_regiments(game: RuinaGame, n: int) -> float:
	if not active(game):
		return float(n)
	var half := float(game.data.regiments.size()) / 2.0
	return half + (float(n) - half) * float(r(game, "shock_equalize", 1.0))


## Вся сила суперника в бою: його військо й корпус покровителя.
static func rival_strength(game: RuinaGame) -> float:
	return game.rival_army + rival_corps(game)


## Множник податків: воєводи (залежність) і хиткі терези (старшина вагається).
static func tax_mult(game: RuinaGame) -> float:
	if not active(game):
		return 1.0
	var m := float(dependency_effects(game).get("tax_mult", 1.0))
	if game.stat("other_bank") <= float(r(game, "waver_at", 20)):
		m *= float(r(game, "waver_tax_mult", 0.8))
	return m


## Частка «митá й оренди», що лишилася після розколу: за кількістю своїх полків.
static func base_income_share(game: RuinaGame) -> float:
	if not active(game):
		return 1.0
	var real := float(game.own_regiment_count()) / maxf(float(game.data.regiments.size()), 1.0)
	return 0.5 + (real - 0.5) * float(r(game, "shock_equalize", 1.0))


# ---------------------------------------------------------------- розкол

## Лист про розкол: числа шоку й три шляхи (плюс протидія з data/events.json).
static func split_event(game: RuinaGame) -> Dictionary:
	var base: Dictionary = game.data.event("split").duplicate(true)
	var shock := split_shock(game)
	var other := "Лівобережжя" if game.player_bank == "right" else "Правобережжя"
	var p := patron(game)
	var pname := str(game.data.powers.get(p, p))
	var paths: Dictionary = rules(game).get("paths", {})
	var rc := pick_rival(game)
	base["text"] = str(base.get("text", "")) + "\n\n" + rival_intro(game, rc) + ("\n\nЗа Дніпром лишаються полки (%d): з ними підуть %d тис. козаків із %d, %d тис. зл. зі скарбниці й податки %s. " % [
		int(shock["regiments"]), roundi(shock["army"]), roundi(game.stat("army")), roundi(shock["money"]), other.trim_suffix("я") + "я"]) + \
		"Що робити з гетьманом, якого обрало %s?" % other
	var opts: Array = []
	var war: Dictionary = paths.get("war", {})
	opts.append({"text": "Оголосити суперника зрадником: війна за булаву", "special": "split", "path": "war",
		"effects": _merge({"unity": -8}, war.get("effects", {})),
		"hint": "Одразу війна з іншим берегом: рахунок, бої, мир. Рахунок ≥ 85 %% або взята столиця суперника — Возз'єднання силою. Залежність %d." % int(war.get("dependency", 10))})
	var pat: Dictionary = paths.get("patron", {})
	opts.append({"text": "Просити помочі в покровителя (%s)" % pname, "special": "split", "path": "patron",
		"effects": _merge({"unity": -8, p: float(pat.get("patron_relations", 10))}, pat.get("effects", {})),
		"hint": "Корпус і гроші зараз, але залежність %d і щорічні вимоги покровителя. Возз'єднання — договором покровителів або коли за Дніпром повстануть проти свого протектора." % int(pat.get("dependency", 45))})
	var sc: Dictionary = paths.get("scales", {})
	opts.append({"text": "Відкласти рішення: схиляти берег листами й радами", "special": "split", "path": "scales",
		"effects": _merge({"unity": -8}, sc.get("effects", {})),
		"hint": "Без війни й без чужої помочі. Великі дії з іншим берегом діють ×1,25; терези ≥ +60 — рада про Возз'єднання."})
	for o: Dictionary in base.get("options", []):
		if str(o.get("special", "")) != "split":
			opts.append(o)  # протидія: відкласти розкол на рік
	base["options"] = opts
	base["style"] = "split"
	return base


static func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for k: String in b:
		out[k] = float(out.get(k, 0)) + float(b[k])
	return out


## Скільки забирає розкол: полки, військо, гроші, люди.
static func split_shock(game: RuinaGame) -> Dictionary:
	var lost := 0
	var lost_cossacks := 0.0
	var all_cossacks := 0.0
	var lost_pop := 0.0
	var all_pop := 0.0
	for id: String in game.regiments:
		if game.regiments[id]["owner"] != RuinaGame.PLAYER:
			continue
		var reg := game.data.regiment(id)
		all_cossacks += float(reg.get("registered_cossacks", 2000))
		all_pop += float(reg.get("population", 70))
		if str(reg.get("bank", "")) != game.player_bank:
			lost += 1
			lost_cossacks += float(reg.get("registered_cossacks", 2000))
			lost_pop += float(reg.get("population", 70))
	# Береги нерівні (правий більший), тож шок розколу зближено до половини: rules.two_banks.shock_equalize.
	var k := float(r(game, "shock_equalize", 1.0))
	var share := 0.5 + (lost_cossacks / maxf(all_cossacks, 1.0) - 0.5) * k
	var pop_share := 0.5 + (lost_pop / maxf(all_pop, 1.0) - 0.5) * k
	return {"regiments": lost, "share": share, "army": game.stat("army") * share,
		"money": maxf(game.stat("money"), 0.0) * float(r(game, "treasury_loss", 0.3)),
		"population": game.stat("population") * pop_share}


static func apply_split(game: RuinaGame, path: String) -> void:
	var shock := split_shock(game)
	game.flags["split"] = true
	game.pending_split = false
	game.split_since = game.date_label()
	game.split_log = [{"label": game.date_label(), "year": game.year, "season": game.season, "scales": float(((rules(game).get("paths", {}) as Dictionary).get(path, {}) as Dictionary).get("scales", 50)), "war": null}]
	for id: String in game.regiments:
		if game.data.regiment(id).get("bank", "") != game.player_bank and game.regiments[id]["owner"] == RuinaGame.PLAYER:
			game.regiments[id]["owner"] = RuinaGame.RIVAL
			game.regiments[id]["rebel"] = false
	game.initial_rival_regiments = game.rival_regiment_count()
	game.add_stat("army", -float(shock["army"]))
	game.add_stat("money", -float(shock["money"]))
	game.add_stat("population", -float(shock["population"]))
	game.rival_army = maxf(float(shock["army"]), float(r(game, "min_rival_army", 8)))
	game.patron = "moscow" if game.player_bank == "left" else "poland"
	game.rival_character = pick_rival(game)
	var tr := rival_trait(game)
	game.rival_path = rival_path_for(game, str(game.rival_character.get("id", "")))
	var bank_name := "Лівобережжя" if game.player_bank == "right" else "Правобережжя"
	game.log_line("[b]Розкол![/b] %s обрало гетьманом: %s. За Дніпро пішли %d тис. козаків і %d тис. зл. скарбниці. Усе про розкол — на печатці «Розкол» унизу." % [
		bank_name, game.rival_character.get("name", "?"), roundi(shock["army"]), roundi(shock["money"])])
	var p: Dictionary = (rules(game).get("paths", {}) as Dictionary).get(path, {})
	game.rival_dependency = float(p.get("rival_dependency", 40))
	if game.rival_path == "patron":
		game.rival_dependency += 15.0
	game.rival_dependency = clampf(game.rival_dependency + float(tr.get("dependency", 0)), 0.0, 95.0)
	game.rival_army += float(tr.get("army", 0))
	game.rival_grip = float(Grip.r(game, "rival", {}).get("start", 55)) + float(tr.get("grip", 0))
	game.rival_glory = 50.0
	Council.seat_rival(game)
	set_path(game, path, true)


## Кого обрав інший берег: живий гетьман з історичного списку того берега
## (rules.two_banks.rival_pool), інакше будь-хто живий. Вибір пам'ятається до розколу.
static func pick_rival(game: RuinaGame) -> Dictionary:
	var me := str(game.character.get("id", ""))
	var cur := game.split_rival_id
	if cur != "" and cur != me and game.figure_alive(cur):
		return game.data.character(cur)
	var other_bank := "left" if game.player_bank == "right" else "right"
	var pool: Array = (r(game, "rival_pool", {}) as Dictionary).get(other_bank, [])
	var cands: Array = []
	for cid: String in pool:
		if cid != me and game.figure_alive(cid) and not game.data.character(cid).is_empty():
			cands.append(cid)
	if cands.is_empty():
		for c: Dictionary in game.data.characters:
			if str(c["id"]) != me and game.figure_alive(str(c["id"])):
				cands.append(str(c["id"]))
	game.split_rival_id = str(cands[game.rng.randi_range(0, cands.size() - 1)])
	return game.data.character(game.split_rival_id)


## Вдача суперника (rules.two_banks.rival_traits): army, growth, push, dependency, text, advice.
static func rival_trait(game: RuinaGame, cid: String = "") -> Dictionary:
	if cid == "":
		cid = str(game.rival_character.get("id", ""))
	return (r(game, "rival_traits", {}) as Dictionary).get(cid, {})


## Резиденція суперника на карті (rules.two_banks.rival_capitals).
static func rival_capital(game: RuinaGame) -> String:
	if not active(game):
		return ""
	var bank := "left" if game.player_bank == "right" else "right"
	var caps: Dictionary = r(game, "rival_capitals", {})
	var own := str(caps.get(str(game.rival_character.get("id", "")), ""))
	if own != "" and str(game.data.regiment(own).get("bank", "")) == bank:
		return own
	return str(caps.get(bank, ""))


## Хто такий суперник і чого від нього чекати: для листа про розкол і картки берега.
static func rival_intro(game: RuinaGame, c: Dictionary) -> String:
	var tr := rival_trait(game, str(c.get("id", "")))
	var other := "Лівобережжя" if game.player_bank == "right" else "Правобережжя"
	var path := rival_path_for(game, str(c.get("id", "")))
	var how := {"war": "Шукатиме булави шаблею: чекайте походу, щойно стане сильнішим.",
		"patron": "Шукатиме помочі в покровителя й дедалі глибше загрузатиме в залежності.",
		"scales": "Схилятиме ваші полки на свій бік листами й радами, без великої війни."}
	var t := "Гетьман %s тепер — [b]%s[/b]" % [other, c.get("name", "?")]
	if tr.has("title"):
		var tt := str(tr["title"])
		t += ", %s" % (tt.left(1).to_lower() + tt.substr(1))
	t += ". " + str(tr.get("text", "")) + " " + str(how.get(path, ""))
	return t.strip_edges()


static func rival_path_for(game: RuinaGame, cid: String) -> String:
	var rp: Dictionary = r(game, "rival_paths", {})
	for k: String in ["war", "patron"]:
		if (rp.get(k, []) as Array).has(cid):
			return k
	return "scales"


## Обрати або змінити шлях. Початок (first) ставить стартові терези й залежність.
static func set_path(game: RuinaGame, path: String, first: bool = false) -> void:
	var prev := game.split_path
	game.split_path = path
	if first:
		game.split_path_first = path
	var p: Dictionary = (rules(game).get("paths", {}) as Dictionary).get(path, {})
	if first:
		game.stats["other_bank"] = float(p.get("scales", 50))
		game.stats["dependency"] = float(p.get("dependency", 15))
	match path:
		"war":
			if not game.at_war("other_bank"):
				game.set_flag("war_other_bank")
				game.war_goal["other_bank"] = "reunite"
		"patron":
			if not first:
				game.add_stat("dependency", 20)
				game.add_stat(patron(game), 8)
				game.add_stat("army", 4)
				game.add_stat("money", 6)
	if prev != "" and prev != path:
		game.log_line("Шлях після розколу змінено: «%s» → «%s»." % [path_title(game, prev), path_title(game, path)])
	else:
		game.log_line("Обрано шлях: «%s»." % path_title(game, path))


# ---------------------------------------------------------------- щосезону

## Зсув терезів за сезон: опір суперника, різниця залежностей, Андрусів.
static func season_parts(game: RuinaGame) -> Array:
	var out: Array = []
	if not active(game):
		return out
	var q := 0.25
	var res := float((r(game, "rival_resistance", {}) as Dictionary).get(game.rival_path, -3))
	if game.flags.has("andrusovo"):
		res *= 2.0
	if game.patron_won_over():
		res *= float((game.data.diplomacy.get("rival_ai", {}) as Dictionary).get("patron_friend_resistance_mult", 0.0))
	out.append(["опір гетьмана з-за Дніпра", res * q])
	var ob := game.stat("other_bank")
	if absf(ob - 50.0) >= 2.0:
		var label := "берег не хоче чужого гетьмана" if ob > 50.0 else "ваш берег не хоче чужого гетьмана"
		out.append([label, -(ob - 50.0) / float(r(game, "reversion_div", 4)) * q])
	var cap := float(r(game, "dependency_drift_cap", 4))
	var drift := clampf((game.rival_dependency - game.stat("dependency")) / float(r(game, "dependency_drift_div", 10)), -cap, cap)
	if absf(drift) >= 0.05:
		out.append(["залежність: суперник %d, ви %d" % [roundi(game.rival_dependency), roundi(game.stat("dependency"))], drift * q])
	return out


static func season_tick(game: RuinaGame) -> void:
	if not active(game):
		return
	for p: Array in season_parts(game):
		game.add_stat("other_bank", float(p[1]))
	var q := 0.25
	game.rival_dependency = clampf(game.rival_dependency + float((r(game, "rival_dependency_per_year", {}) as Dictionary).get(game.rival_path, 3)) * q, 0.0, 95.0)
	var own := float((r(game, "own_dependency_per_year", {}) as Dictionary).get(game.split_path, 0))
	if game.flags.has("andrusovo"):
		own += 2.0
	game.add_stat("dependency", own * q)
	# військо суперника: козаки з його полків, доки є місце
	var regs := muster_regiments(game, game.rival_regiment_count())
	var room := float(r(game, "rival_army_cap_per_regiment", 2.5)) * regs - game.rival_army
	game.rival_army += clampf(float(r(game, "rival_muster_per_regiment", 0.15)) * regs * q, 0.0, maxf(room, 0.0))


## Залежність і її наслідки за рік (статті прогнозу).
static func year_parts(game: RuinaGame, parts: Dictionary) -> void:
	if not active(game):
		return
	var fx := dependency_effects(game)
	var label := "покровитель: %s" % dependency_level(game).to_lower()
	for k: String in fx:
		if k in ["corps", "tax_mult", "money"]:
			continue
		game._part(parts, k, label, float(fx[k]))
	if game.stat("other_bank") <= float(r(game, "waver_at", 20)):
		game._part(parts, "unity", "старшина хилиться за Дніпро", -2.0)


## Гроші від покровителя (стаття доходу).
static func patron_money(game: RuinaGame) -> float:
	if not active(game) or game.at_war(patron(game)):
		return 0.0
	return float(dependency_effects(game).get("money", 0))


## Листи сезону: вимога покровителя, криза, бунт за Дніпром, повернення вигнаного гетьмана.
static func queue_events(game: RuinaGame) -> void:
	if game.flags.has("united") and game.fragile_seasons > 0:
		game.fragile_seasons -= 1
		if game.rng.randf() < float(r(game, "fragile_return_chance", 0.2)):
			game.event_queue.append(_return_event(game))
			game.fragile_seasons = 0
		elif game.fragile_seasons == 0:
			game.log_line("[b]Єдність закріплено.[/b] Обидва береги визнали одну булаву, і ніхто вже не кличе іншого гетьмана.")
		return
	if not active(game):
		return
	if game.stat("other_bank") <= float(r(game, "crisis_at", 0)) and not game.flags.has("bank_crisis_cd"):
		game.set_timed_flag("bank_crisis_cd", int(r(game, "crisis_cooldown_years", 2)))
		game.event_queue.append(_crisis_event(game))
	if game.season == int(r(game, "patron_demand_season", 1)) and (game.split_path == "patron" or game.stat("dependency") >= float(r(game, "patron_demand_from", 25))):
		var ev := _demand_event(game)
		if not ev.is_empty():
			game.event_queue.append(ev)
	if game.season == 2 and game.rival_dependency >= float(r(game, "rival_revolt_at", 80)) and game.rng.randf() < float(r(game, "rival_revolt_chance", 0.3)):
		game.event_queue.append(_rival_revolt_event(game))


static func _demand_event(game: RuinaGame) -> Dictionary:
	var p := patron(game)
	var list: Array = (game.data.diplomacy.get("patron_demands", {}) as Dictionary).get(p, [])
	if list.is_empty():
		return {}
	var d: Dictionary = list[game.rng.randi_range(0, list.size() - 1)]
	var seal: String = {"moscow": "moscow", "poland": "poland", "ottomans": "porte"}.get(p, "chancery")
	return {
		"id": "patron_demand", "kind": "special", "title": str(d.get("title", "Вимога покровителя")),
		"letter": {"from": "Посли: %s" % game.data.powers.get(p, p), "signature": "Посли", "place": "З двору покровителя", "seal": seal},
		"text": str(d.get("text", "")) + " Залежність зараз %d (%s)." % [roundi(game.stat("dependency")), dependency_level(game).to_lower()],
		"options": [
			{"text": str(d.get("accept_text", "Погодитися")), "effects": d.get("accept", {})},
			{"text": str(d.get("refuse_text", "Відмовити")), "effects": d.get("refuse", {})},
		],
	}


static func _crisis_event(game: RuinaGame) -> Dictionary:
	var rival := str(game.rival_character.get("name", "суперника"))
	return {
		"id": "bank_crisis", "kind": "special", "title": "Рада кличе гетьмана з-за Дніпра",
		"letter": {"from": "Генеральний осавул", "signature": "Осавул генеральний", "place": "Писано в {capital_loc}", "seal": "secret"},
		"text": "Ясновельможний гетьмане! Терези впали до краю: полковники нашого берега з'їхалися на раду й хочуть кликати на гетьманство суперника — %s. Якщо нічого не вдіяти, булаву відберуть." % rival,
		"options": [
			{"text": "Перекупити й умовити раду (авторитет −20, 10 тис. зл.)", "requires": [["authority", ">=", 20], ["money", ">=", 10]],
				"effects": {"authority": -20, "money": -10, "other_bank": 25, "starshyna": -3}},
			{"text": "Розігнати раду силою", "requires": [["army", ">=", 8]], "effects": {"other_bank": 20, "unity": -6, "starshyna": -8, "cossacks": -4}},
			{"text": "Скласти булаву", "effects": {}, "special": "bank_lost"},
		],
	}


static func _rival_revolt_event(game: RuinaGame) -> Dictionary:
	var rp := game.rival_patron()
	var pname := str(game.data.powers.get(rp, rp))
	var add := float(r(game, "rival_revolt_scales", 25))
	var at := int(r(game, "rival_revolt_reunite_at", 60))
	var opts: Array = [
		{"text": "Підтримати повсталих грошима (8 тис. зл.)", "requires": [["money", ">=", 8]], "effects": {"money": -8, "other_bank": add, rp: -10}, "special": "rival_revolt",
			"hint": "Якщо терези після цього сягнуть %+d, повсталі покличуть вас гетьманом обох берегів." % ((at - 50) * 2)},
		{"text": "Лише стежити", "effects": {"other_bank": add * 0.5}},
	]
	game.rival_dependency = maxf(game.rival_dependency - 30.0, 20.0)
	return {
		"id": "rival_revolt", "kind": "special", "title": "За Дніпром повстали проти протектора",
		"letter": {"from": "Старшина з-за Дніпра", "signature": "Старшина іншого берега", "place": "З-за Дніпра", "seal": "starshyna"},
		"text": "Залежність гетьмана з-за Дніпра від держави «%s» стала нестерпною: козаки б'ють воєвод і залоги, а люди кажуть, що ліпше вже під вашу булаву." % pname,
		"history": "1668 року Брюховецький, якого ненавиділи за Московські статті, сам підняв повстання проти воєвод — і загинув, а Дорошенко на кілька місяців став гетьманом обох берегів.",
		"options": opts,
	}


static func _return_event(game: RuinaGame) -> Dictionary:
	var rival := str(game.rival_character.get("name", "Колишній гетьман"))
	var army := maxf(game.rival_army * float(r(game, "fragile_return_army", 0.6)), 6.0) + float(dependency_effects(game, game.rival_dependency).get("corps", 0))
	return {
		"id": "rival_return", "kind": "special", "title": "%s повертається з чужим військом" % rival,
		"letter": {"from": "Прикордонний сотник", "signature": "Сотник", "place": "З переправи", "seal": "starshyna"},
		"text": "Скинутий гетьман з-за Дніпра втік до покровителя й повертається з його військом. Якщо його не спинити, берег знову розколеться.",
		"history": "Скинуті гетьмани Руїни не раз поверталися з чужими арміями: Юрій Хмельницький з турками 1677 року, Ханенко з поляками.",
		"options": [
			{"text": "Зустріти й розбити", "battle": {"enemy": army, "enemy_side": "rival", "rival_return": true,
				"win": {"authority": 5, "unity": 3}, "draw": {"unity": -3}, "loss": {"unity": -6}}},
			{"text": "Відкупитися (15 тис. зл.)", "requires": [["money", ">=", 15]], "effects": {"money": -15, "authority": -5}},
		],
	}


# ---------------------------------------------------------------- Возз'єднання

## Возз'єднання (kind: force — силою, council — радою, treaty — договором, revolt — запрошенням).
static func reunite(game: RuinaGame, kind: String) -> void:
	if not active(game):
		return
	game.flags["united"] = true
	for id: String in game.regiments:
		if game.regiments[id]["owner"] == RuinaGame.RIVAL:
			game.regiments[id]["owner"] = RuinaGame.PLAYER
			game.regiments[id]["loyalty"] = mini(int(game.regiments[id]["loyalty"]), 50)
	if game.at_war("other_bank"):
		game.clear_flag("war_other_bank")
	game.add_stat("army", game.rival_army * 0.5)
	# Старшина суперника йде на вакантні уряди; решта роз'їжджається.
	for oid: String in game.rival_council:
		if not game.council.has(oid):
			var o: Dictionary = game.rival_council[oid]
			o["loyalty"] = minf(float(o.get("loyalty", 50)), 40.0)
			game.council[oid] = o
	game.rival_council = {}
	game.fragile_seasons = 0  # 0.17: замість «крихких сезонів» — претендент і шви (Union)
	game.reunion_info = {"kind": kind, "date": game.date_label(), "since": game.split_since, "year": game.year}
	var title := "Возз'єднання!"
	var text := "Рада обох берегів визнала вашу булаву. Гетьманщина знову єдина."
	match kind:
		"force":
			title = "Возз'єднання силою!"
			text = "Суперник склав булаву, і полки з-за Дніпра присягли вам. Та силою здобуте треба ще втримати."
			game.apply_effects(r(game, "force_reunion", {}))
			game.add_stat(game.rival_patron(), float(r(game, "force_reunion_patron_relations", -20)))
		"treaty":
			text = "Покровителі домовилися, і за договором інший берег перейшов під вашу булаву. Але ціна — ще більша залежність."
			game.add_stat("dependency", float(r(game, "patron_claim_dependency", 20)))
			game.add_stat("unity", 6)
		"revolt":
			text = "Повсталі за Дніпром прогнали свого гетьмана й покликали вас. Гетьманщина знову єдина."
			game.add_stat("unity", 3)
		_:
			game.add_stat("unity", 10)
	game.log_line("[b]%s[/b] %s" % [title, text])
	Union.start(game, kind)
	if not game.quick_game and not GreatGoal.chosen(game):
		game.event_queue.push_front(GreatGoal.choice_letter(game))
	game.event_queue.push_front(reunion_letter(game, kind))


## «Весна 1660» → «весни 1660» (після «від», «до»).
static func season_gen(label: String) -> String:
	if label == "":
		return "?"
	var gen := {"зима": "зими", "весна": "весни", "літо": "літа", "осінь": "осені"}
	var w := label.get_slice(" ", 0).to_lower()
	return str(gen.get(w, w)) + label.substr(label.find(" ")) if label.find(" ") > 0 else label.to_lower()


## Урочистий лист Возз'єднання (style "reunion" — особливе оформлення в LetterView).
static func reunion_letter(game: RuinaGame, kind: String) -> Dictionary:
	var how := {
		"force": "Гетьман з-за Дніпра %s склав булаву перед вашим військом, і полки того берега присягли вам." % game.rival_character.get("name", ""),
		"council": "Рада обох берегів одноголосно вигукнула ваше ім'я: полковники з-за Дніпра склали перед вами свої перначі.",
		"treaty": "Покровителі домовилися, і за їхнім договором полки з-за Дніпра перейшли під вашу булаву.",
		"revolt": "Повсталі за Дніпром прогнали свого гетьмана й покликали вас: «Будь нам батьком, як був Богдан!»",
	}
	var since := game.split_since if game.split_since != "" else "розколу"
	var text := "Ясновельможний пане гетьмане обох боків Дніпра! %s\n\nВід %s Україна була розірвана навпіл, а тепер знову одна булава над усіма %d полками — від Чигирина до Чернігова. Козацтво б'є в литаври, у Києві дзвонять у всі дзвони, а посли сусідніх держав поспішають із привітаннями.\n\nТа пам'ятайте: два береги ще треба зшити. Шви між ними — %d з 100; скинутий гетьман шукає помочі в чужих дворах, а сусіди дивляться на єдину Україну з тривогою." % [
		str(how.get(kind, how["council"])), season_gen(since), game.regiments.size(), roundi(game.stat("seams"))]
	return {
		"id": "reunion_letter", "kind": "special", "style": "reunion",
		"title": "Гетьман обох берегів Дніпра",
		"letter": {"from": "Генеральна старшина обох берегів", "signature": "Старшина й полковники обох берегів", "place": "Писано на раді в Києві", "seal": "starshyna"},
		"text": text,
		"history": "Справжнього Возз'єднання за Руїни так і не сталося: Дорошенко 1668 року лише на кілька місяців став гетьманом обох берегів, а Андрусівське перемир'я і «Вічний мир» 1686 року закріпили поділ по Дніпру на понад сто років.",
		"options": [{"text": "Під одну булаву!", "effects": {}, "hint": "Швидка гра: цим листом партію виграно." if game.quick_game else ""}],
	}


## Поріг терезів для ради: соборникові Дорошенку (union_relations 55) — на 10 менше.
static func council_at(game: RuinaGame) -> float:
	var base := float(r(game, "council_at", 80))
	return base - (65.0 - float(game.char_rule("union_relations", 65)))


static func council_reason(game: RuinaGame) -> String:
	var parts: PackedStringArray = []
	if game.stat("other_bank") < council_at(game):
		parts.append("терези ≥ %+d (зараз %+d)" % [roundi((council_at(game) - 50.0) * 2.0), roundi((game.stat("other_bank") - 50.0) * 2.0)])
	if game.stat("authority") < float(r(game, "council_authority", 25)):
		parts.append("авторитет ≥ %d (зараз %d)" % [int(r(game, "council_authority", 25)), roundi(game.stat("authority"))])
	if game.at_war("other_bank"):
		parts.append("мир з іншим берегом")
	if game.split_path != "scales" and game.stat("dependency") >= float(r(game, "council_veto_dependency", 50)):
		parts.append("залежність < %d: покровитель не дозволить раду без нього (зараз %d)" % [int(r(game, "council_veto_dependency", 50)), roundi(game.stat("dependency"))])
	return "; ".join(parts)


static func council(game: RuinaGame) -> void:
	if council_reason(game) != "":
		game.log_line("Рада про Возз'єднання не зібралась: умови не виконано.")
		game.add_stat("other_bank", -5)
		return
	game.add_stat("authority", -float(r(game, "council_authority", 25)))
	var score := game.roll("2d6") + (game.stat("other_bank") - council_at(game)) / 5.0
	if score >= float(r(game, "council_target", 7)):
		reunite(game, "council")
	else:
		game.add_stat("other_bank", -5)
		game.log_line("Рада про Возз'єднання розійшлася без згоди.")


## Перевірка щосезону: терези на 100 — Возз'єднання; залежність на 100 — інкорпорація.
static func check_thresholds(game: RuinaGame) -> void:
	if not active(game):
		return
	if game.stat("other_bank") >= float(r(game, "reunion_at", 100)) and not game.at_war("other_bank"):
		reunite(game, "council")


static func incorporated(game: RuinaGame) -> bool:
	return active(game) and game.stat("dependency") >= float(r(game, "incorporation_at", 100))


## Терези: −100…+100 для показу («+24 до вас»).
static func scales_text(game: RuinaGame) -> String:
	var v := roundi((game.stat("other_bank") - 50.0) * 2.0)
	if v > 0:
		return "%+d — хиляться до вас" % v
	if v < 0:
		return "%+d — хиляться до суперника" % v
	return "0 — рівновага"


## Шкала терезів ◀━━◆━━▶.
static func scales_bar(game: RuinaGame) -> String:
	var cells := 21
	var pos := clampi(roundi(game.stat("other_bank") / 100.0 * (cells - 1)), 0, cells - 1)
	var bar := ""
	for i in cells:
		bar += "◆" if i == pos else ("┃" if i == cells / 2 else "─")
	return "суперник %s ви" % bar


# ---------------------------------------------------------------- розпорядження

## Множник великої дії з іншим берегом за шляхом.
static func action_mult(game: RuinaGame) -> float:
	var p: Dictionary = (rules(game).get("paths", {}) as Dictionary).get(game.split_path, {})
	var m := float(p.get("action_mult", 1.0))
	if game.at_war("other_bank"):
		m = minf(m, 0.5)
	return m * Grip.rival_action_mult(game)


static func action_reason(game: RuinaGame, a: Dictionary) -> String:
	if bool(a.get("bank_action", false)) and active(game) and game.bank_actions_season >= int(r(game, "bank_actions_per_season", 1)):
		return "Цього сезону велику дію з іншим берегом уже зроблено: одна на сезон."
	if bool(a.get("no_war", false)) and game.at_war("other_bank"):
		return "Іде війна з іншим берегом: спершу мир."
	if a.has("path_not") and game.split_path == str(a["path_not"]):
		return "Цей шлях уже обрано."
	if a.has("requires_war_score"):
		var rw: Array = a["requires_war_score"]
		if not game.at_war(str(rw[0])):
			return "Лише під час війни з іншим берегом."
		if game.war_score_of(str(rw[0])) < int(rw[1]):
			return "Потрібен рахунок війни ≥ %d %% (зараз %d %%)." % [int(rw[1]), game.war_score_of(str(rw[0]))]
	match str(a.get("special", "")):
		"reunion_council":
			var why := council_reason(game)
			if why != "":
				return "Потрібно: " + why + "."
		"patron_claim":
			var p := patron(game)
			if game.stat("dependency") < 40.0:
				return "Покровитель не вступиться за вас: залежність має бути ≥ 40 (зараз %d)." % roundi(game.stat("dependency"))
			if game.stat(p) < 65.0:
				return "Відносини з покровителем мають бути ≥ 65 (зараз %d)." % roundi(game.stat(p))
		"assert_independence":
			if game.stat("dependency") <= 0.0:
				return "Ви й так ні від кого не залежите."
		"switch_patron":
			if game.patron_switched:
				return "Покровителя вже міняли: удруге не повірять."
	return ""


static func switch_reason(game: RuinaGame, target: String) -> String:
	if target == patron(game):
		return "Це і є ваш покровитель."
	if target == game.rival_patron():
		return "Ця держава тримає руку суперника."
	if game.at_war(target):
		return "З цією державою війна."
	if game.stat(target) < 55.0:
		return "Відносини мають бути ≥ 55 (зараз %d)." % roundi(game.stat(target))
	return ""


static func do_special(game: RuinaGame, special: String, target: String) -> void:
	match special:
		"bank_envoys":
			var ok := game.roll("2d6") + game.stat("authority") / 10.0 >= 9.0
			game.add_stat("other_bank", (7.0 if ok else 2.0) * action_mult(game))
			game.log_line("Посли до генеральної старшини з-за Дніпра " + ("привезли добрі вісті." if ok else "повернулися з порожніми обіцянками."))
		"declare_traitor":
			set_path(game, "war")
		"siege_rival_capital":
			var b := {"enemy": "rival", "enemy_side": "other_bank", "war": "other_bank", "campaign": true, "fortress_mult": 1.3, "rival_capital": true,
				"terrain": "fortress",
				"win": {"authority": 6, "morale": 5}, "draw": {"morale": -3}, "loss": {"unity": -4, "morale": -6, "authority": -4}}
			game.event_queue.push_front(game.battle_event(b, "облога столиці суперника"))
		"assert_independence":
			game.add_stat("dependency", float(r(game, "assert_dependency", -10)))
			game.add_stat(patron(game), float(r(game, "assert_relations", -10)))
			if game.split_path == "patron" and game.stat("dependency") < 25.0:
				set_path(game, "scales")
		"patron_claim":
			var p := patron(game)
			var score := float(game.roll("2d6")) + (game.stat(p) - 60.0) / 10.0
			if game.rival_dependency < 40.0:
				score += 1.0
			if game.at_war(game.rival_patron()):
				score += 2.0  # покровитель суперника ослаблений війною з нами
			if score >= float(r(game, "patron_claim_target", 10)):
				reunite(game, "treaty")
			else:
				game.add_stat("dependency", 5)
				game.log_line("Покровитель вислухав і пообіцяв «подумати». Залежність +5.")
		"switch_patron":
			var old := patron(game)
			game.add_stat(old, float(r(game, "patron_switch_relations", -25)))
			game.patron = target
			game.patron_switched = true
			game.stats["dependency"] = float(r(game, "patron_switch_dependency", 35))
			game.log_line("Новий покровитель: %s. Держава «%s» вважає це зрадою." % [game.data.powers.get(target, target), game.data.powers.get(old, old)])
		"reunion_council":
			council(game)


## Мир з іншим берегом (peace_terms_event): умови з other_bank_peace_terms.
static func peace_terms(game: RuinaGame, mode: String) -> Dictionary:
	var score := game.war_score_of("other_bank")
	var letter := {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "starshyna"}
	var opts: Array = []
	if mode == "dictate" or (mode == "ask" and score < int(game._war_rule("white_peace_min", -10))):
		var dt: Dictionary = game.data.diplomacy.get("other_bank_dictated", {})
		opts.append({"text": str(dt.get("text", "Поступитися")), "effects": dt.get("effects", {}), "special": "peace", "power": "other_bank", "return_land": true, "terms": "dictated"})
		opts.append({"text": "Битися до останнього" if mode == "dictate" else "Відкликати послів", "effects": {"morale": 3} if mode == "dictate" else {}, "special": "continue_war", "power": "other_bank"})
		return {"id": "war_peace", "kind": "special", "title": "Гетьман з-за Дніпра диктує мир", "requires_war": "other_bank", "letter": letter,
			"text": "Війна за булаву йде погано (рахунок %d %%). Суперник згоден замиритися лише як рівний із рівним." % score, "options": opts}
	for t: Dictionary in game.data.diplomacy.get("other_bank_peace_terms", []):
		if mode == "offer" and str(t.get("id", "")) == "white":
			continue
		var o := {"text": "%s (від %d %%)" % [t.get("text", ""), int(t.get("min", 0))], "effects": (t.get("effects", {}) as Dictionary).duplicate(),
			"special": str(t.get("special", "peace")), "power": "other_bank", "return_land": true, "terms": str(t.get("id", "")),
			"requires_war_score": ["other_bank", int(t.get("min", 0))]}
		opts.append(o)
	opts.append({"text": "Воювати далі" if mode == "offer" else "Відкликати послів", "effects": {"cossacks": 2} if mode == "offer" else {}, "special": "continue_war", "power": "other_bank"})
	var intro := "Після наших перемог старшина з-за Дніпра шле послів." if mode == "offer" else "Наші посли прибули за Дніпро говорити про мир."
	return {"id": "war_peace", "kind": "special", "title": "Перемовини з гетьманом з-за Дніпра", "requires_war": "other_bank", "letter": letter,
		"text": intro + " Рахунок війни %+d %%: від 85 %% суперник складе булаву — Возз'єднання; мир без Возз'єднання переводить боротьбу на терези." % score, "options": opts}


## Після миру з іншим берегом боротьба йде далі на терезах.
static func after_peace(game: RuinaGame) -> void:
	if active(game) and game.split_path == "war":
		set_path(game, "scales")


## Наслідок бою з суперником для терезів.
static func battle_scales(game: RuinaGame, key: String) -> float:
	if not active(game):
		return 0.0
	return float((r(game, "battle_scales", {}) as Dictionary).get(key, 0))


# ---------------------------------------------------------------- хід суперника

## Щосезону суперник робить одну дію: тягне терези, збирає військо, шле до покровителя.
static func rival_season(game: RuinaGame) -> void:
	if not active(game):
		return
	var roll := game.rng.randf()
	var name := str(game.rival_character.get("name", "Суперник"))
	var push: Array = (r(game, "rival_push", {}) as Dictionary).get(game.rival_path, [0.5, -2.0])
	var tr := rival_trait(game)
	var growth := float(tr.get("growth", 1.0))
	if roll < float(push[0]):
		game.add_stat("other_bank", float(push[1]) * float(tr.get("push", 1.0)))
	elif game.rival_path == "patron" and roll < float(push[0]) + 0.3:
		game.rival_dependency = minf(game.rival_dependency + 2.0, 95.0)
		game.rival_army += 1.0 * growth
	else:
		game.rival_army += (1.0 if game.rival_path == "war" else 0.5) * growth
	# Суперник-вояка сам починає війну, якщо сильніший.
	if game.rival_path == "war" and not game.at_war("other_bank") and game.season == 1 and not game.flags.has("truce_other_bank") \
			and rival_strength(game) > game.stat("army") * 1.3 and game.rng.randf() < 0.25:
		game.set_flag("war_other_bank")
		game.war_goal["other_bank"] = "reunite"
		game.split_path = "war"
		game.log_line("[b]%s оголосив вас зрадником[/b] і рушив за Дніпро: війна за булаву." % name)


## Після бунту за Дніпром: терези досить високі — повсталі кличуть вас.
static func after_rival_revolt(game: RuinaGame) -> void:
	if active(game) and game.stat("other_bank") >= float(r(game, "rival_revolt_reunite_at", 60)):
		reunite(game, "revolt")
