"""Запуск: python3 tools/art/map_geo.py data/map.json data/regiments.json
Генерує геометрію карти Гетьманщини: межу, полки (Вороной у межі), річки, міста.
Вихід: JSON з координатами в пікселях полотна карти (MAP_W x MAP_H)."""
import json, math, sys
import numpy as np
from scipy.spatial import Voronoi
from shapely.geometry import Polygon, Point, LineString, box
from shapely.ops import unary_union

LON0, LAT0 = 27.0, 53.15
K = 103.0
COS = math.cos(math.radians(50.0))
MAP_W, MAP_H = 800, 600

def P(lat, lon):
    return ((lon - LON0) * COS * K + 110, (LAT0 - lat) * K + 8)

# Полкові міста (lat, lon). Порядок і id — як у data/regiments.json.
TOWNS = {
    "chyhyryn": ("Чигирин", 49.08, 32.66),
    "cherkasy": ("Черкаси", 49.44, 32.06),
    "kaniv": ("Канів", 49.75, 31.46),
    "korsun": ("Корсунь", 49.42, 31.26),
    "bila_tserkva": ("Біла Церква", 49.80, 30.11),
    "uman": ("Умань", 48.75, 30.22),
    "bratslav": ("Брацлав", 48.82, 28.94),
    "vinnytsia": ("Вінниця", 49.23, 28.48),
    "kyiv": ("Київ", 50.45, 30.52),
    "pereiaslav": ("Переяслав", 50.07, 31.45),
    "kropyvna": ("Кропивна", 49.70, 32.05),
    "myrhorod": ("Миргород", 49.97, 33.60),
    "poltava": ("Полтава", 49.59, 34.55),
    "pryluky": ("Прилуки", 50.59, 32.39),
    "lubny": ("Лубни", 50.02, 33.00),
    "nizhyn": ("Ніжин", 51.05, 31.89),
    "chernihiv": ("Чернігів", 51.49, 31.29),
}
SICH = ("Січ", 47.62, 34.27)
# Де підписати місто відносно знака: [dx, dy, вирівнювання]. Типово — праворуч угорі.
LABELS = {
    "bila_tserkva": [-9, 17, "right_edge"],
    "kaniv": [-9, -8, "right_edge"],
    "korsun": [-9, -8, "right_edge"],
    "cherkasy": [10, 17, "left_edge"],
    "chyhyryn": [10, 24, "left_edge"],
    "vinnytsia": [-9, -8, "right_edge"],
    "lubny": [6, -26, "left_edge"],
}

# Кордон Гетьманщини близько 1657 р. (наближено): Київщина, Брацлавщина, Чернігівщина зі Стародубом.
BORDER = [
    (51.45, 28.0), (51.6, 29.5), (51.75, 30.3), (52.35, 30.9), (52.75, 31.6),
    (53.0, 32.4), (52.95, 33.3), (52.55, 33.95), (52.0, 34.1), (51.55, 34.05), (51.2, 33.95),
    (50.9, 34.2), (50.55, 34.55), (50.2, 35.0), (49.8, 35.25), (49.35, 35.2), (49.0, 34.95),
    (48.75, 34.4), (48.6, 33.4), (48.45, 32.6), (48.25, 31.8), (48.1, 30.9), (48.05, 29.9),
    (48.0, 29.0), (48.2, 28.2), (48.5, 27.75), (49.1, 27.55), (49.6, 27.65), (50.1, 27.85),
    (50.6, 27.85), (51.0, 27.9),
]

# Сотенні містечка полків (з реєстру 1649 і пізніших переліків, наближено).
# Межі полків — об'єднання клітинок Вороного навколо полкового й сотенних міст.
SOTNIAS = {
    "kyiv": [(50.18, 30.32), (51.27, 30.22), (50.93, 29.9), (50.46, 29.81), (51.32, 28.8), (50.5, 29.23), (50.1, 30.62), (51.1, 29.0)],
    "bila_tserkva": [(50.08, 29.92), (49.88, 29.43), (49.73, 29.66), (49.68, 30.48), (49.48, 29.27), (49.37, 29.67), (49.9, 28.6), (50.25, 28.66)],
    "kaniv": [(49.97, 31.04), (49.55, 30.88), (49.95, 31.3), (49.83, 30.75)],
    "korsun": [(49.39, 31.05), (49.25, 30.83), (49.08, 30.97), (49.01, 31.39)],
    "cherkasy": [(49.22, 31.88), (49.53, 31.76), (49.33, 32.0)],
    "chyhyryn": [(49.13, 32.28), (49.03, 32.1), (49.08, 33.05), (48.85, 32.6), (48.7, 33.1), (48.75, 31.9)],
    "uman": [(48.68, 29.24), (48.99, 29.8), (48.66, 30.8), (48.4, 30.2), (48.35, 31.3), (48.9, 30.5)],
    "bratslav": [(48.67, 28.85), (48.97, 28.84), (48.45, 27.79), (48.13, 28.28), (48.55, 28.4), (48.35, 29.2)],
    "vinnytsia": [(49.38, 29.1), (49.22, 29.06), (49.56, 27.96), (49.33, 28.08), (49.0, 27.9), (49.0, 29.2)],
    "pereiaslav": [(50.35, 30.95), (50.36, 31.32), (50.28, 31.77), (50.44, 31.37), (50.0, 31.75)],
    "kropyvna": [(49.67, 32.04), (49.67, 32.33), (49.55, 32.2), (49.45, 32.55)],
    "myrhorod": [(49.79, 33.27), (50.37, 34.0), (50.0, 33.95), (49.55, 33.3)],
    "poltava": [(49.15, 34.2), (50.04, 34.6), (49.33, 34.3), (49.07, 33.42), (49.75, 35.0), (49.0, 34.7)],
    "pryluky": [(50.5, 32.71), (50.86, 32.39), (50.66, 32.9)],
    # 0.19: Лубенський полк (з 1658) — Лубни, Лохвиця, Пирятин, Ромни, Чорнухи.
    "lubny": [(50.36, 33.26), (50.24, 32.51), (50.75, 33.47), (50.28, 32.94)],
    "nizhyn": [(51.34, 32.88), (51.24, 33.2), (51.25, 32.42), (52.0, 33.26), (52.58, 32.76), (52.93, 33.45), (51.68, 33.91), (50.91, 31.12)],
    "chernihiv": [(51.89, 31.6), (51.52, 32.5), (51.52, 32.21), (51.7, 30.66), (51.65, 31.56), (52.3, 31.6), (52.6, 32.2)],
}

# Дніпро — головна межа між берегами.
DNIPRO = [(53.4, 30.4), (52.6, 30.45), (51.9, 30.55), (51.3, 30.6), (50.9, 30.55), (50.52, 30.6), (50.3, 30.85),
          (50.1, 31.3), (49.9, 31.4), (49.75, 31.5), (49.55, 31.85), (49.44, 32.12), (49.25, 32.6),
          (49.07, 33.4), (48.85, 34.0), (48.55, 34.75), (48.3, 35.05), (47.85, 35.1), (47.6, 34.6),
          (47.55, 34.1), (47.3, 33.6), (46.95, 33.2), (46.6, 32.6), (46.5, 31.9)]
RIVERS = {
    "Десна": [(53.3, 33.5), (52.85, 33.4), (52.4, 33.3), (51.95, 33.2), (51.7, 32.6), (51.55, 31.9), (51.48, 31.3), (51.2, 30.9), (50.9, 30.75), (50.55, 30.6)],
    "Рось": [(49.6, 29.3), (49.8, 30.1), (49.6, 30.6), (49.42, 31.2), (49.7, 31.55)],
    "Тясмин": [(48.85, 32.1), (49.08, 32.66), (49.15, 33.0), (49.12, 33.25)],
    "Сула": [(51.0, 33.6), (50.6, 33.3), (50.2, 33.0), (49.8, 32.9), (49.5, 32.85), (49.2, 32.9)],
    "Псел": [(51.3, 35.0), (50.8, 34.6), (50.2, 34.1), (49.7, 33.7), (49.1, 33.65)],
    "Ворскла": [(50.9, 35.8), (50.4, 35.2), (49.9, 34.75), (49.59, 34.55), (49.2, 34.3), (48.95, 34.05)],
    "Південний Буг": [(49.85, 27.2), (49.23, 28.48), (48.82, 28.94), (48.5, 29.8), (48.1, 30.6), (47.6, 31.2), (47.1, 31.8), (46.9, 31.95)],
    "Дністер": [(49.2, 26.6), (48.6, 27.2), (48.35, 28.0), (47.9, 28.9), (47.4, 29.4), (46.9, 29.9), (46.4, 30.3)],
    "Прип'ять": [(51.95, 27.0), (51.85, 28.5), (51.6, 29.6), (51.35, 30.2), (51.25, 30.4)],
}
NEIGHBOURS = [
    ("Річ Посполита", 51.95, 28.4), ("Московське царство", 51.95, 35.4),
    ("Кримське ханство", 47.85, 35.35), ("Молдавія · Порта", 47.75, 28.6),
]
# Декор гравюри: ліси Полісся, степові трави, Дніпрові пороги.
FOREST_ZONES = [[(53.1, 27.0), (53.1, 31.2), (52.3, 31.2), (51.6, 31.0), (51.1, 30.2), (50.7, 28.6), (50.9, 27.0)],
                [(53.1, 32.0), (53.1, 35.0), (52.2, 35.0), (52.3, 33.6), (52.8, 32.6)]]
STEPPE_ZONES = [[(48.4, 30.2), (48.5, 33.0), (48.9, 34.6), (48.7, 36.2), (46.9, 36.2), (46.9, 30.4), (47.6, 29.6)]]
RAPIDS = (48.1, 35.12)

def proj(pts):
    return [P(a, b) for a, b in pts]

def rnd(seq):
    return [[round(x, 1), round(y, 1)] for x, y in seq]

def main(out):
    border = Polygon(proj(BORDER)).buffer(0)
    ids = list(TOWNS)
    seeds, owner = [], []
    for rid in ids:
        seeds.append(P(TOWNS[rid][1], TOWNS[rid][2])); owner.append(rid)
        for lat, lon in SOTNIAS.get(rid, []):
            seeds.append(P(lat, lon)); owner.append(rid)
    far = np.array([[-3000, -3000], [4000, -3000], [-3000, 4000], [4000, 4000]])
    vor = Voronoi(np.vstack([np.array(seeds), far]))
    left_side = Polygon(proj(DNIPRO) + [P(46.0, 40), P(54.5, 40)]).buffer(0)
    banks = {"right": border.difference(left_side), "left": border.intersection(left_side)}
    regs = json.load(open(sys.argv[2]))["regiments"]
    bank_of = {r["id"]: r["bank"] for r in regs}
    cells = {rid: [] for rid in ids}
    for n, rid in enumerate(owner):
        region = vor.regions[vor.point_region[n]]
        cells[rid].append(Polygon([vor.vertices[v] for v in region]).buffer(0))
    polys = {}
    for rid in ids:
        poly = unary_union(cells[rid]).intersection(banks[bank_of[rid]])
        polys[rid] = poly
    # Клаптики, відрізані Дніпром від свого полку, віддаємо сусідові на тому ж березі.
    for rid in ids:
        poly = polys[rid]
        if poly.geom_type == "Polygon":
            continue
        parts = sorted(poly.geoms, key=lambda g: g.area, reverse=True)
        polys[rid] = parts[0]
        for piece in parts[1:]:
            best = max((o for o in ids if o != rid and bank_of[o] == bank_of[rid]),
                       key=lambda o: polys[o].buffer(0.5).intersection(piece).area)
            polys[best] = unary_union([polys[best], piece]).buffer(0.01).buffer(-0.01)
    # Розфарбовка меж: сусідні полки різних кольорів (жадібне фарбування).
    tints = {}
    for rid in ids:
        used = {tints[o] for o in tints if polys[o].buffer(1).intersects(polys[rid])}
        tints[rid] = next(c for c in range(6) if c not in used)
    from shapely.ops import polylabel
    result = []
    for rid in ids:
        poly = polys[rid]
        if poly.geom_type != "Polygon":
            poly = max(poly.geoms, key=lambda g: g.area)
        poly = poly.simplify(0.8)
        x, y = P(TOWNS[rid][1], TOWNS[rid][2])
        c = polylabel(poly, 1.0)
        result.append({"id": rid, "town": TOWNS[rid][0], "town_pos": [round(x, 1), round(y, 1)],
                       "label_pos": [round(c.x, 1), round(c.y, 1)],
                       "label": LABELS.get(rid, [10, -9, "left_edge"]),
                       "tint": tints[rid],
                       "polygon": rnd(list(poly.exterior.coords)[:-1])})
    rng = np.random.default_rng(5)
    def scatter(zones, n, min_d):
        pts = []
        shapes = [Polygon(proj(z)) for z in zones]
        tries = 0
        while len(pts) < n and tries < n * 60:
            tries += 1
            q = Point(rng.uniform(0, MAP_W), rng.uniform(0, MAP_H))
            if not any(sh.contains(q) for sh in shapes):
                continue
            if any(abs(q.x - a) < min_d and abs(q.y - b) < min_d for a, b in pts):
                continue
            if any(abs(q.x - nx) < 95 and -22 < ny - q.y < 14 for nx, ny in label_spots):
                continue
            pts.append((round(q.x, 1), round(q.y, 1)))
        return pts
    label_spots = [P(a, b) for _, a, b in NEIGHBOURS] + [(180, 52), (180, 90), (180, 20)]
    forests = scatter(FOREST_ZONES, 170, 12)
    steppe = scatter(STEPPE_ZONES, 90, 22)
    data = {
        "_note": "Згенеровано tools/art/map_geo.py. Координати — пікселі полотна карти %dx%d. Межі полків наближені: об'єднання клітинок Вороного навколо полкового і сотенних міст (tools/art/map_geo.py). tint — номер кольору розмальовки меж." % (MAP_W, MAP_H),
        "size": [MAP_W, MAP_H],
        "view": [0, 0, MAP_W, MAP_H],
        "compass": [735, 395],
        "cartouche": [175, 50],
        "dnipro_label": [540, 455, 33],
        "forests": [list(p) for p in forests],
        "steppe": [list(p) for p in steppe],
        "rapids": rnd([P(*RAPIDS)])[0],
        "border": rnd(list(border.exterior.coords)[:-1]),
        "regiments": result,
        "sich": {"name": SICH[0], "pos": rnd([P(SICH[1], SICH[2])])[0]},
        "rivers": [{"name": "Дніпро", "points": rnd(proj(DNIPRO)), "main": True}] +
                  [{"name": k, "points": rnd(proj(v))} for k, v in RIVERS.items()],
        "neighbours": [{"name": nm, "pos": rnd([P(a, b)])[0]} for nm, a, b in NEIGHBOURS],
    }
    json.dump(data, open(out, "w"), ensure_ascii=False, indent=1)

if __name__ == "__main__":
    main(sys.argv[1])
