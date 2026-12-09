#!/usr/bin/env python3
"""Перевірка подій «Руїни» на несуперечність ще до запуску гри.

Запуск з кореня репозиторію:  python3 tools/check_events.py
Код виходу 0 — помилок немає, 1 — є помилки (попередження не зупиняють).

Що перевіряє (правила — у docs/EVENTS_UK.md):
  • посилання: показники, полки, персонажі, постаті, печатки, ключі тригерів;
  • прапорці: кожен потрібний прапорець хтось ставить, і може поставити вчасно;
  • суперечливі тригери (той самий прапорець потрібен і заборонений, два протекторати разом);
  • постаті: хто згаданий у тексті, той у figures; смерть/вибуття ставить лише подія з цією постаттю;
  • роки: вікно в межах гри, постать ще жива на початку вікна;
  • у кожної події є варіант без умов (гра не застрягне);
  • групи взаємовиключних подій; покриття подіями по роках;
  • колоду звісток (data/news.json): ті самі посилання, тон відповідає наслідкам,
    ворожі дії держав позначено hostile, середній внесок звістки в показники.
"""
import json, re, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
D = lambda n: json.loads((ROOT / "data" / n).read_text(encoding="utf-8"))

rules, diplomacy = D("rules.json"), D("diplomacy.json")
events = D("events.json")["events"]
characters = {c["id"] for c in D("characters.json")["characters"]}
regiments = {r["id"] for r in D("regiments.json")["regiments"]}
figures = {f["id"]: f for f in D("figures.json")["figures"]}
actions = D("actions.json")
powers = set(actions["powers"]) - {"sich", "other_bank"}

START = rules["start_year"]
END = START + rules["turns"] - 1
STATS = set(rules["start"]) | {"army_ratio", "cavalry", "cannons"}
SPECIAL_EFFECTS = {"ruin", "loyalty", "lose_regiment", "gain_regiment", "defect_check", "rebel_regiment", "pacify", "liberate"}
SEALS = {"starshyna", "poland", "moscow", "crimea", "porte", "church", "commoners", "secret", "chancery", "cossacks"}
TRIGGER_KEYS = {"year_from", "year_to", "regiments_owned", "characters", "characters_forbidden", "rival_characters",
                "player_bank", "flags_required", "flags_forbidden", "flags_any", "conditions", "conditions_any", "chance"}
EVENT_KEYS = {"id", "title", "kind", "season", "letter", "once", "mandatory", "cooldown", "text", "history", "triggers",
              "options", "figures", "hostile", "friendly", "group", "pool", "weight"}
OPTION_KEYS = {"text", "effects", "requires", "requires_flags_absent", "requires_union", "set_flags", "clear_flags",
               "chance_flags", "set_timed_flags", "battle", "special", "other_bank", "power", "return_land",
               "repeat_next_year_chance"}
TREATIES = set(diplomacy["treaties"])
ALLEGIANCE = {"pereiaslav", "voevody", "hadiach", "porte_protectorate"}
WAR_FLAGS = {w.get("flag", "war_" + p) for p, w in diplomacy["wars"].items()}
# Прапорці, які ставить код гри, і рік, з якого це можливо.
CODE_FLAGS = {"split": 1659, "united": 1660, "pereiaslav": START, "voevody": START + 1,
              "hetman_fear": START}  # hetman_fear — «Тверда рука» Многогрішного (actions.json)
CODE_FLAGS.update({f: START for f in WAR_FLAGS})  # війну може оголосити сусід або гравець
for fid, f in figures.items():
    if f.get("death") == "natural" and "died" in f:
        CODE_FLAGS["dead_" + fid] = f["died"] + 1

errors, warnings = [], []
# Підстановки RuinaGame.fill / fill_regiment: назва полку й міста в різних відмінках.
CAPITAL_PH = ("capital", "capital_loc", "capital_gen", "capital_regiment")
REGIMENT_PH = ("regiment", "regiment_gen", "regiment_dat", "regiment_ins", "regiment_loc", "city_gen", "city_ins")
err = lambda e, m: errors.append(f"[{e}] {m}")
warn = lambda e, m: warnings.append(f"[{e}] {m}")

# ---------- хто які прапорці ставить і з якого року (найраніше) ----------
setters = defaultdict(list)  # прапорець -> [(id події, тригери)]
for ev in events:
    for o in ev.get("options", []):
        for f in o.get("set_flags", []) + o.get("chance_flags", {}).get("flags", []) + list(o.get("set_timed_flags", {})):
            setters[f].append(ev)
        b = o.get("battle", {})


def window(ev):
    ts = ev.get("triggers", [])
    if not ts:
        return START, END
    return min(t.get("year_from", START) for t in ts), max(t.get("year_to", END) for t in ts)


earliest = dict(CODE_FLAGS)
for _ in range(10):  # наближення до нерухомої точки
    for f, evs in setters.items():
        for ev in evs:
            for t in ev.get("triggers", []) or [{}]:
                y = t.get("year_from", START)
                for rf in t.get("flags_required", []):
                    y = max(y, earliest.get(rf, 10 ** 6))
                if t.get("flags_any"):
                    y = max(y, min(earliest.get(af, 10 ** 6) for af in t["flags_any"]))
                if y <= t.get("year_to", END) and y < earliest.get(f, 10 ** 6):
                    earliest[f] = y

known_flags = set(earliest) | set(setters) | TREATIES | {"split_delayed", "andrusovo"}


def flag_known(f):
    return f in known_flags or re.fullmatch(r"(truce|grudge)_(%s)" % "|".join(powers), f) \
        or re.fullmatch(r"(dead|gone)_(%s)" % "|".join(figures), f)


name_re = {fid: re.compile("|".join(f["names"])) for fid, f in figures.items()}

ids = set()
groups = defaultdict(list)
per_year = defaultdict(int)
for ev in events:
    eid = ev.get("id", "?")
    if eid in ids:
        err(eid, "повторюється id")
    ids.add(eid)
    for k in ev:
        if k not in EVENT_KEYS:
            err(eid, f"невідоме поле події «{k}»")
    if not ev.get("options"):
        err(eid, "немає варіантів")
    if ev.get("letter", {}).get("seal") not in SEALS:
        err(eid, f"невідома печатка {ev.get('letter', {}).get('seal')}")
    figs = ev.get("figures", [])
    for f in figs:
        if f not in figures:
            err(eid, f"невідома постать {f}")
    hostile, friendly = set(ev.get("hostile", [])), set(ev.get("friendly", []))
    for p in hostile | friendly:
        if p not in powers:
            err(eid, f"невідома держава {p}")
    if hostile & friendly:
        err(eid, f"держава водночас ворожа й дружня: {hostile & friendly}")
    if "group" in ev:
        groups[ev["group"]].append(eid)
        if not ev.get("once"):
            warn(eid, "подія з групою має бути once")

    # --- тригери
    y0, y1 = window(ev)
    for t in ev.get("triggers", []):
        for k in t:
            if k not in TRIGGER_KEYS:
                err(eid, f"невідомий ключ тригера «{k}»")
        a, b = t.get("year_from", START), t.get("year_to", END)
        if a > b:
            err(eid, f"year_from {a} > year_to {b}")
        if a > END or b < START:
            err(eid, f"вікно {a}–{b} поза роками гри {START}–{END}")
        for key in ("characters", "characters_forbidden", "rival_characters"):
            for c in t.get(key, []):
                if c not in characters:
                    err(eid, f"{key}: невідомий персонаж {c}")
        if set(t.get("characters", [])) & set(t.get("characters_forbidden", [])):
            err(eid, "персонаж водночас потрібен і заборонений")
        if set(t.get("characters", [])) & set(figs):
            err(eid, "постать події — це сам гравець (characters ∩ figures)")
        if set(t.get("rival_characters", [])) & set(figs):
            err(eid, "постать події — це суперник (rival_characters ∩ figures): подія ніколи не станеться")
        if t.get("player_bank") not in (None, "left", "right"):
            err(eid, "player_bank має бути left або right")
        if t.get("player_bank") and "split" not in t.get("flags_required", []):
            warn(eid, "player_bank без flags_required split: до розколу гравець править обома берегами")
        for r in t.get("regiments_owned", []):
            if r not in regiments:
                err(eid, f"невідомий полк {r}")
        req, forb, anyf = set(t.get("flags_required", [])), set(t.get("flags_forbidden", [])), set(t.get("flags_any", []))
        for f in req | forb | anyf:
            if not flag_known(f):
                err(eid, f"прапорець «{f}» ніхто не ставить (описка?)")
        if req & forb:
            err(eid, f"прапорець водночас потрібен і заборонений: {req & forb}")
        if len(req & ALLEGIANCE) > 1:
            err(eid, f"потрібні два протекторати одразу: {req & ALLEGIANCE}")
        if anyf and anyf <= forb:
            err(eid, "усі прапорці з flags_any заборонені")
        if "united" in req and "split" in forb:
            err(eid, "united без split неможливий")
        need = max([earliest.get(f, 10 ** 6) for f in req] + [a])
        if anyf:
            need = max(need, min(earliest.get(f, 10 ** 6) for f in anyf))
        if need > b:
            err(eid, f"тригер не спрацює: потрібні прапорці з'являються не раніше {need}, а вікно до {b}")
        for c in t.get("conditions", []) + t.get("conditions_any", []):
            if c[0] not in STATS or c[1] not in (">=", ">", "<=", "<", "=="):
                err(eid, f"погана умова {c}")
    for f in figs:
        fd = figures.get(f, {})
        if fd.get("death") == "natural" and fd.get("died", 10 ** 6) < y0:
            err(eid, f"{fd['name']} помирає {fd['died']}, а подія починається {y0}")

    # --- тексти: згадані постаті мають бути в figures
    allowed = set(figs)
    for t in ev.get("triggers", []):
        allowed |= set(t.get("characters", [])) | set(t.get("rival_characters", []))
    texts = [ev.get("title", ""), ev.get("text", ""), ev.get("letter", {}).get("from", ""), ev.get("letter", {}).get("signature", "")]
    texts += [o.get("text", "") for o in ev.get("options", [])]
    for fid, rx in name_re.items():
        if fid not in allowed and any(rx.search(s) for s in texts):
            err(eid, f"у тексті згадано {figures[fid]['name']}, але постаті немає в figures")
    for s in texts:
        for ph in re.findall(r"\{(\w+)\}", s):
            if ph not in CAPITAL_PH:
                err(eid, f"невідома підстановка {{{ph}}}")

    # --- варіанти
    free = False
    for i, o in enumerate(ev.get("options", [])):
        tag = f"варіант {i + 1}"
        for k in o:
            if k not in OPTION_KEYS:
                err(eid, f"{tag}: невідоме поле «{k}»")
        if not o.get("requires") and not o.get("requires_union") and not o.get("requires_flags_absent"):
            free = True
        effs = dict(o.get("effects", {}))
        b = o.get("battle")
        if b:
            for res in ("win", "draw", "loss", "crushed", "retreat"):
                effs.update({f"{res}:{k}": v for k, v in b.get(res, {}).items()})
            side = b.get("enemy_side")
            if side not in powers | {"rebels", "rival"}:
                err(eid, f"{tag}: невідомий enemy_side {side}")
            if b.get("enemy") == "rival" or side == "rival":
                if not any("split" in t.get("flags_required", []) for t in ev.get("triggers", [])) and eid != "rival_attack":
                    err(eid, f"{tag}: бій із суперником з-за Дніпра без flags_required split")
        for k, v in effs.items():
            k = k.split(":")[-1]
            if k in SPECIAL_EFFECTS:
                if k in ("ruin", "loyalty"):
                    for r in v:
                        if r not in regiments:
                            err(eid, f"{tag}: невідомий полк {r}")
                elif isinstance(v, str) and v != "random" and v not in regiments:
                    err(eid, f"{tag}: невідомий полк {v}")
            elif k not in STATS:
                err(eid, f"{tag}: невідомий показник «{k}»")
        for c in o.get("requires", []):
            if c[0] not in STATS:
                err(eid, f"{tag}: погана умова {c}")
        sets = set(o.get("set_flags", [])) | set(o.get("chance_flags", {}).get("flags", []))
        clears = set(o.get("clear_flags", []))
        if sets & clears:
            err(eid, f"{tag}: той самий прапорець ставиться й знімається {sets & clears}")
        if len(sets & ALLEGIANCE) > 1:
            err(eid, f"{tag}: два протекторати одразу")
        for f in sets | clears | set(o.get("set_timed_flags", {})):
            if not flag_known(f):
                err(eid, f"{tag}: невідомий прапорець «{f}»")
            m = re.fullmatch(r"(dead|gone)_(\w+)", f)
            if m and m.group(2) not in figs:
                err(eid, f"{tag}: {f} — постать має бути в figures цієї події, інакше її «вб'ють», коли це гравець чи суперник")
        for f, n in o.get("set_timed_flags", {}).items():
            if not re.fullmatch(r"(truce|grudge)_(%s)" % "|".join(powers), f) or not (1 <= int(n) <= 10):
                err(eid, f"{tag}: set_timed_flags {f}: {n} — лише truce_/grudge_<держава> на 1–10 років")
    if not free and ev.get("kind") != "special":
        err(eid, "немає варіанта без умов: гравець може застрягнути")
    if ev.get("mandatory") and ev.get("once") and ev.get("kind") == "historical":
        for y in range(max(y0, START), min(y1, END) + 1):
            per_year[y] += 1 / max(1, min(y1, END) - max(y0, START) + 1)

for g, members in groups.items():
    if len(members) < 2:
        warn(g, f"у групі лише одна подія: {members}")


# ---------- колода звісток (data/news.json)
news = D("news.json")
CARD_KEYS = {"id", "tone", "title", "text", "effects", "regiment_effects", "rarity", "weight", "weight_mods", "weight_flags",
             "season", "tag", "cooldown", "once", "target", "regiments", "ruin_from", "ruin_below", "hostile", "friendly",
             "figures", "triggers", "conditions", "year_from", "year_to", "excludes_events", "history", "group"}
SEASON_IDS = {"winter", "spring", "summer", "autumn"}
event_ids = {e["id"] for e in events}
tones_cnt = defaultdict(int)
mean = defaultdict(float)  # середній внесок однієї картки в показник (з урахуванням пропорції тонів)
tone_share = news.get("tones", {})
by_tone_cards = defaultdict(list)
card_ids = set()
for c in news.get("cards", []):
    cid = "картка " + c.get("id", "?")
    if c.get("id") in card_ids:
        err(cid, "повторюється id")
    card_ids.add(c.get("id"))
    for k in c:
        if k not in CARD_KEYS:
            err(cid, f"невідоме поле «{k}»")
    if c.get("tone") not in tone_share:
        err(cid, f"невідомий тон {c.get('tone')}")
    tones_cnt[c.get("tone")] += 1
    by_tone_cards[c.get("tone")].append(c)
    if c.get("rarity", "common") not in news.get("rarity", {}):
        err(cid, f"невідома рідкість {c.get('rarity')}")
    seasons = c.get("season", [])
    for sn in ([seasons] if isinstance(seasons, str) else seasons):
        if sn not in SEASON_IDS:
            err(cid, f"невідомий сезон {sn}")
    for k, v in c.get("effects", {}).items():
        if k not in STATS:
            err(cid, f"невідомий показник «{k}»")
        if isinstance(v, list) and (len(v) != 2 or v[0] > v[1]):
            err(cid, f"поганий діапазон {k}: {v}")
    for k, v in c.get("regiment_effects", {}).items():
        if k not in ("ruin", "loyalty"):
            err(cid, f"regiment_effects: лише ruin і loyalty, а не {k}")
    if c.get("regiment_effects") and c.get("target") != "regiment":
        err(cid, "regiment_effects без target: regiment")
    for r in c.get("regiments", []):
        if r not in regiments:
            err(cid, f"невідомий полк {r}")
    for f in c.get("figures", []):
        if f not in figures:
            err(cid, f"невідома постать {f}")
    hostile, friendly = set(c.get("hostile", [])), set(c.get("friendly", []))
    for pw in hostile | friendly:
        if pw not in powers:
            err(cid, f"невідома держава {pw}")
    if hostile & friendly:
        err(cid, "держава водночас ворожа й дружня")
    for t in c.get("triggers", []):
        for k in t:
            if k not in TRIGGER_KEYS:
                err(cid, f"невідомий ключ тригера «{k}»")
            if k == "chance":
                err(cid, "у картки шанс задає вага, а не chance")
        for f in set(t.get("flags_required", [])) | set(t.get("flags_forbidden", [])) | set(t.get("flags_any", [])):
            if not flag_known(f):
                err(cid, f"прапорець «{f}» ніхто не ставить")
        if set(t.get("flags_required", [])) & set(t.get("flags_forbidden", [])):
            err(cid, "прапорець водночас потрібен і заборонений")
        for r in t.get("regiments_owned", []):
            if r not in regiments:
                err(cid, f"невідомий полк {r}")
    for cond in c.get("conditions", []) + [m[:3] for m in c.get("weight_mods", [])]:
        if cond[0] not in STATS or cond[1] not in (">=", ">", "<=", "<", "=="):
            err(cid, f"погана умова {cond}")
    if c.get("year_from", START) > c.get("year_to", END):
        err(cid, "year_from > year_to")
    for eid in c.get("excludes_events", []):
        if eid not in event_ids:
            warn(cid, f"excludes_events: події {eid} поки немає в events.json (можливо, прийде з сезонами)")
    # Ворожі дії держави мусять бути позначені hostile, інакше картка суперечитиме союзу
    # (виняток — картка саме про союзника: тригер вимагає договору з цією державою).
    txt = c.get("title", "") + " " + c.get("text", "")
    for pw, rx in {"crimea": r"[Тт]атар|[Оо]рд[аиу]|чамбул|[Нн]огай", "ottomans": r"[Тт]урецьк[іи] залог|[Тт]урки з", "poland": r"[Кк]оронн[іи] жовнір", "moscow": r"[Рр]атні люди"}.items():
        allied_req = {diplomacy["treaties"][f].get("ends_on_war") for t in c.get("triggers", []) for f in t.get("flags_required", []) if f in TREATIES}
        if re.search(rx, txt) and c.get("tone") == "bad" and pw not in hostile and pw not in allied_req:
            err(cid, f"погана картка про дії держави {pw} без hostile: [\"{pw}\"]")
    # постаті в тексті
    for fid, rx in name_re.items():
        if fid not in c.get("figures", []) and rx.search(txt):
            err(cid, f"у тексті згадано {figures[fid]['name']}, але постаті немає в figures")
    for ph in re.findall(r"\{(\w+)\}", txt):
        if ph in REGIMENT_PH:
            if c.get("target") != "regiment":
                err(cid, f"{{{ph}}} без target: regiment")
        elif ph not in CAPITAL_PH:
            err(cid, f"невідома підстановка {{{ph}}}")
    # тон і знак ефектів
    total = 0.0
    weights_stat = {"money": 1, "population": 0.3, "army": 3, "training": 3, "mercenaries": 3}
    for k, v in c.get("effects", {}).items():
        val = sum(v) / 2 if isinstance(v, list) else v
        if k in ("tension",):
            continue
        total += val * weights_stat.get(k, 1)
    for k, v in c.get("regiment_effects", {}).items():
        val = sum(v) / 2 if isinstance(v, list) else v
        total += -val * 3 if k == "ruin" else val * 0.3
    if c.get("tone") == "good" and total < 0:
        err(cid, f"добра картка зі шкідливими наслідками (сума {total:+.1f})")
    if c.get("tone") == "bad" and total > 0:
        err(cid, f"погана картка з корисними наслідками (сума {total:+.1f})")

rar = news.get("rarity", {})
for tone, cards in by_tone_cards.items():
    wsum = sum(c.get("weight", rar.get(c.get("rarity", "common"), 6)) for c in cards)
    for c in cards:
        share = tone_share.get(tone, 0) * c.get("weight", rar.get(c.get("rarity", "common"), 6)) / wsum
        for k, v in c.get("effects", {}).items():
            mean[k] += share * (sum(v) / 2 if isinstance(v, list) else v)
for tone in tone_share:
    if not by_tone_cards.get(tone):
        err("колода", f"немає жодної картки тону {tone}")

# ---------- звіт
by5 = defaultdict(int)
for ev in events:
    y0, y1 = window(ev)
    for start in range(START, END + 1, 5):
        if y0 <= start + 4 and y1 >= start:
            by5[start] += 1
print(f"Подій: {len(events)}; постатей: {len(figures)}; груп: {len(groups)}")
print(f"Звісток у колоді: {len(news.get('cards', []))} (" + ", ".join(f"{t}: {n}" for t, n in sorted(tones_cnt.items())) + ")")
print("Середній внесок однієї звістки (без умов):", ", ".join(f"{k} {v:+.2f}" for k, v in sorted(mean.items()) if k != "tension"))
print("Подій, можливих у п'ятиріччі:", ", ".join(f"{s}–{s + 4}: {by5[s]}" for s in sorted(by5)))
for w in warnings:
    print("Попередження:", w)
for e in errors:
    print("ПОМИЛКА:", e)
print("Гаразд." if not errors else f"Помилок: {len(errors)}")
sys.exit(1 if errors else 0)
