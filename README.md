# Summit

A Garmin watch face: a pixel-art climber on the Matterhorn who climbs as your
day passes. At sunrise he sets off from the foot of the approach; by sunset he
is sitting on the summit beside the flag.

![the day](docs/preview.png)

Sunrise and sunset come from your watch's own position, so the climb tracks
the real daylight where you are, whatever the season. Past the middle of the
day the ground steepens and he puts the axe to work; in the last of the
daylight he tops out, and spends the evening sitting on the summit with his
legs over the drop.

![the three poses](docs/poses.png)

The sky, the rock and the snow recolour through dawn, day, dusk and night. The
sun rises and sets behind the ridge, the moon takes the right shape for the
date, and the stars come out on a clear night.

## Weather

The face reads your watch's forecast and the mountain gets the weather you are
actually having.

![the eight skies](docs/weather.png)

| | |
| --- | --- |
| **Clear** | Sun or moon on show, and stars at night |
| **Cloudy** | More cloud, and the colours fade a little |
| **Overcast** | A second deck of cloud closes the sky; no sun, moon or stars |
| **Fog** | A bank of cloud sits across the lower face |
| **Rain** | Rain falls across the scene |
| **Sleet** | Flakes and rain together |
| **Snow** | Snow drifts down |
| **Storm** | Heavy rain, and lightning behind the summit |

The thicker the weather, the greyer the scene — a storm is noticeably more
drained of colour than a cloudy afternoon. The sky stays black throughout, so
on an AMOLED watch the weather never costs you battery.

![rain](docs/rain.gif) ![storm](docs/storm.gif)

Rain and snow fall while the watch is awake and hold still once it sleeps. If
you would rather have the same clear mountain all the time, turn **Live
weather** off.

## Settings

![settings](docs/settings.png)

| Setting | What you can choose |
| --- | --- |
| **Jacket colour** | Twelve colours for the climber's jacket |
| **Rope colour** | Twelve colours, picked independently of the jacket |
| **Clock colour** | Twelve colours for the time |
| **Climbing partner** | Off by default. On, a second climber follows on the rope once the ground steepens |
| **Left field** | Off, temperature, steps, heart rate, calories, distance, floors or battery |
| **Right field** | The same list |
| **Live weather** | On by default. Off keeps the sky clear whatever the forecast |

Battery is always shown at the bottom as a row of segments and a percentage,
and turns red at 15% or below.

Time follows your watch's 12- or 24-hour setting, distance and temperature
follow its units, and the date follows its language — though languages that
need accents or a non-Latin alphabet get a numeric date instead.

## What it runs on

120 Garmin watches, from the fenix 5 to the fenix 9, Venu, Forerunner,
Instinct 3 AMOLED, MARQ, Vivoactive, Descent, Approach and D2 — round and
rectangular, eleven screen sizes from 218px to 466px, AMOLED and MIP.

On an always-on AMOLED display the face switches to a dim outline of the
mountain and the time, within Garmin's burn-in limits.

## How?

Every sprite in `art/` is a plain text file — one character per pixel, a
letter per colour — so the climber, the flag, the clouds and the fonts are all
literally drawn by hand in a text editor. A script packs them into code, and
the watch repaints them onto a grid sized from your screen. Nothing is a
bitmap, which is why it stays sharp on every watch and takes almost no memory.

Contributing or working on the code? See [AGENTS.md](AGENTS.md).
