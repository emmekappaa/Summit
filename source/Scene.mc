using Toybox.Graphics as Gfx;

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

    const STARS = [ 8,6, 17,12, 26,4, 34,16, 43,9, 58,5,
                    66,14, 74,7, 88,11, 94,20, 12,22, 50,18 ];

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
    }

    function px(c) { return ox + c * cell; }
    function py(r) { return oy + r * cell; }

    function fill(dc, colour, c, r, w, h) {
        if (w <= 0 || h <= 0) { return; }
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        dc.fillRectangle(px(c), py(r), w * cell, h * cell);
    }

    // Outlines are stored as 128 samples in thousandths of the scene band.
    function ridge(profile, col) {
        var i = col * 128 / cols;
        if (i < 0) { i = 0; }
        if (i > 127) { i = 127; }
        return bandTop + profile[i] * bandRows / 1000;
    }

    function climberCol(progress) {
        return ((START_X + (SUMMIT_X - START_X - 0.05) * progress) * cols).toNumber();
    }

    function drawSky(dc, pal, night, frame) {
        dc.setColor(pal[0], pal[0]);
        dc.clear();
        if (!night) { return; }
        dc.setColor(Palette.STAR, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < STARS.size(); i += 2) {
            if ((frame + i / 2) % 3 == 0) { continue; }
            dc.fillRectangle(px(STARS[i] * cols / 100), py(STARS[i + 1] * rows / 100),
                             cell, cell);
        }
    }

    // Behind the mountain, so it rises out of the skyline and sets behind it.
    function drawSunMoon(dc, night, progress, palette) {
        var runs = night ? Art.MOON : Art.SUN;
        var w = night ? Art.MOON_W : Art.SUN_W;
        var h = night ? Art.MOON_H : Art.SUN_H;
        var ax = 0.14 + 0.72 * progress;
        // Hidden while it is behind the summit.
        if (ax > SUMMIT_X - 0.09 && ax < SUMMIT_X + 0.09) { return; }
        var swing = 2.0 * progress - 1.0;
        var ay = 0.445 - 0.050 * (1.0 - swing * swing);
        drawSprite(dc, runs, (ax * cols).toNumber() - w / 2,
                   (ay * rows).toNumber() - h / 2, palette);
    }

    function drawMountain(dc, pal) {
        var c;
        for (c = 0; c < cols; c += 1) {
            var fr = ridge(Art.RIDGE_FAR, c);
            fill(dc, pal[1], c, fr, 1, rows - fr);
        }
        for (c = 0; c < cols; c += 1) {
            var r = ridge(Art.RIDGE_MAIN, c);
            fill(dc, pal[3], c, r, 1, rows - r);
            fill(dc, pal[4], c, r, 1, 1);
        }
        drawFace(dc, Art.FACE_LIT, pal[2]);
        drawFace(dc, Art.FACE_SNOW, pal[4]);

        var floor = (GROUND * rows).toNumber();
        fill(dc, Palette.FLOOR, 0, floor, cols, rows - floor);
        fill(dc, Palette.darken(pal[3], 7, 10), 0, floor, cols, 1);
    }

    function drawFace(dc, runs, colour) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 3) {
            var c0 = runs[i] * cols / Art.FACE_W;
            var c1 = (runs[i] + runs[i + 2]) * cols / Art.FACE_W;
            var r0 = bandTop + runs[i + 1] * bandRows / Art.FACE_H;
            var r1 = bandTop + (runs[i + 1] + 1) * bandRows / Art.FACE_H;
            var w = c1 - c0;
            var h = r1 - r0;
            if (w < 1) { w = 1; }
            if (h < 1) { h = 1; }
            dc.fillRectangle(px(c0), py(r0), w * cell, h * cell);
        }
    }

    // Flat [x, y, w, paletteIndex, ...] run lists, drawn at a cell position.
    function drawSprite(dc, runs, col, row, palette) {
        for (var i = 0; i < runs.size(); i += 4) {
            dc.setColor(palette[runs[i + 3]], Gfx.COLOR_TRANSPARENT);
            dc.fillRectangle(px(col + runs[i]), py(row + runs[i + 1]),
                             runs[i + 2] * cell, cell);
        }
    }

    function drawFlag(dc, frame, palette) {
        var runs = Art.FLAG_0;
        if (frame % 3 == 1) { runs = Art.FLAG_1; }
        if (frame % 3 == 2) { runs = Art.FLAG_2; }
        drawSprite(dc, runs, summitCol - 1,
                   ridge(Art.RIDGE_MAIN, summitCol) - Art.FLAG_0_H + 1, palette);
    }

    function drawClimber(dc, progress, palette) {
        var climbing = progress >= CLIMB_FROM;
        var runs = climbing ? Art.CLIMBER_CLIMB : Art.CLIMBER_WALK;
        var w = climbing ? Art.CLIMBER_CLIMB_W : Art.CLIMBER_WALK_W;
        var h = climbing ? Art.CLIMBER_CLIMB_H : Art.CLIMBER_WALK_H;
        var col = climberCol(progress);
        drawSprite(dc, runs, col - w / 2, ridge(Art.RIDGE_MAIN, col) - h + 1, palette);
        if (climbing) {
            drawRope(dc, col + 1, ridge(Art.RIDGE_MAIN, col) - 9, palette);
        }
    }

    // A rope does not hang as a clean curve: this rides on top of the sag.
    const ROPE_WAVE = [ 0, 0, 1, 1, 1, 1, 0, 0, -1, -1, -1, -1 ];

    // Hangs from the harness back down the route, lit every third cell so it
    // reads as twisted rather than as a drawn line.
    function drawRope(dc, wx, wy, palette) {
        var run = 16;
        var ax = wx - run;
        if (ax < 0) { ax = 0; }
        var ay = ridge(Art.RIDGE_MAIN, ax) - 1;
        var steps = run * 3;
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
