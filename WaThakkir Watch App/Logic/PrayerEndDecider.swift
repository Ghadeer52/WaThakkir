//
//  PrayerEndDecider.swift
//  WaThakkir Watch App
//
//  Turns the model's 5-second labels into "a prayer was just prayed".
//  Pure logic, so it can be tested without a watch (PrayerEndDeciderTests).
//
//  The model mostly sees the movements of the prayer (the takbīr and the like), not every
//  second of it, so we don't wait for a continuous minute. Instead:
//    - the first "Praying" window is the start (the takbīr)
//    - after it we count more "Praying" windows; enough of them in a short time
//      (the prayer's rule) means a whole prayer was prayed
//  Then PrayerFlow waits a few minutes and asks "did you pray?".
//

import Foundation

/// How many "Praying" windows (counting the takbīr) show a whole prayer, and how fast.
nonisolated struct PrayerRule: Equatable {
    var movements: Int

    /// The movements must all fall inside this many windows (5 seconds each).
    var withinWindows: Int

    private static func windows(minutes: Int) -> Int { minutes * 60 / 5 }

    static func rule(for prayer: Prayer) -> PrayerRule {
        switch prayer {
        case .fajr:                  PrayerRule(movements: 4,  withinWindows: windows(minutes: 3))
        case .maghrib:               PrayerRule(movements: 7,  withinWindows: windows(minutes: 10))
        case .dhuhr, .asr, .isha:    PrayerRule(movements: 10, withinWindows: windows(minutes: 10))
        }
    }
}

nonisolated struct PrayerEndDecider {

    var rule: PrayerRule

    /// True while a takbīr was seen recently and the count isn't complete yet.
    var inPrayer: Bool { recent.contains(true) }

    /// True while the last "Praying" window was less than a minute ago (12 x 5 s).
    /// Checked after the 5-minute wait: older movements must not make him wait again.
    var prayingRecently: Bool { recent.suffix(12).contains(true) }

    private var recent: [Bool] = []        // last `rule.withinWindows` results: true = Praying

    init(rule: PrayerRule = .rule(for: .dhuhr)) {
        self.rule = rule
    }

    /// Adds one window. Returns `windowEnd` when this window completes the count
    /// (a whole prayer was prayed), otherwise `nil`.
    mutating func add(isPraying: Bool, windowEnd: Date) -> Date? {
        recent.append(isPraying)
        if recent.count > rule.withinWindows { recent.removeFirst() }

        guard recent.filter({ $0 }).count >= rule.movements else { return nil }

        // The next prayer needs its own takbīr and count.
        reset()
        return windowEnd
    }

    /// Back to the start.
    mutating func reset() {
        recent.removeAll()
    }
}
