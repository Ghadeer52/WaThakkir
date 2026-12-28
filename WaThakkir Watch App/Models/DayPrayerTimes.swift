//
//  DayPrayerTimes.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//
//  One day's prayer times: when each prayer's time starts and ends.
//  The iPhone calculates both (by madhhab) and sends them.
//  The watch never calculates or decides any time; it only reads them.
//  Shared with the iPhone target.
//
//  TODO: [iPhone team] Add this file to the WaThakkir (iPhone) target too. Don't copy it.
//  TODO: [iPhone team] Send a start and an end for each prayer, by madhhab (see SyncMessages).
//

import Foundation

// MARK: - One prayer's time

/// When one prayer's time starts and ends.
struct PrayerWindow: Equatable, Codable {
    /// The adhan.
    var start: Date

    /// When the prayer's time is over, as decided on the iPhone.
    var end: Date

    /// Whether `date` falls inside this prayer's time.
    func contains(_ date: Date) -> Bool {
        start <= date && date < end
    }
}

// MARK: - One day

/// One day's prayer times, as sent by the iPhone.
struct DayPrayerTimes: Equatable {

    /// Start and end of each of the five prayers.
    var windows: [Prayer: PrayerWindow]

    /// When this prayer's time starts (its adhan).
    func windowStart(_ prayer: Prayer) -> Date? {
        windows[prayer]?.start
    }

    /// When this prayer's time ends.
    func windowEnd(_ prayer: Prayer) -> Date? {
        windows[prayer]?.end
    }

    /// The prayer whose time is running at `date`, or `nil` if none is
    /// (for example between sunrise and Dhuhr).
    func currentPrayer(at date: Date) -> Prayer? {
        Prayer.allCases.first { windows[$0]?.contains(date) == true }
    }

    /// The first prayer today whose adhan is after `date`, or `nil` after Isha's adhan.
    /// Looks at today only: after Isha nothing is shown as "next" until the new day starts.
    func nextPrayer(after date: Date) -> Prayer? {
        Prayer.allCases.first { prayer in
            guard let start = windowStart(prayer) else { return false }
            return start > date
        }
    }
}
