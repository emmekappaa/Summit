using Toybox.Weather as Wx;

// What the watch's own forecast says the sky is doing, reduced to the eight
// states the scene can draw: :clear, :cloudy, :overcast, :fog, :rain, :sleet,
// :snow and :storm. Garmin reports fifty-odd conditions and most of them
// differ only in wording, so they are folded together here rather than in the
// renderer.
module Sky {

    function current() {
        if (!(Toybox has :Weather)) { return :clear; }
        var now = Wx.getCurrentConditions();
        if (now == null || now.condition == null) { return :clear; }
        return group(now.condition);
    }

    // Compared against the symbolic constants rather than their numbers: the
    // values are not part of the documented contract, the names are.
    function group(c) {
        if (c == Wx.CONDITION_RAIN || c == Wx.CONDITION_LIGHT_RAIN
            || c == Wx.CONDITION_HEAVY_RAIN || c == Wx.CONDITION_SHOWERS
            || c == Wx.CONDITION_LIGHT_SHOWERS || c == Wx.CONDITION_HEAVY_SHOWERS
            || c == Wx.CONDITION_SCATTERED_SHOWERS || c == Wx.CONDITION_DRIZZLE
            || c == Wx.CONDITION_UNKNOWN_PRECIPITATION) {
            return :rain;
        }
        if (c == Wx.CONDITION_SNOW || c == Wx.CONDITION_LIGHT_SNOW
            || c == Wx.CONDITION_HEAVY_SNOW || c == Wx.CONDITION_FLURRIES
            || c == Wx.CONDITION_ICE_SNOW || c == Wx.CONDITION_ICE) {
            return :snow;
        }
        // Everything that falls as part rain, part ice looks the same from a
        // watch face: snow with a harder sky behind it.
        if (c == Wx.CONDITION_RAIN_SNOW || c == Wx.CONDITION_LIGHT_RAIN_SNOW
            || c == Wx.CONDITION_HEAVY_RAIN_SNOW || c == Wx.CONDITION_WINTRY_MIX
            || c == Wx.CONDITION_SLEET || c == Wx.CONDITION_FREEZING_RAIN
            || c == Wx.CONDITION_HAIL) {
            return :sleet;
        }
        if (c == Wx.CONDITION_THUNDERSTORMS || c == Wx.CONDITION_SCATTERED_THUNDERSTORMS
            || c == Wx.CONDITION_SQUALL || c == Wx.CONDITION_TROPICAL_STORM
            || c == Wx.CONDITION_HURRICANE || c == Wx.CONDITION_TORNADO) {
            return :storm;
        }
        if (c == Wx.CONDITION_FOG || c == Wx.CONDITION_MIST
            || c == Wx.CONDITION_HAZE || c == Wx.CONDITION_HAZY
            || c == Wx.CONDITION_SMOKE || c == Wx.CONDITION_DUST
            || c == Wx.CONDITION_SAND || c == Wx.CONDITION_SANDSTORM
            || c == Wx.CONDITION_VOLCANIC_ASH) {
            return :fog;
        }
        if (c == Wx.CONDITION_CLOUDY || c == Wx.CONDITION_MOSTLY_CLOUDY
            || c == Wx.CONDITION_CLOUDY_CHANCE_OF_RAIN
            || c == Wx.CONDITION_CLOUDY_CHANCE_OF_SNOW
            || c == Wx.CONDITION_CLOUDY_CHANCE_OF_RAIN_SNOW) {
            return :overcast;
        }
        if (c == Wx.CONDITION_PARTLY_CLOUDY || c == Wx.CONDITION_PARTLY_CLEAR
            || c == Wx.CONDITION_THIN_CLOUDS || c == Wx.CONDITION_WINDY
            || c == Wx.CONDITION_CHANCE_OF_SHOWERS
            || c == Wx.CONDITION_CHANCE_OF_SNOW
            || c == Wx.CONDITION_CHANCE_OF_RAIN_SNOW
            || c == Wx.CONDITION_CHANCE_OF_THUNDERSTORMS) {
            return :cloudy;
        }
        // CLEAR, FAIR, MOSTLY_CLEAR, UNKNOWN and anything a future firmware adds.
        return :clear;
    }

    // True when the cloud deck would be thick enough to hide the sun, the moon
    // and the stars.
    function closedIn(sky) {
        return sky == :overcast || sky == :rain || sky == :snow
            || sky == :sleet || sky == :storm || sky == :fog;
    }

    // How far the phase palette is washed toward grey, in percent.
    function damping(sky) {
        if (sky == :storm) { return 55; }
        if (sky == :rain || sky == :fog) { return 45; }
        if (sky == :sleet) { return 38; }
        if (sky == :snow) { return 30; }
        if (sky == :overcast) { return 28; }
        if (sky == :cloudy) { return 10; }
        return 0;
    }
}
