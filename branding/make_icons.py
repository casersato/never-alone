#!/usr/bin/env python3
"""Генерация эмблемы NEVER ALONE и иконок Android (лаунчер + иконка уведомлений).

Запуск: python3 branding/make_icons.py
Результат:
  assets/images/emblem.png                    — эмблема для приложения (1024px)
  branding/android/res/...                    — иконки, копируются в android/app/src/main/res при сборке
  web/icons/..., web/favicon.png              — иконки веб-версии (iPhone, браузер)
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_DIR = "/usr/share/fonts/truetype/google-fonts/ofl"
MONTSERRAT = os.path.join(FONT_DIR, "montserrat", "Montserrat[wght].ttf")

BG = (5, 7, 13, 255)
SILVER_TOP = (244, 247, 251)
SILVER_BOTTOM = (120, 132, 150)
NAVY_TOP = (22, 44, 86)
NAVY_BOTTOM = (6, 11, 24)
PURPLE = (139, 92, 246)
ICE = (236, 244, 255)


def font(size, weight="Black"):
    f = ImageFont.truetype(MONTSERRAT, size)
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def vgradient(size, top, bottom):
    w, h = size
    grad = Image.new("RGBA", (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        grad.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return grad.resize((w, h))


def shield_points(cx, cy, w, h):
    """Щит: прямой верх с выемкой, сужается к острию."""
    top = cy - h * 0.5
    pts = []
    # верхняя кромка с небольшим «зубцом» по центру
    pts += [(cx - w * 0.5, top + h * 0.06), (cx - w * 0.17, top + h * 0.06), (cx, top), (cx + w * 0.17, top + h * 0.06),
            (cx + w * 0.5, top + h * 0.06)]
    # правый бок → остриё → левый бок (кривая)
    steps = 40
    for i in range(1, steps + 1):
        t = i / steps
        x = cx + w * 0.5 * (1 - t ** 1.8)
        y = top + h * 0.06 + (h * 0.94) * t
        pts.append((x, y))
    for i in range(steps - 1, 0, -1):
        t = i / steps
        x = cx - w * 0.5 * (1 - t ** 1.8)
        y = top + h * 0.06 + (h * 0.94) * t
        pts.append((x, y))
    return pts


def paste_masked(base, fill_img, mask):
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    layer.paste(fill_img, (0, 0), mask)
    return Image.alpha_composite(base, layer)


def glow(base, mask, color, radius):
    g = Image.new("RGBA", base.size, color + (0,))
    blurred = mask.filter(ImageFilter.GaussianBlur(radius))
    g.putalpha(blurred)
    return Image.alpha_composite(base, g)


def star4(draw, cx, cy, r, color):
    pts = []
    for i in range(8):
        ang = -math.pi / 2 + i * math.pi / 4
        rr = r if i % 2 == 0 else r * 0.22
        pts.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    draw.polygon(pts, fill=color)


def arc_text(img, text, cx, cy, radius, start_deg, end_deg, fnt, fill, bottom=False):
    """Текст по дуге (по часовой сверху, против часовой снизу)."""
    chars = list(text)
    total = end_deg - start_deg
    n = len(chars)
    for i, ch in enumerate(chars):
        t = (i + 0.5) / n
        deg = start_deg + total * t
        rad = math.radians(deg)
        x = cx + radius * math.cos(rad)
        y = cy + radius * math.sin(rad)
        bbox = fnt.getbbox(ch)
        cw, chh = bbox[2] - bbox[0] + 8, bbox[3] - bbox[1] + 8
        tile = Image.new("RGBA", (max(cw, 2) * 2, max(chh, 2) * 2), (0, 0, 0, 0))
        ImageDraw.Draw(tile).text((tile.width / 2, tile.height / 2), ch, font=fnt, fill=fill, anchor="mm")
        rot = -(deg + 90) if not bottom else -(deg - 90)
        tile = tile.rotate(rot, resample=Image.BICUBIC, expand=True)
        img.alpha_composite(tile, (int(x - tile.width / 2), int(y - tile.height / 2)))


def emblem(size=1024, with_text=True, with_disc=True):
    S = size * 2  # суперсэмплинг
    c = S / 2
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    if with_disc:
        disc = Image.new("L", (S, S), 0)
        ImageDraw.Draw(disc).ellipse([c - S * 0.47, c - S * 0.47, c + S * 0.47, c + S * 0.47], fill=255)
        img = paste_masked(img, Image.new("RGBA", (S, S), BG), disc)
        # серебряное кольцо
        ring = Image.new("L", (S, S), 0)
        d = ImageDraw.Draw(ring)
        d.ellipse([c - S * 0.47, c - S * 0.47, c + S * 0.47, c + S * 0.47], fill=255)
        d.ellipse([c - S * 0.445, c - S * 0.445, c + S * 0.445, c + S * 0.445], fill=0)
        img = paste_masked(img, vgradient((S, S), SILVER_TOP, SILVER_BOTTOM), ring)
        # фиолетовое внутреннее кольцо со свечением
        pring = Image.new("L", (S, S), 0)
        d = ImageDraw.Draw(pring)
        d.ellipse([c - S * 0.415, c - S * 0.415, c + S * 0.415, c + S * 0.415], fill=255)
        d.ellipse([c - S * 0.408, c - S * 0.408, c + S * 0.408, c + S * 0.408], fill=0)
        img = glow(img, pring, PURPLE, S * 0.01)
        img = paste_masked(img, Image.new("RGBA", (S, S), PURPLE + (255,)), pring)

    # щит
    sw, sh = (S * 0.42, S * 0.53) if with_text else (S * 0.60, S * 0.70)
    scy = c + (S * 0.035 if with_text else S * 0.02)
    outer = shield_points(c, scy, sw, sh)
    inner = shield_points(c, scy + S * 0.006, sw * 0.90, sh * 0.90)
    m_outer = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m_outer).polygon(outer, fill=255)
    m_inner = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m_inner).polygon(inner, fill=255)
    img = glow(img, m_outer, (120, 160, 230), S * 0.012)
    img = paste_masked(img, vgradient((S, S), SILVER_TOP, SILVER_BOTTOM), m_outer)
    img = paste_masked(img, vgradient((S, S), NAVY_TOP, NAVY_BOTTOM), m_inner)
    inner2 = shield_points(c, scy + S * 0.012, sw * 0.84, sh * 0.84)
    m_line = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m_line).line(inner2 + [inner2[0]], fill=255, width=max(2, int(S * 0.004)))
    img = paste_masked(img, Image.new("RGBA", (S, S), PURPLE + (255,)), m_line)

    # монограмма NA
    fs = int(sh * 0.42)
    f = font(fs, "Black")
    mono = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mono).text((c, scy - sh * 0.02), "NA", font=f, fill=255, anchor="mm")
    shadow = mono.filter(ImageFilter.GaussianBlur(S * 0.006))
    sh_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh_layer.putalpha(shadow.point(lambda v: int(v * 0.8)))
    img = Image.alpha_composite(img, sh_layer)
    img = paste_masked(img, vgradient((S, S), (255, 255, 255), (178, 194, 216)), mono)

    # искра
    d = ImageDraw.Draw(img)
    star4(d, c, scy - sh * 0.36, S * 0.035, ICE + (255,))
    star4(d, c + sw * 0.28, scy - sh * 0.30, S * 0.015, PURPLE + (255,))
    star4(d, c - sw * 0.28, scy - sh * 0.30, S * 0.015, PURPLE + (255,))

    if with_text and with_disc:
        tf = font(int(S * 0.052), "ExtraBold")
        arc_text(img, "NEVER ALONE", c, c, S * 0.36, -150, -30, tf, ICE + (255,))
        bf = font(int(S * 0.040), "Bold")
        arc_text(img, "GUILD", c, c, S * 0.365, 112, 68, bf, (190, 200, 216, 255), bottom=True)
        d = ImageDraw.Draw(img)
        for ang in (-165, -15):
            rad = math.radians(ang)
            star4(d, c + S * 0.36 * math.cos(rad), c + S * 0.36 * math.sin(rad), S * 0.014, PURPLE + (255,))

    return img.resize((size, size), Image.LANCZOS)


def notify_icon(size):
    """Белый силуэт щита с вырезом NA — иконка в строке уведомлений Android."""
    S = size * 8
    c = S / 2
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).polygon(shield_points(c, c + S * 0.02, S * 0.80, S * 0.92), fill=255)
    cut = Image.new("L", (S, S), 0)
    ImageDraw.Draw(cut).text((c, c - S * 0.02), "NA", font=font(int(S * 0.38), "Black"), fill=255, anchor="mm")
    m = Image.composite(Image.new("L", (S, S), 0), m, cut)
    img.putalpha(m)
    white = Image.new("RGBA", (S, S), (255, 255, 255, 255))
    white.putalpha(m)
    return white.resize((size, size), Image.LANCZOS)


def save(img, *parts):
    path = os.path.join(ROOT, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    return path


def main():
    save(emblem(1024, with_text=True), "assets", "images", "emblem.png")

    res = ("branding", "android", "res")
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    adaptive = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    notif = {"mdpi": 24, "hdpi": 36, "xhdpi": 48, "xxhdpi": 72, "xxxhdpi": 96}

    big_icon = emblem(1024, with_text=False, with_disc=True)
    for dens, px in legacy.items():
        save(big_icon.resize((px, px), Image.LANCZOS), *res, f"mipmap-{dens}", "ic_launcher.png")

    # Адаптивная иконка: щит без диска в безопасной зоне (66%)
    fg_full = emblem(1024, with_text=False, with_disc=False)
    for dens, px in adaptive.items():
        canvas = Image.new("RGBA", (px, px), (0, 0, 0, 0))
        inner = int(px * 0.92)
        canvas.alpha_composite(fg_full.resize((inner, inner), Image.LANCZOS), ((px - inner) // 2, (px - inner) // 2))
        save(canvas, *res, f"mipmap-{dens}", "ic_launcher_foreground.png")

    for dens, px in notif.items():
        save(notify_icon(px), *res, f"drawable-{dens}", "ic_stat_notify.png")

    anydpi = os.path.join(ROOT, *res, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    with open(os.path.join(anydpi, "ic_launcher.xml"), "w", encoding="utf-8") as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n'
                 '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                 '    <background android:drawable="@color/ic_launcher_background"/>\n'
                 '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                 '</adaptive-icon>\n')
    values = os.path.join(ROOT, *res, "values")
    os.makedirs(values, exist_ok=True)
    with open(os.path.join(values, "ic_launcher_background.xml"), "w", encoding="utf-8") as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                 '    <color name="ic_launcher_background">#05070D</color>\n'
                 '    <color name="notification_accent">#8B5CF6</color>\n</resources>\n')
    # Веб-версия (iPhone «На экран Домой», Android Chrome, ПК)
    def on_bg(px, scale):
        canvas = Image.new("RGBA", (px, px), BG)
        inner = int(px * scale)
        canvas.alpha_composite(fg_full.resize((inner, inner), Image.LANCZOS), ((px - inner) // 2, (px - inner) // 2))
        return canvas

    save(big_icon.resize((192, 192), Image.LANCZOS), "web", "icons", "Icon-192.png")
    save(big_icon.resize((512, 512), Image.LANCZOS), "web", "icons", "Icon-512.png")
    save(on_bg(192, 0.62), "web", "icons", "Icon-maskable-192.png")
    save(on_bg(512, 0.62), "web", "icons", "Icon-maskable-512.png")
    save(on_bg(180, 0.80).convert("RGB"), "web", "icons", "apple-touch-icon.png")
    save(big_icon.resize((64, 64), Image.LANCZOS), "web", "favicon.png")
    print("Иконки созданы")


if __name__ == "__main__":
    main()
