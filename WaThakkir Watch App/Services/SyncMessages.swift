//
//  SyncMessages.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//
 
//  The messages the watch and the iPhone send each other.
//  SHARED FILE: add it to both targets (WaThakkir + WaThakkir Watch App)
//  so both sides read and write exactly the same messages.
//
//  iPhone → watch   SyncSettings   updateApplicationContext   latest copy wins, arrives even if the app is closed
//  both ways        SyncState      sendMessage                right away, when the other side can be reached
//                                  transferUserInfo           queued, wakes the other side when it can
//                                  updateApplicationContext   latest copy, read when the other app opens
//
//  SyncState is always the whole picture (today and yesterday), never one change, so a
//  message that is lost, late or repeated can't leave the two sides different.
//
 
import Foundation
 
// MARK: - Day key
 
/// "2026-12-24": the key for one day. Always the Gregorian day in Saudi Arabia, like the prayer
/// times: with the device's own calendar, a Hijri region would give "1448-…" on one side only.
enum DayKey {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 10800)!
        return calendar
    }()

    static func of(_ date: Date, calendar: Calendar = DayKey.calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
 
// MARK: - Messages
 
/// One prayer's status on one day.
struct SyncRecord: Codable, Equatable {
    var day: String
    var prayer: Prayer
    var status: PrayerStatus
}
 
/// One day's times. Only the iPhone calculates them (location + madhhab).
struct SyncDayTimes: Codable, Equatable {
    var day: String
 
    var fajrStart: Date
    var fajrEnd: Date
    var dhuhrStart: Date
    var dhuhrEnd: Date
    var asrStart: Date
    var asrEnd: Date
    var maghribStart: Date
    var maghribEnd: Date
    var ishaStart: Date
    var ishaEnd: Date
 
    // DayPrayerTimes exists on the watch only.
    #if os(watchOS)
    var asPrayerTimes: DayPrayerTimes {
        DayPrayerTimes(windows: [
            .fajr:    PrayerWindow(start: fajrStart,    end: fajrEnd),
            .dhuhr:   PrayerWindow(start: dhuhrStart,   end: dhuhrEnd),
            .asr:     PrayerWindow(start: asrStart,     end: asrEnd),
            .maghrib: PrayerWindow(start: maghribStart, end: maghribEnd),
            .isha:    PrayerWindow(start: ishaStart,    end: ishaEnd),
        ])
    }
    #endif
}
 
/// He answered this prayer on the watch ("بصلي", "ذكرني لاحقًا" or "لا"):
/// the watch reminds him from here, so the iPhone stays quiet.
struct SyncHandled: Codable, Equatable {
    var day: String
    var prayer: Prayer
}
 
/// Everything the watch needs from the iPhone setup.
struct SyncSettings: Codable, Equatable {
    var isSetUp: Bool
 
    /// His choice on the iPhone. The iPhone decides which choices to offer.
    var reminderMinutes: Int
 
    /// The coming days, up to 30.
    var days: [SyncDayTimes]
    /// Voice-over chosen on the iPhone.
    var voice: Bool? = nil
}
 
// MARK: - Sending
 
/// Keys inside the WatchConnectivity dictionaries.
nonisolated enum SyncKey {
    static let settings = "settings"
    static let state = "state"
    static let stopAdhan = "stopAdhan"    // watch → iPhone: the adhan plays on the watch now
    static let ping = "ping"          // 🐝
}
 
/// Messages travel as JSON `Data`.
enum SyncCoding {
    static func encode<T: Encodable>(_ value: T) -> Data? {
        try? JSONEncoder().encode(value)
    }
 
    static func decode<T: Decodable>(_ type: T.Type, from data: Any?) -> T? {
        guard let data = data as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
 
// MARK: - Merge rule
 
/// Both sides use this before saving an incoming status.
/// One record per prayer per day, and the first ✓ always stays.
enum MergeRule {
    static func shouldApply(existing: PrayerStatus?, incoming: PrayerStatus) -> Bool {
        switch (existing, incoming) {
        case (.completed?, _):      return false   // first ✓ wins
        case (_, .completed):       return true    // ✓ beats pending and not confirmed
        case (.notConfirmed?, _):   return false   // nothing weaker replaces it
        case (_, .notConfirmed):    return true
        default:                    return existing == nil
        }
    }
}

// MARK: - Shared state

/// What both sides must agree on: every ✓ (or removed ✓) and which prayers the watch handles.
/// Each side keeps its own copy, sends all of it, and merges what it receives.
struct SyncState: Codable, Equatable {

    struct Change: Codable, Equatable {
        /// `.completed`, or `.pending` when the ✓ was removed.
        var record: SyncRecord
        var changedAt: Date
    }

    private(set) var changes: [Change] = []
    private(set) var handled: [SyncHandled] = []

    /// Records a change made on this device.
    mutating func set(_ record: SyncRecord, at date: Date = .now) {
        let change = Change(record: record, changedAt: date)
        if let index = index(of: record) { changes[index] = change } else { changes.append(change) }
    }

    /// Returns false if it was already there.
    @discardableResult
    mutating func markHandled(_ item: SyncHandled) -> Bool {
        guard !handled.contains(item) else { return false }
        handled.append(item)
        return true
    }

    /// Takes what is new from the other side. Returns only what changed here.
    @discardableResult
    mutating func merge(_ other: SyncState) -> (records: [SyncRecord], handled: [SyncHandled]) {
        var records: [SyncRecord] = []
        for incoming in other.changes {
            guard let index = index(of: incoming.record) else {
                changes.append(incoming)
                records.append(incoming.record)
                continue
            }
            let mine = changes[index]
            guard incoming.changedAt > mine.changedAt else { continue }
            if mine.record.status.isCompleted && incoming.record.status.isCompleted {
                // The first ✓ stays, but remember the newer date,
                // so an older "removed" that arrives late can't undo it.
                changes[index].changedAt = incoming.changedAt
            } else {
                changes[index] = incoming
                if mine.record.status != incoming.record.status { records.append(incoming.record) }
            }
        }
        return (records, other.handled.filter { markHandled($0) })
    }

    /// Forgets the days before yesterday.
    mutating func prune(now: Date = .now) {
        let oldest = DayKey.of(now.addingTimeInterval(-24 * 60 * 60))
        changes.removeAll { $0.record.day < oldest }
        handled.removeAll { $0.day < oldest }
    }

    private func index(of record: SyncRecord) -> Int? {
        changes.firstIndex { $0.record.day == record.day && $0.record.prayer == record.prayer }
    }
}

extension PrayerStatus {
    var isCompleted: Bool { if case .completed = self { true } else { false } }
}

// MARK: - Saving the shared state

extension SyncState {
    private static let key = "WaThakkir.syncState.v1"

    static func load(from defaults: UserDefaults = .standard) -> SyncState {
        SyncCoding.decode(SyncState.self, from: defaults.data(forKey: key)) ?? SyncState()
    }

    mutating func save(to defaults: UserDefaults = .standard, now: Date = .now) {
        prune(now: now)
        defaults.set(SyncCoding.encode(self), forKey: Self.key)
    }
}
