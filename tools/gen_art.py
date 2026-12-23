#!/usr/bin/env python3
"""Compile art/ into source/Art.mc and the launcher icon.

Run after editing anything in art/:  python3 tools/gen_art.py
"""
import re

import artlib
from artlib import ROOT

SPRITES = [
    ("CLIMBER_WALK", "climber_walk.txt"),
    ("CLIMBER_CLIMB", "climber_climb.txt"),
    ("CLIMBER_SWING", "climber_swing.txt"),
    ("CLIMBER_SUMMIT", "climber_summit.txt"),
    ("FLAG_0", "flag_0.txt"),
    ("FLAG_1", "flag_1.txt"),
    ("FLAG_2", "flag_2.txt"),
    ("SUN", "sun.txt"),
    ("MOON_FULL", "moon_full.txt"),
    ("MOON_GIBBOUS", "moon_gibbous.txt"),
    ("MOON_HALF", "moon_half.txt"),
    ("MOON_CRESCENT", "moon_crescent.txt"),
    ("CLOUD_A", "cloud_a.txt"),
    ("CLOUD_B", "cloud_b.txt"),
    ("BANNER", "banner.txt"),
    ("PINE", "pine.txt"),
]
FONTS = [("FONT_BIG", "font_big.txt"), ("FONT_SMALL", "font_small.txt")]
# The always-on path draws hollow digits: one-cell strokes clear on every shift.
HOLLOW = [("FONT_AOD", "font_big.txt")]
PROFILES = [("RIDGE_MAIN", "ridge_main.txt"), ("RIDGE_FAR", "ridge_far.txt")]
PROFILE_N = 128


def arr(name, values):
    return "    const %s = [ %s ];\n" % (name, ", ".join(str(v) for v in values))


def pack(x, y, w, ci=0, h=1):
    """One Number per rectangle instead of four or five.

    x, y and w take a byte each, the palette index four bits and the height
    three; the top bit stays clear so the literal fits in a signed Number.
    The arrays are the bulk of the app's memory, so this is the difference
    between running and not running on a 96KB device.
    """
    if ci > 15 or h > 8:
        raise ValueError("palette index %d, height %d will not fit" % (ci, h))
    return x | (y << 8) | (w << 16) | (ci << 24) | ((h - 1) << 28)


def sprite(const, filename):
    rows = artlib.load(filename)
    w, h = artlib.size(rows)
    # Merged into rectangles, then sorted by palette index so a sprite needs
    # one setColor per colour instead of one per run. Nothing overlaps, so
    # both the merge and the order are free.
    packed = [pack(x, y, w, ci, h)
              for (x, y, w, h, ci) in sorted(artlib.rects(rows),
                                             key=lambda r: r[4])]
    return ("    const %s_W = %d;\n    const %s_H = %d;\n" % (const, w, const, h)
            + arr(const, packed))


def font(const, filename, hollow=False):
    glyphs = artlib.load_font(filename)
    if hollow:
        glyphs = hollow_glyphs(filename)
    chars = sorted(glyphs)
    widths, offsets, packed = [], [], []
    for ch in chars:
        w, rl = glyphs[ch]
        widths.append(w)
        offsets.append(len(packed))
        packed += [pack(*run) for run in rl]
    offsets.append(len(packed))
    escaped = "".join(chars).replace("\\", "\\\\").replace('"', '\\"')
    return ('    const %s_CHARS = "%s";\n' % (const, escaped)
            + "    const %s_H = %d;\n" % (const, artlib.font_height(glyphs))
            + arr(const + "_W", widths)
            + arr(const + "_OFF", offsets)
            + arr(const + "_RUNS", packed))


def hollow_glyphs(filename):
    """The same font with every glyph reduced to its outline."""
    out = {}
    for line in artlib._lines(filename):
        line = line.strip()
        if not line.startswith("@"):
            continue
        char, bits = line[1:].split(" ", 1)
        if char == "_":
            char = " "
        rows = artlib.outline(bits.split("/"))
        width = max(len(r) for r in rows)
        rl = []
        for y, row in enumerate(rows):
            x = 0
            while x < len(row):
                if row[x] != "1":
                    x += 1
                    continue
                w = 1
                while x + w < len(row) and row[x + w] == "1":
                    w += 1
                rl.append((x, y, w))
                x += w
        out[char] = (width, rl)
    return out


def profile(const, filename):
    """Resample to a fixed array so lookup is an index, not a search."""
    pts = artlib.load_profile(filename)
    ys = [int(round(artlib.profile_at(pts, i / (PROFILE_N - 1)) * 1000))
          for i in range(PROFILE_N)]
    return arr(const, ys)


def mask(const, filename):
    out = ""
    size = None
    for char, suffix in (("L", "_LIT"), ("W", "_SNOW")):
        runs, w, h = artlib.load_mask(filename, char)
        out += arr(const + suffix, [pack(*run) for run in runs])
        size = (w, h)
    return out + "    const %s_W = %d;\n    const %s_H = %d;\n" % (
        const, size[0], const, size[1])


def palette(name):
    """A colour constant out of source/Palette.mc, so the icon cannot drift
    from the face the way it did when these were written out by hand."""
    text = (ROOT / "source" / "Palette.mc").read_text()
    m = re.search(r"const\s+%s\s*=\s*(.+?);" % name, text, re.S)
    body = m.group(1).strip()
    if body.startswith("["):
        return [int(v, 16) for v in re.findall(r"0x[0-9A-Fa-f]+", body)]
    return int(body, 16)


def shade(c, f):
    ch = [min(255, int(((c >> s) & 0xFF) * f)) for s in (16, 8, 0)]
    return (ch[0] << 16) | (ch[1] << 8) | ch[2]


def sprite_palette():
    """The climber in the default colours, which is what the icon wears.
    Mirrors Palette.sprite(); check_sync.py holds the icon against it."""
    colours = palette("COLOURS")
    pal = list(artlib.PALETTE)
    pal[2] = colours[0]              # jacket, the default of twelve
    pal[3] = shade(colours[0], 0.55)
    pal[12] = colours[10]            # rope
    pal[13] = shade(colours[10], 1.5)
    return pal


# Of the 120 supported devices the launcher icon runs from 30px to 70px and no
# single file is right for all of them. 56 is the middle of that range and an
# exact fit for the vivoactive 5, and it takes the climber at a whole 2x, which
# matters more than the size: pixel art drawn at a fractional scale is mush.
ICON_SIZE = 56
ICON_SCALE = 2
ICON_POSE = "climber_swing.txt"


def icon():
    """The climber with his axe up, on the black the watch face uses."""
    from PIL import Image, ImageDraw

    pal = sprite_palette()
    runs = artlib.runs(artlib.load(ICON_POSE))
    left = min(x for x, y, w, ci in runs)
    right = max(x + w for x, y, w, ci in runs)
    top = min(y for x, y, w, ci in runs)
    bottom = max(y for x, y, w, ci in runs) + 1

    def rgba(c):
        return ((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF, 255)

    img = Image.new("RGBA", (ICON_SIZE, ICON_SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, ICON_SIZE - 1, ICON_SIZE - 1], fill=rgba(palette("SKY")))

    # Centred on what is actually drawn, not on the sprite's bounds: the poses
    # carry empty rows and columns and would sit off to one side.
    ox = (ICON_SIZE - (right - left) * ICON_SCALE) // 2 - left * ICON_SCALE
    oy = (ICON_SIZE - (bottom - top) * ICON_SCALE) // 2 - top * ICON_SCALE
    for x, y, w, ci in runs:
        d.rectangle([ox + x * ICON_SCALE, oy + y * ICON_SCALE,
                     ox + (x + w) * ICON_SCALE - 1,
                     oy + (y + 1) * ICON_SCALE - 1], fill=rgba(pal[ci]))

    out = ROOT / "resources" / "drawables" / "launcher_icon.png"
    img.save(out)
    return out


def main():
    parts = ["// Generated by tools/gen_art.py from art/. Do not edit.\n",
             "module Art {\n"]
    for const, filename in SPRITES:
        parts.append(sprite(const, filename))
    for const, filename in FONTS:
        parts.append(font(const, filename))
    for const, filename in HOLLOW:
        parts.append(font(const, filename, hollow=True))
    for const, filename in PROFILES:
        parts.append(profile(const, filename))
    parts.append(mask("FACE", "face_mask.txt"))
    parts.append("}\n")

    out = ROOT / "source" / "Art.mc"
    out.write_text("".join(parts))
    print("wrote %s (%d KB)" % (out.relative_to(ROOT), len(out.read_text()) // 1024))
    print("wrote", icon().relative_to(ROOT))


if __name__ == "__main__":
    main()
