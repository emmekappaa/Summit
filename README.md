# Summit

A Garmin watch face: a pixel-art climber on the Matterhorn, whose height on the
mountain tracks how far you are through the daylight day. At sunrise he is at
the foot of the approach; at sunset he is on the summit next to the flag. Sky,
rock and snow recolour through dawn, day, dusk and night.

![the day](docs/preview.png)

![awake](docs/awake.gif)

## Design constraints this is built around

Garmin watch faces are not free-running animations. The device calls
`onUpdate()` **once a minute** in low power mode, and **once a second** for the
~10 seconds after a wrist raise. On AMOLED always-on there is no animation at
all, at most ~10% of pixels may be lit, and no pixel may stay lit longer than
three minutes.

So the design puts its motion where it is actually seen:

* **Once a minute** the climber moves and the palette shifts.
* **While you are looking** the stars twinkle and the flag waves — three frames
  cycling, stopping on the flat frame when the watch goes back to sleep.
* **Always-on** is a separate, dim rendering path: outlines only, shifted on a
  four-step cycle, with the scene drawn on alternate minutes.
  `tools/aod_check.py` measures it against both burn-in rules — it reports
  ~2.3% of pixels lit and a longest run of 3 minutes, against limits of 10%
  and 3. Run it after touching that path; the simulator shows you the
  picture, not the numbers.

## How the art works

There are no scene bitmaps. Everything is drawn on a grid of "big pixels" whose
size is derived from the screen width (`Scene.BASE_CELLS = 128`, so about 3px
per cell on a 390px screen). That means crisp pixel art on every resolution
from 208x208 to 454x454 with **no per-device resource folders and almost no
resource memory**, which is what kills most watch faces on older devices.

Everything in `art/` is plain text and is the single source of truth:

| file | what it is |
| --- | --- |
| `climber_walk.txt`, `climber_climb.txt` | the two poses, one character per big pixel |
| `flag_0/1/2.txt` | the three frames of the flag wave |
| `sun.txt`, `moon_*.txt` | what crosses the sky, moon in four shapes |
| `cloud_a/b.txt`, `banner.txt`, `pine.txt` | clouds, the summit banner, the treeline |
| `font_big.txt`, `font_small.txt` | the two hand-drawn pixel fonts |
| `ridge_main.txt`, `ridge_far.txt` | mountain outlines, as control points |
| `face_mask.txt` | three-tone shading of the Matterhorn's face |
| `PALETTE.txt` | which character means which colour |

The climber carries a coiled rope on the pack and an ice axe. Past 45% of the
day the ground steepens: he switches to the climbing pose, the axe comes up,
and the rope comes out — but only if the wearer has turned on the climbing
partner, since a rope needs two ends. Alone, it stays coiled on the pack.

The moon is the real one. Its phase comes from the date against a known new
moon, so it needs no API and no permission; four shapes cover eight phases,
since waxing and waning are mirror images.

## Settings

Five, all on the watch:

| setting | options |
| --- | --- |
| Jacket colour | twelve |
| Rope colour | twelve, independent of the jacket |
| Clock colour | twelve |
| Climbing partner | off by default; on, a second climber ties into the rope |
| Left field | off, temperature, steps, heart rate, calories, distance, floors, battery |
| Right field | the same list |

![settings](docs/settings.png)

The sun, the flag and the rock keep their own colours: only the three the
wearer picked ever change.

The date follows the watch's own language. The pixel font carries A-Z and
digits only, so languages whose names need other glyphs fall back to a
numeric date rather than dropping characters.

## Working on it

```sh
python3 tools/gen_art.py        # art/*.txt -> source/Art.mc + launcher icon
python3 tools/preview.py        # render preview/ at 390px (vivoactive 5)
python3 tools/preview.py --size 240    # check a small MIP screen
```

`tools/preview.py` renders the whole watch face on macOS, stills and animated
GIFs of the awake state. Iterating there takes seconds; the Connect IQ
simulator takes minutes. It mirrors the layout constants in `source/Scene.mc`
and the two must be kept in sync by hand.

## Building for the watch

1. Connect IQ SDK via the SDK Manager, plus the Monkey C extension for VS Code.
2. `Monkey C: Generate a Developer Key` — **back the `.der` up**. Lose it and
   you can never update the published app.
3. `Monkey C: Edit Products` to choose target devices. Every device declared is
   a device the app must not crash on, so add them in batches.
4. Run in the simulator, then `Monkey C: Export Project` for the `.iq` bundle.

## Status

Builds clean for vivoactive 5, fr255, fr965, venu3, venusq2 and fenix7 —
round and square, MIP and AMOLED, 240px to 454px. Runs in the simulator.
Not yet run on hardware.

Text rows are stacked by font height rather than by fractions of the screen,
so the date, clock and data fields cannot collide at any screen size.
