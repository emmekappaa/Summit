#!/usr/bin/env python3
"""Render the watch face, to iterate on the art without the Connect IQ
simulator. Needs nothing but Pillow.

This repeats the layout, timing and colour constants out of source/, and
tools/check_sync.py is what stops the two copies drifting apart -- run it
after changing anything here or there.

    python3 tools/preview.py                 # the day, and the wake GIFs
    python3 tools/preview.py --poses         # one panel per climber pose
    python3 tools/preview.py --weather       # one still and one GIF per sky
    python3 tools/preview.py --settings      # one panel per settings combination
    python3 tools/preview.py --weather --lite    # as a (:lite) device draws it
    python3 tools/preview.py --size 240      # any of the above, smaller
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
SUMMIT_FROM = 0.97           # past this he has topped out and stands on it
SUMMIT_STANCE = 4            # cells left of the summit he settles
SUMMIT_SEAT = 22             # which row of the seated sprite is his seat
ROPE_SPAN = 18            # cells between the two climbers
GROUND = 0.885            # valley floor: the dark strip the data sits on

# Muted alpine palettes, one per phase. The sky is black at every hour and in
# every weather: on an AMOLED those pixels are off, which is both the look and
# the power budget. The hour shows in the rock, the clouds and whether the sun
# or the moon is up.
SKY = 0x000000
PHASES = {
    # The rock is one palette at every hour and only its brightness changes:
    # 100% by day, 84 at dawn, 80 at dusk, 52 at night. Tinting it per phase
    # made the Matterhorn turn mauve at dawn.
    "dawn":  dict(cloud=0x6B3A48,
                  far=0x23282F, lit=0x5C666B, shade=0x3B4249, snow=0xC2C7CB),
    "day":   dict(cloud=0x2E5464,
                  far=0x2A3038, lit=0x6E7A80, shade=0x474F57, snow=0xE8EEF2),
    "dusk":  dict(cloud=0x5E2A3C,
                  far=0x21262C, lit=0x586166, shade=0x383F45, snow=0xB9BEC1),
    "night": dict(cloud=0x1A2838,
                  far=0x15181D, lit=0x393F42, shade=0x24292D, snow=0x787B7D),
}
CLOUDS = [(0.06, 0.05, "a"), (0.62, 0.03, "b"), (0.30, 0.23, "b"), (0.72, 0.30, "a")]
# A second deck, drawn on top of the first once the sky closes in.
DECK = [(0.18, 0.09, "b"), (0.46, 0.16, "a"), (0.78, 0.06, "b"),
        (0.02, 0.21, "a"), (0.60, 0.27, "b"), (0.34, 0.33, "a")]
# Where precipitation falls, x and y as percentages of the grid.
DROPS = [4,3, 13,27, 21,11, 29,41, 37,19, 45,52, 53,7, 61,34,
         69,23, 77,46, 85,14, 93,31, 9,58, 41,66, 73,61, 25,74,
         57,80, 89,70]
BOLT = [0, 1, 1, 0, 2, 2, 1, 1, 3]
# A cloud bank sitting on the lower face.
FOG = [(-0.04, 0.60), (0.14, 0.64), (0.32, 0.61),
       (0.50, 0.65), (0.68, 0.62), (0.86, 0.66)]
# Wisps above the bank, so its top edge is ragged rather than straight.
WISPS = [(0.08, 0.56), (0.38, 0.57), (0.62, 0.55), (0.88, 0.58)]
OVERCAST = 0x3C444C       # the grey a clouded scene washes toward
RAIN = 0x7FA8C8
SNOWFALL = 0xE8F0F4
BOLT_COLOUR = 0xFFF4C0
# How far each sky washes the phase palette toward grey, in percent.
DAMPING = {"clear": 0, "cloudy": 10, "overcast": 28, "snow": 30,
           "sleet": 38, "fog": 45, "rain": 45, "storm": 55}
# Skies thick enough to hide the sun, the moon and the stars.
CLOSED_IN = {"overcast", "rain", "snow", "sleet", "storm", "fog"}
PINES = [0.04, 0.10, 0.15, 0.21, 0.74, 0.79, 0.85, 0.91, 0.96]
JACKET = 0xE89A5C         # peach, the default of twelve
ROPE = 0x4A7FD8
TEXT_DIM = 0x9AA6AE
STARS = [8,6, 17,12, 26,4, 34,16, 43,9, 58,5, 66,14, 74,7, 88,11, 94,20, 12,22, 50,18,
         21,30, 39,27, 62,33, 81,24, 97,34, 3,15, 71,20, 29,8, 54,26, 85,31]
STAR_DIM = 0x5A6878
BATTERY = 0xA8C8B4
BATTERY_LOW = 0xE05A4A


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


def lerp_colour(a, b, t):
    out = 0
    for shift in (16, 8, 0):
        ca = (a >> shift) & 0xFF
        cb = (b >> shift) & 0xFF
        out |= int(ca + (cb - ca) * t) << shift
    return out


def draw_sky(d, g, pal):
    """One flat black fill: on an AMOLED those pixels are off, and it leaves
    the mountain as the only thing on screen carrying colour."""
    cellrect(d, g, SKY, 0, 0, g.cols, g.rows)


def draw_clouds(d, g, colour, clouds):
    for fx, fy, kind in clouds:
        rows = artlib.load("cloud_%s.txt" % kind)
        for x, y, w, _ in artlib.runs(rows):
            cellrect(d, g, colour, int(fx * g.cols) + x, int(fy * g.rows) + y, w, 1)


def damp_phase(pal, percent):
    """Cloud flattens a scene: less colour, and less contrast between lit and
    shaded rock. The sky is not in here at all — it stays black, so weather can
    never turn the backdrop grey. Mirrors Palette.damp()."""
    if percent == 0:
        return pal
    out = dict(pal)
    out["cloud"] = lerp_colour(pal["cloud"], OVERCAST, percent / 100.0)
    for key in ("far", "lit", "shade", "snow"):
        out[key] = darken(lerp_colour(pal[key], OVERCAST, (percent // 3) / 100.0),
                          (100 - percent // 3) / 100.0)
    return out


# The wake window, mirroring SummitView and Scene. Every stepped period is a
# multiple of the frame period, so a step always lands on a frame boundary.
FRAME_MS = 50
STAR_MS = 200
FLAG_MS = 300
BEAT_MS = 400
DRIFT_MS = 150
BOLT_MS = 150
BOLT_CYCLE_MS = 1350
LIT_SLOPE = 3


def draw_drops(d, g, t, rate, phase, flakes, first=0, step=1):
    """Snow falls as single drifting cells, rain as three-cell streaks.

    `rate` is percent of the screen height per second, `phase` offsets one
    curtain from the next, and `first`/`step` thin a curtain to every step'th
    drop so two rain curtains do not fill every column. Mirrors
    Scene.drawDrops.
    """
    colour = SNOWFALL if flakes else RAIN
    h = 1 if flakes else 3
    fall = phase + t * rate // 1000
    drift = phase + t // DRIFT_MS
    for i in range(first * 2, len(DROPS), step * 2):
        x = DROPS[i] * g.cols // 100
        if flakes:
            x += ((drift + i) % 3) - 1
        y = ((DROPS[i + 1] + fall) % 100) * g.rows // 100
        cellrect(d, g, colour, x, y, 1, h)


def draw_fog(d, g, pal):
    """Cloud sitting on the face: the wide cloud sprite repeated across the
    lower mountain, with smaller ones scattered above so the bank has a ragged
    top rather than a straight edge."""
    colour = darken(pal["cloud"], 1.35)
    draw_clouds(d, g, colour, [(fx, fy, "a") for fx, fy in FOG])
    draw_clouds(d, g, colour, [(fx, fy, "b") for fx, fy in WISPS])


def draw_weather(d, g, pal, sky, t):
    """Drawn last, so it falls in front of the mountain and the climber."""
    if sky == "fog":
        draw_fog(d, g, pal)
    elif sky in ("rain", "storm"):
        draw_drops(d, g, t, 93, 0, False, 0, 2)
        draw_drops(d, g, t, 93, 37, False, 1, 2)
        if sky == "storm":
            draw_drops(d, g, t, 93, 74, False, 0, 2)
            # A window of time, not one step of a counter: see Scene.drawBolt.
            if t >= BOLT_MS and t % BOLT_CYCLE_MS < BOLT_MS:
                col = int(0.5235 * g.cols) - 16
                row = int(0.30 * g.rows)
                for i, dx in enumerate(BOLT):
                    cellrect(d, g, BOLT_COLOUR, col + dx, row + i * 2, 1, 2)
    elif sky == "snow":
        draw_drops(d, g, t, 29, 0, True)
        draw_drops(d, g, t, 36, 37, True)
    elif sky == "sleet":
        draw_drops(d, g, t, 57, 0, True)
        draw_drops(d, g, t, 79, 50, False, 1, 2)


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


def ease(t, start, span):
    """How far an element is into its entrance, 0 to 100, measured in
    milliseconds. Mirrors SummitView.ease()."""
    if t is None:
        return 100
    t = t - start
    if t <= 0:
        return 0
    if t >= span:
        return 100
    left = 100 - t * 100 // span
    return 100 - left * left // 100


BATTERY_CELLS = 10
SEGMENT_W = BATTERY_CELLS * 3 - 1
BATTERY_OFF = 0x2A3038


def draw_segments(d, g, col, row, percent, entered):
    """Segments that light one at a time up to the real level, beside the
    percentage. Mirrors Scene.drawSegments()."""
    lit = BATTERY_CELLS * percent * entered // 10000
    on = BATTERY_LOW if percent <= 15 else BATTERY
    for i in range(BATTERY_CELLS):
        cellrect(d, g, on if i < lit else BATTERY_OFF, col + i * 3, row, 2, 3)


def render(size, phase, progress, clock="10:24", date="TUE 16 DEC",
           height=None, shape="round", t=0, jacket=JACKET, rope=ROPE,
           clock_colour=None, left="18*", right="7842", moon_days=None,
           partner=False, sky="clear", detail=True, entered=True):
    if entered:
        t = None
    g = Grid(size, height or size)
    clock_colour = jacket if clock_colour is None else clock_colour
    if moon_days is None:
        ref = datetime.datetime(2000, 1, 6, 18, 14, tzinfo=datetime.timezone.utc)
        moon_days = (datetime.datetime.now(datetime.timezone.utc) - ref).days
    # Everything that moves is a function of the milliseconds since the wrist
    # came up, so the motion keeps its speed whatever rate the watch manages.
    elapsed = 0 if t is None else t
    pal = damp_phase(PHASES[phase], DAMPING[sky])
    closed = sky in CLOSED_IN
    h = height or size
    img = Image.new("RGBA", (size, h), rgb(SKY))
    d = ImageDraw.Draw(img)
    draw_sky(d, g, pal)

    if phase == "night" and not closed:
        # Each star runs its own four-step cycle: out, dim, bright, dim. On
        # different offsets, so the sky shimmers instead of blinking in step.
        for i in range(0, len(STARS), 2):
            step = (elapsed // STAR_MS + i) % 4
            if step == 0:
                continue
            cellrect(d, g, 0xC8D4E4 if step == 2 else STAR_DIM,
                     STARS[i] * g.cols // 100, STARS[i + 1] * g.rows // 100, 1, 1)

    # Drawn before the mountain, so it rises out of the skyline and sets
    # behind it, and never crosses the digits.
    draw_clouds(d, g, pal["cloud"], CLOUDS if sky != "clear" else CLOUDS[:2])
    if closed:
        draw_clouds(d, g, darken(pal["cloud"], 1.18), DECK)

    far = artlib.load_profile("ridge_far.txt")
    main = artlib.load_profile("ridge_main.txt")
    summit_x = min(main, key=lambda pt: pt[1])[0]

    ax = 0.14 + 0.72 * progress
    ay = 0.445 - 0.050 * (1.0 - (2.0 * progress - 1.0) ** 2)
    if abs(ax - summit_x) > 0.09 and not closed:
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

    # Sunlit rock first, then snow and ice over it. Devices with a tight budget
    # get the `(:lite)` build instead: no mask, but the snow cap and the lit
    # east face off the ridge array, which is what keeps the Matterhorn from
    # reading as a grey lump. Mirrors Scene.paintFaceDetail in both variants.
    if detail:
        for char, colour in (("L", pal["lit"]), ("W", pal["snow"])):
            mask, mw, mh = artlib.load_mask("face_mask.txt", char)
            for mx, my, mrun in mask:
                c0 = mx * g.cols // mw
                c1 = (mx + mrun) * g.cols // mw
                r0 = g.band_top + my * g.band_rows // mh
                r1 = g.band_top + (my + 1) * g.band_rows // mh
                cellrect(d, g, colour, c0, r0, max(1, c1 - c0), max(1, r1 - r0))
    else:
        snowline = summit_row + g.band_rows * 28 // 100
        for c in range(summit_col, g.cols):
            r = g.ridge(main, c)
            limit = summit_row + (c - summit_col) * LIT_SLOPE
            if r >= limit:
                continue
            cellrect(d, g, pal["lit"], c, r, 1, limit - r)
        for c in range(g.cols):
            r = g.ridge(main, c)
            if r >= snowline:
                continue
            depth = max(1, (snowline - r) * 3 // 4 + (c % 3))
            cellrect(d, g, pal["snow"], c, r, 1, depth)

    pine = artlib.load("pine.txt")
    pine_runs = artlib.runs(pine)
    ph = len(pine)
    floor_row = int(GROUND * g.rows)
    for i, fx in enumerate(PINES):
        base = floor_row + (i % 3) - 1
        for x, y, w, _ in pine_runs:
            cellrect(d, g, 0x101A18, int(fx * g.cols) + x, base - ph + y, w, 1)

    cellrect(d, g, 0x000000, 0, floor_row, g.cols, g.rows - floor_row)
    cellrect(d, g, darken(pal["shade"], 0.7), 0, floor_row, g.cols, 1)

    palette = palette_of(jacket, rope)

    # Anchored on the pole column so the flag meets the rock.
    flag = artlib.load("flag_%d.txt" % ((elapsed // FLAG_MS) % 3))
    fw, fh = artlib.size(flag)
    draw_sprite(d, g, artlib.runs(flag), summit_col - 1,
                g.ridge(main, summit_col) - fh + 1, palette)

    banner = artlib.load("banner.txt")
    bh = len(banner)
    for x, y, w, _ in artlib.runs(banner):
        cellrect(d, g, pal["cloud"], summit_col + 1 + x,
                 g.ridge(main, summit_col) - bh - 1 + y, w, 1)

    # On the steep ground he swings the axe; on the approach he bobs with his
    # stride. Frame zero is the resting pose.
    beat = (elapsed // BEAT_MS) % 2
    climbing = progress >= CLIMB_FROM
    topped = progress >= SUMMIT_FROM
    if topped:
        # Topped out: the pose holds, so no beat.
        climber = artlib.load("climber_summit.txt")
    elif climbing:
        climber = artlib.load("climber_swing.txt" if beat else "climber_climb.txt")
    else:
        climber = artlib.load("climber_walk.txt")
    lift = 0 if climbing else beat
    cw, ch = artlib.size(climber)
    if topped:
        col = summit_col - SUMMIT_STANCE
    else:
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

    # Seated, he is placed by his seat rather than by his feet, so his boots
    # hang below the ridge. Mirrors Scene.drawClimber.
    if topped:
        row = g.ridge(main, col) - SUMMIT_SEAT
    else:
        row = g.ridge(main, col) - ch + 1 - lift
    draw_sprite(d, g, artlib.runs(climber), col - cw // 2, row, palette)

    draw_weather(d, g, pal, sky, elapsed)

    big = artlib.load_font("font_big.txt")
    small = artlib.load_font("font_small.txt")
    shadow = darken(clock_colour, 0.35)

    date_row = int(g.rows * 0.09)
    clock_row = date_row + artlib.font_height(small) + 2
    row = clock_row + artlib.font_height(big) + 4

    # The wake-up, in under a second: the clock settles down into place, the
    # date follows it, the fields come in from their edges and the battery
    # lights up a segment at a time.
    clock_in = ease(t, 0, 420)
    date_in = ease(t, 120, 360)
    field_in = ease(t, 220, 380)

    centred_text(d, g, big, clock, clock_row - 5 * (100 - clock_in) // 100,
                 clock_colour, shadow)
    if date_in > 0:
        centred_text(d, g, small, date, date_row - 4 * (100 - date_in) // 100, TEXT_DIM)
    if field_in > 0:
        slide = 8 * (100 - field_in) // 100
        if left:
            draw_text(d, g, small, left, int(g.cols * 0.20) - slide, row, TEXT_DIM)
        if right:
            w = text_width(small, right)
            draw_text(d, g, small, right, int(g.cols * 0.80) - w + slide, row, TEXT_DIM)
    # Segments and percentage centred as one group.
    batt_text = "85%"
    tw = text_width(small, batt_text)
    c0 = (g.cols - (SEGMENT_W + 4 + tw)) // 2
    batt_row = int(g.rows * 0.905)
    draw_segments(d, g, c0, batt_row + 2, 85, ease(t, 260, 560))
    draw_text(d, g, small, batt_text, c0 + SEGMENT_W + 4, batt_row, TEXT_DIM)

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

# Palette.COLOURS, the one list the jacket, rope and clock settings all draw
# from. Checked against Palette.mc by tools/check_sync.py.
COLOURS = [0xE89A5C, 0xE8E0CC, 0x8FB89A, 0x7FB0C8, 0xE8A0B0, 0xB0A0D8,
           0xD8C890, 0xFFFFFF, 0xE05A4A, 0x5AC8A0, 0x4A7FD8, 0xF0D040]
PEACH, CREAM, SAGE, SKY_BLUE, ROSE, LILAC = COLOURS[:6]
SAND, WHITE, RED, MINT, BLUE, GOLD = COLOURS[6:]

# What the settings do, one panel each: the defaults, then a partner on the
# rope, then the other two data fields, then a different colour for all three
# of the jacket, rope and clock.
SETTINGS_SHOTS = [
    dict(name="default", progress=0.30, jacket=PEACH, rope=BLUE,
         clock_colour=PEACH, left="18*", right="7842"),
    dict(name="partner", progress=0.58, jacket=SKY_BLUE, rope=RED,
         clock_colour=WHITE, left="72", right="5.9", partner=True),
    dict(name="fields", progress=0.72, jacket=SAGE, rope=MINT,
         clock_colour=GOLD, left="12F", right="420C"),
    dict(name="colours", progress=0.88, jacket=ROSE, rope=LILAC,
         clock_colour=LILAC, left=None, right="85%"),
]


# The wake window as the watch plays it: one fixed rate throughout, sampled on
# the frame boundaries the watch itself draws on.
AWAKE_MS = [t for t in range(0, 4000, FRAME_MS)]

# GIFs cannot hold 20fps -- most viewers clamp anything under 20ms a frame to
# 100ms and the animation then plays at a fifth speed -- so the preview is
# written at every GIF_EVERY'th frame and held for that many frame periods,
# which is real time. 100ms a frame is the fastest a GIF reliably plays.
GIF_EVERY = 100 // FRAME_MS
GIF_MS = FRAME_MS * GIF_EVERY


def animate(size, phase, progress, clock, date, sky="clear", detail=True):
    """A GIF of what the face does in the seconds after a wrist raise."""
    return [render(size, phase, progress, clock, date, t=t, sky=sky,
                   detail=detail, entered=False)
            for t in AWAKE_MS[::GIF_EVERY]]


# The three poses, each at a progress that selects it: the approach, the face,
# and the summit.
# The summit shot sits just inside dusk rather than at 1.0: past sunset the
# phase is :night, and this is about showing the pose, not the dark.
POSE_SHOTS = [
    ("walk", 0.18, "09:10"),
    ("climb", 0.62, "15:20"),
    ("summit", 0.99, "20:40"),
]


# One per state the forecast can put the scene in.
WEATHER_SHOTS = [
    ("clear", "day", 0.55), ("cloudy", "day", 0.55), ("overcast", "day", 0.55),
    ("fog", "day", 0.40), ("rain", "day", 0.55), ("sleet", "dusk", 0.88),
    ("snow", "day", 0.30), ("storm", "dusk", 0.90),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=390)
    ap.add_argument("--out", default=None)
    ap.add_argument("--lite", action="store_true",
                    help="render as the (:lite) devices do, without the shading mask")
    ap.add_argument("--weather", action="store_true",
                    help="render one still and one GIF per weather state")
    ap.add_argument("--settings", action="store_true",
                    help="render one panel per settings combination")
    ap.add_argument("--poses", action="store_true",
                    help="render one panel per climber pose")
    args = ap.parse_args()

    outdir = ROOT / "preview" if args.out is None else pathlib.Path(args.out)
    outdir.mkdir(parents=True, exist_ok=True)

    if args.poses:
        tiles = []
        for name, progress, clock in POSE_SHOTS:
            phase = "dusk" if progress > 0.88 else "day"
            img = render(args.size, phase, progress, clock, "TUE 16 DEC")
            img.save(outdir / ("pose-%s-%d.png" % (name, args.size)))
            tiles.append(img)
        sheet = Image.new("RGBA", (args.size * len(tiles), args.size),
                          (18, 18, 18, 255))
        for i, t in enumerate(tiles):
            sheet.paste(t, (i * args.size, 0))
        path = outdir / ("pose-contact-%d.png" % args.size)
        sheet.save(path)
        print("wrote", path)
        return

    if args.settings:
        tiles = []
        for shot in SETTINGS_SHOTS:
            opts = dict(shot)
            name = opts.pop("name")
            img = render(args.size, "day", opts.pop("progress"), "10:24",
                         "THU 18 DEC", **opts)
            img.save(outdir / ("settings-%s-%d.png" % (name, args.size)))
            tiles.append(img)
        sheet = Image.new("RGBA", (args.size * len(tiles), args.size),
                          (18, 18, 18, 255))
        for i, t in enumerate(tiles):
            sheet.paste(t, (i * args.size, 0))
        path = outdir / ("settings-contact-%d.png" % args.size)
        sheet.save(path)
        print("wrote", path)
        return

    if args.weather:
        tiles = []
        for sky, phase, p in WEATHER_SHOTS:
            img = render(args.size, phase, p, "14:30", "TUE 16 DEC", sky=sky,
                         detail=not args.lite)
            img.save(outdir / ("weather-%s-%d.png" % (sky, args.size)))
            tiles.append(img)
            gif = animate(args.size, phase, p, "14:30", "TUE 16 DEC", sky=sky,
                          detail=not args.lite)
            gif[0].convert("P").save(outdir / ("weather-%s-%d.gif" % (sky, args.size)),
                                     save_all=True,
                                     append_images=[f.convert("P") for f in gif[1:]],
                                     duration=GIF_MS, loop=0)
        cols = 4
        rows = -(-len(tiles) // cols)
        sheet = Image.new("RGBA", (args.size * cols, args.size * rows), (18, 18, 18, 255))
        for i, t in enumerate(tiles):
            sheet.paste(t, ((i % cols) * args.size, (i // cols) * args.size))
        path = outdir / ("weather-contact-%d.png" % args.size)
        sheet.save(path)
        print("wrote", path)
        return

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
                                 duration=GIF_MS, loop=0)
        print("wrote", path)


if __name__ == "__main__":
    main()
