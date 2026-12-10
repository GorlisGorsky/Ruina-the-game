class_name ForeignCard
extends RefCounted
## Картка держави у вкладці «Зовнішня політика»: відносини й чому вони змінюються,
## що держава хоче, що дає дружба й ворожнеча, договори (укласти чи розірвати)
## і всі розпорядження саме щодо неї — без списків вибору цілі.

const RED := "#a01010"
const GREEN := "#2e6b3a"
const OCHRE := "#8a5a10"


static func fill(screen: Node, box: VBoxContainer, pid: String) -> void:
	var game: RuinaGame = screen.game
	var data: GameData = screen.data
	screen._clear(box)
	if pid == "hetmanate":
		_overview(screen, box, game, data)
		return
	var title := str(data.powers.get(pid, pid))
	screen._add_header(box, title)
	var t: PackedStringArray = []
	var rel := game.stat(pid)
	if pid == "other_bank":
		# Це не відносини, а терези берегів (−100…+100, як у смузі показників).
		t.append("[b]Терези: [color=%s]%s[/color][/b]" % [_rel_hex(rel), TwoBanks.scales_text(game)])
		t.append("[i]Усе про розкол — на вкладці «Розкол» (печатка внизу).[/i]")
	else:
		t.append("[b]Відносини: [color=%s]%d — %s[/color][/b]" % [_rel_hex(rel), roundi(rel), game.relation_level(pid)])
	var wp := _power_window(data, pid)
	var status := _status(game, data, pid, wp)
	if status != "":
		t.append("Стан: " + status)
	if wp.has("wants"):
		t.append("[i]Хоче: %s. Злить: %s.[/i]" % [wp["wants"], wp["angers"]])
	elif str(wp.get("text", "")) != "":
		t.append("[i]%s[/i]" % wp["text"])
	var why := _year_reasons(game, pid)
	if why != "":
		t.append("Цього року: " + why)
	var fx := _effects_line(game, data, pid)
	if fx != "":
		t.append(fx)
	if game.at_war(pid):
		t.append(("[color=%s][b]Війна[/b][/color]: %s. Союзні війська в боях: %s." % [
			RED, game.war_summary(pid), _allies_text(screen, game, pid)]).replace("..", "."))
		t.append("[code]%s[/code]" % game.war_score_bar(pid))
	var occupied: PackedStringArray = []
	for r: Dictionary in data.regiments:
		if game.occupier(r["id"]) == pid:
			occupied.append(str(r["name"]))
	if not occupied.is_empty():
		t.append("[color=%s]Окуповано: %s.[/color] Викупити чи відбити полк — на вкладці «Карта»: торкніться полку." % [RED, ", ".join(occupied)])
	if pid == "other_bank":
		_other_bank_lines(game, data, t)
	if pid == "sich":
		var sich: Dictionary = data.windows.get("sich", {})
		t.append("[i]%s[/i]" % sich.get("drift", ""))
	screen._add_text(box, "\n".join(t), 20)

	var acts := card_actions(game, data, pid)
	if not acts.is_empty():
		screen._add_header(box, "Розпорядження")
		if game.phase() == "events":
			screen._add_text(box, "[i]Спершу дайте відповідь на листи року (вкладка «Карта»).[/i]", 20)
		for pair: Array in acts:
			screen._add_action_row(box, pair[0], str(pair[1]), true)

	var treaties := game.treaties_with(pid)
	if not treaties.is_empty():
		screen._add_header(box, "Договори")
		for tid: String in treaties:
			_treaty_row(screen, box, game, data, tid)


## Розпорядження для картки: [дія, ціль]. Ті, що зараз не мають сенсу, сховано
## (мир — лише під час війни, оголосити війну — лише в мирі тощо).
static func card_actions(game: RuinaGame, data: GameData, pid: String) -> Array:
	var result: Array = []
	for own: bool in [true, false]:
		for a: Dictionary in data.actions:
			if game.action_window(a) != "foreign" or not game.action_relevant(a):
				continue
			if own == (a.get("characters", []) as Array).is_empty():
				continue
			var ap := game.action_power(a)
			var kind := str(a.get("target", ""))
			if ap != "":
				if ap == pid or (ap == "all" and pid == "hetmanate"):
					result.append([a, ""])
			elif kind == "power":
				if pid == "hetmanate" or not data.powers.has(pid):
					continue
				if a.has("powers") and not (a["powers"] as Array).has(pid):
					continue
				if _relevant(game, a, pid):
					result.append([a, pid])
			elif kind == "war_power":
				if game.at_war(pid):
					result.append([a, pid])
	return result


static func _relevant(game: RuinaGame, a: Dictionary, pid: String) -> bool:
	match str(a.get("special", "")):
		"declare_war", "truce", "subsidy":
			return not game.at_war(pid)
		"aid", "incite":
			return not game.at_war(pid) and not game.active_wars().is_empty()
	return true


static func _power_window(data: GameData, pid: String) -> Dictionary:
	for p: Dictionary in data.windows.get("powers", []):
		if p["id"] == pid:
			return p
	return {}


static func _status(game: RuinaGame, data: GameData, pid: String, wp: Dictionary) -> String:
	var parts: PackedStringArray = []
	if game.at_war(pid):
		parts.append("[color=%s][b]війна[/b][/color] (з %d р.)" % [RED, int(game.war_started.get(pid, game.year))])
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for t: String in game.active_treaties():
		if game.treaty_partner(t) == pid:
			parts.append("договір «%s»" % str(treaties[t].get("title", t)).get_slice(" (", 0))
	if game.flags.has("truce_" + pid):
		parts.append("перемир'я до %d р." % int(game.timed_flags.get("truce_" + pid, game.year)))
	if game.flags.has("aid_" + pid):
		parts.append("шле військо на поміч")
	if parts.is_empty():
		for pair: Array in wp.get("statuses", []):
			var f := str(pair[0])
			if f == "" or game.flags.has(f):
				if not game.data.diplomacy.get("treaties", {}).has(f):
					parts.append(str(pair[1]).to_lower() if f == "" and pid in ["moscow", "poland", "crimea", "ottomans"] else str(pair[1]))
				break
	if parts.is_empty() and pid in ["moscow", "poland", "crimea", "ottomans"]:
		parts.append("мир")
	return ", ".join(parts)


## «+2 договір…, −1 без посольств…» — з прогнозу року (year_parts).
static func _year_reasons(game: RuinaGame, pid: String) -> String:
	var parts: Array = game.year_parts().get(pid, [])
	if parts.is_empty():
		return "без змін."
	var out: PackedStringArray = []
	var total := 0.0
	for p: Array in parts:
		total += float(p[1])
		out.append("%s %s" % [UiUtil.signed(float(p[1])), str(p[0])])
	return "[b]%s[/b] (%s)." % [UiUtil.signed(total), "; ".join(out)]


static func _effects_line(game: RuinaGame, data: GameData, pid: String) -> String:
	var fx: Dictionary = (data.diplomacy.get("relation_effects", {}) as Dictionary).get(pid, {})
	if fx.is_empty():
		return ""
	var now := game.relation_effect(pid)
	var lines: PackedStringArray = []
	var friend: Dictionary = fx.get("friend", {})
	var hostile: Dictionary = fx.get("hostile", {})
	if now.get("kind", "") == "friend":
		lines.append("[color=%s]Діє дружба:[/color] %s." % [GREEN, now.get("text", "")])
	elif now.get("kind", "") == "hostile":
		lines.append("[color=%s]Діє ворожнеча:[/color] %s." % [RED, now.get("text", "")])
	if now.get("kind", "") != "friend" and not friend.is_empty():
		lines.append("Від %d — %s." % [int(friend.get("from", 70)), friend.get("text", "")])
	if now.get("kind", "") != "hostile" and not hostile.is_empty():
		lines.append("Нижче %d — %s." % [int(hostile.get("below", 25)), hostile.get("text", "")])
	var war: Dictionary = (data.diplomacy.get("wars", {}) as Dictionary).get(pid, {})
	if not war.is_empty() and not game.at_war(pid):
		lines.append("Нижче %d може оголосити війну (якщо немає договору чи перемир'я)." % int(war.get("declare_below", 15)))
	return "\n".join(lines)


static func _allies_text(screen: Node, game: RuinaGame, pid: String) -> String:
	var al := game.treaty_allies_for(pid)
	if float(al["total"]) <= 0.0:
		return "немає"
	var parts: PackedStringArray = []
	for k: String in (al["by"] as Dictionary):
		parts.append("%s %d тис." % [k.get_slice(" (", 0), int(al["by"][k])])
	return ", ".join(parts)


static func _other_bank_lines(game: RuinaGame, data: GameData, t: PackedStringArray) -> void:
	if not TwoBanks.active(game):
		return
	var rp := game.rival_patron()
	var corps := TwoBanks.rival_corps(game)
	t.append("Гетьман: %s (шлях: «%s»). Військо ~%d тис.%s" % [game.rival_character.get("name", "?"),
		TwoBanks.path_title(game, game.rival_path), roundi(game.rival_army), (" + корпус покровителя %d тис." % roundi(corps)) if corps > 0.0 else ""])
	t.append("Булава суперника: %d (%s).%s" % [roundi(game.rival_grip), Grip.level_name(game, game.rival_grip).to_lower(),
		" Його влада слабне: терези самі хиляться до вас, а ваші дії на тому березі сильніші." if game.rival_grip < float((Grip.r(game, "rival", {}) as Dictionary).get("weak_below", 30)) else ""])
	if not game.rival_council.is_empty():
		var st: PackedStringArray = []
		for oid: String in game.rival_council:
			var o: Dictionary = game.rival_council[oid]
			st.append("%s %s (вірність %d)" % [str(Council.office(game, oid).get("short", oid)).to_lower(), o.get("name", ""), roundi(float(o.get("loyalty", 50)))])
		t.append("Його старшина: %s. Вірна старшина зміцнює його булаву, невірна — розхитує." % "; ".join(st))
	var tr := TwoBanks.rival_trait(game)
	if not tr.is_empty():
		t.append("[b]%s.[/b] %s [i]%s[/i]" % [tr.get("title", ""), tr.get("text", ""), tr.get("advice", "")])
	t.append("[b]Терези:[/b] %s" % TwoBanks.scales_text(game))
	t.append("[code]%s[/code]" % TwoBanks.scales_bar(game))
	var p := TwoBanks.patron(game)
	t.append("[b]Залежність:[/b] ваша від держави «%s» — %d (%s); суперника від держави «%s» — %d (%s)." % [
		data.powers.get(p, p), roundi(game.stat("dependency")), TwoBanks.dependency_level(game).to_lower(),
		data.powers.get(rp, rp), roundi(game.rival_dependency), TwoBanks.dependency_level(game, game.rival_dependency).to_lower()])
	t.append("[i]Щороку терези зсуваються на різницю залежностей / 10: хто ближче до чужого двору, той менш привабливий для іншого берега.[/i]")
	t.append("[b]Ваш шлях: «%s».[/b] Шляхи до Возз'єднання:" % TwoBanks.path_title(game, game.split_path))
	var council := TwoBanks.council_reason(game)
	t.append("%s Рада обох берегів: терези ≥ %+d, авторитет ≥ %d%s" % [_mark(council == ""), roundi((TwoBanks.council_at(game) - 50.0) * 2.0),
		int(TwoBanks.r(game, "council_authority", 25)), (" — бракує: " + council) if council != "" else " — можна скликати"])
	if game.at_war("other_bank"):
		t.append("%s Возз'єднання силою: рахунок війни ≥ 85 %% (зараз %d %%) або взяти столицю суперника (від 60 %%)" % [_mark(game.war_score_of("other_bank") >= 85), game.war_score_of("other_bank")])
	else:
		t.append("• Возз'єднання силою: оголосити суперника зрадником і виграти війну за булаву")
	t.append("%s Договір покровителів: залежність ≥ 40 і відносини з покровителем ≥ 65 (дія на картці держави «%s»)" % [
		_mark(game.stat("dependency") >= 40.0 and game.stat(p) >= 65.0), data.powers.get(p, p)])
	t.append("• Повстання за Дніпром: коли залежність суперника сягне %d (зараз %d), там можуть повстати й покликати вас" % [
		int(TwoBanks.r(game, "rival_revolt_at", 90)), roundi(game.rival_dependency)])
	if game.patron_won_over():
		t.append("[color=%s]Покровитель суперника на нашому боці[/color]: опір іншого берега слабне." % GREEN)
	t.append("[i]Великих дій з іншим берегом — одна на сезон.[/i]")


static func _mark(ok: bool) -> String:
	return "✔" if ok else "✘"


static func _treaty_row(screen: Node, box: VBoxContainer, game: RuinaGame, data: GameData, tid: String) -> void:
	var tr: Dictionary = data.diplomacy["treaties"][tid]
	var active := game.flags.has(tid)
	var t: PackedStringArray = []
	t.append("[b]%s[/b]%s" % [tr.get("title", tid), " — [color=%s]діє[/color]" % GREEN if active else ""])
	t.append("[i]%s[/i]" % tr.get("summary", ""))
	var gives: PackedStringArray = []
	var eff := UiUtil.effects_text(data, tr.get("per_year", {}))
	if eff != "":
		gives.append("щороку " + eff)
	if float(tr.get("income", 0)) > 0:
		gives.append("скарбниця +%d" % int(tr["income"]))
	var allies: PackedStringArray = []
	for enemy: String in (tr.get("allies", {}) as Dictionary):
		allies.append("%s %d тис." % [screen._enemy_short(enemy), int(tr["allies"][enemy])])
	if not allies.is_empty():
		gives.append("союзне військо проти " + ", ".join(allies))
	if not gives.is_empty():
		t.append(("Дає: %s." % "; ".join(gives)).replace("..", "."))
	var rivals: Array = (data.diplomacy.get("rivals", {}) as Dictionary).get(game.treaty_partner(tid), [])
	var kind := str(tr.get("kind", ""))
	var shock := float((data.diplomacy.get("treaty_rules", {}).get("rival_shock", {}) as Dictionary).get(kind, 0))
	if not rivals.is_empty() and (shock != 0.0 or kind in ["protectorate", "alliance"]):
		var names: PackedStringArray = []
		for r: String in rivals:
			names.append(str(data.powers.get(r, r)))
		t.append("Не сподобається: %s%s." % [", ".join(names), (" (одразу %d, далі щороку)" % int(shock)) if kind in ["protectorate", "alliance"] else (" (%d)" % int(shock))])
	if tr.has("request"):
		t.append("Обов'язок: %s — партнер час від часу проситиме (відмова псує відносини, може розірвати договір)." % str(tr["request"].get("title", "")).to_lower())
	if (tr.get("replaces", []) as Array).size() > 0:
		t.append("Скасовує інші протекторати.")
	screen._add_text(box, "\n".join(t), 19)
	var b := UiUtil.make_button("", 48)
	var reason := ""
	if active:
		var bp := int(data.diplomacy.get("treaty_rules", {}).get("break_pp", 1))
		b.text = "Розірвати договір (%d ОВ; відносини %d, авторитет −%d)" % [bp, int(data.diplomacy["treaty_rules"].get("break_relations", -25)), int(data.diplomacy["treaty_rules"].get("break_authority", 5))]
		reason = game.treaty_break_reason(tid)
		b.pressed.connect(func() -> void: game.break_treaty(tid))
	elif tr.has("sign"):
		var sign: Dictionary = tr["sign"]
		var cost := "%d ОВ" % int(sign.get("pp", 1))
		if float(sign.get("money", 0)) > 0:
			cost += ", %d тис. зл." % int(sign["money"])
		if float(sign.get("authority", 0)) > 0:
			cost += ", авторитет %d" % int(sign["authority"])
		b.text = "Укласти договір (%s; потрібні відносини ≥ %d)" % [cost, int(sign.get("relations", 50))]
		reason = game.treaty_sign_reason(tid)
		b.pressed.connect(func() -> void: game.sign_treaty(tid))
	else:
		return
	b.disabled = reason != ""
	b.tooltip_text = reason
	box.add_child(b)
	if reason != "" and game.phase() == "orders":
		var why := Label.new()
		why.text = "Недоступно. " + reason
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.add_theme_font_size_override("font_size", 18)
		why.add_theme_color_override("font_color", Color(0.55, 0.1, 0.06))
		box.add_child(why)
	box.add_child(HSeparator.new())


## Картка Гетьманщини: війни, договори, авторитет, інший берег — огляд усієї дипломатії.
static func _overview(screen: Node, box: VBoxContainer, game: RuinaGame, data: GameData) -> void:
	screen._add_header(box, "Гетьманщина серед сусідів")
	var t: PackedStringArray = []
	t.append("[i]Торкніться держави на карті або кнопки під нею, щоб побачити відносини, договори й розпорядження.[/i]")
	t.append("")
	t.append("[b]Відносини[/b]")
	for pid: String in ["moscow", "poland", "crimea", "ottomans", "sich"]:
		var rel := game.stat(pid)
		var extra := ""
		if game.at_war(pid):
			extra = " — [color=%s]війна, рахунок %+d %%[/color]" % [RED, game.war_score_of(pid)]
		t.append("%s: [color=%s]%d — %s[/color]%s" % [data.powers.get(pid, pid), _rel_hex(rel), roundi(rel), game.relation_level(pid), extra])
	if TwoBanks.active(game):
		t.append("%s: терези %s; залежність %d (%s)" % [data.powers.get("other_bank", ""), TwoBanks.scales_text(game),
			roundi(game.stat("dependency")), TwoBanks.dependency_level(game).to_lower()])
	t.append("")
	t.append("[b]Чинні договори[/b]")
	var active := game.active_treaties()
	if active.is_empty():
		t.append("Жодного: Гетьманщина сама по собі.")
	var treaties: Dictionary = data.diplomacy.get("treaties", {})
	for tid: String in active:
		t.append("• %s" % treaties[tid].get("title", tid))
	t.append("")
	t.append("[b]Міжнародний авторитет:[/b] %d" % roundi(game.stat("authority")))
	t.append("[i]%s[/i]" % data.windows.get("authority_help", ""))
	if not game.flags.has("split"):
		t.append("")
		t.append("Гетьманщина ще єдина. Ворожнеча берегів росте щороку; ради у вкладці «Внутрішня політика» її гальмують.")
	elif game.flags.has("united"):
		t.append("")
		t.append("Береги знову разом під вашою булавою: Возз'єднання." + ((" Єдність ще крихка: %d сез." % game.fragile_seasons) if game.fragile_seasons > 0 else ""))
	screen._add_text(box, "\n".join(t), 20)
	var acts := card_actions(game, data, "hetmanate")
	if not acts.is_empty():
		screen._add_header(box, "До всіх дворів")
		for pair: Array in acts:
			screen._add_action_row(box, pair[0], "", true)


static func _rel_hex(v: float) -> String:
	if v >= 50.0:
		return GREEN
	if v >= 35.0:
		return OCHRE
	return RED
