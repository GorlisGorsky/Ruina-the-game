class_name RuinaGame
extends RefCounted
## Уся логіка однієї партії: показники, події, розпорядження, кінець року.
## Без жодного інтерфейсу, тому її можна перевіряти тестами без вікна.
##
## Хід = рік. Порядок року:
##   1. begin_year(): нові очки влади, черга подій року.
##   2. Події: current_event() + choose_option().
##   3. Розпорядження: do_action(), поки є очки влади.
##   4. end_year(): правила кінця року, перевірка розколу й поразки.

signal changed
signal logged(text: String)

const PLAYER := "player"
const RIVAL := "rival"

var data: GameData
var rng := RandomNumberGenerator.new()

var stats: Dictionary = {}
var flags: Dictionary = {}
var year: int = 0
var turn: int = 0
var max_turns: int = 30
var character: Dictionary = {}
var capital_id: String = ""
var player_bank: String = ""
## id полку -> {"owner": PLAYER/RIVAL, "ruin": int, "loyalty": int}
var regiments: Dictionary = {}
var tax_rate: String = "normal"
var power_points: int = 0
var tension_brake_used: int = 0
var actions_used: Dictionary = {}
var event_queue: Array = []
var fired_once: Dictionary = {}
var repeat_next_year: Array = []
var pending_split: bool = false
var rival_character: Dictionary = {}
var rival_army: float = 0.0
var low_estate_years: int = 0
var per_year_bonus: Dictionary = {}
var game_over: bool = false
var victory: bool = false
var result_title: String = ""
var result_text: String = ""
var chronicle: PackedStringArray = []


func _init(game_data: GameData) -> void:
	data = game_data


# ---------------------------------------------------------------- старт

func start(character_id: String, capital: String, seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var rules := data.rules
	stats = (rules.get("start", {}) as Dictionary).duplicate(true)
	year = int(rules.get("start_year", 1657))
	max_turns = int(rules.get("turns", 30))
	turn = 1
	character = data.character(character_id)
	capital_id = capital
	var capital_data := data.regiment(capital)
	player_bank = str(capital_data.get("bank", "right"))
	regiments.clear()
	for r: Dictionary in data.regiments:
		regiments[r["id"]] = {"owner": PLAYER, "ruin": int(r["ruin"]), "loyalty": int(r["loyalty"])}
	per_year_bonus = (character.get("per_year", {}) as Dictionary).duplicate()
	apply_effects(character.get("bonuses", {}))
	stats["morale"] = float(stats.get("morale", 50)) + float(character.get("morale", 0))
	var capital_bonus: Dictionary = capital_data.get("capital_bonus", {})
	for key: String in capital_bonus:
		if key.ends_with("_per_year"):
			var base := key.trim_suffix("_per_year")
			per_year_bonus[base] = float(per_year_bonus.get(base, 0)) + float(capital_bonus[key])
		else:
			apply_effects({key: capital_bonus[key]})
	log_line("[b]%d.[/b] %s бере булаву. Столиця — %s (%s полк)." % [year, character.get("name", "?"), capital_data.get("city", "?"), capital_data.get("name", "?")])
	begin_year()


# ---------------------------------------------------------------- рік

func begin_year() -> void:
	power_points = int(character.get("power_points", 3))
	tension_brake_used = 0
	actions_used.clear()
	event_queue.clear()
	if pending_split:
		event_queue.append(data.event("split"))
	var forced := repeat_next_year.duplicate()
	repeat_next_year.clear()
	var situational := 0
	for ev: Dictionary in data.events:
		var id: String = ev["id"]
		if id == "split":
			continue
		if forced.has(id):
			event_queue.append(ev)
			continue
		if bool(ev.get("once", false)) and fired_once.has(id):
			continue
		if not _event_triggers(ev):
			continue
		if bool(ev.get("mandatory", false)):
			event_queue.append(ev)
		elif situational < 2:
			event_queue.append(ev)
			situational += 1
	changed.emit()


func phase() -> String:
	if game_over:
		return "over"
	if not event_queue.is_empty():
		return "events"
	return "orders"


func current_event() -> Dictionary:
	return event_queue[0] if not event_queue.is_empty() else {}


func end_year() -> void:
	if game_over or not event_queue.is_empty():
		return
	var rules := data.rules
	var report: PackedStringArray = []
	var split := flags.has("split")

	# (а) зсув єдності від станів
	var w := 0.0
	var weights: Dictionary = rules.get("estate_weights", {})
	for estate: String in weights:
		w += float(weights[estate]) * stat(estate)
	var shift := roundi((w - 50.0) / 5.0)
	# (б) спад «Руїна»
	var decline := int(rules.get("unity_decline_after_split", 5)) if split else int(rules.get("unity_decline", 3))
	add_stat("unity", shift - decline)
	report.append("єдність %+d" % (shift - decline))

	# (в) гроші
	var income := float(income_breakdown()["core"])
	var at_war := flags.has("war_moscow")
	add_stat("money", income)
	report.append("скарбниця %+.1f" % income)

	# (г) населення
	var pop_change := -float(rules.get("population_loss_war", 0.03)) if at_war else float(rules.get("population_growth_peace", 0.01))
	add_stat("population", stat("population") * pop_change)
	if at_war:
		add_stat("war_years", 1)

	var tax_info: Dictionary = (rules.get("tax_rates", {}) as Dictionary).get(tax_rate, {})
	# (ґ) Січ, (д) ставка податку, особисті й щорічні ефекти
	add_stat("sich", float(rules.get("sich_drift", -4)))
	add_stat("commoners", float(tax_info.get("commoners", 0)))
	if flags.has("voevody"):
		add_stat("commoners", -2)
	for key: String in per_year_bonus:
		add_stat(key, float(per_year_bonus[key]))

	# (е) напруга до розколу або опір суперника після
	var tension_rules: Dictionary = rules.get("tension", {})
	if not split:
		if year <= int(tension_rules.get("check_to", 1663)):
			var grow := float(tension_rules.get("per_year", 10)) + roll(str(tension_rules.get("dice", "2d6")))
			grow += float(character.get("tension_per_year", 0))
			var low_unity: Dictionary = tension_rules.get("accel_low_unity", {})
			if stat("unity") < float(low_unity.get("below", 40)):
				grow += float(low_unity.get("add", 4))
			var low_st: Dictionary = tension_rules.get("accel_low_starshyna", {})
			if stat("starshyna") < float(low_st.get("below", 30)):
				grow += float(low_st.get("add", 3))
			add_stat("tension", grow)
			if year >= int(tension_rules.get("check_from", 1659)) and stat("tension") >= float(tension_rules.get("threshold", 60)):
				pending_split = true
	elif not flags.has("united"):
		var rival_rules: Dictionary = rules.get("rival", {})
		add_stat("other_bank", float(rival_rules.get("resistance", -3)))
		if rng.randf() < float(rival_rules.get("army_growth_chance", 0.333)):
			rival_army += 1.0

	log_line("[b]Кінець %d року:[/b] %s." % [year, ", ".join(report)])

	if _check_defeat():
		changed.emit()
		return
	year += 1
	turn += 1
	if turn > max_turns:
		_finish()
		changed.emit()
		return
	begin_year()


# ---------------------------------------------------------------- події

func option_available(ev: Dictionary, index: int) -> bool:
	var options: Array = ev.get("options", [])
	if index < 0 or index >= options.size():
		return false
	var opt: Dictionary = options[index]
	if not _conditions_all(opt.get("requires", [])):
		return false
	for f: String in opt.get("requires_flags_absent", []):
		if flags.has(f):
			return false
	return true


func choose_option(index: int) -> void:
	var ev := current_event()
	if ev.is_empty() or not option_available(ev, index):
		return
	var opt: Dictionary = (ev["options"] as Array)[index]
	event_queue.pop_front()
	fired_once[ev["id"]] = true
	log_line("[b]%s.[/b] Рішення: %s." % [fill(str(ev.get("title", ""))), fill(str(opt.get("text", "")))])
	apply_effects(opt.get("effects", {}))
	for f: String in opt.get("set_flags", []):
		flags[f] = true
	for f: String in opt.get("clear_flags", []):
		flags.erase(f)
	if opt.has("chance_flags"):
		var cf: Dictionary = opt["chance_flags"]
		if rng.randf() < float(cf.get("chance", 0.5)):
			for f: String in cf.get("flags", []):
				flags[f] = true
			log_line("Москва відповіла війною.")
	if opt.has("battle"):
		var b: Dictionary = opt["battle"]
		var outcome := battle(b)
		apply_effects(b.get(outcome, {}))
	if opt.has("repeat_next_year_chance") and rng.randf() < float(opt["repeat_next_year_chance"]):
		repeat_next_year.append(ev["id"])
	match str(opt.get("special", "")):
		"split":
			_apply_split(float(opt.get("other_bank", 30)))
		"union_council":
			_union_council()
		"deposition_risk":
			if roll("1d6") <= 2:
				_lose("Раду зі скинення скликано", "Старшина зібрала раду й позбавила вас булави.")
	if ev["id"] == "split" and not flags.has("split"):
		pending_split = false
	changed.emit()


func battle(b: Dictionary) -> String:
	var rules: Dictionary = data.rules.get("battle", {})
	var step := float(rules.get("dice_step", 0.04))
	var ours := (stat("army") + float(b.get("ally", 0))) * (1.0 + stat("training") / 10.0) * (stat("morale") / 50.0)
	ours *= 1.0 + step * (roll("2d6") - 7.0)
	if b.get("enemy_side", "") == "crimea":
		ours *= 1.0 + float(character.get("crimea_battle_bonus", 0))
	var theirs := float(b.get("enemy", 10)) * (1.0 + step * (roll("2d6") - 7.0))
	var ratio := ours / maxf(theirs, 0.1)
	var outcome := "loss"
	var words := "поразка"
	var losses := 4.0
	if ratio >= float(rules.get("win", 1.1)):
		outcome = "win"
		words = "розгром ворога" if ratio >= float(rules.get("rout", 1.5)) else "перемога"
		losses = 1.0
	elif ratio >= float(rules.get("draw", 0.9)):
		outcome = "draw"
		words = "нічия"
		losses = 2.0
	elif ratio < float(rules.get("loss", 0.67)):
		words = "розгром нашого війська"
		losses = 6.0
	add_stat("army", -losses)
	log_line("Бій: наші сили %.1f проти %.1f — %s (втрати %d тис.)." % [ours, theirs, words, int(losses)])
	return outcome


# ---------------------------------------------------------------- розпорядження

## Порожній рядок — дію можна виконати; інакше пояснення, чому ні.
func action_block_reason(action_id: String, target: String = "") -> String:
	if game_over:
		return "Гру завершено."
	if not event_queue.is_empty():
		return "Спершу вирішіть події року."
	var a := data.action(action_id)
	if a.is_empty():
		return "Невідоме розпорядження."
	if power_points < int(a.get("pp", 0)):
		return "Бракує очок влади."
	if stat("money") < float(a.get("money", 0)):
		return "Бракує грошей у скарбниці."
	if a.has("per_year") and int(actions_used.get(action_id, 0)) >= int(a["per_year"]):
		return "Цього року вже зроблено."
	match str(a.get("target", "")):
		"power":
			if not data.powers.has(target):
				return "Оберіть, до кого."
			if target == "other_bank" and not flags.has("split"):
				return "Інший берег з'явиться лише після розколу."
		"regiment":
			if not regiments.has(target) or regiments[target]["owner"] != PLAYER:
				return "Оберіть свій полк."
			if a.get("special", "") == "rebuild" and int(regiments[target]["ruin"]) <= 0:
				return "Полк не розорений."
		"tax_rate":
			if not (data.rules.get("tax_rates", {}) as Dictionary).has(target):
				return "Оберіть ставку."
			if target == tax_rate:
				return "Ця ставка вже діє."
	return ""


func do_action(action_id: String, target: String = "") -> bool:
	if action_block_reason(action_id, target) != "":
		return false
	var a := data.action(action_id)
	power_points -= int(a.get("pp", 0))
	add_stat("money", -float(a.get("money", 0)))
	actions_used[action_id] = int(actions_used.get(action_id, 0)) + 1
	var effects: Dictionary = a.get("effects", {})
	if flags.has("split") and a.has("effects_after_split"):
		effects = a["effects_after_split"]
	_apply_action_effects(effects)
	var label := str(a.get("name", action_id))
	match str(a.get("special", "")):
		"embassy":
			label += ": " + str(data.powers.get(target, target))
			_embassy(target)
		"gift":
			label += ": " + str(data.powers.get(target, target))
			add_stat(target, 6)
		"appoint_colonel":
			regiments[target]["loyalty"] = 75
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
		"punish":
			regiments[target]["loyalty"] = mini(100, int(regiments[target]["loyalty"]) + 20)
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
		"rebuild":
			regiments[target]["ruin"] = int(regiments[target]["ruin"]) - 1
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
	if a.get("target", "") == "tax_rate":
		tax_rate = target
		var rate: Dictionary = (data.rules.get("tax_rates", {}) as Dictionary).get(target, {})
		label += ": " + str(rate.get("name", target))
	log_line("Розпорядження — " + label + ".")
	if action_id == "general_council" and stat("cossacks") < 30:
		event_queue.append(data.event("black_council"))
		log_line("Генеральна рада обернулася чорною!")
	changed.emit()
	return true


func _apply_action_effects(effects: Dictionary) -> void:
	var cap := int(data.rules.get("tension", {}).get("brake_cap", 8))
	for key: String in effects:
		var value := float(effects[key])
		if key == "tension" and value < 0:
			var allowed := mini(int(-value), cap - tension_brake_used)
			tension_brake_used += allowed
			value = -allowed
		apply_effects({key: value})


func _embassy(target: String) -> void:
	var success := roll("2d6") + stat(target) / 10.0 >= 10.0
	if target == "other_bank":
		add_stat(target, 5 if success else 1)
	else:
		add_stat(target, 12 if success else 3)
		if success:
			add_stat("authority", 2)
	log_line("Посольство " + ("успішне." if success else "повернулося ні з чим."))


# ---------------------------------------------------------------- економіка

## Прогноз скарбниці на кінець року, за статтями (для вікна економіки).
## core — те, що end_year додає до скарбниці одним рядком; щорічні бонуси
## персонажа й столиці (per_year) додаються окремо.
func income_breakdown() -> Dictionary:
	var rules := data.rules
	var tax_info: Dictionary = (rules.get("tax_rates", {}) as Dictionary).get(tax_rate, {})
	var taxes := 0.0
	var own := 0
	for id: String in regiments:
		var r: Dictionary = regiments[id]
		if r["owner"] != PLAYER:
			continue
		own += 1
		taxes += maxf(0.0, float(data.regiment(id).get("tax", 0)) - float(r["ruin"]))
	var result := {
		"taxes": taxes * float(tax_info.get("mult", 1.0)),
		"base": float(rules.get("base_income", 7)),
		"upkeep": -float(rules.get("upkeep_per_regiment", 2.4)) * own,
		"mercenaries": -float(rules.get("mercenary_upkeep", 4)) * stat("mercenaries"),
		"war": -float(rules.get("war_cost", 6)) if flags.has("war_moscow") else 0.0,
	}
	var core := 0.0
	for key: String in result:
		core += float(result[key])
	result["core"] = core
	result["bonus"] = float(per_year_bonus.get("money", 0))
	result["total"] = core + float(result["bonus"])
	return result


# ---------------------------------------------------------------- розкол і унія

func _apply_split(other_bank_relations: float) -> void:
	flags["split"] = true
	pending_split = false
	for id: String in regiments:
		if data.regiment(id).get("bank", "") != player_bank:
			regiments[id]["owner"] = RIVAL
	stats["other_bank"] = other_bank_relations
	rival_army = float(data.rules.get("rival", {}).get("army", 20))
	var others: Array = []
	for c: Dictionary in data.characters:
		if c["id"] != character.get("id", ""):
			others.append(c)
	rival_character = others[rng.randi_range(0, others.size() - 1)]
	var bank_name := "Лівобережжя" if player_bank == "right" else "Правобережжя"
	log_line("[b]Розкол![/b] %s обрало гетьманом: %s." % [bank_name, rival_character.get("name", "?")])


func union_conditions() -> Dictionary:
	var u: Dictionary = data.rules.get("union", {})
	var protector := maxf(stat("moscow"), maxf(stat("poland"), stat("ottomans")))
	return {
		"relations": stat("other_bank") >= float(u.get("relations", 80)),
		"authority": stat("authority") >= float(u.get("authority", 40)),
		"army_or_protector": stat("army") >= rival_army * float(u.get("army_ratio", 1.3)) or protector >= float(u.get("protector", 70)),
	}


func _union_council() -> void:
	var cond := union_conditions()
	for key: String in cond:
		if not cond[key]:
			log_line("Рада про унію не зібралась: умови не виконано.")
			add_stat("other_bank", -5)
			return
	var u: Dictionary = data.rules.get("union", {})
	add_stat("authority", -float(u.get("authority", 40)))
	var score := roll("2d6") + (stat("other_bank") - float(u.get("relations", 80))) / 5.0
	if score >= float(u.get("council_target", 7)):
		flags["united"] = true
		for id: String in regiments:
			regiments[id]["owner"] = PLAYER
		add_stat("unity", 10)
		log_line("[b]Унія![/b] Рада обох берегів визнала вашу булаву. Гетьманщина знову єдина.")
	else:
		add_stat("other_bank", -10)
		log_line("Рада про унію розійшлася без згоди.")


# ---------------------------------------------------------------- кінець гри

func _check_defeat() -> bool:
	var d: Dictionary = data.rules.get("defeat", {})
	if stat("unity") <= 0:
		_lose("Державність втрачено", "Єдність упала до нуля: полки розійшлися під руку сусідів.")
		return true
	if own_regiment_count() < int(d.get("min_regiments", 4)):
		_lose("Державність втрачено", "Під булавою лишилося надто мало полків.")
		return true
	var floor_value := float(d.get("estate_floor", 10))
	if stat("starshyna") < floor_value or stat("cossacks") < floor_value:
		low_estate_years += 1
		if low_estate_years >= 2:
			_lose("Булаву втрачено", "Старшина й козацтво скликали раду й скинули гетьмана.")
			return true
	else:
		low_estate_years = 0
	return false


func _finish() -> void:
	game_over = true
	if not flags.has("split") or flags.has("united"):
		victory = true
		result_title = "Перемога!"
		result_text = "Тридцять років минуло, а Гетьманщина вистояла й лишилася єдиною. Руїну подолано."
	else:
		result_title = "Державність збережено, але не єдність"
		result_text = "Ви втримали булаву тридцять років, та Дніпро й досі ділить Україну на два береги."
	log_line("[b]%s[/b] %s" % [result_title, result_text])


func _lose(title: String, text: String) -> void:
	game_over = true
	victory = false
	result_title = title
	result_text = text
	event_queue.clear()
	log_line("[b]%s.[/b] %s" % [title, text])


# ---------------------------------------------------------------- допоміжне

## Підставляє в текст події назву столиці: {capital}, {capital_loc}, {capital_regiment}.
func fill(text: String) -> String:
	var c := data.regiment(capital_id)
	return text.format({
		"capital": str(c.get("city", "")),
		"capital_loc": str(c.get("city_loc", "")),
		"capital_regiment": str(c.get("name", "")),
	})


func stat(key: String) -> float:
	return float(stats.get(key, 0.0))


func add_stat(key: String, delta: float) -> void:
	stats[key] = stat(key) + delta
	_clamp(key)


func apply_effects(effects: Dictionary) -> void:
	for key: String in effects:
		add_stat(key, float(effects[key]))


func own_regiment_count() -> int:
	var n := 0
	for id: String in regiments:
		if regiments[id]["owner"] == PLAYER:
			n += 1
	return n


func roll(dice: String) -> int:
	var parts := dice.split("d")
	var count := int(parts[0])
	var sides := int(parts[1])
	var total := 0
	for i in count:
		total += rng.randi_range(1, sides)
	return total


func log_line(text: String) -> void:
	chronicle.append(text)
	logged.emit(text)


func _clamp(key: String) -> void:
	var scales: Array = data.rules.get("scales_0_100", [])
	if scales.has(key):
		stats[key] = clampf(stat(key), 0.0, 100.0)
	elif key in ["army", "population", "mercenaries", "training"]:
		stats[key] = maxf(stat(key), 0.0)


func _event_triggers(ev: Dictionary) -> bool:
	for t: Dictionary in ev.get("triggers", []):
		if _trigger_matches(t):
			return true
	return false


func _trigger_matches(t: Dictionary) -> bool:
	if t.has("year_from") and year < int(t["year_from"]):
		return false
	if t.has("year_to") and year > int(t["year_to"]):
		return false
	if t.has("characters") and not (t["characters"] as Array).has(character.get("id", "")):
		return false
	for f: String in t.get("flags_required", []):
		if not flags.has(f):
			return false
	for f: String in t.get("flags_forbidden", []):
		if flags.has(f):
			return false
	if not _conditions_all(t.get("conditions", [])):
		return false
	var any_list: Array = t.get("conditions_any", [])
	if not any_list.is_empty():
		var any_ok := false
		for c: Array in any_list:
			if _condition(c):
				any_ok = true
		if not any_ok:
			return false
	if t.has("chance"):
		var ch: Dictionary = t["chance"]
		if roll(str(ch.get("dice", "1d6"))) > int(ch.get("max", 1)):
			return false
	return true


func _conditions_all(list: Array) -> bool:
	for c: Array in list:
		if not _condition(c):
			return false
	return true


func _condition(c: Array) -> bool:
	var value := stat(str(c[0]))
	var target := float(c[2])
	match str(c[1]):
		">=":
			return value >= target
		">":
			return value > target
		"<=":
			return value <= target
		"<":
			return value < target
		"==":
			return is_equal_approx(value, target)
	return false
