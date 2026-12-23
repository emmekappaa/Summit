using Toybox.Test;

// The geometry that does not need a Dc: where the climber is on the mountain,
// and which moon is up. Both are invisible when wrong -- there is nothing on
// the screen to check them against -- which is exactly why they are asserted.
module SceneTest {

    // Scene.cols is 128 until onLayout() sizes it to a real screen, and no
    // layout runs in a test build, so the arithmetic here is deterministic.

    (:test)
    function theClimberStartsAtTheFootAndEndsNearTheSummit(logger) {
        var foot = Scene.climberCol(0.0);
        var top = Scene.climberCol(1.0);
        Test.assertMessage(foot < top, "the climber finished below where he started");
        Test.assertMessage(foot > 0, "the climber starts off the left of the screen");
        return true;
    }

    // He settles beside the flagpole, never on it, and close enough that he
    // is on the summit rather than down the flank.
    (:test)
    function theClimberToppsOutBesideTheFlagNotOnIt(logger) {
        var summit = (Scene.SUMMIT_X * Scene.cols).toNumber();
        var seated = Scene.climberCol(1.0);
        Test.assertMessage(seated < summit, "the climber sat on the flagpole");
        Test.assertMessage(summit - seated <= Scene.SUMMIT_STANCE,
                           "the climber topped out nowhere near the summit");
        return true;
    }

    // A standing pose is placed by its feet, the seated one by his seat, so
    // the rows below the seat hang past the ridge. Place it like a standing
    // pose and he is buried in the rock: the always-on path did exactly that
    // for a while, because it worked the row out for itself.
    (:test)
    function theSeatedPoseHangsOverTheEdge(logger) {
        var over = Art.CLIMBER_SUMMIT_H - 1 - Scene.SUMMIT_SEAT;
        Test.assertMessage(over > 0, "his boots are not over the edge");
        Test.assertMessage(Scene.SUMMIT_SEAT > 0, "his seat is off the sprite");
        return true;
    }

    // The final pose is the end of the climb, not a fourth of the day: it
    // starts in the last of the daylight and holds to the end.
    (:test)
    function theSummitPoseIsTheLastThingThatHappens(logger) {
        Test.assert(Scene.SUMMIT_FROM > Scene.CLIMB_FROM);
        Test.assert(Scene.SUMMIT_FROM < 1.0);
        return true;
    }

    // Right up to the threshold he is still on the face and still moving; the
    // moment he tops out he stops, and stays put for the rest of the evening.
    (:test)
    function heStopsMovingOnceHeHasToppedOut(logger) {
        var onTop = Scene.climberCol(Scene.SUMMIT_FROM);
        Test.assertEqual(Scene.climberCol(0.99), onTop);
        Test.assertEqual(Scene.climberCol(1.0), onTop);
        Test.assertMessage(Scene.climberCol(Scene.SUMMIT_FROM - 0.01) < onTop,
                           "he was already on the summit before topping out");
        return true;
    }

    (:test)
    function theClimberOnlyEverMovesUphill(logger) {
        var last = -1;
        for (var i = 0; i <= 100; i += 1) {
            var col = Scene.climberCol(i / 100.0);
            Test.assertMessage(col >= last, "the climber slid back at " + i + "%");
            last = col;
        }
        return true;
    }

    (:test)
    function theClimberStaysOnScreen(logger) {
        for (var i = 0; i <= 100; i += 1) {
            var col = Scene.climberCol(i / 100.0);
            Test.assertMessage(col >= 0 && col < Scene.cols,
                               "the climber left the screen at " + i + "%");
        }
        return true;
    }

    // 0 new, 2 first quarter, 4 full, 6 last quarter.
    (:test)
    function theMoonHitsItsQuarters(logger) {
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON), 0);
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON + Scene.SYNODIC / 4), 2);
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON + Scene.SYNODIC / 2), 4);
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON + 3 * (Scene.SYNODIC / 4)), 6);
        return true;
    }

    (:test)
    function theMoonComesBackRoundAfterAMonth(logger) {
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON + Scene.SYNODIC), 0);
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON + 12 * Scene.SYNODIC), 0);
        return true;
    }

    // Dates before the reference new moon give a negative age. Monkey C's %
    // keeps the sign of the dividend, so this is the branch that would hand
    // drawSunMoon a negative array index.
    (:test)
    function datesBeforeTheReferenceNewMoonStillWork(logger) {
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON - Scene.SYNODIC), 0);
        Test.assertEqual(Scene.eighthOf(Scene.NEW_MOON - Scene.SYNODIC / 2), 4);
        return true;
    }

    (:test)
    function thereAreOnlyEverEightPhases(logger) {
        var step = Scene.SYNODIC / 64;
        for (var i = -64; i <= 128; i += 1) {
            var e = Scene.eighthOf(Scene.NEW_MOON + i * step);
            Test.assertMessage(e >= 0 && e < 8, "moon phase out of range: " + e);
        }
        return true;
    }

    // Every eighth has to be reachable, or a shape never gets drawn.
    (:test)
    function everyPhaseHappensAtSomePoint(logger) {
        var seen = [ false, false, false, false, false, false, false, false ];
        var step = Scene.SYNODIC / 256;
        for (var i = 0; i < 256; i += 1) {
            seen[Scene.eighthOf(Scene.NEW_MOON + i * step)] = true;
        }
        for (var e = 0; e < 8; e += 1) {
            Test.assertMessage(seen[e], "moon phase " + e + " never occurs");
        }
        return true;
    }

    // The lightning window has to be shorter than the cycle it sits in, or the
    // bolt is on screen permanently.
    (:test)
    function theBoltFlashesRatherThanStaysLit(logger) {
        Test.assert(Scene.BOLT_MS > 0);
        Test.assert(Scene.BOLT_MS < Scene.BOLT_CYCLE_MS);
        return true;
    }
}
