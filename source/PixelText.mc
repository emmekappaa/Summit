using Toybox.Graphics as Gfx;

// Draws strings with the hand-drawn fonts in Art.mc, on Scene's cell grid.
module PixelText {

    const TRACKING = 1;

    function width(chars, widths, text) {
        var total = 0;
        for (var i = 0; i < text.length(); i += 1) {
            var g = chars.find(text.substring(i, i + 1));
            if (g != null) {
                total += widths[g] + TRACKING;
            }
        }
        return total - TRACKING;
    }

    function draw(dc, font, text, col, row, colour) {
        var chars = font[0];
        var widths = font[1];
        var offsets = font[2];
        var runs = font[3];

        dc.setColor(colour, Gfx.COLOR_TRANSPARENT);
        var x = col;
        for (var i = 0; i < text.length(); i += 1) {
            var g = chars.find(text.substring(i, i + 1));
            if (g == null) { continue; }
            // Runs are packed one per Number: x | y<<8 | w<<16.
            var to = offsets[g + 1];
            for (var k = offsets[g]; k < to; k += 1) {
                var v = runs[k];
                dc.fillRectangle(Scene.px(x + (v & 0xFF)),
                                 Scene.py(row + ((v >> 8) & 0xFF)),
                                 ((v >> 16) & 0xFF) * Scene.cell, Scene.cell);
            }
            x += widths[g] + TRACKING;
        }
    }

    function centred(dc, font, text, row, colour) {
        draw(dc, font, text, (Scene.cols - width(font[0], font[1], text)) / 2, row, colour);
    }

    function centredShadowed(dc, font, text, row, colour, shadow) {
        var col = (Scene.cols - width(font[0], font[1], text)) / 2;
        draw(dc, font, text, col + 1, row + 1, shadow);
        draw(dc, font, text, col, row, colour);
    }

    // A font is [chars, widths, offsets, runs]. Built once, not per draw.
    const BIG = [ Art.FONT_BIG_CHARS, Art.FONT_BIG_W, Art.FONT_BIG_OFF, Art.FONT_BIG_RUNS ];
    const SMALL = [ Art.FONT_SMALL_CHARS, Art.FONT_SMALL_W, Art.FONT_SMALL_OFF, Art.FONT_SMALL_RUNS ];
    const AOD = [ Art.FONT_AOD_CHARS, Art.FONT_AOD_W, Art.FONT_AOD_OFF, Art.FONT_AOD_RUNS ];
}
