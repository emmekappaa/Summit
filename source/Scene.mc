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

    // The last of the daylight: he tops out and sits down on the summit, and
    // stays there through the evening. Until this point he is still on the
    // face, so the climbing pose is untouched.
    const SUMMIT_FROM = 0.97;

    // Cells left of the summit he settles, so that he is beside the flag
    // rather than drawn through the pole. He faces away from the peak, so his
    // legs hang out over the drop.
    const SUMMIT_STANCE = 4;

    // Which row of the seated sprite his seat is on. That row goes on the
    // ridge; the three below it are his boots, hanging over the edge.
    const SUMMIT_SEAT = 22;

    // Seconds from the Garmin epoch to a known new moon, and the length of a
    // synodic month. Enough to name the phase without any API or permission.
    const NEW_MOON = 316116840;
    const SYNODIC = 2551443;

    const STARS = [ 8,6, 17,12, 26,4, 34,16, 43,9, 58,5,
                    66,14, 74,7, 88,11, 94,20, 12,22, 50,18,
                    21,30, 39,27, 62,33, 81,24, 97,34, 3,15,
                    71,20, 29,8, 54,26, 85,31 ];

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

    // How long each stepped animation holds a frame. Every one of these is a
    // multiple of SummitView.FRAME_MS: a step that is not lands on a frame
    // boundary only some of the time, so the flag holds for one frame, then
    // two, then one -- irregular movement out of perfectly regular frames,
    // which is what reads as stutter. Keep them multiples when tuning.
    const STAR_MS = 200;     // four-step twinkle
    const FLAG_MS = 300;     // three frames of wave
    const BEAT_MS = 400;     // the axe swing and the walking bob
    const DRIFT_MS = 150;    // sideways drift of a falling flake

    // The flash, and how often it comes round.
    const BOLT_MS = 150;
    const BOLT_CYCLE_MS = 1350;

    // Rows per column of the line the lit east face falls away along, on the
    // devices that draw the mountain without its shading mask.
    const LIT_SLOPE = 3;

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

    // Derived from `cols` rather than read out of `summitCol`, which is only
    // filled in at layout: this way the position of the climber is a function
    // of the day and the screen width and nothing else.
    function climberCol(progress) {
        if (progress >= SUMMIT_FROM) {
            return (SUMMIT_X * cols).toNumber() - SUMMIT_STANCE;
        }
        return ((START_X + (SUMMIT_X - START_X - 0.05) * progress) * cols).toNumber();
    }

    // Where the top row of the climber sprite goes. A standing pose is placed
    // by its feet; the seated one by his seat, with his boots hanging below
    // the ridge. Shared with the always-on path so the two cannot disagree.
    function climberRow(progress, h) {
        var col = climberCol(progress);
        if (progress >= SUMMIT_FROM) { return ridgeAt(col) - SUMMIT_SEAT; }
        return ridgeAt(col) - h + 1;
    }

    // The sky is one flat black fill. On an AMOLED those pixels are off: it is
    // the look and the power budget at once, and it leaves the mountain as the
    // only thing on screen carrying colour.
    //
    // Everything that moves is positioned from `t`, the milliseconds since the
    // wrist came up, so the motion keeps the same speed whatever rate the
    // device manages to redraw at. Asleep t is zero: the resting pose.
    function drawSky(dc, pal, night, t, sky) {
        var frame = t / STAR_MS;
        fill(dc, Palette.SKY, 0, 0, cols, rows);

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
            drawShape(dc, runs, CLOUDS[n] * cols / 100, CLOUDS[n + 1] * rows / 100, pal[0]);
        }
        if (closed) {
            for (var d = 0; d < DECK.size(); d += 3) {
                var deck = (DECK[d + 2] == 0) ? Art.CLOUD_A : Art.CLOUD_B;
                drawShape(dc, deck, DECK[d] * cols / 100, DECK[d + 1] * rows / 100,
                          Palette.scale(pal[0], 118, 100));
            }
        }
    }

    // Weather, drawn last so it falls in front of the mountain and the
    // climber. Flakes drift, drops streak; sleet mixes the two.
    //
    // The fall is read straight out of `t`, the milliseconds since the wrist
    // came up, rather than out of a step counter derived from it, so it is
    // smooth at whatever rate the device redraws. Rates are percent of the
    // screen height per second. Nothing moves while the watch is asleep,
    // because t is then zero.
    function drawWeather(dc, pal, sky, t) {
        if (sky == :fog) {
            drawFog(dc, pal);
            return;
        }
        if (sky == :rain || sky == :storm) {
            drawDrops(dc, t, 93, 0, false, 0, 2);
            drawDrops(dc, t, 93, 37, false, 1, 2);
            if (sky == :storm) {
                // A third curtain over the columns the first one uses: twice
                // as much water in half the columns is what separates a storm
                // from rain without filling every column on screen.
                drawDrops(dc, t, 93, 74, false, 0, 2);
                drawBolt(dc, t);
            }
            return;
        }
        if (sky == :snow) {
            drawDrops(dc, t, 29, 0, true, 0, 1);
            drawDrops(dc, t, 36, 37, true, 0, 1);
            return;
        }
        if (sky == :sleet) {
            drawDrops(dc, t, 57, 0, true, 0, 1);
            drawDrops(dc, t, 79, 50, false, 1, 2);
        }
    }

    // Snow falls as single drifting cells, rain as three-cell streaks.
    // `phase` offsets one curtain from the next so they do not fall in step.
    //
    // `first` and `step` thin a curtain to every `step`'th drop from `first`.
    // Rain is heavy art: a three-cell streak in all eighteen columns, twice
    // over, is a wall of water rather than rain, so each rain curtain takes
    // half the scatter. Flakes are a single cell and can have all of it.
    function drawDrops(dc, t, rate, phase, flakes, first, step) {
        dc.setColor(flakes ? Palette.SNOWFALL : Palette.RAIN, Gfx.COLOR_TRANSPARENT);
        var h = flakes ? cell : cell * 3;
        var fall = phase + t * rate / 1000;
        var drift = phase + t / DRIFT_MS;
        for (var i = first * 2; i < DROPS.size(); i += step * 2) {
            var x = DROPS[i] * cols / 100;
            if (flakes) { x += ((drift + i) % 3) - 1; }
            var y = ((DROPS[i + 1] + fall) % 100) * rows / 100;
            dc.fillRectangle(px(x), py(y), cell, h);
        }
    }

    // Cloud sitting on the face: the wide cloud sprite repeated across the
    // lower mountain, with smaller ones scattered above so the bank has a
    // ragged top rather than a straight edge. There is no alpha here to fade
    // one out with.
    function drawFog(dc, pal) {
        var colour = Palette.scale(pal[0], 135, 100);
        for (var i = 0; i < FOG.size(); i += 2) {
            drawShape(dc, Art.CLOUD_A, FOG[i] * cols / 100, FOG[i + 1] * rows / 100,
                      colour);
        }
        for (var w = 0; w < WISPS.size(); w += 2) {
            drawShape(dc, Art.CLOUD_B, WISPS[w] * cols / 100, WISPS[w + 1] * rows / 100,
                      colour);
        }
    }

    // Only while the watch is awake: t of zero is the resting state, and a
    // bolt frozen on screen for a minute would read as part of the mountain.
    //
    // The flash is a window of time, not one step of a counter: a frame has to
    // be able to land inside it, and frames land when the device can afford
    // them rather than on any particular step boundary.
    function drawBolt(dc, t) {
        if (t < BOLT_MS || (t % BOLT_CYCLE_MS) >= BOLT_MS) { return; }
        var col = summitCol - 16;
        // Below the clock and above the ridge: the only clear strip of sky.
        var row = (0.30 * rows).toNumber();
        dc.setColor(Palette.BOLT, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < BOLT.size(); i += 1) {
            dc.fillRectangle(px(col + BOLT[i]), py(row + i * 2), cell, cell * 2);
        }
    }

    // Rectangles are packed one per Number:
    // x | y<<8 | w<<16 | paletteIndex<<24 | (height - 1)<<28.

    // Paints every rectangle of a sprite in one colour, ignoring its palette
    // indices.
    function drawShape(dc, runs, col, row, colour) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)),
                             ((v >> 16) & 0xFF) * cell,
                             (((v >> 28) & 0xF) + 1) * cell);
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
        return eighthOf(Time.now().value());
    }

    // Split out from the clock so tests/SceneTest.mc can ask for a phase at a
    // date of its choosing. A wrong moon is invisible on the wrist: there is
    // nothing on screen to compare it against.
    function eighthOf(epochSeconds) {
        var age = epochSeconds - NEW_MOON;
        age = age % SYNODIC;
        if (age < 0) { age += SYNODIC; }
        return ((age * 8 + SYNODIC / 2) / SYNODIC) % 8;
    }

    // The mountain is the expensive half of the frame: a fill per column for
    // the far range, one for the rock, one for the snow line, and a rectangle
    // per run of the shading mask. Around a thousand draw calls, which is fine
    // once a minute and hopeless ten times a second.
    //
    // So it is painted once into an off-screen bitmap and blitted after that.
    // The sky inside the band stays transparent, so the sun still rises behind
    // the ridge. Nothing in the geometry depends on the hour: only the colours
    // do, and those are a palette swap on the same bitmap.
    var mBand = null;

    // Index order of the band palette. Transparent first, so an unpainted
    // pixel shows the sky through it.
    function bandPalette(pal) {
        return [ Gfx.COLOR_TRANSPARENT, pal[0], pal[1], pal[2], pal[3], pal[4],
                 Palette.PINE, Palette.FLOOR, Palette.scale(pal[3], 7, 10) ];
    }

    function buffered() {
        return mBand != null && mBand.get() != null;
    }

    function prepareBand(pal) {
        if (!(Gfx has :createBufferedBitmap)) { return; }
        var colours = bandPalette(pal);
        if (buffered()) {
            mBand.get().setPalette(colours);
            return;
        }
        mBand = Gfx.createBufferedBitmap({
            :width => width,
            :height => height - py(bandTop),
            :palette => colours
        });
        if (mBand == null) { return; }
        var buf = mBand.get();
        if (buf == null) { mBand = null; return; }
        var bdc = buf.getDc();
        bdc.setColor(Gfx.COLOR_TRANSPARENT, Gfx.COLOR_TRANSPARENT);
        bdc.clear();
        paintMountain(bdc, colours, py(bandTop));
    }

    function drawMountain(dc, pal) {
        if (buffered()) {
            dc.drawBitmap(0, py(bandTop), mBand);
            return;
        }
        paintMountain(dc, bandPalette(pal), 0);
    }

    // `top` is the pixel row the target starts at: zero for the screen, the
    // band offset when painting into the buffer.
    function paintMountain(dc, p, top) {
        var c;
        dc.setColor(p[2], Gfx.COLOR_TRANSPARENT);
        for (c = 0; c < cols; c += 1) {
            var fr = mFar[c];
            dc.fillRectangle(px(c), py(fr) - top, cell, (rows - fr) * cell);
        }

        // The Matterhorn's banner cloud, streaming off the summit.
        paintShape(dc, Art.BANNER, summitCol + 1,
                   mMain[summitCol] - Art.BANNER_H - 1, p[1], top);

        dc.setColor(p[4], Gfx.COLOR_TRANSPARENT);
        for (c = 0; c < cols; c += 1) {
            var r = mMain[c];
            dc.fillRectangle(px(c), py(r) - top, cell, (rows - r) * cell);
        }
        dc.setColor(p[5], Gfx.COLOR_TRANSPARENT);
        for (c = 0; c < cols; c += 1) {
            dc.fillRectangle(px(c), py(mMain[c]) - top, cell, cell);
        }
        paintFaceDetail(dc, p, top);

        var floor = (GROUND * rows).toNumber();
        for (var i = 0; i < PINES.size(); i += 1) {
            paintShape(dc, Art.PINE, PINES[i] * cols / 100,
                       floor + (i % 3) - 1 - Art.PINE_H, p[6], top);
        }
        dc.setColor(p[7], Gfx.COLOR_TRANSPARENT);
        dc.fillRectangle(0, py(floor) - top, width, (rows - floor) * cell);
        dc.setColor(p[8], Gfx.COLOR_TRANSPARENT);
        dc.fillRectangle(0, py(floor) - top, width, cell);
    }

    function paintShape(dc, runs, col, row, colour, top) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)) - top,
                             ((v >> 16) & 0xFF) * cell,
                             (((v >> 28) & 0xF) + 1) * cell);
        }
    }

    // The shading mask is the single most expensive thing on screen. Devices
    // with a tight budget get the mountain without it: same silhouette, same
    // lit ridge, no couloirs. Chosen by annotation in monkey.jungle.
    (:detail)
    function paintFaceDetail(dc, p, top) {
        paintFace(dc, Art.FACE_LIT, p[3], top);
        paintFace(dc, Art.FACE_SNOW, p[5], top);
    }

    // Without the mask the mountain is one flat colour and the Matterhorn
    // stops looking like the Matterhorn: a grey lump with a white outline.
    // These two give it back the snow cap and the lit east face out of the
    // ridge array the module already has, at two fills a column against the
    // mask's 245 rectangles.
    (:lite)
    function paintFaceDetail(dc, p, top) {
        var summit = mMain[summitCol];
        var snowline = summit + bandRows * 28 / 100;

        // The lit east face: the wedge between the ridge and a line falling
        // away from the summit at three rows a column. A plain fill to the
        // east of the summit instead rules a straight vertical seam down the
        // whole mountain, which reads as a seam and not as a face.
        dc.setColor(p[3], Gfx.COLOR_TRANSPARENT);
        for (var c = summitCol; c < cols; c += 1) {
            var lr = mMain[c];
            var limit = summit + (c - summitCol) * LIT_SLOPE;
            if (lr >= limit) { continue; }
            dc.fillRectangle(px(c), py(lr) - top, cell, (limit - lr) * cell);
        }

        // Snow, deepest at the summit and gone by the snowline. Three
        // quarters of the way down plus a cell of wobble, so the lower edge
        // follows the ridge instead of ruling a straight line across it.
        dc.setColor(p[5], Gfx.COLOR_TRANSPARENT);
        for (var k = 0; k < cols; k += 1) {
            var r = mMain[k];
            if (r >= snowline) { continue; }
            var d = (snowline - r) * 3 / 4 + (k % 3);
            if (d < 1) { d = 1; }
            dc.fillRectangle(px(k), py(r) - top, cell, d * cell);
        }
    }

    function paintFace(dc, runs, colour, top) {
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
            dc.fillRectangle(px(c0), py(r0) - top, w * cell, h * cell);
        }
    }

    // Rectangles arrive sorted by palette index, so the colour is set once per
    // colour rather than once per rectangle.
    function drawSprite(dc, runs, col, row, palette) {
        var last = -1;
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            var ci = (v >> 24) & 0xF;
            if (ci != last) {
                dc.setColor(palette[ci], Gfx.COLOR_TRANSPARENT);
                last = ci;
            }
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)),
                             ((v >> 16) & 0xFF) * cell,
                             (((v >> 28) & 0xF) + 1) * cell);
        }
    }

    function drawSpriteMirrored(dc, runs, spriteWidth, col, row, palette) {
        var last = -1;
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            var w = (v >> 16) & 0xFF;
            var ci = (v >> 24) & 0xF;
            if (ci != last) {
                dc.setColor(palette[ci], Gfx.COLOR_TRANSPARENT);
                last = ci;
            }
            dc.fillRectangle(px(col + spriteWidth - (v & 0xFF) - w),
                             py(row + ((v >> 8) & 0xFF)), w * cell,
                             (((v >> 28) & 0xF) + 1) * cell);
        }
    }

    // Only the outline cells of a sprite, in one colour: one-cell-thick
    // features for the always-on path.
    function drawOutline(dc, runs, col, row, colour) {
        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        for (var i = 0; i < runs.size(); i += 1) {
            var v = runs[i];
            if (((v >> 24) & 0xF) != 0) { continue; }
            dc.fillRectangle(px(col + (v & 0xFF)), py(row + ((v >> 8) & 0xFF)),
                             ((v >> 16) & 0xFF) * cell,
                             (((v >> 28) & 0xF) + 1) * cell);
        }
    }

    function drawFlag(dc, t, palette) {
        var frame = t / FLAG_MS;
        var runs = Art.FLAG_0;
        if (frame % 3 == 1) { runs = Art.FLAG_1; }
        if (frame % 3 == 2) { runs = Art.FLAG_2; }
        drawSprite(dc, runs, summitCol - 1,
                   mMain[summitCol] - Art.FLAG_0_H + 1, palette);
    }

    function drawClimber(dc, progress, palette, second, withPartner, t) {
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
        // his stride. At rest it is the resting pose, which is what the watch
        // shows for the rest of the minute.
        //
        // He is drawn run by run rather than from an off-screen bitmap like
        // the mountain and the clock: a buffer as wide as his fifteen-colour
        // palette came out on real hardware with a border around it that the
        // simulator never showed. Do not buffer him.
        var beat = (t / BEAT_MS) % 2;
        var runs = Art.CLIMBER_WALK;
        var w = Art.CLIMBER_WALK_W;
        var h = Art.CLIMBER_WALK_H;
        var lift = climbing ? 0 : beat;
        if (progress >= SUMMIT_FROM) {
            // Topped out and sat down. He has stopped moving, so there is no
            // beat here: the pose holds for the rest of the evening.
            runs = Art.CLIMBER_SUMMIT;
            w = Art.CLIMBER_SUMMIT_W;
            h = Art.CLIMBER_SUMMIT_H;
            lift = 0;
        } else if (climbing) {
            runs = beat == 1 ? Art.CLIMBER_SWING : Art.CLIMBER_CLIMB;
            w = Art.CLIMBER_CLIMB_W;
            h = Art.CLIMBER_CLIMB_H;
        }

        drawSprite(dc, runs, col - w / 2, climberRow(progress, h) - lift,
                   palette);
    }

    // The clock is the other half of the frame: the big font is drawn twice,
    // once for the shadow, and that is hundreds of rectangles for a string
    // that changes once a minute. It gets its own small off-screen bitmap,
    // repainted only when the time or the colour changes, and blitted after
    // that. The entrance slide then costs nothing at all.
    var mClock = null;
    var mClockFor = null;

    function clockHeight() {
        return oy + (Art.FONT_BIG_H + 2) * cell;
    }

    function prepareClock(text, colour) {
        var key = text + colour.toString();
        if (key.equals(mClockFor) && mClock != null && mClock.get() != null) {
            return;
        }
        var shadow = Palette.scale(colour, 35, 100);
        if (mClock == null && (Gfx has :createBufferedBitmap)) {
            mClock = Gfx.createBufferedBitmap({
                :width => width,
                :height => clockHeight(),
                :palette => [ Gfx.COLOR_TRANSPARENT, colour, shadow ]
            });
        }
        if (mClock == null) { return; }
        var buf = mClock.get();
        if (buf == null) { mClock = null; return; }
        buf.setPalette([ Gfx.COLOR_TRANSPARENT, colour, shadow ]);
        var bdc = buf.getDc();
        bdc.setColor(Gfx.COLOR_TRANSPARENT, Gfx.COLOR_TRANSPARENT);
        bdc.clear();
        PixelText.centredShadowed(bdc, PixelText.BIG, text, 0, colour, shadow);
        mClockFor = key;
    }

    function drawClock(dc, text, colour, row) {
        prepareClock(text, colour);
        if (mClock != null && mClock.get() != null) {
            dc.drawBitmap(0, row * cell, mClock);
            return;
        }
        PixelText.centredShadowed(dc, PixelText.BIG, text, row, colour,
                                  Palette.scale(colour, 35, 100));
    }

    // Battery as a row of segments beside the percentage: they light up to the
    // real level, and the number stays put. `entered` is 0 to 100.
    const CELLS = 10;
    const SEGMENT_W = 29;    // CELLS * 3 - 1, dropping the gap after the last

    function drawSegments(dc, col, row, percent, entered) {
        var lit = CELLS * percent * entered / 10000;
        var on = (percent <= 15) ? Palette.BATTERY_LOW : Palette.BATTERY;
        for (var i = 0; i < CELLS; i += 1) {
            dc.setColor(i < lit ? on : Palette.BATTERY_OFF, Gfx.COLOR_TRANSPARENT);
            dc.fillRectangle(px(col + i * 3), py(row), cell * 2, cell * 3);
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
