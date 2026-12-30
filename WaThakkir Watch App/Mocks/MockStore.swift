//
//  MockStore.swift
//  WaThakkir Watch App
//
//  A stand-in PrayerStore: fixed times, kept in memory, no iPhone needed.
//  For tests and for trying the app before the iPhone side is ready. Stays in the project.
//

import Foundation

final class MockStore: PrayerStore {

    var setUp = true
    var interval: TimeInterval = 30 * 60
    private var saved: [Prayer: PrayerStatus] = [:]

    /// Fast test: the first prayer starts one minute after launch, each prayer's time
    /// lasts 40 minutes, and reminders come every 2 minutes. To try the flow in minutes.
    private var fastStart: Date?

    init(fastTest: Bool = false) {
        fastStart = fastTest ? Date.now.addingTimeInterval(60) : nil
        if fastTest { interval = 2 * 60 }
    }

    /// Starts the fast test again: forgets what was saved, and the first prayer
    /// starts `seconds` from now. Used by the test screen on the watch.
    func restart(firstPrayerIn seconds: TimeInterval) {
        saved = [:]
        fastStart = Date.now.addingTimeInterval(seconds)
        interval = 2 * 60
    }

    func isSetUp() -> Bool { setUp }

    func reminderInterval() -> TimeInterval { interval }

    /// Fixed sample times. Each prayer ends at the next adhan, Fajr at sunrise.
    func times(for date: Date) -> DayPrayerTimes? {
        if let fastStart {
            var windows: [Prayer: PrayerWindow] = [:]
            for prayer in Prayer.allCases {
                let start = fastStart.addingTimeInterval(Double(prayer.rawValue) * 40 * 60)
                windows[prayer] = PrayerWindow(start: start, end: start.addingTimeInterval(40 * 60))
            }
            return DayPrayerTimes(windows: windows)
        }
        func at(_ hour: Int, _ minute: Int) -> Date {
            Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: date)!
        }
        return DayPrayerTimes(windows: [
            .fajr:    PrayerWindow(start: at(5, 15),  end: at(6, 37)),
            .dhuhr:   PrayerWindow(start: at(11, 56), end: at(15, 0)),
            .asr:     PrayerWindow(start: at(15, 0),  end: at(17, 17)),
            .maghrib: PrayerWindow(start: at(17, 17), end: at(18, 47)),
            .isha:    PrayerWindow(start: at(18, 47), end: at(23, 59)),
        ])
    }

    func status(of prayer: Prayer, on date: Date) -> PrayerStatus {
        saved[prayer] ?? .pending
    }

    func save(_ status: PrayerStatus, for prayer: Prayer, on date: Date) {
        saved[prayer] = status
        print("Saved \(prayer): \(status)")
    }
}
