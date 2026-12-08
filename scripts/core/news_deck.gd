class_name NewsDeck
extends RefCounted
## Колода звісток: випадкові події без вибору (data/news.json).
##
## Щоходу гра тягне з колоди кілька карток (draws.year у річному режимі, draws.season —
## у сезонному) і показує їх одним листом «Звістки» з єдиною кнопкою.
## Як тягнемо картку:
##   1. Тон: добра / погана / нейтральна за пропорцією tones (40 / 40 / 20);
##      частку поганих множить хитка сила влади (Grip.bad_news_mult).
##      Якщо карток якогось тону зараз немає, пропорцію перераховуємо між рештою.
##   2. Картку цього тону — за вагою: rarity (common / uncommon / rare) або weight,
##      помножена на weight_mods, коли їхні умови справджуються.
## Картка доступна, лише якщо не суперечить стану гри — ті самі правила, що й для подій
## (RuinaGame.event_conflict: hostile, friendly, figures), плюс її роки, сезон, тригери,
## умови й полк-ціль. Витягнута картка йде у «відбій» на cooldown років (once — назавжди),
## а з кожним тегом (tag) за рік буває лише одна картка: добрий і поганий урожай разом не прийдуть.
## excludes_events — події-листи, з якими картка не приходить у той самий рік
## (наприклад, звістка про урожай і сезонний лист про жнива).

const SEASON_IDS := ["winter", "spring", "summer", "autumn"]


static func deck(game: RuinaGame) -> Dictionary:
	return game.data.news


## Поточний сезон (у сезонному режимі) або порожньо (хід = рік).
static func current_season(game: RuinaGame) -> String:
	if game.has_method("season_id"):
		return str(game.call("season_id"))
	return ""


## Скільки карток тягнути цього ходу.
static func draws(game: RuinaGame) -> int:
	var d: Dictionary = deck(game).get("draws", {})
	return int(d.get("season", 1)) if current_season(game) != "" else int(d.get("year", 2))


## Чому картка зараз недоступна (порожньо — доступна).
static func card_block_reason(game: RuinaGame, card: Dictionary) -> String:
	var id := str(card.get("id", ""))
	if game.news_discard.has(id):
		var drawn := int(game.news_discard[id])
		if bool(card.get("once", false)):
			return "уже була"
		if game.year - drawn < int(card.get("cooldown", deck(game).get("default_cooldown", 4))):
			return "у відбої"
	var tag := str(card.get("tag", ""))
	if tag != "" and int(game.news_tags.get(tag, -1)) == game.year:
		return "цього року вже була звістка «%s»" % tag
	if game.year < int(card.get("year_from", 0)) or game.year > int(card.get("year_to", 9999)):
		return "не ті роки"
	var season := current_season(game)
	if season != "" and card.has("season"):
		var s: Variant = card["season"]
		var ok := (s as Array).has(season) if typeof(s) == TYPE_ARRAY else str(s) == season
		if not ok:
			return "не та пора року"
	for eid: String in card.get("excludes_events", []):
		if int(game.last_fired.get(eid, -1)) == game.year:
			return "цього року вже була подія %s" % eid
		for q: Dictionary in game.event_queue:
			if str(q.get("id", "")) == eid:
				return "у черзі вже є подія %s" % eid
	var conflict := game.event_conflict(card)
	if conflict != "":
		return conflict
	var triggers: Array = card.get("triggers", [])
	if not triggers.is_empty():
		var any := false
		for t: Dictionary in triggers:
			if game._trigger_matches(t):
				any = true
		if not any:
			return "не той стан"
	if not game._conditions_all(card.get("conditions", [])):
		return "не ті умови"
	if card.has("target") and target_candidates(game, card).is_empty():
		return "немає відповідного полку"
	return ""


## Полки, яких може стосуватися картка: свої, не бунтівні, з переліку regiments (якщо є),
## і з потрібним рівнем руїни (ruin_below / ruin_from).
static func target_candidates(game: RuinaGame, card: Dictionary) -> Array:
	var list: Array = card.get("regiments", [])
	var result: Array = []
	for id: String in game.regiments:
		if not game.is_controlled(id):
			continue
		if not list.is_empty() and not list.has(id):
			continue
		var ruin := int(game.regiments[id].get("ruin", 0))
		if card.has("ruin_below") and ruin >= int(card["ruin_below"]):
			continue
		if card.has("ruin_from") and ruin < int(card["ruin_from"]):
			continue
		result.append(id)
	result.sort()
	return result


static func card_weight(game: RuinaGame, card: Dictionary) -> float:
	var rarity: Dictionary = deck(game).get("rarity", {})
	var w := float(card.get("weight", rarity.get(str(card.get("rarity", "common")), 6)))
	for m: Array in card.get("weight_mods", []):
		if game._condition([m[0], m[1], m[2]]):
			w *= float(m[3])
	for f: String in (card.get("weight_flags", {}) as Dictionary):
		if game.flags.has(f):
			w *= float(card["weight_flags"][f])
	return maxf(w, 0.0)


## Тягне одну картку. Повертає {} — якщо колода порожня.
static func draw_card(game: RuinaGame) -> Dictionary:
	var by_tone: Dictionary = {}
	for card: Dictionary in deck(game).get("cards", []):
		if card_block_reason(game, card) != "":
			continue
		var w := card_weight(game, card)
		if w <= 0.0:
			continue
		var tone := str(card.get("tone", "neutral"))
		if not by_tone.has(tone):
			by_tone[tone] = []
		by_tone[tone].append([card, w])
	if by_tone.is_empty():
		return {}
	var tones: Dictionary = (deck(game).get("tones", {"good": 0.4, "bad": 0.4, "neutral": 0.2}) as Dictionary).duplicate()
	# Хитка влада — лихих звісток більше (Grip).
	tones["bad"] = float(tones.get("bad", 0.0)) * Grip.bad_news_mult(game)
	var total := 0.0
	for t: String in by_tone:
		total += float(tones.get(t, 0.0))
	var pick := game.rng.randf() * total
	var tone_pick := ""
	for t: String in by_tone:
		pick -= float(tones.get(t, 0.0))
		tone_pick = t
		if pick <= 0.0:
			break
	var pool: Array = by_tone[tone_pick]
	var wsum := 0.0
	for pair: Array in pool:
		wsum += float(pair[1])
	var r := game.rng.randf() * wsum
	for pair: Array in pool:
		r -= float(pair[1])
		if r <= 0.0:
			return pair[0]
	return pool[-1][0]


## Розігрує картку: обирає полк, кидає діапазони ефектів, кладе картку у відбій.
## Повертає {"card", "title", "text", "effects", "regiment"}.
static func play_card(game: RuinaGame, card: Dictionary) -> Dictionary:
	var rid := ""
	if card.has("target"):
		var cands := target_candidates(game, card)
		rid = cands[game.rng.randi_range(0, cands.size() - 1)]
	var effects: Dictionary = {}
	var src: Dictionary = card.get("effects", {})
	for key: String in src:
		var v: Variant = src[key]
		if typeof(v) == TYPE_ARRAY:
			effects[key] = float(game.rng.randi_range(int(v[0]), int(v[1])))
		else:
			effects[key] = v
	var reg_eff: Dictionary = card.get("regiment_effects", {})
	for key: String in reg_eff:
		if rid != "":
			var rv: Variant = reg_eff[key]
			effects[key] = {rid: game.rng.randi_range(int(rv[0]), int(rv[1])) if typeof(rv) == TYPE_ARRAY else int(rv)}
	game.news_discard[str(card["id"])] = game.year
	if str(card.get("tag", "")) != "":
		game.news_tags[str(card["tag"])] = game.year
	var text := game.fill_regiment(game.fill(str(card.get("text", ""))), rid) if rid != "" else game.fill(str(card.get("text", "")))
	var title := game.fill_regiment(str(card.get("title", "")), rid) if rid != "" else str(card.get("title", ""))
	return {"card": card, "title": title, "text": text, "effects": effects, "regiment": rid, "tone": str(card.get("tone", "neutral"))}


static func tone_mark(tone: String) -> String:
	match tone:
		"good":
			return "▲"
		"bad":
			return "▼"
	return "●"


## Лист «Звістки» з усіма картками ходу або {}, якщо нічого не витягли.
static func news_letter(game: RuinaGame) -> Dictionary:
	var played: Array = []
	var dc: Dictionary = deck(game).get("draw_chance", {})
	var chance := float(dc.get("season", 1.0)) if current_season(game) != "" else float(dc.get("year", 1.0))
	for i in draws(game):
		if game.rng.randf() >= chance:
			continue
		var card := draw_card(game)
		if card.is_empty():
			break
		played.append(play_card(game, card))
	return build_letter(game, played)


static func build_letter(game: RuinaGame, played: Array) -> Dictionary:
	if played.is_empty():
		return {}
	var combined: Dictionary = {}
	var parts: PackedStringArray = []
	for p: Dictionary in played:
		var eff: Dictionary = p["effects"]
		_merge(combined, eff)
		var line := "[b]%s %s.[/b] %s" % [tone_mark(str(p["tone"])), p["title"], p["text"]]
		var desc := game.describe_effects(eff, false)
		if not desc.is_empty():
			line += " [i](%s)[/i]" % ", ".join(desc)
		parts.append(line)
	for key: String in combined.keys():
		if typeof(combined[key]) != TYPE_DICTIONARY and is_zero_approx(float(combined[key])):
			combined.erase(key)
	var title := str(played[0]["title"]) if played.size() == 1 else "Звістки"
	return {
		"id": "news", "kind": "news", "title": title,
		"letter": deck(game).get("letter", {}),
		"text": "\n\n".join(parts),
		"cards": played,
		"options": [{"text": str(deck(game).get("button", "Взяти до відома")), "effects": combined}],
	}


## Звістки показуємо після листів-рішень, а рішення могли змінити стан: укладено мир,
## полк утрачено, відносини впали. Картки, що тепер суперечать стану, прибираємо
## й повертаємо в колоду. Повертає оновлений лист або {}, якщо не лишилося нічого.
static func revalidate(game: RuinaGame, letter: Dictionary) -> Dictionary:
	var kept: Array = []
	var changed := false
	for p: Dictionary in letter.get("cards", []):
		var card: Dictionary = p["card"]
		var ok := game.event_conflict(card) == ""
		var rid := str(p.get("regiment", ""))
		if ok and rid != "" and not game.is_controlled(rid):
			ok = false
		var triggers: Array = card.get("triggers", [])
		if ok and not triggers.is_empty():
			ok = false
			for t: Dictionary in triggers:
				if game._trigger_state_matches(t):
					ok = true
		if ok:
			kept.append(p)
		else:
			changed = true
			game.news_discard.erase(str(card["id"]))
			if str(card.get("tag", "")) != "":
				game.news_tags.erase(str(card["tag"]))
	if not changed:
		return letter
	return build_letter(game, kept)


## Записує звістки в літопис, коли гравець їх прочитав.
static func log_letter(game: RuinaGame, letter: Dictionary) -> void:
	for p: Dictionary in letter.get("cards", []):
		game.log_line("[b]Звістка.[/b] %s %s" % [tone_mark(str(p["tone"])), p["title"]])


static func _merge(into: Dictionary, eff: Dictionary) -> void:
	for key: String in eff:
		var v: Variant = eff[key]
		if typeof(v) == TYPE_DICTIONARY:
			if not into.has(key):
				into[key] = {}
			for k: String in (v as Dictionary):
				into[key][k] = int(into[key].get(k, 0)) + int(v[k])
		else:
			into[key] = float(into.get(key, 0.0)) + float(v)
