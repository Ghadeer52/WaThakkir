//
//  PrayerStore.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

//  What PrayerViewModel needs from storage, without knowing how it's stored.
//  The real one is WatchPrayerStore (SwiftData); MockStore stands in for tests.
//

import Foundation

protocol PrayerStore {
    /// Setup is done on the iPhone.
    func isSetUp() -> Bool

    /// His choice in the iPhone settings, in seconds.
    func reminderInterval() -> TimeInterval

    /// That day's times from the iPhone, or `nil` if the iPhone hasn't sent them.
    func times(for date: Date) -> DayPrayerTimes?

    func status(of prayer: Prayer, on date: Date) -> PrayerStatus

    /// Saves on the watch, then sends it to the iPhone.
    func save(_ status: PrayerStatus, for prayer: Prayer, on date: Date)
}
