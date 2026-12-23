using Toybox.Test;

// Palette does the colour arithmetic. Its one hard requirement is that it can
// never hand the drawing code something that is not a colour: a settings value
// left over from an older version, or a damped channel that overflowed, would
// otherwise take the whole face down.
module PaletteTest {

    function channels(c) {
        return [ (c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF ];
    }

    function assertColour(c, what) {
        Test.assertMessage(c >= 0 && c <= 0xFFFFFF, what + " is not a colour: " + c);
    }

    (:test)
    function everySettingValueMapsToAColour(logger) {
        for (var i = 0; i < Palette.COLOURS.size(); i += 1) {
            Test.assertEqual(Palette.colour(i, 0), Palette.COLOURS[i]);
        }
        return true;
    }

    // The twelve are shared by the jacket, rope and clock settings, and the
    // settings XML offers exactly this many.
    (:test)
    function thereAreTwelveOfThem(logger) {
        Test.assertEqual(Palette.COLOURS.size(), 12);
        return true;
    }

    // A property written by an older version, or never written at all, must
    // land on the fallback instead of indexing off the end of the array.
    (:test)
    function anImpossibleSettingFallsBack(logger) {
        Test.assertEqual(Palette.colour(-1, 3), Palette.COLOURS[3]);
        Test.assertEqual(Palette.colour(12, 3), Palette.COLOURS[3]);
        Test.assertEqual(Palette.colour(9999, 5), Palette.COLOURS[5]);
        Test.assertEqual(Palette.colour(null, 7), Palette.COLOURS[7]);
        return true;
    }

    (:test)
    function scalingKeepsChannelsInRange(logger) {
        Test.assertEqual(Palette.scale(0xFFFFFF, 100, 100), 0xFFFFFF);
        Test.assertEqual(Palette.scale(0xFFFFFF, 0, 100), 0x000000);
        // Brightening past white must clamp, not wrap into another colour.
        Test.assertEqual(Palette.scale(0xFFFFFF, 400, 100), 0xFFFFFF);
        assertColour(Palette.scale(0xC0C0C0, 250, 100), "over-bright grey");
        return true;
    }

    (:test)
    function scalingAColourKeepsItsChannelsSeparate(logger) {
        var half = Palette.scale(0x804020, 50, 100);
        var ch = channels(half);
        Test.assertEqual(ch[0], 0x40);
        Test.assertEqual(ch[1], 0x20);
        Test.assertEqual(ch[2], 0x10);
        return true;
    }

    (:test)
    function mixingEndsWhereItShould(logger) {
        Test.assertEqual(Palette.mix(0x112233, 0xAABBCC, 0, 100), 0x112233);
        Test.assertEqual(Palette.mix(0x112233, 0xAABBCC, 100, 100), 0xAABBCC);
        return true;
    }

    (:test)
    function mixingLandsBetweenTheTwo(logger) {
        var mid = channels(Palette.mix(0x000000, 0xFFFFFF, 50, 100));
        for (var i = 0; i < 3; i += 1) {
            Test.assert(mid[i] > 0x70 && mid[i] < 0x90);
        }
        return true;
    }

    // Every phase palette is cloud, far range, lit rock, shaded rock, snow.
    (:test)
    function everyPhaseHasAFullPalette(logger) {
        var phases = [ :dawn, :day, :dusk, :night ];
        for (var i = 0; i < phases.size(); i += 1) {
            var pal = Palette.phase(phases[i]);
            Test.assertEqualMessage(pal.size(), 5, "short palette: " + phases[i]);
            for (var k = 0; k < pal.size(); k += 1) {
                assertColour(pal[k], phases[i] + " entry " + k);
            }
        }
        return true;
    }

    (:test)
    function anUnknownPhaseIsDaylight(logger) {
        Test.assertEqual(Palette.phase(:nonsense), Palette.DAY);
        return true;
    }

    // Snow is the brightest thing on the mountain at every hour, and the far
    // range the dimmest: that is what gives the scene its depth.
    (:test)
    function snowOutshinesRockAtEveryHour(logger) {
        var phases = [ :dawn, :day, :dusk, :night ];
        for (var i = 0; i < phases.size(); i += 1) {
            var pal = Palette.phase(phases[i]);
            var snow = channels(pal[4])[0];
            var lit = channels(pal[2])[0];
            var shade = channels(pal[3])[0];
            var far = channels(pal[1])[0];
            Test.assertMessage(snow > lit, "snow too dark in " + phases[i]);
            Test.assertMessage(lit > shade, "no lit/shade contrast in " + phases[i]);
            Test.assertMessage(shade > far, "far range too bright in " + phases[i]);
        }
        return true;
    }

    (:test)
    function dampingNeverProducesSomethingThatIsNotAColour(logger) {
        var phases = [ :dawn, :day, :dusk, :night ];
        for (var i = 0; i < phases.size(); i += 1) {
            for (var pc = 0; pc <= 100; pc += 5) {
                var damped = Palette.damp(Palette.phase(phases[i]), pc);
                Test.assertEqual(damped.size(), 5);
                for (var k = 0; k < damped.size(); k += 1) {
                    assertColour(damped[k], "damped " + phases[i] + " at " + pc);
                }
            }
        }
        return true;
    }

    // The rock keeps its silhouette under cloud: damping washes it a third as
    // hard as the sky, so lit and shaded rock never collapse to one grey.
    (:test)
    function dampedRockKeepsItsContrast(logger) {
        var damped = Palette.damp(Palette.DAY, Sky.damping(:storm));
        var lit = channels(damped[2])[0];
        var shade = channels(damped[3])[0];
        Test.assertMessage(lit > shade, "the mountain went flat in a storm");
        return true;
    }

    // Fifteen entries, because the climber sprite indexes straight into it.
    (:test)
    function theSpritePaletteIsWideEnoughForTheArt(logger) {
        var sprite = Palette.sprite(Palette.COLOURS[0], Palette.COLOURS[10]);
        Test.assertEqual(sprite.size(), 15);
        for (var i = 0; i < sprite.size(); i += 1) {
            assertColour(sprite[i], "sprite entry " + i);
        }
        return true;
    }

    // The settings have to actually reach the climber: jacket at index 2,
    // rope at 12, each with a derived shade beside it.
    (:test)
    function theJacketAndRopeSettingsLandInTheSprite(logger) {
        var jacket = Palette.COLOURS[4];
        var rope = Palette.COLOURS[9];
        var sprite = Palette.sprite(jacket, rope);
        Test.assertEqual(sprite[2], jacket);
        Test.assertEqual(sprite[12], rope);
        Test.assertMessage(sprite[3] != jacket, "jacket shade is not a shade");
        Test.assertMessage(sprite[13] != rope, "rope highlight is not a highlight");
        return true;
    }
}
