module Palette {

    // Per phase: sky, far range, sunlit rock, shaded rock, snow.
    const DAWN  = [ 0x1A1020, 0x3A3348, 0x7A5560, 0x55415A, 0xF0D8D0 ];
    const DAY   = [ 0x0B1A24, 0x2E4A52, 0x56807C, 0x3E5F63, 0xDCE8E4 ];
    const DUSK  = [ 0x150C18, 0x32283E, 0x6E4650, 0x4A3348, 0xE8C8BC ];
    const NIGHT = [ 0x05080E, 0x1A222E, 0x303E4E, 0x232E3C, 0x9FB0C4 ];

    const STAR   = 0xC8D4E4;
    const FLOOR  = 0x0E1216;
    const TEXT   = 0x9AA6AE;

    const THEMES = [
        0xE89A5C, 0xE8E0CC, 0x8FB89A, 0x7FB0C8,
        0xE8A0B0, 0xB0A0D8, 0xD8C890, 0xFFFFFF
    ];

    function phase(name) {
        if (name == :night) { return NIGHT; }
        if (name == :dawn)  { return DAWN; }
        if (name == :dusk)  { return DUSK; }
        return DAY;
    }

    function theme(index) {
        if (index == null || index < 0 || index >= THEMES.size()) {
            return THEMES[0];
        }
        return THEMES[index];
    }

    function darken(colour, numerator, denominator) {
        var r = ((colour >> 16) & 0xFF) * numerator / denominator;
        var g = ((colour >> 8) & 0xFF) * numerator / denominator;
        var b = (colour & 0xFF) * numerator / denominator;
        return (r << 16) | (g << 8) | b;
    }

    // Sprite palette; indices 2 and 3 follow the user's theme colour.
    function sprite(themeColour) {
        return [
            0x14181A, 0xE8C49C, themeColour, darken(themeColour, 55, 100),
            0x8A9A94, 0x3A3028, 0xC9C2AC, 0xE6E0CC,
            0xEDE6D2, 0xDCE8E4, 0xD52B1E, 0xA8B2BC, 0x2E6FA8, 0x6BA6D8
        ];
    }
}
