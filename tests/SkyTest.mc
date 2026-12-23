using Toybox.Test;
using Toybox.Weather as Wx;

// Sky.group() folds Garmin's fifty-odd forecast conditions into the seven the
// scene can draw. Anything it fails to recognise falls through to :clear, so a
// miss does not crash -- it silently shows a sunny mountain in a downpour.
module SkyTest {

    (:test)
    function rainInAllItsForms(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_RAIN), :rain);
        Test.assertEqual(Sky.group(Wx.CONDITION_LIGHT_RAIN), :rain);
        Test.assertEqual(Sky.group(Wx.CONDITION_HEAVY_RAIN), :rain);
        Test.assertEqual(Sky.group(Wx.CONDITION_DRIZZLE), :rain);
        Test.assertEqual(Sky.group(Wx.CONDITION_SCATTERED_SHOWERS), :rain);
        Test.assertEqual(Sky.group(Wx.CONDITION_UNKNOWN_PRECIPITATION), :rain);
        return true;
    }

    (:test)
    function snowInAllItsForms(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_SNOW), :snow);
        Test.assertEqual(Sky.group(Wx.CONDITION_LIGHT_SNOW), :snow);
        Test.assertEqual(Sky.group(Wx.CONDITION_FLURRIES), :snow);
        Test.assertEqual(Sky.group(Wx.CONDITION_ICE), :snow);
        return true;
    }

    // Part rain, part ice: all the same picture from a watch face.
    (:test)
    function mixedPrecipitationIsSleet(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_RAIN_SNOW), :sleet);
        Test.assertEqual(Sky.group(Wx.CONDITION_WINTRY_MIX), :sleet);
        Test.assertEqual(Sky.group(Wx.CONDITION_SLEET), :sleet);
        Test.assertEqual(Sky.group(Wx.CONDITION_FREEZING_RAIN), :sleet);
        Test.assertEqual(Sky.group(Wx.CONDITION_HAIL), :sleet);
        return true;
    }

    (:test)
    function anythingViolentIsAStorm(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_THUNDERSTORMS), :storm);
        Test.assertEqual(Sky.group(Wx.CONDITION_SQUALL), :storm);
        Test.assertEqual(Sky.group(Wx.CONDITION_HURRICANE), :storm);
        Test.assertEqual(Sky.group(Wx.CONDITION_TORNADO), :storm);
        return true;
    }

    // Anything that cuts visibility without falling gets the cloud bank.
    (:test)
    function anythingYouCannotSeeThroughIsFog(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_FOG), :fog);
        Test.assertEqual(Sky.group(Wx.CONDITION_MIST), :fog);
        Test.assertEqual(Sky.group(Wx.CONDITION_HAZE), :fog);
        Test.assertEqual(Sky.group(Wx.CONDITION_SMOKE), :fog);
        Test.assertEqual(Sky.group(Wx.CONDITION_SANDSTORM), :fog);
        Test.assertEqual(Sky.group(Wx.CONDITION_VOLCANIC_ASH), :fog);
        return true;
    }

    (:test)
    function cloudHasTwoThicknesses(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_CLOUDY), :overcast);
        Test.assertEqual(Sky.group(Wx.CONDITION_MOSTLY_CLOUDY), :overcast);
        Test.assertEqual(Sky.group(Wx.CONDITION_CLOUDY_CHANCE_OF_RAIN), :overcast);
        Test.assertEqual(Sky.group(Wx.CONDITION_PARTLY_CLOUDY), :cloudy);
        Test.assertEqual(Sky.group(Wx.CONDITION_THIN_CLOUDS), :cloudy);
        Test.assertEqual(Sky.group(Wx.CONDITION_WINDY), :cloudy);
        return true;
    }

    // These four are the only ones meant to reach the fallback.
    (:test)
    function clearSkiesAndTheUnknown(logger) {
        Test.assertEqual(Sky.group(Wx.CONDITION_CLEAR), :clear);
        Test.assertEqual(Sky.group(Wx.CONDITION_FAIR), :clear);
        Test.assertEqual(Sky.group(Wx.CONDITION_MOSTLY_CLEAR), :clear);
        Test.assertEqual(Sky.group(Wx.CONDITION_UNKNOWN), :clear);
        return true;
    }

    // A condition from a firmware newer than this build must land somewhere
    // sane rather than throwing.
    (:test)
    function anUnheardOfConditionIsClear(logger) {
        Test.assertEqual(Sky.group(9999), :clear);
        Test.assertEqual(Sky.group(-1), :clear);
        return true;
    }

    // The two tables have to agree: anything thick enough to hide the sun is
    // also thick enough to drain some colour out of the scene.
    (:test)
    function closedSkiesAreAlwaysDamped(logger) {
        var closed = [ :overcast, :rain, :snow, :sleet, :storm, :fog ];
        for (var i = 0; i < closed.size(); i += 1) {
            Test.assertMessage(Sky.closedIn(closed[i]),
                               "expected closed: " + closed[i]);
            Test.assertMessage(Sky.damping(closed[i]) > 0,
                               "expected damped: " + closed[i]);
        }
        Test.assert(!Sky.closedIn(:clear));
        Test.assert(!Sky.closedIn(:cloudy));
        Test.assertEqual(Sky.damping(:clear), 0);
        return true;
    }

    (:test)
    function worseWeatherIsNeverLessGrey(logger) {
        Test.assert(Sky.damping(:storm) > Sky.damping(:rain));
        Test.assert(Sky.damping(:rain) >= Sky.damping(:sleet));
        Test.assert(Sky.damping(:sleet) > Sky.damping(:snow));
        Test.assert(Sky.damping(:snow) > Sky.damping(:overcast));
        Test.assert(Sky.damping(:overcast) > Sky.damping(:cloudy));
        Test.assert(Sky.damping(:cloudy) > Sky.damping(:clear));
        return true;
    }

    // Damping feeds Palette.damp as a percentage.
    (:test)
    function dampingIsAPercentage(logger) {
        var all = [ :clear, :cloudy, :overcast, :fog, :rain, :sleet, :snow, :storm ];
        for (var i = 0; i < all.size(); i += 1) {
            var d = Sky.damping(all[i]);
            Test.assertMessage(d >= 0 && d <= 100, "damping out of range: " + all[i]);
        }
        return true;
    }
}
