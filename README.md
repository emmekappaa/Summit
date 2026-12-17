# Summit

A Garmin watch face: a pixel-art climber on the Matterhorn, whose height on the
mountain tracks how far you are through the daylight day. At sunrise he is at
the foot of the approach; at sunset he is on the summit beside the flag. Sky,
rock and snow recolour through dawn, day, dusk and night.

![the day](docs/preview.png)

## What Garmin lets a watch face do

A watch face is not a free-running animation. The device calls `onUpdate()`
**once a minute** in low power, and **once a second** for the ten seconds or so
after a wrist raise. On always-on AMOLED there is no animation at all, at most
about 10% of pixels may be lit, and no pixel may stay lit longer than three
minutes.

So the motion is where it is actually seen: once a minute the climber moves and
the palette shifts; while you are looking, the stars twinkle and the flag waves,
settling on the flat frame when the watch sleeps again.

![awake](docs/awake.gif)

## The art

There are no scene bitmaps. Everything is drawn on a grid of big pixels whose
size comes from the screen width (`Scene.BASE_CELLS = 128`, about 3px per cell
at 390px). That gives crisp pixel art at every resolution with **no per-device
resource folders and almost no resource memory**, which is what sinks most
watch faces on older devices.

`art/` is plain text and is the single source of truth:

| file | what it is |
| --- | --- |
| `climber_walk.txt`, `climber_climb.txt` | the two poses, one character per big pixel |
| `flag_0/1/2.txt` | the three frames of the flag wave |
| `sun.txt`, `moon_*.txt` | the sun, and the moon in four shapes |
| `cloud_a/b.txt`, `banner.txt`, `pine.txt` | clouds, the summit banner, the treeline |
| `font_big.txt`, `font_small.txt` | the two hand-drawn pixel fonts |
| `ridge_main.txt`, `ridge_far.txt` | mountain outlines, as control points |
| `face_mask.txt` | three-tone shading of the Matterhorn's face |
| `PALETTE.txt` | which character means which colour |

The climber carries a coiled rope and an ice axe. Past 45% of the day the
ground steepens: he switches to the climbing pose and the axe comes up. The
rope only comes out if the wearer has turned on the climbing partner, since a
rope needs two ends.

The moon is the real one. Its phase comes from the date against a known new
moon, so it needs no API, no permission and no phone; four sprites cover eight
phases, because waning is waxing mirrored.

## Settings

| setting | options |
| --- | --- |
| Jacket colour | twelve |
| Rope colour | twelve, independent of the jacket |
| Clock colour | twelve |
| Climbing partner | off by default; on, a second climber ties into the rope |
| Left field | off, temperature, steps, heart rate, calories, distance, floors, battery |
| Right field | the same list |

![settings](docs/settings.png)

The sun, the flag and the rock keep their own colours: only what the wearer
picked ever changes.

The date follows the watch's own language. The pixel font carries A-Z and
digits only, so languages needing other glyphs fall back to a numeric date
rather than dropping characters.

## Tools

```sh
python3 tools/gen_art.py           # art/ -> source/Art.mc and the launcher icon
python3 tools/preview.py           # render preview/ at 390px
python3 tools/preview.py --size 240
python3 tools/aod_check.py         # measure the always-on path
```

`preview.py` draws the whole watch face on macOS, stills and animated GIFs.
Iterating there takes seconds; the Connect IQ simulator takes minutes. It
mirrors the layout constants in `source/Scene.mc` and the two must be kept in
sync by hand — including the integer arithmetic, since Python's `round()` and
Monkey C's integer division disagree at the halfway point.

`aod_check.py` simulates an hour of always-on and reports both burn-in numbers.
The simulator shows you the picture, not the numbers, and the picture looks
fine either way. Run it after touching that path.

## Building

1. Connect IQ SDK via the SDK Manager, plus the Monkey C extension for VS Code.
2. `Monkey C: Generate a Developer Key` — **back the `.der` up**. Lose it and
   the published app can never be updated.
3. `monkeyc -o bin/<device>.prg -f monkey.jungle -y <key>.der -d <device>`,
   then `monkeydo bin/<device>.prg <device>` to run it in the simulator.
4. `Monkey C: Export Project` produces the `.iq` bundle for the store.

Every device in `manifest.xml` is a device the app must not crash on, so add
them in batches and run each one.

## Status

Builds and runs clean in the simulator on **vivoactive5, fr255, fr965, venu3,
venusq2 and fenix7** — round and rectangular, MIP and AMOLED, 260px to 454px.
Not yet run on hardware.

Always-on measures 2.3% of pixels lit and a longest run of 3 minutes, against
limits of 10% and 3. The three minutes is the clock, which is always on screen;
it meets the rule with no margin.

Instinct is deliberately excluded: a two-colour semi-octagonal screen needs its
own palette and layout.

## Notes for later

- Only six of about 180 devices are declared.
- The grid is sized from screen width, so a rectangular screen gets a taller
  grid than a square one. It looks right on venusq2, but anything much further
  from square has not been checked.
- Text rows stack by font height rather than by fractions of the screen, so
  they cannot collide at any size. Keep it that way when adding rows.
