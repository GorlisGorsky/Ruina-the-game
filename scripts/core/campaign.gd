class_name Campaign
extends RefCounted
## Кампанії 0.8 «Війна»: ворожі армії на карті, облоги, гетьманське військо й загін,
## втома від війни. Числа — у data/war.json. Стан живе в RuinaGame (armies, hetman_at,
## hetman_dest, detachment, war_weariness, enemy_weariness, campaign_respawn, siege_ransoms),
## тож зберігається разом із грою.
##
## Сезон (season_tick, на початку сезону): наші війська йдуть за наказом → ворожі армії
## обирають ціль і йдуть → де зійшлися — бій (з гетьманом — лист на 3 раунди, загін — автобій)
## → де ворог стоїть під порожнім полком — облога, що за 1–2 сезони бере місто.


static func w(game: RuinaGame) -> Dictionary:
	return game.data.war


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return w(game).get(key, default_value)


static func sub(game: RuinaGame, section: String, key: String, default_value: Variant) -> Variant:
	return (w(game).get(section, {}) as Dictionary).get(key, default_value)


## Держави, що воюють армією на карті (решта — старими листами наступу).
static func is_campaign_power(game: RuinaGame, power: String) -> bool:
	return (r(game, "powers", []) as Array).has(power)


## «5 тис.», «5,3 тис.» — з комою, як в українській.
static func tis(x: float) -> String:
	var v := snappedf(x, 0.1)
	if is_equal_approx(v, roundf(v)):
		return "%d" % roundi(v)
	return ("%.1f" % v).replace(".", ",")


static func share_name(share: float) -> String:
	if share < 0.3:
		return "чверть війська"
	if share < 0.4:
		return "третина війська"
	return "половина війська"


static func army_name(game: RuinaGame, power: String) -> String:
	return str(sub(game, "army_names", power, power))


static func army_short(game: RuinaGame, power: String) -> String:
	return str(sub(game, "army_short", power, power))


# ---------------------------------------------------------------- карта: сусідство й шляхи

static func neighbours(game: RuinaGame, id: String) -> Array:
	return sub(game, "adjacent", id, [])


## Найкоротший шлях від from до to (без from). passable(id) — чи можна пройти полк.
static func path(game: RuinaGame, from: String, to: String, passable: Callable = Callable()) -> Array:
	if from == to:
		return []
	var prev := {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for n: String in neighbours(game, cur):
			if prev.has(n):
				continue
			if n != to and passable.is_valid() and not bool(passable.call(n)):
				continue
			prev[n] = cur
			if n == to:
				var out: Array = []
				var step := to
				while step != from:
					out.push_front(step)
					step = prev[step]
				return out
			queue.append(n)
	return []


static func distance(game: RuinaGame, from: String, to: String) -> int:
	if from == to:
		return 0
	var p := path(game, from, to)
	return p.size() if not p.is_empty() else 99


# ---------------------------------------------------------------- наші війська

static func detachment_strength(game: RuinaGame) -> float:
	return float(game.detachment.get("strength", 0.0)) if not game.detachment.is_empty() else 0.0


## Гетьманське військо: усе, що не в окремому загоні.
static func hetman_strength(game: RuinaGame) -> float:
	return maxf(game.stat("army") - detachment_strength(game), 0.0)


## Загін не може бути більшим за військо (військо тануло від подій і утримання).
static func _sync(game: RuinaGame) -> void:
	if game.hetman_at == "" or not our_passable(game, game.hetman_at):
		game.hetman_at = game.capital_id
		game.hetman_dest = ""
	if not game.detachment.is_empty() and not our_passable(game, str(game.detachment["at"])):
		game.detachment["at"] = game.hetman_at
		game.detachment["dest"] = ""
	if game.detachment.is_empty():
		return
	var cap := game.stat("army") * 0.75
	if float(game.detachment["strength"]) > cap:
		game.detachment["strength"] = cap
	if float(game.detachment["strength"]) < float(sub(game, "detachment", "min_strength", 2)) * 0.5:
		_merge_detachment(game, "надто мало людей лишилося")


static func our_passable(game: RuinaGame, id: String) -> bool:
	return game.regiments.has(id) and game.regiments[id]["owner"] == RuinaGame.PLAYER


## Командир загону: перший урядник-військовик зі старшини або наказний полковник.
static func commander_office(game: RuinaGame) -> String:
	for oid: String in sub(game, "detachment", "offices", []):
		if game.council.has(oid):
			return oid
	return ""


static func commander_name(game: RuinaGame, oid: String) -> String:
	if oid == "" or not game.council.has(oid):
		return "наказний отаман"
	return "%s %s" % [Council.office_short(game, oid).to_lower(), Council.short_name(game.council[oid])]


static func commander_mult(game: RuinaGame, oid: String) -> float:
	if oid == "" or not game.council.has(oid):
		return float(sub(game, "detachment", "no_commander_mult", 0.9))
	var o: Dictionary = game.council[oid]
	var m := float(sub(game, "detachment", "officer_mult", 1.0))
	m *= float((sub(game, "detachment", "trait_mult", {}) as Dictionary).get(str(o.get("trait", "")), 1.0))
	return m


## Чи можна виділити загін і чому ні.
static func split_reason(game: RuinaGame, share: float) -> String:
	if not game.detachment.is_empty():
		return "Загін уже виділено. Поверніть його до гетьмана, щоб виділити новий."
	var s := game.stat("army") * share
	if s < float(sub(game, "detachment", "min_strength", 2)):
		return "Замало війська: загін мав би менше %d тис." % int(sub(game, "detachment", "min_strength", 2))
	return ""


static func split_off(game: RuinaGame, share: float) -> bool:
	if game.game_over or split_reason(game, share) != "":
		return false
	var oid := commander_office(game)
	game.detachment = {"strength": snappedf(game.stat("army") * share, 0.1), "at": game.hetman_at, "dest": "", "commander": oid}
	game.log_line("Від гетьманського війська відділено загін (%s тис.); веде його %s." % [tis(float(game.detachment["strength"])), commander_name(game, oid)])
	game.changed.emit()
	return true


static func _merge_detachment(game: RuinaGame, why: String) -> void:
	game.detachment = {}
	game.log_line("Загін повернувся до гетьманського війська%s." % ((": " + why) if why != "" else ""))


## Наказ рушити: who — "hetman" або "detachment". Порожній рядок — можна.
static func move_reason(game: RuinaGame, who: String, to: String) -> String:
	if game.phase() != "orders":
		return "Спершу дайте відповідь на листи."
	if who == "detachment" and game.detachment.is_empty():
		return "Загону немає."
	var at := game.hetman_at if who == "hetman" else str(game.detachment.get("at", ""))
	if at == to:
		return "Військо вже тут."
	if not our_passable(game, to):
		return "Полк не під нашою булавою: військо туди не пройде."
	if path(game, at, to, func(id: String) -> bool: return our_passable(game, id)).is_empty():
		return "Дорогу заступають чужі полки."
	return ""


static func order_move(game: RuinaGame, who: String, to: String) -> bool:
	if move_reason(game, who, to) != "":
		return false
	if who == "hetman":
		game.hetman_dest = to
	else:
		game.detachment["dest"] = to
	game.changed.emit()
	return true


## Скільки сезонів іти до полку.
static func eta(game: RuinaGame, who: String, to: String) -> int:
	var at := game.hetman_at if who == "hetman" else str(game.detachment.get("at", ""))
	var p := path(game, at, to, func(id: String) -> bool: return our_passable(game, id))
	var sp := maxi(int(sub(game, "speed", who, 2)), 1)
	return ceili(float(p.size()) / sp)


static func recall_detachment(game: RuinaGame) -> bool:
	if game.detachment.is_empty() or game.phase() != "orders":
		return false
	if str(game.detachment["at"]) == game.hetman_at:
		_merge_detachment(game, "")
	else:
		game.detachment["dest"] = game.hetman_at
		game.detachment["recall"] = true
	game.changed.emit()
	return true


# ---------------------------------------------------------------- ворожі армії

static func armies_of(game: RuinaGame, power: String) -> Array:
	var out: Array = []
	for a: Dictionary in game.armies:
		if str(a["power"]) == power:
			out.append(a)
	return out


static func army_at(game: RuinaGame, id: String) -> Dictionary:
	for a: Dictionary in game.armies:
		if str(a.get("at", "")) == id:
			return a
	return {}


## Наше військо в полку: {"who": "hetman"|"detachment", "strength": тис.} або {}.
static func our_force_at(game: RuinaGame, id: String) -> Dictionary:
	if game.hetman_at == id and hetman_strength(game) >= 1.0:
		return {"who": "hetman", "strength": hetman_strength(game)}
	if not game.detachment.is_empty() and str(game.detachment["at"]) == id:
		return {"who": "detachment", "strength": detachment_strength(game)}
	return {}


## Війна почалася: ворог збирає армію біля кордону.
static func on_war_start(game: RuinaGame, power: String) -> void:
	if not is_campaign_power(game, power):
		return
	game.enemy_weariness[power] = 0.0
	spawn(game, power, float(r(game, "spawn_mult", 1.0)))


static func spawn(game: RuinaGame, power: String, mult: float) -> void:
	var front := _front(game, power)
	if front.is_empty():
		return
	var strength := snappedf(game._enemy_army(power) * mult, 0.1)
	var a := {"id": "%s_%d_%d" % [power, game.year, game.season], "power": power, "strength": strength, "start": strength,
		"at": "", "entry": "", "target": "", "siege": 0, "siege_need": 0, "engaged": false, "rest": 0}
	game.armies.append(a)
	_choose_target(game, a)
	game.log_line("[b]%s[/b] (%.0f тис.) стало біля кордону: іде на %s полк." % [army_name(game, power), strength, game.data.regiment(str(a["target"])).get("name", "")])


static func _front(game: RuinaGame, power: String) -> Array:
	var info := game._war_info(power)
	var out: Array = []
	for id: String in info.get("front", info.get("front_" + game.player_bank, [])):
		if game.regiments.has(id) and game.regiments[id]["owner"] == RuinaGame.PLAYER:
			out.append(id)
	return out


## Цінність полку для ворога: столиця, фортеця, багатство, близькість; полк, де стоїть
## сильніше наше військо, ворог обходить.
static func _target_value(game: RuinaGame, a: Dictionary, id: String, from: String) -> float:
	var t: Dictionary = r(game, "target", {})
	var reg := game.data.regiment(id)
	var v := float(reg.get("tax", 0)) * float(t.get("per_tax", 3)) + float(reg.get("population", 0)) * float(t.get("per_population", 0.05))
	if id == game.capital_id:
		v += float(t.get("capital", 30))
	if bool(reg.get("fortress", false)):
		v += float(t.get("fortress", 10))
	v += float(t.get("per_step", -5)) * distance(game, from, id)
	var guard := our_force_at(game, id)
	if not guard.is_empty() and float(guard["strength"]) >= float(a["strength"]) * float(t.get("guard_ratio", 0.9)):
		v += float(t.get("guarded", -60))
	return v + game.rng.randf() * float(t.get("random", 8))


static func _choose_target(game: RuinaGame, a: Dictionary) -> void:
	var from := str(a.get("at", ""))
	var candidates: Array = []
	if from == "":
		candidates = _front(game, str(a["power"]))
	for id: String in game.regiments:
		if game.regiments[id]["owner"] == RuinaGame.PLAYER and not candidates.has(id):
			candidates.append(id)
	var best := ""
	var best_v := -1e9
	var best_entry := ""
	for id: String in candidates:
		var start := from
		var entry := ""
		if from == "":
			# Із-за кордону: вхід — найближчий прикордонний полк.
			var bd := 99
			for f: String in _front(game, str(a["power"])):
				var d := distance(game, f, id)
				if d < bd:
					bd = d
					entry = f
			start = entry
		if start == "":
			continue
		var v := _target_value(game, a, id, start)
		if v > best_v:
			best_v = v
			best = id
			best_entry = entry
	a["target"] = best
	if from == "":
		a["entry"] = best_entry


## Сезон кампаній: рух, бої, облоги, втома. Викликає RuinaGame.begin_season.
static func season_tick(game: RuinaGame) -> void:
	_sync(game)
	_respawn(game)
	_move_ours(game)
	for a: Dictionary in game.armies.duplicate():
		if game.armies.has(a):
			_army_turn(game, a)
	_weariness(game)


static func _respawn(game: RuinaGame) -> void:
	for p: String in game.campaign_respawn.keys():
		if not game.at_war(p):
			game.campaign_respawn.erase(p)
			continue
		var when: Array = game.campaign_respawn[p]
		if game.year * 4 + game.season >= int(when[0]) * 4 + int(when[1]) and armies_of(game, p).is_empty():
			game.campaign_respawn.erase(p)
			# Утомлений ворог нової армії не збирає — чекає миру.
			if float(game.enemy_weariness.get(p, 0.0)) < float(r(game, "respawn_below_weariness", 50)):
				spawn(game, p, float(r(game, "respawn_mult", 0.8)))
	for p: String in game.active_wars():
		if is_campaign_power(game, p) and armies_of(game, p).is_empty() and not game.campaign_respawn.has(p):
			game.campaign_respawn[p] = [game.year + 1, 1]


static func _move_ours(game: RuinaGame) -> void:
	var passable := func(id: String) -> bool: return our_passable(game, id)
	if game.hetman_dest != "":
		var p := path(game, game.hetman_at, game.hetman_dest, passable)
		var steps := int(sub(game, "speed", "hetman", 2))
		for id: String in p:
			if steps <= 0:
				break
			game.hetman_at = id
			steps -= 1
			if not army_at(game, id).is_empty():
				break
		if game.hetman_at == game.hetman_dest or p.is_empty():
			game.hetman_dest = ""
	if not game.detachment.is_empty() and str(game.detachment.get("dest", "")) != "":
		var dest := str(game.detachment["dest"])
		var p2 := path(game, str(game.detachment["at"]), dest, passable)
		var steps2 := int(sub(game, "speed", "detachment", 2))
		for id: String in p2:
			if steps2 <= 0:
				break
			game.detachment["at"] = id
			steps2 -= 1
			if not army_at(game, id).is_empty():
				break
		if str(game.detachment["at"]) == dest or p2.is_empty():
			game.detachment["dest"] = ""
			if bool(game.detachment.get("recall", false)) and str(game.detachment["at"]) == game.hetman_at:
				_merge_detachment(game, "")


## Хід однієї ворожої армії: бій із нашим військом, облога або рух до цілі.
static func _army_turn(game: RuinaGame, a: Dictionary) -> void:
	var power := str(a["power"])
	if not game.at_war(power):
		game.armies.erase(a)
		return
	a["engaged"] = false
	var at := str(a.get("at", ""))
	# Наше військо прийшло туди, де стоїть ворог: бій.
	if at != "" and not our_force_at(game, at).is_empty():
		_battle(game, a, at, true)
		return
	if int(a.get("rest", 0)) > 0:
		a["rest"] = int(a["rest"]) - 1
		return
	# Облога триває.
	if at != "" and at == str(a.get("target", "")) and int(a.get("siege_need", 0)) > 0:
		a["siege"] = int(a["siege"]) + 1
		# Облога коштує й нападникові: хвороби, вилазки, утома.
		a["strength"] = snappedf(float(a["strength"]) * (1.0 - float(sub(game, "siege", "attrition", 0.05))), 0.1)
		game.enemy_weariness[power] = clampf(float(game.enemy_weariness.get(power, 0.0)) + float(sub(game, "weariness", "enemy_per_siege_season", 2)), 0.0, 100.0)
		if int(a["siege"]) >= int(a["siege_need"]):
			_city_falls(game, a, at)
		return
	var target := str(a.get("target", ""))
	if target == "" or not game.regiments.has(target) or game.regiments[target]["owner"] != RuinaGame.PLAYER:
		_choose_target(game, a)
		target = str(a.get("target", ""))
		if target == "":
			_withdraw(game, a, "більше нема чого здобувати")
			return
	# Обхід: на шляху чи в цілі стало сильніше наше військо.
	var guard := our_force_at(game, target)
	if not guard.is_empty() and float(guard["strength"]) >= float(a["strength"]) * float(sub(game, "target", "guard_ratio", 0.9)) * 1.3:
		var old := target
		_choose_target(game, a)
		target = str(a["target"])
		if target != old:
			game.log_line("%s обходить %s полк, де стоїть наше військо, і повертає на %s полк." % [army_name(game, power), game.data.regiment(old).get("name", ""), game.data.regiment(target).get("name", "")])
	if game.season == 0 and (r(game, "winter_quarters", []) as Array).has(power):
		return  # зимові квартири
	var steps := int(sub(game, "speed", power, 1))
	if game.season == 0 and (r(game, "winter_slow", {}) as Dictionary).has(power):
		steps = int(r(game, "winter_slow", {})[power])
	var route: Array = []
	if at == "":
		route = [str(a["entry"])]
		route.append_array(path(game, str(a["entry"]), target))
	else:
		route = path(game, at, target)
	for id: String in route:
		if steps <= 0:
			break
		a["at"] = id
		steps -= 1
		if not our_force_at(game, id).is_empty():
			_battle(game, a, id, false)
			return
	if str(a["at"]) == target:
		_begin_siege(game, a, target)


static func siege_need(game: RuinaGame, id: String) -> int:
	var s: Dictionary = r(game, "siege", {})
	var n := int(s.get("base", 1))
	if bool(game.data.regiment(id).get("fortress", false)):
		n += int(s.get("fortress", 1))
	elif Buildings.has_built(game, id, "ramparts"):
		n += int(s.get("ramparts", 1))
	return n


static func _begin_siege(game: RuinaGame, a: Dictionary, id: String) -> void:
	a["siege"] = 0
	a["siege_need"] = siege_need(game, id)
	game.regiments[id]["siege"] = str(a["power"])
	game.log_line("[b]Облога![/b] %s стало під %s." % [army_name(game, str(a["power"])), str(game.data.regiment(id).get("city_ins", ""))])
	game.event_queue.append(siege_event(game, a, id))


static func _end_siege(game: RuinaGame, a: Dictionary) -> void:
	var at := str(a.get("at", ""))
	if game.regiments.has(at):
		game.regiments[at].erase("siege")
	a["siege"] = 0
	a["siege_need"] = 0


static func _city_falls(game: RuinaGame, a: Dictionary, id: String) -> void:
	var s: Dictionary = r(game, "siege", {})
	_end_siege(game, a)
	game.regiments[id]["ruin"] = clampi(int(game.regiments[id]["ruin"]) + int(s.get("ruin_on_fall", 1)), 0, 3)
	_occupy_by(game, a, id)
	game.add_war_score(str(a["power"]), int(s.get("score_on_fall", -10)))


static func _occupy_by(game: RuinaGame, a: Dictionary, id: String) -> void:
	game._occupy(id, str(a["power"]))
	a["strength"] = snappedf(float(a["strength"]) * (1.0 - float(r(game, "garrison_share", 0.15))), 0.1)
	a["target"] = ""
	if float(a["strength"]) < float(r(game, "withdraw_below", 5)):
		_withdraw(game, a, "лишивши залогу")
	else:
		_choose_target(game, a)


static func _withdraw(game: RuinaGame, a: Dictionary, why: String) -> void:
	_end_siege(game, a)
	game.armies.erase(a)
	game.log_line("%s відійшло за кордон (%s)." % [army_name(game, str(a["power"])), why])


## Лист про облогу: тримати місто, відкупитися чи здати на умовах.
static func siege_event(game: RuinaGame, a: Dictionary, id: String) -> Dictionary:
	var power := str(a["power"])
	var reg := game.data.regiment(id)
	var need := int(a["siege_need"])
	var cost := ransom_cost(game, power)
	var nearest := _relief_eta(game, id)
	var help := "Гетьманське військо за %d %s ходу звідси." % [nearest, RuinaGame.plural(nearest, "сезон", "сезони", "сезонів")] if nearest < 99 else "Нашого війська поблизу немає."
	var city_gen := str(reg.get("city_gen", reg.get("city", "")))
	var text := "Ясновельможний гетьмане! %s (%s тис.) стало облогою під %s. %s: без підмоги протримаємося %d %s. %s Підведи, ваша милосте, військо до %s — буде бій, а залога вдарить ворогові в спину." % [
		army_name(game, power), tis(float(a["strength"])), str(reg.get("city_ins", reg.get("city", ""))),
		"Вали міцні, пороху вдосталь" if need > 1 else "Валів нема, пороху обмаль",
		need, RuinaGame.plural(need, "сезон", "сезони", "сезонів"), help, city_gen,
	]
	return {
		"id": "siege", "kind": "special", "title": "Облога %s" % city_gen, "requires_war": power,
		"letter": {"from": "%s полковник" % str(reg.get("name", "")), "signature": "Полковник", "place": "З міста в облозі", "seal": "starshyna"},
		"text": text,
		"options": [
			{"text": "Тримайтеся: ідемо на поміч", "effects": {}, "hint": "Пошліть військо до полку на карті. Якщо не встигне — місто впаде, полк окупують."},
			{"text": "Відкупитися від облоги (%d тис. зл.)" % cost, "requires": [["money", ">=", cost]], "effects": {"money": -cost, "authority": -2},
				"special": "siege_ransom", "army": str(a["id"]), "hint": "Ворог зніме облогу й відійде на сезон. Кожен наступний відкуп у цій війні дорожчий."},
			{"text": "Здати місто на умовах", "effects": {"unity": float(sub(game, "siege", "surrender_unity", -2))}, "special": "siege_surrender", "army": str(a["id"]),
				"hint": "Полк одразу окупують, але без плюндрування: розорення не зросте."},
		],
	}


static func _relief_eta(game: RuinaGame, id: String) -> int:
	if hetman_strength(game) < 1.0:
		return 99
	var p := path(game, game.hetman_at, id, func(x: String) -> bool: return our_passable(game, x))
	if game.hetman_at == id:
		return 0
	if p.is_empty():
		return 99
	return ceili(float(p.size()) / maxi(int(sub(game, "speed", "hetman", 2)), 1))


static func ransom_cost(game: RuinaGame, power: String) -> int:
	var s: Dictionary = r(game, "siege", {})
	return int(s.get("ransom_base", 6)) + int(s.get("ransom_step", 4)) * int(game.siege_ransoms.get(power, 0))


static func find_army(game: RuinaGame, army_id: String) -> Dictionary:
	for a: Dictionary in game.armies:
		if str(a["id"]) == army_id:
			return a
	return {}


## Варіанти листа облоги (RuinaGame.choose_option).
static func resolve(game: RuinaGame, opt: Dictionary) -> void:
	var a := find_army(game, str(opt.get("army", "")))
	if a.is_empty():
		return
	var at := str(a.get("at", ""))
	match str(opt.get("special", "")):
		"siege_ransom":
			game.siege_ransoms[str(a["power"])] = int(game.siege_ransoms.get(str(a["power"]), 0)) + 1
			_end_siege(game, a)
			a["rest"] = 1
			a["target"] = ""
			game.log_line("%s взяло відкуп і зняло облогу." % army_name(game, str(a["power"])))
		"siege_surrender":
			if game.regiments.has(at) and game.regiments[at]["owner"] == RuinaGame.PLAYER:
				_end_siege(game, a)
				_occupy_by(game, a, at)


# ---------------------------------------------------------------- бої

## Наше військо й ворожа армія в одному полку. attack — наше військо прийшло до ворога.
static func _battle(game: RuinaGame, a: Dictionary, id: String, attack: bool) -> void:
	var force := our_force_at(game, id)
	var power := str(a["power"])
	a["engaged"] = true
	var pop := game._war_rule("loss_population", -10)
	var b := {
		"enemy": float(a["strength"]), "enemy_side": power, "war": power, "where": id, "army_id": str(a["id"]),
		"our_army": float(force["strength"]), "force": str(force["who"]),
		"intro": ("Наше військо підійшло до %s, де стоїть %s." if attack else "%s ішло на %s полк і натрапило на наше військо.") % (
			[game.data.regiment(id).get("city_gen", ""), army_name(game, power).to_lower()] if attack else [army_name(game, power), game.data.regiment(id).get("name", "")]),
		"win": {"authority": 3, "morale": 3, "unity": 2},
		"draw": {"population": pop / 2.0},
		"loss": {"population": pop, "unity": -2, "ruin": {id: 1}},
		"crushed": {"population": pop * 1.5, "unity": -4, "morale": -5, "ruin": {id: 1}},
		"retreat": {"population": pop * 0.5, "unity": -1},
	}
	if int(a.get("siege_need", 0)) > 0:
		b["sortie"] = true  # залога вдаряє в спину
		b["intro"] = str(b["intro"]) + " Місто в облозі: залога вдарить ворогові в спину."
	if str(force["who"]) == "hetman":
		var title := "%s під %s" % [army_short(game, power), str(game.data.regiment(id).get("city_ins", game.data.regiment(id).get("city", "")))]
		var bev := game.battle_event(b, title)
		bev["requires_war"] = power
		game.event_queue.append(bev)
	else:
		_autobattle(game, b, a)


## Бій загону без гетьмана: командир веде сам.
static func _autobattle(game: RuinaGame, b: Dictionary, _a: Dictionary) -> void:
	var oid := str(game.detachment.get("commander", ""))
	b["ally"] = 0.0
	b["commander_mult"] = commander_mult(game, oid)
	var ours := game.our_strength(b)
	var theirs := float(b["enemy"])
	var ab: Dictionary = r(game, "autobattle", {})
	var line := clampf(55.0 * log(ours / maxf(theirs, 0.1)) * 1.6 + (game.rng.randf() * 2.0 - 1.0) * float(ab.get("spread", 25)), -100.0, 100.0)
	var key := "draw"
	if line >= 45:
		key = "rout"
	elif line >= 20:
		key = "win"
	elif line <= -60:
		key = "crushed"
	elif line <= -20:
		key = "loss"
	var share := theirs / maxf(ours + theirs, 0.1)
	var losses := float(ab.get("loss_k", 1.6)) * 2.0 * share * (1.5 if key in ["loss", "crushed"] else 1.0)
	b["enemy_losses"] = float(ab.get("loss_k", 1.6)) * 2.0 * (1.0 - share) * maxf(1.0, theirs / 15.0)
	b["line"] = line
	b["history"] = [{"text": "Бій вів %s; гетьмана при війську не було." % commander_name(game, oid)}]
	b["title"] = "Загін під %s" % str(game.data.regiment(str(b["where"])).get("city_ins", ""))
	game._finish_battle({"title": "Бій загону"}, b, key, losses, "")


## Після бою з армією (викликає RuinaGame._finish_battle).
static func after_battle(game: RuinaGame, b: Dictionary, key: String, losses: float) -> void:
	var a := find_army(game, str(b.get("army_id", "")))
	var wr: Dictionary = r(game, "weariness", {})
	game.war_weariness = clampf(game.war_weariness + losses * float(wr.get("per_loss", 0.8)), 0.0, 100.0)
	if str(b.get("force", "")) == "detachment" and not game.detachment.is_empty():
		game.detachment["strength"] = maxf(float(game.detachment["strength"]) - losses, 0.0)
	if a.is_empty():
		return
	var power := str(a["power"])
	var ew := float(game.enemy_weariness.get(power, 0.0)) + float(b.get("enemy_losses", 0)) * float(wr.get("enemy_per_loss", 0.8))
	a["strength"] = snappedf(maxf(float(a["strength"]) - float(b.get("enemy_losses", 0)), 0.0), 0.1)
	a["engaged"] = false
	var where := str(b.get("where", ""))
	match key:
		"rout", "win":
			ew += float(wr.get("enemy_on_win", 5))
			_end_siege(game, a)
			if float(a["strength"]) < float(r(game, "withdraw_below", 5)) or key == "rout":
				_withdraw(game, a, "розбите в бою" if key == "rout" else "після поразки")
			else:
				# Відступає до кордону й шукає іншої цілі.
				a["at"] = ""
				a["target"] = ""
				a["rest"] = 1
				_choose_target(game, a)
		"loss", "crushed", "retreat":
			ew += float(wr.get("enemy_on_loss", -3))
			_retreat_ours(game, str(b.get("force", "")), where)
		_:
			pass  # нічия: обидва війська стоять, облога не просувається
	game.enemy_weariness[power] = clampf(ew, 0.0, 100.0)
	_sync(game)


## Наше військо після поразки відходить у сусідній свій полк ближче до столиці.
static func _retreat_ours(game: RuinaGame, who: String, from: String) -> void:
	var best := ""
	var bd := 999
	for n: String in neighbours(game, from):
		if our_passable(game, n) and army_at(game, n).is_empty():
			var d := distance(game, n, game.capital_id)
			if d < bd:
				bd = d
				best = n
	if best == "":
		best = game.capital_id
	if who == "hetman":
		game.hetman_at = best
		game.hetman_dest = ""
	elif not game.detachment.is_empty():
		game.detachment["at"] = best
		game.detachment["dest"] = ""


# ---------------------------------------------------------------- втома від війни

static func _weariness(game: RuinaGame) -> void:
	var wr: Dictionary = r(game, "weariness", {})
	var wars := 0
	for p: String in game.active_wars():
		wars += 1
		if is_campaign_power(game, p):
			game.enemy_weariness[p] = clampf(float(game.enemy_weariness.get(p, 0.0)) + float(wr.get("enemy_per_season", 3)), 0.0, 100.0)
	for p: String in game.enemy_weariness.keys():
		if not game.at_war(p):
			game.enemy_weariness.erase(p)
	if wars == 0:
		game.war_weariness = maxf(game.war_weariness + float(wr.get("peace", -5)), 0.0)
		return
	var d := float(wr.get("per_war", 2)) * wars
	for id: String in game.regiments:
		if game.regiments[id].has("siege"):
			d += float(wr.get("per_besieged", 1.5))
		elif game.occupier(id) != "":
			d += float(wr.get("per_occupied", 1))
	game.war_weariness = clampf(game.war_weariness + d, 0.0, 100.0)


## Податки з полків менші від утоми.
static func tax_mult(game: RuinaGame) -> float:
	return 1.0 - game.war_weariness / float(sub(game, "weariness", "tax_div", 200))


## Статті сезону від утоми (прогноз показує їх заздалегідь).
static func season_parts(game: RuinaGame, parts: Dictionary) -> void:
	var wr: Dictionary = r(game, "weariness", {})
	if game.war_weariness < float(wr.get("unrest_from", 50)):
		return
	for key: String in (wr.get("unrest", {}) as Dictionary):
		game._part(parts, key, "втома від війни", float(wr["unrest"][key]))


## Чи ворог готовий просити миру з утоми.
static func enemy_wants_peace(game: RuinaGame, power: String) -> bool:
	var wr: Dictionary = r(game, "weariness", {})
	var ew := float(game.enemy_weariness.get(power, 0.0))
	if ew >= float(wr.get("beg_peace_from", 90)):
		return true
	return ew >= float(wr.get("offer_peace_from", 70)) and game.war_score_of(power) >= int(wr.get("offer_peace_score", 0))


## Утомлений ворог поступливіший, а наша втома робить поступливішими нас.
static func peace_leverage(game: RuinaGame, power: String) -> int:
	if not is_campaign_power(game, power):
		return 0
	var wr: Dictionary = r(game, "weariness", {})
	return roundi(float(game.enemy_weariness.get(power, 0.0)) * float(wr.get("enemy_leverage", 0.25)) - game.war_weariness * float(wr.get("our_leverage", 0.15)))


static func white_peace_ready(game: RuinaGame, power: String) -> bool:
	var from := float(sub(game, "weariness", "white_peace_from", 55))
	return float(game.enemy_weariness.get(power, 0.0)) >= from and game.war_weariness >= from


## Мир: армії цієї держави йдуть, облоги знято.
static func on_peace(game: RuinaGame, power: String) -> void:
	for a: Dictionary in armies_of(game, power):
		_end_siege(game, a)
		game.armies.erase(a)
	game.campaign_respawn.erase(power)
	game.siege_ransoms.erase(power)
	game.enemy_weariness.erase(power)


## Полки під загрозою: ціль ворожої армії й обложені.
static func threatened(game: RuinaGame) -> Array:
	var out: Array = []
	for a: Dictionary in game.armies:
		var t := str(a.get("target", ""))
		if t != "" and not out.has(t):
			out.append(t)
	return out


## Позначки війська для карти (MapView.forces).
static func map_forces(game: RuinaGame) -> Array:
	var out: Array = []
	out.append({"kind": "hetman", "at": game.hetman_at, "strength": hetman_strength(game), "dest": game.hetman_dest})
	if not game.detachment.is_empty():
		out.append({"kind": "detachment", "at": str(game.detachment["at"]), "strength": detachment_strength(game), "dest": str(game.detachment.get("dest", ""))})
	for a: Dictionary in game.armies:
		out.append({"kind": str(a["power"]), "label": army_short(game, str(a["power"])), "at": str(a.get("at", "")), "entry": str(a.get("entry", "")),
			"strength": float(a["strength"]), "target": str(a.get("target", "")), "siege": int(a.get("siege", 0)), "siege_need": int(a.get("siege_need", 0))})
	return out


## Рядки для картки полку: хто тут стоїть, хто йде, облога.
static func regiment_lines(game: RuinaGame, id: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	if game.hetman_at == id:
		lines.append("[b]Тут стоїть гетьманське військо:[/b] %s тис." % tis(hetman_strength(game)))
	if not game.detachment.is_empty() and str(game.detachment["at"]) == id:
		lines.append("[b]Тут стоїть загін:[/b] %s тис., веде %s." % [tis(detachment_strength(game)), commander_name(game, str(game.detachment.get("commander", "")))])
	for a: Dictionary in game.armies:
		var p := str(a["power"])
		if str(a.get("at", "")) == id:
			if int(a.get("siege_need", 0)) > 0:
				lines.append("[color=#a01010][b]Облога![/b] %s, %s тис.: місто тримається, минуло %d з %d %s облоги.[/color]" % [army_name(game, p), tis(float(a["strength"])), int(a["siege"]), int(a["siege_need"]),
					RuinaGame.plural(int(a["siege_need"]), "сезону", "сезонів", "сезонів")])
			else:
				lines.append("[color=#a01010][b]Тут ворог:[/b] %s, %s тис.[/color]" % [army_name(game, p), tis(float(a["strength"]))])
		elif str(a.get("target", "")) == id:
			lines.append("[color=#a01010][b]Сюди йде %s[/b] (%s тис.).[/color]" % [army_name(game, p).to_lower(), tis(float(a["strength"]))])
	return lines


# ---------------------------------------------------------------- бот (tools/balance_sim.gd, тести)

## Розумний бот: веде гетьманське військо на найгрізнішу армію, якщо не слабший;
## другу армію зустрічає загоном; у мирі вертає військо до столиці.
static func bot_orders(game: RuinaGame) -> void:
	var threats: Array = []
	for a: Dictionary in game.armies:
		var spot := str(a.get("at", "")) if int(a.get("siege_need", 0)) > 0 else str(a.get("target", ""))
		if spot == "" or not our_passable(game, spot):
			continue
		var urgency := float(a["strength"])
		if int(a.get("siege_need", 0)) > 0:
			urgency += 50.0
		if spot == game.capital_id:
			urgency += 30.0
		threats.append({"spot": spot, "strength": float(a["strength"]), "urgency": urgency})
	threats.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["urgency"]) > float(y["urgency"]))
	if threats.is_empty():
		if game.hetman_at != game.capital_id and game.hetman_dest == "":
			order_move(game, "hetman", game.capital_id)
		if not game.detachment.is_empty():
			recall_detachment(game)
		return
	var used := ""
	for t: Dictionary in threats:
		if hetman_strength(game) >= float(t["strength"]) * 0.8:
			if game.hetman_at != str(t["spot"]):
				order_move(game, "hetman", str(t["spot"]))
			used = str(t["spot"])
			break
	for t: Dictionary in threats:
		if str(t["spot"]) == used:
			continue
		if game.detachment.is_empty() and split_reason(game, 0.33) == "" and game.stat("army") * 0.33 >= float(t["strength"]) * 0.8 \
				and hetman_strength(game) * 0.67 >= (float(threats[0]["strength"]) * 0.8 if used != "" else 0.0):
			split_off(game, 0.33)
		if not game.detachment.is_empty() and detachment_strength(game) >= float(t["strength"]) * 0.8 and str(game.detachment["at"]) != str(t["spot"]):
			order_move(game, "detachment", str(t["spot"]))
		break
