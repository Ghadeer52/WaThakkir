//
//  PrayerEndDeciderTests.swift
//  WaThakkir Watch AppTests
//
//  The model gives one label per 5-second window. A prayer is at least a minute
//  (12 windows) of "Praying", and it ends after 30 seconds (6 windows) of "NotPraying".
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

/// Feeds windows one by one, 5 seconds apart, and remembers when the prayer ended.
private struct Run {
    var decider = PrayerEndDecider()
    var windows = 0
    var ended: Date?

    /// Window number `n` ends at `n * 5` seconds.
    static func time(_ window: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(window) * 5)
    }

    mutating func feed(_ labels: [Bool]) {
        for isPraying in labels {
            windows += 1
            if let end = decider.add(isPraying: isPraying, windowEnd: Run.time(windows)) {
                ended = end
            }
        }
    }

    mutating func praying(_ count: Int) { feed(Array(repeating: true, count: count)) }
    mutating func quiet(_ count: Int) { feed(Array(repeating: false, count: count)) }
}

struct PrayerEndDeciderTests {

    @Test func scatteredPrayingWindowsAreNotAPrayer() {
        var run = Run()
        // Half the windows say Praying, but never a minute in a row.
        for _ in 0..<20 { run.feed([true, false]) }
        run.quiet(10)
        #expect(run.ended == nil)
        #expect(!run.decider.inPrayer)
    }

    @Test func clearlyLessThanAMinuteIsNotAPrayer() {
        var run = Run()
        run.praying(9)           // 45 seconds: too many wrong windows in the minute
        run.quiet(10)
        #expect(run.ended == nil)
    }

    @Test func aFullMinuteStartsAPrayer() {
        var run = Run()
        run.praying(11)
        #expect(!run.decider.inPrayer)
        run.praying(1)
        #expect(run.decider.inPrayer)
        #expect(run.ended == nil)    // still praying: nothing has ended
    }

    @Test func prayerEndsAfterThirtySecondsOfNotPraying() {
        var run = Run()
        run.praying(20)
        run.quiet(5)
        #expect(run.ended == nil)    // 25 seconds: could still be a pause
        run.quiet(1)
        #expect(run.ended == Run.time(20))   // the time the praying stopped
        #expect(!run.decider.inPrayer)
    }

    @Test func oneOrTwoWrongWindowsInsideTheMinuteStillCount() {
        var run = Run()
        run.feed([true, true, false, true, true, true, false, true, true, true, true, true])
        #expect(run.decider.inPrayer)
    }

    @Test func threeWrongWindowsInsideTheMinuteDoNot() {
        var run = Run()
        run.feed([true, false, true, true, false, true, true, true, false, true, true, true])
        #expect(!run.decider.inPrayer)
    }

    @Test func shortPauseDuringPrayerDoesNotEndIt() {
        var run = Run()
        run.praying(15)
        run.quiet(5)             // 25 seconds of stillness
        run.praying(5)           // and he continues
        #expect(run.ended == nil)
        #expect(run.decider.inPrayer)

        run.quiet(6)
        #expect(run.ended == Run.time(25))
    }

    @Test func nextPrayerNeedsAFullMinuteAgain() {
        var run = Run()
        run.praying(14)
        run.quiet(6)
        #expect(run.ended != nil)

        run.ended = nil
        run.praying(9)
        run.quiet(10)
        #expect(run.ended == nil)    // only 45 seconds: not a prayer

        run.praying(12)
        run.quiet(6)
        #expect(run.ended != nil)
    }

    @Test func resetForgetsEverything() {
        var run = Run()
        run.praying(14)
        run.decider.reset()
        #expect(!run.decider.inPrayer)
        run.quiet(10)
        #expect(run.ended == nil)
    }
}
