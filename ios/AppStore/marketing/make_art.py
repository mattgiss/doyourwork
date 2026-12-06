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

HEADER_LINE = "Who's winning at chores this week?"
HEADER_SHOTS = ["03-pick-chores", "01-scoreboard", "06-approvals"]  # left, centre, right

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

def header(size):
    w, h = size
    canvas = glow(size).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    f = fit_font(d, [HEADER_LINE], w * 0.62, h * 0.085)
    tw = d.textlength(HEADER_LINE, font=f)
    ty = int(h * 0.07)
    tx = (w - tw) / 2
    check_box("header line", d.textbbox((tx, ty), HEADER_LINE, font=f), size)
    top = ty + int(f.size * 1.5)
    mid_h = int((h - top) * 1.05)
    # A warm glow behind the middle screen, so the scoreboard's red pops off the black.
    canvas.alpha_composite(hot_glow(size, (w // 2, top + mid_h // 3), int(mid_h * 0.45), RED, 70))
    for i, angle, scale, dx in ((0, 8, 0.86, -0.62), (2, -8, 0.86, 0.62), (1, 0, 1.0, 0)):
        s = screen(HEADER_SHOTS[i], int(mid_h * scale))
        if angle:
            s = s.rotate(angle, resample=Image.BICUBIC, expand=True)
        x = int(w / 2 + dx * s.width - s.width / 2)
        y = top + int((1 - scale) * mid_h * 0.35)
        drop(canvas, s, (x, y), 0.7, 30)
    # The line goes on after the screens so nothing can cover it.
    d = ImageDraw.Draw(canvas)
    first, rest = "Who's winning ", "at chores this week?"
    d.text((tx, ty), first, font=f, fill=WHITE)
    d.text((tx + d.textlength(first, font=f), ty), rest, font=f, fill=GOLD)
    # Fade the bottom to black for Apple's name, icon and Get button.
    fade = Image.new("L", (1, h), 0)
    for y in range(h):
        t = (y - h * 0.52) / (h * 0.28)
        fade.putpixel((0, y), int(255 * min(1, max(0, t))))
    canvas.paste((0, 0, 0, 255), (0, 0), fade.resize((w, h)))
    return canvas.convert("RGB")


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
        header(size).save(out)
        print(out.name)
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
