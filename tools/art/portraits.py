"""Готує портрети персонажів з гравюр вільного доступу (джерела — у CREDITS.md).

    python3 tools/art/portraits.py <тека з оригіналами>

Кожен портрет: кадрування, сепія, овальна рамка на пергаменті, 360x480 JPEG
у ui/art/portraits/<id>.jpg.
"""
import os, sys
from PIL import Image, ImageOps, ImageDraw, ImageFilter, ImageChops

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "ui", "art", "portraits")
W, H = 360, 480

# id персонажа → (файл з Вікісховища, кадр (ліво, верх, право, низ) у частках зображення)
SOURCES = {
    "vyhovsky": ("Історія України-Русі. 1912. Гетьман Іван Виговський.jpg", (0.02, 0.02, 0.98, 0.98)),
    "yurii_khmelnytsky": ("Історія України-Русі. 1912. Гетьман Юрий Зіновьєвич Хмельниченко.jpg", (0.02, 0.02, 0.98, 0.98)),
    "somko": ("Yakym Somko (Portrait print).jpg", (0.02, 0.02, 0.98, 0.98)),
    "teteria": ("Історія України-Русі. 1912. Гетьман Павло Тетеря.jpg", (0.02, 0.02, 0.98, 0.98)),
    "briukhovetsky": ("Історія України-Русі. 1912. Гетьман Іван Мартинович Бруховецький.jpg", (0.02, 0.02, 0.98, 0.98)),
    "doroshenko": ("Історія України-Русі. 1912. Гетьман Петро Дорошенко.jpg", (0.02, 0.02, 0.98, 0.98)),
    "mnohohrishny": ("Історія України-Русі. 1912. Гетьман Демьян Многогрішний.jpg", (0.02, 0.02, 0.98, 0.98)),
    "samoilovych": ("Історія України-Русі. 1912. Гетьман Іван Самойлович.jpg", (0.14, 0.04, 0.86, 0.96)),
    "bohun": ("Історія України-Русі. 1912. Полковник Богун.jpg", (0.1, 0.08, 0.9, 0.9)),
    "sirko": ("Sirko by Repin.jpg", (0.4, 0.0, 0.92, 0.78)),
}

PAPER = (241, 228, 198)
INK = (59, 36, 16)


def sepia(img: Image.Image) -> Image.Image:
    g = ImageOps.autocontrast(ImageOps.grayscale(img), cutoff=1)
    # Темне — чорнило, світле — папір.
    return ImageOps.colorize(g, black=INK, white=PAPER, mid=(150, 118, 80))


def cover(img: Image.Image, w: int, h: int) -> Image.Image:
    k = max(w / img.width, h / img.height)
    img = img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)
    x, y = (img.width - w) // 2, (img.height - h) // 2
    return img.crop((x, y, x + w, y + h))


def make(src: str, crop) -> Image.Image:
    img = Image.open(src).convert("RGB")
    l, t, r, b = crop
    img = img.crop((round(l * img.width), round(t * img.height), round(r * img.width), round(b * img.height)))
    pad = 26
    face = cover(sepia(img), W - pad * 2, H - pad * 2)
    canvas = Image.new("RGB", (W, H), PAPER)
    # Овальна маска з м'яким краєм.
    mask = Image.new("L", face.size, 0)
    ImageDraw.Draw(mask).ellipse((4, 4, face.width - 4, face.height - 4), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(5))
    canvas.paste(face, (pad, pad), mask)
    d = ImageDraw.Draw(canvas)
    d.ellipse((pad, pad, W - pad, H - pad), outline=INK, width=3)
    d.ellipse((pad - 9, pad - 9, W - pad + 9, H - pad + 9), outline=INK, width=1)
    d.rectangle((3, 3, W - 4, H - 4), outline=INK, width=2)
    return canvas


def main():
    raw = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    for cid, (name, crop) in SOURCES.items():
        src = os.path.join(raw, name)
        if not os.path.exists(src):
            print("немає:", name)
            continue
        make(src, crop).save(os.path.join(OUT, cid + ".jpg"), quality=88)
        print("готово:", cid)


if __name__ == "__main__":
    main()
