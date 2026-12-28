//
//  PrayerEndDecider.swift
//  WaThakkir Watch App
//
//  Turns the model's 5-second labels into "a prayer just ended".
//  Pure logic, so it can be tested without a watch (PrayerEndDeciderTests).
//
//  A prayer is one continuous block of at least a minute, so:
//    - it starts when the last minute of windows is almost all "Praying"
//    - it ends when the model has said "NotPraying" for a while after that
//  A single wrong window in the middle doesn't break it.
//

import Foundation

nonisolated struct PrayerEndDecider {

    /// A prayer lasts at least this many windows (12 x 5 s = 1 minute).
    var minPrayerWindows = 12

    /// Wrong windows allowed inside that minute (the model is a little noisy).
    var allowedMisses = 2

    /// Windows of "NotPraying" in a row that end a prayer (6 x 5 s = 30 seconds).
    var endWindows = 6

    /// True once a full minute of praying was seen and the prayer hasn't ended yet.
    private(set) var inPrayer = false

    private var recent: [Bool] = []        // last `minPrayerWindows` results: true = Praying
    private var quietRun = 0               // "NotPraying" windows in a row, while in a prayer
    private var lastPrayingEnd: Date?

    /// Adds one window. Returns when the prayer ended (the end of its last "Praying"
    /// window) if this window made the prayer end, otherwise `nil`.
    mutating func add(isPraying: Bool, windowEnd: Date) -> Date? {
        recent.append(isPraying)
        if recent.count > minPrayerWindows { recent.removeFirst() }
        if isPraying { lastPrayingEnd = windowEnd }

        guard inPrayer else {
            let misses = recent.filter { !$0 }.count
            if recent.count == minPrayerWindows && misses <= allowedMisses {
                inPrayer = true
                quietRun = 0
            }
            return nil
        }

        quietRun = isPraying ? 0 : quietRun + 1
        guard quietRun >= endWindows else { return nil }

        let end = lastPrayingEnd ?? windowEnd
        reset()
        return end
    }

    /// Back to the start. After a prayer ended, the next one needs a full minute again.
    mutating func reset() {
        inPrayer = false
        recent.removeAll()
        quietRun = 0
        lastPrayingEnd = nil
    }
}
