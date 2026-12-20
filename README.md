# Summit

A Garmin watch face: a pixel-art climber on the Matterhorn, whose height on the
mountain tracks how far you are through the daylight day. At sunrise he is at
the foot of the approach; at sunset he is on the summit beside the flag. Sky,
rock and snow recolour through dawn, day, dusk and night, and the scene follows
the watch's own forecast: rain falls, snow drifts, cloud closes the sky in.

![the day](docs/preview.png)

## What Garmin lets a watch face do

In low power the device calls `onUpdate()` **once a minute**. For the ten
seconds or so after a wrist raise it runs in high power, where the system
redraws the face once a second on its own and a `Timer` may ask for more. On
always-on AMOLED there is no animation at all, at most about 10% of pixels may
be lit, and no pixel may stay lit longer than three minutes.

How much more than one frame a second you actually get is not a number you can
look up: it depends on how long a frame takes on that watch. So the face
measures it. Every frame is timed, and the timer is set to three times what a
frame cost, which leaves the CPU idle two thirds of the time. A slow frame is
believed immediately; a fast one pulls the rate back up a little at a time. The
entrance runs at that rate, the rest of the wake window at a slower one.

That only buys anything if a frame is cheap, and the first version of this
scene cost about 70ms to draw: a fill per column for the far range, another for
the rock, another for the snow line, a rectangle per run of the shading mask,
and a hundred and thirty more for the climber. Three things fixed it:

* the **mountain** is painted once into an off-screen bitmap and blitted after
  that, with the sky inside the band left transparent so the sun still rises
  behind the ridge. The hour changes nothing but the colours, and those are a
  palette swap on the same bitmap;
* the **clock** gets its own bitmap, repainted when the minute or the colour
  changes, which also makes its entrance slide free;
* each **climber pose** gets one too, which is what makes the axe swing
  affordable.

Together that is about 8ms a frame instead of 70. Everything that moves is
positioned from the milliseconds since the wrist came up, not from a frame
counter, so a slow watch shows fewer frames of the same movement rather than a
slower movement.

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
| `climber_walk.txt`, `climber_climb.txt`, `climber_swing.txt` | the poses, one character per big pixel |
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
| Live weather | on by default; off pins the scene to a clear sky |

![settings](docs/settings.png)

The sun, the flag and the rock keep their own colours: only what the wearer
picked ever changes.

The date follows the watch's own language. The pixel font carries A-Z and
digits only, so languages needing other glyphs fall back to a numeric date
rather than dropping characters.

## Weather

`Weather.getCurrentConditions()` is read once a minute and its fifty-odd
conditions folded into the eight the scene can actually draw:

| sky | what changes |
| --- | --- |
| clear | two clouds, sun or moon and stars on show |
| cloudy | four clouds, the palette slightly washed out |
| overcast | a second cloud deck, no sun, moon or stars |
| fog | a cloud bank across the lower face |
| rain | two curtains of falling streaks |
| sleet | drifting flakes and streaks together |
| snow | two curtains of drifting flakes |
| storm | three curtains and a lightning bolt, while awake |

![the eight skies](docs/weather.png)

![rain](docs/rain.gif) ![storm](docs/storm.gif)

Every sky also washes the phase palette toward grey: a clouded scene has less
colour and less contrast between lit and shaded rock. The sky takes the full
wash, the mountain a third of it and a darkening on top. Washing both by the
same amount sends them to the same grey, and on the 35 devices that draw the
face without its shading mask the whole silhouette disappears into the sky —
which is what rain looked like on a fenix 5s before this was split.

![the same skies without the shading mask](docs/weather-lite.png)

Precipitation is positioned from the frame counter, so it falls while the watch
is awake and holds still the rest of the time. The always-on path ignores
weather entirely: it has a pixel budget to meet.

Conditions are compared against the symbolic `CONDITION_*` constants rather
than their numbers. The names are the documented contract; the values are not.

## Tools

```sh
python3 tools/gen_art.py           # art/ -> source/Art.mc and the launcher icon
python3 tools/preview.py           # render preview/ at 390px
python3 tools/preview.py --size 240
python3 tools/preview.py --weather     # one still and one GIF per sky state
python3 tools/preview.py --weather --lite   # as the (:lite) devices draw it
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

## Devices

120 of the 149 devices that can run a watch face, across 12 screen families and
11 resolutions from 218x218 to 466x466, MIP and AMOLED, round and rectangular.

Excluded on purpose:

* **Under 8 bits per pixel** (20 devices) — the monochrome Instinct Solar line
  and the old 16-colour fenix 3 / FR230. A 14-colour palette with dithering
  needs its own art there, not a smaller version of this one.
* **Connect IQ below 3.1** (20 devices), which `minApiLevel` already excludes.

35 of the 120 build the `(:lite)` variants: no shading mask, no sky dithering.
Same silhouette, same lit ridge, same climber, flag, sun and moon. The split is
by memory budget (<= 112KB) rather than by which devices happened to fail,
because near the limit the result is not stable — d2delta passes and fenix5
does not on nearly identical hardware.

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

All 120 declared devices build, and every one of them has been launched in the
simulator and checked for runtime errors. The weather paths were exercised
separately, by forcing the sky to storm, fog and snow in turn and running the
six tightest devices on each. Not yet run on hardware.

Two failure modes showed up only when running, never when compiling:

* **Out of memory** on 96KB devices. Run data was three or four array elements
  each; packing it into one Number per run (`x | y<<8 | w<<16 | colour<<24`)
  took 5693 elements down to 2015 and fixed it.
* **Watchdog, "Code Executed Too Long"**, on the oldest MIP devices. Disabling
  one element at a time showed the shading mask was the cost; hence `(:lite)`.

Always-on measures 2.3% of pixels lit and a longest run of 3 minutes, against
limits of 10% and 3. The three minutes is the clock, which is always on screen;
it meets the rule with no margin.

Instinct is deliberately excluded: a two-colour semi-octagonal screen needs its
own palette and layout.

## Notes for later

- Compiling is not testing. Every runtime failure in this project got through
  the compiler cleanly. A clean run means `monkeydo` printed nothing; that
  signal was checked against a deliberately oversized allocation, which it
  reports as `Out Of Memory Error`.
- Build the sweep sequentially. Six parallel `monkeyc` processes report
  "A critical error has occurred" on about one device in eight, and every one
  of them builds on its own.
- Draw the `(:lite)` variant when changing colour. Those 35 devices have only
  the silhouette, so anything that lowers contrast between sky and rock can
  erase the mountain there while the detailed build still looks fine.
- Run data is packed one run per Number. Keep it that way; it is the
  difference between running and not running on a 96KB device.
- Text rows stack by font height rather than by fractions of the screen, so
  they cannot collide at any size. Keep it that way when adding rows.
- `preview.py` must mirror `Scene.mc` including its integer arithmetic.
  Python's `round()` is banker's rounding and disagrees with Monkey C's
  integer division at the halfway point.
