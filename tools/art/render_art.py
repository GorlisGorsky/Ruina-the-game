"""Малює статичну графіку гри у стилі барокової гравюри.

Запуск з кореня репозиторію (потрібні Python 3 з numpy/scipy/shapely/Pillow і Node з Playwright):
    python3 tools/art/map_geo.py data/map.json data/regiments.json
    python3 tools/art/render_art.py
Результат — PNG у ui/art/. Шрифти беруться з fonts/.
"""
import json, math, os, subprocess, sys
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "ui", "art")
TMP = os.path.join(ROOT, "tools", "art", "_build")
FONTS = os.path.join(ROOT, "fonts")
SCALE = 2  # PNG удвічі більші за координати: чітко на телефонах

INK = "#3b2410"
RED = "#8b1a10"
PAPER = "#efe2c4"

geo = json.load(open(os.path.join(ROOT, "data", "map.json")))
VW, VH = geo["view"][2], geo["view"][3]

FONT_CSS = "".join(
    f"@font-face{{font-family:'{n}';src:url('file://{FONTS}/{f}');{extra}}}" for n, f, extra in [
        ("Ruslan Display", "RuslanDisplay-Regular.ttf", ""), ("Kurale", "Kurale-Regular.ttf", ""),
        ("Old Standard TT", "OldStandard-Regular.ttf", "font-weight:400;"),
        ("Old Standard TT", "OldStandard-Bold.ttf", "font-weight:700;"),
        ("Old Standard TT", "OldStandard-Italic.ttf", "font-style:italic;"),
    ])


def path(pts, close=True):
    return "M" + " L".join(f"{x},{y}" for x, y in pts) + (" Z" if close else "")


def smooth(pts):
    """Catmull-Rom → криві Безьє (ті самі, що малює map_view.gd)."""
    d = f"M{pts[0][0]},{pts[0][1]}"
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f" C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]},{p2[1]}"
    return d


def page(body, w, h, transparent=False, extra_css=""):
    bg = "transparent" if transparent else "#000"
    return f"""<!DOCTYPE html><html><head><meta charset="utf-8"><style>{FONT_CSS}
*{{margin:0;padding:0}} html,body{{width:{w}px;height:{h}px;background:{bg};overflow:hidden}} {extra_css}</style></head>
<body>{body}</body></html>"""


def grain(w, h, seed=7, opacity=".35"):
    return f"""<svg width="{w}" height="{h}" style="position:absolute;left:0;top:0;opacity:{opacity};mix-blend-mode:multiply">
<filter id="g{seed}"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="3" seed="{seed}"/>
<feColorMatrix values="0 0 0 0 .45  0 0 0 0 .33  0 0 0 0 .18  0 0 0 .6 0"/></filter>
<rect width="{w}" height="{h}" filter="url(#g{seed})"/></svg>"""


def rough_filter():
    return '<filter id="rough"><feTurbulence baseFrequency="0.04" numOctaves="2" seed="3"/><feDisplacementMap in="SourceGraphic" scale="2.2"/></filter>'


def map_base():
    """Тло карти: папір, обрис Гетьманщини, сусіди, Січ, роза вітрів, картуш."""
    s = [f'<defs>{rough_filter()}<pattern id="dots" width="7" height="7" patternUnits="userSpaceOnUse">'
         f'<circle cx="3.5" cy="3.5" r="0.6" fill="#5a4325" opacity=".35"/></pattern></defs>',
         f'<rect width="{VW}" height="{VH}" fill="#f1e4c6"/>',
         f'<rect width="{VW}" height="{VH}" fill="url(#dots)"/>',
         f'<path d="{path(geo["border"])}" fill="{PAPER}"/>',
         f'<path d="{path(geo["border"])}" fill="none" stroke="#4a2c12" stroke-width="9" opacity=".16" filter="url(#rough)"/>']
    # Ліси Полісся: дерева-«кульки» з тінню й стовбуром, як на гравюрах.
    for x, y in geo.get("forests", []):
        s.append(f'<g transform="translate({x},{y})"><path d="M0,3 L0,7" stroke="{INK}" stroke-width=".9"/>'
                 f'<path d="M-4.2,3 C-6,-1 -3,-6.5 0,-6.5 C3,-6.5 6,-1 4.2,3 Z" fill="#e9dbb8" stroke="{INK}" stroke-width=".8"/>'
                 f'<path d="M1,-4 L3.4,1.5 M2.4,-5 L4.4,0" stroke="{INK}" stroke-width=".5" opacity=".7"/></g>')
    # Степові трави.
    for x, y in geo.get("steppe", []):
        s.append(f'<path d="M{x-5},{y} q2,-5 3,-7 M{x-1},{y} q0,-6 1,-9 M{x+3},{y} q-1,-5 2,-7 M{x-7},{y} L{x+6},{y}" '
                 f'fill="none" stroke="#6b5a40" stroke-width=".7" opacity=".75"/>')
    sx, sy = geo["sich"]["pos"]
    s.append(f'''<g transform="translate({sx},{sy})"><path d="M-9,7 L-9,-3 L-5,-3 L-5,-8 L0,-12 L5,-8 L5,-3 L9,-3 L9,7 Z" fill="{INK}"/>
<path d="M0,-12 L0,-20 L8,-17 L0,-14" fill="{RED}"/></g>
<text x="{sx-14}" y="{sy+5}" text-anchor="end" font-family="Ruslan Display" font-size="16" fill="{INK}">Січ Запорозька</text>''')
    for nb in geo["neighbours"]:
        x, y = nb["pos"]
        s.append(f'<text x="{x}" y="{y}" text-anchor="middle" font-family="Ruslan Display" font-size="17" '
                 f'letter-spacing="3" fill="#5a4325" opacity=".75">{nb["name"].upper()}</text>')
    cx, cy = geo["compass"]
    s.append(f'''<g transform="translate({cx},{cy})" opacity=".85">
<circle r="34" fill="none" stroke="{INK}" stroke-width="1"/><circle r="27" fill="none" stroke="{INK}" stroke-width=".6"/>
<path d="M0,-46 L7,0 L0,46 L-7,0 Z" fill="{INK}"/><path d="M-46,0 L0,-7 L46,0 L0,7 Z" fill="{INK}"/>
<path d="M0,-46 L7,0 L0,0 Z" fill="#f1e4c6"/><path d="M46,0 L0,7 L0,0 Z" fill="#f1e4c6"/>
<path d="M-24,-24 L4,-4 L24,24 L-4,4 Z" fill="{RED}" opacity=".7"/>
<text y="-52" text-anchor="middle" font-family="Ruslan Display" font-size="15" fill="{INK}">Пн</text></g>''')
    svg = f'<svg width="{VW*SCALE}" height="{VH*SCALE}" viewBox="0 0 {VW} {VH}">{"".join(s)}</svg>'
    return page(svg + grain(VW * SCALE, VH * SCALE, 11, ".22"), VW * SCALE, VH * SCALE)


def map_rivers():
    """Прозорий шар над полками: річки, кордон держави, підпис Дніпра."""
    s = [f"<defs>{rough_filter()}</defs>",
         f'<path d="{path(geo["border"])}" fill="none" stroke="{INK}" stroke-width="1.8" filter="url(#rough)"/>']
    for rv in geo["rivers"]:
        w = 4.2 if rv.get("main") else 2.0
        d = smooth(rv["points"])
        s.append(f'<path d="{d}" fill="none" stroke="#3b2a18" stroke-width="{w+1.6}" stroke-linecap="round"/>')
        s.append(f'<path d="{d}" fill="none" stroke="#e6d6b2" stroke-width="{w}" stroke-linecap="round"/>')
        s.append(f'<path d="{d}" fill="none" stroke="#6b5a40" stroke-width="0.5" stroke-dasharray="2 3"/>')
    kx, ky = geo["cartouche"]
    s.append(f'''<g transform="translate({kx},{ky}) scale(.92)">
<path d="M-150,-42 Q-160,0 -150,42 L150,42 Q160,0 150,-42 Z" fill="#f4e8cc" stroke="{INK}" stroke-width="2"/>
<path d="M-142,-35 Q-150,0 -142,35 L142,35 Q150,0 142,-35 Z" fill="none" stroke="{INK}" stroke-width=".8"/>
<path d="M-150,-42 q-30,-10 -24,22 q10,-14 24,-6 M150,-42 q30,-10 24,22 q-10,-14 -24,-6 M-150,42 q-30,10 -24,-22 q10,14 24,6 M150,42 q30,10 24,-22 q-10,14 -24,6" fill="none" stroke="{INK}" stroke-width="1.6"/>
<text y="-6" text-anchor="middle" font-family="Ruslan Display" font-size="25" fill="{RED}" letter-spacing="2">ГЕТЬМАНЩИНА</text>
<text y="22" text-anchor="middle" font-family="Old Standard TT" font-style="italic" font-size="15" fill="{INK}">Землі Війська Запорозького</text></g>''')
    rx, ry = geo["rapids"]
    for i in range(6):
        y = ry - 30 + i * 11
        s.append(f'<path d="M{rx-7},{y} l3,-3 l3,3 l3,-3 l3,3" fill="none" stroke="{INK}" stroke-width="1"/>')
    s.append(f'<text x="{rx+12}" y="{ry-2}" font-family="Kurale" font-size="14" fill="{INK}" font-style="italic">Пороги</text>')
    lx, ly, rot = geo["dnipro_label"]
    s.append(f'<text font-family="Kurale" font-size="17" fill="#2c3e4c" transform="translate({lx},{ly}) rotate({rot})">Дніпро · Борисфен</text>')
    svg = f'<svg width="{VW*SCALE}" height="{VH*SCALE}" viewBox="0 0 {VW} {VH}">{"".join(s)}</svg>'
    return page(svg, VW * SCALE, VH * SCALE, transparent=True)


def parchment():
    w, h = 1280, 720
    body = (f'<div style="position:absolute;inset:0;background:radial-gradient(ellipse at 40% 40%,#efe0bd 0%,#e2cc9e 60%,#b99a66 100%)"></div>'
            + grain(w, h))
    return page(body, w, h)


def letter_paper():
    """Аркуш листа з нерівним краєм і згином. Розтягується як 9-patch (поля 40 пікс.)."""
    w, h = 700, 640
    css = ".l{position:absolute;inset:6px;background:radial-gradient(ellipse at 50% 45%,#f7ecd2 0%,#ecdcb6 70%,#d6bd8a 100%);" \
          "clip-path:polygon(0 1%,3% 0,30% .6%,60% 0,97% .8%,100% 0,99.4% 30%,100% 70%,99% 100%,70% 99.3%,35% 100%,2% 99.2%,0 100%,.6% 60%)}"
    body = f'<div class="l"></div><div style="position:absolute;left:6px;right:6px;top:6px;bottom:6px;clip-path:inherit">{grain(w-12, h-12, 5, ".25")}</div>'
    return page(body, w, h, transparent=True, extra_css=css)


def seal():
    """Воскова печатка у відтінках сірого: колір задає self_modulate у грі."""
    body = """<div style="position:absolute;left:8px;top:8px;width:112px;height:112px;border-radius:50%;
background:radial-gradient(circle at 38% 35%,#ffffff,#c8c8c8 55%,#7a7a7a);box-shadow:3px 4px 7px rgba(0,0,0,.45)"></div>
<div style="position:absolute;left:24px;top:24px;width:76px;height:76px;border-radius:50%;border:3px solid rgba(0,0,0,.28);
box-shadow:inset 2px 2px 3px rgba(0,0,0,.25),1px 1px 0 rgba(255,255,255,.5)"></div>
<svg width="128" height="128" style="position:absolute;left:0;top:0"><g transform="translate(62,62)" fill="rgba(0,0,0,.28)">
<path d="M0,-24 L5,-6 L22,-6 L8,4 L14,22 L0,11 L-14,22 L-8,4 L-22,-6 L-5,-6 Z"/></g></svg>"""
    return page(body, 128, 128, transparent=True)


def hatch(name, color, angle, spacing=6, width=1.2, alpha=150):
    """Плитка штрихування для полків (повторюється в map_view.gd)."""
    n = spacing * 5  # плитка кратна кроку: тайлиться без шва
    big = Image.new("RGBA", (n * 4, n * 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    c = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5)) + (alpha,)
    step = spacing * 4
    for k in range(-6, 7):
        off = k * step
        if angle > 0:
            d.line([(off, 0), (off + n * 4, n * 4)], fill=c, width=int(width * 4))
        else:
            d.line([(off + n * 4, 0), (off, n * 4)], fill=c, width=int(width * 4))
    big.resize((n, n), Image.LANCZOS).save(os.path.join(OUT, f"hatch_{name}.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    jobs = {"map_base": (map_base(), VW * SCALE, VH * SCALE, False),
            "map_rivers": (map_rivers(), VW * SCALE, VH * SCALE, True),
            "parchment": (parchment(), 1280, 720, False),
            "letter_paper": (letter_paper(), 700, 640, True),
            "seal": (seal(), 128, 128, True)}
    spec = []
    for name, (html, w, h, tr) in jobs.items():
        src = os.path.join(TMP, name + ".html")
        open(src, "w").write(html)
        spec.append({"src": src, "out": os.path.join(OUT, name + ".png"), "w": w, "h": h, "transparent": tr})
    json.dump(spec, open(os.path.join(TMP, "jobs.json"), "w"))
    subprocess.run(["node", os.path.join(os.path.dirname(__file__), "render.js"), os.path.join(TMP, "jobs.json")], check=True)
    for name in ("map_base", "parchment"):  # без прозорості: JPEG у кілька разів менший
        png = os.path.join(OUT, name + ".png")
        Image.open(png).convert("RGB").save(os.path.join(OUT, name + ".jpg"), quality=88)
        os.remove(png)
    hatch("right", "#7a2a1a", 1)
    hatch("left", "#2f4a5a", -1)
    hatch("rival", "#6b6255", 1, spacing=8, alpha=120)
    hatch("selected", "#8b1a10", 1, spacing=4, width=1.6, alpha=210)


if __name__ == "__main__":
    main()
