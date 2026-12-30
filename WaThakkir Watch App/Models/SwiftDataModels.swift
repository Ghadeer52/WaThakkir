//
//  SwiftDataModels.swift
//  WaThakkir
//
//  Created by WajenN on 15/07/1448 AH.
//  What the watch saves on itself (SwiftData), so nothing is lost when the app closes.
//  Every property has a default so adding a new one later doesn't break saved data.

import Foundation
import SwiftData
import os

// MARK: - Today's prayers

/// One row per prayer, today only. Older days are deleted.
/// Prayer and status are saved as Int/String because SwiftData stores simple types.
@Model
final class PrayerRecord {
    var day: String = ""
    var prayer: Int = 0
    var status: String = "pending"
    var at: Date?
    var source: String?

    init(day: String, prayer: Int) {
        self.day = day
        self.prayer = prayer
    }
}

extension PrayerRecord {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "WaThakkir", category: "Storage")

    /// Saved parts → `PrayerStatus`.
    var prayerStatus: PrayerStatus {
        switch status {
        case "completed":
            guard let at, let source = source.flatMap(CompletionSource.init(rawValue:)) else {
                // Only a bug can cause this, since `set` writes all parts together.
                // Still ✓: "completed" is only written after a "yes", and asking again
                // about a prayer he already prayed confuses older users.
                // `.distantPast` means "time unknown": the screens should hide it.
                Self.log.error("Prayer \(self.prayer, privacy: .public) on \(self.day, privacy: .public) is completed but missing its time or source")
                return .completed(at: at ?? .distantPast, source: .confirmedByUser)
            }
            return .completed(at: at, source: source)
        case "notConfirmed":
            return .notConfirmed
        default:
            return .pending
        }
    }

    /// `PrayerStatus` → saved parts.
    func set(_ newStatus: PrayerStatus) {
        switch newStatus {
        case .pending:
            status = "pending"; at = nil; source = nil
        case .completed(let time, let how):
            status = "completed"; at = time; source = how.rawValue
        case .notConfirmed:
            status = "notConfirmed"; at = nil; source = nil
        }
    }
}

// MARK: - Prayer times

/// One row per day, up to 30 days ahead, so reminders work when the iPhone is away.
@Model
final class DayTimesRecord {
    var day: String = ""
    var fajrStart: Date = Date.distantPast
    var fajrEnd: Date = Date.distantPast
    var dhuhrStart: Date = Date.distantPast
    var dhuhrEnd: Date = Date.distantPast
    var asrStart: Date = Date.distantPast
    var asrEnd: Date = Date.distantPast
    var maghribStart: Date = Date.distantPast
    var maghribEnd: Date = Date.distantPast
    var ishaStart: Date = Date.distantPast
    var ishaEnd: Date = Date.distantPast
    
    init(day: String, times: DayPrayerTimes) {
        self.day = day
        update(times)
    }

    func update(_ times: DayPrayerTimes) {
        fajrStart    = times.windowStart(.fajr)    ?? .distantPast
        fajrEnd      = times.windowEnd(.fajr)      ?? .distantPast
        dhuhrStart   = times.windowStart(.dhuhr)   ?? .distantPast
        dhuhrEnd     = times.windowEnd(.dhuhr)     ?? .distantPast
        asrStart     = times.windowStart(.asr)     ?? .distantPast
        asrEnd       = times.windowEnd(.asr)       ?? .distantPast
        maghribStart = times.windowStart(.maghrib) ?? .distantPast
        maghribEnd   = times.windowEnd(.maghrib)   ?? .distantPast
        ishaStart    = times.windowStart(.isha)    ?? .distantPast
        ishaEnd      = times.windowEnd(.isha)      ?? .distantPast
    }

    var asPrayerTimes: DayPrayerTimes {
        DayPrayerTimes(windows: [
            .fajr:    PrayerWindow(start: fajrStart,    end: fajrEnd),
            .dhuhr:   PrayerWindow(start: dhuhrStart,   end: dhuhrEnd),
            .asr:     PrayerWindow(start: asrStart,     end: asrEnd),
            .maghrib: PrayerWindow(start: maghribStart, end: maghribEnd),
            .isha:    PrayerWindow(start: ishaStart,    end: ishaEnd),
        ])
    }
}

// MARK: - Settings from the iPhone

/// One row only.
@Model
final class WatchSettings {
    var isSetUp: Bool = false

    /// Placeholder until the iPhone sends his choice. Not used before setup.
    var reminderMinutes: Int = 10

    init() {}
}
