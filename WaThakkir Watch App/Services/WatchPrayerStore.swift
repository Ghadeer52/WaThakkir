//
//  WatchPrayerStore.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

//  The real PrayerStore: saves on the watch with SwiftData.
//  Every save made on the watch goes to `onSaved`, so WatchSync sends it to the iPhone.
//

import Foundation
import SwiftData

final class WatchPrayerStore: PrayerStore {

    private let context: ModelContext

    /// Set by WatchSync. Called after a save made on the watch,
    /// never for one that came from the iPhone (so it isn't sent back).
    var onSaved: ((SyncRecord) -> Void)?

    init(container: ModelContainer) {
        context = ModelContext(container)
    }

    /// `inMemory` is for tests: nothing is written to the watch.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: PrayerRecord.self, DayTimesRecord.self, WatchSettings.self,
                                  configurations: config)
    }

    // MARK: - PrayerStore

    func isSetUp() -> Bool {
        settings()?.isSetUp ?? false
    }

    func reminderInterval() -> TimeInterval {
        let minutes = settings()?.reminderMinutes ?? 10
        return TimeInterval(max(minutes, 1) * 60)
    }

    func times(for date: Date) -> DayPrayerTimes? {
        dayTimes(DayKey.of(date))?.asPrayerTimes
    }

    func status(of prayer: Prayer, on date: Date) -> PrayerStatus {
        record(DayKey.of(date), prayer)?.prayerStatus ?? .pending
    }

    func save(_ status: PrayerStatus, for prayer: Prayer, on date: Date) {
        let message = SyncRecord(day: DayKey.of(date), prayer: prayer, status: status)
        if write(message) { onSaved?(message) }
    }

    // MARK: - From the iPhone (called by WatchSync)

    /// A prayer saved on the iPhone. Returns true if it changed anything.
    @discardableResult
    func applyFromPhone(_ message: SyncRecord) -> Bool {
        // The ✓ was removed there. MergeRule never lets go of a ✓, so it's cleared here.
        if message.status == .pending {
            guard let row = record(message.day, message.prayer) else { return false }
            row.set(.pending)
            try? context.save()
            return true
        }
        return write(message)
    }

    /// New settings and times from the iPhone. Also deletes days before today.
    func apply(_ settings: SyncSettings) {
        let current = self.settings() ?? insertSettings()
        current.isSetUp = settings.isSetUp
        current.reminderMinutes = settings.reminderMinutes

        for day in settings.days {
            if let existing = dayTimes(day.day) {
                existing.update(day.asPrayerTimes)
            } else {
                context.insert(DayTimesRecord(day: day.day, times: day.asPrayerTimes))
            }
        }
        deleteDays(before: DayKey.of(.now))
        try? context.save()
    }

    // MARK: - Helpers

    /// Writes only if MergeRule allows it, so the first ✓ always stays.
    private func write(_ message: SyncRecord) -> Bool {
        let existing = record(message.day, message.prayer)
        guard MergeRule.shouldApply(existing: existing?.prayerStatus, incoming: message.status) else {
            return false
        }
        let row = existing ?? insertRecord(day: message.day, prayer: message.prayer)
        row.set(message.status)
        try? context.save()
        return true
    }

    private func settings() -> WatchSettings? {
        try? context.fetch(FetchDescriptor<WatchSettings>()).first
    }

    private func dayTimes(_ day: String) -> DayTimesRecord? {
        let descriptor = FetchDescriptor<DayTimesRecord>(predicate: #Predicate { $0.day == day })
        return try? context.fetch(descriptor).first
    }

    private func record(_ day: String, _ prayer: Prayer) -> PrayerRecord? {
        let number = prayer.rawValue
        let descriptor = FetchDescriptor<PrayerRecord>(predicate: #Predicate { $0.day == day && $0.prayer == number })
        return try? context.fetch(descriptor).first
    }

    private func insertSettings() -> WatchSettings {
        let new = WatchSettings()
        context.insert(new)
        return new
    }

    private func insertRecord(day: String, prayer: Prayer) -> PrayerRecord {
        let new = PrayerRecord(day: day, prayer: prayer.rawValue)
        context.insert(new)
        return new
    }

    /// The app is daily: keep today and later only.
    /// Filtered in code, not in #Predicate, because comparing text with `<`
    /// inside a predicate may not be supported. There are only a few rows anyway.
    private func deleteDays(before today: String) {
        for row in (try? context.fetch(FetchDescriptor<PrayerRecord>())) ?? [] where row.day < today {
            context.delete(row)
        }
        for row in (try? context.fetch(FetchDescriptor<DayTimesRecord>())) ?? [] where row.day < today {
            context.delete(row)
        }
    }
}
