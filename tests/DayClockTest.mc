using Toybox.Test;

// DayClock.resolve() is the whole concept of the face in one function: how far
// up the mountain the climber stands, and which palette the scene wears. It is
// also invisible when wrong -- a climber at the wrong height looks exactly
// like a climber at the right one -- so it is worth walking across its edges.
module DayClockTest {

    const SUNRISE = 6 * 60 + 30;      // 06:30
    const SUNSET = 20 * 60 + 30;      // 20:30

    function at(minutes) {
        return DayClock.resolve(minutes, SUNRISE, SUNSET);
    }

    (:test)
    function beforeSunriseWaitsAtTheFoot(logger) {
        var st = at(3 * 60);
        Test.assertEqual(st[:progress], 0.0);
        Test.assertEqual(st[:phase], :night);
        return true;
    }

    // The boundary is inclusive: at sunrise exactly he has not set off yet.
    (:test)
    function sunriseItselfIsStillNight(logger) {
        var st = at(SUNRISE);
        Test.assertEqual(st[:progress], 0.0);
        Test.assertEqual(st[:phase], :night);
        return true;
    }

    (:test)
    function sunsetItselfIsTheSummit(logger) {
        var st = at(SUNSET);
        Test.assertEqual(st[:progress], 1.0);
        Test.assertEqual(st[:phase], :night);
        return true;
    }

    (:test)
    function afterSunsetHoldsTheSummit(logger) {
        var st = at(23 * 60);
        Test.assertEqual(st[:progress], 1.0);
        Test.assertEqual(st[:phase], :night);
        return true;
    }

    (:test)
    function middayIsHalfwayUp(logger) {
        var st = at((SUNRISE + SUNSET) / 2);
        Test.assert(st[:progress] > 0.49 && st[:progress] < 0.51);
        Test.assertEqual(st[:phase], :day);
        return true;
    }

    // The first tenth of the daylight window is dawn, the last eighth dusk.
    (:test)
    function earlyMorningIsDawn(logger) {
        Test.assertEqual(at(SUNRISE + 30)[:phase], :dawn);
        return true;
    }

    (:test)
    function lateEveningIsDusk(logger) {
        Test.assertEqual(at(SUNSET - 30)[:phase], :dusk);
        return true;
    }

    // Dawn, then day, then dusk -- each exactly once. A phase that comes back
    // a second time means a boundary is being crossed twice.
    (:test)
    function phasesRunInOrderAcrossTheDay(logger) {
        var order = [ :dawn, :day, :dusk ];
        var next = 0;
        var last = null;
        for (var m = SUNRISE + 1; m < SUNSET; m += 5) {
            var phase = at(m)[:phase];
            if (phase == last) { continue; }
            Test.assertMessage(next < order.size(), "too many phase changes");
            Test.assertEqualMessage(phase, order[next], "phase out of order at " + m);
            next += 1;
            last = phase;
        }
        Test.assertEqualMessage(next, 3, "expected dawn, day and dusk");
        return true;
    }

    // Progress must never leave 0..1: it indexes the climber along the ridge,
    // and a value outside that walks him off the mountain.
    (:test)
    function progressStaysOnTheMountain(logger) {
        for (var m = 0; m < 24 * 60; m += 7) {
            var p = at(m)[:progress];
            Test.assertMessage(p >= 0.0 && p <= 1.0, "progress off the ridge at " + m);
        }
        return true;
    }

    (:test)
    function progressOnlyEverClimbs(logger) {
        var last = -1.0;
        for (var m = 0; m < 24 * 60; m += 3) {
            var p = at(m)[:progress];
            Test.assertMessage(p >= last, "climber slid back down at " + m);
            last = p;
        }
        return true;
    }

    // A polar winter, or a watch that has never had a fix: the window is
    // nonsense and the face falls back to 07:00-21:00 rather than dividing by
    // zero or pinning the climber to the summit all day.
    (:test)
    function brokenWindowFallsBackToOfficeHours(logger) {
        var st = DayClock.resolve(12 * 60, 600, 300);
        Test.assertEqual(st[:phase], :day);
        Test.assert(st[:progress] > 0.0 && st[:progress] < 1.0);
        return true;
    }

    (:test)
    function midnightSunFallsBackToo(logger) {
        var st = DayClock.resolve(12 * 60, 480, 480);
        Test.assertEqual(st[:phase], :day);
        Test.assert(st[:progress] > 0.0 && st[:progress] < 1.0);
        return true;
    }
}
