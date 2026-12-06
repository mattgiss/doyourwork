"""App Store creative assets for DOYOURWORK: Chore Scoreboard.

    /Users/cyberdeck/Projects/doyourwork-games/.venv/bin/python make_art.py

Header (Creative assets, Header): 5244 x 2950 and 3840 x 1646. Apple lays the app name, icon and
Get button over the bottom, so the bottom ~40% fades to black and the key content sits in the
middle, where every crop keeps it: one line on top, three app screens fanned out.

Search Results (Creative assets, Search Results): 3840 x 2560 and 1920 x 1280. Shown in search in
place of the first screenshots, so it has to stop a thumb: a huge two-colour hook, three "why"
chips, one big tilted scoreboard bleeding off the bottom, "+pts" badges flying off it, and the
icon and name bottom left.

Layout follows doyourwork-games store/tools (search_results.py, headers.py, mockups.py on
store-art-black-look); colours, font and icon are DOYOURWORK's own (pages.css, fonts/, AppIcon).
Reads the repo, writes only next to this script.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO = Path(__file__).resolve().parents[3]
OUT = Path(__file__).resolve().parent
SHOTS = REPO / "android/PlayStore/screenshots/phone"
BLACK = REPO / "fonts/SchibstedGrotesk-Black.ttf"
ICON = REPO / "ios/DOYOURWORK/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

# pages.css: --h1 #D90015, --h3 #E04A19, --h4 #E2751C, --h5 #E99A22; the icon's gradient ends in
# a warm yellow, used here as the "gold" highlight so the hook matches the icon.
RED = (217, 0, 21)
ORANGE = (224, 74, 25)
AMBER = (226, 117, 28)
GOLD = (236, 176, 40)
WHITE = (255, 255, 255)
BEZEL = (40, 40, 44)


HOOK = [("Chores,", WHITE), ("with a", WHITE), ("scoreboard.", GOLD)]
CHIPS = ["25 min a day", "Weekly winner", "No ads"]
SEARCH_SHOT = "01-scoreboard"
BADGES = [("+8 pts", GOLD), ("+25 pts", AMBER)]

problems = []


def font(size):
    return ImageFont.truetype(str(BLACK), int(size))


def fit_font(draw, lines, width, start):
    size = int(start)
    while size > 20:
        f = font(size)
        if all(draw.textlength(l, font=f) <= width for l in lines):
            return f
        size -= 4
    return font(size)


def check_box(name, box, size):
    """Every piece of text must sit wholly inside the canvas."""
    x0, y0, x1, y1 = box
    if x0 < 0 or y0 < 0 or x1 > size[0] or y1 > size[1]:
        problems.append(f"{name}: {box} outside {size}")


def glow(size):
    """Black, with a faint red glow top left (the games' look, in DOYOURWORK red)."""
    w, h = size
    layer = Image.new("RGB", size, (0, 0, 0))
    d = ImageDraw.Draw(layer)
    r = int(max(w, h) * 0.40)
    d.ellipse((-r // 2, -r // 2, r, r), fill=tuple(c // 5 for c in RED))
    return layer.filter(ImageFilter.GaussianBlur(max(w, h) // 8))


def hot_glow(size, centre, radius, colour, alpha=90):
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    cx, cy = centre
    ImageDraw.Draw(layer).ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=colour + (alpha,))
    return layer.filter(ImageFilter.GaussianBlur(radius // 2))


def rounded(im, radius):
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, im.width - 1, im.height - 1), radius, fill=255)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    return out


def load_shot(name):
    im = Image.open(SHOTS / f"{name}.png").convert("RGB")
    if name == "01-scoreboard":
        # The 20 Nov capture still prints "Version 0.9.0" under the 30-day grid; the app is 1.7.
        # Paint it out in the screen's own black rather than advertise an old number.
        ImageDraw.Draw(im).rectangle((40, 1350, 600, 1430), fill=im.getpixel((20, 1390)))
    return im


def screen(name, height):
    """A phone screen in a thin grey bezel with rounded corners."""
    im = load_shot(name)
    w = int(im.width * height / im.height)
    im = im.resize((w, height), Image.LANCZOS)
    radius = int(w * 0.07)
    pad = max(8, int(w * 0.018))
    framed = Image.new("RGBA", (w + 2 * pad, height + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(framed).rounded_rectangle((0, 0, framed.width - 1, framed.height - 1), radius + pad, fill=BEZEL + (255,))
    framed.alpha_composite(rounded(im, radius), (pad, pad))
    return framed


def drop(canvas, im, xy, strength=0.75, blur_div=28):
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    shadow.putalpha(im.getchannel("A").point(lambda a: int(a * strength)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(max(2, im.width // blur_div)))
    canvas.alpha_composite(shadow, (xy[0], xy[1] + im.width // 40))
    canvas.alpha_composite(im, xy)


def icon(size):
    """The app icon with a thin grey rim, so its black square still reads as an icon on black."""
    rim = max(3, size // 60)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(out).rounded_rectangle((0, 0, size - 1, size - 1), int(size * 0.22), fill=(70, 70, 76, 255))
    inner = size - 2 * rim
    out.alpha_composite(rounded(Image.open(ICON).convert("RGB").resize((inner, inner), Image.LANCZOS), int(inner * 0.22)), (rim, rim))
    return out


# ---------------------------------------------------------------- header

# Apple's real header crop, measured in App Store Connect's Preview with a grid at 5244 x 2950
# (fractions of width / height). Every device shows SAFE; the rest is decoration only.
CROPS = {
    "iPhone": (0.27, 0.08, 0.73, 0.60),
    "iPad": (0.00, 0.14, 1.00, 0.57),
    "Duo folded": (0.13, 0.13, 0.87, 0.60),
    "SAFE (all devices)": (0.32, 0.22, 0.68, 0.55),
}
SAFE = CROPS["SAFE (all devices)"]

# Each card is a crop of a phone screen's busiest band, in 1080 x 1920 screenshot pixels:
# (shot, top, bottom), found by scanning the screens for their colour edges.
MAIN_CARD = ("01-scoreboard", 318, 708)      # the three player tiles: rank, name, points, level
SIDE_CARDS = [("03-pick-chores", 0, 396),    # left: a level, v2.3, and its xp bar
              ("06-approvals", 888, 1212)]   # right: one chore waiting for Yes / No


def card(shot, top, bottom, box_w, box_h):
    """A rounded card cut from exactly a screen's busiest band, as big as fits in box_w x box_h
    (showing more of the screen around the band only adds empty strips)."""
    im = load_shot(shot)
    crop_h = bottom - top
    k = min(box_w / im.width, box_h / crop_h)
    cw, ch = int(im.width * k), int(crop_h * k)
    im = im.crop((0, top, im.width, top + crop_h)).resize((cw, ch), Image.LANCZOS)
    radius = int(min(cw, ch) * 0.07)
    pad = max(6, int(cw * 0.008))
    out = Image.new("RGBA", (cw + 2 * pad, ch + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(out).rounded_rectangle((0, 0, out.width - 1, out.height - 1), radius + pad, fill=BEZEL + (255,))
    out.alpha_composite(rounded(im, radius), (pad, pad))
    return out


def dim(im, amount):
    black = Image.new("RGBA", im.size, (0, 0, 0, int(255 * amount)))
    out = im.copy()
    out.alpha_composite(black)
    out.putalpha(im.getchannel("A"))
    return out


def header(size):
    w, h = size
    x0, y0, x1, y1 = SAFE[0] * w, SAFE[1] * h, SAFE[2] * w, SAFE[3] * h
    band_w = x1 - x0
    canvas = glow(size).convert("RGBA")
    # The main card: about y 28-55%, centred in the band, as wide as the band.
    # The hook gets y 22-28%; the card 29-53.5% (55% less the bezel and a margin).
    hook_bottom = 0.28 * h
    cy0, cy1 = 0.29 * h, 0.535 * h
    main = card(*MAIN_CARD, int(band_w * 0.98), int(cy1 - cy0))
    mx = int(w / 2 - main.width / 2)
    my = int(cy0 + (cy1 - cy0 - main.height) * 0.6)
    canvas.alpha_composite(hot_glow(size, (w // 2, int((cy0 + cy1) / 2)), int(band_w * 0.42), RED, 85))
    # Dimmer, tilted side cards just outside the band, for the iPad's and Duo's wider views.
    side_h = int((cy1 - cy0) * 0.88)
    for (shot, top, bottom), side, angle in zip(SIDE_CARDS, (-1, 1), (6, -6)):
        c = dim(card(shot, top, bottom, int(band_w * 0.80), side_h), 0.45)
        c = c.rotate(angle, resample=Image.BICUBIC, expand=True)
        cx = int(w / 2 + side * band_w * 0.70 - c.width / 2)
        cyy = int(my + (main.height - c.height) / 2 + h * 0.01)
        drop(canvas, c, (cx, cyy), 0.7, 30)
    drop(canvas, main, (mx, my), 0.85, 25)
    if mx < x0 or mx + main.width > x1 or my < y0 or my + main.height > y1:
        problems.append(f"header {size}: main card {(mx, my, mx + main.width, my + main.height)} outside the safe band")
    # The hook: top of the band, about 94% of its width, white then yellow.
    d = ImageDraw.Draw(canvas)
    first, rest = "Who's winning ", "this week?"
    line = first + rest
    f = fit_font(d, [line], band_w * 0.94, (hook_bottom - y0) * 0.95)
    # Grow until it's ~94% wide or would crowd the card.
    while d.textlength(line, font=font(f.size + 2)) <= band_w * 0.94 and \
            d.textbbox((0, 0), line, font=font(f.size + 2))[3] <= (hook_bottom - y0) * 0.92:
        f = font(f.size + 2)
    tw = d.textlength(line, font=f)
    tx = (w - tw) / 2
    bb = d.textbbox((0, 0), line, font=f)
    ty = y0 + ((hook_bottom - y0) - (bb[3] - bb[1])) * 0.35 - bb[1]
    d.text((tx, ty), first, font=f, fill=WHITE)
    d.text((tx + d.textlength(first, font=f), ty), rest, font=f, fill=GOLD)
    tb = d.textbbox((tx, ty), line, font=f)
    if tb[0] < x0 or tb[2] > x1 or tb[1] < y0 or tb[3] > min(hook_bottom, my):
        problems.append(f"header {size}: hook {tb} outside the band above the card")
    # Plain dark below ~60%, where Apple's info card sits.
    fade = Image.new("L", (1, h), 0)
    for y in range(h):
        t = (y - h * 0.555) / (h * 0.045)
        fade.putpixel((0, y), int(255 * min(1, max(0, t))))
    canvas.paste((0, 0, 0, 255), (0, 0), fade.resize((w, h)))
    return canvas.convert("RGB")


def crop_check(im):
    """The header with Apple's measured crops drawn on, to look at, not to upload."""
    out = im.copy().convert("RGB")
    d = ImageDraw.Draw(out)
    w, h = out.size
    colours = {"iPhone": (0, 200, 255), "iPad": (255, 80, 200), "Duo folded": (120, 255, 120),
               "SAFE (all devices)": (255, 255, 0)}
    lf = font(h * 0.022)
    for i, (name, (a, b, c, e)) in enumerate(CROPS.items()):
        box = (a * w, b * h, c * w - 1, e * h - 1)
        d.rectangle(box, outline=colours[name], width=max(4, w // 600))
        d.text((box[0] + 14, box[3] - lf.size * 1.3 - i * 0), name, font=lf, fill=colours[name])
    return out


# ---------------------------------------------------------------- search results

def badge(text, colour, fsize, angle):
    f = font(fsize)
    tmp = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    tw = tmp.textlength(text, font=f)
    pad_x, pad_y = fsize * 0.55, fsize * 0.32
    bw, bh = int(tw + 2 * pad_x), int(fsize * 1.0 + 2 * pad_y)
    im = Image.new("RGBA", (bw + 8, bh + 8), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((4, 4, 4 + bw, 4 + bh), bh // 2, fill=colour + (255,))
    bb = d.textbbox((0, 0), text, font=f)
    cap = d.textbbox((0, 0), "H", font=f)
    d.text((4 + (bw - (bb[2] - bb[0])) / 2 - bb[0], 4 + (bh - (cap[3] - cap[1])) / 2 - cap[1]), text, font=f, fill=(0, 0, 0))
    return im.rotate(angle, resample=Image.BICUBIC, expand=True)


def search(size):
    w, h = size
    canvas = glow(size).convert("RGBA")
    # The phone: big, tilted, on the right, its foot off the bottom edge.
    s = screen(SEARCH_SHOT, int(h * 1.02))
    tilted = s.rotate(-7, resample=Image.BICUBIC, expand=True)
    px = int(w * 0.765 - tilted.width / 2)
    py = int(h * 0.09)
    canvas.alpha_composite(hot_glow(size, (int(w * 0.78), int(h * 0.50)), int(h * 0.48), RED, 80))
    drop(canvas, tilted, (px, py), 0.8, 25)
    phone_left = px + int(tilted.width * 0.02)
    # "+pts" badges: one flying off the phone's top-left corner, one in the empty black at the
    # foot of the screen, so points read at a glance without covering a name or a number.
    spots = [(0.545, 0.15, 9, 0.042), (0.735, 0.865, -5, 0.05)]
    for (text, colour), (fx, fy, ang, fs) in zip(BADGES, spots):
        b = badge(text, colour, h * fs, ang)
        bx, by = int(w * fx - b.width / 2), int(h * fy)
        drop(canvas, b, (bx, by), 0.6, 12)
    # The hook: as big as fits in the left half.
    d = ImageDraw.Draw(canvas)
    left = int(w * 0.065)
    words = [t for t, _ in HOOK]
    f = fit_font(d, words, w * 0.465, h * 0.19)
    y = int(h * 0.09)
    for text, colour in HOOK:
        check_box(f"hook '{text}'", d.textbbox((left, y), text, font=f), size)
        d.text((left, y), text, font=f, fill=colour)
        y += int(f.size * 1.02)
    hook_right = left + max(d.textlength(t, font=f) for t in words)
    # The chips: one row of outline pills, shrunk rather than wrapped if they don't fit.
    cy = y + int(h * 0.06)
    limit = w * 0.52
    csize = int(h * 0.046)
    while True:
        cf = font(csize)
        pad = csize * 0.6
        gap = csize * 0.45
        total = sum(d.textlength(t, font=cf) + 2 * pad for t in CHIPS) + gap * (len(CHIPS) - 1)
        if left + total <= limit or csize < 20:
            break
        csize -= 2
    cx = left
    line = max(3, int(h * 0.005))
    for text in CHIPS:
        tw = d.textlength(text, font=cf)
        box = (cx, cy, cx + tw + 2 * pad, cy + csize * 1.7)
        d.rounded_rectangle(box, csize, outline=GOLD, width=line)
        # Centre on the cap height, so every chip shares one baseline whatever its descenders.
        bb = d.textbbox((0, 0), text, font=cf)
        cap = d.textbbox((0, 0), "H", font=cf)
        d.text((cx + pad - bb[0], cy + (csize * 1.7 - (cap[3] - cap[1])) / 2 - cap[1]), text, font=cf, fill=GOLD)
        check_box(f"chip '{text}'", box, size)
        cx = box[2] + gap
    chips_bottom = cy + csize * 1.7
    # Icon and name, bottom left, so the brand sticks.
    icon_s = int(h * 0.13)
    iy = int(h * 0.82)
    canvas.alpha_composite(icon(icon_s), (left, iy))
    nf = font(h * 0.056)
    nx = left + icon_s + int(h * 0.03)
    name_top = iy + int(icon_s * 0.10)
    d.text((nx, name_top), "DOYOURWORK", font=nf, fill=WHITE)
    sf = font(h * 0.034)
    sub_y = name_top + int(nf.size * 1.12)
    d.text((nx, sub_y), "Chore Scoreboard", font=sf, fill=(166, 166, 173))
    name_right = nx + d.textlength("DOYOURWORK", font=nf)
    check_box("name", d.textbbox((nx, name_top), "DOYOURWORK", font=nf), size)
    check_box("subtitle", d.textbbox((nx, sub_y), "Chore Scoreboard", font=sf), size)
    # Nothing on the left may run into the phone or each other.
    if max(hook_right, cx, name_right) > phone_left:
        problems.append(f"search {size}: left column ({max(hook_right, cx, name_right):.0f}) runs into the phone ({phone_left})")
    if chips_bottom > iy - h * 0.04:
        problems.append(f"search {size}: chips ({chips_bottom:.0f}) too close to the icon row ({iy})")
    return canvas.convert("RGB")


def main():
    for size in [(5244, 2950), (3840, 1646)]:
        out = OUT / f"header-{size[0]}x{size[1]}.png"
        im = header(size)
        im.save(out)
        print(out.name)
        if size == (5244, 2950):
            crop_check(im).save(OUT / "header-5244x2950-crop-check.png")
            print("header-5244x2950-crop-check.png")
    big = search((3840, 2560))
    for size in [(3840, 2560), (1920, 1280)]:
        out = OUT / f"search-{size[0]}x{size[1]}.png"
        (big if size == (3840, 2560) else big.resize(size, Image.LANCZOS)).save(out)
        print(out.name)
    if problems:
        print("PROBLEMS:\n  " + "\n  ".join(problems))
        sys.exit(1)


if __name__ == "__main__":
    main()
