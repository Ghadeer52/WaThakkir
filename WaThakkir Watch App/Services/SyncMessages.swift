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
//  iPhone → watch   SyncRecord     transferUserInfo           a prayer saved on the iPhone
//  watch  → iPhone  SyncRecord     transferUserInfo           a prayer saved on the watch
//
 
import Foundation
 
// MARK: - Day key
 
/// "2026-12-24": the key for one day, in the user's calendar.
enum DayKey {
    static func of(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
 
// MARK: - Messages
 
/// One prayer's status on one day. Sent both ways.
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
 
// 🐝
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
enum SyncKey {
    static let settings = "settings"
    static let record = "record"
    static let ping = "ping"          // 🐝
    static let handled = "handled"    // 🐝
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
 
