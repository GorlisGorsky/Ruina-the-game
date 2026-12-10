class_name Finale
extends RefCounted
## 0.19 «Фінал»: титул гетьмана, епілог-літопис і бонус за швидке Возз'єднання (rules.finale).
##
## Титул — перший з rules.finale.titles, чиї вимоги (req) виконано. Вимоги — рядки:
##   victory, lost, deposed, quick, kept (держава є, але береги розколоті), united, never_split,
##   sealed (єдність закріплено), goal_done, goal:<id>, patron:<держава>, <показник><оп><число>
##   (напр. seams>=60, dependency>=60).
## Епілог — абзаци з rules.finale.epilogue за станом партії.
## Бонус за швидкість: лише якщо береги разом і шви ≥ speed.seams_min на фіналі.


static func rules(game: RuinaGame) -> Dictionary:
	return game.data.rules.get("finale", {})


static func req_met(game: RuinaGame, token: String) -> bool:
	match token:
		"victory":
			return game.game_over and game.victory
		"lost":
			return game.game_over and not game.victory and not kept(game)
		"deposed":
			return game.game_over and not game.victory and game.result_title.begins_with("Булаву")
		"quick":
			return game.quick_game and game.flags.has("united")
		"kept":
			return kept(game)
		"united":
			return game.flags.has("united")
		"never_split":
			return not game.flags.has("split")
		"sealed":
			return game.flags.has("union_sealed")
		"goal_done":
			return GreatGoal.done(game)
	if token.begins_with("goal:"):
		return GreatGoal.done(game) and str(game.great_goal.get("id", "")) == token.get_slice(":", 1)
	if token.begins_with("patron:"):
		return patron(game) == token.get_slice(":", 1)
	for op: String in [">=", "<="]:
		if token.contains(op):
			var key := token.get_slice(op, 0)
			var v := float(token.get_slice(op, 1))
			return game.stat(key) >= v if op == ">=" else game.stat(key) <= v
	return false


## Державність збережено, але береги так і не зійшлися.
static func kept(game: RuinaGame) -> bool:
	return game.game_over and game.result_title.begins_with("Державність збережено")


## Чия рука важить найбільше: покровитель розколу або найближча держава.
static func patron(game: RuinaGame) -> String:
	var p := TwoBanks.patron(game)
	if p != "":
		return p
	var best := ""
	for q: String in ["moscow", "poland", "ottomans"]:
		if best == "" or game.stat(q) > game.stat(best):
			best = q
	return best


static func title(game: RuinaGame) -> Dictionary:
	var list: Array = rules(game).get("titles", [])
	for i: int in list.size():
		var t: Dictionary = list[i]
		var ok := true
		for token: String in t.get("req", []):
			if not req_met(game, token):
				ok = false
				break
		if ok:
			var out := t.duplicate()
			out["rank"] = i
			return out
	return {"id": "none", "title": "Гетьман Руїни", "text": "", "rank": list.size()}


static func title_by_id(game: RuinaGame, id: String) -> Dictionary:
	for t: Dictionary in rules(game).get("titles", []):
		if str(t.get("id", "")) == id:
			return t
	return {}


# ---------------------------------------------------------------- бонус за швидкість

## [бал, пояснення]: раніше Возз'єднання — більше, але лише якщо береги разом і шви втримано.
static func speed_bonus(game: RuinaGame) -> Array:
	var sp: Dictionary = rules(game).get("speed", {})
	if not game.flags.has("united") or game.reunion_info.is_empty():
		return [0, ""]
	var y := int(game.reunion_info.get("year", game.year))
	var raw := clampi((int(sp.get("until", 1680)) - y) * int(sp.get("per_year", 3)), 0, int(sp.get("max", 45)))
	if raw <= 0:
		return [0, ""]
	if game.quick_game:
		return [raw, "Возз'єднання %d року" % y]
	if game.stat("seams") < float(sp.get("seams_min", 60)):
		return [0, "бонус за швидке Возз'єднання (%d) не зараховано: шви %d < %d" % [raw, roundi(game.stat("seams")), int(sp.get("seams_min", 60))]]
	return [raw, "Возз'єднання %d року, шви втримано" % y]


# ---------------------------------------------------------------- епілог

static func epilogue(game: RuinaGame) -> PackedStringArray:
	var ep: Dictionary = rules(game).get("epilogue", {})
	var out: PackedStringArray = []
	var name := str(game.character.get("name", "гетьман"))
	if game.victory:
		out.append(str(ep.get("open_win", "")).format({"name": name, "year": game.year}))
	elif kept(game):
		out.append(str(ep.get("open_kept", "")).format({"name": name, "year": game.year}))
	else:
		out.append(str(ep.get("open_lost", "")).format({"name": name, "year": game.year, "why": game.result_text}))
	# Береги.
	if game.flags.has("united"):
		var s := game.stat("seams")
		var key := "union_sealed" if game.flags.has("union_sealed") else ("union_strong" if s >= 60.0 else "union_weak")
		out.append(str(ep.get(key, "")).format({"year": int(game.reunion_info.get("year", game.year)), "seams": roundi(s)}))
		if int(game.tally.get("union_resplit", 0)) > 0:
			out.append(str(ep.get("resplit_once", "")))
	elif game.flags.has("split"):
		out.append(str(ep.get("split", "")).format({"rival": str(game.rival_character.get("name", "гетьман з-за Дніпра"))}))
	else:
		out.append(str(ep.get("never_split", "")))
	# Велика мета.
	if GreatGoal.chosen(game):
		var g := GreatGoal.info(game)
		if GreatGoal.done(game):
			out.append(str(ep.get("goal_done", "")).format({"goal": g.get("title", ""), "year": int(game.great_goal.get("done_year", game.year))}))
		else:
			out.append(str(ep.get("goal_part", "")).format({"goal": g.get("title", ""), "n": GreatGoal.step_index(game), "total": GreatGoal.steps(game).size()}))
	# Покровитель і сусіди.
	var dep := game.stat("dependency")
	var pw := str(game.data.powers.get(patron(game), patron(game)))
	if dep >= 60.0:
		out.append(str(ep.get("dependent", "")).format({"power": pw}))
	elif dep <= 15.0 and game.victory:
		out.append(str(ep.get("free", "")))
	if int(game.tally.get("union_partition_war", 0)) > 0:
		out.append(str(ep.get("partition_war", "")))
	else:
		var alarm := 0.0
		for p: String in game.alarm:
			alarm = maxf(alarm, float(game.alarm[p]))
		if alarm >= 60.0:
			out.append(str(ep.get("alarm", "")))
	# Претендент.
	var pr: Dictionary = game.pretender
	if not pr.is_empty() and game.flags.has("united"):
		if bool(pr.get("active", false)):
			out.append(str(ep.get("pretender_waits", "")).format({"name": pr.get("name", "")}))
		else:
			out.append(str(ep.get("pretender_gone", "")).format({"name": pr.get("name", "")}))
	# Стани.
	var low := ""
	for e: String in ["starshyna", "gentry", "cossacks", "commoners"]:
		if low == "" or game.stat(e) < game.stat(low):
			low = e
	if game.stat(low) < 25.0:
		out.append(str((ep.get("estate_low", {}) as Dictionary).get(low, "")))
	# Особиста мета гетьмана.
	if game.goal_state == "done":
		out.append(str(ep.get("personal_done", "")).format({"goal": game.character.get("goal", {}).get("title", "")}))
	var t := title(game)
	out.append(str(ep.get("close", "")).format({"name": name, "title": t.get("title", "")}))
	var clean: PackedStringArray = []
	for line: String in out:
		if line.strip_edges() != "":
			clean.append(line)
	return clean


# ---------------------------------------------------------------- рекорди

const RECORDS_PATH := "user://records.cfg"


## Найкращий титул за гетьмана: {id, title} або порожньо.
static func best_title(game_data: GameData, cid: String) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(RECORDS_PATH) != OK:
		return {}
	var id := str(cfg.get_value("title", cid, ""))
	if id == "":
		return {}
	for t: Dictionary in (game_data.rules.get("finale", {}) as Dictionary).get("titles", []):
		if str(t.get("id", "")) == id:
			return t
	return {}


## Записати титул, якщо він вищий (менший rank) за збережений. true — новий найкращий.
static func save_title(game: RuinaGame) -> bool:
	var cid := str(game.character.get("id", ""))
	var t := title(game)
	var cfg := ConfigFile.new()
	cfg.load(RECORDS_PATH)
	var old := int(cfg.get_value("title_rank", cid, 999))
	if int(t.get("rank", 999)) >= old:
		return false
	cfg.set_value("title", cid, str(t.get("id", "")))
	cfg.set_value("title_rank", cid, int(t.get("rank", 999)))
	cfg.save(RECORDS_PATH)
	return true
