#!/usr/bin/env python3
"""Таблиця «до / після» двох масових симуляцій (tools/mass_sim.gd) у .xlsx.

Запуск:  python3 tools/compare_report.py <вихід.xlsx> <до: тека з csv> <після: тека з csv> [<легка: тека>] [<важка: тека>]
"""
import csv, glob, sys
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from openpyxl.utils import get_column_letter

HET = {"vyhovsky": "Виговський", "yurii_khmelnytsky": "Юрій Хмельницький", "somko": "Сомко", "teteria": "Тетеря",
       "briukhovetsky": "Брюховецький", "doroshenko": "Дорошенко", "mnohohrishny": "Многогрішний",
       "samoilovych": "Самойлович", "bohun": "Богун", "sirko": "Сірко"}
STY = {"aggressive": "Агресивний", "economist": "Економіст", "diplomat": "Дипломат", "politician": "Політик", "balanced": "Збалансований"}
SKI = {"novice": "Новачок", "veteran": "Бувалий"}
ENEMY = {"moscow": "Москва", "poland": "Річ Посполита", "crimea": "Крим", "ottomans": "Порта", "rival": "Суперник за Дніпром", "rebels": "Бунтівники"}
LEFT = {"pereiaslav", "kropyvna", "myrhorod", "poltava", "pryluky", "nizhyn", "chernihiv"}


def load(d):
    out = []
    for p in glob.glob(d + "/*.csv"):
        with open(p, encoding="utf-8") as f:
            out += [r for r in csv.DictReader(f) if None not in r.values() and r.get("top_letters") is not None]
    return out


def f(r, k):
    try:
        return float(r[k])
    except (ValueError, KeyError):
        return 0.0


def m(rs):
    """Поразка, перемога, Возз'єднання, битв на партію, виграних битв — у %."""
    n = max(len(rs), 1)
    b = sum(f(r, "battle") for r in rs)
    bw = sum(f(r, "battle_win") + f(r, "battle_rout") for r in rs)
    return [len(rs), round(100 * sum(r["result"] == "lost" for r in rs) / n), round(100 * sum(r["result"] == "win" for r in rs) / n),
            round(100 * sum(r["union"] == "1" for r in rs) / n), round(b / n, 1), round(100 * bw / max(b, 1))]


HEAD = ["партій", "поразка %", "перемога %", "Возз'єднання %", "битв на партію", "виграно битв %"]
sets = [("0.9.0", load(sys.argv[2])), ("0.9.1 Звичайна", load(sys.argv[3]))]
if len(sys.argv) > 4:
    sets.append(("0.9.1 Легка", load(sys.argv[4])))
if len(sys.argv) > 5:
    sets.append(("0.9.1 Важка", load(sys.argv[5])))

wb = Workbook()
ws = wb.active
ws.title = "До і після"
H = Font(bold=True, color="FFFFFF")
HF = PatternFill("solid", fgColor="7A1E12")
SF = PatternFill("solid", fgColor="EFE3C8")
ws.append(["«Руїна»: масова симуляція до (0.9.0) і після глобального ребалансу (0.9.1). Боти 5 стилів × новачок/бувалий за кожного гетьмана, столиці по колу."])
ws["A1"].font = Font(bold=True, size=13)


def block(title, groups):
    ws.append([])
    row = [title]
    for name, _ in sets:
        row += [name] + [""] * (len(HEAD) - 1)
    ws.append(row)
    for c in ws[ws.max_row]:
        c.font = H
        c.fill = HF
    ws.append([""] + HEAD * len(sets))
    for c in ws[ws.max_row]:
        c.fill = SF
        c.font = Font(bold=True)
        c.alignment = Alignment(wrap_text=True)
    for label, pred in groups:
        line = [label]
        for _, rs in sets:
            line += m([r for r in rs if pred(r)])
        ws.append(line)


block("Усі партії", [("усі", lambda r: True)])
block("Рівень гравця", [(SKI[k], (lambda k: lambda r: r["skill"] == k)(k)) for k in SKI])
for sk in SKI:
    block("Стиль: " + SKI[sk], [(STY[k], (lambda k, sk: lambda r: r["style"] == k and r["skill"] == sk)(k, sk)) for k in STY])
for sk in SKI:
    block("Берег столиці: " + SKI[sk], [(b, (lambda b, sk: lambda r: (r["capital"] in LEFT) == (b == "Лівобережжя") and r["skill"] == sk)(b, sk)) for b in ["Правобережжя", "Лівобережжя"]])
for sk in SKI:
    block("Гетьман: " + SKI[sk], [(HET[k], (lambda k, sk: lambda r: r["hetman"] == k and r["skill"] == sk)(k, sk)) for k in HET])

ws2 = wb.create_sheet("Битви з ворогами")
ws2.append(["Виграно битв, % (у дужках — битв на партію). Без союзників великі держави тепер сильніші за Гетьманщину."])
ws2["A1"].font = Font(bold=True, size=13)
ws2.append([])
head = ["Ворог / рівень"]
for name, _ in sets:
    head += [name + ": новачок", name + ": бувалий"]
ws2.append(head)
for c in ws2[ws2.max_row]:
    c.font = H
    c.fill = HF
    c.alignment = Alignment(wrap_text=True)
for e in ENEMY:
    line = [ENEMY[e]]
    for _, rs in sets:
        for sk in SKI:
            sub = [r for r in rs if r["skill"] == sk]
            w = sum(f(r, f"vs_{e}_win") for r in sub)
            l = sum(f(r, f"vs_{e}_lose") for r in sub)
            line.append(f"{round(100 * w / max(w + l, 1))} % ({(w + l) / max(len(sub), 1):.1f})")
    ws2.append(line)

for sh in (ws, ws2):
    sh.column_dimensions["A"].width = 26
    for j in range(2, sh.max_column + 1):
        sh.column_dimensions[get_column_letter(j)].width = 12
    sh.freeze_panes = "B4"
wb.save(sys.argv[1])
print("saved", sys.argv[1])
