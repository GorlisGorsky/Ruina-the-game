class_name SplitTab
extends RefCounted
## Вкладка «Розкол» (0.16): з'являється з розколом по Дніпру й живе, доки єдність не закріплено.
## Ліворуч — картки: гетьман з-за Дніпра, терези зі шкалою порогів і зсувом за сезон,
## війна за булаву (рахунок і пороги), сили, булава й старшина суперника, залежності,
## шляхи до Возз'єднання й графік терезів по сезонах. Праворуч — усі розпорядження з іншим берегом.

const INK := Color("3b2410")
const RED := Color("a8321b")
const GREEN := Color("4e7a3a")
const GOLD := Color("c9a040")
const BLUE := Color("1f5e7b")
const PAPER := Color("f1e4c6")

## Спеціальні дії, що стосуються розколу, хоч і належать покровителеві.
const PATRON_SPECIALS := ["assert_independence", "patron_claim"]


## Чи показувати печатку «Розкол»: від розколу до кінця крихкої єдності.
static func visible(game: RuinaGame) -> bool:
	if not game.flags.has("split"):
		return false
	return not game.flags.has("united") or not game.quick_game


## Терези для показу: −100…+100 (як у смузі показників).
static func signed_scales(game: RuinaGame) -> int:
	return roundi((game.stat("other_bank") - 50.0) * 2.0)


static func fill_info(screen: Node, box: VBoxContainer) -> void:
	var game: RuinaGame = screen.game
	var data: GameData = screen.data
	screen._clear(box)
	if game.flags.has("united"):
		_united(screen, box, game)
		return
	_rival_card(screen, box, game, data)
	_scales_card(screen, box, game)
	if game.at_war("other_bank"):
		_war_card(screen, box, game)
	_forces_card(screen, box, game)
	_rival_power_card(screen, box, game)
	_dependency_card(screen, box, game, data)
	_ways_card(screen, box, game, data)
	_chart_card(screen, box, game)
	screen._details(box, "Як працює розкол", _how_text(game))


# ---------------------------------------------------------------- картки

static func _rival_card(screen: Node, box: VBoxContainer, game: RuinaGame, data: GameData) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"MapCard"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var tex := UiUtil.portrait(str(game.rival_character.get("id", "")))
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.custom_minimum_size = Vector2(96, 120)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(pic)
	var t: PackedStringArray = []
	var bank := "Лівобережжя" if game.player_bank == "right" else "Правобережжя"
	t.append("[font_size=24][b]%s[/b][/font_size]" % game.rival_character.get("name", "?"))
	t.append("Гетьман: %s · столиця — %s" % [bank, _rival_capital_name(game, data)])
	t.append("Його шлях: «%s» · розкол — від %s" % [TwoBanks.path_title(game, game.rival_path), _season_gen(game.split_since)])
	var tr := TwoBanks.rival_trait(game)
	if not tr.is_empty():
		t.append("[b]%s.[/b] %s" % [tr.get("title", ""), tr.get("text", "")])
		if str(tr.get("advice", "")) != "":
			t.append("[i]Порада: %s[/i]" % tr.get("advice", ""))
	row.add_child(_rich("\n".join(t), 18))
	box.add_child(card)


static func _rival_capital_name(game: RuinaGame, data: GameData) -> String:
	var cap := TwoBanks.rival_capital(game)
	if cap == "":
		return "?"
	return str(data.regiment(cap).get("city", cap))


static func _season_gen(label: String) -> String:
	return TwoBanks.season_gen(label)


static func _scales_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	var v := signed_scales(game)
	col.add_child(_rich("[b]Терези берегів[/b]   [color=#8b1a10]%+d[/color] — %s" % [v,
		"хиляться до вас" if v > 0 else ("хиляться до суперника" if v < 0 else "рівновага")], 20))
	col.add_child(_gauge(game))
	# Зсув за сезон: ті самі числа, що й у кінці сезону (TwoBanks.season_parts) + тиск суперника.
	var parts := TwoBanks.season_parts(game)
	var sum := 0.0
	var lines: PackedStringArray = []
	for p: Array in parts:
		sum += float(p[1])
		lines.append("%s %s" % [p[0], _signed2(float(p[1]) * 2.0)])
	var push: Array = (TwoBanks.r(game, "rival_push", {}) as Dictionary).get(game.rival_path, [0.5, -2.0])
	var tr := TwoBanks.rival_trait(game)
	var push_v := float(push[1]) * float(tr.get("push", 1.0))
	var t: PackedStringArray = []
	t.append("[b]Щосезону:[/b] %s → разом [b]%s[/b]; ще з імовірністю %d %% суперник тягне на себе %s." % [
		"; ".join(lines) if not lines.is_empty() else "без змін", _signed2(sum * 2.0), roundi(float(push[0]) * 100.0), _signed2(push_v * 2.0)])
	var bs: Dictionary = TwoBanks.r(game, "battle_scales", {})
	t.append("Бій з військом суперника: перемога %s, розгром %s, поразка %s. Посли за Дніпро — до %s (×%s за вашим шляхом)." % [
		_signed2(float(bs.get("win", 6)) * 2.0), _signed2(float(bs.get("rout", 10)) * 2.0), _signed2(float(bs.get("loss", -6)) * 2.0),
		_signed2(7.0 * 2.0), _num(TwoBanks.action_mult(game))])
	if v > 0:
		t.append("[i]Чим далі від рівноваги, тим сильніше берег тягне назад: «не хоче чужого гетьмана». Тож терези самі не дійдуть до краю — потрібна рада, війна чи бунт за Дніпром.[/i]")
	col.add_child(_rich("\n".join(t), 17))


static func _war_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	var sc := game.war_score_of("other_bank")
	col.add_child(_rich("[b]Війна за булаву[/b]   [color=#8b1a10]рахунок %+d %%[/color]" % sc, 20))
	var cap := int(TwoBanks.r(game, "capital_siege_score", 60))
	col.add_child(_war_gauge(sc, cap))
	var t: PackedStringArray = []
	t.append("[b]Саме рахунок війни веде до Возз'єднання силою[/b], а не терези: від %d %% можна йти на столицю суперника, від 85 %% він складе булаву." % cap)
	t.append("Рахунок росте від перемог у боях і взятих полків, падає від поразок і полків у ворога.")
	var ws := game.war_summary("other_bank")
	if ws != "":
		t.append(ws.left(1).to_upper() + ws.substr(1) + ".")
	col.add_child(_rich("\n".join(t), 17))


static func _forces_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	var ours := game.stat("army") + TwoBanks.patron_corps(game, "other_bank")
	var theirs := TwoBanks.rival_strength(game)
	col.add_child(_rich("[b]Сили[/b]   [color=#8b1a10]%s : %s тис.[/color]" % [_num(ours), _num(theirs)], 20))
	col.add_child(screen._bar(ours / maxf(ours + theirs, 1.0), GREEN if ours >= theirs else RED))
	var t: PackedStringArray = []
	t.append("Ваше військо %s тис.%s" % [_num(game.stat("army")), (" + корпус покровителя %d тис." % roundi(TwoBanks.patron_corps(game, "other_bank"))) if TwoBanks.patron_corps(game, "other_bank") > 0.0 else ""])
	t.append("Військо суперника ~%s тис.%s" % [_num(game.rival_army), (" + корпус його покровителя %d тис." % roundi(TwoBanks.rival_corps(game))) if TwoBanks.rival_corps(game) > 0.0 else ""])
	t.append("Полків: у вас %d, у суперника %d (усього %d)." % [game.own_regiment_count(), game.rival_regiment_count(), game.regiments.size()])
	col.add_child(_rich("\n".join(t), 17))


static func _rival_power_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	var weak := float((Grip.r(game, "rival", {}) as Dictionary).get("weak_below", 30))
	col.add_child(_rich("[b]Булава суперника[/b]   [color=#8b1a10]%d — %s[/color]" % [roundi(game.rival_grip), Grip.level_name(game, game.rival_grip).to_lower()], 20))
	col.add_child(screen._bar(game.rival_grip / 100.0, screen._mood_color(game.rival_grip)))
	var t: PackedStringArray = []
	if game.rival_grip < weak:
		t.append("[color=#2e6b3a]Його влада слабне:[/color] ваші дії на тому березі сильніші, а як булава впаде зовсім — його скинуть.")
	else:
		t.append("Нижче %d його влада слабне, і ваші дії за Дніпром діють сильніше. Перемоги над ним забирають у нього славу." % roundi(weak))
	col.add_child(_rich("\n".join(t), 17))
	for oid: String in game.rival_council:
		var o: Dictionary = game.rival_council[oid]
		var loy := float(o.get("loyalty", 50))
		screen._mini_row(col, "%s %s" % [str(Council.office(game, oid).get("short", oid)), o.get("name", "")], str(roundi(loy)), loy / 100.0, screen._mood_color(loy))


static func _dependency_card(screen: Node, box: VBoxContainer, game: RuinaGame, data: GameData) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	col.add_child(_rich("[b]Залежність від покровителів[/b]", 20))
	var p := TwoBanks.patron(game)
	var rp := game.rival_patron()
	var mine := game.stat("dependency")
	screen._mini_row(col, "Ви — %s" % data.powers.get(p, p), str(roundi(mine)), mine / 100.0, RED if mine >= 50.0 else GOLD, TwoBanks.dependency_level(game).to_lower())
	screen._mini_row(col, "Суперник — %s" % data.powers.get(rp, rp), str(roundi(game.rival_dependency)), game.rival_dependency / 100.0,
		RED if game.rival_dependency >= 50.0 else GOLD, TwoBanks.dependency_level(game, game.rival_dependency).to_lower())
	col.add_child(_rich("Хто ближче до чужого двору, той менш привабливий для іншого берега: різниця залежностей щороку зсуває терези. На 100 — інкорпорація, кінець держави. Суперник від %d — за Дніпром можуть повстати й покликати вас." % int(TwoBanks.r(game, "rival_revolt_at", 90)), 17))


static func _ways_card(screen: Node, box: VBoxContainer, game: RuinaGame, data: GameData) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	col.add_child(_rich("[b]Шляхи до Возз'єднання[/b]   ваш шлях: «%s»" % TwoBanks.path_title(game, game.split_path), 20))
	var t: PackedStringArray = []
	var council := TwoBanks.council_reason(game)
	if council == "":
		t.append("%s [b]Рада обох берегів[/b]: умови виконано — можна скликати (кидок 2d6)" % _mark(true))
	else:
		t.append("%s [b]Рада обох берегів[/b] — бракує: %s" % [_mark(false), council])
	var sc := game.war_score_of("other_bank") if game.at_war("other_bank") else 0
	if game.at_war("other_bank"):
		t.append("%s [b]Силою[/b]: рахунок війни ≥ 85 %% або взята столиця суперника (похід — від %d %%); зараз %+d %%" % [
			_mark(sc >= 85), int(TwoBanks.r(game, "capital_siege_score", 60)), sc])
	else:
		t.append("○ [b]Силою[/b]: оголосити суперника зрадником і виграти війну за булаву")
	var p := TwoBanks.patron(game)
	t.append("%s [b]Договір покровителів[/b]: залежність ≥ 40 (зараз %d) і відносини з державою «%s» ≥ 65 (зараз %d)" % [
		_mark(game.stat("dependency") >= 40.0 and game.stat(p) >= 65.0), roundi(game.stat("dependency")), data.powers.get(p, p), roundi(game.stat(p))])
	t.append("%s [b]Повстання за Дніпром[/b]: залежність суперника ≥ %d (зараз %d), тоді терези ≥ %+d" % [
		_mark(game.rival_dependency >= float(TwoBanks.r(game, "rival_revolt_at", 90))), int(TwoBanks.r(game, "rival_revolt_at", 90)),
		roundi(game.rival_dependency), roundi((float(TwoBanks.r(game, "rival_revolt_reunite_at", 60)) - 50.0) * 2.0)])
	t.append("[i]Великих дій з іншим берегом — одна на сезон.[/i]")
	col.add_child(_rich("\n".join(t), 17))


static func _chart_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	if game.split_log.size() < 2:
		return
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	col.add_child(_rich("[b]Терези й війна по сезонах[/b]   [color=#1f5e7b]━ терези[/color]  [color=#a8321b]━ рахунок війни[/color]", 20))
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 170)
	var log := game.split_log
	c.draw.connect(func() -> void: _draw_chart(c, log))
	col.add_child(c)


static func _united(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var info := game.reunion_info
	var kinds := {"force": "силою", "council": "радою обох берегів", "treaty": "договором покровителів", "revolt": "на заклик повсталих за Дніпром"}
	var head := _card(box)
	var hc: VBoxContainer = head.get_child(0)
	var t: PackedStringArray = []
	t.append("[font_size=24][b]Гетьман обох берегів[/b][/font_size]")
	if not info.is_empty():
		t.append("Розкол тривав від %s до %s; Возз'єднання — %s." % [_season_gen(str(info.get("since", ""))), _season_gen(str(info.get("date", ""))), kinds.get(str(info.get("kind", "")), "")])
	if game.flags.has("union_sealed"):
		t.append("[color=#2e6b3a][b]Єдність закріплено.[/b][/color] Обидва береги вже не пам'ятають різних гетьманів.")
	else:
		t.append("Береги ще треба зшити: міцні шви (≥ %d) вісім сезонів поспіль закріплять єдність назавжди." % int(Union.r(game, "sealed_at", 90)))
	hc.add_child(_rich("\n".join(t), 18))
	_goal_card(screen, box, game)
	_seams_card(screen, box, game)
	_pretender_card(screen, box, game)
	_alarm_card(screen, box, game)
	_seams_chart(screen, box, game)
	screen._details(box, "Як працює ціна єдності", "\n".join([
		"• [b]Шви[/b] — наскільки міцно зшито два береги. Що раніше й що силовіше Возз'єднання, то слабші шви на старті.",
		"• Шви < %d — податки з того берега ×%s, полки з-за Дніпра щосезону втрачають вірність." % [int(Union.r(game, "weak_below", 30)), _num(float(Union.r(game, "weak_tax_mult", 0.85)))],
		"• [b]Претендент[/b] — скинутий гетьман при чужому дворі. Його прихильники тягнуться до (100 − шви). Від %d прихильників він може влітку піти походом. Поразка від нього рве шви, а при швах < %d — береги знову розколюються." % [
			int((Union.r(game, "pretender", {}) as Dictionary).get("invade_support", 45)), int((Union.r(game, "pretender", {}) as Dictionary).get("resplit_below", 20))],
		"• [b]Тривога сусідів[/b] росте від Возз'єднання (тим більше, чим раніше), перемог і великого війська; спадає в мирі й від договорів. Від %d — посли з вимогами, від %d у двох держав — змова про поділ, а нерозладнана змова — спільна війна." % [
			int((Union.r(game, "alarm", {}) as Dictionary).get("demand_at", 40)), int((Union.r(game, "alarm", {}) as Dictionary).get("pact_at", 60))],
	]))


## 0.18: велика мета держави — кроки з поступом.
static func _goal_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	if not GreatGoal.chosen(game):
		return
	var g := GreatGoal.info(game)
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	var list := GreatGoal.steps(game)
	var n := GreatGoal.step_index(game)
	var head := "[font_size=22][b]Велика мета: %s[/b][/font_size]" % g.get("title", "")
	if GreatGoal.done(game):
		head += "\n[color=#2e6b3a][b]Досягнуто %d року![/b][/color] %s" % [int(game.great_goal.get("done_year", game.year)), g.get("reward_text", "")]
	else:
		head += "\n%s" % g.get("short", "")
	col.add_child(_rich(head, 18))
	screen._mini_row(col, "Поступ", "%d з %d" % [mini(n, list.size()), list.size()], float(n) / maxf(list.size(), 1), Color("c9a040"))
	for i: int in list.size():
		var st: Dictionary = list[i]
		var lines: PackedStringArray = []
		if i < n:
			lines.append("[color=#2e6b3a]✔ [b]%d. %s[/b][/color]" % [i + 1, st.get("title", "")])
		elif i == n and not GreatGoal.done(game):
			lines.append("[color=#8a2a14]▶ [b]%d. %s[/b][/color] — %s" % [i + 1, st.get("title", ""), st.get("text", "")])
			for item: Array in GreatGoal.step_progress(game, st):
				lines.append("      %s %s" % [_mark(bool(item[1])), item[0]])
			lines.append("      Нагорода за крок: %s" % st.get("reward_text", "—") if str(st.get("reward_text", "—")) != "—" else "      Нагорода — за всю мету: %s" % g.get("reward_text", ""))
		else:
			lines.append("[color=#7a6a55]○ %d. %s[/color]" % [i + 1, st.get("title", "")])
		col.add_child(_rich("\n".join(lines), 17))
	if not GreatGoal.done(game) and float(game.great_goal.get("k", 1.0)) > 1.01:
		col.add_child(_rich("[color=#7a6a55]Мету обрано рано (%d): пороги показників ×%s.[/color]" % [int(game.great_goal.get("year", 0)), _num(float(game.great_goal.get("k", 1.0)))], 15))
	if not game.flags.has("united"):
		col.add_child(_rich("[color=#a8321b]Береги знову розколоті: поступ мети стоїть, доки не возз'єднаєте.[/color]", 16))


static func _seams_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	var v := game.stat("seams")
	col.add_child(_rich("[b]Шви між берегами[/b]   [color=#8b1a10]%d — %s[/color]" % [roundi(v), Union.level_name(game).to_lower()], 20))
	col.add_child(screen._bar(v / 100.0, screen._mood_color(v)))
	var fc := {}
	Union.season_parts(game, fc)
	var lines: PackedStringArray = []
	var sum := 0.0
	for p: Array in fc.get("seams", []):
		sum += float(p[1])
		lines.append("%s %s" % [p[0], _signed2(float(p[1]))])
	var t: PackedStringArray = []
	t.append("[b]Щосезону:[/b] %s → разом [b]%s[/b]." % ["; ".join(lines) if not lines.is_empty() else "без змін", _signed2(sum)])
	t.append("Полків з-за Дніпра під булавою: %d, середня вірність %d. Зшивають береги: об'їзд полків, привілеї тамтешній старшині, амністія (праворуч), листи старшини." % [
		Union.other_bank_regiments(game).size(), roundi(Union.other_bank_loyalty(game))])
	if v < float(Union.r(game, "weak_below", 30)):
		t.append("[color=#a8321b]Шви тріщать:[/color] податки з того берега менші, полки втрачають вірність.")
	col.add_child(_rich("\n".join(t), 17))


static func _pretender_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var p: Dictionary = game.pretender
	if p.is_empty():
		return
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	if not bool(p.get("active", false)):
		col.add_child(_rich("[b]Претендент[/b]   [color=#2e6b3a]більше не загрожує[/color]\n%s уже не змагається за булаву." % p.get("name", ""), 18))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var tex := UiUtil.portrait(str(p.get("id", "")))
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.custom_minimum_size = Vector2(72, 90)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.modulate = Color(0.85, 0.8, 0.75)
		row.add_child(pic)
	var rc := VBoxContainer.new()
	rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rc)
	var court := str(p.get("court", ""))
	var sup := float(p.get("support", 0))
	rc.add_child(_rich("[b]Претендент: %s[/b]\nПри дворі «%s» (відносини %d). Військо ~%s тис." % [p.get("name", ""), game.data.powers.get(court, court), roundi(game.stat(court)), _num(float(p.get("army", 0)))], 18))
	screen._mini_row(rc, "Прихильники за Дніпром", str(roundi(sup)), sup / 100.0, Color("a8321b") if sup >= 45.0 else Color("c9a040"))
	var inv := float((Union.r(game, "pretender", {}) as Dictionary).get("invade_support", 45))
	rc.add_child(_rich(("[color=#a8321b]Прихильників досить для походу:[/color] влітку він може рушити на вас." if sup >= inv else "Від %d прихильників він піде походом. Міцні шви забирають у нього прихильників." % roundi(inv)) +
		(" Двір годує його військо, поки відносини з вами < 50." if game.stat(court) < 50.0 else ""), 17))
	col.add_child(row)


static func _alarm_card(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	col.add_child(_rich("[b]Тривога сусідів[/b]", 20))
	for p: String in Union.POWERS:
		var v := float(game.alarm.get(p, 0.0))
		screen._mini_row(col, str(game.data.powers.get(p, p)), str(roundi(v)), v / 100.0,
			Color("a8321b") if v >= 60.0 else (Color("c9a040") if v >= 40.0 else Color("4e7a3a")), Union.alarm_level(game, p))
	var t := "Мир і договори заспокоюють; перемоги й велике військо (> %d тис.) лякають." % int((Union.r(game, "alarm", {}) as Dictionary).get("big_army", 30))
	if game.flags.has("partition_pact"):
		t = "[color=#a8321b][b]Змова про поділ![/b][/color] Наступної осені змовники можуть рушити разом. " + t
	col.add_child(_rich(t, 17))


static func _seams_chart(screen: Node, box: VBoxContainer, game: RuinaGame) -> void:
	var pts: Array = []
	for e: Dictionary in game.split_log:
		if e.has("seams"):
			pts.append(e)
	if pts.size() < 2:
		_chart_card(screen, box, game)
		return
	var card := _card(box)
	var col: VBoxContainer = card.get_child(0)
	col.add_child(_rich("[b]Шви по сезонах[/b]", 20))
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 140)
	c.draw.connect(func() -> void:
		var font := c.get_theme_default_font()
		var left := 40.0
		var right := c.size.x - 8.0
		var top := 8.0
		var bottom := c.size.y - 22.0
		c.draw_rect(Rect2(left, top, right - left, bottom - top), Color(1, 1, 1, 0.25))
		for v in [0, 50, 100]:
			var y: float = lerpf(bottom, top, float(v) / 100.0)
			c.draw_line(Vector2(left, y), Vector2(right, y), Color(INK, 0.25), 1.0)
			c.draw_string(font, Vector2(4, y + 5), str(v), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		var line := PackedVector2Array()
		for i in pts.size():
			line.append(Vector2(lerpf(left, right, float(i) / maxf(pts.size() - 1.0, 1.0)), lerpf(bottom, top, float((pts[i] as Dictionary)["seams"]) / 100.0)))
		c.draw_polyline(line, GREEN, 3.0, true)
		c.draw_string(font, Vector2(left, c.size.y - 4), str((pts[0] as Dictionary).get("year", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		c.draw_string(font, Vector2(right - 34, c.size.y - 4), str((pts[-1] as Dictionary).get("year", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK))
	col.add_child(c)


# ---------------------------------------------------------------- розпорядження

static func fill_actions(screen: Node, box: VBoxContainer) -> void:
	var game: RuinaGame = screen.game
	screen._clear(box)
	screen._add_header(box, "Розпорядження з іншим берегом")
	if game.phase() == "events":
		screen._add_text(box, "[i]Спершу дайте відповідь на листи сезону (вкладка «Карта»).[/i]", 20)
	if game.flags.has("united"):
		box.get_child(0).queue_free()
		var goal_acts: Array = []
		var seam_acts: Array = []
		for a: Dictionary in united_actions(game, screen.data):
			(goal_acts if a.has("goal_only") else seam_acts).append(a)
		if not goal_acts.is_empty():
			screen._add_header(box, "Велика мета: %s" % GreatGoal.info(game).get("title", ""))
			for a: Dictionary in goal_acts:
				screen._add_action_row(box, a, "", true)
		screen._add_header(box, "Зшити береги")
		for a: Dictionary in seam_acts:
			screen._add_action_row(box, a, "", true)
		screen._add_text(box, "[i]Полки з-за Дніпра — на карті: торкніться полку, щоб підняти йому вірність. Тривогу сусідів гасять посольства й договори в «Посольствах».[/i]", 17)
		return
	var acts := actions(game, screen.data)
	if acts.is_empty():
		screen._add_text(box, "[i]Зараз з іншим берегом нічого не вдієш.[/i]", 19)
	for a: Dictionary in acts:
		screen._add_action_row(box, a, "", true)
	screen._add_text(box, "[i]Ці самі дії є й на картці «Інший берег» у «Посольствах». Полки суперника — на карті: торкніться полку.[/i]", 17)


## Дії розколу: усі з power = other_bank (будь-якого вікна) і дії з покровителем про Возз'єднання.
static func actions(game: RuinaGame, data: GameData) -> Array:
	var out: Array = []
	if not TwoBanks.active(game):
		return out
	for a: Dictionary in data.actions:
		if not game.action_relevant(a) or str(a.get("target", "")) != "":
			continue
		if str(a.get("power", "")) == "other_bank" or str(a.get("special", "")) in PATRON_SPECIALS:
			out.append(a)
	return out


## Дії після Возз'єднання: зшити береги й позбутися претендента.
static func united_actions(game: RuinaGame, data: GameData) -> Array:
	var out: Array = []
	for a: Dictionary in data.actions:
		if bool(a.get("union_only", false)) and game.action_relevant(a):
			out.append(a)
	return out


static func available_count(game: RuinaGame, data: GameData) -> int:
	if game.phase() != "orders":
		return 0
	var n := 0
	for a: Dictionary in (united_actions(game, data) if game.flags.has("united") else actions(game, data)):
		if game.action_block_reason(a["id"], "") == "":
			n += 1
	return n


# ---------------------------------------------------------------- малювання

## Шкала терезів −100…+100 з порогами: рада кличе суперника (−100), старшина вагається, рада обох берегів.
static func _gauge(game: RuinaGame) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 64)
	var v := game.stat("other_bank")
	var marks := [
		[float(TwoBanks.r(game, "crisis_at", 0)), "криза"],
		[float(TwoBanks.r(game, "waver_at", 20)), "старшина вагається"],
		[50.0, "рівновага"],
		[TwoBanks.council_at(game), "рада обох берегів"],
	]
	c.draw.connect(func() -> void:
		var font := c.get_theme_default_font()
		var w := c.size.x
		var y := 22.0
		var h := 14.0
		# Жолоб: червоний край суперника, золотий центр, зелений ваш край.
		var steps := 40
		for i in steps:
			var f := float(i) / steps
			var col := RED.lerp(GOLD, f * 2.0) if f < 0.5 else GOLD.lerp(GREEN, (f - 0.5) * 2.0)
			c.draw_rect(Rect2(w * f, y, w / steps + 1.0, h), Color(col, 0.55))
		c.draw_rect(Rect2(0, y, w, h), Color(INK, 0.7), false, 1.0)
		for m: Array in marks:
			var x := w * clampf(float(m[0]) / 100.0, 0.0, 1.0)
			c.draw_line(Vector2(x, y - 4), Vector2(x, y + h + 4), INK, 2.0)
			var label := str(m[1])
			var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
			var lx := clampf(x - sz.x / 2.0, 0.0, w - sz.x)
			c.draw_string(font, Vector2(lx, y + h + 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		c.draw_string(font, Vector2(0, 14), "суперник", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RED)
		var vs := font.get_string_size("ви", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		c.draw_string(font, Vector2(w - vs.x, 14), "ви", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GREEN)
		# Стрілка-ромб поточного значення.
		var px := w * clampf(v / 100.0, 0.0, 1.0)
		var d := PackedVector2Array([Vector2(px, y - 9), Vector2(px + 9, y + h / 2), Vector2(px, y + h + 9), Vector2(px - 9, y + h / 2)])
		c.draw_colored_polygon(d, Color("8b1a10"))
		c.draw_polyline(PackedVector2Array([d[0], d[1], d[2], d[3], d[0]]), PAPER, 2.0, true))
	return c


## Шкала рахунку війни −100…+100 з порогами походу на столицю й Возз'єднання силою.
static func _war_gauge(score: int, cap: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 50)
	c.draw.connect(func() -> void:
		var font := c.get_theme_default_font()
		var w := c.size.x
		var y := 6.0
		var h := 14.0
		c.draw_rect(Rect2(0, y, w, h), Color(INK, 0.15))
		var mid := w / 2.0
		var x := w * (clampf(float(score), -100.0, 100.0) + 100.0) / 200.0
		c.draw_rect(Rect2(minf(mid, x), y, absf(x - mid), h), GREEN if score >= 0 else RED)
		c.draw_rect(Rect2(0, y, w, h), Color(INK, 0.7), false, 1.0)
		for m: Array in [[0, "0"], [cap, "похід на столицю"], [85, "Возз'єднання"]]:
			var mx := w * (float(m[0]) + 100.0) / 200.0
			c.draw_line(Vector2(mx, y - 3), Vector2(mx, y + h + 3), INK, 2.0)
			var sz := font.get_string_size(str(m[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
			var lx := clampf(mx - sz.x / 2.0, 0.0, w - sz.x)
			if int(m[0]) == cap:
				lx = clampf(mx - sz.x, 0.0, w - sz.x)
			elif int(m[0]) == 85:
				lx = clampf(mx + 4.0, 0.0, w - sz.x)
			c.draw_string(font, Vector2(lx, y + h + 20), str(m[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK))
	return c


static func _draw_chart(c: Control, log: Array) -> void:
	var font := c.get_theme_default_font()
	var left := 40.0
	var right := c.size.x - 8.0
	var top := 8.0
	var bottom := c.size.y - 22.0
	c.draw_rect(Rect2(left, top, right - left, bottom - top), Color(1, 1, 1, 0.25))
	for v in [-100, 0, 100]:
		var y: float = lerpf(bottom, top, (float(v) + 100.0) / 200.0)
		c.draw_line(Vector2(left, y), Vector2(right, y), Color(INK, 0.25 if v != 0 else 0.5), 1.0)
		c.draw_string(font, Vector2(2, y + 5), ("%+d" % v).replace("-", "−") if v != 0 else "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	var n := log.size()
	var sx := func(i: int) -> float: return lerpf(left, right, float(i) / maxf(float(n - 1), 1.0))
	var scales := PackedVector2Array()
	var war := PackedVector2Array()
	for i in n:
		var e: Dictionary = log[i]
		var sv := (float(e.get("scales", 50)) - 50.0) * 2.0
		scales.append(Vector2(sx.call(i), lerpf(bottom, top, (sv + 100.0) / 200.0)))
		if e.get("war") != null:
			war.append(Vector2(sx.call(i), lerpf(bottom, top, (float(e["war"]) + 100.0) / 200.0)))
		elif war.size() >= 2:
			c.draw_polyline(war, RED, 2.5, true)
			war = PackedVector2Array()
		else:
			war = PackedVector2Array()
	if war.size() >= 2:
		c.draw_polyline(war, RED, 2.5, true)
	if scales.size() >= 2:
		c.draw_polyline(scales, BLUE, 3.0, true)
	# Роки внизу: перший, останній і кожен, що починається взимку.
	var last_x := -100.0
	for i in n:
		var e: Dictionary = log[i]
		if i == 0 or int(e.get("season", 0)) == 0 or i == n - 1:
			var x: float = sx.call(i)
			if x - last_x < 44.0 or (i == n - 1 and i > 0 and int(e.get("season", 0)) != 0):
				continue
			last_x = x
			c.draw_string(font, Vector2(x - 16, c.size.y - 4), str(e.get("year", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)


# ---------------------------------------------------------------- дрібниці

static func _card(box: VBoxContainer) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"MapCard"
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	box.add_child(card)
	return card


static func _rich(text: String, fs: int) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		t.add_theme_font_size_override(k, fs)
	t.add_theme_color_override("default_color", INK)
	t.text = text
	return t


static func _mark(ok: bool) -> String:
	return "[color=#2e6b3a]✔[/color]" if ok else "[color=#a8321b]✘[/color]"


## Зміна терезів у шкалі −100…+100 (уже помножена на 2), з комою.
static func _signed2(v: float) -> String:
	if absf(v) < 0.05:
		return "0"
	var s := "%+.1f" % v
	if s.ends_with(".0"):
		s = s.trim_suffix(".0")
	return s.replace(".", ",").replace("-", "−")


static func _num(v: float) -> String:
	var s := "%.1f" % v
	if s.ends_with(".0"):
		s = s.trim_suffix(".0")
	return s.replace(".", ",")


static func _how_text(game: RuinaGame) -> String:
	return "\n".join([
		"• [b]Терези[/b] показують, до кого хилиться вся Україна: −100 — до гетьмана з-за Дніпра, +100 — до вас. Це не відносини, а боротьба за прихильність обох берегів.",
		"• На −100 рада вашого берега кличе суперника гетьманом. Нижче %+d старшина вагається: податки ×0,8, єдність −2 на рік." % roundi((float(TwoBanks.r(game, "waver_at", 20)) - 50.0) * 2.0),
		"• Під час війни терези рухають лише бої (і дії); до Возз'єднання силою веде [b]рахунок війни[/b]. Мир без Возз'єднання переводить боротьбу на терези.",
		"• Рада обох берегів можлива лише в мирі: кидок 2d6 + (терези − поріг)/10 ≥ %d. Невдача — терези −10." % int(TwoBanks.r(game, "council_target", 7)),
	])
