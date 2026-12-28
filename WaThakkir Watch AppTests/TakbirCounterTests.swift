//
//  TakbirCounterTests.swift
//  WaThakkir Watch AppTests
//
//  The model says "Praying" in the 5-second windows with the takbir. A prayer counts once
//  the number of those windows reaches the takbirs minus one:
//  Fajr 5 of 6, Maghrib 8 of 9, Dhuhr / Asr / Isha 11 of 12.
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

/// Feeds windows one by one, 5 seconds apart, and remembers when a prayer was found.
private struct Run {
    var counter: TakbirCounter
    var windows = 0
    var found: [Date] = []

    init(_ prayer: Prayer) {
        counter = TakbirCounter(required: prayer.requiredTakbirs)
    }

    /// Window number `n` ends at `n * 5` seconds.
    static func time(_ window: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(window) * 5)
    }

    mutating func window(praying: Bool) {
        windows += 1
        if let date = counter.add(isPraying: praying, windowEnd: Run.time(windows)) {
            found.append(date)
        }
    }

    mutating func takbirs(_ count: Int) { for _ in 0..<count { window(praying: true) } }
    mutating func quiet(_ count: Int) { for _ in 0..<count { window(praying: false) } }
}

struct TakbirCounterTests {

    // MARK: How many

    @Test func takbirsPerPrayer() {
        #expect(Prayer.fajr.takbirCount == 6)
        #expect(Prayer.maghrib.takbirCount == 9)
        #expect([Prayer.dhuhr, .asr, .isha].allSatisfy { $0.takbirCount == 12 })
    }

    @Test func oneLessThanTheTakbirsIsEnough() {
        #expect(Prayer.fajr.requiredTakbirs == 5)
        #expect(Prayer.maghrib.requiredTakbirs == 8)
        #expect([Prayer.dhuhr, .asr, .isha].allSatisfy { $0.requiredTakbirs == 11 })
    }

    @Test(arguments: Prayer.allCases)
    func countsAsAPrayerAtTheRequiredNumber(prayer: Prayer) {
        var run = Run(prayer)
        run.takbirs(prayer.requiredTakbirs - 1)
        #expect(run.found.isEmpty)
        run.takbirs(1)
        #expect(run.found == [Run.time(prayer.requiredTakbirs)])
    }

    @Test func moreTakbirsDoNotCountTwice() {
        var run = Run(.fajr)
        run.takbirs(6)
        #expect(run.found.count == 1)
    }

    // MARK: Not a prayer

    @Test func walkingIsNotAPrayer() {
        var run = Run(.fajr)
        run.quiet(200)
        #expect(run.found.isEmpty)
        #expect(run.counter.count == 0)
    }

    @Test func tooFewTakbirsIsNotAPrayer() {
        var run = Run(.dhuhr)
        run.takbirs(4)           // like a short Fajr, but this is Dhuhr
        run.quiet(30)
        #expect(run.found.isEmpty)
    }

    // MARK: Between takbirs

    @Test func quietWindowsBetweenTakbirsDoNotReset() {
        var run = Run(.fajr)
        for _ in 0..<5 {
            run.takbirs(1)
            run.quiet(10)        // 50 seconds of recitation
        }
        #expect(run.found.count == 1)
    }

    @Test func aLongGapStartsTheCountAgain() {
        var run = Run(.fajr)
        run.takbirs(4)
        run.quiet(24)            // 2 minutes with nothing
        #expect(run.counter.count == 0)
        run.takbirs(1)
        #expect(run.found.isEmpty)   // 1 is not 5: the first 4 are forgotten
    }

    @Test func aGapJustUnderTheLimitKeepsTheCount() {
        var run = Run(.fajr)
        run.takbirs(4)
        run.quiet(23)
        run.takbirs(1)
        #expect(run.found.count == 1)
    }

    @Test func nextPrayerIsFoundAgainAfterAGap() {
        var run = Run(.fajr)
        run.takbirs(5)
        #expect(run.found.count == 1)
        run.quiet(24)
        run.takbirs(5)
        #expect(run.found.count == 2)
    }

    // MARK: Still praying

    @Test func stillPrayingForAMinuteAfterTheLastTakbir() {
        var run = Run(.fajr)
        run.takbirs(1)
        #expect(run.counter.isPrayingNow)
        run.quiet(11)
        #expect(run.counter.isPrayingNow)
        run.quiet(1)
        #expect(!run.counter.isPrayingNow)
    }

    @Test func notPrayingBeforeAnyTakbir() {
        var run = Run(.fajr)
        run.quiet(5)
        #expect(!run.counter.isPrayingNow)
    }

    @Test func resetForgetsEverything() {
        var run = Run(.fajr)
        run.takbirs(4)
        run.counter.reset()
        #expect(run.counter.count == 0)
        run.takbirs(1)
        #expect(run.found.isEmpty)
    }
}
