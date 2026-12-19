using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.System;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.ActivityMonitor;
using Toybox.Application.Properties as Props;
using Toybox.Timer;

class SummitView extends Ui.WatchFace {

    hidden var mLowPower = false;
    hidden var mBurnInProtect = false;
    hidden var mTimer = null;

    // Redraws since the wrist came up, at Scene.animHz() a second. The scene's
    // own animations want whole seconds, so they divide it back down.
    hidden var mTick = 0;

    // Settings resolved into colours once, not on every draw.
    hidden var mSprites = null;
    hidden var mPartnerSprites = null;
    hidden var mClockColour = 0;
    hidden var mPartner = false;
    hidden var mFieldLeft = 1;
    hidden var mFieldRight = 2;
    hidden var mWeatherOn = true;

    // The forecast is re-read once a minute, and the damped palette rebuilt
    // only when the sky or the time of day actually changes.
    hidden var mSky = :clear;
    hidden var mSkyMinute = -1;
    hidden var mPhase = null;
    hidden var mPal = null;

    function initialize() {
        WatchFace.initialize();
        var settings = System.getDeviceSettings();
        if (settings has :requiresBurnInProtection) {
            mBurnInProtect = settings.requiresBurnInProtection;
        }
        readSettings();
    }

    function readSettings() {
        var jacket = Palette.colour(setting("jacketColour", 0), 0);
        var rope = Palette.colour(setting("ropeColour", 10), 10);
        mSprites = Palette.sprite(jacket, rope);
        mPartnerSprites = Palette.sprite(Palette.scale(jacket, 60, 100), rope);
        mClockColour = Palette.colour(setting("clockColour", 0), 0);
        mPartner = setting("ropePartner", false);
        mFieldLeft = setting("fieldLeft", 1);
        mFieldRight = setting("fieldRight", 2);
        mWeatherOn = setting("weatherEffects", true);
        mSkyMinute = -1;
    }

    function onLayout(dc) {
        Scene.init(dc);
    }

    function onShow() {
    }

    function onExitSleep() {
        mLowPower = false;
        mTick = 0;           // the entrance plays again on every wrist raise
        var hz = Scene.animHz();
        if (hz > 1 && mTimer == null) {
            mTimer = new Timer.Timer();
            mTimer.start(method(:onTick), 1000 / hz, true);
        }
        Ui.requestUpdate();
    }

    // Timers are a high power privilege and the system takes them away in low
    // power. Stopping it here is not housekeeping: a timer left running is a
    // flat battery.
    function onEnterSleep() {
        mLowPower = true;
        mTick = 0;           // settle on the flat flag frame
        if (mTimer != null) {
            mTimer.stop();
            mTimer = null;
        }
        Ui.requestUpdate();
    }

    // The return type is spelled out because Timer.start() wants a
    // Method() as Void and will not take an untyped one.
    function onTick() as Void {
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
        // window Garmin gives us to animate. Counted after drawing, so the
        // first frame of a wrist raise is frame zero.
        drawFull(dc, st);
        if (mLowPower) { return; }
        mTick += 1;

        // The fast timer exists for the entrance and nothing else. Once that
        // has played, stop it and let the system's own once-a-second updates
        // carry the flag and the stars: a tenfold redraw rate held for the
        // whole ten second window would be ten times the work and the battery
        // for an animation that has already finished.
        if (mTimer != null && mTick > Scene.animHz() * 3 / 2) {
            mTimer.stop();
            mTimer = null;
        }
    }

    // How far an element is into its entrance, 0 to 100, measured in redraws
    // rather than seconds. Quadratic ease-out: it arrives quickly and settles.
    //
    // Where there is no timer the spans collapse to zero and this becomes a
    // plain appearance on the right tick, which is the best a face redrawn
    // once a second can do. In low power there is no window at all.
    hidden function ease(start, span) {
        if (mLowPower) { return 100; }
        var t = mTick - start;
        if (t <= 0) { return 0; }
        if (span <= 0 || t >= span) { return 100; }
        var left = 100 - t * 100 / span;
        return 100 - left * left / 100;
    }

    // What the flag, the stars and the climber beat to. Taken from the clock
    // rather than counted in redraws, so the beat is the same whether the face
    // is being drawn ten times a second during the entrance or once a second
    // after it. Asleep it is always zero: the resting pose.
    hidden function seconds() {
        return mLowPower ? 0 : System.getClockTime().sec;
    }

    hidden function drawFull(dc, st) {
        var progress = st[:progress];
        var night = (st[:phase] == :night);
        var pal = palette(st[:phase]);
        var beat = seconds();
        Scene.drawSky(dc, pal, night, beat, mSky);
        if (!Sky.closedIn(mSky)) {
            Scene.drawSunMoon(dc, night, progress, mSprites);
        }
        Scene.drawMountain(dc, pal);
        Scene.drawFlag(dc, beat, mSprites);
        Scene.drawClimber(dc, progress, mSprites, mPartnerSprites, mPartner, beat);
        Scene.drawWeather(dc, pal, mSky, beat);

        // Stacked by font height: the rows cannot collide at any screen size.
        var small = PixelText.SMALL;
        var dateRow = (Scene.rows * 0.09).toNumber();
        var clockRow = dateRow + Art.FONT_SMALL_H + 2;
        var row = clockRow + Art.FONT_BIG_H + 4;

        // The whole entrance runs inside the first second: the clock settles
        // first, the date drops onto it, the fields come in from their edges.
        // Fast enough that it reads as the face waking up rather than as an
        // animation you have to sit through.
        var hz = Scene.animHz();
        var clockIn = ease(0, hz * 2 / 5);
        var dateIn = ease(hz / 10, hz * 3 / 10);
        var fieldIn = ease(hz / 5, hz * 3 / 10);

        PixelText.centredShadowed(dc, PixelText.BIG, clockLine(),
                                  clockRow + 6 * (100 - clockIn) / 100,
                                  mClockColour, Palette.scale(mClockColour, 35, 100));
        if (dateIn > 0) {
            PixelText.centred(dc, small, dateLine(),
                              dateRow - (Art.FONT_SMALL_H + 2) * (100 - dateIn) / 100,
                              Palette.TEXT);
        }
        if (fieldIn > 0) {
            var slide = 10 * (100 - fieldIn) / 100;
            var left = field(mFieldLeft);
            if (left != null) {
                PixelText.draw(dc, small, left, (Scene.cols * 0.20).toNumber() - slide,
                               row, Palette.TEXT);
            }
            var right = field(mFieldRight);
            if (right != null) {
                var w = PixelText.width(small[0], small[1], right);
                PixelText.draw(dc, small, right,
                               (Scene.cols * 0.80).toNumber() - w + slide, row,
                               Palette.TEXT);
            }
        }

        // Segments and percentage centred as one group, so the pair stays put
        // whatever the number reads.
        var battery = System.getSystemStats().battery.toNumber();
        var text = batteryLine();
        var tw = PixelText.width(small[0], small[1], text);
        var c0 = (Scene.cols - (Scene.SEGMENT_W + 4 + tw)) / 2;
        var battRow = (Scene.rows * 0.905).toNumber();
        Scene.drawSegments(dc, c0, battRow + 2, battery, ease(hz / 5, hz * 2 / 5));
        PixelText.draw(dc, small, text, c0 + Scene.SEGMENT_W + 4, battRow, Palette.TEXT);
    }

    // Reading the forecast every second would be wasted work: it changes on
    // the order of an hour. Once a minute, and the palette with it.
    hidden function palette(phase) {
        var minute = System.getClockTime().min;
        if (minute != mSkyMinute) {
            mSkyMinute = minute;
            mSky = mWeatherOn ? Sky.current() : :clear;
            mPhase = null;
        }
        if (phase != mPhase || mPal == null) {
            mPhase = phase;
            var base = Palette.phase(phase);
            var wash = Sky.damping(mSky);
            mPal = (wash == 0) ? base : Palette.damp(base, wash);
        }
        return mPal;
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
                              Scene.ridgeAt(col) - Art.CLIMBER_CLIMB_H + 1 + jy,
                              0x555555);

            dc.setColor(0x333333, Gfx.COLOR_TRANSPARENT);
            for (var c = 0; c < Scene.cols; c += 3) {
                dc.fillRectangle(Scene.px(c),
                                 Scene.py(Scene.ridgeAt(c) + jy),
                                 Scene.cell, Scene.cell);
            }
        }

        var font = PixelText.AOD;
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
