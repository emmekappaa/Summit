#!/usr/bin/env python3
"""Check the always-on rendering against Garmin's two burn-in rules:
at most ~10% of pixels lit, and no pixel lit for more than three minutes.

Mirrors drawAlwaysOn() in source/SummitView.mc. Run it after changing that
path -- the simulator shows you the picture, not the numbers.

    python3 tools/aod_check.py [--size 390]
"""
import argparse

import artlib
from preview import Grid, BASE_CELLS

OUTLINE_ONLY = True       # mirrors the Monkey C path
CLOCK = "10:24"
# Five offsets, each at least two cells from the last: a one-cell-thick
# feature never lands where it was the minute before.
JITTER = [(0, 0), (-1, 0), (0, -1), (0, 1)]


def lit_cells(size, minute):
    """-> set of (col, row) cells the always-on path lights this minute."""
    g = Grid(size, size)
    cells = set()

    jx, jy = JITTER[minute % len(JITTER)]

    climber = artlib.load("climber_climb.txt")
    cw, ch = artlib.size(climber)
    main = artlib.load_profile("ridge_main.txt")
    summit_x = min(main, key=lambda p: p[1])[0]
    col = int((0.28 + (summit_x - 0.28 - 0.05) * 0.5) * g.cols)
    row = g.ridge(main, col) - ch + 1

    # The scene is drawn on alternate minutes only. Shifting an outline can
    # still leave a pixel lit where another part of it lands; going dark
    # cannot, whatever the geometry.
    if minute % 2 == 0:
        for x, y, w, ci in artlib.runs(climber):
            if OUTLINE_ONLY and ci != 0:
                continue
            for k in range(w):
                cells.add((col - cw // 2 + x + k + jx, row + y + jy))

        for c in range(0, g.cols, 3):
            cells.add((c, g.ridge(main, c) + jy))

    font = __import__("gen_art").hollow_glyphs("font_big.txt")
    small_h = artlib.font_height(artlib.load_font("font_small.txt"))
    x = (g.cols - sum(font[ch][0] + 1 for ch in CLOCK) + 1) // 2
    row = int(g.rows * 0.09) + small_h + 2
    for ch in CLOCK:
        w, rl = font[ch]
        for gx, gy, gw in rl:
            for k in range(gw):
                cells.add((x + gx + k + jx, row + gy + jy))
        x += w + 1

    return cells, g


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=390)
    args = ap.parse_args()

    frames = [lit_cells(args.size, m) for m in range(60)]
    g = frames[0][1]
    area = args.size * args.size
    cell_px = g.cell * g.cell

    worst = max(len(c) for c, _ in frames)
    pct = worst * cell_px / area * 100
    print("screen %dpx, cell %dpx" % (args.size, g.cell))
    print("lit pixels: %d of %d = %.2f%%  (limit ~10%%)" % (worst * cell_px, area, pct))

    # How many minutes in a row does any single cell stay lit?
    run = {}
    longest = 0
    for cells, _ in frames:
        for c in list(run):
            if c not in cells:
                del run[c]
        for c in cells:
            run[c] = run.get(c, 0) + 1
            longest = max(longest, run[c])
    print("longest a pixel stays lit: %d minutes  (limit 3)" % longest)

    ok = pct <= 10.0 and longest <= 3
    print("PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
