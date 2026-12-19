using Toybox.Graphics as Gfx;
using Toybox.Time;

// Everything is laid out on a grid of big pixels sized from the screen width,
// so the art stays crisp on every device without per-resolution resources.
// The mountain is drawn per column from a sampled outline, not from a bitmap.
module Scene {

    const BASE_CELLS = 128;
    const BAND_TOP = 0.44;
    const GROUND = 0.885;
    const START_X = 0.28;
    const CLIMB_FROM = 0.45;
    const SUMMIT_X = 0.5235;
    const ROPE_SPAN = 18;

    // Seconds from the Garmin epoch to a known new moon, and the length of a
    // synodic month. Enough to name the phase without any API or permission.
    const NEW_MOON = 316116840;
    const SYNODIC = 2551443;

    const STARS = [ 8,6, 17,12, 26,4, 34,16, 43,9, 58,5,
                    66,14, 74,7, 88,11, 94,20, 12,22, 50,18,
                    21,30, 39,27, 62,33, 81,24, 97,34, 3,15,
                    71,20, 29,8, 54,26, 85,31 ];

    const SKY_STEPS = 4;
    // x, y as percentages of the grid, then 0 for the wide cloud, 1 the small.
    const CLOUDS = [ 6,5,0, 62,3,1, 30,23,1, 72,30,0 ];
    const PINES = [ 4, 10, 15, 21, 74, 79, 85, 91, 96 ];

    // A second cloud deck, drawn on top of CLOUDS once the sky closes in.
    const DECK = [ 18,9,1, 46,16,0, 78,6,1, 2,21,0, 60,27,1, 34,33,0 ];

    // Where precipitation falls, x and y as percentages of the grid. Scattered
    // by hand: an even lattice reads as a grid, and a random one costs a
    // generator we would have to seed identically on every update.
    const DROPS = [ 4,3, 13,27, 21,11, 29,41, 37,19, 45,52, 53,7, 61,34,
                    69,23, 77,46, 85,14, 93,31, 9,58, 41,66, 73,61, 25,74,
                    57,80, 89,70 ];

    // A cloud bank sitting on the lower face, x and y as percentages.
    const FOG = [ -4,60, 14,64, 32,61, 50,65, 68,62, 86,66 ];
    // Wisps above the bank, so its top edge is ragged rather than straight.
    const WISPS = [ 8,56, 38,57, 62,55, 88,58 ];

    // Horizontal offsets of a lightning bolt, one per step down the screen.
    const BOLT = [ 0, 1, 1, 0, 2, 2, 1, 1, 3 ];

    var cell = 3;
    var cols = 128;
    var rows = 128;
    var ox = 0;
    var oy = 0;
    var width = 0;
    var height = 0;
    var bandTop = 0;
    var bandRows = 0;
    var summitCol = 0;

    // Ridge row per column, resolved once at layout instead of on every draw.
    var mMain = null;
    var mFar = null;

    function init(dc) {
        width = dc.getWidth();
        height = dc.getHeight();
        cell = (width + BASE_CELLS / 2) / BASE_CELLS;
        if (cell < 2) { cell = 2; }
        cols = (width + cell - 1) / cell;
        rows = (height + cell - 1) / cell;
        ox = (width - cols * cell) / 2;
        oy = (height - rows * cell) / 2;
        bandTop = (BAND_TOP * rows).toNumber();
        bandRows = rows - bandTop;
        summitCol = (SUMMIT_X * cols).toNumber();

        mMain = new [cols];
        mFar = new [cols];
        for (var c = 0; c < cols; c += 1) {
            mMain[c] = sample(Art.RIDGE_MAIN, c);
            mFar[c] = sample(Art.RIDGE_FAR, c);
        }
    }

    // Outlines are stored as 128 samples in thousandths of the scene band.
    function sample(profile, col) {
        var i = col * 128 / cols;
        if (i < 0) { i = 0; }
        if (i > 127) { i = 127; }
        return bandTop + profile[i] * bandRows / 1000;
    }

    function ridgeAt(col) {
        if (col < 0) { col = 0; }
        if (col >= cols) { col = cols - 1; }
        return mMain[col];
    }

    function px(c) { return ox + c * cell; }
    function py(r) { return oy + r * cell; }

    function fill(dc, colour, c, r, w, h) {
        if (w <= 0 || h <= 0) { return; }
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        dc.fillRectangle(px(c), py(r), w * cell, h * cell);
    }

    function climberCol(progress) {
        return ((START_X + (SUMMIT_X - START_X - 0.05) * progress) * cols).toNumber();
    }

    // A stepped gradient with dithered boundaries: a flat fill reads as empty,
    // and a smooth gradient is not what pixel art looks like.
    function drawSky(dc, pal, night, frame, sky) {
        var band = rows / SKY_STEPS + 1;
        var i;
        for (i = 0; i < SKY_STEPS; i += 1) {
            fill(dc, Palette.mix(pal[0], pal[1], i, SKY_STEPS - 1), 0, i * band, cols, band);
        }
        ditherSky(dc, pal, band);

        var closed = Sky.closedIn(sky);

        // Each star runs its own four-step cycle: out, dim, bright, dim. On
        // different offsets, so the sky shimmers instead of blinking in step.
        if (night && !closed) {
            for (var j = 0; j < STARS.size(); j += 2) {
                var step = (frame + j) % 4;
                if (step == 0) { continue; }
                dc.setColor(step == 2 ? Palette.STAR : Palette.STAR_DIM,
                            Gfx.COLOR_TRANSPARENT);
                dc.fillRectangle(px(STARS[j] * cols / 100), py(STARS[j + 1] * rows / 100),
                                 cell, cell);
            }
        }

        // A clear sky gets a couple of clouds, a closed one gets both decks.
        var shown = (sky == :clear) ? 6 : CLOUDS.size();
        for (var n = 0; n < shown; n += 3) {
            var runs = (CLOUDS[n + 2] == 0) ? Art.CLOUD_A : Art.CLOUD_B;
            drawShape(dc, runs, CLOUDS[n] * cols / 100, CLOUDS[n + 1] * rows / 100, pal[2]);
        }
        if (closed) {
            for (var d = 0; d < DECK.size(); d += 3) {
                var deck = (DECK[d + 2] == 0) ? Art.CLOUD_A : Art.CLOUD_B;
                drawShape(dc, deck, DECK[d] * cols / 100, DECK[d + 1] * rows / 100,
                          Palette.scale(pal[2], 118, 100));
            }
        }
    }

    // Weather, drawn last so it falls in front of the mountain and the
    // climber. Flakes drift, drops streak; sleet alternates between the two.
    // Everything is positioned from the frame counter, so it only moves while
    // the watch is awake and sits still the rest of the time.
    function drawWeather(dc, pal, sky, frame) {
        if (sky == :fog) {
            drawFog(dc, pal);
            return;
        }
        if (sky == :rain || sky == :storm) {
            drawDrops(dc, frame, 13, false);
            drawDrops(dc, frame + 37, 13, false);
            if (sky == :storm) {
                drawDrops(dc, frame + 74, 13, false);
                drawBolt(dc, frame);
            }
            return;
        }
        if (sky == :snow) {
            drawDrops(dc, frame, 4, true);
            drawDrops(dc, frame + 37, 5, true);
            return;
        }
        if (sky == :sleet) {
            drawDrops(dc, frame, 8, true);
            drawDrops(dc, frame + 50, 11, false);
        }
    }

    // Snow falls as single drifting cells, rain as three-cell streaks.
    function drawDrops(dc, frame, speed, flakes) {
        dc.setColor(flakes ? Palette.SNOWFALL : Palette.RAIN, Gfx.COLOR_TRANSPARENT);
        var h = flakes ? cell : cell * 3;
        for (var i = 0; i < DROPS.size(); i += 2) {
            var x = DROPS[i] * cols / 100;
            if (flakes) { x += ((frame + i) % 3) - 1; }
            var y = ((DROPS[i + 1] + frame * speed) % 100) * rows / 100;
            dc.fillRectangle(px(x), py(y), cell, h);
        }
    }

    // Cloud sitting on the face: the wide cloud sprite repeated across the
    // lower mountain, with smaller ones scattered above so the bank has a
    // ragged top rather than a straight edge. There is no alpha here to fade
    // one out with.
    function drawFog(dc, pal) {
        var colour = Palette.scale(pal[2], 135, 100);
        for (var i = 0; i < FOG.size(); i += 2) {
            drawShape(dc, Art.CLOUD_A, FOG[i] * cols / 100, FOG[i + 1] * rows / 100,
                      colour);
        }
        for (var w = 0; w < WISPS.size(); w += 2) {
            drawShape(dc, Art.CLOUD_B, WISPS[w] * cols / 100, WISPS[w + 1] * rows / 100,
                      colour);
        }
    }

    // Only while the watch is awake: frame 0 is the resting state, and a bolt
    // frozen on screen for a minute would read as part of the mountain.
    function drawBolt(dc, frame) {
        if (frame == 0 || frame % 7 != 0) { return; }
        var col = summitCol - 16;
        // Below the clock and above the ridge: the only clear strip of sky.
        var row = (0.30 * rows).toNumber();
        dc.setColor(Palette.BOLT, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < BOLT.size(); i += 1) {
            dc.fillRectangle(px(col + BOLT[i]), py(row + i * 2), cell, cell * 2);
        }
    }

    // Runs are packed one per Number: x | y<<8 | w<<16 | paletteIndex<<24.

    (:detail)
    function ditherSky(dc, pal, band) {
        for (var i = 1; i < SKY_STEPS; i += 1) {
            dc.setColor(Palette.mix(pal[0], pal[1], i - 1, SKY_STEPS - 1),
                        Gfx.COLOR_TRANSPARENT);
            var r = i * band;
            for (var c = r % 2; c < cols; c += 2) {
                dc.fillRectangle(px(c), py(r), cell, cell);
            }
        }
    }

    (:lite)
    function ditherSky(dc, pal, band) {
    }

    // Paints every run of a sprite in one colour, ignoring its palette indices.
    function drawShape(dc, runs, col, row, colour) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)),
                             ((v >> 16) & 0xFF) * cell, cell);
        }
    }

    // Behind the mountain, so it rises out of the skyline and sets behind it.
    function drawSunMoon(dc, night, progress, palette) {
        var ax = 0.14 + 0.72 * progress;
        // Hidden while it is behind the summit.
        if (ax > SUMMIT_X - 0.09 && ax < SUMMIT_X + 0.09) { return; }
        var swing = 2.0 * progress - 1.0;
        var ay = 0.445 - 0.050 * (1.0 - swing * swing);

        var runs = Art.SUN;
        var w = Art.SUN_W;
        var h = Art.SUN_H;
        var mirrored = false;

        if (night) {
            var eighth = moonEighth();
            if (eighth == 0) { return; }          // new moon: nothing to draw
            mirrored = eighth > 4;
            var shape = mirrored ? 8 - eighth : eighth;
            if (shape == 1) { runs = Art.MOON_CRESCENT; w = Art.MOON_CRESCENT_W; h = Art.MOON_CRESCENT_H; }
            else if (shape == 2) { runs = Art.MOON_HALF; w = Art.MOON_HALF_W; h = Art.MOON_HALF_H; }
            else if (shape == 3) { runs = Art.MOON_GIBBOUS; w = Art.MOON_GIBBOUS_W; h = Art.MOON_GIBBOUS_H; }
            else { runs = Art.MOON_FULL; w = Art.MOON_FULL_W; h = Art.MOON_FULL_H; }
        }

        var col = (ax * cols).toNumber() - w / 2;
        var row = (ay * rows).toNumber() - h / 2;
        if (mirrored) {
            drawSpriteMirrored(dc, runs, w, col, row, palette);
        } else {
            drawSprite(dc, runs, col, row, palette);
        }
    }

    // 0 new, 2 first quarter, 4 full, 6 last quarter. Waxing is lit on the
    // right, so anything past full is the same shape mirrored.
    function moonEighth() {
        var age = Time.now().value() - NEW_MOON;
        age = age % SYNODIC;
        if (age < 0) { age += SYNODIC; }
        return ((age * 8 + SYNODIC / 2) / SYNODIC) % 8;
    }

    function drawMountain(dc, pal) {
        var c;
        for (c = 0; c < cols; c += 1) {
            var fr = mFar[c];
            fill(dc, pal[3], c, fr, 1, rows - fr);
        }

        // The Matterhorn's banner cloud, streaming off the summit.
        drawShape(dc, Art.BANNER, summitCol + 1,
                  mMain[summitCol] - Art.BANNER_H - 1, pal[2]);

        for (c = 0; c < cols; c += 1) {
            var r = mMain[c];
            fill(dc, pal[5], c, r, 1, rows - r);
            fill(dc, pal[6], c, r, 1, 1);
        }
        drawFaceDetail(dc, pal);

        var floor = (GROUND * rows).toNumber();
        for (var i = 0; i < PINES.size(); i += 1) {
            drawShape(dc, Art.PINE, PINES[i] * cols / 100,
                      floor + (i % 3) - 1 - Art.PINE_H, Palette.PINE);
        }
        fill(dc, Palette.FLOOR, 0, floor, cols, rows - floor);
        fill(dc, Palette.scale(pal[5], 7, 10), 0, floor, cols, 1);
    }

    // The shading mask is the single most expensive thing on screen. Devices
    // with a tight budget get the mountain without it: same silhouette, same
    // lit ridge, no couloirs. Chosen by annotation in monkey.jungle.
    (:detail)
    function drawFaceDetail(dc, pal) {
        drawFace(dc, Art.FACE_LIT, pal[4]);
        drawFace(dc, Art.FACE_SNOW, pal[6]);
    }

    (:lite)
    function drawFaceDetail(dc, pal) {
    }

    function drawFace(dc, runs, colour) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            var x = v & 0xFF;
            var y = (v >> 8) & 0xFF;
            var c0 = x * cols / Art.FACE_W;
            var c1 = (x + ((v >> 16) & 0xFF)) * cols / Art.FACE_W;
            var r0 = bandTop + y * bandRows / Art.FACE_H;
            var r1 = bandTop + (y + 1) * bandRows / Art.FACE_H;
            var w = c1 - c0;
            var h = r1 - r0;
            if (w < 1) { w = 1; }
            if (h < 1) { h = 1; }
            dc.fillRectangle(px(c0), py(r0), w * cell, h * cell);
        }
    }

    function drawSprite(dc, runs, col, row, palette) {
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            dc.setColor(palette[(v >> 24) & 0xFF], Gfx.COLOR_TRANSPARENT);
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)),
                             ((v >> 16) & 0xFF) * cell, cell);
        }
    }

    function drawSpriteMirrored(dc, runs, spriteWidth, col, row, palette) {
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            var w = (v >> 16) & 0xFF;
            dc.setColor(palette[(v >> 24) & 0xFF], Gfx.COLOR_TRANSPARENT);
            dc.fillRectangle(px(col + spriteWidth - (v & 0xFF) - w),
                             py(row + ((v >> 8) & 0xFF)), w * cell, cell);
        }
    }

    // Only the outline cells of a sprite, in one colour: one-cell-thick
    // features for the always-on path.
    function drawOutline(dc, runs, col, row, colour) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            if (((v >> 24) & 0xFF) != 0) { continue; }
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)),
                             ((v >> 16) & 0xFF) * cell, cell);
        }
    }

    function drawFlag(dc, frame, palette) {
        var runs = Art.FLAG_0;
        if (frame % 3 == 1) { runs = Art.FLAG_1; }
        if (frame % 3 == 2) { runs = Art.FLAG_2; }
        drawSprite(dc, runs, summitCol - 1,
                   mMain[summitCol] - Art.FLAG_0_H + 1, palette);
    }

    function drawClimber(dc, progress, palette, second, withPartner, frame) {
        var climbing = progress >= CLIMB_FROM;
        var col = climberCol(progress);

        // A rope has two ends, so it only comes out when there is a partner to
        // tie it to. Climbing alone, it stays coiled on the pack.
        if (climbing && withPartner) {
            var partner = col - ROPE_SPAN;
            drawSprite(dc, Art.CLIMBER_WALK, partner - Art.CLIMBER_WALK_W / 2,
                       ridgeAt(partner) - Art.CLIMBER_WALK_H + 1, second);
            drawRope(dc, col + 1, ridgeAt(col) - 9,
                     partner + 1, ridgeAt(partner) - 9, palette);
        }

        // On the steep ground he swings the axe; on the approach he bobs with
        // his stride. Frame zero is the resting pose, which is what the watch
        // shows for the rest of the minute.
        var beat = frame % 2;
        var runs = Art.CLIMBER_WALK;
        var w = Art.CLIMBER_WALK_W;
        var h = Art.CLIMBER_WALK_H;
        var lift = climbing ? 0 : beat;
        if (climbing) {
            runs = beat == 1 ? Art.CLIMBER_SWING : Art.CLIMBER_CLIMB;
            w = Art.CLIMBER_CLIMB_W;
            h = Art.CLIMBER_CLIMB_H;
        }
        drawSprite(dc, runs, col - w / 2, ridgeAt(col) - h + 1 - lift, palette);
    }

    // Battery as a bar rather than a number: it fills on every wrist raise,
    // which is the only moment anybody is looking at it. `entered` is 0 to
    // 100, so the fill animates in with everything else.
    function drawBattery(dc, row, percent, entered) {
        var w = cols / 5;
        if (w < 8) { w = 8; }
        var c0 = (cols - w) / 2;

        dc.setColor(Palette.TEXT, Gfx.COLOR_TRANSPARENT);
        dc.fillRectangle(px(c0), py(row), w * cell, cell);
        dc.fillRectangle(px(c0), py(row + 3), w * cell, cell);
        dc.fillRectangle(px(c0), py(row), cell, 4 * cell);
        dc.fillRectangle(px(c0 + w - 1), py(row), cell, 4 * cell);
        dc.fillRectangle(px(c0 + w), py(row + 1), cell, 2 * cell);

        var span = (w - 2) * percent * entered / 10000;
        if (span > 0) {
            dc.setColor(percent <= 15 ? Palette.BATTERY_LOW : Palette.BATTERY,
                        Gfx.COLOR_TRANSPARENT);
            dc.fillRectangle(px(c0 + 1), py(row + 1), span * cell, 2 * cell);
        }
    }

    // A rope does not hang as a clean curve: this rides on top of the sag.
    const ROPE_WAVE = [ 0, 0, 1, 1, 1, 1, 0, 0, -1, -1, -1, -1 ];

    // Between the two harnesses, lit every third cell so it reads as twisted
    // rather than as a drawn line.
    function drawRope(dc, wx, wy, ax, ay, palette) {
        var steps = (wx - ax) * 3;
        if (steps < 1) { return; }
        for (var i = 0; i <= steps; i += 1) {
            var t = i.toFloat() / steps;
            // 4 cells of sag, as a parabola: no Math.sin needed.
            var sag = 16.0 * t * (1.0 - t);
            var x = (wx + (ax - wx) * t).toNumber() + ROPE_WAVE[i % 12];
            var y = (wy + (ay - wy) * t + sag).toNumber();
            dc.setColor(palette[(i % 3 == 0) ? 13 : 12], Gfx.COLOR_TRANSPARENT);
            dc.fillRectangle(px(x), py(y), cell, cell);
        }
    }
}
