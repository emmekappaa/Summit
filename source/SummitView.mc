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
    // power gets more than that for the ten seconds or so the wrist is up,
    // and the period is fixed: see FRAME_MS.
    hidden var mTimer = null;

    // True on a device that cannot hold the mountain in an off-screen bitmap,
    // which then has to repaint it -- around a thousand draw calls -- in every
    // frame. createBufferedBitmap arrived in Connect IQ 4.0 and this app goes
    // back to 3.1, so that is a third of the device list, and they are the
    // same slow devices the watchdog was tripping on. They get a slower rate.
    hidden var mSlow = false;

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

    // The clock and the date are the same string for a whole minute, and
    // building them is not free: Gregorian.info, a handful of string
    // concatenations and, for the date, a scan of every character against the
    // pixel font. Twenty times a second that is the most expensive thing in
    // the frame and all of it garbage.
    hidden var mTextMinute = -1;
    hidden var mClockText = null;
    hidden var mDateText = null;

    // The data fields are system calls -- the forecast, the activity monitor,
    // the heart rate history, the battery -- and none of them changes more
    // than once a second. Read once a second, kept as strings.
    hidden var mFieldSecond = -1;
    hidden var mLeftText = null;
    hidden var mRightText = null;
    hidden var mBatteryText = null;
    hidden var mBatteryLevel = 0;

    function initialize() {
        WatchFace.initialize();
        var settings = System.getDeviceSettings();
        if (settings has :requiresBurnInProtection) {
            mBurnInProtect = settings.requiresBurnInProtection;
        }
        mSlow = !(Gfx has :createBufferedBitmap);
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
        mTextMinute = -1;
        mFieldSecond = -1;
    }

    // Once a minute.
    hidden function readText() {
        var minute = System.getClockTime().min;
        if (minute == mTextMinute && mClockText != null) { return; }
        mTextMinute = minute;
        mClockText = clockLine();
        mDateText = dateLine();
    }

    // Once a second.
    hidden function readFields() {
        var second = System.getTimer() / 1000;
        if (second == mFieldSecond) { return; }
        mFieldSecond = second;
        mBatteryLevel = System.getSystemStats().battery.toNumber();
        mBatteryText = mBatteryLevel.format("%d") + "%";
        mLeftText = field(mFieldLeft);
        mRightText = field(mFieldRight);
    }

    function onLayout(dc) {
        Scene.init(dc);
    }

    // The face comes up in high power without onExitSleep being called, so
    // the wake window starts here as well.
    function onShow() {
        onExitSleep();
    }

    // onShow fires on every show, not only on a wake, so the entrance clock is
    // only restarted when the face was actually asleep: restarting it in the
    // middle of the wake window replays the entrance from the top.
    function onExitSleep() {
        if (mLowPower || mTimer == null) {
            mWokeAt = System.getTimer();
            mElapsed = 0;
            mFieldSecond = -1;
        }
        mLowPower = false;
        startTimer();
        Ui.requestUpdate();
    }

    // A timer left running behind a widget is a flat battery for nothing: the
    // face is not on screen to animate.
    function onHide() {
        stopTimer();
    }

    // A timer left running in low power is a flat battery, and the system
    // takes the privilege away anyway.
    function onEnterSleep() {
        mLowPower = true;
        mElapsed = 0;        // settle on the resting pose
        stopTimer();
        Ui.requestUpdate();
    }

    // Started once per wake window and never restarted inside it. Restarting a
    // Timer resets its phase, so the frame in flight is either dropped or
    // served twice, and a face that re-tunes its period mid-window spends the
    // window stuttering.
    hidden function startTimer() {
        if (mTimer != null) { return; }
        mTimer = new Timer.Timer();
        mTimer.start(method(:onTick), mSlow ? SLOW_FRAME_MS : FRAME_MS, true);
    }

    hidden function stopTimer() {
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

    // One rate for the whole wake window, fixed, 50ms: twenty frames a second
    // is what the platform offers a watch face in high power and what the rest
    // of the store's animated faces ask for.
    //
    // An earlier version measured every frame and set the timer to three times
    // what it cost. That was wrong twice over. System.getTimer() around the
    // draw measures virtual-machine time, and on a watch face the flush to the
    // display costs an order of magnitude more than the draw calls do, so the
    // estimate was reading noise; and a period that keeps changing keeps
    // restarting the Timer. Worse, the once-a-minute frame that repaints the
    // mountain band is an expensive frame by design, and the pacer answered it
    // by clamping to a whole second and then crawling back 12% a frame -- so
    // once a minute the animation stalled for several seconds. Those stalls
    // were the stutter.
    //
    // Nothing here depends on the rate being met. Every element is positioned
    // from the milliseconds since the wrist came up, so a device that cannot
    // hold 20fps shows fewer frames of the same movement, which is the point
    // of asking at a fixed rate and not caring whether every ask lands.
    const FRAME_MS = 50;

    // What a device without off-screen bitmaps gets instead. Still fixed, still
    // a multiple of nothing it has to hit, and still slow enough that the
    // mountain repaint has the frame to itself.
    const SLOW_FRAME_MS = 250;

    function onUpdate(dc) {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);
        }

        var st = DayClock.state();

        if (mLowPower && mBurnInProtect) {
            drawAlwaysOn(dc, st);
            return;
        }

        mElapsed = mLowPower ? 0 : System.getTimer() - mWokeAt;
        drawFull(dc, st);

        // The buffer can also simply fail to allocate on a device that has the
        // call, and then the mountain is in every frame just the same. Checked
        // after the first draw, because that is what creates it, and latching:
        // a rate that can go back up is a rate that oscillates.
        if (!mSlow && !Scene.buffered()) {
            mSlow = true;
            stopTimer();
            startTimer();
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
        readText();
        readFields();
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

        Scene.drawClock(dc, mClockText, mClockColour,
                        clockRow - 5 * (100 - clockIn) / 100);
        if (dateIn > 0) {
            PixelText.centred(dc, small, mDateText,
                              dateRow - 4 * (100 - dateIn) / 100, Palette.TEXT);
        }
        if (fieldIn > 0) {
            var slide = 8 * (100 - fieldIn) / 100;
            if (mLeftText != null) {
                PixelText.draw(dc, small, mLeftText,
                               (Scene.cols * 0.20).toNumber() - slide,
                               row, Palette.TEXT);
            }
            if (mRightText != null) {
                var w = PixelText.width(small[0], small[1], mRightText);
                PixelText.draw(dc, small, mRightText,
                               (Scene.cols * 0.80).toNumber() - w + slide, row,
                               Palette.TEXT);
            }
        }

        // Segments and percentage centred as one group, so the pair stays put
        // whatever the number reads.
        var tw = PixelText.width(small[0], small[1], mBatteryText);
        var c0 = (Scene.cols - (Scene.SEGMENT_W + 4 + tw)) / 2;
        var battRow = (Scene.rows * 0.905).toNumber();
        Scene.drawSegments(dc, c0, battRow + 2, mBatteryLevel, ease(260, 560));
        PixelText.draw(dc, small, mBatteryText, c0 + Scene.SEGMENT_W + 4, battRow,
                       Palette.TEXT);
    }

    // Reading the forecast every second would be wasted work: it changes on
    // the order of an hour. Once a minute, and the palette with it.
    hidden function palette(phase) {
        var minute = System.getClockTime().min;
        if (minute != mSkyMinute) {
            mSkyMinute = minute;
            var sky = mWeatherOn ? Sky.current() : :clear;
            // Only a real change is worth invalidating for. Dropping the
            // palette every minute whether the forecast had moved or not
            // repainted the mountain band -- a thousand draw calls -- inside
            // an animation frame, once a minute, for nothing.
            if (sky != mSky) {
                mSky = sky;
                mPhase = null;
            }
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
