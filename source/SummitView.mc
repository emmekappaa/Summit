using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.System;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.ActivityMonitor;
using Toybox.Application.Properties as Props;

class SummitView extends Ui.WatchFace {

    hidden var mLowPower = false;
    hidden var mBurnInProtect = false;
    hidden var mFrame = 0;

    function initialize() {
        WatchFace.initialize();
        var settings = System.getDeviceSettings();
        if (settings has :requiresBurnInProtection) {
            mBurnInProtect = settings.requiresBurnInProtection;
        }
    }

    function onLayout(dc) {
        Scene.init(dc);
    }

    function onShow() {
    }

    function onExitSleep() {
        mLowPower = false;
        Ui.requestUpdate();
    }

    function onEnterSleep() {
        mLowPower = true;
        mFrame = 0;          // settle on the flat flag frame
        Ui.requestUpdate();
    }

    function onUpdate(dc) {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);
        }

        var st = DayClock.state();

        if (mLowPower && mBurnInProtect) {
            drawAlwaysOn(dc, st);
            return;
        }

        // In high power the system calls this once a second, which is the only
        // window Garmin gives us to animate.
        if (!mLowPower) {
            mFrame += 1;
        }
        drawFull(dc, st);
    }

    hidden function drawFull(dc, st) {
        var progress = st[:progress];
        var night = (st[:phase] == :night);
        var pal = Palette.phase(st[:phase]);
        var clockColour = Palette.colour(setting("clockColour", 0), 0);
        var sprites = Palette.sprite(Palette.colour(setting("jacketColour", 0), 0),
                                     Palette.colour(setting("ropeColour", 10), 10));

        Scene.drawSky(dc, pal, night, mFrame);
        Scene.drawSunMoon(dc, night, progress, sprites);
        Scene.drawMountain(dc, pal);
        Scene.drawFlag(dc, mFrame, sprites);
        Scene.drawClimber(dc, progress, sprites, setting("ropePartner", false));

        // Stacked by font height: the rows cannot collide at any screen size.
        var small = PixelText.small();
        var dateRow = (Scene.rows * 0.09).toNumber();
        var clockRow = dateRow + Art.FONT_SMALL_H + 2;
        var row = clockRow + Art.FONT_BIG_H + 4;

        PixelText.centred(dc, small, dateLine(), dateRow, Palette.TEXT);
        PixelText.centredShadowed(dc, PixelText.big(), clockLine(), clockRow,
                                  clockColour, Palette.darken(clockColour, 35, 100));
        var left = field(setting("fieldLeft", 1));
        if (left != null) {
            PixelText.draw(dc, small, left, (Scene.cols * 0.20).toNumber(), row,
                           Palette.TEXT);
        }
        var right = field(setting("fieldRight", 2));
        if (right != null) {
            var w = PixelText.width(small[0], small[1], right);
            PixelText.draw(dc, small, right, (Scene.cols * 0.80).toNumber() - w, row,
                           Palette.TEXT);
        }
        PixelText.centred(dc, small, batteryLine(), (Scene.rows * 0.915).toNumber(),
                          Palette.TEXT);
    }

    // AMOLED always-on. Two rules: at most ~10% of pixels lit, and nothing lit
    // for longer than three minutes. Measured by tools/aod_check.py, which is
    // how these numbers were chosen rather than guessed.
    //
    // Everything is drawn as outlines, so features are one cell thick; the
    // whole image shifts on a four-step cycle; and the scene is drawn on
    // alternate minutes only, because shifting an outline can still leave a
    // pixel lit where another part of it lands, whereas going dark cannot.
    hidden const AOD_JITTER = [ 0, 0, -1, 0, 0, -1, 0, 1 ];

    hidden function drawAlwaysOn(dc, st) {
        dc.setColor(Gfx.COLOR_BLACK, Gfx.COLOR_BLACK);
        dc.clear();

        var minute = System.getClockTime().min;
        var step = (minute % 4) * 2;
        var jx = AOD_JITTER[step];
        var jy = AOD_JITTER[step + 1];

        if (minute % 2 == 0) {
            var col = Scene.climberCol(st[:progress]);
            Scene.drawOutline(dc, Art.CLIMBER_CLIMB,
                              col - Art.CLIMBER_CLIMB_W / 2 + jx,
                              Scene.ridge(Art.RIDGE_MAIN, col) - Art.CLIMBER_CLIMB_H + 1 + jy,
                              0x555555);

            dc.setColor(0x333333, Gfx.COLOR_TRANSPARENT);
            for (var c = 0; c < Scene.cols; c += 3) {
                dc.fillRectangle(Scene.px(c),
                                 Scene.py(Scene.ridge(Art.RIDGE_MAIN, c) + jy),
                                 Scene.cell, Scene.cell);
            }
        }

        var font = [ Art.FONT_AOD_CHARS, Art.FONT_AOD_W,
                     Art.FONT_AOD_OFF, Art.FONT_AOD_RUNS ];
        var text = clockLine();
        var w = PixelText.width(font[0], font[1], text);
        PixelText.draw(dc, font, text, (Scene.cols - w) / 2 + jx,
                       (Scene.rows * 0.09).toNumber() + Art.FONT_SMALL_H + 2 + jy,
                       0x888888);
    }

    hidden function clockLine() {
        var clock = System.getClockTime();
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) { hour = 12; }
        }
        return hour.format("%02d") + ":" + clock.min.format("%02d");
    }

    // FORMAT_MEDIUM gives the weekday and month in the watch's own language,
    // which is what we want -- but the pixel font only carries A-Z and digits.
    // Anything else (accents, Cyrillic, CJK) would silently drop characters,
    // so those languages get a numeric date instead of a broken one.
    hidden function dateLine() {
        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var text = (now.day_of_week + " " + now.day.format("%d") + " " + now.month).toUpper();
        if (renderable(text)) {
            return text;
        }
        var short = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return short.day.format("%d") + "." + short.month.format("%d");
    }

    hidden function renderable(text) {
        for (var i = 0; i < text.length(); i += 1) {
            if (Art.FONT_SMALL_CHARS.find(text.substring(i, i + 1)) == null) {
                return false;
            }
        }
        return true;
    }

    // 0 off, 1 temperature, 2 steps, 3 heart rate, 4 calories,
    // 5 distance, 6 floors climbed, 7 battery.
    hidden function field(id) {
        if (id == null || id == 0) { return null; }
        if (id == 1) { return temperature(); }
        if (id == 7) { return batteryLine(); }

        var info = ActivityMonitor.getInfo();
        if (info == null) { return null; }

        if (id == 2 && info.steps != null) {
            return info.steps.format("%d");
        }
        if (id == 3) { return heartRate(); }
        if (id == 4 && info.calories != null) {
            return info.calories.format("%d") + "C";
        }
        if (id == 5 && info.distance != null) {
            var km = info.distance / 100000.0;
            if (System.getDeviceSettings().distanceUnits != System.UNIT_METRIC) {
                km = km * 0.621371;
            }
            return km.format("%.1f");
        }
        if (id == 6 && (info has :floorsClimbed) && info.floorsClimbed != null) {
            return info.floorsClimbed.format("%d") + "F";
        }
        return null;
    }

    hidden function temperature() {
        if (!(Toybox has :Weather)) { return null; }
        var conditions = Toybox.Weather.getCurrentConditions();
        if (conditions == null || conditions.temperature == null) { return null; }
        var degrees = conditions.temperature;
        if (System.getDeviceSettings().temperatureUnits != System.UNIT_METRIC) {
            degrees = degrees * 9 / 5 + 32;
        }
        return degrees.format("%d") + "*";
    }

    hidden function heartRate() {
        if (!(ActivityMonitor has :getHeartRateHistory)) { return null; }
        var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
        if (sample == null || sample.heartRate == null
            || sample.heartRate == ActivityMonitor.INVALID_HR_SAMPLE) {
            return null;
        }
        return sample.heartRate.format("%d");
    }

    hidden function batteryLine() {
        return System.getSystemStats().battery.format("%d") + "%";
    }

    hidden function setting(key, fallback) {
        var value = null;
        try {
            value = Props.getValue(key);
        } catch (e) {
            value = null;
        }
        return (value == null) ? fallback : value;
    }
}
