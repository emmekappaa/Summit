using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.System;
using Toybox.Activity;
using Toybox.Position;
using Toybox.Application.Storage as Storage;

// How far through the *useful* part of the day we are: sunrise is the foot of
// the climb, sunset is the summit. Falls back to 07:00-21:00 when the watch has
// never had a GPS fix, or on devices older than API 3.3 (no Weather.getSunrise).
module DayClock {

    const FALLBACK_SUNRISE = 7 * 60;
    const FALLBACK_SUNSET  = 21 * 60;

    // Fraction of the daylight window spent in the dawn / dusk colour phases.
    const DAWN_SHARE = 0.10;
    const DUSK_SHARE = 0.12;

    function state() {
        var now = System.getClockTime();
        var window = daylight();
        return resolve(now.hour * 60 + now.min, window[0], window[1]);
    }

    // The whole day-to-mountain mapping, with no clock and no GPS inside it:
    // minutes past midnight in, position and phase out. Pure on purpose, so
    // tests/DayClockTest.mc can walk it across its boundaries.
    function resolve(nowMin, sunrise, sunset) {
        if (sunset <= sunrise) {
            sunrise = FALLBACK_SUNRISE;
            sunset = FALLBACK_SUNSET;
        }

        var progress;
        var phase;
        if (nowMin <= sunrise) {
            progress = 0.0;
            phase = :night;
        } else if (nowMin >= sunset) {
            progress = 1.0;
            phase = :night;
        } else {
            progress = (nowMin - sunrise).toFloat() / (sunset - sunrise).toFloat();
            if (progress < DAWN_SHARE) {
                phase = :dawn;
            } else if (progress > 1.0 - DUSK_SHARE) {
                phase = :dusk;
            } else {
                phase = :day;
            }
        }

        return { :progress => progress, :phase => phase,
                 :sunrise => sunrise, :sunset => sunset };
    }

    // [sunriseMinutes, sunsetMinutes] in local time.
    function daylight() {
        var loc = location();
        if (loc == null || !(Toybox has :Weather)) {
            return [ FALLBACK_SUNRISE, FALLBACK_SUNSET ];
        }
        if (!(Toybox.Weather has :getSunrise)) {
            return [ FALLBACK_SUNRISE, FALLBACK_SUNSET ];
        }

        var today = Time.now();
        var rise = Toybox.Weather.getSunrise(loc, today);
        var set = Toybox.Weather.getSunset(loc, today);
        if (rise == null || set == null) {
            return [ FALLBACK_SUNRISE, FALLBACK_SUNSET ];
        }
        return [ minutesOf(rise), minutesOf(set) ];
    }

    function minutesOf(moment) {
        var info = Gregorian.info(moment, Time.FORMAT_SHORT);
        return info.hour * 60 + info.min;
    }

    // Last known position, cached so the watch face still works indoors.
    function location() {
        var info = Activity.getActivityInfo();
        if (info != null && info.currentLocation != null) {
            return remember(info.currentLocation);
        }

        if (Position has :getInfo) {
            var pos = Position.getInfo();
            if (pos != null && pos.position != null) {
                var deg = pos.position.toDegrees();
                // (0,0) means "no fix yet" rather than a point in the Atlantic.
                if (deg[0] != 0 || deg[1] != 0) {
                    return remember(pos.position);
                }
            }
        }

        // Stored as two scalars rather than an array: Storage hands back an
        // untyped value and the compiler will not index it.
        var lat = Storage.getValue("lat");
        var lon = Storage.getValue("lon");
        if (lat != null && lon != null) {
            return new Position.Location({
                :latitude => lat, :longitude => lon, :format => :degrees
            });
        }
        return null;
    }

    function remember(loc) {
        var deg = loc.toDegrees();
        Storage.setValue("lat", deg[0]);
        Storage.setValue("lon", deg[1]);
        return loc;
    }
}
