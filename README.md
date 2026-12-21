# Summit

A Garmin watch face: a pixel-art climber on the Matterhorn, whose height on the
mountain tracks how far you are through the daylight day. At sunrise he is at
the foot of the approach; at sunset he is on the summit beside the flag. Sky,
rock and snow recolour through dawn, day, dusk and night, and the scene follows
the watch's own forecast: rain falls, snow drifts, cloud closes the sky in.

![the day](docs/preview.png)

## The wake window

In low power the device calls `onUpdate()` once a minute. For the ten seconds
or so after a wrist raise it runs in high power, where the system redraws the
face once a second and a `Timer` asks for more.

The timer runs at a fixed **50ms**, started when the wrist comes up, stopped
when it goes down or the face is hidden. Devices from before Connect IQ 4.0
have no `createBufferedBitmap` and repaint the mountain in every frame; they
are picked out by that capability and run at 250ms.

Everything that moves is positioned from the milliseconds since the wake, so a
watch that cannot keep up shows fewer frames of the same movement rather than
slower movement. The stepped animations hold a whole number of frames: flag
300ms, star twinkle 200ms, axe swing 400ms.

The entrance plays over the first 900ms — the clock settles into place, the
date follows, the fields come in from their edges, the battery lights up a
segment at a time.

![awake](docs/awake.gif)

What keeps a frame cheap:

* the **mountain** is painted once into an off-screen bitmap and blitted after
  that, with the sky inside the band left transparent so the sun still rises
  behind the ridge. The hour changes only the colours, and those are a palette
  swap on the same bitmap;
* the **clock** gets its own bitmap, repainted when the minute or the colour
  changes, which also makes its entrance slide free;
* **sprites** are stored as 2D rectangles sorted by palette index, so the
  colour is set once per colour rather than once per rectangle;
* the clock and date **strings** are built once a minute, the **data fields**
  once a second.

The climber is the exception: sixteen colours is too wide a palette for a
buffer that comes back correct on hardware, so he is drawn rectangle by
rectangle.

On always-on AMOLED there is no animation. Everything is drawn as outlines one
cell thick, the whole image shifts on a four-step cycle, and the scene is drawn
on alternate minutes only. That measures 2.3% of pixels lit against a limit of
about 10%, and a longest run of 3 minutes against a limit of 3.

## The art

There are no scene bitmaps. Everything is drawn on a grid of big pixels whose
size comes from the screen width (`Scene.BASE_CELLS = 128`, about 3px per cell
at 390px). That gives crisp pixel art at every resolution with no per-device
resource folders and almost no resource memory.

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

`gen_art.py` packs it one rectangle per Number:
`x | y<<8 | w<<16 | colour<<24 | (height - 1)<<28`.

Past 45% of the day the ground steepens: the climber switches to the climbing
pose and the axe comes up. The rope only comes out with the climbing partner
turned on, since a rope needs two ends. The moon phase comes from the date
against a known new moon — no API, no permission, no phone — and four sprites
cover eight phases, because waning is waxing mirrored.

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

The date follows the watch's own language. The pixel font carries A-Z and
digits only, so languages needing other glyphs get a numeric date instead.

## Weather

`Weather.getCurrentConditions()` is read once a minute and its fifty-odd
conditions folded into the eight the scene can draw:

| sky | what changes |
| --- | --- |
| clear | two clouds, sun or moon and stars on show |
| cloudy | four clouds, the palette slightly washed out |
| overcast | a second cloud deck, no sun, moon or stars |
| fog | a cloud bank across the lower face |
| rain | two curtains of falling streaks |
| sleet | drifting flakes and streaks together |
| snow | two curtains of drifting flakes |
| storm | three curtains, and a lightning flash every 1.35s while awake |

![the eight skies](docs/weather.png)

![rain](docs/rain.gif) ![storm](docs/storm.gif)

Every sky also washes the phase palette toward grey. The sky takes the full
wash, the mountain a third of it and a darkening on top, so that rock and sky
do not end up the same grey.

Precipitation is positioned straight from the milliseconds since the wake, so
it falls while the watch is awake and holds still the rest of the time. The
always-on path ignores weather entirely.

## Devices

120 of the 149 devices that can run a watch face, across 12 screen families and
11 resolutions from 218x218 to 466x466, MIP and AMOLED, round and rectangular.
Excluded: the 20 devices under 8 bits per pixel, the 20 below Connect IQ 3.1
that `minApiLevel` already excludes, and Instinct.

35 of the 120 build the `(:lite)` variants: no shading mask, no sky dithering.
They get a snow cap and a lit east face drawn off the ridge array at two fills
a column instead of the mask's 245 rectangles. The split is by memory budget
(<= 112KB).

![the same skies as the (:lite) devices draw them](docs/weather-lite.png)

## Tools

```sh
python3 tools/gen_art.py           # art/ -> source/Art.mc and the launcher icon
python3 tools/preview.py           # render preview/ at 390px
python3 tools/preview.py --size 240
python3 tools/preview.py --weather     # one still and one GIF per sky state
python3 tools/preview.py --weather --lite   # as the (:lite) devices draw it
python3 tools/aod_check.py         # measure the always-on path
```

`preview.py` draws the whole watch face on macOS, stills and animated GIFs, at
real time. It mirrors the layout and timing constants in `source/Scene.mc`,
including the integer arithmetic, and the two are kept in sync by hand.

`aod_check.py` simulates an hour of always-on and reports both burn-in numbers.

## Building

1. Connect IQ SDK via the SDK Manager, plus the Monkey C extension for VS Code.
2. `Monkey C: Generate a Developer Key` — back the `.der` up. Lose it and the
   published app can never be updated.
3. `monkeyc -o bin/<device>.prg -f monkey.jungle -y <key>.der -d <device>`,
   then `monkeydo bin/<device>.prg <device>` to run it in the simulator.
4. `Monkey C: Export Project` produces the `.iq` bundle for the store.

Build the device sweep sequentially; parallel `monkeyc` processes fail
spuriously on about one device in eight.
