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
                    66,14, 74,7, 88,11, 94,20, 12,22, 50,18 ];

    const SKY_STEPS = 4;
    // x, y as percentages of the grid, then 0 for the wide cloud, 1 the small.
    const CLOUDS = [ 6,5,0, 62,3,1, 30,23,1, 72,30,0 ];
    const PINES = [ 4, 10, 15, 21, 74, 79, 85, 91, 96 ];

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
    function drawSky(dc, pal, night, frame) {
        var band = rows / SKY_STEPS + 1;
        var i;
        for (i = 0; i < SKY_STEPS; i += 1) {
            fill(dc, Palette.mix(pal[0], pal[1], i, SKY_STEPS - 1), 0, i * band, cols, band);
        }
        ditherSky(dc, pal, band);

        if (night) {
            dc.setColor(Palette.STAR, Gfx.COLOR_TRANSPARENT);
            for (var j = 0; j < STARS.size(); j += 2) {
                if ((frame + j / 2) % 3 == 0) { continue; }
                dc.fillRectangle(px(STARS[j] * cols / 100), py(STARS[j + 1] * rows / 100),
                                 cell, cell);
            }
        }

        for (var n = 0; n < CLOUDS.size(); n += 3) {
            var runs = (CLOUDS[n + 2] == 0) ? Art.CLOUD_A : Art.CLOUD_B;
            drawShape(dc, runs, CLOUDS[n] * cols / 100, CLOUDS[n + 1] * rows / 100, pal[2]);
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

    function drawClimber(dc, progress, palette, second, withPartner) {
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

        var runs = climbing ? Art.CLIMBER_CLIMB : Art.CLIMBER_WALK;
        var w = climbing ? Art.CLIMBER_CLIMB_W : Art.CLIMBER_WALK_W;
        var h = climbing ? Art.CLIMBER_CLIMB_H : Art.CLIMBER_WALK_H;
        drawSprite(dc, runs, col - w / 2, ridgeAt(col) - h + 1, palette);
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
