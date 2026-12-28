//
//  TakbirCounter.swift
//  WaThakkir Watch App
//
//  The model says "Praying" in the 5-second windows where the hands move for the takbir
//  (اللّٰه أكبر). So a prayer is found by counting those windows, not by looking for a
//  long block of "Praying". Pure logic, so it can be tested without a watch.
//
//  The takbirs in a prayer: Fajr 6, Maghrib 9, Dhuhr / Asr / Isha 12.
//  It counts as a prayer once it has seen one less than that, or more.
//

import Foundation

// MARK: - How many takbirs

extension Prayer {

    /// How many times the takbir is said in this prayer.
    var takbirCount: Int {
        switch self {
        case .fajr:                 6
        case .maghrib:              9
        case .dhuhr, .asr, .isha:   12
        }
    }

    /// "Praying" windows needed to count it as a prayer: one less than the takbirs,
    /// because the model can miss one.
    var requiredTakbirs: Int { takbirCount - 1 }
}

// MARK: - Counting

nonisolated struct TakbirCounter {

    /// "Praying" windows needed (`Prayer.requiredTakbirs`).
    var required: Int

    /// This many windows in a row without "Praying" start the count again
    /// (24 x 5 s = 2 minutes), so takbirs from different moments don't add up.
    var maxGapWindows = 24

    /// He still counts as praying while the last "Praying" window is this recent
    /// (12 x 5 s = 1 minute).
    var recentWindows = 12

    /// "Praying" windows counted so far in this prayer.
    private(set) var count = 0

    private var windowsSinceLast = 0        // windows since the last "Praying" one
    private var lastPrayingEnd: Date?
    private var detected = false

    init(required: Int) {
        self.required = required
    }

    /// True while the last "Praying" window was less than a minute ago.
    var isPrayingNow: Bool { count > 0 && windowsSinceLast < recentWindows }

    /// Adds one window. Returns the time of the window that made the count reach
    /// `required`, once per prayer, otherwise `nil`.
    mutating func add(isPraying: Bool, windowEnd: Date) -> Date? {
        if isPraying {
            count += 1
            windowsSinceLast = 0
            lastPrayingEnd = windowEnd
        } else {
            windowsSinceLast += 1
            if windowsSinceLast >= maxGapWindows { reset() }
        }

        guard count >= required, !detected else { return nil }
        detected = true
        return lastPrayingEnd
    }

    /// Back to the start. The next prayer is counted from zero.
    mutating func reset() {
        count = 0
        windowsSinceLast = 0
        lastPrayingEnd = nil
        detected = false
    }
}
