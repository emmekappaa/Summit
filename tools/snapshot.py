#!/usr/bin/env python3
"""Compare what preview.py renders against the baselines committed in
tests/baselines/, and fail on any pixel that moved.

Most Connect IQ projects cannot do this: a snapshot means driving the
simulator's GUI. preview.py is a deterministic renderer with no simulator
behind it, so the whole scene diffs in a second.

What it actually guards is the Python renderer. tools/check_sync.py is the
other half -- it holds that renderer against the constants in source/ -- and
only the two together say anything about what the watch draws. Neither one
replaces running the thing.

    python3 tools/snapshot.py              # compare, non-zero exit on drift
    python3 tools/snapshot.py --update     # accept the current render
"""
import argparse
import sys

from PIL import Image, ImageChops

import preview
from artlib import ROOT

BASELINES = ROOT / "tests" / "baselines"

SIZE = 260          # smaller than the previews in docs/: this is for diffing


def cases():
    """One per thing that can move independently: the five times of day, all
    eight skies, the three poses, the two thickest skies as a (:lite) device
    draws them, and the settings panels."""
    for name, phase, progress, clock, date in preview.SHOTS:
        yield "day-" + name, dict(phase=phase, progress=progress, clock=clock,
                                  date=date)
    for sky, phase, progress in preview.WEATHER_SHOTS:
        yield "sky-" + sky, dict(phase=phase, progress=progress, sky=sky,
                                 clock="14:30", date="TUE 16 DEC")
    # The three poses, each at the progress that selects it.
    for name, progress in (("walk", 0.20), ("climb", 0.60), ("summit", 1.0)):
        yield "pose-" + name, dict(phase="day", progress=progress,
                                   clock="14:30", date="TUE 16 DEC")
    for sky in ("storm", "fog"):
        yield "lite-" + sky, dict(phase="dusk", progress=0.80, sky=sky,
                                  detail=False, clock="14:30", date="TUE 16 DEC")
    for shot in preview.SETTINGS_SHOTS:
        opts = dict(shot)
        name = opts.pop("name")
        yield "settings-" + name, dict(phase="day", clock="10:24",
                                       date="THU 18 DEC", **opts)


def render(opts):
    opts = dict(opts)
    return preview.render(SIZE, opts.pop("phase"), opts.pop("progress"), **opts)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--update", action="store_true",
                    help="overwrite the baselines with the current render")
    args = ap.parse_args()

    BASELINES.mkdir(parents=True, exist_ok=True)
    drift, missing, written = [], [], 0

    for name, opts in cases():
        path = BASELINES / (name + ".png")
        img = render(opts).convert("RGB")

        if args.update:
            img.save(path)
            written += 1
            continue

        if not path.exists():
            missing.append(name)
            continue

        before = Image.open(path).convert("RGB")
        if before.size != img.size:
            drift.append("%s: %s -> %s" % (name, before.size, img.size))
            continue
        delta = ImageChops.difference(before, img).convert("L")
        box = delta.getbbox()
        if box is not None:
            # How much moved, and the bounding box it moved in: usually enough
            # to recognise the change without opening either file.
            changed = sum(count for count, value in
                          delta.getcolors(delta.size[0] * delta.size[1])
                          if value)
            drift.append("%s: %d pixels changed, within %s" % (name, changed, box))

    if args.update:
        print("wrote %d baselines to %s" % (written, BASELINES))
        return 0

    # A baseline nobody renders any more is a file that will never be looked
    # at again and will quietly rot in the repository.
    expected = {name + ".png" for name, _ in cases()}
    orphans = sorted(f.name for f in BASELINES.glob("*.png")
                     if f.name not in expected)

    for line in missing:
        print("MISSING", line, "- run with --update to create it")
    for line in orphans:
        print("ORPHAN", line, "- no case renders this any more; delete it")
    for line in drift:
        print("DRIFT", line)
    bad = len(missing) + len(drift) + len(orphans)
    print("PASS" if not bad else "FAIL (%d of %d)" % (bad, len(list(cases()))))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
