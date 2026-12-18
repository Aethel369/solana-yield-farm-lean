#!/usr/bin/env python3
"""Genera los recursos de marca de Yield Lean para X: banner 1500x500 y avatar 800x800."""
import math, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = os.path.dirname(os.path.abspath(__file__))
BG = (7, 11, 12)
SURF = (14, 23, 25)
LINE = (29, 47, 50)
TEXT = (220, 233, 231)
MUTED = (138, 165, 161)
DIM = (95, 120, 117)
ACCENT = (53, 224, 161)
GOLD = (255, 209, 102)
BLUE = (124, 196, 255)
SANS_B = "/usr/share/fonts/noto/NotoSans-Bold.ttf"
SANS = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
MONO = "/usr/share/fonts/noto/NotoSansMono-Regular.ttf"
MONO_B = "/usr/share/fonts/noto/NotoSansMono-Bold.ttf"


def glow(img, xy, radius, color, strength=70):
    layer = Image.new("RGB", img.size, (0, 0, 0))
    d = ImageDraw.Draw(layer)
    x, y = xy
    d.ellipse((x - radius, y - radius, x + radius, y + radius), fill=tuple(int(c * strength / 255) for c in color))
    layer = layer.filter(ImageFilter.GaussianBlur(radius * 0.55))
    return Image.blend(img, Image.eval(Image.merge("RGB", [Image.new("L", img.size, 0)] * 3), lambda v: v), 0) if False else Image.add(img, layer)


def add_glow(img, center, radius, color, intensity=110):
    overlay = Image.new("RGB", img.size, (0, 0, 0))
    d = ImageDraw.Draw(overlay)
    x, y = center
    d.ellipse((x - radius, y - radius, x + radius, y + radius), fill=color)
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius * 0.6))
    overlay = overlay.point(lambda v: int(v * intensity / 255))
    from PIL import ImageChops
    return ImageChops.add(img, overlay)


def hex_points(cx, cy, r, rot=math.pi / 6):
    return [(cx + r * math.cos(rot + i * math.pi / 3), cy + r * math.sin(rot + i * math.pi / 3)) for i in range(6)]


def draw_logo(d, cx, cy, r, width, check_color=ACCENT, hex_color=ACCENT):
    pts = hex_points(cx, cy, r)
    # hexagon with round joins
    for i in range(6):
        a, b = pts[i], pts[(i + 1) % 6]
        d.line((a, b), fill=hex_color, width=width)
    for (x, y) in pts:
        d.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=hex_color)
    # check mark with round caps
    p1 = (cx - r * 0.42, cy + r * 0.02)
    p2 = (cx - r * 0.10, cy + r * 0.34)
    p3 = (cx + r * 0.48, cy - r * 0.32)
    for a, b in ((p1, p2), (p2, p3)):
        d.line((a, b), fill=check_color, width=width)
    for (x, y) in (p1, p2, p3):
        d.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=check_color)


def grid(d, w, h, step=36, color=(16, 28, 30)):
    for x in range(0, w, step):
        d.line((x, 0, x, h), fill=color, width=1)
    for y in range(0, h, step):
        d.line((0, y, w, y), fill=color, width=1)


def pill(d, xy, text, font, fg=ACCENT, bg=(17, 43, 35), outline=(38, 120, 88), padx=22, pady=10):
    x, y = xy
    box = d.textbbox((0, 0), text, font=font)
    tw, th = box[2] - box[0], box[3] - box[1]
    d.rounded_rectangle((x, y, x + tw + padx * 2, y + th + pady * 2 + 4), radius=24, fill=bg, outline=outline, width=2)
    d.text((x + padx, y + pady - box[1] + 4), text, font=font, fill=fg)
    return x + tw + padx * 2


def fit_font(path, size):
    return ImageFont.truetype(path, size)


def make_banner():
    W, H = 1500, 500
    img = Image.new("RGB", (W, H), BG)
    img = add_glow(img, (1280, -40), 420, ACCENT, 80)
    img = add_glow(img, (60, 420), 380, BLUE, 45)
    d = ImageDraw.Draw(img)
    grid(d, W, H, 40)
    # border frame
    d.rectangle((10, 10, W - 11, H - 11), outline=LINE, width=2)

    # faint large watermark hex on the right
    wm = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    wd = ImageDraw.Draw(wm)
    draw_logo(wd, 1240, 250, 230, 22, check_color=(53, 224, 161, 34), hex_color=(53, 224, 161, 28))
    img = Image.alpha_composite(img.convert("RGBA"), wm).convert("RGB")
    d = ImageDraw.Draw(img)

    # logo + name
    draw_logo(d, 104, 112, 46, 10)
    f_name = fit_font(SANS_B, 96)
    d.text((176, 52), "Yield Lean", font=f_name, fill=TEXT)
    nb = d.textbbox((176, 52), "Yield Lean", font=f_name)
    f_pill = fit_font(MONO_B, 26)
    pill(d, (nb[2] + 22, 92), "$YL", f_pill, fg=(4, 18, 12), bg=ACCENT, outline=ACCENT)

    # subtitle
    f_sub = fit_font(SANS, 34)
    d.text((88, 176), "Permissionless yield farming on Solana", font=f_sub, fill=MUTED)

    # pills
    f_p = fit_font(SANS_B, 24)
    x = pill(d, (88, 240), "Formally verified in Lean 4", f_p)
    pill(d, (x + 16, 240), "No admin · No pause · No upgrade authority", f_p, fg=TEXT, bg=SURF, outline=LINE)

    # fair launch line
    f_date = fit_font(SANS_B, 30)
    d.text((88, 322), "Fair Launch · 21–28 Dec 2026 · 16:00 UTC", font=f_date, fill=GOLD)
    f_mono = fit_font(MONO, 21)
    d.text((88, 374), "Pool: Lean AMM v2 · LP locked   ·   Token-2022 · mint/freeze revoked", font=f_mono, fill=MUTED)

    # bottom row
    d.line((88, 420, 1412, 420), fill=LINE, width=2)
    d.text((88, 438), "aethel369.github.io/solana-yield-farm-lean", font=fit_font(MONO_B, 22), fill=ACCENT)
    url2 = "x.com/Yield_Lean"
    f2 = fit_font(MONO_B, 22)
    tw = d.textbbox((0, 0), url2, font=f2)[2]
    d.text((1412 - tw, 438), url2, font=f2, fill=MUTED)

    img.save(os.path.join(OUT, "banner-1500x500.png"), optimize=True)
    return img


def make_avatar():
    S = 800
    img = Image.new("RGB", (S, S), (6, 13, 12))
    img = add_glow(img, (400, 260), 380, ACCENT, 110)
    img = add_glow(img, (120, 760), 300, BLUE, 40)
    d = ImageDraw.Draw(img)
    grid(d, S, S, 50, color=(13, 24, 25))
    # outer ring
    d.ellipse((36, 36, S - 36, S - 36), outline=(23, 44, 43), width=6)
    # logo
    draw_logo(d, 400, 350, 215, 34)
    # single wordmark below
    f = fit_font(SANS_B, 120)
    text = "YL"
    box = d.textbbox((0, 0), text, font=f)
    d.text((400 - (box[2] - box[0]) / 2, 588), text, font=f, fill=TEXT)
    img.save(os.path.join(OUT, "avatar-800.png"), optimize=True)
    return img


if __name__ == "__main__":
    make_banner()
    make_avatar()
    print("ok:", OUT)
