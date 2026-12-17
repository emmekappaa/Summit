module Palette {

    // Per phase: sky, far range, sunlit rock, shaded rock, snow.
    const DAWN  = [ 0x1A1020, 0x3A3348, 0x7A5560, 0x55415A, 0xF0D8D0 ];
    const DAY   = [ 0x0B1A24, 0x2E4A52, 0x56807C, 0x3E5F63, 0xDCE8E4 ];
    const DUSK  = [ 0x150C18, 0x32283E, 0x6E4650, 0x4A3348, 0xE8C8BC ];
    const NIGHT = [ 0x05080E, 0x1A222E, 0x303E4E, 0x232E3C, 0x9FB0C4 ];

    const STAR  = 0xC8D4E4;
    const FLOOR = 0x0E1216;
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

    function scale(c, numerator, denominator) {
        var r = ((c >> 16) & 0xFF) * numerator / denominator;
        var g = ((c >> 8) & 0xFF) * numerator / denominator;
        var b = (c & 0xFF) * numerator / denominator;
        if (r > 255) { r = 255; }
        if (g > 255) { g = 255; }
        if (b > 255) { b = 255; }
        return (r << 16) | (g << 8) | b;
    }

    function darken(c, numerator, denominator) {
        return scale(c, numerator, denominator);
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
