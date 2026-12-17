#!/usr/bin/env python3
"""Render the watch face on macOS, to iterate on the art without the Connect IQ
simulator. Mirrors the layout constants in source/Scene.mc; keep them in sync.

    python3 tools/preview.py [--size 240]
"""
import argparse
import datetime
import math
import pathlib

from PIL import Image, ImageDraw

import artlib
from artlib import ROOT

BASE_CELLS = 128          # art pixels across the screen
BAND_TOP = 0.44           # the scene owns everything below this
# SUMMIT_X is read from the traced profile, not guessed.
START_X = 0.28            # where the climber starts at sunrise
CLIMB_FROM = 0.45         # past this the slope is steep: axe out, arm up
ROPE_SPAN = 18            # cells between the two climbers
GROUND = 0.885            # valley floor: the dark strip the data sits on

# Muted alpine palettes, one per phase. The sky is a stepped gradient from
# `sky[0]` at the top to `sky[1]` at the horizon.
PHASES = {
    "dawn":  dict(sky=(0x0E0818, 0x4A2438), cloud=0x7E4656,
                  far=0x3A3348, lit=0x7A5560, shade=0x55415A, snow=0xF0D8D0),
    "day":   dict(sky=(0x05101C, 0x1D3E4E), cloud=0x3A6878,
                  far=0x2E4A52, lit=0x56807C, shade=0x3E5F63, snow=0xDCE8E4),
    "dusk":  dict(sky=(0x0A0610, 0x44182C), cloud=0x72344A,
                  far=0x32283E, lit=0x6E4650, shade=0x4A3348, snow=0xE8C8BC),
    "night": dict(sky=(0x010308, 0x0D1420), cloud=0x243444,
                  far=0x1A222E, lit=0x303E4E, shade=0x232E3C, snow=0x9FB0C4),
}
CLOUDS = [(0.06, 0.055, "a"), (0.62, 0.035, "b"), (0.30, 0.235, "b"), (0.72, 0.30, "a")]
PINES = [0.04, 0.10, 0.15, 0.21, 0.74, 0.79, 0.85, 0.91, 0.96]
JACKET = 0xE89A5C         # peach, the default of twelve
ROPE = 0x4A7FD8
TEXT_DIM = 0x9AA6AE
STARS = [8,6, 17,12, 26,4, 34,16, 43,9, 58,5, 66,14, 74,7, 88,11, 94,20, 12,22, 50,18]


def rgb(c):
    return ((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF, 255)


def darken(c, f=0.55):
    ch = [min(255, int(((c >> s) & 0xFF) * f)) for s in (16, 8, 0)]
    return (ch[0] << 16) | (ch[1] << 8) | ch[2]


class Grid:
    def __init__(self, w, h):
        self.w, self.h = w, h
        # Integer maths, exactly as Scene.mc does it: Python's round()
        # is banker's rounding and disagrees at the halfway point.
        self.cell = max(2, (w + BASE_CELLS // 2) // BASE_CELLS)
        self.cols = -(-w // self.cell)
        self.rows = -(-h // self.cell)
        self.ox = (w - self.cols * self.cell) // 2
        self.oy = (h - self.rows * self.cell) // 2
        self.band_top = int(BAND_TOP * self.rows)
        self.band_rows = self.rows - self.band_top

    def px(self, c):
        return self.ox + c * self.cell

    def py(self, r):
        return self.oy + r * self.cell

    def ridge(self, pts, col):
        fy = artlib.profile_at(pts, col / self.cols)
        return self.band_top + int(fy * self.band_rows)


def cellrect(d, g, colour, c, r, w, h):
    if w <= 0 or h <= 0:
        return
    d.rectangle([g.px(c), g.py(r), g.px(c + w) - 1, g.py(r + h) - 1], fill=rgb(colour))


def draw_sprite(d, g, rl, col, row, palette):
    for x, y, w, ci in rl:
        cellrect(d, g, palette[ci], col + x, row + y, w, 1)


def text_width(glyphs, text, tracking=1):
    return sum(glyphs[ch][0] + tracking for ch in text) - tracking


def draw_text(d, g, glyphs, text, col, row, colour, shadow=None, tracking=1):
    x = col
    for ch in text:
        w, rl = glyphs[ch]
        if shadow is not None:
            for gx, gy, gw in rl:
                cellrect(d, g, shadow, x + gx + 1, row + gy + 1, gw, 1)
        for gx, gy, gw in rl:
            cellrect(d, g, colour, x + gx, row + gy, gw, 1)
        x += w + tracking
    return x


def centred_text(d, g, glyphs, text, row, colour, shadow=None, tracking=1):
    w = text_width(glyphs, text, tracking)
    return draw_text(d, g, glyphs, text, (g.cols - w) // 2, row, colour, shadow, tracking)


# A rope does not hang as a clean curve: this rides on top of the sag.
ROPE_WAVE = [0, 0, 1, 1, 1, 1, 0, 0, -1, -1, -1, -1]


SKY_STEPS = 4


def lerp_colour(a, b, t):
    out = 0
    for shift in (16, 8, 0):
        ca = (a >> shift) & 0xFF
        cb = (b >> shift) & 0xFF
        out |= int(ca + (cb - ca) * t) << shift
    return out


def draw_sky(d, g, pal):
    """A stepped gradient with dithered boundaries. A flat fill reads as empty,
    and a smooth gradient is not what pixel art looks like."""
    top, horizon = pal["sky"]
    tones = [lerp_colour(top, horizon, i / (SKY_STEPS - 1.0)) for i in range(SKY_STEPS)]
    # The gradient runs the whole height; the mountain is drawn over it.
    band = g.rows // SKY_STEPS + 1
    for i, tone in enumerate(tones):
        cellrect(d, g, tone, 0, i * band, g.cols, band)
    # Checkerboard two rows into each band, so the steps break up.
    for i in range(1, SKY_STEPS):
        r = i * band
        for c in range(r % 2, g.cols, 2):
            cellrect(d, g, tones[i - 1], c, r, 1, 1)


def draw_clouds(d, g, pal, which):
    colour = pal["cloud"]
    for fx, fy, kind in CLOUDS:
        if kind != which:
            continue
        rows = artlib.load("cloud_%s.txt" % kind)
        for x, y, w, _ in artlib.runs(rows):
            cellrect(d, g, colour, int(fx * g.cols) + x, int(fy * g.rows) + y, w, 1)


def draw_rope(d, g, wx, wy, ax, ay, palette, sag=4.0):
    """The rope between the two harnesses: a sagging curve with a slow wave
    along it, lit every third cell so it reads as twisted rather than drawn."""
    steps = abs(wx - ax) * 3
    prev = None
    for i in range(steps + 1):
        t = i / steps
        x = wx + (ax - wx) * t + ROPE_WAVE[i % len(ROPE_WAVE)]
        y = wy + (ay - wy) * t + sag * math.sin(math.pi * t)
        cell = (int(round(x)), int(round(y)))
        if cell == prev:
            continue
        prev = cell
        cellrect(d, g, palette[13 if i % 3 == 0 else 12], cell[0], cell[1], 1, 1)


# Mirrors Palette.sprite(): 2 and 3 follow the jacket, 12 and 13 the rope.
def palette_of(jacket, rope=0x4A7FD8):
    pal = list(artlib.PALETTE)
    pal[2] = jacket
    pal[3] = darken(jacket)
    pal[12] = rope
    pal[13] = darken(rope, 1.5)
    return pal


def render(size, phase, progress, clock="10:24", date="TUE 16 DEC",
           height=None, shape="round", frame=0, jacket=JACKET, rope=ROPE,
           clock_colour=None, left="18*", right="7842", moon_days=None,
           partner=False):
    g = Grid(size, height or size)
    clock_colour = jacket if clock_colour is None else clock_colour
    if moon_days is None:
        ref = datetime.datetime(2000, 1, 6, 18, 14, tzinfo=datetime.timezone.utc)
        moon_days = (datetime.datetime.now(datetime.timezone.utc) - ref).days
    pal = PHASES[phase]
    h = height or size
    img = Image.new("RGBA", (size, h), rgb(pal["sky"][0]))
    d = ImageDraw.Draw(img)
    draw_sky(d, g, pal)

    if phase == "night":
        for i in range(0, len(STARS), 2):
            # Out one frame in three, each on its own offset.
            if (frame + i // 2) % 3 == 0:
                continue
            cellrect(d, g, 0xC8D4E4, STARS[i] * g.cols // 100, STARS[i + 1] * g.rows // 100, 1, 1)

    # Drawn before the mountain, so it rises out of the skyline and sets
    # behind it, and never crosses the digits.
    draw_clouds(d, g, pal, "a")
    draw_clouds(d, g, pal, "b")

    far = artlib.load_profile("ridge_far.txt")
    main = artlib.load_profile("ridge_main.txt")
    summit_x = min(main, key=lambda pt: pt[1])[0]

    ax = 0.14 + 0.72 * progress
    ay = 0.445 - 0.050 * (1.0 - (2.0 * progress - 1.0) ** 2)
    if abs(ax - summit_x) > 0.09:
        if phase == "night":
            shape, mirrored = artlib.moon_phase(moon_days)
            body = artlib.load(artlib.MOON_SHAPES[shape]) if shape is not None else None
        else:
            body, mirrored = artlib.load("sun.txt"), False
        if body is not None:
            bw, bh = artlib.size(body)
            runs = artlib.runs(body)
            if mirrored:
                runs = [(bw - x - w, y, w, c) for x, y, w, c in runs]
            draw_sprite(d, g, runs, int(ax * g.cols) - bw // 2,
                        int(ay * g.rows) - bh // 2, palette_of(jacket, rope))

    for c in range(g.cols):
        r = g.ridge(far, c)
        cellrect(d, g, pal["far"], c, r, 1, g.rows - r)

    summit_col = int(summit_x * g.cols)
    summit_row = g.ridge(main, summit_col)
    for c in range(g.cols):
        r = g.ridge(main, c)
        cellrect(d, g, pal["shade"], c, r, 1, g.rows - r)
        # One lit cell along the ridge line: the sun catching the edge.
        cellrect(d, g, pal["snow"], c, r, 1, 1)

    # Sunlit rock first, then snow and ice over it.
    for char, colour in (("L", pal["lit"]), ("W", pal["snow"])):
        mask, mw, mh = artlib.load_mask("face_mask.txt", char)
        for mx, my, mrun in mask:
            c0 = mx * g.cols // mw
            c1 = (mx + mrun) * g.cols // mw
            r0 = g.band_top + my * g.band_rows // mh
            r1 = g.band_top + (my + 1) * g.band_rows // mh
            cellrect(d, g, colour, c0, r0, max(1, c1 - c0), max(1, r1 - r0))

    pine = artlib.load("pine.txt")
    pine_runs = artlib.runs(pine)
    ph = len(pine)
    floor_row = int(GROUND * g.rows)
    for i, fx in enumerate(PINES):
        base = floor_row + (i % 3) - 1
        for x, y, w, _ in pine_runs:
            cellrect(d, g, 0x101A18, int(fx * g.cols) + x, base - ph + y, w, 1)

    cellrect(d, g, 0x0E1216, 0, floor_row, g.cols, g.rows - floor_row)
    cellrect(d, g, darken(pal["shade"], 0.7), 0, floor_row, g.cols, 1)

    palette = palette_of(jacket, rope)

    # Anchored on the pole column so the flag meets the rock.
    flag = artlib.load("flag_%d.txt" % (frame % 3))
    fw, fh = artlib.size(flag)
    draw_sprite(d, g, artlib.runs(flag), summit_col - 1,
                g.ridge(main, summit_col) - fh + 1, palette)

    banner = artlib.load("banner.txt")
    bh = len(banner)
    for x, y, w, _ in artlib.runs(banner):
        cellrect(d, g, pal["cloud"], summit_col + 1 + x,
                 g.ridge(main, summit_col) - bh - 1 + y, w, 1)

    climber = artlib.load("climber_climb.txt" if progress >= CLIMB_FROM
                          else "climber_walk.txt")
    cw, ch = artlib.size(climber)
    fx = START_X + (summit_x - START_X - 0.05) * progress
    col = int(fx * g.cols)

    # On the steep ground he is on a rope, and a rope has two ends: the second
    # on the partner below, in a darker shade of the same jacket.
    if progress >= CLIMB_FROM and partner:
        partner_col = col - ROPE_SPAN
        second = list(palette)
        second[2] = darken(palette[2], 0.6)
        second[3] = darken(second[2])
        follower = artlib.load("climber_walk.txt")
        fw, fh = artlib.size(follower)
        draw_sprite(d, g, artlib.runs(follower), partner_col - fw // 2,
                    g.ridge(main, partner_col) - fh + 1, second)
        draw_rope(d, g, col + 1, g.ridge(main, col) - 9,
                  partner_col + 1, g.ridge(main, partner_col) - 9, palette)

    draw_sprite(d, g, artlib.runs(climber), col - cw // 2,
                g.ridge(main, col) - ch + 1, palette)

    big = artlib.load_font("font_big.txt")
    small = artlib.load_font("font_small.txt")
    shadow = darken(clock_colour, 0.35)

    date_row = int(g.rows * 0.09)
    clock_row = date_row + artlib.font_height(small) + 2
    row = clock_row + artlib.font_height(big) + 4

    centred_text(d, g, small, date, date_row, TEXT_DIM)
    centred_text(d, g, big, clock, clock_row, clock_colour, shadow)
    if left:
        draw_text(d, g, small, left, int(g.cols * 0.20), row, TEXT_DIM)
    if right:
        w = text_width(small, right)
        draw_text(d, g, small, right, int(g.cols * 0.80) - w, row, TEXT_DIM)
    centred_text(d, g, small, "85%", int(g.rows * 0.915), TEXT_DIM)

    if shape != "round":
        return img
    mask = Image.new("L", (size, h), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, size - 1, h - 1], fill=255)
    out = Image.new("RGBA", (size, h), (18, 18, 18, 255))
    out.paste(img, (0, 0), mask)
    return out


SHOTS = [
    ("0730-dawn",  "dawn",  0.04, "07:30", "TUE 16 DEC"),
    ("1030-day",   "day",   0.28, "10:30", "TUE 16 DEC"),
    ("1430-day",   "day",   0.55, "14:30", "TUE 16 DEC"),
    ("1904-dusk",  "dusk",  0.92, "19:04", "TUE 16 DEC"),
    ("2210-night", "night", 1.00, "22:10", "TUE 16 DEC"),
]


def animate(size, phase, progress, clock, date, frames=9):
    """A GIF of what the face does in the seconds after a wrist raise."""
    return [render(size, phase, progress, clock, date, frame=f) for f in range(frames)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=390)
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    outdir = ROOT / "preview" if args.out is None else pathlib.Path(args.out)
    outdir.mkdir(parents=True, exist_ok=True)

    frames = []
    for name, phase, p, clock, date in SHOTS:
        img = render(args.size, phase, p, clock, date)
        img.save(outdir / ("%s-%d.png" % (name, args.size)))
        frames.append(img)

    sheet = Image.new("RGBA", (args.size * len(frames), args.size), (18, 18, 18, 255))
    for i, f in enumerate(frames):
        sheet.paste(f, (i * args.size, 0))
    sheet.save(outdir / ("contact-%d.png" % args.size))
    print("wrote", outdir / ("contact-%d.png" % args.size))

    for name, phase, p, clock, date in (("night", "night", 1.0, "22:10", "TUE 16 DEC"),
                                        ("day", "day", 0.55, "14:30", "TUE 16 DEC")):
        gif = animate(args.size, phase, p, clock, date)
        path = outdir / ("awake-%s-%d.gif" % (name, args.size))
        gif[0].convert("P").save(path, save_all=True,
                                 append_images=[f.convert("P") for f in gif[1:]],
                                 duration=450, loop=0)
        print("wrote", path)


if __name__ == "__main__":
    main()
