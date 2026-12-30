//
//  PrayerEndDeciderTests.swift
//  WaThakkir Watch AppTests
//
//  The model gives one label per 5-second window and mostly sees the prayer's movements.
//  A whole prayer is counted when enough "Praying" windows (the takbīr included) fall
//  inside the prayer's time: Fajr 4 in 3 min, Dhuhr/Asr/Isha 10 in 10 min, Maghrib 7 in 10 min.
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

/// Feeds windows one by one, 5 seconds apart, and remembers when a prayer was counted.
private struct Run {
    var decider: PrayerEndDecider
    var windows = 0
    var counted: Date?

    init(_ prayer: Prayer) {
        decider = PrayerEndDecider(rule: .rule(for: prayer))
    }

    /// Window number `n` ends at `n * 5` seconds.
    static func time(_ window: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(window) * 5)
    }

    mutating func feed(_ labels: [Bool]) {
        for isPraying in labels {
            windows += 1
            if let end = decider.add(isPraying: isPraying, windowEnd: Run.time(windows)) {
                counted = end
            }
        }
    }

    mutating func praying(_ count: Int) { feed(Array(repeating: true, count: count)) }
    mutating func quiet(_ count: Int) { feed(Array(repeating: false, count: count)) }
}

struct PrayerEndDeciderTests {

    @Test func rulesMatchEachPrayer() {
        #expect(PrayerRule.rule(for: .fajr) == PrayerRule(movements: 4, withinWindows: 36))
        #expect(PrayerRule.rule(for: .maghrib) == PrayerRule(movements: 7, withinWindows: 120))
        for prayer in [Prayer.dhuhr, .asr, .isha] {
            #expect(PrayerRule.rule(for: prayer) == PrayerRule(movements: 10, withinWindows: 120))
        }
    }

    @Test func fajrCountsFourMovementsInThreeMinutes() {
        var run = Run(.fajr)
        run.feed([true, false, false, true, false, false, true, false])
        #expect(run.counted == nil)
        #expect(run.decider.inPrayer)       // takbīr seen, still counting

        run.feed([false, true])             // the 4th movement
        #expect(run.counted == Run.time(10))
        #expect(!run.decider.inPrayer)
    }

    @Test func fajrMovementsTooFarApartDoNotCount() {
        var run = Run(.fajr)
        // One movement every 65 seconds: never 4 inside 3 minutes.
        for _ in 0..<10 { run.feed([true] + Array(repeating: false, count: 12)) }
        #expect(run.counted == nil)
    }

    @Test func fourWindowPrayersNeedTenMovements() {
        var run = Run(.asr)
        run.praying(9)
        #expect(run.counted == nil)
        run.quiet(20)
        run.praying(1)
        #expect(run.counted == Run.time(30))
    }

    @Test func maghribNeedsSeven() {
        var run = Run(.maghrib)
        run.praying(6)
        #expect(run.counted == nil)
        run.praying(1)
        #expect(run.counted != nil)
    }

    @Test func aSingleStrayMovementIsNotAPrayer() {
        var run = Run(.dhuhr)
        run.praying(1)
        run.quiet(200)
        #expect(run.counted == nil)
        #expect(!run.decider.inPrayer)      // it aged out of the window
    }

    @Test func nextPrayerNeedsItsOwnCount() {
        var run = Run(.fajr)
        run.praying(4)
        #expect(run.counted != nil)

        run.counted = nil
        run.praying(3)
        #expect(run.counted == nil)         // the old movements were forgotten
        run.praying(1)
        #expect(run.counted != nil)
    }

    @Test func prayingRecentlyLastsOneMinute() {
        var run = Run(.dhuhr)
        run.praying(1)
        run.quiet(11)
        #expect(run.decider.prayingRecently)
        run.quiet(1)
        #expect(!run.decider.prayingRecently)
        #expect(run.decider.inPrayer)       // still counted, just not praying now
    }

    @Test func resetForgetsEverything() {
        var run = Run(.fajr)
        run.praying(3)
        run.decider.reset()
        #expect(!run.decider.inPrayer)
        run.praying(1)
        #expect(run.counted == nil)
    }
}
