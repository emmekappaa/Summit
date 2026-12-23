#!/usr/bin/env python3
"""Check that the Python preview still mirrors the Monkey C it stands in for.

preview.py and aod_check.py draw the watch face on a laptop so the art can be
iterated on without the simulator. They do that by repeating the layout, timing
and colour constants from source/, and nothing but this script stops the two
from drifting apart -- at which point the previews in docs/ stop being evidence
of anything.

    python3 tools/check_sync.py
"""
import re
import sys

from PIL import Image

import aod_check
import artlib
import gen_art
import preview
from artlib import ROOT

SCENE = (ROOT / "source" / "Scene.mc").read_text()
PALETTE = (ROOT / "source" / "Palette.mc").read_text()
VIEW = (ROOT / "source" / "SummitView.mc").read_text()


def const(text, name):
    """The value of `const NAME = ...;`, as a Python literal."""
    m = re.search(r"const\s+%s\s*=\s*(.+?);" % re.escape(name), text, re.S)
    if m is None:
        raise KeyError(name)
    body = m.group(1).strip()
    body = re.sub(r"//.*", "", body)
    if body.startswith("["):
        return [int(v, 0) for v in re.findall(r"-?\b(?:0x[0-9A-Fa-f]+|\d+)\b", body)]
    return int(body, 0) if re.fullmatch(r"-?(0x[0-9A-Fa-f]+|\d+)", body) else float(body)


def flat(pairs, *scales):
    """[(a, b), ...] -> [a*s0, b*s1, ...], the form Scene.mc stores them in."""
    out = []
    for row in pairs:
        out += [int(round(v * s)) for v, s in zip(row, scales)]
    return out


class Check:
    def __init__(self):
        self.bad = []

    def eq(self, what, source, mirror):
        """`source` is whatever source/ says; `mirror` the Python copy of it."""
        if source != mirror:
            self.bad.append("%s: source/ says %r, the Python mirror says %r"
                            % (what, source, mirror))


def main():
    c = Check()

    # Layout.
    c.eq("BASE_CELLS", const(SCENE, "BASE_CELLS"), preview.BASE_CELLS)
    c.eq("BAND_TOP", const(SCENE, "BAND_TOP"), preview.BAND_TOP)
    c.eq("START_X", const(SCENE, "START_X"), preview.START_X)
    c.eq("CLIMB_FROM", const(SCENE, "CLIMB_FROM"), preview.CLIMB_FROM)
    c.eq("SUMMIT_FROM", const(SCENE, "SUMMIT_FROM"), preview.SUMMIT_FROM)
    c.eq("SUMMIT_STANCE", const(SCENE, "SUMMIT_STANCE"), preview.SUMMIT_STANCE)
    c.eq("SUMMIT_SEAT", const(SCENE, "SUMMIT_SEAT"), preview.SUMMIT_SEAT)
    c.eq("GROUND", const(SCENE, "GROUND"), preview.GROUND)
    c.eq("ROPE_SPAN", const(SCENE, "ROPE_SPAN"), preview.ROPE_SPAN)
    c.eq("LIT_SLOPE", const(SCENE, "LIT_SLOPE"), preview.LIT_SLOPE)

    # Timing. Every stepped period must stay a multiple of the frame period,
    # or a step lands on a frame boundary only some of the time and the
    # animation reads as stutter.
    frame = const(VIEW, "FRAME_MS")
    c.eq("FRAME_MS", frame, preview.FRAME_MS)
    for name in ("STAR_MS", "FLAG_MS", "BEAT_MS", "DRIFT_MS", "BOLT_MS",
                 "BOLT_CYCLE_MS"):
        mc = const(SCENE, name)
        c.eq(name, mc, getattr(preview, name))
        if mc % frame:
            c.bad.append("%s = %d is not a multiple of FRAME_MS = %d"
                         % (name, mc, frame))

    # Scatters.
    c.eq("DROPS", const(SCENE, "DROPS"), preview.DROPS)
    c.eq("BOLT", const(SCENE, "BOLT"), preview.BOLT)
    c.eq("STARS", const(SCENE, "STARS"), preview.STARS)
    c.eq("ROPE_WAVE", const(SCENE, "ROPE_WAVE"), preview.ROPE_WAVE)
    c.eq("PINES", const(SCENE, "PINES"),
         [int(round(p * 100)) for p in preview.PINES])
    c.eq("FOG", const(SCENE, "FOG"), flat(preview.FOG, 100, 100))
    c.eq("WISPS", const(SCENE, "WISPS"), flat(preview.WISPS, 100, 100))
    kind = {"a": 0, "b": 1}
    c.eq("CLOUDS", const(SCENE, "CLOUDS"),
         flat([(x, y, kind[k]) for x, y, k in preview.CLOUDS], 100, 100, 1))
    c.eq("DECK", const(SCENE, "DECK"),
         flat([(x, y, kind[k]) for x, y, k in preview.DECK], 100, 100, 1))

    # The phase palettes. These drifted apart once already, and because the
    # previews are the only place anyone sees the face before flashing it, the
    # drift was invisible: docs/ showed a grey Matterhorn and the watch drew a
    # mauve one.
    for name in ("DAWN", "DAY", "DUSK", "NIGHT"):
        py = preview.PHASES[name.lower()]
        c.eq("Palette.%s" % name, const(PALETTE, name),
             [py["cloud"], py["far"], py["lit"], py["shade"], py["snow"]])

    # The one list the jacket, rope and clock settings all choose from.
    c.eq("Palette.COLOURS", const(PALETTE, "COLOURS"), preview.COLOURS)

    # The sprite palette the art indexes into. art/PALETTE.txt says it is
    # mirrored in artlib.py and Palette.sprite(); this is what makes that true.
    # Positions 2, 3, 12 and 13 are the jacket and rope, filled in from the
    # settings at runtime, so only the fixed entries can be compared.
    body = re.search(r"function sprite\(jacket, rope\) \{\s*return \[(.*?)\];",
                     PALETTE, re.S).group(1)
    entries = [e.strip() for e in body.replace("\n", " ").split(",")]
    merged, depth = [], 0
    for e in entries:                      # scale(jacket, 55, 100) has commas
        if depth:
            merged[-1] += "," + e
        else:
            merged.append(e)
        depth += e.count("(") - e.count(")")
    c.eq("sprite palette size", len(merged), len(artlib.PALETTE))
    for i, e in enumerate(merged):
        if re.fullmatch(r"0x[0-9A-Fa-f]+", e):
            c.eq("sprite palette[%d]" % i, int(e, 16), artlib.PALETTE[i])

    # And the characters the art is written in, against the key beside it.
    key = (ROOT / "art" / "PALETTE.txt").read_text()
    documented = {ch: int(n) for ch, n in re.findall(r"(\S)\s+(\d+)\s", key)}
    c.eq("art/PALETTE.txt characters", documented, artlib.CHARS)

    # The launcher icon is painted from the palette by gen_art.py, but it is a
    # committed PNG: change the palette without rerunning that and the icon is
    # quietly the old art, on the store listing and in the watch menu.
    icon = Image.open(ROOT / "resources" / "drawables" / "launcher_icon.png")
    allowed = set(gen_art.sprite_palette()) | {const(PALETTE, "SKY")}
    used = {(r << 16) | (g << 8) | b
            for _, (r, g, b, a) in icon.convert("RGBA").getcolors(4096) if a}
    stale = used - allowed
    if stale:
        c.bad.append("launcher_icon.png uses %s, which the current palette "
                     "does not -- rerun tools/gen_art.py"
                     % ", ".join("0x%06X" % v for v in sorted(stale)))
    c.eq("launcher icon size", (gen_art.ICON_SIZE, gen_art.ICON_SIZE), icon.size)

    # Weather colours and how hard each sky washes the palette out.
    for name, py in (("OVERCAST", "OVERCAST"), ("RAIN", "RAIN"),
                     ("SNOWFALL", "SNOWFALL"), ("BOLT", "BOLT_COLOUR"),
                     ("STAR_DIM", "STAR_DIM"), ("BATTERY", "BATTERY"),
                     ("BATTERY_LOW", "BATTERY_LOW"), ("TEXT", "TEXT_DIM")):
        c.eq("Palette.%s" % name, const(PALETTE, name), getattr(preview, py))

    sky = (ROOT / "source" / "Sky.mc").read_text()
    body = re.search(r"function damping\(sky\) \{(.*?)\n    \}", sky, re.S).group(1)
    damping = {}
    for test, value in re.findall(r"if \((.+?)\) \{ return (\d+); \}", body):
        for name in re.findall(r":(\w+)", test):
            damping[name] = int(value)
    for name, value in preview.DAMPING.items():
        if name == "clear":
            continue
        c.eq("Sky.damping(:%s)" % name, damping.get(name), value)

    closed = set(re.findall(r":(\w+)", re.search(
        r"function closedIn\(sky\) \{(.*?)\n    \}", sky, re.S).group(1)))
    c.eq("Sky.closedIn", closed, preview.CLOSED_IN)

    # The curtains each sky falls in: rate, phase, flakes, first, step. Only
    # the call sites -- the declarations name the parameters, not values.
    def curtains(text, call, skip):
        """`skip` drops the leading drawing-context arguments, which differ:
        drawDrops(dc, t, ...) against draw_drops(d, g, t, ...)."""
        out = []
        for args in re.findall(re.escape(call) + r"\(([^)]*)\)", text):
            parts = [a.strip().lower() for a in args.split(",")][skip:]
            if not parts or not parts[0].isdigit():
                continue                           # the declaration
            parts += ["0", "1"][len(parts) - 3:]   # first and step default
            out.append(", ".join(parts))
        return out

    c.eq("precipitation curtains", curtains(SCENE, "drawDrops", 2),
         curtains((ROOT / "tools" / "preview.py").read_text(), "draw_drops", 3))

    # Always-on jitter, which aod_check.py measures the burn-in numbers from.
    mc_jitter = const(VIEW, "AOD_JITTER")
    c.eq("AOD_JITTER", mc_jitter,
         [v for pair in aod_check.JITTER for v in pair])

    for line in c.bad:
        print("DRIFT", line)
    print("PASS" if not c.bad else "FAIL (%d)" % len(c.bad))
    return 1 if c.bad else 0


if __name__ == "__main__":
    sys.exit(main())
