module Palette {

    // The sky is black at every hour and in every weather: on an AMOLED those
    // pixels are off, which is both the look and the power budget. The hour
    // shows in the rock, the clouds and whether the sun or the moon is up.
    const SKY = 0x000000;

    // Per phase: cloud, far range, sunlit rock, shaded rock, snow.
    //
    // Only the cloud carries the hue of the hour. The rock is one palette all
    // day and only its brightness changes -- 100% by day, 84 at dawn, 80 at
    // dusk, 52 at night -- because tinting it per phase turned the Matterhorn
    // mauve at dawn, and a mountain that changes colour stops reading as rock.
    const DAWN  = [ 0x6B3A48, 0x23282F, 0x5C666B, 0x3B4249, 0xC2C7CB ];
    const DAY   = [ 0x2E5464, 0x2A3038, 0x6E7A80, 0x474F57, 0xE8EEF2 ];
    const DUSK  = [ 0x5E2A3C, 0x21262C, 0x586166, 0x383F45, 0xB9BEC1 ];
    const NIGHT = [ 0x1A2838, 0x15181D, 0x393F42, 0x24292D, 0x787B7D ];

    const PINE  = 0x101A18;

    // Weather: the grey everything washes toward under cloud, and the two
    // colours precipitation falls in.
    const OVERCAST = 0x3C444C;
    const RAIN = 0x7FA8C8;
    const SNOWFALL = 0xE8F0F4;
    const BOLT = 0xFFF4C0;

    const STAR  = 0xC8D4E4;
    const STAR_DIM = 0x5A6878;
    const BATTERY = 0xA8C8B4;
    const BATTERY_LOW = 0xE05A4A;
    const BATTERY_OFF = 0x2A3038;
    const FLOOR = 0x000000;
    const TEXT  = 0x9AA6AE;

    // Shared by every colour setting: jacket, rope and clock.
    const COLOURS = [
        0xE89A5C, 0xE8E0CC, 0x8FB89A, 0x7FB0C8, 0xE8A0B0,
        0xB0A0D8, 0xD8C890, 0xFFFFFF, 0xE05A4A, 0x5AC8A0,
        0x4A7FD8, 0xF0D040
    ];

    function phase(name) {
        if (name == :night) { return NIGHT; }
        if (name == :dawn)  { return DAWN; }
        if (name == :dusk)  { return DUSK; }
        return DAY;
    }

    function colour(index, fallback) {
        if (index == null || index < 0 || index >= COLOURS.size()) {
            return COLOURS[fallback];
        }
        return COLOURS[index];
    }

    // Cloud flattens a scene: less colour, and less contrast between lit and
    // shaded rock. The sky is not in here at all — it stays black, so weather
    // can never turn the backdrop grey.
    //
    // The cloud takes the full wash; the mountain takes a third of it and is
    // then darkened, because washing rock as hard as cloud sends both to the
    // same grey and the silhouette disappears on the devices that draw the
    // face without its shading mask.
    function damp(pal, percent) {
        var out = new [pal.size()];
        for (var i = 0; i < pal.size(); i += 1) {
            if (i == 0) {
                out[i] = mix(pal[i], OVERCAST, percent, 100);
            } else {
                out[i] = scale(mix(pal[i], OVERCAST, percent / 3, 100),
                               100 - percent / 3, 100);
            }
        }
        return out;
    }

    function mix(a, b, numerator, denominator) {
        var out = 0;
        for (var shift = 0; shift <= 16; shift += 8) {
            var ca = (a >> shift) & 0xFF;
            var cb = (b >> shift) & 0xFF;
            out = out | ((ca + (cb - ca) * numerator / denominator) << shift);
        }
        return out;
    }

    function scale(c, numerator, denominator) {
        var r = ((c >> 16) & 0xFF) * numerator / denominator;
        var g = ((c >> 8) & 0xFF) * numerator / denominator;
        var b = (c & 0xFF) * numerator / denominator;
        if (r > 255) { r = 255; }
        if (g > 255) { g = 255; }
        if (b > 255) { b = 255; }
        return (r << 16) | (g << 8) | b;
    }

    // Sprite palette. 2 and 3 follow the jacket, 12 and 13 the rope.
    function sprite(jacket, rope) {
        return [
            0x14181A, 0xE8C49C, jacket, scale(jacket, 55, 100),
            0x8A9A94, 0x3A3028, 0xC9C2AC, 0xE6E0CC,
            0xEDE6D2, 0xDCE8E4, 0xD52B1E, 0xA8B2BC,
            rope, scale(rope, 150, 100), 0xF0B040
        ];
    }
}
