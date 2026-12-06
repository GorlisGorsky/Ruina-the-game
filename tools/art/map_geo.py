"""Запуск: python3 tools/art/map_geo.py data/map.json data/regiments.json
Генерує геометрію карти Гетьманщини: межу, полки (Вороной у межі), річки, міста.
Вихід: JSON з координатами в пікселях полотна карти (MAP_W x MAP_H)."""
import json, math, sys
import numpy as np
from scipy.spatial import Voronoi
from shapely.geometry import Polygon, Point, LineString, box
from shapely.ops import unary_union

LON0, LAT0 = 27.3, 52.45
K = 104.0
COS = math.cos(math.radians(49.5))
MAP_W, MAP_H = 800, 600

def P(lat, lon):
    return ((lon - LON0) * COS * K + 120, (LAT0 - lat) * K + 10)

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
    "nizhyn": ("Ніжин", 51.05, 31.89),
    "chernihiv": ("Чернігів", 51.49, 31.29),
}
SICH = ("Січ", 47.62, 34.27)
# Де підписати місто відносно знака: [dx, dy, вирівнювання]. Типово — праворуч угорі.
LABELS = {
    "bila_tserkva": [-10, 18, "right_edge"],
    "kaniv": [-8, -9, "right_edge"],
    "korsun": [-10, 18, "right_edge"],
    "cherkasy": [-9, 18, "right_edge"],
}

BORDER = [
    (52.25, 30.9), (52.30, 31.8), (52.25, 32.9), (51.95, 33.6), (51.5, 34.1), (50.95, 34.6),
    (50.55, 35.25), (50.05, 35.45), (49.55, 35.35), (49.05, 34.9), (48.85, 34.1),
    (48.95, 33.5), (48.75, 33.0), (48.45, 32.4), (48.25, 31.7), (48.15, 30.8),
    (48.05, 29.8), (48.15, 28.8), (48.35, 28.0), (48.75, 27.6), (49.25, 27.55),
    (49.75, 27.9), (50.05, 28.5), (50.45, 29.0), (50.85, 29.5), (51.25, 30.0), (51.6, 30.4),
]

# Дніпро — головна межа між берегами.
DNIPRO = [(52.6, 30.45), (51.9, 30.55), (51.3, 30.6), (50.9, 30.55), (50.52, 30.6), (50.3, 30.85),
          (50.1, 31.3), (49.9, 31.4), (49.75, 31.5), (49.55, 31.85), (49.44, 32.12), (49.25, 32.6),
          (49.07, 33.4), (48.85, 34.0), (48.55, 34.75), (48.3, 35.05), (47.85, 35.1), (47.6, 34.6),
          (47.55, 34.1), (47.3, 33.6), (46.95, 33.2), (46.6, 32.6), (46.5, 31.9)]
RIVERS = {
    "Десна": [(52.4, 33.3), (51.95, 33.2), (51.7, 32.6), (51.55, 31.9), (51.48, 31.3), (51.2, 30.9), (50.9, 30.75), (50.55, 30.6)],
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
    ("Річ Посполита", 51.6, 28.4), ("Московське царство", 51.3, 35.2),
    ("Кримське ханство", 46.95, 35.5), ("Молдавія · Порта", 46.9, 29.4),
]

def proj(pts):
    return [P(a, b) for a, b in pts]

def rnd(seq):
    return [[round(x, 1), round(y, 1)] for x, y in seq]

def main(out):
    border = Polygon(proj(BORDER)).buffer(0)
    ids = list(TOWNS)
    pts = np.array([P(TOWNS[i][1], TOWNS[i][2]) for i in ids])
    # Далекі фіктивні точки, щоб усі клітинки були скінченні.
    far = np.array([[-3000, -3000], [4000, -3000], [-3000, 4000], [4000, 4000]])
    vor = Voronoi(np.vstack([pts, far]))
    dnipro = LineString(proj(DNIPRO))
    # Розділимо територію Дніпром на два береги.
    from shapely.ops import split
    halves = list(split(border, dnipro.buffer(0.01)).geoms) if False else None
    left_side = Polygon(proj(DNIPRO) + [P(46.0, 40), P(53.5, 40)]).buffer(0)
    right_bank = border.difference(left_side)
    left_bank = border.intersection(left_side)
    banks = {"right": right_bank, "left": left_bank}
    regs = json.load(open(sys.argv[2]))["regiments"]
    bank_of = {r["id"]: r["bank"] for r in regs}
    result = []
    for n, rid in enumerate(ids):
        region = vor.regions[vor.point_region[n]]
        cell = Polygon([vor.vertices[v] for v in region]).buffer(0)
        poly = cell.intersection(banks[bank_of[rid]])
        if poly.geom_type != "Polygon":
            poly = max(poly.geoms, key=lambda g: g.area)
        poly = poly.simplify(0.6)
        x, y = pts[n]
        c = poly.representative_point()
        result.append({"id": rid, "town": TOWNS[rid][0], "town_pos": [round(x, 1), round(y, 1)],
                       "label_pos": [round(c.x, 1), round(c.y, 1)],
                       "label": LABELS.get(rid, [10, -9, "left_edge"]),
                       "polygon": rnd(list(poly.exterior.coords)[:-1])})
    data = {
        "_note": "Згенеровано tools/art/map_geo.py. Координати — пікселі полотна карти %dx%d. Межі полків наближені (клітинки Вороного навколо полкових міст), не історичні." % (MAP_W, MAP_H),
        "size": [MAP_W, MAP_H],
        "view": [0, 0, MAP_W, MAP_H],
        "compass": [735, 75],
        "cartouche": [250, 522],
        "dnipro_label": [470, 400, 28],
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
