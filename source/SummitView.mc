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
        var theme = Palette.theme(setting("themeColor", 0));
        var sprites = Palette.sprite(theme);

        Scene.drawSky(dc, pal, night, mFrame);
        Scene.drawSunMoon(dc, night, progress, sprites);
        Scene.drawMountain(dc, pal);
        Scene.drawFlag(dc, mFrame, sprites);
        Scene.drawClimber(dc, progress, sprites);

        var small = PixelText.small();
        PixelText.centred(dc, small, dateLine(), (Scene.rows * 0.11).toNumber(),
                          Palette.TEXT);
        PixelText.centredShadowed(dc, PixelText.big(), clockLine(),
                                  (Scene.rows * 0.17).toNumber(), theme,
                                  Palette.darken(theme, 35, 100));

        var row = (Scene.rows * 0.29).toNumber();
        var left = temperatureLine();
        if (left != null) {
            PixelText.draw(dc, small, left, (Scene.cols * 0.20).toNumber(), row,
                           Palette.TEXT);
        }
        var right = stepsLine();
        if (right != null) {
            var w = PixelText.width(small[0], small[1], right);
            PixelText.draw(dc, small, right, (Scene.cols * 0.80).toNumber() - w, row,
                           Palette.TEXT);
        }
        PixelText.centred(dc, small, batteryLine(), (Scene.rows * 0.915).toNumber(),
                          Palette.TEXT);
    }

    // AMOLED always-on: at most ~10% of pixels lit, and nothing lit for longer
    // than three minutes, so this is a dim silhouette nudged every minute.
    hidden function drawAlwaysOn(dc, st) {
        dc.setColor(Gfx.COLOR_BLACK, Gfx.COLOR_BLACK);
        dc.clear();

        var clock = System.getClockTime();
        var jx = (clock.min % 3) - 1;
        var jy = ((clock.min / 3) % 3) - 1;

        var dim = new [14];
        for (var i = 0; i < 14; i += 1) { dim[i] = 0x555555; }

        var col = Scene.climberCol(st[:progress]);
        Scene.drawSprite(dc, Art.CLIMBER_CLIMB, col - Art.CLIMBER_CLIMB_W / 2 + jx,
                         Scene.ridge(Art.RIDGE_MAIN, col) - Art.CLIMBER_CLIMB_H + 1 + jy,
                         dim);

        dc.setColor(0x333333, Gfx.COLOR_TRANSPARENT);
        for (var c = 0; c < Scene.cols; c += 3) {
            dc.fillRectangle(Scene.px(c), Scene.py(Scene.ridge(Art.RIDGE_MAIN, c) + jy),
                             Scene.cell, Scene.cell);
        }

        var font = PixelText.big();
        var text = clockLine();
        var w = PixelText.width(font[0], font[1], text);
        PixelText.draw(dc, font, text, (Scene.cols - w) / 2 + jx,
                       (Scene.rows * 0.17).toNumber() + jy, 0x888888);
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

    hidden function dateLine() {
        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        return (now.day_of_week + " " + now.day.format("%d") + " " + now.month).toUpper();
    }

    hidden function temperatureLine() {
        if (!(Toybox has :Weather)) { return null; }
        var conditions = Toybox.Weather.getCurrentConditions();
        if (conditions == null || conditions.temperature == null) { return null; }
        var degrees = conditions.temperature;
        if (System.getDeviceSettings().temperatureUnits != System.UNIT_METRIC) {
            degrees = degrees * 9 / 5 + 32;
        }
        return degrees.format("%d") + "*";
    }

    hidden function stepsLine() {
        if (!setting("showSteps", true)) { return null; }
        var info = ActivityMonitor.getInfo();
        if (info == null || info.steps == null) { return null; }
        return info.steps.format("%d");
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
