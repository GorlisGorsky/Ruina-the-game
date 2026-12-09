class_name CouncilEvents
extends RefCounted
## 0.7.2: змови й особисті події генеральної старшини, переманювання старшини суперника,
## борг купцям (data/starshyna.json, ключ events_rules).
##
## Невірний урядник (вірність < plot_below кілька сезонів поспіль) іде на змову: лист «Змова».
## Щосезону з імовірністю personal_chance — одна особиста подія урядника.
## Події динамічні: id council_*, у варіантах special council_* і office / other.


static func er(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return (Council.data(game).get("events_rules", {}) as Dictionary).get(key, default_value)


static func _letter(game: RuinaGame, from_office: String) -> Dictionary:
	var title := Council.office_title(game, from_office) if from_office != "" else "Генеральний писар"
	return {"from": title, "signature": title, "place": "Писано в {capital_loc}", "seal": "secret"}


## Щосезону після сезонних змін: лічильник невірності.
static func season_tick(game: RuinaGame) -> void:
	var below := float(er(game, "plot_below", 20)) + float(game.char_rule("plot_below_delta", 0.0))
	for oid: String in game.council:
		var o: Dictionary = game.council[oid]
		o["low_seasons"] = int(o.get("low_seasons", 0)) + 1 if float(o.get("loyalty", 50)) < below else 0
	# Борг купцям: нове позичене й погашення.
	var paid := game.council_debt * float(er(game, "debt_repay", 0.1))
	game.council_debt = maxf(game.council_debt - paid, 0.0)
	var t := Council.officer(game, "treasurer")
	if not t.is_empty() and str(t.get("task", "")) == "merchants":
		game.council_debt += float(Council.task_effects(game, t).get("money", 0))
	if game.council_debt < 0.3:
		game.council_debt = 0.0


## Сплата боргу купцям за сезон (стаття прогнозу).
static func debt_payment(game: RuinaGame) -> float:
	return game.council_debt * float(er(game, "debt_pay", 0.15))


static func season_parts(game: RuinaGame, parts: Dictionary) -> void:
	if game.council_debt > 0.0:
		game._part(parts, "money", "борг купцям (%d тис. зл.)" % roundi(game.council_debt), -debt_payment(game))


## На початку сезону: змови і, зрідка, особиста подія.
static func queue_events(game: RuinaGame) -> void:
	if game.season_turns == 0:
		return
	var need := int(er(game, "plot_seasons", 2))
	for oid: String in Council.office_ids(game):
		var o := Council.officer(game, oid)
		if not o.is_empty() and int(o.get("low_seasons", 0)) >= need:
			o["low_seasons"] = 0
			game.event_queue.append(plot_event(game, oid))
			return
	if game.rng.randf() < float(er(game, "personal_chance", 0.25)):
		var ev := personal_event(game)
		if not ev.is_empty():
			game.event_queue.append(ev)


static func _req(game: RuinaGame, oid: String) -> Array:
	return [oid, str(Council.officer(game, oid).get("id", ""))]


## Чи урядник, про якого лист, досі на уряді.
static func still_valid(game: RuinaGame, ev: Dictionary) -> bool:
	for pair: Array in ev.get("requires_officers", []):
		if str(Council.officer(game, str(pair[0])).get("id", "")) != str(pair[1]):
			return false
	return true


# ---------------------------------------------------------------- змова

static func expose_chance(game: RuinaGame, oid: String) -> float:
	var p := Council.officer(game, "pysar")
	var c := float(er(game, "expose_base", 0.35))
	if not p.is_empty() and oid != "pysar" and not Council.sabotaging(game, p):
		c += float(er(game, "expose_per_skill", 0.08)) * float(p.get("skill", 3))
	return clampf(c, 0.15, 0.85)


static func plot_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	var title := Council.office_title(game, oid)
	var bribe := float(er(game, "plot_bribe", 12))
	var name := str(o.get("name", ""))
	var from := "pysar" if oid != "pysar" else "osaul"
	return {
		"id": "council_plot", "kind": "special", "title": "Змова в генеральній старшині",
		"letter": _letter(game, from),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! Вірні люди доносять: %s %s з'їжджається з полковниками, шле листи за кордон і рахує, хто стане за нього на раді. Вірність його впала до %d. Якщо нічого не вдіяти, змова дозріє." % [title.to_lower(), name, roundi(float(o.get("loyalty", 0)))],
		"history": "Не раз гетьмана скидала власна генеральна старшина: 1672 року генеральні урядники разом із полковниками заарештували Многогрішного в Батурині й видали Москві, а 1687 року донос старшини після невдалого Кримського походу коштував булави Самойловичу.",
		"options": [
			{"text": "Наказати розплутати змову й викрити змовників", "special": "council_expose", "office": oid, "effects": {},
				"hint": "Успіх %d %% (більше з умілим писарем): урядника позбавлять уряду, булава +%d. Невдача — булава −%d." % [roundi(expose_chance(game, oid) * 100.0), int(er(game, "expose_grip", 4)), int(er(game, "expose_fail_grip", 6))]},
			{"text": "Задобрити маєтністю й грошима (%d тис. зл.)" % roundi(bribe), "special": "council_soothe", "office": oid,
				"requires": [["money", ">=", bribe]], "effects": {"money": -bribe},
				"hint": "Вірність урядника +%d." % int(er(game, "plot_bribe_loyalty", 30))},
			{"text": "Узяти під варту й віддати під суд", "special": "council_arrest", "office": oid,
				"effects": {"legitimacy": -4, "starshyna": -6, "grip": 2},
				"hint": "Уряд стане вакантним; старшина злякається, але й озлобиться."},
			{"text": "Не зважати на доноси", "special": "council_ignore", "office": oid, "effects": {},
				"hint": "Один шанс із двох, що змовники виступлять: булава −%d%s." % [int(er(game, "ignore_grip", 10)), ", а урядник утече за Дніпро" if TwoBanks.active(game) else ""]},
		],
	}


# ---------------------------------------------------------------- особисті події

static func personal_event(game: RuinaGame) -> Dictionary:
	var ids := game.council.keys()
	if ids.is_empty():
		return {}
	# Вид події: кожен вид має свій відбій у роках (events_rules.kind_cooldown), нагороди — найдовший.
	var cds: Dictionary = er(game, "kind_cooldown", {})
	var kinds: Array = []
	# reward — «Видатна служба» або «Прохання про маєтність»: обидві про нагороду, тож відбій спільний.
	for k: String in ["reward", "bribe", "quarrel", "illness", "foreign", "kin"]:
		if k == "quarrel" and ids.size() < 2:
			continue
		var last := int(game.council_event_years.get(k, -100))
		if game.year - last < int(cds.get(k, 2)):
			continue
		kinds.append(k)
	if kinds.is_empty():
		return {}
	var kind := str(kinds[game.rng.randi_range(0, kinds.size() - 1)])
	game.council_event_years[kind] = game.year
	var oid := str(ids[game.rng.randi_range(0, ids.size() - 1)])
	match kind:
		"quarrel":
			var other := oid
			while other == oid:
				other = str(ids[game.rng.randi_range(0, ids.size() - 1)])
			return quarrel_event(game, oid, other)
		"reward":
			var o := Council.officer(game, oid)
			if int(o.get("skill", 3)) >= 5 or float(o.get("loyalty", 0)) < 45.0 or game.rng.randf() < 0.5:
				return estate_event(game, oid)
			return service_event(game, oid)
		"bribe":
			for k: String in ids:
				if str(game.council[k].get("trait", "")) == "kharbar":
					oid = k
			return bribe_event(game, oid)
		"illness":
			return illness_event(game, oid)
		"foreign":
			return foreign_event(game, oid)
		"kin":
			return kin_event(game, oid)
	return estate_event(game, oid)


static func illness_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	return {
		"id": "council_illness", "kind": "special", "title": "Урядник занедужав",
		"letter": _letter(game, "pysar" if oid != "pysar" else "suddia"),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! %s %s тяжко занедужав: лежить у гарячці, а справи його уряду стоять. Родина просить прислати лікаря з Києва чи навіть із Варшави." % [Council.office_title(game, oid), o.get("name", "")],
		"history": "Лікарів-«дохторів» гетьмани й старшина виписували з Києва, Польщі й німецьких земель; утримання лікаря при дворі було ознакою багатства.",
		"options": [
			{"text": "Виписати лікаря коштом скарбу", "special": "council_loyalty", "office": oid, "loyalty": 12,
				"requires": [["money", ">=", 3]], "effects": {"money": -3}, "hint": "Вірність урядника +12."},
			{"text": "Послати лист із побажанням одужання", "special": "council_loyalty", "office": oid, "loyalty": 2,
				"effects": {}, "hint": "Вірність урядника +2."},
			{"text": "Доручити справи заступникові", "special": "council_loyalty", "office": oid, "loyalty": -6,
				"effects": {"grip": 1}, "hint": "Вірність урядника −6, але справи не стоятимуть."},
		],
	}


static func foreign_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	var courts := {"moscow": "московського двору", "poland": "королівського двору", "crimea": "ханського двору", "ottomans": "Порти"}
	var keys := courts.keys()
	var power := str(keys[game.rng.randi_range(0, keys.size() - 1)])
	return {
		"id": "council_foreign", "kind": "special", "title": "Чужі дарунки урядникові",
		"letter": _letter(game, "pysar" if oid != "pysar" else "osaul"),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! Вірні люди доносять: від %s %s %s дістає соболі, срібло й ласкаві листи. Сам урядник дарунків не ховає й каже, що це лише честь його уряду." % [courts[power], Council.office_title(game, oid).to_lower(), o.get("name", "")],
		"history": "Сусідні двори щедро обдаровували гетьманську старшину, купуючи її прихильність: Москва давала «государеве жалування» соболями, король — маєтності й шляхетство.",
		"options": [
			{"text": "Забрати дарунки до військового скарбу", "special": "council_loyalty", "office": oid, "loyalty": -12,
				"effects": {"money": 4, power: -3}, "hint": "Вірність урядника −12."},
			{"text": "Хай бере, аби служив Війську", "special": "council_loyalty", "office": oid, "loyalty": 6,
				"effects": {power: 2, "legitimacy": -1}, "hint": "Вірність урядника +6."},
			{"text": "Наказати писати чужим дворам лише через гетьмана", "special": "council_loyalty", "office": oid, "loyalty": -4,
				"effects": {"authority": 1}, "hint": "Вірність урядника −4."},
		],
	}


static func kin_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	return {
		"id": "council_kin", "kind": "special", "title": "Уряд для родича",
		"letter": _letter(game, "pysar" if oid != "pysar" else "suddia"),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! %s %s просить призначити його зятя сотником, а згодом і полковником: «Рід наш служить Війську вірно, хай служить і далі». Козаки ж тієї сотні хочуть обрати свого." % [Council.office_title(game, oid), o.get("name", "")],
		"history": "Старшинські уряди дедалі частіше переходили в родинах: так складалися династії Лизогубів, Кочубеїв, Полуботків, Миклашевських.",
		"options": [
			{"text": "Призначити зятя, як просить", "special": "council_loyalty", "office": oid, "loyalty": 12,
				"effects": {"starshyna": 2, "cossacks": -3}, "hint": "Вірність урядника +12."},
			{"text": "Хай козаки оберуть вільними голосами", "special": "council_loyalty", "office": oid, "loyalty": -8,
				"effects": {"cossacks": 3}, "hint": "Вірність урядника −8."},
		],
	}


static func quarrel_event(game: RuinaGame, a: String, b: String) -> Dictionary:
	var oa := Council.officer(game, a)
	var ob := Council.officer(game, b)
	var shift := int(er(game, "quarrel_shift", 15))
	return {
		"id": "council_quarrel", "kind": "special", "title": "Сварка в генеральній старшині",
		"letter": _letter(game, "suddia" if a != "suddia" and b != "suddia" else "pysar"),
		"requires_officers": [_req(game, a), _req(game, b)],
		"text": "Ясновельможний гетьмане! %s %s і %s %s посварилися при всій старшині: кожен звинувачує іншого в кривдах і просить суду вашої милості. Хто програє, той затаїть образу." % [
			Council.office_title(game, a), oa.get("name", ""), Council.office_title(game, b).to_lower(), ob.get("name", "")],
		"history": "Генеральні урядники часто ворогували між собою й зі своїм гетьманом: генеральний писар Мокрієвич і генеральний суддя Самойлович разом з іншою старшиною 1672 року скинули Многогрішного.",
		"options": [
			{"text": "Стати на бік: %s" % oa.get("name", ""), "special": "council_side", "office": a, "other": b, "effects": {},
				"hint": "Вірність: %s +%d, %s −%d." % [Council.short_name(oa), shift, Council.short_name(ob), shift]},
			{"text": "Стати на бік: %s" % ob.get("name", ""), "special": "council_side", "office": b, "other": a, "effects": {},
				"hint": "Вірність: %s +%d, %s −%d." % [Council.short_name(ob), shift, Council.short_name(oa), shift]},
			{"text": "Помирити обох: учта й дарунки", "special": "council_reconcile", "office": a, "other": b,
				"requires": [["money", ">=", 6]], "effects": {"money": -6, "starshyna": 1},
				"hint": "Вірність обох +5."},
		],
	}


static func service_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	return {
		"id": "council_service", "kind": "special", "title": "Видатна служба",
		"letter": _letter(game, oid),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! %s %s цього сезону служив понад сили: справи його уряду йдуть як ніколи добре. Старшина чекає, чи помітить це ваша милість." % [Council.office_title(game, oid), o.get("name", "")],
		"history": "Генеральні уряди були щаблем до булави: генеральний писар Тетеря, генеральний осавул Дорошенко, генеральний суддя Самойлович і генеральний осавул Мазепа згодом стали гетьманами.",
		"options": [
			{"text": "Нагородити перед усією старшиною", "special": "council_service", "office": oid, "loyalty": 10,
				"requires": [["money", ">=", 4]], "effects": {"money": -4},
				"hint": "Вправність +1, вірність +10."},
			{"text": "Подякувати й не більше", "special": "council_service", "office": oid, "loyalty": -3, "effects": {},
				"hint": "Вправність +1, вірність −3."},
		],
	}


static func estate_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	return {
		"id": "council_estate", "kind": "special", "title": "Прохання про маєтність",
		"letter": _letter(game, oid),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! %s %s покірно просить на ранг село з млином і посполитими. Каже, що інші урядники давно мають маєтності, а він служить без жодної нагороди." % [Council.office_title(game, oid), o.get("name", "")],
		"history": "Рангові маєтності давали урядникам на час служби, але вони дедалі частіше ставали спадковими, а посполиті потрапляли в залежність від старшини. Звідси виросло закріпачення селян Лівобережжя, остаточно узаконене 1783 року.",
		"options": [
			{"text": "Дати село на ранг", "special": "council_loyalty", "office": oid, "loyalty": 15,
				"effects": {"commoners": -3, "starshyna": 2},
				"hint": "Вірність урядника +15."},
			{"text": "Відмовити: земля належить Війську Запорозькому", "special": "council_loyalty", "office": oid, "loyalty": -10,
				"effects": {"commoners": 1},
				"hint": "Вірність урядника −10."},
		],
	}


static func bribe_event(game: RuinaGame, oid: String) -> Dictionary:
	var o := Council.officer(game, oid)
	return {
		"id": "council_bribe", "kind": "special", "title": "Скарга на хабарництво",
		"letter": _letter(game, "suddia" if oid != "suddia" else "pysar"),
		"requires_officers": [_req(game, oid)],
		"text": "Ясновельможний гетьмане! Посполиті й міщани скаржаться: %s %s бере «поклони» за кожну справу, а хто не дав, тому нема правди. Чутка про це розійшлася по всіх полках." % [Council.office_title(game, oid).to_lower(), o.get("name", "")],
		"history": "Гетьманські універсали другої половини XVII століття не раз забороняли старшині «кривди» й «здирства» посполитих, а це свідчить, що вимагання були звичною справою.",
		"options": [
			{"text": "Стягнути з нього штраф до скарбу", "special": "council_loyalty", "office": oid, "loyalty": -20,
				"effects": {"money": 5, "commoners": 3},
				"hint": "Вірність урядника −20."},
			{"text": "Зам'яти справу", "special": "council_loyalty", "office": oid, "loyalty": 3,
				"effects": {"commoners": -3, "legitimacy": -2},
				"hint": "Вірність урядника +3."},
		],
	}


# ---------------------------------------------------------------- рішення

static func _add_loyalty(game: RuinaGame, oid: String, d: float) -> void:
	var o := Council.officer(game, oid)
	if not o.is_empty():
		o["loyalty"] = clampf(float(o.get("loyalty", 50)) + d, 0.0, 100.0)


static func resolve(game: RuinaGame, opt: Dictionary) -> void:
	var oid := str(opt.get("office", ""))
	var o := Council.officer(game, oid)
	var name := str(o.get("name", ""))
	match str(opt.get("special", "")):
		"council_expose":
			if game.rng.randf() < expose_chance(game, oid):
				game.council_dismissed[str(o.get("id", ""))] = true
				game.council.erase(oid)
				game.add_stat("grip", float(er(game, "expose_grip", 4)))
				game.log_line("Змову викрито: %s позбавлений уряду." % name)
			else:
				game.add_stat("grip", -float(er(game, "expose_fail_grip", 6)))
				_add_loyalty(game, oid, -10)
				game.log_line("Змови не довели: %s вийшов сухим із води, а старшина сміється з гетьманових шпигів." % name)
		"council_soothe":
			_add_loyalty(game, oid, float(er(game, "plot_bribe_loyalty", 30)))
		"council_arrest":
			game.council_dismissed[str(o.get("id", ""))] = true
			game.council.erase(oid)
			game.log_line("%s сидить під вартою; уряд вакантний." % name)
		"council_ignore":
			if game.rng.randf() < 0.5:
				game.add_stat("grip", -float(er(game, "ignore_grip", 10)))
				if TwoBanks.active(game):
					game.council.erase(oid)
					game.log_line("Змовники виступили й зазнали невдачі, але %s утік за Дніпро. Булава похитнулася." % name)
				else:
					game.log_line("Змовники підбурили полковників проти гетьмана. Булава похитнулася.")
		"council_side":
			var s := float(er(game, "quarrel_shift", 15))
			_add_loyalty(game, oid, s)
			_add_loyalty(game, str(opt.get("other", "")), -s)
		"council_reconcile":
			_add_loyalty(game, oid, 5)
			_add_loyalty(game, str(opt.get("other", "")), 5)
		"council_service":
			if not o.is_empty():
				o["skill"] = mini(int(o.get("skill", 3)) + 1, 5)
			_add_loyalty(game, oid, float(opt.get("loyalty", 0)))
		"council_loyalty":
			_add_loyalty(game, oid, float(opt.get("loyalty", 0)))


# ---------------------------------------------------------------- переманювання старшини суперника

static func lure_cost(game: RuinaGame) -> float:
	return float(er(game, "lure_money", 8))


static func lure_chance(game: RuinaGame, oid: String) -> float:
	var o: Dictionary = game.rival_council.get(oid, {})
	var c := float(er(game, "lure_base", 0.25)) + (55.0 - float(o.get("loyalty", 50))) / 100.0
	var p := Council.officer(game, "pysar")
	if not p.is_empty():
		c += 0.04 * float(p.get("skill", 3))
	return clampf(c, 0.1, 0.85)


static func lure_reason(game: RuinaGame, oid: String) -> String:
	if not TwoBanks.active(game) or not game.rival_council.has(oid):
		return "За Дніпром немає такого урядника."
	if game.power_points < 1:
		return "Потрібне 1 очко влади."
	if game.stat("money") < lure_cost(game):
		return "Потрібно %d тис. зл." % roundi(lure_cost(game))
	if int(game.rival_council[oid].get("lured", -1)) == game.year:
		return "Цього року вже пробували."
	return ""


static func lure(game: RuinaGame, oid: String) -> bool:
	if game.game_over or game.phase() != "orders" or lure_reason(game, oid) != "":
		return false
	var o: Dictionary = game.rival_council[oid]
	game.power_points -= 1
	game.add_stat("money", -lure_cost(game))
	if game.rng.randf() < lure_chance(game, oid):
		game.rival_council.erase(oid)
		game.rival_grip = clampf(game.rival_grip - float(er(game, "lure_rival_grip", 6)), 0.0, 100.0)
		game.add_stat("other_bank", float(er(game, "lure_scales", 3)))
		var joined := ""
		if not game.council.has(oid):
			o["loyalty"] = 45.0
			o["since"] = game.year
			var list := Council.tasks(game, oid)
			o["task"] = str(list[0]["id"]) if not list.is_empty() else ""
			game.council[oid] = o
			joined = " й обійняв такий самий уряд у вашій старшині"
		game.log_line("%s покинув свого гетьмана (%s) і перейшов на ваш бік%s. Булава суперника похитнулася." % [o.get("name", ""), game.rival_character.get("name", ""), joined])
	else:
		o["lured"] = game.year
		o["loyalty"] = minf(float(o.get("loyalty", 50)) + 10.0, 100.0)
		game.add_stat("authority", -2)
		game.log_line("%s відкинув ваші листи й показав їх своєму гетьманові." % o.get("name", ""))
	game.changed.emit()
	return true
