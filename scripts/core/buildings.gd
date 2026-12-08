class_name Buildings
extends RefCounted
## 0.7.4: будови в полках (data/buildings.json).
## game.buildings: id полку -> {тип будови: сезонів до кінця, 0 — збудовано}.
## Будують за гроші й робочі руки (населення), без очок влади; діє, поки полк під булавою
## й не розорений до broken_ruin.


static func data(game: RuinaGame) -> Dictionary:
	return game.data.buildings


static func r(game: RuinaGame, key: String, default_value: Variant) -> Variant:
	return (data(game).get("rules", {}) as Dictionary).get(key, default_value)


static func types(game: RuinaGame) -> Array:
	return data(game).get("types", [])


static func type_info(game: RuinaGame, id: String) -> Dictionary:
	for t: Dictionary in types(game):
		if str(t["id"]) == id:
			return t
	return {}


static func in_regiment(game: RuinaGame, rid: String) -> Dictionary:
	return game.buildings.get(rid, {})


static func has_built(game: RuinaGame, rid: String, tid: String) -> bool:
	return int(in_regiment(game, rid).get(tid, -1)) == 0


static func working(game: RuinaGame, rid: String) -> bool:
	return game.is_controlled(rid) and int(game.regiments[rid]["ruin"]) < int(r(game, "broken_ruin", 2))


static func projects(game: RuinaGame) -> int:
	var n := 0
	for rid: String in game.buildings:
		for tid: String in game.buildings[rid]:
			if int(game.buildings[rid][tid]) > 0:
				n += 1
	return n


static func count_state(game: RuinaGame, tid: String) -> int:
	var n := 0
	for rid: String in game.buildings:
		if (game.buildings[rid] as Dictionary).has(tid):
			n += 1
	return n


static func build_reason(game: RuinaGame, rid: String, tid: String) -> String:
	var t := type_info(game, tid)
	if t.is_empty() or not game.regiments.has(rid):
		return "Немає такої будови."
	if not game.is_controlled(rid):
		return "Полк не під вашою булавою."
	if bool(t.get("no_fortress", false)) and bool(game.data.regiment(rid).get("fortress", false)):
		return "У полку вже є фортеця."
	if (in_regiment(game, rid) as Dictionary).has(tid):
		return "Уже є в полку." if has_built(game, rid, tid) else "Уже будують."
	if in_regiment(game, rid).size() >= int(r(game, "per_regiment", 2)):
		var pr := int(r(game, "per_regiment", 2))
		return "У полку вже %d %s — більше не вміститься." % [pr, RuinaGame.plural(pr, "будова", "будови", "будов")]
	if int(game.regiments[rid]["ruin"]) > int(r(game, "max_ruin_to_build", 1)):
		return "Полк надто розорений: спершу відбудуйте."
	if t.has("max_state") and count_state(game, tid) >= int(t["max_state"]):
		return "Таких будов у державі вже %d — це межа." % int(t["max_state"])
	if projects(game) >= int(r(game, "max_projects", 2)):
		return "Водночас можна будувати не більше %d будов." % int(r(game, "max_projects", 2))
	if game.stat("money") < float(t.get("cost", 0)):
		return "Потрібно %d тис. зл." % int(t.get("cost", 0))
	return ""


static func build(game: RuinaGame, rid: String, tid: String) -> bool:
	if game.game_over or game.phase() != "orders" or build_reason(game, rid, tid) != "":
		return false
	var t := type_info(game, tid)
	game.add_stat("money", -float(t.get("cost", 0)))
	game.add_stat("population", -float(t.get("hands", 0)))
	if not game.buildings.has(rid):
		game.buildings[rid] = {}
	game.buildings[rid][tid] = int(t.get("seasons", 2))
	game.log_line("У %s полку почали будувати: %s." % [game.regiment_case(rid, "dat"), str(t.get("title", tid)).to_lower()])
	game.changed.emit()
	return true


static func season_tick(game: RuinaGame) -> void:
	for rid: String in game.buildings:
		var b: Dictionary = game.buildings[rid]
		for tid: String in b:
			if int(b[tid]) > 0 and working(game, rid):
				b[tid] = int(b[tid]) - 1
				if int(b[tid]) == 0:
					game.log_line("[b]Збудовано[/b] в %s полку: %s." % [game.regiment_case(rid, "dat"), str(type_info(game, tid).get("title", tid)).to_lower()])


## Щорічні зміни від збудованого (RuinaGame.year_parts): одна стаття на тип.
static func year_parts(game: RuinaGame, parts: Dictionary) -> void:
	var counts := {}
	for rid: String in game.buildings:
		if not working(game, rid):
			continue
		for tid: String in game.buildings[rid]:
			if int(game.buildings[rid][tid]) == 0:
				counts[tid] = int(counts.get(tid, 0)) + 1
	for tid: String in counts:
		var t := type_info(game, tid)
		for key: String in (t.get("per_year", {}) as Dictionary):
			game._part(parts, key, "%s (%d)" % [str(t.get("title", tid)).to_lower(), int(counts[tid])], float(t["per_year"][key]) * int(counts[tid]))


## Полки з валами плюндрують в останню чергу.
static func fortified(game: RuinaGame, rid: String) -> bool:
	return has_built(game, rid, "ramparts")


static func summary(game: RuinaGame, rid: String) -> String:
	var out: PackedStringArray = []
	for tid: String in in_regiment(game, rid):
		var left := int(game.buildings[rid][tid])
		var title := str(type_info(game, tid).get("title", tid))
		out.append(title + ("" if left == 0 else " (будують, ще %d %s)" % [left, RuinaGame.plural(left, "сезон", "сезони", "сезонів")]))
	return ", ".join(out)
