"""Барокові 9-patch текстури для кнопок і карток: ui/art/kit/*.png.

    python3 tools/art/ui_kit.py

Малюємо в 4 рази більшому розмірі й зменшуємо — так краї гладкі.
Поля 9-patch (texture_margin) — 16 px; тінь 3 px знизу (expand_margin_bottom у темі).
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "ui" / "art" / "kit"
S = 4  # надвибірка
W, H = 96, 60  # розмір текстури


def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def grad_fill(img, box, top, bottom, radius):
    x0, y0, x1, y1 = box
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius, fill=255)
    g = Image.new("RGBA", img.size)
    d = ImageDraw.Draw(g)
    for y in range(y0, y1 + 1):
        t = (y - y0) / max(1, y1 - y0)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(4))
        d.line([(x0, y), (x1, y)], fill=c)
    img.paste(g, (0, 0), mask)


def diamond(d, cx, cy, r, fill):
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=fill)


def cartouche(name, top, bottom, edge, line, ornament=True, shadow=True, dashed=False, line_w=1.6):
    img = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = 7 * S
    body = (1 * S, 1 * S, (W - 1) * S, (H - 4) * S)
    if shadow:
        d.rounded_rectangle((body[0] + S, body[1] + 3 * S, body[2] + S, body[3] + 3 * S), r, fill=(40, 20, 8, 90))
    grad_fill(img, body, top, bottom, r)
    d = ImageDraw.Draw(img)
    if dashed:
        x0, y0, x1, y1 = body
        dash, gap = 7 * S, 5 * S
        w = int(1.5 * S)
        for x in range(x0 + r, x1 - r, dash + gap):
            d.line([(x, y0), (min(x + dash, x1 - r), y0)], fill=edge, width=w)
            d.line([(x, y1), (min(x + dash, x1 - r), y1)], fill=edge, width=w)
        for y in range(y0 + r, y1 - r, dash + gap):
            d.line([(x0, y), (x0, min(y + dash, y1 - r))], fill=edge, width=w)
            d.line([(x1, y), (x1, min(y + dash, y1 - r))], fill=edge, width=w)
        for cx, cy, a0 in [(x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90)]:
            d.arc((cx - r, cy - r, cx + r, cy + r), a0, a0 + 90, fill=edge, width=w)
    else:
        d.rounded_rectangle(body, r, outline=edge, width=int(2 * S))
    if line is not None:
        ins = 5 * S
        d.rounded_rectangle((body[0] + ins, body[1] + ins, body[2] - ins, body[3] - ins), 4 * S, outline=line, width=int(line_w * S))
    if ornament and line is not None:
        k = 5 * S
        for cx, cy in [(body[0] + k, body[1] + k), (body[2] - k, body[1] + k), (body[0] + k, body[3] - k), (body[2] - k, body[3] - k)]:
            diamond(d, cx, cy, int(3.2 * S), line)
    img = img.resize((W, H), Image.LANCZOS)
    OUT.mkdir(parents=True, exist_ok=True)
    img.save(OUT / f"{name}.png")


def main():
    gold = hexc("#c9a040")
    gold_hi = hexc("#e8c46b")
    # Звичайна дія — кіновар зі золотою рамкою.
    cartouche("btn_normal", hexc("#a32a17"), hexc("#7c160c"), hexc("#3a0a05"), gold)
    cartouche("btn_hover", hexc("#b8341f"), hexc("#8b1a10"), gold_hi, gold_hi)
    cartouche("btn_pressed", hexc("#6a120a"), hexc("#5c0f08"), hexc("#3a0a05"), hexc("#a8862f"), shadow=False)
    # Недоступна — блідий пергамент, пунктир, без позолоти.
    cartouche("btn_disabled", hexc("#e9dcbd", 120), hexc("#ddcca6", 120), hexc("#a8987a"), None, ornament=False, shadow=False)
    # Обрана (у групі) — світлий пергамент із кіноварною рамкою.
    cartouche("btn_selected", hexc("#b8341f"), hexc("#8b1a10"), gold_hi, gold_hi, line_w=3.2)
    # Сургучна кнопка сезону — темний віск, подвійна позолота.
    cartouche("seal_normal", hexc("#7a160c"), hexc("#4a0b05"), gold, gold_hi, line_w=2.0)
    cartouche("seal_hover", hexc("#962012"), hexc("#5c0f08"), gold_hi, gold_hi, line_w=2.4)
    cartouche("seal_pressed", hexc("#4a0b05"), hexc("#3a0805"), gold, gold, shadow=False)
    cartouche("seal_disabled", hexc("#7a6248"), hexc("#5e4a36"), hexc("#a8906a"), hexc("#a8906a"), ornament=False, shadow=False)
    # Варіант відповіді в листі — пергаментна картка.
    cartouche("answer_normal", hexc("#fbf3df", 200), hexc("#f0e2c0", 200), hexc("#6a4a28"), hexc("#b89a5a"), line_w=1.2)
    cartouche("answer_pressed", hexc("#e6d3a8"), hexc("#d8c194"), hexc("#6a4a28"), hexc("#8b1a10"), line_w=1.4, shadow=False)
    # Картка над картою (полк, шухляда) — щільний пергамент.
    cartouche("card", hexc("#f7ecd2"), hexc("#ecdcb6"), hexc("#5a3a1a"), hexc("#b89a5a"), line_w=1.2)
    cartouche("answer_hover", hexc("#a32a17"), hexc("#7c160c"), gold_hi, gold_hi, line_w=1.2)


def toggle(name, on):
    w, h = 64, 36
    img = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((2 * S, 6 * S, (w - 2) * S, (h - 6) * S), 12 * S,
                        fill=hexc("#8b1a10") if on else hexc("#b8a888"), outline=hexc("#3a240f"), width=2 * S)
    cx = (w - 18) * S if on else 18 * S
    d.ellipse((cx - 15 * S, 3 * S, cx + 15 * S, 33 * S), fill=hexc("#f4e8cc") if on else hexc("#efe4cc"), outline=hexc("#3a240f"), width=2 * S)
    if on:
        diamond(d, cx, 18 * S, 6 * S, hexc("#c9a040"))
    img.resize((w, h), Image.LANCZOS).save(OUT / f"{name}.png")


def grabber(name, hi):
    r = 40
    img = Image.new("RGBA", (r * S, r * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((3 * S, 3 * S, (r - 3) * S, (r - 3) * S), fill=hexc("#9a1c10" if hi else "#7a140b"), outline=hexc("#3a0805"), width=2 * S)
    d.ellipse((12 * S, 12 * S, (r - 12) * S, (r - 12) * S), outline=hexc("#e8c46b" if hi else "#c9a040"), width=2 * S)
    img.resize((r, r), Image.LANCZOS).save(OUT / f"{name}.png")


def tab_disc(name, on):
    """Вкладка-печатка: кругла сургучна печатка з позолоченим обідком."""
    r = 72
    img = Image.new("RGBA", (r * S, r * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((4 * S, 6 * S, (r - 2) * S, r * S), fill=(30, 15, 5, 110))  # тінь
    fill = hexc("#a32a17") if on else hexc("#4a2c14")
    d.ellipse((2 * S, 2 * S, (r - 4) * S, (r - 4) * S), fill=fill, outline=hexc("#2a1606"), width=2 * S)
    rim = hexc("#e8c46b") if on else hexc("#a8863f")
    d.ellipse((6 * S, 6 * S, (r - 8) * S, (r - 8) * S), outline=rim, width=int((3.2 if on else 1.6) * S))
    # Зубчики, як на краю воскової печатки.
    import math
    c = (r - 2) * S / 2
    for i in range(24):
        a = i / 24 * math.tau
        x, y = c + math.cos(a) * (c - 5.5 * S), c + math.sin(a) * (c - 5.5 * S)
        d.ellipse((x - S, y - S, x + S, y + S), fill=rim)
    img.resize((r, r), Image.LANCZOS).save(OUT / f"{name}.png")


def extras():
    tab_disc("tab_disc", False)
    tab_disc("tab_disc_on", True)
    toggle("toggle_on", True)
    toggle("toggle_off", False)
    grabber("grabber", False)
    grabber("grabber_hi", True)


if __name__ == "__main__":
    extras()
    main()
