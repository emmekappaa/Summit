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

    // Everything that moves is a function of this: milliseconds since the
    // wrist came up. Zero while asleep, which is the resting pose.
    hidden var mWokeAt = 0;
    hidden var mElapsed = 0;

    // The system draws a watch face once a second on its own. A timer in high
    // power gets us more than that, but how many more depends entirely on how
    // long a frame takes on this particular device, which is not something to
    // guess at from a desk: it is measured here, on the first frames of the
    // first wrist raise, and the timer is set to leave the CPU idle two thirds
    // of the time.
    hidden var mTimer = null;
    hidden var mPeriod = 0;      // what a frame says we can afford
    hidden var mRunning = 0;     // what the timer is actually set to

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
        Scene.forgetPoses();
    }

    function onLayout(dc) {
        Scene.init(dc);
    }

    // The face comes up in high power without onExitSleep being called, so
    // the wake window starts here as well.
    function onShow() {
        onExitSleep();
    }

    function onExitSleep() {
        mLowPower = false;
        mWokeAt = System.getTimer();
        mElapsed = 0;
        startTimer(mPeriod == 0 ? MIN_PERIOD : mPeriod);
        Ui.requestUpdate();
    }

    // A timer left running in low power is a flat battery, and the system
    // takes the privilege away anyway.
    function onEnterSleep() {
        mLowPower = true;
        mElapsed = 0;        // settle on the resting pose
        stopTimer();
        Ui.requestUpdate();
    }

    hidden function startTimer(period) {
        stopTimer();
        if (period <= 0 || period >= MAX_PERIOD) { return; }
        mRunning = period;
        mTimer = new Timer.Timer();
        mTimer.start(method(:onTick), period, true);
    }

    hidden function stopTimer() {
        mRunning = 0;
        if (mTimer != null) {
            mTimer.stop();
            mTimer = null;
        }
    }

    // The return type is spelled out because Timer.start() wants a
    // Method() as Void and will not take an untyped one.
    function onTick() as Void {
        Ui.requestUpdate();
    }

    // The entrance is worth real frames; the rest of the window is not. Once
    // it has played, the rate drops to something that still carries the stars
    // and the axe without spending the whole wake window redrawing.
    const ENTRANCE_MS = 900;
    const IDLE_PERIOD = 200;
    const MIN_PERIOD = 50;
    const MAX_PERIOD = 1000;

    function onUpdate(dc) {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);
        }

        var st = DayClock.state();

        if (mLowPower && mBurnInProtect) {
            drawAlwaysOn(dc, st);
            return;
        }

        var t0 = System.getTimer();
        mElapsed = mLowPower ? 0 : t0 - mWokeAt;
        drawFull(dc, st);
        if (mLowPower) { return; }
        pace(System.getTimer() - t0);
    }

    // Three times the cost of a frame, so the CPU is idle two thirds of the
    // time: the rate is whatever that works out to on this watch. A slow frame
    // is believed immediately and a fast one only pulls the rate back up a
    // little, so the face settles on something it can hold rather than
    // oscillating around a frame that was cheap by luck.
    //
    // The entrance is worth real frames; the rest of the wake window is not,
    // and runs slower.
    hidden function pace(cost) {
        var want = cost * 3;
        if (want < MIN_PERIOD) { want = MIN_PERIOD; }
        if (want > MAX_PERIOD) { want = MAX_PERIOD; }
        if (want > mPeriod) {
            mPeriod = want;
        } else {
            mPeriod -= (mPeriod - want) / 8;
        }

        var target = mPeriod;
        if (mElapsed > ENTRANCE_MS && target < IDLE_PERIOD) {
            target = IDLE_PERIOD;
        }
        // Restarting the timer on every small drift would cost more than it
        // saves: only a real change is worth acting on.
        if (mRunning == 0 || target > mRunning * 5 / 4 || target * 5 / 4 < mRunning) {
            startTimer(target);
        }
    }

    // How far an element is into its entrance, 0 to 100, measured in
    // milliseconds rather than in frames: a slow device shows fewer frames of
    // the same movement instead of a slower movement. Quadratic ease-out.
    hidden function ease(start, span) {
        if (mLowPower) { return 100; }
        var t = mElapsed - start;
        if (t <= 0) { return 0; }
        if (t >= span) { return 100; }
        var left = 100 - t * 100 / span;
        return 100 - left * left / 100;
    }

    hidden function drawFull(dc, st) {
        var progress = st[:progress];
        var night = (st[:phase] == :night);
        var pal = palette(st[:phase]);
        var t = mElapsed;
        Scene.drawSky(dc, pal, night, t, mSky);
        if (!Sky.closedIn(mSky)) {
            Scene.drawSunMoon(dc, night, progress, mSprites);
        }
        Scene.drawMountain(dc, pal);
        Scene.drawFlag(dc, t, mSprites);
        Scene.drawClimber(dc, progress, mSprites, mPartnerSprites, mPartner, t);
        Scene.drawWeather(dc, pal, mSky, t);

        // Stacked by font height: the rows cannot collide at any screen size.
        var small = PixelText.SMALL;
        var dateRow = (Scene.rows * 0.09).toNumber();
        var clockRow = dateRow + Art.FONT_SMALL_H + 2;
        var row = clockRow + Art.FONT_BIG_H + 4;

        // The wake-up, in under a second: the clock settles down into place,
        // the date follows it, the fields come in from their edges and the
        // battery lights up a segment at a time.
        var clockIn = ease(0, 420);
        var dateIn = ease(120, 360);
        var fieldIn = ease(220, 380);

        Scene.drawClock(dc, clockLine(), mClockColour,
                        clockRow - 5 * (100 - clockIn) / 100);
        if (dateIn > 0) {
            PixelText.centred(dc, small, dateLine(),
                              dateRow - 4 * (100 - dateIn) / 100, Palette.TEXT);
        }
        if (fieldIn > 0) {
            var slide = 8 * (100 - fieldIn) / 100;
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
        Scene.drawSegments(dc, c0, battRow + 2, battery, ease(260, 560));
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
            Scene.prepareBand(mPal);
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
