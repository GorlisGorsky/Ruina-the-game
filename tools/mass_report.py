#!/usr/bin/env python3
"""Зведена таблиця масової симуляції (tools/mass_sim.gd) у .xlsx.

Запуск:  python3 tools/mass_report.py <вихід.xlsx> <csv> [<csv> ...]
"""
import csv, os, sys
from collections import Counter, defaultdict
from openpyxl import Workbook
from openpyxl.formatting.rule import ColorScaleRule
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter

HET = {"vyhovsky": "Виговський", "yurii_khmelnytsky": "Юрій Хмельницький", "somko": "Сомко", "teteria": "Тетеря",
       "briukhovetsky": "Брюховецький", "doroshenko": "Дорошенко", "mnohohrishny": "Многогрішний",
       "samoilovych": "Самойлович", "bohun": "Богун", "sirko": "Сірко"}
STY = {"aggressive": "Агресивний", "economist": "Економіст", "diplomat": "Дипломат", "politician": "Політик", "balanced": "Збалансований"}
SKI = {"novice": "Новачок", "veteran": "Бувалий"}
CAP = {"chyhyryn": "Чигирин", "cherkasy": "Черкаси", "kaniv": "Канів", "korsun": "Корсунь", "bila_tserkva": "Біла Церква",
       "uman": "Умань", "bratslav": "Брацлав", "vinnytsia": "Вінниця", "kyiv": "Київ", "pereiaslav": "Переяслав",
       "kropyvna": "Кропивна", "myrhorod": "Миргород", "poltava": "Полтава", "pryluky": "Прилуки", "nizhyn": "Ніжин", "chernihiv": "Чернігів"}
ENEMY = {"moscow": "Москва", "poland": "Річ Посполита", "crimea": "Крим", "ottomans": "Порта", "rival": "Суперник за Дніпром", "rebels": "Бунтівники"}

rows = []
for p in sys.argv[2:]:
    with open(p, encoding="utf-8") as f:
        rows += [r for r in csv.DictReader(f) if None not in r.values() and r.get("top_letters") is not None]
for r in rows:
    for k, v in list(r.items()):
        if k not in ("hetman", "capital", "style", "skill", "difficulty", "result", "cause", "path", "goal", "top_letters"):
            try:
                r[k] = float(v)
            except ValueError:
                r[k] = 0.0
    r["bw"] = r["battle_win"] + r["battle_rout"]
    r["bl"] = r["battle_loss"] + r["battle_crushed"] + r["battle_retreat"]

N = len(rows)
HDR = Font(bold=True, color="FFFFFF")
HFILL = PatternFill("solid", fgColor="7A1E12")
SUB = PatternFill("solid", fgColor="EFE3C8")


def pct(a, b):
    return a / b if b else 0.0


def avg(rs, k):
    return sum(r[k] for r in rs) / len(rs) if rs else 0.0


def metrics(rs):
    n = len(rs)
    bat = sum(r["battle"] for r in rs)
    hw = sum(r["battle_hetman_win"] for r in rs)
    hl = sum(r["battle_hetman_lose"] for r in rs)
    dw = sum(r["battle_detachment_win"] for r in rs)
    dl = sum(r["battle_detachment_lose"] for r in rs)
    wars_end = sum(r["war_end_won"] + r["war_end_lost"] + r["war_end_even"] for r in rs)
    lost = [r for r in rs if r["result"] == "lost"]
    return [
        n,
        pct(sum(r["result"] == "win" for r in rs), n),
        pct(sum(r["result"] == "kept" for r in rs), n),
        pct(len(lost), n),
        pct(sum(r["union"] for r in rs), n),
        round(avg(lost, "end_year")) if lost else "",
        avg(rs, "score"),
        avg(rs, "battle"),
        pct(sum(r["bw"] for r in rs), bat),
        pct(sum(r["battle_rout"] for r in rs), bat),
        pct(sum(r["battle_draw"] for r in rs), bat),
        pct(sum(r["bl"] for r in rs), bat),
        pct(hw, hw + hl),
        pct(dw, dw + dl),
        avg(rs, "war"),
        pct(sum(r["war_end_won"] for r in rs), wars_end),
        pct(sum(r["war_end_lost"] for r in rs), wars_end),
        avg(rs, "siege"),
        avg(rs, "city_lost"),
        avg(rs, "rebellion"),
        avg(rs, "rada_letters"),
        pct(sum(r["rada_letters"] > 0 for r in rs), n),
        pct(sum(r["goal"] == "done" for r in rs), n),
        avg(rs, "unity"), avg(rs, "money"), avg(rs, "grip"), avg(rs, "army"),
    ]


MCOLS = ["Партій", "Перемога", "Державність без єдності", "Поразка", "Возз'єднання", "Рік поразки (сер.)", "Бал (сер.)",
         "Битв за партію", "Битви: виграно", "Битви: розгром ворога", "Битви: нічия", "Битви: програно/відступ",
         "Гетьманське військо: виграно", "Загін: виграно", "Воєн за партію", "Війни: виграно", "Війни: програно",
         "Облог за партію", "Втрачено міст за партію", "Бунтів полків за партію", "Листів «Рада проти гетьмана»",
         "Партій з радою проти гетьмана", "Особиста мета досягнута", "Єдність наприкінці", "Скарбниця наприкінці",
         "Булава наприкінці", "Військо наприкінці"]
PCT_COLS = {"Перемога", "Державність без єдності", "Поразка", "Возз'єднання", "Битви: виграно", "Битви: розгром ворога", "Битви: нічия",
            "Битви: програно/відступ", "Гетьманське військо: виграно", "Загін: виграно", "Війни: виграно", "Війни: програно",
            "Партій з радою проти гетьмана", "Особиста мета досягнута"}

wb = Workbook()


def sheet(title, note=None):
    ws = wb.create_sheet(title)
    if note:
        ws.append([note])
        ws["A1"].font = Font(italic=True)
        ws.append([])
    return ws


def table(ws, head, data, first_cols=1, color_cols=(), reverse_cols=()):
    start = ws.max_row + 1 if ws.max_row > 1 or ws["A1"].value else 1
    ws.append(head)
    for c in ws[start]:
        c.font = HDR
        c.fill = HFILL
        c.alignment = Alignment(wrap_text=True, vertical="center", horizontal="center")
    ws.row_dimensions[start].height = 45
    for row in data:
        ws.append(row)
    end = ws.max_row
    for j, h in enumerate(head, 1):
        col = get_column_letter(j)
        for i in range(start + 1, end + 1):
            c = ws[f"{col}{i}"]
            if j <= first_cols:
                c.font = Font(bold=True)
                c.fill = SUB
            elif h in PCT_COLS or h.endswith("%") or h in color_cols or h in reverse_cols:
                if isinstance(c.value, float):
                    c.number_format = "0%"
            elif isinstance(c.value, float):
                c.number_format = "0.0"
        if h in ("Поразка",) or h in reverse_cols:
            ws.conditional_formatting.add(f"{col}{start+1}:{col}{end}", ColorScaleRule(start_type="min", start_color="FFFFFF", end_type="max", end_color="E06050"))
        elif h in ("Перемога", "Битви: виграно") or h in color_cols:
            ws.conditional_formatting.add(f"{col}{start+1}:{col}{end}", ColorScaleRule(start_type="min", start_color="FFFFFF", end_type="max", end_color="7FBF6A"))
    ws.append([])
    return start


def widths(ws, first=24, other=13):
    ws.column_dimensions["A"].width = first
    for j in range(2, ws.max_column + 1):
        ws.column_dimensions[get_column_letter(j)].width = other
    ws.freeze_panes = "B1"


by = lambda key: (lambda rs: defaultdict(list, {k: [r for r in rs if r[key] == k] for k in {r[key] for r in rs}}))(rows)

# ---- 1. Зведення
ws = wb.active
ws.title = "Зведення"
ws.append([f"Масова симуляція «Руїни» {os.environ.get('RUINA_VER', '0.9.0')}: {N} партій. 10 гетьманів × 5 стилів × 2 рівні гравця, столиці по колу. Відсотки — частка партій або битв."])
ws["A1"].font = Font(bold=True, size=13)
ws.append([])
table(ws, ["Усі партії"] + MCOLS, [["Усі"] + metrics(rows)])
table(ws, ["Рівень гравця"] + MCOLS, [[SKI[k]] + metrics(by("skill")[k]) for k in SKI])
table(ws, ["Стиль гри"] + MCOLS, [[STY[k]] + metrics(by("style")[k]) for k in STY])
table(ws, ["Гетьман"] + MCOLS, [[HET[k]] + metrics(by("hetman")[k]) for k in HET])
widths(ws)

# ---- 2. Гетьман × рівень
ws = sheet("Гетьман × рівень", "Кожен гетьман окремо для новачка й бувалого гравця (усі стилі разом).")
data = []
for h in HET:
    for s in SKI:
        rs = [r for r in rows if r["hetman"] == h and r["skill"] == s]
        data.append([f"{HET[h]} — {SKI[s]}"] + metrics(rs))
table(ws, ["Гетьман — рівень"] + MCOLS, data)
widths(ws, 30)

# ---- 3. Матриці гетьман × стиль
ws = sheet("Гетьман × стиль", "Матриці: рядки — гетьмани, стовпці — стилі. Окремо для новачка й бувалого.")
for label, fn, rev in [("Поразка", lambda rs: pct(sum(r["result"] == "lost" for r in rs), len(rs)), True),
                       ("Перемога", lambda rs: pct(sum(r["result"] == "win" for r in rs), len(rs)), False),
                       ("Битви: виграно", lambda rs: pct(sum(r["bw"] for r in rs), sum(r["battle"] for r in rs)), False)]:
    for s in SKI:
        head = [f"{label}: {SKI[s]}"] + [STY[k] for k in STY] + ["Усі стилі"]
        data = []
        for h in HET:
            line = [HET[h]]
            for st in STY:
                line.append(fn([r for r in rows if r["hetman"] == h and r["style"] == st and r["skill"] == s]))
            line.append(fn([r for r in rows if r["hetman"] == h and r["skill"] == s]))
            data.append(line)
        line = ["Усі гетьмани"] + [fn([r for r in rows if r["style"] == st and r["skill"] == s]) for st in STY] + [fn([r for r in rows if r["skill"] == s])]
        data.append(line)
        cols = head[1:]
        table(ws, head, data, reverse_cols=cols if rev else (), color_cols=() if rev else cols)
widths(ws, 26, 15)

# ---- 4. Стиль × рівень
ws = sheet("Стиль × рівень")
data = []
for st in STY:
    for s in SKI:
        data.append([f"{STY[st]} — {SKI[s]}"] + metrics([r for r in rows if r["style"] == st and r["skill"] == s]))
table(ws, ["Стиль — рівень"] + MCOLS, data)
widths(ws, 28)

# ---- 5. Столиці
ws = sheet("Столиці", "Столиці йдуть по колу, тож на кожну припадає ~1/16 партій кожного гетьмана.")
data = []
for c in CAP:
    rs = [r for r in rows if r["capital"] == c]
    nov = [r for r in rs if r["skill"] == "novice"]
    vet = [r for r in rs if r["skill"] == "veteran"]
    data.append([CAP[c], len(rs), pct(sum(r["result"] == "win" for r in rs), len(rs)), pct(sum(r["result"] == "lost" for r in rs), len(rs)),
                 pct(sum(r["result"] == "lost" for r in nov), len(nov)), pct(sum(r["result"] == "lost" for r in vet), len(vet)),
                 pct(sum(r["union"] for r in rs), len(rs)), avg(rs, "siege"), avg(rs, "city_lost"), avg(rs, "score")])
table(ws, ["Столиця", "Партій", "Перемога", "Поразка", "Поразка новачка %", "Поразка бувалого %", "Возз'єднання", "Облог за партію",
           "Втрачено міст за партію", "Бал (сер.)"], data, reverse_cols=("Поразка новачка %", "Поразка бувалого %"))
widths(ws, 18)

# ---- 6. Битви
ws = sheet("Битви", "Виграно = перемога + розгром ворога; програно = поразка, розгром нашого війська або відступ.")
data = []
for h in HET:
    for s in SKI:
        rs = [r for r in rows if r["hetman"] == h and r["skill"] == s]
        b = sum(r["battle"] for r in rs)
        data.append([f"{HET[h]} — {SKI[s]}", avg(rs, "battle"), pct(sum(r["bw"] for r in rs), b), pct(sum(r["battle_rout"] for r in rs), b),
                     pct(sum(r["battle_draw"] for r in rs), b), pct(sum(r["battle_loss"] for r in rs), b), pct(sum(r["battle_crushed"] for r in rs), b),
                     pct(sum(r["battle_retreat"] for r in rs), b), avg(rs, "battle_our_losses"), avg(rs, "incident")])
table(ws, ["Гетьман — рівень", "Битв за партію", "Виграно %", "Розгром ворога %", "Нічия %", "Поразка %", "Розгром нашого %", "Відступ %",
           "Наші втрати за партію, тис.", "Несподіванок за партію"], data, color_cols=("Виграно %",), reverse_cols=("Поразка %", "Розгром нашого %"))
data = []
for e in ENEMY:
    for s in SKI:
        rs = [r for r in rows if r["skill"] == s]
        w = sum(r[f"vs_{e}_win"] for r in rs)
        l = sum(r[f"vs_{e}_lose"] for r in rs)
        data.append([f"{ENEMY[e]} — {SKI[s]}", (w + l) / len(rs), pct(w, w + l)])
table(ws, ["Ворог — рівень", "Битв (виграних і програних) за партію", "Виграно %"], data, color_cols=("Виграно %",))
data = []
for s in SKI:
    rs = [r for r in rows if r["skill"] == s]
    hw, hl = sum(r["battle_hetman_win"] for r in rs), sum(r["battle_hetman_lose"] for r in rs)
    dw, dl = sum(r["battle_detachment_win"] for r in rs), sum(r["battle_detachment_lose"] for r in rs)
    data.append([SKI[s], pct(hw, hw + hl), (hw + hl) / len(rs), pct(dw, dw + dl), (dw + dl) / len(rs)])
table(ws, ["Рівень", "Гетьманське військо: виграно %", "Гетьманське: битв за партію", "Загін: виграно %", "Загін: битв за партію"], data)
widths(ws, 30, 15)

# ---- 7. Війни
ws = sheet("Війни й облоги")
data = []
for h in HET:
    rs = by("hetman")[h]
    e = sum(r["war_end_won"] + r["war_end_lost"] + r["war_end_even"] for r in rs)
    data.append([HET[h], avg(rs, "war"), pct(sum(r["war_end_won"] for r in rs), e), pct(sum(r["war_end_lost"] for r in rs), e),
                 pct(sum(r["war_end_even"] for r in rs), e), avg(rs, "siege"), avg(rs, "city_lost"), avg(rs, "city_regained"), avg(rs, "rebellion")])
table(ws, ["Гетьман", "Воєн за партію", "Війни: виграно %", "Війни: програно %", "Нічия %", "Облог за партію", "Втрачено міст",
           "Повернуто міст", "Бунтів полків"], data, color_cols=("Війни: виграно %",), reverse_cols=("Війни: програно %",))
widths(ws, 22, 15)

# ---- 8. Причини поразок
ws = sheet("Причини поразок")
causes = Counter(r["cause"] for r in rows if r["result"] == "lost")
data = []
for c, n in causes.most_common():
    nov = sum(1 for r in rows if r["result"] == "lost" and r["cause"] == c and r["skill"] == "novice")
    vet = n - nov
    data.append([c, n, pct(n, sum(causes.values())), nov, vet])
table(ws, ["Причина", "Поразок", "Частка поразок %", "Новачок", "Бувалий"], data)
head = ["Гетьман"] + [c[:40] for c, _ in causes.most_common(6)]
data = []
for h in HET:
    rs = [r for r in by("hetman")[h] if r["result"] == "lost"]
    data.append([HET[h]] + [sum(1 for r in rs if r["cause"] == c) for c, _ in causes.most_common(6)])
table(ws, head, data)
widths(ws, 60, 16)

# ---- 9. Роки поразок
ws = sheet("Роки поразок", "Коли партія закінчується поразкою: п'ятиріччя × рівень гравця (кількість поразок).")
buckets = [(1657, 1661), (1662, 1666), (1667, 1671), (1672, 1676), (1677, 1681), (1682, 1687)]
data = []
for a, b in buckets:
    line = [f"{a}–{b}"]
    for s in SKI:
        line.append(sum(1 for r in rows if r["result"] == "lost" and r["skill"] == s and a <= r["end_year"] <= b))
    data.append(line)
table(ws, ["Роки"] + [SKI[s] for s in SKI], data)
widths(ws, 16)

# ---- 10. Листи
ws = sheet("Листи", "Найчастіші листи (з 12 найчастіших у кожній партії): скільки разів на партію в середньому.")
cnt = Counter()
for r in rows:
    for part in r["top_letters"].split():
        k, _, v = part.rpartition(":")
        cnt[k] += int(v)
table(ws, ["Лист (id)", "Разів на партію"], [[k, v / N] for k, v in cnt.most_common(40)])
widths(ws, 30)

# ---- 11. Дані
ws = sheet("Дані")
cols = list(rows[0].keys())
ws.append(cols)
for r in rows:
    ws.append([r[c] for c in cols])
ws.freeze_panes = "A2"

wb.save(sys.argv[1])
print("збережено", sys.argv[1], N, "партій")
