"""Готує кольорові барокові портрети персонажів з гравюр вільного доступу
(джерела — у CREDITS.md).

    python3 tools/art/portraits.py <тека з оригіналами> <ddcolor_paper_tiny.onnx> [<dreamshaper-8> <control_v11p_sd15_lineart> [<кеш>]]
    ONLY=somko,bohun ... — лише вибрані портрети.

Потрібні onnxruntime і scikit-image. Модель: huggingface.co/ipsilondev/ddcolor-onnx
(Apache 2.0). Кожен портрет: кадрування, очищення растру друку, колоризація
нейромережею DDColor, світлотінь і теплий лак, темне тло, позолочена барокова
рамка ui/art/portrait_frame.png. З моделями DreamShaper 8 і ControlNet lineart (torch, diffusers, controlnet_aux)
портрет перемальовує Stable Diffusion img2img олійним живописом, тримаючи контури гравюри; результати кешуються в теці <кеш> (≈2 хв на портрет на CPU).
Рамку малює tools/art/render_art.py.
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
CX, CY, RX, RY = 240, 314, 204, 266

A = "Історія України-Русі. 1912. "
# id → (файл, кадр (л, в, п, н) у частках, обличчя (x, y, r) у частках кадру[, параметри])
SOURCES = {
    "vyhovsky": (A + "Гетьман Іван Виговський.jpg", (0.08, 0.02, 0.92, 0.78), (0.42, 0.30, 0.16)),
    "yurii_khmelnytsky": (A + "Гетьман Юрий Зіновьєвич Хмельниченко.jpg", (0.06, 0.03, 0.94, 0.80), (0.50, 0.30, 0.15)),
    "somko": ("Yakym Somko (Portrait print).jpg", (0.04, 0.02, 0.96, 0.98), (0.50, 0.42, 0.26), {"presmooth": 6, "smooth": 0.2, "flesh": 0.85, "coat": (52, 28), "coat_mix": 0.95, "varnish": (0, 0), "chroma": 1.4, "backdrop": 0.9}),
    "teteria": (A + "Гетьман Павло Тетеря.jpg", (0.04, 0.02, 0.90, 0.78), (0.45, 0.30, 0.15)),
    "briukhovetsky": (A + "Гетьман Іван Мартинович Бруховецький.jpg", (0.06, 0.02, 0.94, 0.78), (0.50, 0.27, 0.15)),
    "doroshenko": (A + "Гетьман Петро Дорошенко.jpg", (0.10, 0.02, 0.90, 0.70), (0.56, 0.36, 0.17)),
    "mnohohrishny": (A + "Гетьман Демьян Многогрішний.jpg", (0.06, 0.04, 0.90, 0.74), (0.45, 0.36, 0.16)),
    "samoilovych": (A + "Гетьман Іван Самойлович.jpg", (0.16, 0.06, 0.84, 0.94), (0.48, 0.30, 0.16)),
    "bohun": (A + "Полковник Богун.jpg", (0.12, 0.08, 0.88, 0.88), (0.50, 0.42, 0.18)),
    "sirko": ("Sirko by Repin.jpg", (0.40, 0.00, 0.92, 0.78), (0.50, 0.45, 0.20), {"keep_colour": True, "strength": 0.55, "control": 0.7}),
}


# Колір тла й лаку.
BACKDROP = "#24170d"


def rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255.0


def soft_ellipse(w, h, cx, cy, rx, ry, power=2.0) -> np.ndarray:
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    return np.clip(1 - d, 0, 1) ** (1 / power)


def cover(img: Image.Image, w: int, h: int, focus_y: float):
    k = max(w / img.width, h / img.height)
    img = img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)
    x = (img.width - w) // 2
    y = int(np.clip(focus_y * img.height - h * 0.42, 0, img.height - h))
    return img.crop((x, y, x + w, y + h)), x, y, img.size


class Colorizer:
    """DDColor (Apache 2.0, ONNX, huggingface.co/ipsilondev/ddcolor-onnx): передбачає
    кольорові канали a, b для чорно-білого зображення."""

    def __init__(self, model_path: str):
        import onnxruntime as ort
        self.sess = ort.InferenceSession(model_path, providers=["CPUExecutionProvider"])

    def ab(self, L: np.ndarray) -> np.ndarray:
        from skimage import color
        h, w = L.shape
        Ls = np.asarray(Image.fromarray(L.astype(np.float32)).resize((512, 512), Image.BICUBIC))[..., None]
        z = np.zeros_like(Ls)
        grey = color.lab2rgb(np.concatenate([Ls, z, z], -1)).astype(np.float32)
        ab = self.sess.run(None, {"input": grey.transpose(2, 0, 1)[None]})[0][0]
        return np.stack([np.asarray(Image.fromarray(c).resize((w, h), Image.BILINEAR)) for c in ab], -1)


def denoise(L: np.ndarray, weight: float = 0.06) -> np.ndarray:
    """Прибирає растр і штрихування друку, лишаючи форму — ближче до мазка фарби."""
    from skimage.restoration import denoise_tv_chambolle
    x = np.asarray(Image.fromarray((L * 2.55).astype(np.uint8)).filter(ImageFilter.MedianFilter(3)), np.float32) / 255
    x = denoise_tv_chambolle(x, weight=weight)
    return np.clip(x, 0, 1) * 100


def paint(src: str, crop, face, opts, colorizer: Colorizer) -> Image.Image:
    from skimage import color
    img = Image.open(src).convert("RGB")
    if not opts.get("keep_colour"):
        # Модель бачить увесь аркуш: так кольори стабільніші, ніж на вирізці.
        full = color.rgb2lab(np.asarray(img, np.float32) / 255)
        Lm = full[..., 0]
        if opts.get("presmooth"):  # лінійна гравюра: модель краще бачить форму без штрихів
            from scipy.ndimage import gaussian_filter
            Lm = gaussian_filter(Lm, opts["presmooth"])
        full[..., 1:] = colorizer.ab(Lm)
        img = Image.fromarray((np.clip(color.lab2rgb(full), 0, 1) * 255).astype(np.uint8))
    l, t, r, b = crop
    img = img.crop((round(l * img.width), round(t * img.height), round(r * img.width), round(b * img.height)))
    fw, fh = RX * 2 + 8, RY * 2 + 8
    img, ox, oy, (rw, rh) = cover(img, fw, fh, face[1])
    lab = color.rgb2lab(np.asarray(img, np.float32) / 255)
    L = lab[..., 0]
    # Розтягуємо тони (старі відбитки бліді).
    lo, hi = np.percentile(L, 1), np.percentile(L, 99.5)
    L = np.clip((L - lo) / max(hi - lo, 1) * 100, 0, 100)
    L = denoise(L, opts.get("smooth", 0.06))
    # Колір м'якший за яскравість: розмиваємо, щоб не було плям.
    from scipy.ndimage import gaussian_filter
    ab = np.stack([gaussian_filter(lab[..., i + 1], 3) for i in range(2)], -1)
    ab = ab * opts.get("chroma", 1.2)
    fx, fy, fr = face[0] * rw - ox, face[1] * rh - oy, face[2] * rw
    # Підказки кольору для гравюр, де модель бачить лише штрихи: обличчя й жупан.
    if opts.get("flesh"):
        m = soft_ellipse(fw, fh, fx, fy, fr * 0.95, fr * 1.3, 1.6) * opts["flesh"]
        ab = ab * (1 - m[..., None]) + np.array([22.0, 32.0], np.float32) * m[..., None]
    if opts.get("coat"):
        yy = np.mgrid[0:fh, 0:fw][0].astype(np.float32)
        m = np.clip((yy - (fy + fr * 1.35)) / (fr * 0.8), 0, 1) * opts.get("coat_mix", 0.9)
        ab = ab * (1 - m[..., None]) + np.array(opts["coat"], np.float32) * m[..., None]
        L = L * (1 - 0.25 * m)  # густа фарба темніша за папір
    # Світло з лівого верху, тінь до країв — як у кабінетному портреті.
    light = soft_ellipse(fw, fh, fx - fr * 0.4, fy - fr * 0.2, fw * 0.75, fh * 0.75, 1.2)
    L = L * (0.55 + 0.5 * light)
    # М'яка S-крива.
    x = L / 100
    L = 100 * (x * x * (3 - 2 * x) * 0.55 + x * 0.45)
    # Лак: теплий зсув.
    ab = ab + np.array(opts.get("varnish", (3.0, 9.0)), np.float32)
    out = color.lab2rgb(np.concatenate([L[..., None], ab], -1)).astype(np.float32)
    # Темне тло до країв вікна.
    edge = 1 - soft_ellipse(fw, fh, fx, fy + fr * 0.9, fw * 0.6, fh * 0.62, 0.8)
    m = (edge * opts.get("backdrop", 0.8))[..., None]
    out = out * (1 - m) + rgb(BACKDROP) * m
    # Фактура полотна.
    rng = np.random.default_rng(7)
    yy, xx = np.mgrid[0:fh, 0:fw]
    weave = np.sin(xx * 1.9) * np.sin(yy * 1.9) * 0.012 + rng.normal(0, 0.008, (fh, fw))
    out = np.clip(out + weave[..., None], 0, 1)
    return Image.fromarray((out * 255).astype(np.uint8), "RGB")


# Перемальовування олійним бароковим портретом: Stable Diffusion img2img
# (DreamShaper 8, huggingface.co/Lykon/dreamshaper-8, CreativeML OpenRAIL-M).
PROMPT = ("traditional Ukrainian oil portrait of {desc}, 17th century hetman, clean saturated colors, "
          "smooth simple shading, plain dark background")
NEG = ("photo, photorealistic, modern, cartoon, anime, blurry, deformed face, bad anatomy, extra fingers, text, "
       "watermark, signature, frame, border, lowres, grainy, muddy colors, sepia, curtain, engraving lines, halftone, "
       "computer, screen, military uniform, epaulettes, shoulder boards, earrings, jewelry, braids, medals")
DESC = {
    "vyhovsky": "a Cossack hetman in a brown fur hat, long black moustache, clean-shaven chin, holding a golden hetman's mace bulava",
    "yurii_khmelnytsky": "a young Cossack hetman in a dark fur cap, thin moustache, dark cloak with a cross-shaped clasp",
    "somko": "a Cossack hetman with short curly dark hair, curly hairstyle, thick moustache, clean-shaven chin, fur collar and cloak with round clasps",
    "teteria": "a Cossack hetman with dark hair, long moustache, draped cloak over the shoulder, holding a golden mace",
    "briukhovetsky": "a Cossack hetman in a fur cap, black moustache, dark cloak, holding a staff",
    "doroshenko": "a Cossack hetman with a full brown beard, fur hat with white feather plume, holding a golden mace",
    "mnohohrishny": "a Cossack hetman in profile with short dark beard and moustache, short dark hair, hand on chest, simple Cossack zupan and draped cloak",
    "samoilovych": "a stout bald Cossack hetman with a round face, small moustache, heavy cloak with a bow, holding a staff",
    "bohun": "a Cossack colonel in a tall fur hat, long moustache, thick fur coat with ornate buttons",
    "sirko": "an old Zaporozhian Cossack otaman with grey hair, long grey moustache, dark fur cap, red zupan",
}
STRENGTH, STEPS, SEED = 0.65, 28, 1657
# Підказки кольору одягу (a, b у CIE Lab) — за зразком, який дав Сергій: чисті насичені кольори.
COATS = {"vyhovsky": (58, 40), "yurii_khmelnytsky": (12, -34), "somko": (52, 28), "teteria": (-28, 16),
         "briukhovetsky": (10, -30), "doroshenko": (54, 34), "mnohohrishny": (-22, 12), "samoilovych": (52, 36),
         "bohun": (-24, 18)}


class Painter:
    """Stable Diffusion img2img + ControlNet lineart: контури беруться з гравюри,
    тож модель перемальовує фактуру й колір, але не вигадує нових деталей."""

    def __init__(self, model_dir: str, controlnet_dir: str):
        import torch
        from diffusers import StableDiffusionControlNetImg2ImgPipeline, ControlNetModel, DPMSolverMultistepScheduler
        from controlnet_aux import LineartDetector
        torch.set_num_threads(os.cpu_count())
        self.torch = torch
        cn = ControlNetModel.from_pretrained(controlnet_dir, variant="fp16", torch_dtype=torch.float32)
        self.pipe = StableDiffusionControlNetImg2ImgPipeline.from_pretrained(
            model_dir, controlnet=cn, variant="fp16", torch_dtype=torch.float32,
            safety_checker=None, requires_safety_checker=False)
        self.pipe.scheduler = DPMSolverMultistepScheduler.from_config(
            self.pipe.scheduler.config, algorithm_type="dpmsolver++", use_karras_sigmas=True)
        self.lineart = LineartDetector.from_pretrained("lllyasviel/Annotators")

    def __call__(self, cid: str, init: Image.Image, opts) -> Image.Image:
        size = init.size
        init = init.resize((512, 672), Image.LANCZOS)
        ctrl = self.lineart(init, detect_resolution=672, image_resolution=672).resize((512, 672))
        g = self.torch.Generator().manual_seed(opts.get("seed", SEED))
        img = self.pipe(PROMPT.format(desc=DESC[cid]), image=init, control_image=ctrl,
                        strength=opts.get("strength", STRENGTH), controlnet_conditioning_scale=opts.get("control", 0.9),
                        num_inference_steps=STEPS, guidance_scale=6.5, negative_prompt=NEG, generator=g).images[0]
        return img.resize(size, Image.LANCZOS)


def make(cid: str, src: str, crop, face, opts, frame: Image.Image, colorizer, painter=None, cache=None) -> Image.Image:
    canvas = Image.new("RGBA", (W, H), (28, 18, 10, 255))
    cached = os.path.join(cache, cid + ".png") if cache else None
    if cached and os.path.exists(cached):
        pic = Image.open(cached).convert("RGB").resize((RX * 2 + 8, RY * 2 + 8), Image.LANCZOS)
    else:
        if painter:  # однакова підготовка для всіх портретів
            base = dict(coat_mix=0.95, varnish=(0, 0), chroma=1.4, backdrop=0.9)
            if cid in COATS:
                base["coat"] = COATS[cid]
            opts = dict(base, **opts)
        pic = paint(src, crop, face, opts, colorizer)
        if painter:
            pic = painter(cid, pic, opts)
            if cached:
                pic.save(cached)
    canvas.paste(pic.convert("RGBA"), (CX - RX - 4, CY - RY - 4))
    canvas.alpha_composite(frame)
    return canvas.convert("RGB")


def main():
    raw, model = sys.argv[1], sys.argv[2]
    sd = sys.argv[3] if len(sys.argv) > 3 else None
    cn = sys.argv[4] if len(sys.argv) > 4 else None
    cache = sys.argv[5] if len(sys.argv) > 5 else None
    colorizer = Colorizer(model)
    painter = Painter(sd, cn) if sd else None
    if cache:
        os.makedirs(cache, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    frame = Image.open(FRAME).convert("RGBA").resize((W, H), Image.LANCZOS)
    only = os.environ.get("ONLY", "").split(",") if os.environ.get("ONLY") else None
    for cid, (name, crop, face, *rest) in SOURCES.items():
        if only and cid not in only:
            continue
        src = os.path.join(raw, name)
        if not os.path.exists(src):
            print("немає:", name)
            continue
        make(cid, src, crop, face, rest[0] if rest else {}, frame, colorizer, painter, cache).save(
            os.path.join(OUT, cid + ".jpg"), quality=90)
        print("готово:", cid, flush=True)


if __name__ == "__main__":
    main()
