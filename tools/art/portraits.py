"""Готує кольорові барокові портрети персонажів з гравюр вільного доступу
(джерела — у CREDITS.md).

    python3 tools/art/portraits.py <тека з оригіналами>

Кожен портрет: кадрування, «ручне розфарбування» гравюри (теплий олійний тон,
тілесний колір обличчя, колір жупана, темне тло з лаком), позолочена барокова
рамка ui/art/portrait_frame.png (її малює tools/art/render_art.py).
Результат — 480x640 JPEG у ui/art/portraits/<id>.jpg.
"""
import os, sys
import numpy as np
from PIL import Image, ImageOps, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "ui", "art", "portraits")
FRAME = os.path.join(ROOT, "ui", "art", "portrait_frame.png")
W, H = 480, 640
# Овальне вікно рамки (як у render_art.portrait_frame).
CX, CY, RX, RY = 240, 300, 178, 232

A = "Історія України-Русі. 1912. "
# id → (файл, кадр (л, в, п, н) у частках, обличчя (x, y, r) у частках кадру, колір жупана)
SOURCES = {
    "vyhovsky": (A + "Гетьман Іван Виговський.jpg", (0.08, 0.02, 0.92, 0.78), (0.42, 0.30, 0.16), "#8e1c16"),
    "yurii_khmelnytsky": (A + "Гетьман Юрий Зіновьєвич Хмельниченко.jpg", (0.06, 0.03, 0.94, 0.80), (0.50, 0.30, 0.15), "#2f4f7a"),
    "somko": ("Yakym Somko (Portrait print).jpg", (0.04, 0.02, 0.96, 0.98), (0.50, 0.42, 0.26), "#7a1c22"),
    "teteria": (A + "Гетьман Павло Тетеря.jpg", (0.04, 0.02, 0.90, 0.78), (0.45, 0.30, 0.15), "#3d5a3a"),
    "briukhovetsky": (A + "Гетьман Іван Мартинович Бруховецький.jpg", (0.06, 0.02, 0.94, 0.78), (0.50, 0.27, 0.15), "#8a3a12"),
    "doroshenko": (A + "Гетьман Петро Дорошенко.jpg", (0.10, 0.02, 0.90, 0.70), (0.56, 0.36, 0.17), "#8e1c16"),
    "mnohohrishny": (A + "Гетьман Демьян Многогрішний.jpg", (0.06, 0.04, 0.90, 0.74), (0.45, 0.36, 0.16), "#5a2a6a"),
    "samoilovych": (A + "Гетьман Іван Самойлович.jpg", (0.16, 0.06, 0.84, 0.94), (0.48, 0.30, 0.16), "#2f4f7a"),
    "bohun": (A + "Полковник Богун.jpg", (0.12, 0.08, 0.88, 0.88), (0.50, 0.42, 0.18), "#3d5a3a"),
    "sirko": ("Sirko by Repin.jpg", (0.40, 0.00, 0.92, 0.78), (0.50, 0.45, 0.20), "#8e1c16", 1.5),
}

# Карта тонів: від тіні (умбра) до світла (слонова кістка).
STOPS = [(0.0, "#140a05"), (0.22, "#3a1d0e"), (0.45, "#7a4a26"), (0.65, "#b88456"), (0.82, "#dcb88a"), (1.0, "#f3e2bd")]
FLESH = "#e09a64"
BACKDROP = "#2c2214"


def rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255.0


def gradient_map(l: np.ndarray) -> np.ndarray:
    xs = [s[0] for s in STOPS]
    cols = np.stack([rgb(s[1]) for s in STOPS])
    return np.stack([np.interp(l, xs, cols[:, i]) for i in range(3)], axis=-1)


def lum(c: np.ndarray) -> np.ndarray:
    return c[..., 0] * 0.3 + c[..., 1] * 0.59 + c[..., 2] * 0.11


def colour_blend(base: np.ndarray, colour: np.ndarray, mask: np.ndarray, depth: float = 1.0) -> np.ndarray:
    """Режим «колір»: відтінок з colour, яскравість з base (depth < 1 — густіша фарба)."""
    lb = lum(base)[..., None] ** (1 / depth) * depth
    target = colour * (lb / max(float(lum(colour)), 1e-3))
    target = np.clip(target, 0, 1)
    m = mask[..., None]
    return base * (1 - m) + target * m


def soft_ellipse(w, h, cx, cy, rx, ry, power=2.0) -> np.ndarray:
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    return np.clip(1 - d, 0, 1) ** (1 / power)


def cover(img: Image.Image, w: int, h: int, focus_y: float) -> Image.Image:
    k = max(w / img.width, h / img.height)
    img = img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)
    x = (img.width - w) // 2
    y = int(np.clip(focus_y * img.height - h * 0.42, 0, img.height - h))
    return img.crop((x, y, x + w, y + h)), x, y, img.size


def colorize(src: str, crop, face, coat, exposure: float = 1.0) -> Image.Image:
    img = Image.open(src).convert("L")
    l, t, r, b = crop
    img = img.crop((round(l * img.width), round(t * img.height), round(r * img.width), round(b * img.height)))
    fw, fh = RX * 2 + 8, RY * 2 + 8
    img, ox, oy, (rw, rh) = cover(img, fw, fh, face[1])
    # Згладжуємо штрихування гравюри — ближче до мазка олійної фарби.
    img = ImageOps.autocontrast(img, cutoff=1)
    soft = img.filter(ImageFilter.GaussianBlur(1.6))
    img = Image.blend(img.filter(ImageFilter.MedianFilter(3)), soft, 0.55)
    g = np.asarray(img, dtype=np.float32) / 255.0
    # Трохи стискаємо світла, щоб папір не світився білим.
    g = np.clip(g * 0.92 + 0.02, 0, 1) ** (1.08 / exposure)
    base = gradient_map(g)

    # Координати обличчя у вікні.
    fx = face[0] * rw - ox
    fy = face[1] * rh - oy
    fr = face[2] * rw
    # Обличчя: тілесний відтінок на середніх і світлих тонах.
    fmask = soft_ellipse(fw, fh, fx, fy, fr * 0.95, fr * 1.25, 1.6)
    mids = np.clip((g - 0.15) / 0.3, 0, 1)
    base = colour_blend(base, rgb(FLESH), fmask * mids * 0.95, 0.92)
    # Рум'янець.
    blush = soft_ellipse(fw, fh, fx, fy + fr * 0.35, fr * 0.8, fr * 0.45, 1.2)
    base = colour_blend(base, rgb("#c0614a"), blush * mids * 0.35)
    # Жупан нижче обличчя.
    yy = np.mgrid[0:fh, 0:fw][0].astype(np.float32)
    below = np.clip((yy - (fy + fr * 1.45)) / (fr * 0.9), 0, 1)
    body = soft_ellipse(fw, fh, fx, fh * 1.05, fw * 0.62, fh * 0.62, 1.5)
    base = colour_blend(base, rgb(coat), below * body * 0.95, 0.72)
    # Темне тло до країв вікна.
    edge = 1 - soft_ellipse(fw, fh, fw / 2, fh * 0.55, fw * 0.62, fh * 0.6, 0.9)
    bg = rgb(BACKDROP)
    base = base * (1 - edge[..., None] * 0.75) + bg * edge[..., None] * 0.75
    # Світло зверху-ліворуч, як у кабінетному портреті.
    light = soft_ellipse(fw, fh, fx - fr * 0.6, fy - fr * 0.8, fw * 0.8, fh * 0.7, 1.0)
    base = base * (0.78 + 0.3 * light[..., None])
    # Насиченість, як у олійній фарбі.
    lb = lum(base)[..., None]
    base = np.clip(lb + (base - lb) * 1.35, 0, 1)
    # Лак: пожовклий і теплий.
    base = base * np.array([1.0, 0.95, 0.84], dtype=np.float32)
    # Фактура полотна.
    rng = np.random.default_rng(7)
    yy, xx = np.mgrid[0:fh, 0:fw]
    weave = (np.sin(xx * 1.9) * np.sin(yy * 1.9)) * 0.018 + rng.normal(0, 0.012, (fh, fw))
    base = np.clip(base + weave[..., None], 0, 1)
    return Image.fromarray((base * 255).astype(np.uint8), "RGB")


def make(src: str, crop, face, coat, frame: Image.Image, exposure: float = 1.0) -> Image.Image:
    canvas = Image.new("RGBA", (W, H), (28, 18, 10, 255))
    pic = colorize(src, crop, face, coat, exposure).convert("RGBA")
    canvas.paste(pic, (CX - RX - 4, CY - RY - 4))
    canvas.alpha_composite(frame)
    return canvas.convert("RGB")


def main():
    raw = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    frame = Image.open(FRAME).convert("RGBA").resize((W, H), Image.LANCZOS)
    for cid, (name, crop, face, coat, *rest) in SOURCES.items():
        src = os.path.join(raw, name)
        if not os.path.exists(src):
            print("немає:", name)
            continue
        make(src, crop, face, coat, frame, *rest).save(os.path.join(OUT, cid + ".jpg"), quality=90)
        print("готово:", cid)


if __name__ == "__main__":
    main()
