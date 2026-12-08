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
const SEASONS := ["winter", "spring", "summer", "autumn"]
const SEASON_NAMES := ["Зима", "Весна", "Літо", "Осінь"]
const RIVAL := "rival"

var data: GameData
var rng := RandomNumberGenerator.new()

var stats: Dictionary = {}
var flags: Dictionary = {}
var year: int = 0
## Сезон: 0 зима, 1 весна, 2 літо, 3 осінь (рік починається взимку).
var season: int = 3
## Скільки сезонів-ходів зіграно.
var season_turns: int = 0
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
## Групи взаємовиключних подій (поле group): з кожної групи буває лише одна подія за гру.
var fired_groups: Dictionary = {}
## Тимчасові прапорці «пам'яті» про нещодавні рішення: прапорець -> останній рік дії.
## truce_<держава> — перемир'я: її ворожі події не стаються; grudge_<держава> — образа:
## її пропозиції не приходять (див. event_conflict).
var timed_flags: Dictionary = {}
## Колода звісток (data/news.json, NewsDeck): id картки -> рік, коли її витягли;
## тег -> рік останньої картки з цим тегом.
var news_discard: Dictionary = {}
var news_tags: Dictionary = {}
var repeat_next_year: Array = []
var pending_split: bool = false
var rival_character: Dictionary = {}
var rival_army: float = 0.0
## Скільки полків мав суперник одразу після розколу (для унії силою).
var initial_rival_regiments: int = 0
## Суперник як сторона (0.6): скарбниця, стратегія (rules.two_banks.rival_side.strategies),
## похід на наш полк, що чекає наступного сезону, і що він зробив цього сезону.
var rival_money: float = 0.0
var rival_strategy: String = ""
var pending_rival_attack: String = ""
var rival_moves: Array = []
## Полки суперника, здобуті походом (шлях «Булава і шабля»), і яким шляхом прийшла унія.
var captured_by_force: int = 0
## Скільки сезонів поспіль козацтво, чернь і Січ тримаються високо (шлях «Гетьман черні»).
var black_seasons: int = 0
var union_path: String = ""
## id події -> рік, коли вона була востаннє (для cooldown).
var last_fired: Dictionary = {}
## Підсумок останнього бою (для інтерфейсу й тестів).
var last_battle: Dictionary = {}
## Рахунок кожної війни (перемоги +, поразки −) і рік її початку (data/diplomacy.json).
var war_score: Dictionary = {}
var war_started: Dictionary = {}
## Мета війни, яку обрав гетьман: держава → ключ war_goals (data/diplomacy.json).
var war_goal: Dictionary = {}
## Листи наступного року: оголошення війн і звістки з-за Дніпра.
var pending_war_news: Array = []
var rival_news: Dictionary = {}
## Полки, що збунтувалися цього року (лист наступного року).
var pending_rebellions: Array = []
var low_estate_years: int = 0
var per_year_bonus: Dictionary = {}
## Особиста мета гетьмана: "" — триває, "done" — досягнуто, "failed" — час минув.
var goal_state: String = ""
## Лист про досягнуту мету (наступного року).
var goal_news: Dictionary = {}
## Додаткові очки влади (нагорода за мету).
var bonus_power_points: int = 0
## Показники наприкінці кожного року (графік у «Літописі»).
var history: Array = []
## Держави, з якими цього року були посольства чи подарунки (дружба без них холоне).
var contacted: Dictionary = {}
## Договір → рік останнього прохання партнера (обов'язки за договором).
var treaty_request_year: Dictionary = {}
var game_over: bool = false
var victory: bool = false
var result_title: String = ""
var result_text: String = ""
var chronicle: PackedStringArray = []


func _init(game_data: GameData) -> void:
	data = game_data


# ---------------------------------------------------------------- збереження

## Поля, які не зберігаємо: дані гри завантажуються окремо, генератор — через стан.
const SAVE_SKIP := ["data", "rng"]


## Увесь стан партії як словник (для файлу збереження).
func to_save() -> Dictionary:
	var state: Dictionary = {}
	for prop: Dictionary in get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var n := str(prop["name"])
		if n in SAVE_SKIP:
			continue
		var v: Variant = get(n)
		state[n] = v.duplicate(true) if (typeof(v) == TYPE_DICTIONARY or typeof(v) == TYPE_ARRAY) else v
	state["_rng_seed"] = rng.seed
	state["_rng_state"] = rng.state
	return state


## Відновити партію зі словника to_save().
func load_save(state: Dictionary) -> void:
	for n: String in state:
		if n.begins_with("_"):
			continue
		if n in self and not n in SAVE_SKIP:
			set(n, state[n])
	rng.seed = int(state.get("_rng_seed", 0))
	rng.state = int(state.get("_rng_state", 0))
	changed.emit()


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
	season = SEASONS.find(str(_season_rules().get("start", "autumn")))
	season_turns = 0
	character = data.character(character_id)
	capital_id = capital
	var capital_data := data.regiment(capital)
	player_bank = str(capital_data.get("bank", "right"))
	regiments.clear()
	for r: Dictionary in data.regiments:
		regiments[r["id"]] = {"owner": PLAYER, "ruin": int(r["ruin"]), "loyalty": int(r["loyalty"]), "rebel": false}
	per_year_bonus = (character.get("per_year", {}) as Dictionary).duplicate()
	flags["pereiaslav"] = true
	apply_effects(character.get("bonuses", {}))
	stats["morale"] = float(stats.get("morale", 50)) + float(character.get("morale", 0))
	var capital_bonus: Dictionary = capital_data.get("capital_bonus", {})
	for key: String in capital_bonus:
		if key.ends_with("_per_year"):
			var base := key.trim_suffix("_per_year")
			per_year_bonus[base] = float(per_year_bonus.get(base, 0)) + float(capital_bonus[key])
		else:
			apply_effects({key: capital_bonus[key]})
	_year_start()
	log_line("[b]%d.[/b] %s бере булаву. Столиця — %s (%s полк)." % [year, character.get("name", "?"), capital_data.get("city", "?"), capital_data.get("name", "?")])
	begin_year()


# ---------------------------------------------------------------- рік

## Сезон: id ("winter"…), назва й підпис дати «Осінь 1657».
func season_id() -> String:
	return SEASONS[season]


func season_name() -> String:
	return SEASON_NAMES[season]


func date_label() -> String:
	return "%s %d" % [season_name(), year]


func _season_rules() -> Dictionary:
	return data.rules.get("seasons", {})


## Частка річної зміни, що припадає на цей сезон (rules.seasons.shares, типово 1/4).
func season_share(key: String, label: String = "", s: int = -1) -> float:
	var shares: Dictionary = _season_rules().get("shares", {})
	var arr: Array = shares.get("%s/%s" % [key, label], shares.get(key, []))
	if arr.size() != 4:
		return 0.25
	return float(arr[season if s < 0 else s])


## Множник сезону для чогось (rules.seasons.mult.<what>), типово 1.
func season_mult(what: String) -> float:
	var arr: Array = (_season_rules().get("mult", {}) as Dictionary).get(what, [])
	return float(arr[season]) if arr.size() == 4 else 1.0


## Очки влади цього сезону: річний запас ділиться на 4 сезони.
func season_power_points() -> int:
	var per_year := roundi((int(character.get("power_points", 3)) + bonus_power_points) * float(_season_rules().get("pp_year_mult", 1.0)))
	var k := season
	return int(floor(per_year * (k + 1) / 4.0)) - int(floor(per_year * k / 4.0))


## Що оновлюється раз на рік (на початку зими, і на старті партії).
func _year_start() -> void:
	tension_brake_used = 0
	actions_used.clear()
	contacted.clear()


## Сумісність: старий «рік» — тепер один сезон.
func begin_year() -> void:
	begin_season()


func begin_season() -> void:
	var carry := mini(power_points, int(_season_rules().get("carry_max", 2)))
	power_points = carry + season_power_points()
	var new_year := season == 0
	if new_year:
		_year_start()
	event_queue.clear()
	if pending_split:
		event_queue.append(data.event("split"))
	for p: String in pending_war_news:
		event_queue.append(_war_declared_event(p))
	pending_war_news.clear()
	_queue_war_events()
	if season == int(_season_rules().get("treaty_requests_season", 2)):
		_queue_treaty_requests()
	if not goal_news.is_empty():
		event_queue.append(goal_news)
		goal_news = {}
	if not rival_news.is_empty():
		event_queue.append(rival_news)
		rival_news = {}
	for rid: String in pending_rebellions:
		if regiments.has(rid) and bool(regiments[rid].get("rebel", false)):
			event_queue.append(_rebellion_event(rid))
	pending_rebellions.clear()
	if new_year:
		_figures_year()
		_rival_death_check()
		_expire_timed_flags()
	if pending_rival_attack != "":
		if split_active() and is_controlled(pending_rival_attack):
			event_queue.append(_rival_attack_event(pending_rival_attack))
		pending_rival_attack = ""
	var forced := repeat_next_year.duplicate() if new_year else []
	if new_year:
		repeat_next_year.clear()
	var situational: Array = []
	for ev: Dictionary in data.events:
		var id: String = ev["id"]
		if id == "split":
			continue
		# Подія не з'являється, якщо суперечить стану гри (див. event_conflict).
		if event_conflict(ev) != "" or not _has_available_option(ev):
			continue
		if forced.has(id):
			event_queue.append(ev)
			continue
		if bool(ev.get("once", false)) and fired_once.has(id):
			continue
		# Кожна подія — не частіше разу на рік і лише у своєму сезоні (поле season).
		if last_fired.has(id) and (year - int(last_fired[id]) < maxi(int(ev.get("cooldown", 0)), 1)):
			continue
		if not event_in_season(ev):
			continue
		if not _event_triggers(ev):
			continue
		if bool(ev.get("mandatory", false)):
			event_queue.append(ev)
		else:
			situational.append(ev)
	# Ситуативні події: у середньому дві на рік, розкидані по сезонах.
	var picks := 0
	var chance := float(_season_rules().get("situational_chance", 0.5))
	var max_per := int(_season_rules().get("situational_max", 1))
	while picks < max_per and not situational.is_empty() and rng.randf() < chance:
		var pick := rng.randi_range(0, situational.size() - 1)
		event_queue.append(situational[pick])
		situational.remove_at(pick)
		picks += 1
	_prune_queue()
	_queue_news()
	changed.emit()


## Звістки ходу з колоди (data/news.json): один лист без вибору в кінці черги,
## після листів, що вимагають рішення.
func _queue_news() -> void:
	var letter := NewsDeck.news_letter(self)
	if not letter.is_empty():
		event_queue.append(letter)


## Чи може подія статися в цьому сезоні: поле season (рядок або список) у data/events.json.
## Без поля — у будь-якому сезоні.
func event_in_season(ev: Dictionary) -> bool:
	if not ev.has("season"):
		return true
	var v: Variant = ev["season"]
	if typeof(v) == TYPE_ARRAY:
		return (v as Array).has(season_id())
	return str(v) == season_id()


func phase() -> String:
	if game_over:
		return "over"
	if not event_queue.is_empty():
		return "events"
	return "orders"


func current_event() -> Dictionary:
	return event_queue[0] if not event_queue.is_empty() else {}


## Сумісність: «Завершити рік» тепер завершує сезон.
func end_year() -> void:
	end_turn()


## Кінець сезону: сезонна частка річних змін, напруга, а наприкінці осені — річні справи.
func end_turn() -> void:
	if game_over or not event_queue.is_empty():
		return
	var rules := data.rules
	var report: PackedStringArray = []
	var split := flags.has("split")
	var year_end := season == 3

	# (а)–(д) єдність, гроші, населення, Січ, податок, особисті й договірні зміни — частка сезону.
	# Ті самі числа показує прогноз (season_parts), тож гравець бачить їх заздалегідь.
	var parts := season_parts()
	for key: String in parts:
		for p: Array in parts[key]:
			add_stat(key, float(p[1]))
	report.append("єдність %+d" % roundi(_sum_parts(parts.get("unity", []))))
	report.append("скарбниця %+.1f" % _sum_parts(parts.get("money", [])))
	if year_end and not active_wars().is_empty():
		add_stat("war_years", 1)

	# (е) напруга до розколу або опір суперника після — по чверті річної на сезон
	var tension_rules: Dictionary = rules.get("tension", {})
	var q := season_share("tension")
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
			add_stat("tension", grow * q)
			if year >= int(tension_rules.get("check_from", 1659)) and stat("tension") >= float(tension_rules.get("threshold", 60)):
				pending_split = true
	elif not flags.has("united"):
		var rival_rules: Dictionary = rules.get("rival", {})
		var resistance := float(rival_rules.get("resistance", -3))
		if flags.has("andrusovo"):
			resistance *= 2.0  # Андрусівський поділ закріпив берег за сусідами
		if patron_won_over():
			resistance *= float((data.diplomacy.get("rival_ai", {}) as Dictionary).get("patron_friend_resistance_mult", 0.0))
		add_stat("other_bank", resistance * season_share("other_bank", "опір"))
		if rng.randf() < float(rival_rules.get("army_growth_chance", 0.333)) * season_share("rival_army"):
			rival_army += 1.0

	if flags.has("crimea_alliance") and stat("crimea") < 40:
		flags.erase("crimea_alliance")
		log_line("Хан розірвав союз: орда знову дивиться на наші полки як на здобич.")
	if season == int(_season_rules().get("war_declare_season", 0)):
		_ai_declare_wars()
	if split and not flags.has("united"):
		var bl: Dictionary = (_tb().get("paths", {}) as Dictionary).get("black", {})
		if minf(stat("cossacks"), minf(stat("commoners"), stat("sich"))) >= float(bl.get("need", 70)):
			black_seasons += 1
		else:
			black_seasons = 0
		_rival_season()
		_sway_check()
	if year_end:
		_regiments_year()
		if split and not flags.has("united"):
			_rival_turn()
	log_line("[b]%s:[/b] %s." % [date_label(), ", ".join(report)])

	if year_end:
		_check_goal()
		history.append({"year": year, "unity": stat("unity"), "money": stat("money"), "tension": -1.0 if flags.has("split") else stat("tension"),
			"other_bank": stat("other_bank") if flags.has("split") else -1.0, "regiments": controlled_count()})
	if _check_defeat():
		changed.emit()
		return
	season_turns += 1
	season += 1
	if season > 3:
		season = 0
		year += 1
		turn += 1
		if turn > max_turns:
			_finish()
			changed.emit()
			return
	begin_season()


# ---------------------------------------------------------------- гетьман: правила, власні розпорядження, мета

## Особливе правило гетьмана з data/characters.json (rules) або типове значення.
func char_rule(key: String, default_value: Variant) -> Variant:
	return (character.get("rules", {}) as Dictionary).get(key, default_value)


## Чи бачить гравець розпорядження: власні дії інших гетьманів сховано.
func action_visible(a: Dictionary) -> bool:
	var only: Array = a.get("characters", [])
	return only.is_empty() or only.has(str(character.get("id", "")))


## У якій вкладці розпорядження: до розколу дії «з іншим берегом» — внутрішня політика.
func action_window(a: Dictionary) -> String:
	if a.has("window_before_split") and not flags.has("split"):
		return str(a["window_before_split"])
	return str(a.get("window", ""))


## Чи має розпорядження сенс зараз узагалі: без розколу немає полків суперника,
## без війни — миру й походів, без бунту — придушення. Такі дії не показуємо зовсім.
## (Брак грошей чи очок влади — інше: такі дії видно, але кнопка неактивна з причиною.)
func action_relevant(a: Dictionary) -> bool:
	if not action_visible(a):
		return false
	var split_now := flags.has("split") and not flags.has("united")
	if bool(a.get("only_after_split", false)) and not split_now:
		return false
	if action_power(a) == "other_bank" and not split_now and not a.has("window_before_split"):
		return false
	match str(a.get("target", "")):
		"rival_regiment":
			return split_now and rival_regiment_count() > 0
		"rebel_regiment":
			return _count_where("rebel") > 0
		"occupied_regiment":
			return _count_where("occupied") > 0
		"war_power":
			return not active_wars().is_empty()
	return true


## Держава, з чиєї картки віддають розпорядження (порожньо — не дипломатичне).
## "all" — до всіх дворів одразу (картка Гетьманщини).
func action_power(a: Dictionary) -> String:
	return str(a.get("power", ""))


## Скільки очок влади коштує дія (перше посольство Виговського щороку — безкоштовно).
func action_pp(a: Dictionary) -> int:
	var pp := int(a.get("pp", 0))
	if str(a.get("special", "")) in ["embassy", "embassy_honor"] and int(actions_used.get("_free_embassy", 0)) < int(char_rule("free_embassy_per_year", 0)):
		return 0
	return pp


## Сезонна поправка розпорядження (rules.seasons.actions.<id>.<сезон>):
## money_mult, effects (додаткові наслідки), note (пояснення для гравця).
func season_action_mod(a: Dictionary) -> Dictionary:
	var by_id: Dictionary = (_season_rules().get("actions", {}) as Dictionary).get(str(a.get("id", "")), {})
	return by_id.get(season_id(), {})


## Рядок про сезон для кнопки розпорядження (порожньо — сезон не впливає).
func season_action_note(a: Dictionary) -> String:
	var m := season_action_mod(a)
	return ("%s: %s" % [season_name(), m["note"]]) if m.has("note") else ""


func action_money(a: Dictionary) -> float:
	var money := float(a.get("money", 0)) * float(season_action_mod(a).get("money_mult", 1.0))
	if str(a.get("special", "")) == "rebuild":
		money *= float(char_rule("rebuild_cost_mult", 1.0))
	return money


## Січовики, що йдуть у бій за кошовим (Сірко), коли Січ дружня.
func sich_army() -> float:
	if stat("sich") >= 50.0:
		return float(char_rule("sich_army", 0))
	return 0.0


## Скільки відносин з іншим берегом треба для унії (Дорошенкові менше).
func union_relations_needed() -> float:
	return float(char_rule("union_relations", (data.rules.get("union", {}) as Dictionary).get("relations", 65)))


## Похід Сірка на Крим: 2d6 + Січ/20 ≥ 8.
func _crimea_raid() -> void:
	if roll("2d6") + stat("sich") / 20.0 >= 8.0:
		var loot := float(rng.randi_range(8, 15))
		add_stat("money", loot)
		add_stat("morale", 5)
		add_stat("crimea", -10)
		add_stat("crimea_raids", 1)
		log_line("Похід на Крим удався: запорожці взяли здобич (%d тис. зл.) і визволили бранців." % roundi(loot))
	else:
		add_stat("army", -2)
		add_stat("morale", -5)
		add_stat("crimea", -5)
		log_line("Похід на Крим не вдався: орда перестріла запорожців у степу.")


## Стан особистої мети: [[умова, виконано], ...] для інтерфейсу.
func goal_progress() -> Array:
	var goal: Dictionary = character.get("goal", {})
	var out: Array = []
	if goal.is_empty():
		return out
	for f: String in goal.get("flags_required", []):
		out.append([_goal_flag_name(f), flags.has(f)])
	for c: Array in goal.get("conditions", []):
		out.append(["%s %s %d (зараз %d)" % [data.stat_name(str(c[0])).get_slice(",", 0), str(c[1]).replace(">=", "≥").replace("<=", "≤"), roundi(float(c[2])), roundi(stat(str(c[0])))], _condition(c)])
	for e: String in goal.get("not_fired", []):
		out.append(["без події «%s»" % str(data.event(e).get("title", e)), not fired_once.has(e)])
	if goal.has("year_from"):
		out.append(["дожити до %d року (зараз %d)" % [int(goal["year_from"]), year], year >= int(goal["year_from"])])
	if goal.has("by_year"):
		out.append(["встигнути до кінця %d року" % int(goal["by_year"]), year <= int(goal["by_year"])])
	return out


func _goal_flag_name(f: String) -> String:
	match f:
		"united":
			return "унія обох берегів"
	var t: Dictionary = (data.diplomacy.get("treaties", {}) as Dictionary).get(f, {})
	if not t.is_empty():
		return "чинний договір «%s»" % str(t.get("title", f)).get_slice(" (", 0)
	return f


func _check_goal() -> void:
	var goal: Dictionary = character.get("goal", {})
	if goal.is_empty() or goal_state != "":
		return
	if goal.has("by_year") and year > int(goal["by_year"]):
		goal_state = "failed"
		log_line("Особисту мету «%s» не досягнуто: час минув." % goal.get("title", ""))
		return
	for item: Array in goal_progress():
		if not bool(item[1]):
			return
	goal_state = "done"
	apply_effects(goal.get("reward", {}))
	for key: String in (goal.get("reward_per_year", {}) as Dictionary):
		per_year_bonus[key] = float(per_year_bonus.get(key, 0)) + float(goal["reward_per_year"][key])
	bonus_power_points += int(goal.get("reward_power_points", 0))
	log_line("[b]Мету досягнуто: %s![/b] %s" % [goal.get("title", ""), goal.get("reward_text", "")])
	goal_news = {
		"id": "goal_done", "kind": "special", "title": "Мету досягнуто: %s" % goal.get("title", ""),
		"letter": {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "chancery"},
		"text": "Ясновельможний гетьмане! %s Нагорода: %s" % [goal.get("text", ""), goal.get("reward_text", "")],
		"options": [{"text": "Слава гетьманові!", "effects": {}}],
	}


## Щорічні зміни, які end_year застосує напевно, без кубиків:
## показник -> [[причина, зміна], ...]. Нульові зміни пропущено.
func year_parts() -> Dictionary:
	var rules := data.rules
	var parts := {}
	var split := flags.has("split")
	var w := 0.0
	var weights: Dictionary = rules.get("estate_weights", {})
	for estate: String in weights:
		w += float(weights[estate]) * stat(estate)
	_part(parts, "unity", "настрій станів", roundi((w - 50.0) / 5.0))
	var decline := int(rules.get("unity_decline_after_split", 5)) if split else int(rules.get("unity_decline", 3))
	_part(parts, "unity", "Руїна" + (" після розколу" if split else ""), -decline)
	_part(parts, "unity", "ім'я гетьмана", -float(char_rule("unity_decline_delta", 0)))
	var inc := income_breakdown()
	var money_names := {"taxes": "податки з полків", "base": "митá й оренди", "upkeep": "утримання полків",
		"mercenaries": "найманці", "war": "війни", "treaties": "договори", "relations": "дружба держав"}
	for k: String in money_names:
		_part(parts, "money", str(money_names[k]), float(inc.get(k, 0)))
	var muster: Dictionary = rules.get("army_muster", {})
	var regs := controlled_count()
	var room := float(muster.get("cap_per_regiment", 2.5)) * regs - stat("army")
	_part(parts, "army", "козаки з полків", clampf(float(muster.get("per_regiment", 0.3)) * regs, 0.0, maxf(room, 0.0)))
	var at_war := not active_wars().is_empty()
	var pop_change := -float(rules.get("population_loss_war", 0.03)) if at_war else float(rules.get("population_growth_peace", 0.01))
	_part(parts, "population", "війна" if at_war else "мирний приріст", stat("population") * pop_change)
	_part(parts, "sich", "Січ віддаляється від гетьмана", float(char_rule("sich_drift", rules.get("sich_drift", -4))))
	var tax_info: Dictionary = (rules.get("tax_rates", {}) as Dictionary).get(tax_rate, {})
	_part(parts, "commoners", "податок «%s»" % str(tax_info.get("name", tax_rate)), float(tax_info.get("commoners", 0)))
	if flags.has("voevody"):
		_part(parts, "commoners", "московські воєводи", -2.0)
	for key: String in per_year_bonus:
		_part(parts, key, "гетьман і столиця", float(per_year_bonus[key]))
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in active_treaties():
		var per_year: Dictionary = treaties[t].get("per_year", {})
		for key: String in per_year:
			_part(parts, key, str(treaties[t].get("title", t)).get_slice(" (", 0), float(per_year[key]))
	_relation_parts(parts)
	return parts


## Зміни цього сезону: річні статті year_parts, помножені на частку сезону.
func season_parts() -> Dictionary:
	var parts := year_parts()
	var out := {}
	for key: String in parts:
		for p: Array in parts[key]:
			var v := float(p[1]) * season_share(key, str(p[0]))
			if absf(v) >= 0.01:
				_part(out, key, str(p[0]), v)
	return out


## Як щороку змінюються відносини з державами і що дають дружба й ворожнеча.
func _relation_parts(parts: Dictionary) -> void:
	var rr: Dictionary = data.diplomacy.get("relation_rules", {})
	var rivals: Dictionary = data.diplomacy.get("rivals", {})
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	var kinds: Array = rr.get("rival_treaty_kinds", [])
	for t: String in active_treaties():
		if not kinds.is_empty() and not kinds.has(str(treaties[t].get("kind", ""))):
			continue
		var partner := treaty_partner(t)
		for r: String in rivals.get(partner, []):
			if not at_war(r) and stat(r) > float(rr.get("rival_treaty_floor", 40)):
				_part(parts, r, "договір «%s»" % str(treaties[t].get("title", t)).get_slice(" (", 0), float(rr.get("rival_treaty_per_year", -2)))
	for enemy: String in active_wars():
		for p: String in rivals.get(enemy, []):
			if not at_war(p):
				_part(parts, p, "спільний ворог: %s" % data.powers.get(enemy, enemy), float(rr.get("common_enemy_per_year", 1)))
	for p: String in rivals:
		if p.begins_with("_"):
			continue
		if stat(p) > float(rr.get("cooling_above", 60)) and not contacted.has(p) and not at_war(p):
			_part(parts, p, "без посольств дружба холоне", float(rr.get("cooling", -1)))
	var fx: Dictionary = data.diplomacy.get("relation_effects", {})
	for p: String in fx:
		if p.begins_with("_"):
			continue
		var e := relation_effect(p)
		if e.is_empty():
			continue
		var label := "%s: %s" % [str(data.powers.get(p, p)), "дружба" if e.get("kind") == "friend" else "ворожнеча"]
		for key: String in (e.get("per_year", {}) as Dictionary):
			if key != "money":  # гроші — у income_breakdown (стаття «relations»)
				_part(parts, key, label, float(e["per_year"][key]))


## Чинний наслідок відносин з державою: {kind: friend/hostile, per_year, text} або порожньо.
func relation_effect(p: String) -> Dictionary:
	var fx: Dictionary = (data.diplomacy.get("relation_effects", {}) as Dictionary).get(p, {})
	if fx.is_empty():
		return {}
	var friend: Dictionary = fx.get("friend", {})
	if not friend.is_empty() and stat(p) >= float(friend.get("from", 70)) and not at_war(p):
		var r := friend.duplicate()
		r["kind"] = "friend"
		return r
	var hostile: Dictionary = fx.get("hostile", {})
	if not hostile.is_empty() and (stat(p) < float(hostile.get("below", 25)) or at_war(p)):
		var r2 := hostile.duplicate()
		r2["kind"] = "hostile"
		return r2
	return {}


## «дружба», «холод»… за data/diplomacy.json relation_levels.
func relation_level(p: String) -> String:
	for pair: Array in data.diplomacy.get("relation_levels", []):
		if stat(p) >= float(pair[0]):
			return str(pair[1])
	return ""


## Прогноз кінця року: year_parts і ще те, що залежить від кубиків чи полків
## (напруга в середньому, опір суперника, окуповані й бунтівні полки).
func forecast() -> Dictionary:
	var parts := season_parts()
	var q := season_share("tension")
	var rules := data.rules
	var tension_rules: Dictionary = rules.get("tension", {})
	if not flags.has("split"):
		if year <= int(tension_rules.get("check_to", 1663)):
			_part(parts, "tension", "ворожнеча берегів (у середньому)", (float(tension_rules.get("per_year", 10)) + 7.0) * q)
			_part(parts, "tension", "гетьман", float(character.get("tension_per_year", 0)) * q)
			var low_unity: Dictionary = tension_rules.get("accel_low_unity", {})
			var unity_after := stat("unity") + _sum_parts(parts.get("unity", []))
			if unity_after < float(low_unity.get("below", 40)):
				_part(parts, "tension", "низька єдність", float(low_unity.get("add", 4)) * q)
			var low_st: Dictionary = tension_rules.get("accel_low_starshyna", {})
			if stat("starshyna") < float(low_st.get("below", 30)):
				_part(parts, "tension", "невдоволена старшина", float(low_st.get("add", 3)) * q)
	elif not flags.has("united"):
		var resistance := float(rules.get("rival", {}).get("resistance", -3))
		if flags.has("andrusovo"):
			resistance *= 2.0
		if patron_won_over():
			resistance *= float((data.diplomacy.get("rival_ai", {}) as Dictionary).get("patron_friend_resistance_mult", 0.0))
		_part(parts, "other_bank", "опір гетьмана з-за Дніпра" if not patron_won_over() else "опір гетьмана з-за Дніпра (покровитель на нашому боці)", resistance * season_share("other_bank", "опір"))
	if season != 3:
		return parts
	var rr: Dictionary = rules.get("regiment_status", {})
	_part(parts, "unity", "окуповані полки", float(rr.get("occupied_unity", -1)) * _count_where("occupied"))
	_part(parts, "unity", "бунтівні полки", float(rr.get("rebel_unity", -2)) * _count_where("rebel"))
	return parts


## Підсумок прогнозу для показника з урахуванням меж 0–100.
func forecast_change(key: String, parts: Dictionary = {}) -> float:
	var p := parts if not parts.is_empty() else forecast()
	var raw := _sum_parts(p.get(key, []))
	var scales: Array = data.rules.get("scales_0_100", [])
	if scales.has(key):
		return clampf(stat(key) + raw, 0.0, 100.0) - stat(key)
	if key == "population":
		return maxf(stat(key) + raw, 0.0) - stat(key)
	return raw


## Попередження про втрату булави: порожньо, якщо загрози немає.
func deposition_warning() -> String:
	var floor_value := float(data.rules.get("defeat", {}).get("estate_floor", 10))
	var low: PackedStringArray = []
	for key in ["starshyna", "cossacks"]:
		if stat(key) < floor_value:
			low.append("%s %d" % [data.stat_name(key), roundi(stat(key))])
	if not low.is_empty():
		if low_estate_years >= 1:
			return "Останнє попередження: %s нижче %d уже другий рік. Якщо не підняти до кінця року, вас скинуть." % [", ".join(low), int(floor_value)]
		return "%s нижче %d. Якщо так буде два роки поспіль, старшина й козацтво скинуть гетьмана." % [", ".join(low), int(floor_value)]
	var near: PackedStringArray = []
	for key in ["starshyna", "cossacks"]:
		if stat(key) < floor_value + 10.0:
			near.append("%s %d" % [data.stat_name(key), roundi(stat(key))])
	if not near.is_empty():
		return "%s ремствує. Нижче %d два роки поспіль — втрата булави." % [", ".join(near), int(floor_value)]
	return ""


func _part(parts: Dictionary, key: String, label: String, value: float) -> void:
	if absf(value) < 0.05:
		return
	if not parts.has(key):
		parts[key] = []
	(parts[key] as Array).append([label, value])


static func _sum_parts(list: Array) -> float:
	var total := 0.0
	for p: Array in list:
		total += float(p[1])
	return total


# ---------------------------------------------------------------- події

func option_available(ev: Dictionary, index: int) -> bool:
	var options: Array = ev.get("options", [])
	if index < 0 or index >= options.size():
		return false
	var opt: Dictionary = options[index]
	if not _conditions_all(opt.get("requires", [])):
		return false
	if opt.has("requires_war_score") and not _war_score_ok(opt["requires_war_score"]):
		return false
	for f: String in opt.get("requires_flags_absent", []):
		if flags.has(f):
			return false
	if bool(opt.get("requires_union", false)):
		for ok: bool in union_conditions().values():
			if not ok:
				return false
	if option_conflict(opt) != "":
		return false
	return true


## Чому варіант у листі недоступний (порожньо — доступний).
func option_block_reason(ev: Dictionary, index: int) -> String:
	if option_available(ev, index):
		return ""
	var opt: Dictionary = (ev.get("options", []) as Array)[index]
	var parts: PackedStringArray = []
	for c: Array in opt.get("requires", []):
		if not _condition(c):
			parts.append("%s %s %s (зараз %d)" % [data.stat_name(str(c[0])), str(c[1]).replace(">=", "≥").replace("<=", "≤"), str(roundi(float(c[2]))), roundi(stat(str(c[0])))])
	if opt.has("requires_war_score") and not _war_score_ok(opt["requires_war_score"]):
		var rw: Array = opt["requires_war_score"]
		parts.append("рахунок війни ≥ %d %% (зараз %d %%)" % [int(rw[1]), war_score_of(str(rw[0]))])
	for f: String in opt.get("requires_flags_absent", []):
		if flags.has(f):
			parts.append("уже використано за цю гру")
	var conflict := option_conflict(opt)
	if conflict != "":
		parts.append(conflict)
	if bool(opt.get("requires_union", false)):
		var names := union_condition_names()
		var cond := union_conditions()
		for k: String in cond:
			if not cond[k]:
				parts.append(str(names.get(k, k)))
	if conflict != "" and parts.size() == 1:
		return "Недоступно: " + conflict
	return "Недоступно: потрібно " + "; ".join(parts) if not parts.is_empty() else "Недоступно."


func choose_option(index: int) -> void:
	var ev := current_event()
	if ev.is_empty() or not option_available(ev, index):
		return
	var opt: Dictionary = (ev["options"] as Array)[index]
	event_queue.pop_front()
	match str(ev["id"]):
		"battle":
			_resolve_battle(ev, index)
			_prune_queue()  # бій міг змінити полки чи завершити війну
			changed.emit()
			return
		"battle_report":
			changed.emit()
			return
		"news":
			NewsDeck.log_letter(self, ev)
			apply_effects(opt.get("effects", {}))
			_prune_queue()  # звістка могла змінити полки чи показники
			changed.emit()
			return
	fired_once[ev["id"]] = true
	last_fired[ev["id"]] = year
	if ev.has("group"):
		fired_groups[str(ev["group"])] = ev["id"]
	log_line("[b]%s.[/b] Рішення: %s." % [fill(str(ev.get("title", ""))), fill(str(opt.get("text", "")))])
	apply_effects(opt.get("effects", {}))
	for f: String in opt.get("set_flags", []):
		set_flag(f)
	for f: String in opt.get("clear_flags", []):
		clear_flag(f)
	for f: String in (opt.get("set_timed_flags", {}) as Dictionary):
		set_timed_flag(f, int(opt["set_timed_flags"][f]))
	if opt.has("chance_flags"):
		var cf: Dictionary = opt["chance_flags"]
		if rng.randf() < float(cf.get("chance", 0.5)):
			for f: String in cf.get("flags", []):
				set_flag(f)
	if opt.has("battle"):
		event_queue.push_front(battle_event(opt["battle"], fill(str(ev.get("title", "")))))
	if opt.has("repeat_next_year_chance") and rng.randf() < float(opt["repeat_next_year_chance"]):
		repeat_next_year.append(ev["id"])
	match str(opt.get("special", "")):
		"split":
			_apply_split(float(opt.get("other_bank", 30)))
		"union_council":
			_union_council()
		"deposition_risk":
			if roll("1d6") == 1:
				_lose("Раду зі скинення скликано", "Старшина зібрала раду й позбавила вас булави.")
		"peace":
			_make_peace(str(opt.get("power", "")), bool(opt.get("return_land", true)), str(opt.get("terms", "")))
		"continue_war":
			set_timed_flag("peace_refused_" + str(opt.get("power", "")), 2)
		"war_goal":
			war_goal[str(opt.get("power", ""))] = str(opt.get("goal", ""))
		"peace_try":
			event_queue.push_front(peace_terms_event(str(opt.get("power", "")), "ask"))
		"treaty_refuse":
			var t := str(opt.get("treaty", ""))
			if flags.has(t) and stat(treaty_partner(t)) < float(_treaty_rule("break_below", 30)):
				flags.erase(t)
				log_line("Ображений відмовою, партнер розірвав договір «%s»." % data.diplomacy["treaties"][t].get("title", t))
	if ev["id"] == "split" and not flags.has("split"):
		pending_split = false
	_prune_queue()
	changed.emit()


## Лист обозного перед боєм. Бій іде до трьох раундів (data/battles.json): у кожному
## гравець обирає тактику, розвідка доносить, що готує ворог, лінія бою зсувається.
func battle_event(b: Dictionary, title: String) -> Dictionary:
	var battle := b.duplicate(true)
	var enemy := rival_army if str(b.get("enemy", "")) == "rival" else float(b.get("enemy", 10))
	enemy *= float(b.get("fortress_mult", 1.0))
	battle["enemy_value"] = enemy
	var treaty_allies := treaty_allies_for(str(b.get("enemy_side", "")))
	var ally := float(b.get("ally", 0)) + float(treaty_allies.get("total", 0))
	battle["ally"] = ally
	battle["allies_by"] = treaty_allies.get("by", {})
	battle["terrain"] = battle_terrain(battle)
	battle["round"] = 1
	battle["line"] = 0.0
	battle["our_losses"] = 0.0
	battle["enemy_losses"] = 0.0
	battle["history"] = []
	battle["title"] = title
	battle["enemy_plan"] = _enemy_tactic(battle)
	battle["intel"] = _scout(battle)
	return _battle_round_event(battle)


## Місцевість бою: полк, де б'ються, або чужі землі; фортеця — коли захищаємо фортечний полк.
func battle_terrain(b: Dictionary) -> String:
	var t: Dictionary = data.battles.get("terrain", {})
	for key in ["target", "retake", "gain_regiment", "suppress"]:
		var rid := str(b.get(key, ""))
		if rid != "" and regiments.has(rid):
			return str((t.get("regiments", {}) as Dictionary).get(rid, "field"))
	if b.has("terrain"):
		return str(b["terrain"])
	return str((t.get("enemy_terrain", {}) as Dictionary).get(str(b.get("enemy_side", "")), "field"))


func _brule(key: String, default_value: float) -> float:
	return float((data.battles.get("rules", {}) as Dictionary).get(key, default_value))


func battle_tactics() -> Array:
	return data.battles.get("tactics", [])


func _tactic(id: String) -> Dictionary:
	for t: Dictionary in battle_tactics():
		if t["id"] == id:
			return t
	return {}


## Звичай ворожого війська: ваги тактик.
func _enemy_custom(side: String) -> Dictionary:
	var et: Dictionary = data.battles.get("enemy_tactics", {})
	return et.get(side, et.get("default", {}))


## Що обере ворог: за звичаєм свого війська; іноді — те, що б'є нашу минулу тактику.
func _enemy_tactic(b: Dictionary) -> String:
	var hist: Array = b.get("history", [])
	if not hist.is_empty() and rng.randf() < _brule("adapt_chance", 0.35):
		var last := str((hist[-1] as Dictionary).get("ours", ""))
		var counters: Array = []
		for t: Dictionary in battle_tactics():
			if (t.get("beats", []) as Array).has(last) and float((_enemy_custom(str(b.get("enemy_side", ""))).get("weights", {}) as Dictionary).get(t["id"], 1)) > 0:
				counters.append(t["id"])
		if not counters.is_empty():
			return str(counters[rng.randi_range(0, counters.size() - 1)])
	var weights: Dictionary = _enemy_custom(str(b.get("enemy_side", ""))).get("weights", {})
	var total := 0.0
	for k: String in weights:
		total += float(weights[k])
	var r := rng.randf() * total
	for k: String in weights:
		r -= float(weights[k])
		if r <= 0.0 and float(weights[k]) > 0:
			return k
	return "assault"


## Донесення розвідки: точний задум ворога або два можливі.
func _scout(b: Dictionary) -> Array:
	var p := _brule("intel_base", 0.4) + _brule("intel_per_training", 0.08) * stat("training")
	if stat("sich") >= 50.0:
		p += _brule("intel_sich", 0.1)
	p = minf(p, _brule("intel_max", 0.9))
	var plan := str(b.get("enemy_plan", ""))
	if rng.randf() < p:
		return [plan]
	var others: Array = []
	for t: Dictionary in battle_tactics():
		if t["id"] != plan:
			others.append(t["id"])
	var other := str(others[rng.randi_range(0, others.size() - 1)])
	return [plan, other] if rng.randf() < 0.5 else [other, plan]


## Чи тактика доступна (вимоги до моралі, вишколу).
func tactic_available(t: Dictionary) -> bool:
	for c: Array in t.get("requires", []):
		if str(c[0]) == "morale" and bool(char_rule("maneuver_any_morale", false)):
			continue
		if not _condition(c):
			return false
	return true


func _battle_round_event(battle: Dictionary) -> Dictionary:
	var bt := data.battles
	var enemy_side := str(battle.get("enemy_side", ""))
	var enemy_name := str((bt.get("enemy_names", {}) as Dictionary).get(enemy_side, "ворог"))
	var terrain := str(battle.get("terrain", "field"))
	var terrain_name := str(((bt.get("terrain", {}) as Dictionary).get("names", {}) as Dictionary).get(terrain, terrain))
	var rounds := int(_brule("rounds", 3))
	var rnd := int(battle.get("round", 1))
	var lines: PackedStringArray = []
	if rnd == 1:
		if battle.has("intro"):
			lines.append(str(battle["intro"]))
		lines.append("Наше військо: %d тис. козаків, мораль %d, вишкіл %d." % [roundi(stat("army")), roundi(stat("morale")), roundi(stat("training"))])
		var ally := float(battle.get("ally", 0))
		if ally > 0:
			var who: PackedStringArray = []
			for t: String in (battle.get("allies_by", {}) as Dictionary):
				who.append("%s — %d тис." % [t, roundi(float(battle["allies_by"][t]))])
			var extra := ally - float((battle.get("allies_by", {}) as Dictionary).values().reduce(func(a, x): return a + float(x), 0.0))
			if extra > 0.5:
				who.append("інші — %d тис." % roundi(extra))
			lines.append(("Союзники: %s." % "; ".join(who)).replace("..", "."))
		var sich_note := _sich_note()
		if sich_note != "":
			lines.append(sich_note)
		lines.append("Проти нас %s: близько %d тис. %s" % [enemy_name, roundi(float(battle.get("enemy_value", 10))), str(_enemy_custom(enemy_side).get("custom", ""))])
		lines.append("Місце бою: %s. Сили стоять приблизно %.1f : 1 %s." % [terrain_name, our_strength(battle) / maxf(float(battle.get("enemy_value", 10)), 0.1),
			"на нашу користь" if our_strength(battle) >= float(battle.get("enemy_value", 10)) else "на користь ворога"])
		if str(battle_season().get("text", "")) != "":
			lines.append("%s: %s" % [season_name(), battle_season()["text"]])
		var win := describe_effects(battle.get("win", {}), false)
		if battle.has("gain_regiment"):
			win.append("полк наш")
		if battle.has("retake"):
			win.append("полк знову наш")
		if battle.has("suppress"):
			win.append("бунт придушено, полк знову слухає гетьмана")
		var loss := describe_effects(battle.get("loss", {}), false)
		if battle.has("target") and battle.has("war") and str(battle["target"]) != capital_id:
			loss.append("розгром або поразка в уже розореному полку — ворог окупує полк")
		if not win.is_empty():
			lines.append("Перемога дасть: %s." % ", ".join(win))
		if not loss.is_empty():
			lines.append("Поразка коштуватиме: %s." % ", ".join(loss))
	else:
		var last: Dictionary = (battle.get("history", []) as Array)[-1]
		lines.append(str(last.get("text", "")))
		lines.append("Втрати досі: наші %.1f тис., ворожі %.1f тис." % [float(battle.get("our_losses", 0)), float(battle.get("enemy_losses", 0))])
	lines.append("\n" + battle_line_text(float(battle.get("line", 0))))
	var intel: Array = battle.get("intel", [])
	var tnames: PackedStringArray = []
	for id: String in intel:
		tnames.append("«%s»" % _tactic(id).get("name", id))
	if intel.size() == 1:
		lines.append("Розвідка доносить: ворог готує %s." % tnames[0])
	else:
		lines.append("Розвідка не певна: ворог готує %s." % " або ".join(tnames))
	lines.append("Раунд %d з %d. Який буде наказ?" % [rnd, rounds])
	var options: Array = []
	for t: Dictionary in battle_tactics():
		var opt := {"text": str(t.get("text", t["name"])), "hint": _tactic_hint(t, battle), "tactic": t["id"]}
		var reqs: Array = []
		for c: Array in t.get("requires", []):
			if str(c[0]) == "morale" and bool(char_rule("maneuver_any_morale", false)):
				continue
			reqs.append(c)
		if not reqs.is_empty():
			opt["requires"] = reqs
		options.append(opt)
	for o: Dictionary in bt.get("orders", []):
		options.append({"text": o.get("text", ""), "hint": o.get("hint", ""), "order": o.get("id", "")})
	return {
		"id": "battle", "kind": "battle", "title": "Бій: %s%s" % [battle.get("title", ""), (" — раунд %d" % rnd) if rnd > 1 else ""],
		"letter": bt.get("letter", {}), "text": " ".join(lines),
		"options": options, "battle": battle,
	}


## Підказка до тактики: що б'є, чого боїться, як їй місцевість.
func _tactic_hint(t: Dictionary, battle: Dictionary) -> String:
	var beats: PackedStringArray = []
	for id: String in t.get("beats", []):
		beats.append(str(_tactic(id).get("name", id)).to_lower())
	var loses: PackedStringArray = []
	for o: Dictionary in battle_tactics():
		if (o.get("beats", []) as Array).has(t["id"]):
			loses.append(str(o.get("name", "")).to_lower())
	var parts: PackedStringArray = ["б'є: %s; боїться: %s" % [", ".join(beats), ", ".join(loses)]]
	var tm := _terrain_mult(t, battle)
	if tm > 1.01:
		parts.append("місцевість сприяє (+%d %%)" % roundi((tm - 1.0) * 100))
	elif tm < 0.99:
		parts.append("місцевість заважає (−%d %%)" % roundi((1.0 - tm) * 100))
	var intel: Array = battle.get("intel", [])
	if intel.size() == 1:
		if (t.get("beats", []) as Array).has(intel[0]):
			parts.append("★ б'є задум ворога")
		elif loses_to(str(t["id"]), str(intel[0])):
			parts.append("✘ програє задуму ворога")
	var hint := "; ".join(parts)
	return hint.substr(0, 1).to_upper() + hint.substr(1)


func loses_to(ours: String, theirs: String) -> bool:
	return (_tactic(theirs).get("beats", []) as Array).has(ours)


## Пора року в бою (data/battles.json seasons): зимою річки замерзають, навесні грузнуть гармати.
func battle_season() -> Dictionary:
	return (data.battles.get("seasons", {}) as Dictionary).get(season_id(), {})


func _terrain_mult(t: Dictionary, battle: Dictionary) -> float:
	var terrain := str(battle.get("terrain", "field"))
	var bs := battle_season()
	terrain = str((bs.get("terrain_as", {}) as Dictionary).get(terrain, terrain))
	var m := float((t.get("terrain", {}) as Dictionary).get(terrain, 1.0))
	m *= float((bs.get("tactics", {}) as Dictionary).get(str(t.get("id", "")), 1.0))
	# Захист фортечного полку: фортеця підсилює табір і гармати.
	var rid := str(battle.get("target", ""))
	if rid != "" and regiments.has(rid) and bool(data.regiment(rid).get("fortress", false)):
		m *= float((t.get("terrain", {}) as Dictionary).get("fortress", 1.0))
	return m


## «Лінія бою: ■■■■□|□□□□□ на нашу користь».
func battle_line_text(line: float) -> String:
	var cells := 10
	var pos := clampi(roundi((line + 100.0) / 200.0 * cells), 0, cells)
	var bar := ""
	for i in cells:
		bar += "■" if i < pos else "□"
	var word := "рівно"
	if line >= 20:
		word = "на нашу користь"
	if line >= 45:
		word = "ворог хитається"
	if line <= -20:
		word = "на користь ворога"
	if line <= -45:
		word = "наші лави хитаються"
	return "Лінія бою: %s (%+d) — %s." % [bar, roundi(line), word]


## Сила нашого війська до кидка кубиків і наказу.
func our_strength(b: Dictionary) -> float:
	var ours := (stat("army") + float(b.get("ally", 0)) + sich_army()) * (1.0 + stat("training") / 10.0) * (stat("morale") / 50.0)
	ours *= float(char_rule("battle_mult", 1.0))
	if b.get("enemy_side", "") == "crimea":
		ours *= 1.0 + float(character.get("crimea_battle_bonus", 0))
	var sb: Dictionary = data.rules.get("sich_battle", {})
	if stat("sich") < float(sb.get("hostile_below", 30)):
		ours *= float(sb.get("hostile_mult", 0.8))
	elif stat("sich") >= float(sb.get("friendly_from", 70)):
		ours *= float(sb.get("friendly_mult", 1.1))
	return ours


func _sich_note() -> String:
	var sb: Dictionary = data.rules.get("sich_battle", {})
	if stat("sich") < float(sb.get("hostile_below", 30)):
		return "Січ ворожа: запорожці не прийдуть, сила −20 %."
	if stat("sich") >= float(sb.get("friendly_from", 70)):
		return "Запорожці прийшли на поміч: сила +10 %."
	return ""


func _resolve_battle(ev: Dictionary, index: int) -> void:
	var b: Dictionary = (ev["battle"] as Dictionary).duplicate(true)
	var opt: Dictionary = (ev["options"] as Array)[index]
	if str(opt.get("order", "")) == "retreat":
		var key := "retreat"
		var losses := _brule("retreat_losses", 1.0) + float(b.get("our_losses", 0))
		if float(b.get("line", 0)) <= -_brule("win_line", 20):
			key = "loss"  # відступ з програного поля — це поразка
		_finish_battle(ev, b, key, losses, "відступ")
		return
	var ours_id := str(opt.get("tactic", "assault"))
	var theirs_id := str(b.get("enemy_plan", "assault"))
	var ours_t := _tactic(ours_id)
	var theirs_t := _tactic(theirs_id)
	var step := _brule("dice_step", 0.05)
	var ours := our_strength(b) * _terrain_mult(ours_t, b) * (1.0 + step * (roll("2d6") - 7.0))
	var enemy_now := maxf(float(b.get("enemy_value", 10)) - float(b.get("enemy_losses", 0)), 0.5)
	var theirs := enemy_now * _terrain_mult(theirs_t, b) * (1.0 + step * (roll("2d6") - 7.0))
	var verdict := "even"
	if (ours_t.get("beats", []) as Array).has(theirs_id):
		ours *= _brule("counter_win", 1.35)
		theirs *= _brule("counter_lose", 0.8)
		verdict = "win"
	elif (theirs_t.get("beats", []) as Array).has(ours_id):
		theirs *= _brule("counter_win", 1.35)
		ours *= _brule("counter_lose", 0.8)
		verdict = "lose"
	var ratio := ours / maxf(theirs, 0.1)
	var shift := clampf(_brule("shift_k", 55) * log(ratio), -_brule("max_shift", 40), _brule("max_shift", 40))
	if verdict == "even" and absf(shift) >= 12.0:
		verdict = "win" if shift > 0 else "lose"
	b["line"] = clampf(float(b.get("line", 0)) + shift, -100.0, 100.0)
	var share := theirs / maxf(ours + theirs, 0.1)
	var our_loss := _brule("loss_per_round", 0.8) * 2.0 * share * float(ours_t.get("loss_mult", 1.0))
	var enemy_loss := _brule("enemy_loss_per_round", 1.0) * 2.0 * (1.0 - share) * float(theirs_t.get("loss_mult", 1.0)) * maxf(1.0, float(b.get("enemy_value", 10)) / 15.0)
	b["our_losses"] = float(b.get("our_losses", 0)) + our_loss
	b["enemy_losses"] = float(b.get("enemy_losses", 0)) + enemy_loss
	var texts: Dictionary = data.battles.get("round_texts", {})
	var text := "Раунд %d: наш наказ — «%s», ворог — «%s». " % [int(b["round"]), ours_t.get("name", ours_id), theirs_t.get("name", theirs_id)]
	match verdict:
		"win":
			text += "Наш задум узяв гору: лінія зрушила вперед (%+d)." % roundi(shift)
		"lose":
			text += "Ворожий задум переважив: нас відтіснили (%+d)." % roundi(shift)
		_:
			text += "Билися на рівних (%+d)." % roundi(shift)
	(b["history"] as Array).append({"ours": ours_id, "theirs": theirs_id, "shift": shift, "text": text})
	var line := float(b["line"])
	var rounds := int(_brule("rounds", 3))
	var brk := _brule("break_line", 60)
	var done := line >= brk or line <= -brk or int(b["round"]) >= rounds
	if not done:
		b["round"] = int(b["round"]) + 1
		b["enemy_plan"] = _enemy_tactic(b)
		b["intel"] = _scout(b)
		event_queue.push_front(_battle_round_event(b))
		return
	var key := "draw"
	var win_line := _brule("win_line", 20)
	if line >= brk or line >= _brule("rout_line", 45):
		key = "rout"
	elif line >= win_line:
		key = "win"
	elif line > -win_line:
		key = "draw"
	elif line > -brk:
		key = "loss"
	else:
		key = "crushed"
	var losses := float(b["our_losses"])
	if key == "crushed":
		losses += _brule("crushed_extra_losses", 2.0)
	_finish_battle(ev, b, key, losses, ours_id)


## Підсумок бою: втрати, рахунок війни, полки, наслідки й звістка з поля.
func _finish_battle(ev: Dictionary, b: Dictionary, key: String, losses: float, last_order: String) -> void:
	var bt := data.battles
	var outcome := "loss"
	match key:
		"rout", "win":
			outcome = "win"
		"draw":
			outcome = "draw"
		"retreat":
			outcome = "retreat"
	add_stat("army", -losses)
	if outcome == "win":
		add_stat("battles_won", 1)
	if str(b.get("enemy_side", "")) == "rival":
		rival_army = maxf(5.0, rival_army - maxf(float(b.get("enemy_losses", 0)) * 0.6, 1.0 if outcome != "win" else 2.0))
	if b.has("war"):
		_war_battle_result(str(b["war"]), key, bool(b.get("campaign", false)))
		var target := str(b.get("target", ""))
		if target != "" and target != capital_id and regiments.has(target) and regiments[target]["owner"] == PLAYER:
			var ruin_before := int(regiments[target]["ruin"])
			if key == "crushed" or (key in ["loss", "retreat"] and ruin_before >= int(_war_rule("occupy_ruin", 2))):
				_occupy(target, str(b["war"]))
	if b.has("retake") and outcome == "win":
		_liberate(str(b["retake"]))
		if b.has("war") and at_war(str(b["war"])):
			add_war_score(str(b["war"]), int(_war_rule("score_retake", 15)))
	if b.has("suppress"):
		if outcome == "win":
			_pacify(str(b["suppress"]), 40)
		else:
			add_stat("unity", -2)
	var effects: Dictionary = {}
	if outcome == "retreat" and b.has("retreat"):
		effects = (b["retreat"] as Dictionary).duplicate()
	elif key == "crushed" and b.has("crushed"):
		effects = (b["crushed"] as Dictionary).duplicate()
	elif outcome == "retreat":
		for k: String in (b.get("loss", {}) as Dictionary):
			var v: Variant = b["loss"][k]
			if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
				effects[k] = float(v) * 0.5
	else:
		effects = (b.get(outcome, {}) as Dictionary).duplicate()
		if outcome == "win" and b.has("gain_regiment"):
			effects["gain_regiment"] = b["gain_regiment"]
			captured_by_force += 1
	apply_effects(effects)
	var outcome_name := str((bt.get("outcome_names", {}) as Dictionary).get(key, key))
	var narrative := str((bt.get("narratives", {}) as Dictionary).get(key, ""))
	last_battle = {"outcome": outcome, "key": key, "line": float(b.get("line", 0)), "losses": losses,
		"enemy_losses": float(b.get("enemy_losses", 0)), "order": last_order, "rounds": (b.get("history", []) as Array).size()}
	var course: PackedStringArray = []
	for h: Dictionary in b.get("history", []):
		course.append(str(h.get("text", "")))
	var summary := "%s %s Втрати: наші %.1f тис., ворожі %.1f тис." % [" ".join(course), narrative, losses, float(b.get("enemy_losses", 0))]
	if outcome == "retreat":
		summary = "%s %s Втрати: %.1f тис." % [" ".join(course), narrative, losses]
	log_line("[b]%s — %s.[/b] %s" % [ev.get("title", "Бій"), outcome_name, summary])
	var title := "Бій: %s — %s" % [b.get("title", ""), outcome_name]
	event_queue.push_front({
		"id": "battle_report", "kind": "battle", "title": title,
		"letter": bt.get("letter", {}), "text": summary.strip_edges() + "\n" + battle_line_text(float(b.get("line", 0))),
		"options": [{"text": "Прийняти звістку", "effects": effects}],
	})


# ---------------------------------------------------------------- розпорядження

## Порожній рядок — дію можна виконати; інакше пояснення, чому ні.
func action_block_reason(action_id: String, target: String = "") -> String:
	if game_over:
		return "Гру завершено."
	if not event_queue.is_empty():
		return "Спершу вирішіть події року."
	var a := data.action(action_id)
	if a.is_empty() or not action_visible(a):
		return "Невідоме розпорядження."
	if power_points < action_pp(a):
		return "Бракує очок влади: треба %d, лишилось %d. Нові очки — наступного сезону." % [action_pp(a), power_points]
	if stat("money") < action_money(a):
		return "Бракує грошей: треба %d тис. зл., у скарбниці %d." % [ceili(action_money(a)), floori(stat("money"))]
	for c: Array in a.get("requires", []):
		if not _condition(c):
			return "Потрібно: %s %s %d (зараз %d)." % [data.stat_name(str(c[0])).get_slice(",", 0), str(c[1]).replace(">=", "≥").replace("<=", "≤"), roundi(float(c[2])), roundi(stat(str(c[0])))]
	if stat("authority") < float(a.get("authority", 0)):
		return "Бракує міжнародного авторитету: треба %d, є %d." % [int(a.get("authority", 0)), roundi(stat("authority"))]
	if action_id == "drill" and stat("training") >= float(data.rules.get("max_training", 6)):
		return "Вишкіл уже найвищий."
	if a.has("per_year") and int(actions_used.get(action_id, 0)) >= int(a["per_year"]):
		return "Цього року вже зроблено: лише раз на рік." if int(a["per_year"]) == 1 else "Цього року вже зроблено %d рази: більше не можна." % int(a["per_year"])
	if str(a.get("special", "")) == "union_council":
		var missing: PackedStringArray = []
		var cond := union_conditions()
		var names := union_condition_names()
		for k: String in cond:
			if not cond[k]:
				missing.append(str(names[k]))
		if not missing.is_empty():
			return "Рада не збереться: потрібно " + "; ".join(missing) + "."
	match str(a.get("target", "")):
		"power":
			if not data.powers.has(target):
				return "Оберіть державу на карті."
			if a.has("powers") and not (a["powers"] as Array).has(target):
				return "З цією державою так не можна."
			if target == "other_bank" and not flags.has("split"):
				return "Інший берег з'явиться лише після розколу."
			var dip_reason := _diplomacy_reason(str(a.get("special", "")), target)
			if dip_reason != "":
				return dip_reason
			if a.get("special", "") == "declare_war":
				if not (data.diplomacy.get("wars", {}) as Dictionary).has(target):
					return "Цій державі війну не оголосити."
				if at_war(target):
					return "Війна вже йде."
		"regiment":
			if not regiments.has(target) or regiments[target]["owner"] != PLAYER:
				return "Оберіть свій полк."
			if a.get("special", "") == "rebuild" and int(regiments[target]["ruin"]) <= 0:
				return "Цей полк не розорений: відбудовувати нічого."
		"occupied_regiment":
			if not regiments.has(target) or occupier(target) == "":
				return "Оберіть окупований полк (зараз окупованих немає)." if _count_where("occupied") == 0 else "Оберіть окупований полк."
			if a.get("special", "") == "ransom":
				var occ := occupier(target)
				if at_war(occ):
					return "Під час війни полк не викупити: спершу мир."
				if stat(occ) < 40.0:
					return "Відносини з державою «%s» мають бути ≥ 40 (зараз %d)." % [data.powers.get(occ, occ), roundi(stat(occ))]
		"rebel_regiment":
			if not regiments.has(target) or not bool(regiments[target].get("rebel", false)):
				return "Оберіть бунтівний полк (зараз бунтівних немає)." if _count_where("rebel") == 0 else "Оберіть бунтівний полк."
		"war_power":
			if active_wars().is_empty():
				return "Зараз ні з ким немає війни."
			if not at_war(target):
				return "Оберіть державу, з якою йде війна."
		"rival_regiment":
			if not flags.has("split") or flags.has("united"):
				return "Лише після розколу: зараз немає полків під іншим гетьманом."
			if not regiments.has(target) or regiments[target]["owner"] != RIVAL:
				return "Оберіть полк суперника (на карті — заштрихований іншим кольором)."
		"tax_rate":
			if not (data.rules.get("tax_rates", {}) as Dictionary).has(target):
				return "Оберіть ставку."
			if target == tax_rate:
				return "Ця ставка вже діє."
	return ""


## Умови нових дипломатичних дій (перемир'я, субсидія, поміч, нацькувати).
func _diplomacy_reason(special: String, p: String) -> String:
	match special:
		"truce":
			if at_war(p):
				return "Іде війна: потрібен мир, а не перемир'я."
			if flags.has("truce_" + p):
				return "Перемир'я вже діє."
			if stat(p) < 35.0:
				return "Відносини мають бути ≥ 35 (зараз %d)." % roundi(stat(p))
		"subsidy":
			if at_war(p):
				return "Ворог грошей не дасть."
			if stat(p) < 60.0:
				return "Відносини мають бути ≥ 60 (зараз %d)." % roundi(stat(p))
		"aid", "incite":
			if at_war(p):
				return "З цією державою ми самі воюємо."
			var enemies := _enemies_for(special, p)
			if enemies.is_empty():
				if active_wars().is_empty():
					return "Зараз немає війни."
				return "Ця держава не ворогує з нашим ворогом." if special == "incite" else "Немає війни з іншою державою."
			var need := 60.0 if special == "aid" else 55.0
			if stat(p) < need:
				return "Відносини мають бути ≥ %d (зараз %d)." % [int(need), roundi(stat(p))]
			if special == "aid" and flags.has("aid_" + p):
				return "Союзне військо вже йде на поміч."
	return ""


## Наші вороги, проти яких держава p може допомогти (aid — будь-який інший, incite — її суперник).
func _enemies_for(special: String, p: String) -> Array:
	var rivals: Array = (data.diplomacy.get("rivals", {}) as Dictionary).get(p, [])
	var result: Array = []
	for e: String in active_wars():
		if e != p and (special == "aid" or rivals.has(e)):
			result.append(e)
	return result


func do_action(action_id: String, target: String = "") -> bool:
	if action_block_reason(action_id, target) != "":
		return false
	var a := data.action(action_id)
	var pp_cost := action_pp(a)
	if pp_cost == 0 and int(a.get("pp", 0)) > 0:
		actions_used["_free_embassy"] = int(actions_used.get("_free_embassy", 0)) + 1
	power_points -= pp_cost
	add_stat("money", -action_money(a))
	add_stat("authority", -float(a.get("authority", 0)))
	actions_used[action_id] = int(actions_used.get(action_id, 0)) + 1
	var effects: Dictionary = a.get("effects", {})
	if flags.has("split") and a.has("effects_after_split"):
		effects = a["effects_after_split"]
	if str(a.get("special", "")) == "punish" and bool(char_rule("punish_keeps_unity", false)):
		effects = effects.duplicate()
		effects.erase("unity")
	_apply_action_effects(effects)
	var smod := season_action_mod(a)
	if smod.has("effects"):
		_apply_action_effects(smod["effects"])
		log_line("%s: %s" % [season_name(), smod.get("note", "")])
	for f: String in (a.get("set_timed_flags", {}) as Dictionary):
		set_timed_flag(f, int(a["set_timed_flags"][f]))
	var label := str(a.get("name", action_id))
	if str(a.get("target", "")) == "power" and data.powers.has(target):
		contacted[target] = true
	elif data.powers.has(action_power(a)):
		contacted[action_power(a)] = true
	match str(a.get("special", "")):
		"truce":
			label += ": " + str(data.powers.get(target, target))
			set_timed_flag("truce_" + target, int(_treaty_rule("truce_years", 5)))
		"subsidy":
			label += ": " + str(data.powers.get(target, target))
			add_stat("money", 10)
			add_stat(target, -6)
		"aid":
			label += ": " + str(data.powers.get(target, target))
			set_timed_flag("aid_" + target, 2)
			add_stat(target, -8)
		"incite":
			label += ": " + str(data.powers.get(target, target))
			for e: String in _enemies_for("incite", target):
				var inc := int(_war_rule("score_incite", 15))
				add_war_score(e, inc)
				log_line("%s б'є по державі «%s» з іншого боку: рахунок війни +%d %%." % [data.powers.get(target, target), data.powers.get(e, e), inc])
			add_stat(target, -4)
		"embassy":
			label += ": " + str(data.powers.get(target, target))
			_embassy(target)
		"embassy_honor":
			label += ": " + str(data.powers.get(target, target))
			_embassy(target, 2, 15)
		"campaign":
			var reg := data.regiment(target)
			label += ": " + str(reg.get("name", "")) + " полк"
			var b := {"enemy": "rival", "enemy_side": "rival", "fortress_mult": 1.2 if reg.get("fortress", false) else 1.0,
				"gain_regiment": target,
				"win": {"money": 8, "unity": 2, "commoners": -3, "other_bank": -8, "authority": 3},
				"draw": {"unity": -2},
				"loss": {"unity": -4, "other_bank": -3}}
			event_queue.push_front(battle_event(b, "похід на %s полк" % reg.get("name", "")))
		"gift":
			label += ": " + str(data.powers.get(target, target))
			add_stat(target, 6)
		"declare_war":
			label += ": " + str(data.powers.get(target, target))
			add_stat(target, -30)
			set_flag("war_" + target)
			event_queue.push_front(war_goal_event(target))
		"peace_talks":
			label += ": " + str(data.powers.get(target, target))
			event_queue.push_front(peace_terms_event(target, "ask"))
		"campaign_war":
			label += ": " + str(data.powers.get(target, target))
			event_queue.push_front(battle_event(_war_campaign_battle(target), "похід на %s" % _war_info(target).get("name", target)))
		"sway":
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
			var before := sway(target)
			add_sway(target, sway_gain(a))
			log_line("%s полк хилиться до нас: шкала «чий полк» %d → %d." % [data.regiment(target).get("name", target), before, sway(target)])
			_sway_check()
		"union_council":
			_union_council()
		"ransom":
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
			add_stat(occupier(target), -5)
			_liberate(target)
		"retake":
			var reg := data.regiment(target)
			var occ := occupier(target)
			label += ": " + str(reg.get("name", "")) + " полк"
			if not at_war(occ):
				set_flag("war_" + occ)
			var garrison := float((_war_info(occ).get("army", [12, 20]) as Array)[0]) * 0.6 * (1.2 if reg.get("fortress", false) else 1.0)
			event_queue.push_front(battle_event({"enemy": garrison, "enemy_side": occ, "war": occ, "retake": target, "campaign": true,
				"win": {"authority": 4, "unity": 3}, "draw": {"morale": -2}, "loss": {"unity": -3, "morale": -4}},
				"облога: %s полк" % reg.get("name", "")))
		"pacify":
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
			_pacify(target, 50)
		"suppress":
			var reg2 := data.regiment(target)
			label += ": " + str(reg2.get("name", "")) + " полк"
			event_queue.push_front(battle_event({"enemy": float(data.rules.get("regiment_status", {}).get("rebel_army", 7)), "enemy_side": "rebels", "suppress": target,
				"win": {"cossacks": -2, "ruin": {target: 1}}, "draw": {"unity": -2}, "loss": {"unity": -3, "authority": -2}},
				"бунт у полку «%s»" % reg2.get("name", "")))
		"appoint_colonel":
			regiments[target]["loyalty"] = 75
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
		"punish":
			regiments[target]["loyalty"] = mini(100, int(regiments[target]["loyalty"]) + 20)
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
		"rebuild":
			regiments[target]["ruin"] = int(regiments[target]["ruin"]) - 1
			label += ": " + str(data.regiment(target).get("name", "")) + " полк"
		"crimea_raid":
			_crimea_raid()
	if a.get("target", "") == "tax_rate":
		tax_rate = target
		var rate: Dictionary = (data.rules.get("tax_rates", {}) as Dictionary).get(target, {})
		label += ": " + str(rate.get("name", target))
	log_line("Розпорядження — " + label + ".")
	if action_id == "general_council" and stat("cossacks") < 30 and not fired_once.has("black_council"):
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


func _embassy(target: String, bonus: int = 0, success_gain: int = 12) -> void:
	var success := roll("2d6") + bonus + int(char_rule("embassy_bonus", 0)) + stat(target) / 10.0 >= 10.0
	if target == "other_bank":
		add_stat(target, (8 + success_gain - 12) if success else 2)
	else:
		add_stat(target, success_gain if success else 3)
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
		if not is_controlled(id):
			continue
		own += 1
		taxes += maxf(0.0, float(data.regiment(id).get("tax", 0)) - float(r["ruin"]))
	var result := {
		"taxes": taxes * float(tax_info.get("mult", 1.0)),
		"base": float(rules.get("base_income", 7)),
		"upkeep": -float(rules.get("upkeep_per_regiment", 2.4)) * own,
		"mercenaries": -float(rules.get("mercenary_upkeep", 4)) * stat("mercenaries"),
		"war": -float(rules.get("war_cost", 6)) * active_wars().size(),
		"treaties": treaty_income(),
		"relations": relations_income(),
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
	var tb := _tb()
	for id: String in regiments:
		if data.regiment(id).get("bank", "") != player_bank and regiments[id]["owner"] == PLAYER:
			regiments[id]["owner"] = RIVAL
			regiments[id]["rebel"] = false
			# Вірність новому гетьманові: що відданіший нам був полковник, то хиткіший він у суперника.
			var l := int(tb.get("rival_loyalty_from_ours", 110)) - int(regiments[id]["loyalty"])
			regiments[id]["loyalty"] = clampi(l, int(tb.get("rival_loyalty_min", 35)), int(tb.get("rival_loyalty_max", 80)))
	stats["other_bank"] = other_bank_relations
	initial_rival_regiments = rival_regiment_count()
	rival_army = float(data.rules.get("rival", {}).get("army", 20))
	rival_money = float(_rs().get("start_money", 10))
	captured_by_force = 0
	_elect_rival()
	var bank_name := "Лівобережжя" if player_bank == "right" else "Правобережжя"
	log_line("[b]Розкол![/b] %s обрало гетьманом: %s (%s)." % [bank_name, rival_character.get("name", "?"), rival_strategy_name().to_lower()])


## Обрати гетьмана іншого берега серед живих постатей і його стратегію.
func _elect_rival(exclude: String = "") -> void:
	var others: Array = []
	var fallback: Array = []
	for c: Dictionary in data.characters:
		if c["id"] != character.get("id", "") and c["id"] != exclude and figure_alive(str(c["id"])):
			fallback.append(c)
			# Гетьманом обирають лише тих, хто за історією ще живий (смерть суперника — окремий переломний момент).
			if int(data.figure(str(c["id"])).get("died", 9999)) >= year:
				others.append(c)
	if others.is_empty():
		others = fallback
	if others.is_empty():
		return
	rival_character = others[rng.randi_range(0, others.size() - 1)]
	var by: Dictionary = _rs().get("by_character", {})
	var strategies: Array = (_rs().get("strategies", {}) as Dictionary).keys()
	rival_strategy = str(by.get(str(rival_character.get("id", "")), strategies[rng.randi_range(0, strategies.size() - 1)] if not strategies.is_empty() else ""))


## Умови шляху «Перо і печатка» (ради про унію).
func union_conditions() -> Dictionary:
	var u: Dictionary = data.rules.get("union", {})
	return {
		"relations": stat("other_bank") >= union_relations_needed(),
		"authority": stat("authority") >= float(u.get("authority", 30)),
		"protector": best_protector_relations() >= float(u.get("protector", 70)),
	}


## Найкращі відносини з можливим протектором: Москвою, Короною чи Портою.
func best_protector_relations() -> float:
	return maxf(stat("moscow"), maxf(stat("poland"), stat("ottomans")))


## Назви умов ради про унію для листів і причин недоступності.
func union_condition_names() -> Dictionary:
	var u: Dictionary = data.rules.get("union", {})
	return {"relations": "відносини з іншим берегом ≥ %d (зараз %d)" % [roundi(union_relations_needed()), roundi(stat("other_bank"))],
		"authority": "авторитет ≥ %d (зараз %d)" % [int(u.get("authority", 30)), roundi(stat("authority"))],
		"protector": "Москва, Корона чи Порта ≥ %d (зараз %d)" % [int(u.get("protector", 70)), roundi(best_protector_relations())]}


func _union_council() -> void:
	var cond := union_conditions()
	for key: String in cond:
		if not cond[key]:
			log_line("Рада про унію не зібралась: умови не виконано.")
			add_stat("other_bank", -5)
			return
	var u: Dictionary = data.rules.get("union", {})
	add_stat("authority", -float(u.get("authority", 40)))
	var score := roll("2d6") + (stat("other_bank") - union_relations_needed()) / 5.0
	if score >= float(u.get("council_target", 7)):
		_unite("pen", "Рада обох берегів визнала вашу булаву.", 10)
	else:
		add_stat("other_bank", float(u.get("fail_relations", -5)))
		log_line("Рада про унію розійшлася без згоди.")


# ---------------------------------------------------------------- два береги (0.6)

func _tb() -> Dictionary:
	return data.rules.get("two_banks", {})


func _rs() -> Dictionary:
	return _tb().get("rival_side", {})


## Розкол триває: два гетьмани, два береги.
func split_active() -> bool:
	return flags.has("split") and not flags.has("united")


## Шкала «чий полк» 0–100: 100 — твердо наш, 0 — твердо за суперником.
## Для нашого полку — вірність полковника, для полку суперника — 100 − вірність йому.
## −1 — полк окупований або розколу немає (шкала не діє).
func sway(id: String) -> int:
	if not split_active() or not regiments.has(id) or occupier(id) != "":
		return -1
	var l := int(regiments[id]["loyalty"])
	return 100 - l if regiments[id]["owner"] == RIVAL else l


## Зсунути шкалу «чий полк»: delta > 0 — до нас, < 0 — до суперника.
func add_sway(id: String, delta: float) -> void:
	if sway(id) < 0:
		return
	var r: Dictionary = regiments[id]
	var d := roundi(delta if r["owner"] == PLAYER else -delta)
	r["loyalty"] = clampi(int(r["loyalty"]) + d, 0, 100)


## Наслідок sway: {id полку | rival | own | all | left | right: зсув до нас}.
func _apply_sway(spec: Variant) -> void:
	if typeof(spec) != TYPE_DICTIONARY:
		return
	for k: String in (spec as Dictionary):
		for id: String in regiments:
			var owner := str(regiments[id]["owner"])
			var hit := false
			match k:
				"rival":
					hit = owner == RIVAL
				"own":
					hit = owner == PLAYER
				"all":
					hit = true
				"left", "right":
					hit = str(data.regiment(id).get("bank", "")) == k
				_:
					hit = id == k
			if hit:
				add_sway(id, float(spec[k]))
	_sway_check()


## Скільки шкали «чий полк» дає розпорядження (поле sway: base + stat/div).
func sway_gain(a: Dictionary) -> float:
	var sw: Dictionary = a.get("sway", {})
	var gain := float(sw.get("base", 10))
	if sw.has("stat"):
		gain += floorf(stat(str(sw["stat"])) / float(sw.get("div", 10)))
	return gain


## Поріг переходу: полк іде від гетьмана, щойно вірність йому нижча за flip_below.
func flip_below() -> int:
	return int(_tb().get("flip_below", 25))


## Полки, чия шкала перетнула 25 чи 75, переходять на інший бік; потім — перевірка шляхів унії.
func _sway_check() -> void:
	if not split_active():
		return
	var below := flip_below()
	for id: String in regiments:
		var r: Dictionary = regiments[id]
		if occupier(id) != "" or id == capital_id or int(r["loyalty"]) >= below:
			continue
		var name := str(data.regiment(id).get("name", id))
		if r["owner"] == PLAYER and not bool(r.get("rebel", false)):
			r["owner"] = RIVAL
			r["loyalty"] = 100 - int(r["loyalty"])
			log_line("[b]Полк відпав![/b] %s полк присягнув гетьманові з-за Дніпра: шкала «чий полк» упала нижче %d." % [name, below])
		elif r["owner"] == RIVAL:
			r["owner"] = PLAYER
			r["rebel"] = false
			r["loyalty"] = 100 - int(r["loyalty"])
			log_line("[b]Полк перейшов до нас![/b] %s полк відступився від гетьмана з-за Дніпра: шкала «чий полк» понад %d." % [name, 100 - below])
	_check_union_paths()


## Потрібно здобути походами для шляху «Булава і шабля».
func sabre_need() -> int:
	var share := float(((_tb().get("paths", {}) as Dictionary).get("sabre", {}) as Dictionary).get("share", 0.57))
	return maxi(1, roundi(initial_rival_regiments * share))


## Чотири шляхи до унії з поступом 0…1 (для інтерфейсу й перевірки).
func union_paths() -> Array:
	var paths: Dictionary = _tb().get("paths", {})
	var out: Array = []
	var m: Dictionary = paths.get("master", {})
	var need_m := int(m.get("regiments", 12))
	out.append({"id": "master", "name": str(m.get("name", "")), "desc": str(m.get("desc", "")).format({"need": need_m}),
		"progress": clampf(float(controlled_count()) / need_m, 0.0, 1.0), "status": "%d з %d полків" % [controlled_count(), need_m]})
	var sb: Dictionary = paths.get("sabre", {})
	out.append({"id": "sabre", "name": str(sb.get("name", "")), "desc": str(sb.get("desc", "")).format({"need": sabre_need()}),
		"progress": clampf(float(captured_by_force) / sabre_need(), 0.0, 1.0), "status": "здобуто %d з %d" % [captured_by_force, sabre_need()]})
	var u: Dictionary = data.rules.get("union", {})
	var parts := [minf(stat("other_bank") / maxf(union_relations_needed(), 1.0), 1.0),
		minf(stat("authority") / maxf(float(u.get("authority", 30)), 1.0), 1.0),
		minf(best_protector_relations() / maxf(float(u.get("protector", 70)), 1.0), 1.0)]
	var pn: Dictionary = paths.get("pen", {})
	var cond := union_conditions()
	var met := 0
	for k: String in cond:
		if cond[k]:
			met += 1
	out.append({"id": "pen", "name": str(pn.get("name", "")), "desc": str(pn.get("desc", "")),
		"progress": (float(parts[0]) + float(parts[1]) + float(parts[2])) / 3.0, "status": "умов %d з 3%s" % [met, " — скликайте раду" if met == 3 else ""]})
	var bl: Dictionary = paths.get("black", {})
	var need_b := float(bl.get("need", 70))
	var need_s := int(bl.get("seasons", 1))
	var low := minf(stat("cossacks"), minf(stat("commoners"), stat("sich")))
	var bp := clampf(low / need_b, 0.0, 1.0) * 0.8 + 0.2 * clampf(float(black_seasons) / need_s, 0.0, 1.0)
	if low >= need_b and black_seasons >= need_s:
		bp = 1.0
	elif bp >= 1.0:
		bp = 0.99
	out.append({"id": "black", "name": str(bl.get("name", "")), "desc": str(bl.get("desc", "")).format({"need": roundi(need_b)}),
		"progress": bp, "status": "найслабше %d з %d, сезонів поспіль %d з %d" % [roundi(low), roundi(need_b), mini(black_seasons, need_s), need_s]})
	return out


## Шляхи, що ведуть до унії самі (усі, крім ради «Пера і печатки»).
func _check_union_paths() -> void:
	if not split_active():
		return
	if rival_regiment_count() == 0:
		_unite("master", "У гетьмана з-за Дніпра не лишилося жодного полку.", 5)
		return
	for p: Dictionary in union_paths():
		if float(p["progress"]) < 1.0:
			continue
		match str(p["id"]):
			"master":
				_unite("master", "Під вашою булавою вже більшість полків, і решта полковників з-за Дніпра сама приїхала присягати.", 5)
				return
			"sabre":
				_unite("sabre", "Походи зламали силу суперника: його старшина розбіглася, а полки склали корогви.", 3)
				return
			"black":
				add_stat("starshyna", float(((_tb().get("paths", {}) as Dictionary).get("black", {}) as Dictionary).get("starshyna", 0)))
				_unite("black", "Козацтво, чернь і Запоріжжя обох берегів кличуть вас єдиним гетьманом. Старшина скрипить зубами.", 5)
				return


## Унія: решта полків суперника переходить до нас.
func _unite(path: String, text: String, unity_bonus: float) -> void:
	flags["united"] = true
	union_path = path
	for id: String in regiments:
		if regiments[id]["owner"] == RIVAL:
			regiments[id]["owner"] = PLAYER
			regiments[id]["loyalty"] = clampi(100 - int(regiments[id]["loyalty"]), 35, 60)
	add_stat("unity", unity_bonus)
	var pname := str(((_tb().get("paths", {}) as Dictionary).get(path, {}) as Dictionary).get("name", path))
	log_line("[b]Унія — шлях «%s»![/b] %s Гетьманщина знову єдина." % [pname, text])


func rival_strategy_name() -> String:
	return str(((_rs().get("strategies", {}) as Dictionary).get(rival_strategy, {}) as Dictionary).get("name", "?"))


func rival_strategy_desc() -> String:
	return str(((_rs().get("strategies", {}) as Dictionary).get(rival_strategy, {}) as Dictionary).get("desc", ""))


## Наш полк, по який суперник іде найперше: найхиткіший (крім столиці й бунтівних).
func _rival_target() -> String:
	var best := ""
	var best_sway := 101
	for id: String in regiments:
		if not is_controlled(id) or id == capital_id:
			continue
		var s := sway(id) + rng.randi_range(0, 6)
		if s < best_sway:
			best_sway = s
			best = id
	return best


## Сезон суперника: скарбниця, повільне зміцнення своїх полків і одна дія за стратегією.
func _rival_season() -> void:
	rival_moves.clear()
	var rs := _rs()
	rival_money += rival_regiment_count() * float(rs.get("income", 0.7))
	var drift := float(_tb().get("rival_drift_andrusovo" if flags.has("andrusovo") else "rival_drift", 1))
	for id: String in regiments:
		if regiments[id]["owner"] == RIVAL:
			regiments[id]["loyalty"] = mini(int(regiments[id]["loyalty"]) + roundi(drift), 100)
	var strat: Dictionary = (rs.get("strategies", {}) as Dictionary).get(rival_strategy, {})
	if strat.is_empty() or rng.randf() >= float(strat.get("act_chance", 0.7)):
		return
	var costs: Dictionary = rs.get("costs", {})
	var weights: Dictionary = strat.get("weights", {})
	var target := _rival_target()
	var options: Array = []
	var total := 0
	for k: String in weights:
		if rival_money < float(costs.get(k, 0)):
			continue
		if k in ["agitate", "bribe", "campaign"] and target == "":
			continue
		if k == "campaign" and (pending_rival_attack != "" or not (rs.get("campaign_seasons", [1, 2]) as Array).has(season)
				or rival_army < our_strength({"enemy_side": "rival"}) * float(rs.get("campaign_ratio", 1.1))):
			continue
		options.append(k)
		total += int(weights[k])
	if options.is_empty():
		return
	var pick := rng.randi_range(1, total)
	var act := str(options[0])
	for k: String in options:
		pick -= int(weights[k])
		if pick <= 0:
			act = k
			break
	rival_money -= float(costs.get(act, 0))
	var who := str(rival_character.get("name", "Суперник"))
	var reg_name := str(data.regiment(target).get("name", ""))
	var text := ""
	match act:
		"agitate", "bribe":
			var r: Array = rs.get(act, [5, 9])
			var before := sway(target)
			add_sway(target, -rng.randi_range(int(r[0]), int(r[1])))
			text = ("%s підбурює старшину %s полку" if act == "agitate" else "%s підкуповує сотників %s полку") % [who, reg_name]
			text += ": шкала «чий полк» %d → %d." % [before, sway(target)]
		"consolidate":
			var weakest := ""
			for id: String in regiments:
				if regiments[id]["owner"] == RIVAL and (weakest == "" or int(regiments[id]["loyalty"]) < int(regiments[weakest]["loyalty"])):
					weakest = id
			if weakest == "":
				return
			var c: Array = rs.get("consolidate", [8, 12])
			var before_c := sway(weakest)
			add_sway(weakest, -rng.randi_range(int(c[0]), int(c[1])))
			text = "%s роздає уряди й маєтності в %s полку: шкала «чий полк» %d → %d." % [who, data.regiment(weakest).get("name", ""), before_c, sway(weakest)]
		"muster":
			rival_army += 2.0
			text = "%s збирає охочих: його військо вже близько %d тис." % [who, roundi(rival_army)]
		"campaign":
			pending_rival_attack = target
			text = "%s готує похід на %s полк." % [who, reg_name]
	rival_moves.append(text)
	log_line("[i]З-за Дніпра:[/i] " + text)


## Похід суперника на наш полк (лист наступного сезону).
func _rival_attack_event(id: String) -> Dictionary:
	var reg := data.regiment(id)
	var b := {"enemy": "rival", "enemy_side": "rival", "target": id,
		"win": {"morale": 3, "authority": 2, "sway": {id: 10}},
		"draw": {"sway": {id: -8}},
		"loss": {"unity": -3, "lose_regiment": id}}
	return battle_event(b, "оборона: %s іде на %s полк" % [rival_character.get("name", "суперник"), reg.get("name", "")])


## Смерть гетьмана з-за Дніпра — переломний момент: його полки хитаються, старшина обирає нового.
func _rival_death_check() -> void:
	if not split_active() or rival_character.is_empty():
		return
	var rid := str(rival_character.get("id", ""))
	var f := data.figure(rid)
	if not f.has("died") or year <= int(f["died"]):
		return
	flags["dead_" + rid] = true
	var rd: Dictionary = _tb().get("rival_death", {})
	var old_name := str(rival_character.get("name", "?"))
	for id: String in regiments:
		if regiments[id]["owner"] == RIVAL:
			add_sway(id, float(rd.get("sway", 15)))
	_elect_rival(rid)
	rival_army *= 0.8
	log_line("[b]Помер гетьман з-за Дніпра %s.[/b] Його полки хитаються; старшина обрала нового гетьмана: %s (%s)." % [old_name, rival_character.get("name", "?"), rival_strategy_name().to_lower()])
	event_queue.append({
		"id": "rival_death", "kind": "special", "title": "Помер гетьман з-за Дніпра",
		"letter": {"from": "Старшина з-за Дніпра", "signature": "Сотник прикордонної сотні", "place": "З прикордоння", "seal": "starshyna"},
		"text": "%s помер. Старшина іншого берега квапливо обрала гетьманом %s, але полки хитаються: шкала «чий полк» усіх полків суперника зсунулася до нас на %d. Можна скористатися нагодою." % [old_name, rival_character.get("name", "?"), int(rd.get("sway", 15))],
		"options": [
			{"text": "Розіслати універсали полкам з-за Дніпра (6 тис. зл.)", "requires": [["money", ">=", 6]], "effects": {"money": -6, "sway": {"rival": 8}}},
			{"text": "Послати дари старшині, щоб новий гетьман сидів тихо (10 тис. зл.)", "requires": [["money", ">=", 10]], "effects": {"money": -10, "other_bank": 10}},
			{"text": "Чекати, що буде далі", "effects": {}},
		],
	})


# ---------------------------------------------------------------- кінець гри

func _check_defeat() -> bool:
	var d: Dictionary = data.rules.get("defeat", {})
	if stat("unity") <= 0:
		_lose("Державність втрачено", "Єдність упала до нуля: полки розійшлися під руку сусідів.")
		return true
	if controlled_count() < int(d.get("min_regiments", 3)):
		_lose("Державність втрачено", "Під булавою лишилося менше %d полків: решту окупували сусіди, забрав суперник або охопив бунт." % int(d.get("min_regiments", 3)))
		return true
	var floor_value := float(d.get("estate_floor", 10))
	if season != 3:
		return false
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


## Підсумковий бал партії: роки при булаві, єдність, полки, унія, мета, перемога.
func score() -> Dictionary:
	var parts := {
		"роки при булаві": (year - int(data.rules.get("start_year", 1657)) + (1 if game_over and victory else 0)) * 3,
		"єдність": roundi(stat("unity") / 2.0),
		"полки під булавою": controlled_count() * 2,
		"унія": 30 if flags.has("united") else 0,
		"особиста мета": 20 if goal_state == "done" else 0,
		"державність збережено": 20 if game_over and result_title != "" and (victory or result_title.begins_with("Державність збережено")) else 0,
	}
	var total := 0
	for k: String in parts:
		total += int(parts[k])
	return {"total": total, "parts": parts}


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
	if key == "army_ratio":
		return stat("army") / maxf(rival_army, 1.0)
	if key == "ruined_regiments":
		var n := 0
		for id: String in regiments:
			if is_controlled(id) and int(regiments[id]["ruin"]) > 0:
				n += 1
		return float(n)
	return float(stats.get(key, 0.0))


func add_stat(key: String, delta: float) -> void:
	stats[key] = stat(key) + delta
	_clamp(key)


func apply_effects(effects: Dictionary) -> void:
	for key: String in effects:
		match key:
			"ruin":
				for id: String in (effects[key] as Dictionary):
					if regiments.has(id):
						regiments[id]["ruin"] = clampi(int(regiments[id]["ruin"]) + int(effects[key][id]), 0, 3)
			"lose_regiment":
				_lose_regiment(str(effects[key]) if typeof(effects[key]) == TYPE_STRING else "")
			"gain_regiment":
				_gain_regiment(str(effects[key]))
			"sway":
				_apply_sway(effects[key])
			"loyalty":
				for id: String in (effects[key] as Dictionary):
					if regiments.has(id):
						regiments[id]["loyalty"] = clampi(int(regiments[id]["loyalty"]) + int(effects[key][id]), 0, 100)
			"defect_check":
				_defect_check(str(effects[key]))
			"rebel_regiment":
				var rid := str(effects[key])
				if rid == "random":
					rid = _random_own_regiment()
				if rid != "":
					_rebel(rid, "")
			"pacify":
				_pacify(str(effects[key]), 45)
			"liberate":
				_liberate(str(effects[key]))
			_:
				add_stat(key, float(effects[key]))


func _lose_regiment(which: String = "") -> void:
	var candidates: Array = []
	for id: String in regiments:
		if regiments[id]["owner"] == PLAYER and id != capital_id:
			candidates.append(id)
	if candidates.is_empty():
		return
	var id: String = which if candidates.has(which) else candidates[rng.randi_range(0, candidates.size() - 1)]
	regiments[id]["owner"] = RIVAL
	regiments[id]["rebel"] = false
	regiments[id]["loyalty"] = maxi(100 - int(regiments[id]["loyalty"]), 55)
	log_line("%s полк перейшов під булаву гетьмана з-за Дніпра." % data.regiment(id).get("name", id))


func _gain_regiment(id: String) -> void:
	if not regiments.has(id) or regiments[id]["owner"] == PLAYER:
		return
	regiments[id]["owner"] = PLAYER
	regiments[id]["loyalty"] = mini(int(regiments[id]["loyalty"]), 50)
	log_line("%s полк знову під нашою булавою." % data.regiment(id).get("name", id))
	_check_union_paths()


## Полки, що справді слухають гетьмана: свої й не бунтівні.
func controlled_count() -> int:
	var n := 0
	for id: String in regiments:
		if is_controlled(id):
			n += 1
	return n


func is_controlled(id: String) -> bool:
	return regiments.has(id) and regiments[id]["owner"] == PLAYER and not bool(regiments[id].get("rebel", false))


func rival_regiment_count() -> int:
	var n := 0
	for id: String in regiments:
		if regiments[id]["owner"] == RIVAL:
			n += 1
	return n


## Хто тримає полк: player, rival або ключ держави-окупанта.
func occupier(id: String) -> String:
	var o := str(regiments.get(id, {}).get("owner", PLAYER))
	return o if o != PLAYER and o != RIVAL else ""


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
	for rid: String in t.get("regiments_owned", []):
		if not regiments.has(rid) or regiments[rid]["owner"] != PLAYER:
			return false
	if t.has("characters") and not (t["characters"] as Array).has(character.get("id", "")):
		return false
	if (t.get("characters_forbidden", []) as Array).has(character.get("id", "")):
		return false
	if t.has("rival_characters") and (rival_character.is_empty() or not (t["rival_characters"] as Array).has(rival_character.get("id", ""))):
		return false
	if t.has("player_bank") and str(t["player_bank"]) != player_bank:
		return false
	var flags_any: Array = t.get("flags_any", [])
	if not flags_any.is_empty():
		var any_flag := false
		for f: String in flags_any:
			if flags.has(f):
				any_flag = true
		if not any_flag:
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


# ---------------------------------------------------------------- узгодженість подій
#
# Події не мають суперечити стану гри. Перш ніж подія потрапить у чергу року,
# event_conflict() звіряє її з поточним станом:
#   • figures — історичні постаті з події живі, не вибули й не є гравцем
#     чи гетьманом з-за Дніпра (data/figures.json);
#   • hostile — держави, що в події діють вороже (набіг, облога, похід):
#     подія не стається, якщо з державою союз чи протекторат або добрі
#     відносини (rules.consistency.hostile_blocked_at), — хіба що вже війна;
#   • friendly — держави, що в події щось пропонують чи просять:
#     не стається під час війни з ними або за дуже поганих відносин;
#   • договір, який подія пропонує (set_flags у варіанті), уже діє;
#   • group — з групи взаємовиключних подій буває лише одна за гру.
# option_conflict() так само ховає варіанти: бій проти союзника
# чи протектора (enemy_side) і договір, який уже діє.

## Рішення в одній події могло змінити стан (договір, смерть, війна): прибираємо
## з черги року події, які тепер йому суперечать або вже належать до зіграної групи.
func _prune_queue() -> void:
	var kept: Array = []
	for ev: Dictionary in event_queue:
		if str(ev.get("id", "")) == "news":
			var letter := NewsDeck.revalidate(self, ev)
			if not letter.is_empty():
				kept.append(letter)
			continue
		var from_data := not data.event(str(ev.get("id", ""))).is_empty()
		if from_data and ev.get("id", "") != "split" and (event_conflict(ev) != "" or not _has_available_option(ev) or not event_still_valid(ev)):
			continue
		if not from_data and not _dynamic_still_valid(ev):
			continue
		kept.append(ev)
	event_queue = kept


## Чи подія з даних досі доречна після рішень, ухвалених цього року раніше:
## прапорці (війна, договори) і полки мусять і далі відповідати хоч одному її тригеру.
## Кубики й показники не перевіряються вдруге — лише стан світу.
func event_still_valid(ev: Dictionary) -> bool:
	var triggers: Array = ev.get("triggers", [])
	if triggers.is_empty():
		return true
	for t: Dictionary in triggers:
		if _trigger_state_matches(t):
			return true
	return false


func _trigger_state_matches(t: Dictionary) -> bool:
	for rid: String in t.get("regiments_owned", []):
		if not regiments.has(rid) or regiments[rid]["owner"] != PLAYER:
			return false
	var flags_any: Array = t.get("flags_any", [])
	if not flags_any.is_empty():
		var any_flag := false
		for f: String in flags_any:
			if flags.has(f):
				any_flag = true
		if not any_flag:
			return false
	for f: String in t.get("flags_required", []):
		if not flags.has(f):
			return false
	for f: String in t.get("flags_forbidden", []):
		if flags.has(f):
			return false
	return true


## Листи, які гра складає сама (війна, мир, обов'язки за договором), — лише поки триває
## та війна чи діє той договір (requires_war, requires_flag).
func _dynamic_still_valid(ev: Dictionary) -> bool:
	if ev.has("requires_war") and not at_war(str(ev["requires_war"])):
		return false
	if ev.has("requires_flag") and not flags.has(str(ev["requires_flag"])):
		return false
	return true


## Чи жива постать і чи не вибула з політики.
func figure_alive(id: String) -> bool:
	return not flags.has("dead_" + id) and not flags.has("gone_" + id)


## Природні смерті постатей (death: natural) з наступного року після died.
func _figures_year() -> void:
	for f: Dictionary in data.figures:
		var id := str(f.get("id", ""))
		if str(f.get("death", "")) != "natural" or not f.has("died") or year <= int(f["died"]):
			continue
		if id == str(character.get("id", "")) or id == str(rival_character.get("id", "")):
			continue
		if not flags.has("dead_" + id):
			flags["dead_" + id] = true
			log_line("Помер %s." % f.get("name", id))


## Держава, з якою зараз союз чи протекторат (договір, що розривається війною з нею).
func allied_with(power: String) -> String:
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in active_treaties():
		if str(treaties[t].get("ends_on_war", "")) == power:
			return t
	return ""


func _consistency(key: String, default_value: float) -> float:
	return float((data.rules.get("consistency", {}) as Dictionary).get(key, default_value))


## Ставить прапорець на years років (включно з поточним).
func set_timed_flag(f: String, years: int) -> void:
	flags[f] = true
	timed_flags[f] = maxi(int(timed_flags.get(f, 0)), year + years - 1)


func _expire_timed_flags() -> void:
	for f: String in timed_flags.keys():
		if year > int(timed_flags[f]):
			timed_flags.erase(f)
			flags.erase(f)


## Чому подія зараз суперечить стану гри (порожньо — не суперечить).
func event_conflict(ev: Dictionary) -> String:
	if ev.has("group") and fired_groups.has(str(ev["group"])) and fired_groups[str(ev["group"])] != ev.get("id", ""):
		return "уже сталася інша подія з групи «%s»" % ev["group"]
	for id: String in ev.get("figures", []):
		var name := str(data.figure(id).get("name", id))
		if id == str(character.get("id", "")):
			return "%s — це гравець" % name
		if not rival_character.is_empty() and id == str(rival_character.get("id", "")):
			return "%s — гетьман з-за Дніпра" % name
		if not figure_alive(id):
			return "%s уже не живий або зійшов зі сцени" % name
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for p: String in ev.get("hostile", []):
		if at_war(p):
			continue
		if flags.has("truce_" + p):
			return "нещодавнє перемир'я з державою «%s»" % data.powers.get(p, p)
		var t := allied_with(p)
		if t != "":
			return "діє договір «%s»" % treaties[t].get("title", t)
		if stat(p) >= _consistency("hostile_blocked_at", 65):
			return "добрі відносини з державою «%s»" % data.powers.get(p, p)
	for p: String in ev.get("friendly", []):
		if at_war(p):
			return "війна з державою «%s»" % data.powers.get(p, p)
		if flags.has("grudge_" + p):
			return "держава «%s» ще пам'ятає нещодавню відмову" % data.powers.get(p, p)
		if stat(p) < _consistency("friendly_blocked_below", 20):
			return "ворожі відносини з державою «%s»" % data.powers.get(p, p)
	for opt: Dictionary in ev.get("options", []):
		for f: String in opt.get("set_flags", []):
			if treaties.has(f) and flags.has(f):
				return "договір «%s» уже діє" % treaties[f].get("title", f)
	return ""


## Чому варіант суперечить стану гри (порожньо — не суперечить).
func option_conflict(opt: Dictionary) -> String:
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	if opt.has("battle"):
		var side := str((opt["battle"] as Dictionary).get("enemy_side", ""))
		var t := allied_with(side)
		if t != "" and not at_war(side):
			return "суперечить договору «%s»" % treaties[t].get("title", t)
	for f: String in opt.get("set_flags", []):
		if treaties.has(f) and flags.has(f):
			return "договір «%s» уже діє" % treaties[f].get("title", f)
	return ""


func _has_available_option(ev: Dictionary) -> bool:
	for i in (ev.get("options", []) as Array).size():
		var opt: Dictionary = ev["options"][i]
		if option_conflict(opt) == "":
			return true
	return false


# ---------------------------------------------------------------- війни й договори

## Держави, з якими зараз війна (ключі data/diplomacy.json → wars).
func active_wars() -> Array:
	var result: Array = []
	var wars: Dictionary = data.diplomacy.get("wars", {})
	for p: String in wars:
		if flags.has(str(wars[p].get("flag", "war_" + p))):
			result.append(p)
	return result


func at_war(power: String) -> bool:
	return active_wars().has(power)


func _war_info(power: String) -> Dictionary:
	return (data.diplomacy.get("wars", {}) as Dictionary).get(power, {})


func _war_rule(key: String, default_value: float) -> float:
	return float((data.diplomacy.get("war_rules", {}) as Dictionary).get(key, default_value))


## Ставить прапорець і запускає наслідки: війну чи договір.
func set_flag(f: String) -> void:
	if flags.has(f):
		return
	flags[f] = true
	if f.begins_with("war_"):
		_start_war(f.trim_prefix("war_"))
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	if treaties.has(f):
		var partner := str(treaties[f].get("ends_on_war", ""))
		for id: String in regiments:
			if partner != "" and occupier(id) == partner:
				_liberate(id)
		for other: String in treaties[f].get("replaces", []):
			if flags.has(other):
				flags.erase(other)
				log_line("Договір «%s» втратив силу." % treaties[other].get("title", other))


func clear_flag(f: String) -> void:
	if not flags.has(f):
		return
	flags.erase(f)
	if f.begins_with("war_"):
		var p := f.trim_prefix("war_")
		war_score.erase(p)
		war_started.erase(p)
		war_goal.erase(p)


func _start_war(power: String) -> void:
	war_score[power] = 0
	war_started[power] = year
	war_goal[power] = "defend"
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in treaties:
		if flags.has(t) and str(treaties[t].get("ends_on_war", "")) == power:
			flags.erase(t)
			log_line("Війна розірвала договір «%s»." % treaties[t].get("title", t))
	log_line("[b]Війна![/b] %s — тепер ворог. Чекайте наступу на прикордонні полки." % _war_info(power).get("name", power))


func _make_peace(power: String, return_land: bool = true, terms: String = "") -> void:
	if not at_war(power):
		return
	var goal := str(war_goal.get(power, ""))
	var held_before := regiments_held_by(power)
	if return_land:
		for id: String in regiments:
			if occupier(id) == power:
				_liberate(id)
	if goal != "" and war_goal_met(goal, terms, held_before.size(), regiments_held_by(power).size()):
		var g: Dictionary = (data.diplomacy.get("war_goals", {}) as Dictionary).get(goal, {})
		apply_effects(g.get("reward", {}))
		log_line("[b]Мету війни досягнуто[/b] («%s»): %s" % [g.get("title", goal), g.get("reward_text", "")])
	elif goal != "":
		var g2: Dictionary = (data.diplomacy.get("war_goals", {}) as Dictionary).get(goal, {})
		add_stat("authority", -float(_war_rule("goal_failed_authority", 3)))
		log_line("Мети війни («%s») не досягнуто: авторитет −%d." % [g2.get("title", goal), int(_war_rule("goal_failed_authority", 3))])
	clear_flag(str(_war_info(power).get("flag", "war_" + power)))
	stats[power] = maxf(stat(power), _war_rule("relations_after_peace", 30))
	set_timed_flag("truce_" + power, int(_consistency("truce_after_peace", 3)) + (3 if terms == "triumph" else 0))
	log_line("[b]Мир.[/b] Війну з державою «%s» завершено." % _war_info(power).get("name", power))


## Шкала рахунку війни: ◀━━━━━|━━━━▶ з позначкою поточного рахунку.
func war_score_bar(power: String) -> String:
	var score := war_score_of(power)
	var cells := 21
	var pos := clampi(roundi((score + 100) / 200.0 * (cells - 1)), 0, cells - 1)
	var bar := ""
	for i in cells:
		if i == pos:
			bar += "◆"
		elif i == cells / 2:
			bar += "┃"
		else:
			bar += "─"
	return "−100 %s +100" % bar


## Рядок про війну для карток: рахунок, мета, пороги миру, полки у ворога.
func war_summary(power: String) -> String:
	var parts: PackedStringArray = ["рахунок %+d %%" % war_score_of(power)]
	var goal: Dictionary = (data.diplomacy.get("war_goals", {}) as Dictionary).get(str(war_goal.get(power, "")), {})
	if not goal.is_empty():
		parts.append("мета «%s» — %s" % [goal.get("title", ""), goal.get("desc", "")])
	var held := regiments_held_by(power).size()
	if held > 0:
		parts.append("у ворога %d полк(и/ів), кожен −%d %% щороку" % [held, absi(int(_war_rule("score_occupied_per_year", -5)))])
	parts.append("від %+d %% ворог просить миру, від %+d %% диктує свій" % [int(_war_rule("peace_offer_at", 50)), int(_war_rule("forced_peace_at", -50))])
	return "; ".join(parts)


## Полки, які зараз тримає ця держава.
func regiments_held_by(power: String) -> Array:
	var result: Array = []
	for id: String in regiments:
		if occupier(id) == power:
			result.append(id)
	return result


## Рахунок війни у відсотках: +100 — повна перемога, −100 — повна поразка.
func war_score_of(power: String) -> int:
	return int(war_score.get(power, 0))


func add_war_score(power: String, delta: int) -> void:
	if not at_war(power):
		return
	var cap := int(_war_rule("score_max", 100))
	war_score[power] = clampi(war_score_of(power) + delta, -cap, cap)


func _war_score_ok(req: Array) -> bool:
	return war_score_of(str(req[0])) >= int(req[1])


func war_goal_met(goal: String, terms: String, held_before: int, held_after: int) -> bool:
	var g: Dictionary = (data.diplomacy.get("war_goals", {}) as Dictionary).get(goal, {})
	match str(g.get("check", "")):
		"terms":
			return (g.get("terms", []) as Array).has(terms)
		"land":
			return held_after == 0 and terms != "dictated"
		"no_loss":
			return held_after == 0 and terms != "dictated"
	return false


## Лист після оголошення війни: гетьман обирає мету. Досягнута мета дає нагороду при мирі.
func war_goal_event(power: String) -> Dictionary:
	var name := str(_war_info(power).get("name", power))
	var opts: Array = []
	var goals: Dictionary = data.diplomacy.get("war_goals", {})
	for gid: String in goals:
		if gid.begins_with("_"):
			continue
		var g: Dictionary = goals[gid]
		if not bool(g.get("declare", true)):
			continue
		if str(g.get("check", "")) == "land" and regiments_held_by(power).is_empty():
			continue
		opts.append({"text": "%s — %s. Нагорода: %s" % [g.get("title", gid), g.get("desc", ""), g.get("reward_text", "")], "special": "war_goal", "power": power, "goal": gid, "effects": g.get("effects", {})})
	return {
		"id": "war_goal", "kind": "special", "title": "Мета війни з державою «%s»" % name, "requires_war": power,
		"letter": {"from": "Генеральний обозний", "signature": "Обозний генеральний", "place": "З табору", "seal": "starshyna"},
		"text": "Ясновельможний гетьмане! Полки збираються. Скажіть старшині, чого ми шукаємо в цій війні: від мети залежить, який мир вважатимуть перемогою. Досягнете її — авторитет і єдність зростуть; укладете мир, не досягши, — старшина нарікатиме.",
		"options": opts,
	}


## Договори, що діють зараз (ключі treaties у data/diplomacy.json — це прапорці).
func active_treaties() -> Array:
	var result: Array = []
	for t: String in (data.diplomacy.get("treaties", {}) as Dictionary):
		if flags.has(t):
			result.append(t)
	return result


## Скільки союзних військ дають договори проти цього ворога: total і by (назва договору → тис.).
func treaty_allies_for(enemy_side: String) -> Dictionary:
	var by: Dictionary = {}
	var total := 0.0
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in active_treaties():
		var n := float((treaties[t].get("allies", {}) as Dictionary).get(enemy_side, 0))
		if n > 0:
			by[str(treaties[t].get("title", t))] = n
			total += n
	for p: String in data.diplomacy.get("wars", {}):
		if flags.has("aid_" + p) and p != enemy_side and not at_war(p):
			var aid := float(_treaty_rule("aid_army", 8))
			by["Поміч: %s" % data.powers.get(p, p)] = aid
			total += aid
	return {"total": total, "by": by}


## Гроші від дружби з державами (relation_effects у diplomacy.json).
func relations_income() -> float:
	var total := 0.0
	for p: String in (data.diplomacy.get("relation_effects", {}) as Dictionary):
		if not p.begins_with("_"):
			total += float((relation_effect(p).get("per_year", {}) as Dictionary).get("money", 0))
	return total


func treaty_income() -> float:
	var total := 0.0
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in active_treaties():
		total += float(treaties[t].get("income", 0))
	return total


# ---------------------------------------------------------------- договори з картки держави

func treaty_partner(t: String) -> String:
	var tr: Dictionary = (data.diplomacy.get("treaties", {}) as Dictionary).get(t, {})
	return str(tr.get("partner", tr.get("ends_on_war", "")))


## Договори, які можна укласти чи вже укладено з державою (порядок — як у diplomacy.json).
func treaties_with(p: String) -> Array:
	var result: Array = []
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in treaties:
		if treaty_partner(t) == p and (treaties[t].has("sign") or flags.has(t)):
			result.append(t)
	return result


func _treaty_rule(key: String, default_value: Variant) -> Variant:
	return (data.diplomacy.get("treaty_rules", {}) as Dictionary).get(key, default_value)


## Чому договір зараз не укласти (порожньо — можна).
func treaty_sign_reason(t: String) -> String:
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	if not treaties.has(t) or not (treaties[t] as Dictionary).has("sign"):
		return "Цей договір не укладають за власним бажанням."
	if game_over:
		return "Гру завершено."
	if not event_queue.is_empty():
		return "Спершу вирішіть події року."
	if flags.has(t):
		return "Договір уже діє."
	var p := treaty_partner(t)
	var sign: Dictionary = treaties[t]["sign"]
	if at_war(p):
		return "Під час війни договорів не укладають: спершу мир."
	if power_points < int(sign.get("pp", 1)):
		return "Бракує очок влади: треба %d, лишилось %d." % [int(sign.get("pp", 1)), power_points]
	if stat("money") < float(sign.get("money", 0)):
		return "Бракує грошей: треба %d тис. зл." % int(sign.get("money", 0))
	if stat("authority") < float(sign.get("authority", 0)):
		return "Бракує авторитету: треба %d, є %d." % [int(sign.get("authority", 0)), roundi(stat("authority"))]
	if stat(p) < float(sign.get("relations", 50)):
		return "Відносини мають бути ≥ %d (зараз %d)." % [int(sign.get("relations", 50)), roundi(stat(p))]
	return ""


func sign_treaty(t: String) -> bool:
	if treaty_sign_reason(t) != "":
		return false
	var tr: Dictionary = data.diplomacy["treaties"][t]
	var sign: Dictionary = tr["sign"]
	power_points -= int(sign.get("pp", 1))
	add_stat("money", -float(sign.get("money", 0)))
	add_stat("authority", -float(sign.get("authority", 0)))
	var p := treaty_partner(t)
	contacted[p] = true
	set_flag(t)
	var shock := float((_treaty_rule("rival_shock", {}) as Dictionary).get(str(tr.get("kind", "")), 0))
	var hurt: PackedStringArray = []
	if shock != 0.0:
		for r: String in (data.diplomacy.get("rivals", {}) as Dictionary).get(p, []):
			add_stat(r, shock)
			hurt.append(str(data.powers.get(r, r)))
	log_line("Укладено договір: [b]%s[/b].%s" % [tr.get("title", t), (" Невдоволені: %s." % ", ".join(hurt)) if not hurt.is_empty() else ""])
	treaty_request_year[t] = year
	changed.emit()
	return true


func treaty_break_reason(t: String) -> String:
	if game_over:
		return "Гру завершено."
	if not event_queue.is_empty():
		return "Спершу вирішіть події року."
	if not flags.has(t):
		return "Договір не діє."
	if power_points < int(_treaty_rule("break_pp", 1)):
		return "Бракує очок влади."
	return ""


## Розірвати договір: партнер ображений, авторитет падає (слово гетьмана нічого не варте).
func break_treaty(t: String) -> bool:
	if treaty_break_reason(t) != "":
		return false
	power_points -= int(_treaty_rule("break_pp", 1))
	var p := treaty_partner(t)
	flags.erase(t)
	add_stat(p, float(_treaty_rule("break_relations", -25)))
	add_stat("authority", -float(_treaty_rule("break_authority", 5)))
	log_line("Гетьман розірвав договір «%s». %s ображена." % [data.diplomacy["treaties"][t].get("title", t), data.powers.get(p, p)])
	changed.emit()
	return true


## Обов'язки за договорами: партнер просить війська чи грошей (лист з двома відповідями).
func _queue_treaty_requests() -> void:
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in active_treaties():
		var req: Dictionary = treaties[t].get("request", {})
		if req.is_empty():
			continue
		if year - int(treaty_request_year.get(t, -100)) < int(_treaty_rule("request_cooldown", 2)):
			continue
		if rng.randf() >= float(_treaty_rule("request_chance", 0.3)):
			continue
		treaty_request_year[t] = year
		event_queue.append(treaty_request_event(t))


func treaty_request_event(t: String) -> Dictionary:
	var tr: Dictionary = data.diplomacy["treaties"][t]
	var req: Dictionary = tr["request"]
	var comply: Dictionary = (req["comply"] as Dictionary).duplicate(true)
	var refuse: Dictionary = (req["refuse"] as Dictionary).duplicate(true)
	refuse["special"] = "treaty_refuse"
	refuse["treaty"] = t
	var reqs: Array = []
	for key: String in (comply.get("effects", {}) as Dictionary):
		var v := float(comply["effects"][key])
		if key in ["money", "army"] and v < 0:
			reqs.append([key, ">=", -v])
	if not reqs.is_empty():
		comply["requires"] = reqs
	return {
		"id": "treaty_request", "kind": "special", "title": str(req.get("title", "")), "requires_flag": t,
		"letter": {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "starshyna"},
		"text": "%s\n\nЗа договором «%s». Якщо відмовити й відносини впадуть нижче %d, договір розірветься." % [req.get("text", ""), tr.get("title", t), int(_treaty_rule("break_below", 30))],
		"options": [comply, refuse],
	}


func _treaties_year() -> void:
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in active_treaties():
		var per_year: Dictionary = treaties[t].get("per_year", {})
		for key: String in per_year:
			add_stat(key, float(per_year[key]))


## Сусід із дуже поганими відносинами може сам оголосити війну.
func _ai_declare_wars() -> void:
	var wars: Dictionary = data.diplomacy.get("wars", {})
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for p: String in wars:
		if at_war(p) or stat(p) >= float(wars[p].get("declare_below", 15)):
			continue
		var protected := false
		for t: String in active_treaties():
			if str(treaties[t].get("ends_on_war", "")) == p:
				protected = true
		if flags.has("truce_" + p):
			protected = true  # нещодавнє перемир'я чи мир
		if protected or rng.randf() >= _war_rule("declare_chance", 0.34):
			continue
		set_flag(str(wars[p].get("flag", "war_" + p)))
		pending_war_news.append(p)


func _war_declared_event(power: String) -> Dictionary:
	var name := str(_war_info(power).get("name", power))
	return {
		"id": "war_news", "kind": "special", "title": "%s оголошує війну" % name, "requires_war": power,
		"letter": {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "starshyna"},
		"text": "Посли повернулися з недоброю звісткою: %s розірвало мир і збирає військо. Наступу чекати на прикордонні полки. Мир можна вибороти перемогами або перемовинами (вкладка «Зовнішня політика»)." % name,
		"options": [
			{"text": "Готуватися до оборони", "effects": {"morale": 3}},
			{"text": "Одразу слати послів про мир (2 тис. зл.)", "requires": [["money", ">=", 2]], "effects": {"money": -2}, "special": "peace_try", "power": power},
		],
	}


## Щороку на кожній війні: окуповані полки псують рахунок, далі або мир за вимогами,
## або ворог наступає на прикордонний полк.
func _queue_war_events() -> void:
	for p: String in active_wars():
		var held := regiments_held_by(p).size()
		if held > 0 and season == 0:
			add_war_score(p, int(_war_rule("score_occupied_per_year", -5)) * held)
		var score := war_score_of(p)
		var refused := flags.has("peace_refused_" + p)
		if score >= int(_war_rule("peace_offer_at", 50)) and not refused:
			event_queue.append(peace_terms_event(p, "offer"))
		elif score <= int(_war_rule("forced_peace_at", -50)) and not refused:
			event_queue.append(peace_terms_event(p, "dictate"))
		elif season == 0 and year - int(war_started.get(p, year)) >= int(_war_rule("tired_from", 4)) and absi(score) < 30 and rng.randf() < _war_rule("tired_chance", 0.35):
			event_queue.append(_white_peace_event(p))
		elif rng.randf() < float(_war_info(p).get("offensive_chance", 0.8)) * offensive_season_mult(p):
			var b := _war_offensive_battle(p)
			if not b.is_empty():
				var bev := battle_event(b, fill_regiment(str(_war_info(p).get("offensive_title", "Наступ")), str(b["target"])))
				bev["requires_war"] = p
				event_queue.append(bev)


## Як часто ворог наступає в цьому сезоні: rules.seasons.offensive.<держава> або .default.
func offensive_season_mult(p: String) -> float:
	var off: Dictionary = _season_rules().get("offensive", {})
	var arr: Array = off.get(p, off.get("default", []))
	return float(arr[season]) if arr.size() == 4 else 0.25


func fill_regiment(text: String, regiment_id: String) -> String:
	var r := data.regiment(regiment_id)
	return text.format({"regiment": str(r.get("name", "")), "regiment_loc": str(r.get("city_loc", r.get("city", "")))})


func _enemy_army(power: String) -> float:
	var info := _war_info(power)
	var range_arr: Array = info.get("army", [15, 25])
	var years := year - int(war_started.get(power, year))
	return float(rng.randi_range(int(range_arr[0]), int(range_arr[1]))) + float(info.get("army_per_war_year", 1)) * years


func _war_offensive_battle(power: String) -> Dictionary:
	var info := _war_info(power)
	var front: Array = []
	for id: String in info.get("front", []):
		if regiments.has(id) and regiments[id]["owner"] == PLAYER:
			front.append(id)
	if front.is_empty():
		for id: String in regiments:
			if regiments[id]["owner"] == PLAYER:
				front.append(id)
	if front.is_empty():
		return {}
	var target: String = front[rng.randi_range(0, front.size() - 1)]
	var loss_ruin := int(_war_rule("loss_ruin", 1))
	var crushed_ruin := int(_war_rule("crushed_ruin", 2))
	var pop := _war_rule("loss_population", -10)
	return {
		"enemy": _enemy_army(power), "enemy_side": power, "war": power, "target": target,
		"intro": fill_regiment(str(info.get("offensive_text", "")), target),
		"win": {"authority": 3, "morale": 3, "unity": 2},
		"draw": {"population": pop / 2.0, "ruin": {target: 1}},
		"loss": {"population": pop, "unity": -2, "ruin": {target: loss_ruin}, "loyalty": {target: -10}},
		"crushed": {"population": pop * 1.5, "unity": -4, "morale": -5, "ruin": {target: crushed_ruin}, "loyalty": {target: -20}},
		"retreat": {"population": pop * 0.7, "unity": -1, "ruin": {target: loss_ruin}},
	}


func _war_campaign_battle(power: String) -> Dictionary:
	return {
		"enemy": _enemy_army(power) * 0.9, "enemy_side": power, "war": power, "campaign": true,
		"intro": "Військо виступило в похід на землі ворога.",
		"win": {"money": 12, "authority": 5, "morale": 5, "cossacks": 3},
		"draw": {"morale": -2},
		"loss": {"unity": -3, "morale": -5, "authority": -3},
	}


func _war_battle_result(power: String, key: String, campaign: bool) -> void:
	var delta := 0
	match key:
		"rout":
			delta = int(_war_rule("score_rout", 35))
		"win":
			delta = int(_war_rule("score_win", 20))
		"draw":
			delta = int(_war_rule("score_draw", 0))
		"loss":
			delta = int(_war_rule("score_loss", -20))
		"crushed":
			delta = int(_war_rule("score_crushed", -35))
		"retreat":
			delta = int(_war_rule("score_retreat", -10))
	if campaign and key in ["rout", "win"]:
		delta += int(_war_rule("score_campaign_bonus", 10))
	add_war_score(power, delta)


## Мирні умови (war_peace_terms у data/diplomacy.json). mode: offer — ворог просить миру,
## ask — гетьман шле послів, dictate — ворог диктує. Кожна умова вимагає рахунку війни.
func peace_terms_event(power: String, mode: String) -> Dictionary:
	var name := str(_war_info(power).get("name", power))
	var score := war_score_of(power)
	var held := regiments_held_by(power).size()
	var goal: Dictionary = (data.diplomacy.get("war_goals", {}) as Dictionary).get(str(war_goal.get(power, "")), {})
	var goal_line := ("Мета війни: «%s» (%s)." % [goal.get("title", ""), goal.get("desc", "")]) if not goal.is_empty() else ""
	var letter := {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "starshyna"}
	var opts: Array = []
	if mode == "dictate" or (mode == "ask" and score < int(_war_rule("white_peace_min", -10))):
		var tier: Dictionary = {}
		for t: Dictionary in data.diplomacy.get("war_dictated_terms", []):
			if tier.is_empty() or score <= int(t.get("max_score", 0)):
				tier = t
		for t: Dictionary in [tier]:
			var o := {"text": str(t.get("text", "")), "effects": (t.get("effects", {}) as Dictionary).duplicate(), "special": "peace", "power": power,
				"return_land": bool(t.get("return_land", false)), "terms": "dictated"}
			if t.has("moscow_flags") and power == "moscow":
				o["set_flags"] = t["moscow_flags"]
				o["text"] = str(t.get("moscow_text", o["text"]))
			if t.has("requires"):
				o["requires"] = t["requires"]
			opts.append(o)
		opts.append({"text": "Битися до останнього" if mode == "dictate" else "Відкликати послів і битися далі",
			"effects": {"morale": 3, "commoners": -3} if mode == "dictate" else {}, "special": "continue_war", "power": power})
		var hard := "Держава «%s» готова замиритися лише на своїх умовах. Рахунок війни %d %%" % [name, score]
		if held > 0:
			hard += ", у їхніх руках %d наших полків" % held
		return {"id": "war_peace", "kind": "special", "title": "%s диктує мир" % name, "requires_war": power, "letter": letter,
			"text": hard + ". Що гірше йде війна, то тяжчі вимоги. " + goal_line, "options": opts}
	for t: Dictionary in data.diplomacy.get("war_peace_terms", []):
		if bool(t.get("needs_held", false)) and held == 0:
			continue
		var ttext := str(t.get("text", ""))
		if held == 0:
			ttext = ttext.replace(" і полки назад", "").replace(", полки назад", "")
		var goal_id := str(war_goal.get(power, ""))
		if goal_id != "" and war_goal_met(goal_id, str(t.get("id", "")), held, 0 if bool(t.get("return_land", false)) else held):
			ttext += " ★ мета війни"
		var o := {"text": "%s (від %d %%)" % [ttext, int(t.get("min", 0))], "effects": (t.get("effects", {}) as Dictionary).duplicate(),
			"special": "peace", "power": power, "return_land": bool(t.get("return_land", false)), "terms": str(t.get("id", "")),
			"requires_war_score": [power, int(t.get("min", 0))]}
		if mode == "offer" and str(t.get("id", "")) == "white":
			continue
		opts.append(o)
	opts.append({"text": "Воювати далі" if mode == "offer" else "Відкликати послів", "effects": {"cossacks": 2, "commoners": -2} if mode == "offer" else {},
		"special": "continue_war", "power": power})
	var intro := ("Після наших перемог посли держави «%s» приїхали просити миру." % name) if mode == "offer" else ("Наші посли прибули до двору держави «%s» говорити про мир." % name)
	var body := " Рахунок війни %+d %%: що вищий рахунок, то більше ворог поступиться." % score
	if held > 0:
		body += " Ворог тримає %d наших полків — без умови про їх повернення вони так і лишаться за ним." % held
	return {"id": "war_peace", "kind": "special", "title": ("%s просить миру" % name) if mode == "offer" else ("Перемовини з державою «%s»" % name),
		"requires_war": power, "letter": letter, "text": intro + body + " " + goal_line, "options": opts}


## Обидві сторони втомилися від довгої війни: мир без переможців.
func _white_peace_event(power: String) -> Dictionary:
	var name := str(_war_info(power).get("name", power))
	return {
		"id": "war_peace", "kind": "special", "title": "%s втомилася від війни" % name, "requires_war": power,
		"letter": {"from": "Генеральний писар", "signature": "Писар генеральний", "place": "З канцелярії", "seal": "starshyna"},
		"text": "Війна з державою «%s» тягнеться %d років. Обидва війська знекровлені, і посли пропонують мир без переможців: кожен лишається при своєму (рахунок війни %+d %%)." % [name, year - int(war_started.get(power, year)), war_score_of(power)],
		"options": [
			{"text": "Укласти мир без переможців", "effects": {"unity": 3, "commoners": 3}, "special": "peace", "power": power, "return_land": false, "terms": "white"},
			{"text": "Воювати далі", "effects": {"cossacks": 2, "commoners": -3}, "special": "continue_war", "power": power},
		],
	}


# ---------------------------------------------------------------- гетьман з-за Дніпра

## Покровитель суперника: лівобережний тримається Москви, правобережний — Корони.
## Чи переманено покровителя суперника: з ним добрі відносини, тож він не підтримує опору іншого берега.
func patron_won_over() -> bool:
	if not flags.has("split") or flags.has("united"):
		return false
	var p := rival_patron()
	return p != "" and not at_war(p) and stat(p) >= float((data.diplomacy.get("rival_ai", {}) as Dictionary).get("patron_friend", 60))


func rival_patron() -> String:
	return "moscow" if player_bank == "right" else "poland"


func _rival_turn() -> void:
	var ai: Dictionary = data.diplomacy.get("rival_ai", {})
	var acts: Array = ai.get("actions", [])
	var total := 0
	for a: Dictionary in acts:
		total += int(a.get("weight", 1))
	var pick := rng.randi_range(1, maxi(total, 1))
	var chosen: Dictionary = {}
	for a: Dictionary in acts:
		pick -= int(a.get("weight", 1))
		if pick <= 0:
			chosen = a
			break
	var id := str(chosen.get("id", "muster"))
	# Тихі роки: суперник лише збирає військо, без листа (менше однакових листів).
	if rng.randf() < float(ai.get("quiet_chance", 0.35)):
		id = "muster"
	if id == "envoy" and stat("other_bank") < 30:
		id = "agitate"
	var own: Array = []
	for rid: String in regiments:
		if regiments[rid]["owner"] == PLAYER and rid != capital_id:
			own.append(rid)
	if own.is_empty() and id in ["agitate", "raid"]:
		id = "muster"
	var reg: String = own[rng.randi_range(0, own.size() - 1)] if not own.is_empty() else ""
	var patron := rival_patron()
	var text := str(chosen.get("text", ""))
	for a: Dictionary in acts:
		if a.get("id", "") == id:
			text = str(a.get("text", ""))
	text = text.format({"rival": str(rival_character.get("name", "Суперник")), "regiment": str(data.regiment(reg).get("name", "")),
		"power": str(data.powers.get(patron, patron))})
	var opts: Array = []
	match id:
		"agitate":
			var hit := int(ai.get("agitate_loyalty", -12))
			opts = [
				{"text": "Послати полковникові дарунок (5 тис. зл.)", "requires": [["money", ">=", 5]], "effects": {"money": -5, "loyalty": {reg: 10}}},
				{"text": "Схопити підбурювачів", "effects": {"starshyna": -3, "loyalty": {reg: 5}, "other_bank": -3}},
				{"text": "Не зважати", "effects": {"loyalty": {reg: hit}, "defect_check": reg}},
			]
			text += " Вірність полковника зараз %d." % int(regiments[reg]["loyalty"])
		"patron":
			opts = [
				{"text": "Послати своїх послів навздогін (3 тис. зл.)", "requires": [["money", ">=", 3]], "effects": {"money": -3}},
				{"text": "Не зважати", "effects": {patron: float(ai.get("patron_relations", -4))}},
			]
		"muster":
			rival_army += 2.0
			for a: Dictionary in acts:
				if a.get("id", "") == "muster":
					text = str(a.get("text", "")).format({"rival": str(rival_character.get("name", "Суперник"))})
			log_line("%s Тепер у нього близько %d тис." % [text, roundi(rival_army)])
			return
		"raid":
			opts = [
				{"text": "Вислати погоню (мораль −3)", "requires": [["army", ">=", 5]], "effects": {"morale": -3, "population": -3, "other_bank": -3}},
				{"text": "Терпіти", "effects": {"population": -6, "ruin": {reg: 1}, "commoners": -2}},
			]
		"envoy":
			opts = [
				{"text": "Прийняти послів", "effects": {"other_bank": float(ai.get("envoy_relations", 6))}},
				{"text": "Прогнати: жодних перемовин із самозванцем", "effects": {"other_bank": -6, "cossacks": 2}},
			]
	rival_news = {
		"id": "rival_news", "kind": "special", "title": "Звістки з-за Дніпра",
		"letter": {"from": "Сотник прикордонної сотні", "signature": "Сотник", "place": "З прикордоння", "seal": "cossacks"},
		"text": text, "options": opts,
	}


## Полк із низькою вірністю переходить до суперника (шкала «чий полк» нижче порогу).
func _defect_check(_regiment_id: String) -> void:
	_sway_check()


## Полки, на які цього року наступає ворог (для позначок на карті).
func threatened_regiments() -> Array:
	var result: Array = []
	for ev: Dictionary in event_queue:
		var b: Dictionary = ev.get("battle", {})
		if b.has("target"):
			result.append(str(b["target"]))
	if pending_rival_attack != "" and not result.has(pending_rival_attack):
		result.append(pending_rival_attack)
	return result


# ---------------------------------------------------------------- опис наслідків

## «+5», «−10».
static func _signed(value: float) -> String:
	var n := roundi(value)
	if n > 0:
		return "+%d" % n
	if n < 0:
		return "−%d" % absi(n)
	return "0"


## Зміни показників людською мовою: «Старшина +10 (55 → 65)», «розорення: Полтавський полк +1».
## with_values — показувати, яким стане показник.
func describe_effects(effects: Dictionary, with_values: bool = true) -> PackedStringArray:
	var parts: PackedStringArray = []
	for key: String in effects:
		var v: Variant = effects[key]
		match key:
			"tension":
				continue  # прихована шкала
			"ruin":
				for id: String in (v as Dictionary):
					parts.append("розорення: %s полк %s" % [data.regiment(id).get("name", id), _signed(float(v[id]))])
			"loyalty":
				for id: String in (v as Dictionary):
					parts.append("вірність полковника: %s полк %s" % [data.regiment(id).get("name", id), _signed(float(v[id]))])
			"defect_check":
				parts.append("%s полк може перейти до суперника, якщо вірність упаде нижче 25" % data.regiment(str(v)).get("name", v))
			"lose_regiment":
				parts.append("%s полк перейде до суперника" % data.regiment(str(v)).get("name", v) if typeof(v) == TYPE_STRING else "один полк перейде до суперника")
			"sway":
				var who := {"rival": "полки суперника", "own": "наші полки", "all": "усі полки", "left": "полки Лівобережжя", "right": "полки Правобережжя"}
				for k: String in (v as Dictionary):
					parts.append("шкала «чий полк»: %s %s" % [str(who.get(k, str(data.regiment(k).get("name", k)) + " полк")), _signed(float(v[k]))])
			"rebel_regiment":
				parts.append("полк може збунтуватися" if str(v) == "random" else "%s полк збунтується" % data.regiment(str(v)).get("name", v))
			"pacify":
				parts.append("%s полк повернеться до послуху" % data.regiment(str(v)).get("name", v))
			"liberate":
				parts.append("%s полк повернеться під булаву" % data.regiment(str(v)).get("name", v))
			"gain_regiment":
				parts.append("%s полк перейде під вашу булаву" % data.regiment(str(v)).get("name", v))
			_:
				var name := data.stat_name(key).get_slice(",", 0)
				var d := float(v)
				if with_values:
					var now := stat(key)
					var after := now + d
					var scales: Array = data.rules.get("scales_0_100", [])
					if scales.has(key):
						after = clampf(after, 0.0, 100.0)
					elif after < 0:
						after = 0.0
					parts.append("%s %s (%d → %d)" % [name, _signed(d), roundi(now), roundi(after)])
				else:
					parts.append("%s %s" % [name, _signed(d)])
	return parts


## Що змінять прапорці: договори, війни, мир.
func describe_flags(set_list: Array, clear_list: Array) -> PackedStringArray:
	var parts: PackedStringArray = []
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	var wars: Dictionary = data.diplomacy.get("wars", {})
	for f: String in set_list:
		if treaties.has(f):
			var tr: Dictionary = treaties[f]
			var allies: PackedStringArray = []
			for enemy: String in (tr.get("allies", {}) as Dictionary):
				allies.append("%d тис. проти %s" % [int(tr["allies"][enemy]), _enemy_gen(enemy)])
			var line := "діятиме договір «%s»" % tr.get("title", f)
			if not allies.is_empty():
				line += ": союзне військо %s" % ", ".join(allies)
			var yearly := describe_effects(tr.get("per_year", {}), false)
			if float(tr.get("income", 0)) > 0:
				yearly.append("Скарбниця +%d" % int(tr["income"]))
			if not yearly.is_empty():
				line += "; щороку " + ", ".join(yearly)
			parts.append(line)
			for old: String in tr.get("replaces", []):
				if flags.has(old):
					parts.append("скасує договір «%s»" % treaties[old].get("title", old))
		elif f.begins_with("war_") and wars.has(f.trim_prefix("war_")):
			var p := f.trim_prefix("war_")
			if not at_war(p):
				var line := "ВІЙНА з державою «%s»: щороку наступ на прикордонні полки" % wars[p].get("name", p)
				for t: String in active_treaties():
					if str(treaties[t].get("ends_on_war", "")) == p:
						line += "; розірве договір «%s»" % treaties[t].get("title", t)
				parts.append(line)
		elif f == "andrusovo":
			parts.append("Андрусівський поділ: інший берег опиратиметься унії вдвічі сильніше")
		elif f == "split_delayed":
			parts.append("розкол відкладено (лише раз за гру)")
		elif f.begins_with("dead_"):
			parts.append("%s загине" % data.figure(f.trim_prefix("dead_")).get("name", f))
		elif f.begins_with("gone_"):
			parts.append("%s зійде з політичної сцени" % data.figure(f.trim_prefix("gone_")).get("name", f))
	for f: String in clear_list:
		if f.begins_with("war_") and at_war(f.trim_prefix("war_")):
			parts.append("мир із державою «%s»" % wars[f.trim_prefix("war_")].get("name", f))
		elif treaties.has(f) and flags.has(f):
			parts.append("скасує договір «%s»" % treaties[f].get("title", f))
	return parts


func _enemy_gen(side: String) -> String:
	var names := {"moscow": "Москви", "poland": "Корони", "crimea": "орди", "ottomans": "турків", "rival": "суперника з-за Дніпра"}
	return str(names.get(side, side))


## Повний опис наслідків варіанта в листі.
func describe_option(opt: Dictionary) -> String:
	var eff := describe_effects(opt.get("effects", {}))
	var parts: PackedStringArray = []
	if not eff.is_empty():
		parts.append(", ".join(eff))
	parts.append_array(describe_flags(opt.get("set_flags", []), opt.get("clear_flags", [])))
	var timed: Dictionary = opt.get("set_timed_flags", {})
	for f: String in timed:
		var p := f.get_slice("_", 1)
		var pname := str(data.powers.get(p, p))
		if f.begins_with("truce_"):
			parts.append("%d р. без нападів: %s" % [int(timed[f]), pname])
		elif f.begins_with("grudge_"):
			parts.append("%d р. без пропозицій: %s ображена" % [int(timed[f]), pname])
	if opt.has("chance_flags"):
		var cf: Dictionary = opt["chance_flags"]
		var risk := describe_flags(cf.get("flags", []), [])
		if not risk.is_empty():
			parts.append("з імовірністю %d %%: %s" % [roundi(float(cf.get("chance", 0.5)) * 100.0), "; ".join(risk)])
	if opt.has("repeat_next_year_chance"):
		parts.append("з імовірністю %d %% подія повториться наступного року" % roundi(float(opt["repeat_next_year_chance"]) * 100.0))
	match str(opt.get("special", "")):
		"split":
			parts.append("полки іншого берега відійдуть до суперника; відносини з іншим берегом стануть %d" % int(opt.get("other_bank", 30)))
		"union_council":
			parts.append("рада про унію: за вдачі Гетьманщина знову єдина")
		"deposition_risk":
			parts.append("ризик 1 з 6 втратити булаву")
		"peace":
			var pw := str(opt.get("power", ""))
			var line := "мир із державою «%s»" % _war_info(pw).get("name", "")
			var held := 0
			for id: String in regiments:
				if occupier(id) == pw:
					held += 1
			if held > 0:
				line += "; окуповані полки (%d) %s" % [held, "повернуться" if bool(opt.get("return_land", true)) else "лишаться за ворогом"]
			parts.append(line)
		"continue_war":
			parts.append("війна триває, рахунок війни скидається до 0")
		"peace_try":
			parts.append("спроба миру: 2d6 + рахунок війни × 2 + авторитет/10 ≥ 10")
	if opt.has("battle"):
		parts.append(describe_battle(opt["battle"]))
	for i in parts.size():
		parts[i] = parts[i].left(1).to_upper() + parts[i].substr(1)
	return ".\n".join(parts)


## Коротко про бій: сили й наслідки перемоги та поразки.
func describe_battle(b: Dictionary) -> String:
	var enemy := rival_army if str(b.get("enemy", "")) == "rival" else float(b.get("enemy", 10))
	enemy *= float(b.get("fortress_mult", 1.0))
	var ally := float(b.get("ally", 0)) + float(treaty_allies_for(str(b.get("enemy_side", ""))).get("total", 0))
	var probe := b.duplicate()
	probe["ally"] = ally
	var ours := our_strength(probe)
	var text := "бій: ворог ~%d тис., наша сила ~%d" % [roundi(enemy), roundi(ours)]
	if ally > 0:
		text += " (із союзниками %d тис.)" % roundi(ally)
	var win := describe_effects(b.get("win", {}), false)
	var loss := describe_effects(b.get("loss", {}), false)
	if b.has("gain_regiment"):
		win.append("полк наш")
	if b.has("retake"):
		win.append("полк знову наш")
	if b.has("suppress"):
		win.append("бунт придушено")
	text += ". Перемога: %s. Поразка: %s" % [", ".join(win) if not win.is_empty() else "без наслідків", ", ".join(loss) if not loss.is_empty() else "без наслідків"]
	return text


# ---------------------------------------------------------------- окупація й бунти

func _occupy(id: String, power: String) -> void:
	regiments[id]["owner"] = power
	regiments[id]["rebel"] = false
	log_line("[b]Окупація![/b] %s полк зайняло військо держави «%s». Податків і козаків звідти більше немає." % [data.regiment(id).get("name", id), data.powers.get(power, power)])


func _liberate(id: String) -> void:
	if occupier(id) == "":
		return
	regiments[id]["owner"] = PLAYER
	regiments[id]["loyalty"] = maxi(int(regiments[id]["loyalty"]), 50)
	log_line("%s полк знову під нашою булавою: окупантів вигнано." % data.regiment(id).get("name", id))


func _rebel(id: String, reason: String) -> void:
	if not regiments.has(id) or regiments[id]["owner"] != PLAYER or id == capital_id or bool(regiments[id].get("rebel", false)):
		return
	regiments[id]["rebel"] = true
	regiments[id]["loyalty"] = mini(int(regiments[id]["loyalty"]), int(data.rules.get("regiment_status", {}).get("rebel_loyalty", 15)))
	add_stat("army", -1)
	pending_rebellions.append(id)
	log_line("[b]Бунт![/b] %s полк вийшов з послуху%s. Він не платить податків і не дає козаків." % [data.regiment(id).get("name", id), reason])


func _pacify(id: String, loyalty: int) -> void:
	if not regiments.has(id) or not bool(regiments[id].get("rebel", false)):
		return
	regiments[id]["rebel"] = false
	regiments[id]["loyalty"] = maxi(int(regiments[id]["loyalty"]), loyalty)
	add_stat("army", 1)
	log_line("%s полк замирено й повернуто до послуху." % data.regiment(id).get("name", id))


func _random_own_regiment(max_loyalty: int = 101) -> String:
	var ids: Array = []
	for id: String in regiments:
		if is_controlled(id) and id != capital_id and int(regiments[id]["loyalty"]) < max_loyalty:
			ids.append(id)
	return ids[rng.randi_range(0, ids.size() - 1)] if not ids.is_empty() else ""


## Щороку: окуповані й бунтівні полки шкодять єдності, невірні полки бунтують,
## бунтівні або вщухають, або переходять до суперника.
func _regiments_year() -> void:
	var rr: Dictionary = data.rules.get("regiment_status", {})
	for id: String in regiments:
		var r: Dictionary = regiments[id]
		if occupier(id) != "":
			add_stat("unity", float(rr.get("occupied_unity", -1)))
		elif bool(r.get("rebel", false)):
			add_stat("unity", float(rr.get("rebel_unity", -2)))
			r["loyalty"] = int(r["loyalty"]) + int(rr.get("rebel_calm", 5))
			if int(r["loyalty"]) >= int(rr.get("calm_at", 45)):
				_pacify(id, int(r["loyalty"]))
			elif flags.has("split") and not flags.has("united") and rng.randf() < float(rr.get("rebel_defect_chance", 0.17)):
				r["owner"] = RIVAL
				r["rebel"] = false
				log_line("Бунтівний %s полк присягнув гетьманові з-за Дніпра." % data.regiment(id).get("name", id))
		elif r["owner"] == PLAYER and id != capital_id and int(r["loyalty"]) < int(rr.get("revolt_below", 20)):
			if rng.randf() < float(rr.get("revolt_chance", 0.35)) * float(char_rule("revolt_mult", 1.0)):
				_rebel(id, ": полковник не хоче коритися")
	if stat("commoners") < float(rr.get("unrest_below", 20)) or stat("cossacks") < float(rr.get("unrest_below", 20)):
		if rng.randf() < float(rr.get("unrest_chance", 0.3)) * float(char_rule("revolt_mult", 1.0)):
			var rid := _random_own_regiment(60)
			if rid != "":
				_rebel(rid, ": люд не витримав утисків")


func _rebellion_event(id: String) -> Dictionary:
	var reg := data.regiment(id)
	var name := str(reg.get("name", id))
	var name_loc := name.trim_suffix("ий") + "ому" if name.ends_with("ий") else name
	return {
		"id": "rebellion", "kind": "special", "title": "Бунт у %s полку" % name_loc,
		"letter": {"from": "Генеральний осавул", "signature": "Осавул генеральний", "place": "З походу", "seal": "starshyna"},
		"text": "%s полк вийшов з послуху: полковник зачинив місто, податків не шле, козаків не дає. Якщо бунт не вгамувати, полк може перейти до ворога." % name,
		"options": [
			{"text": "Придушити силою", "battle": {"enemy": float(data.rules.get("regiment_status", {}).get("rebel_army", 7)), "enemy_side": "rebels", "suppress": id,
				"win": {"cossacks": -2, "ruin": {id: 1}}, "draw": {"unity": -2}, "loss": {"unity": -3, "authority": -2}}},
			{"text": "Піти на поступки (8 тис. зл.)", "requires": [["money", ">=", 8]], "effects": {"money": -8, "starshyna": -3, "pacify": id}},
			{"text": "Чекати, доки бунт ущухне", "effects": {}, "hint": "Бунт триває: єдність −2 щороку; вірність росте на 5 за рік, і при 45 полк ущухне сам. Після розколу полк може перейти до суперника."},
		],
	}


func _count_where(kind: String) -> int:
	var n := 0
	for id: String in regiments:
		if kind == "occupied" and occupier(id) != "":
			n += 1
		elif kind == "rebel" and bool(regiments[id].get("rebel", false)):
			n += 1
	return n
