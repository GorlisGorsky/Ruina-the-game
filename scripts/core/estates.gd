class_name Estates
extends RefCounted
## 0.7.3: ласка й привілеї станів (data/estates.json).
## Ласка (game.favour, 0–100) копиться, поки стан задоволений, і витрачається на прохання без очок влади.
## Привілеї (game.privileges: id -> рік надання) дають щорічні зміни (year_parts) і зсувають ціль булави.


static func data(game: RuinaGame) -> Dictionary:
	return game.data.estates


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return (data(game).get("rules", {}) as Dictionary).get(key, default_value)


static func ids(game: RuinaGame) -> Array:
	return (game.data.rules.get("estate_weights", {}) as Dictionary).keys()


static func favour(game: RuinaGame, e: String) -> float:
	return float(game.favour.get(e, 0.0))


## Зміна ласки за сезон.
static func favour_delta(game: RuinaGame, e: String) -> float:
	var from := float(r(game, "favour_from", 50))
	var gain := maxf(game.stat(e) - from, 0.0) * float(r(game, "favour_k", 0.10))
	return gain - favour(game, e) * float(r(game, "favour_decay", 0.04))


static func season_tick(game: RuinaGame) -> void:
	for e: String in ids(game):
		game.favour[e] = clampf(favour(game, e) + favour_delta(game, e), 0.0, 100.0)


static func requests(game: RuinaGame, e: String) -> Array:
	return (data(game).get("requests", {}) as Dictionary).get(e, [])


static func request_info(game: RuinaGame, id: String) -> Dictionary:
	for e: String in ids(game):
		for q: Dictionary in requests(game, e):
			if str(q["id"]) == id:
				var out := q.duplicate()
				out["estate"] = e
				return out
	return {}


static func request_reason(game: RuinaGame, id: String) -> String:
	var q := request_info(game, id)
	if q.is_empty():
		return "Немає такого прохання."
	if favour(game, str(q["estate"])) < float(q.get("cost", 0)):
		return "Потрібно ласки %d, є %d." % [int(q.get("cost", 0)), floori(favour(game, str(q["estate"])))]
	if str(q.get("special", "")) == "rebuild" and game.stat("ruined_regiments") <= 0.0:
		return "Немає розорених полків."
	return ""


static func ask(game: RuinaGame, id: String) -> bool:
	if game.game_over or game.phase() != "orders" or request_reason(game, id) != "":
		return false
	var q := request_info(game, id)
	var e := str(q["estate"])
	game.favour[e] = favour(game, e) - float(q.get("cost", 0))
	game.apply_effects(q.get("effects", {}))
	game.add_stat(e, float(r(game, "request_mood", -5)))
	if str(q.get("special", "")) == "rebuild":
		var best := ""
		for rid: String in game.regiments:
			if game.is_controlled(rid) and int(game.regiments[rid]["ruin"]) > 0 and (best == "" or int(game.regiments[rid]["ruin"]) > int(game.regiments[best]["ruin"])):
				best = rid
		if best != "":
			game.regiments[best]["ruin"] = int(game.regiments[best]["ruin"]) - 1
	game.log_line("Прохання до стану «%s»: %s." % [game.data.stat_name(e).get_slice(" (", 0).to_lower(), str(q.get("title", ""))])
	game.changed.emit()
	return true


# ---------------------------------------------------------------- привілеї

static func privileges(game: RuinaGame, e: String) -> Array:
	return (data(game).get("privileges", {}) as Dictionary).get(e, [])


static func privilege_info(game: RuinaGame, id: String) -> Dictionary:
	for e: String in ids(game):
		for p: Dictionary in privileges(game, e):
			if str(p["id"]) == id:
				var out := p.duplicate()
				out["estate"] = e
				return out
	return {}


static func granted(game: RuinaGame, id: String) -> bool:
	return game.privileges.has(id)


static func grant_reason(game: RuinaGame, id: String) -> String:
	if granted(game, id):
		return "Привілей уже надано."
	var n := 0
	for pid: String in game.privileges:
		if int(game.privileges[pid]) == game.year:
			n += 1
	if n >= int(r(game, "grants_per_year", 1)):
		return "Цього року привілей уже надано."
	return ""


static func grant(game: RuinaGame, id: String) -> bool:
	if game.game_over or game.phase() != "orders" or grant_reason(game, id) != "":
		return false
	var p := privilege_info(game, id)
	game.privileges[id] = game.year
	game.apply_effects(p.get("grant", {}))
	var e := str(p["estate"])
	game.favour[e] = minf(favour(game, e) + float(r(game, "grant_favour", 20)), 100.0)
	game.log_line("[b]Привілей:[/b] %s." % p.get("title", ""))
	game.changed.emit()
	return true


static func revoke_reason(game: RuinaGame, id: String) -> String:
	if not granted(game, id):
		return "Привілей не надано."
	if game.power_points < int(r(game, "revoke_pp", 1)):
		return "Потрібне 1 очко влади."
	if int(game.privileges[id]) == game.year:
		return "Привілей надано цього року."
	return ""


static func revoke(game: RuinaGame, id: String) -> bool:
	if game.game_over or game.phase() != "orders" or revoke_reason(game, id) != "":
		return false
	var p := privilege_info(game, id)
	var e := str(p["estate"])
	game.power_points -= int(r(game, "revoke_pp", 1))
	game.privileges.erase(id)
	game.add_stat(e, float(r(game, "revoke_mood", -20)))
	game.favour[e] = 0.0
	game.log_line("[b]Привілей скасовано:[/b] %s. %s — у гніві." % [p.get("title", ""), game.data.stat_name(e).get_slice(" (", 0)])
	game.changed.emit()
	return true


## Щорічні зміни від привілеїв (додає RuinaGame.year_parts).
static func year_parts(game: RuinaGame, parts: Dictionary) -> void:
	for id: String in game.privileges:
		var p := privilege_info(game, id)
		for key: String in (p.get("per_year", {}) as Dictionary):
			game._part(parts, key, "привілей «%s»" % p.get("title", id), float(p["per_year"][key]))


## Зсув цілі булави від привілеїв (Grip.pressures).
static func grip_shift(game: RuinaGame) -> float:
	var s := 0.0
	for id: String in game.privileges:
		s += float(privilege_info(game, id).get("grip", 0))
	return s


## Надбавка до вірності урядників (спадкові рангові маєтності).
static func officer_loyalty(game: RuinaGame) -> float:
	return 0.3 if game.privileges.has("hereditary_ranks") else 0.0
