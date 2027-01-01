//
//  PhoneAlarms.swift
//  WaThakkir
//
//  The adhan as an iPhone alarm (AlarmKit). Unlike a notification, it sounds on
//  this iPhone in silent mode and Focus, even when the watch is on his wrist.
//
//  Needs his permission (NSAlarmKitUsageDescription, in WaThakkir-Info.plist).
//  A prayer that gets no alarm gets the normal notification, see PhoneReminders.
//

import ActivityKit
import AlarmKit
import Foundation
import SwiftUI

/// AlarmKit asks for a type, but there is nothing extra to show.
nonisolated struct PrayerAlarm: AlarmMetadata {}

@MainActor
enum PhoneAlarms {

    /// One alarm to schedule.
    struct Item {

        let prayerKey: String

        let prayer: Prayer

        let date: Date
    }

    /// Three days of prayers. Later ones are notifications until the app
    /// runs again: iOS doesn't say how many alarms it accepts.
    private static let maxAlarms = 15

    private static var asking = false

    // MARK: - Permission

    /// Asks once. iOS remembers the answer, and he can change it in Settings.
    static func askIfNeeded() async {

        guard !asking,
              AlarmManager.shared.authorizationState == .notDetermined
        else {
            return
        }

        asking = true

        defer { asking = false }

        _ = try? await AlarmManager.shared.requestAuthorization()

        PhoneSync.shared.sendSoon()
    }

    // MARK: - Schedule

    /// Makes the waiting alarms match `items` (sorted by date).
    /// Returns the keys of the prayers that have an alarm,
    /// so they don't get a notification too.
    static func schedule(
        _ items: [Item]
    ) async -> Set<String> {

        guard AlarmManager.shared.authorizationState == .authorized
        else {
            return []
        }

        let wanted = Array(items.prefix(maxAlarms))

        let wantedIDs = Set(
            wanted.compactMap { id(for: $0.prayerKey) }
        )

        let existing = alarms()

        // An alarm that is sounding now is his to stop

        for alarm in existing
        where !wantedIDs.contains(alarm.id) && alarm.state != .alerting {

            try? AlarmManager.shared.cancel(id: alarm.id)
        }

        var done: Set<String> = []

        for item in wanted {

            guard let id = id(for: item.prayerKey) else {
                continue
            }

            if let alarm = existing.first(where: { $0.id == id }) {

                if case .fixed(let date)? = alarm.schedule,
                   abs(date.timeIntervalSince(item.date)) < 1 {

                    done.insert(item.prayerKey)

                    continue
                }

                // The time changed, as with a new city

                try? AlarmManager.shared.cancel(id: id)
            }

            do {

                _ = try await AlarmManager.shared.schedule(
                    id: id,
                    configuration: configuration(for: item)
                )

            } catch {

                // Two updates at once can both try: what counts
                // is whether the alarm is there.

                guard alarms().contains(where: { $0.id == id })
                else {
                    continue
                }
            }

            // He may have answered while this was being saved

            if PhoneReminders.isDone(item.prayerKey, item.prayer) {

                cancel(item.prayerKey)
            }

            done.insert(item.prayerKey)
        }

        return done
    }

    // MARK: - Stop

    /// Stops this prayer's alarm if it is sounding, and removes it if it is waiting.
    static func cancel(
        _ prayerKey: String
    ) {

        guard let id = id(for: prayerKey),
              let alarm = alarms().first(where: { $0.id == id })
        else {
            return
        }

        if alarm.state == .alerting {

            try? AlarmManager.shared.stop(id: id)

        } else {

            try? AlarmManager.shared.cancel(id: id)
        }
    }

    /// Notifications were turned off: he doesn't want to be told about prayers.
    static func cancelAll() {

        for alarm in alarms() {

            try? AlarmManager.shared.cancel(id: alarm.id)
        }
    }

    // MARK: - Helpers

    private static func alarms() -> [Alarm] {

        (try? AlarmManager.shared.alarms) ?? []
    }

    private static func configuration(
        for item: Item
    ) -> AlarmManager.AlarmConfiguration<PrayerAlarm> {

        // iOS adds the stop button itself

        let alert = AlarmPresentation.Alert(
            title: "حان وقت صلاة \(item.prayer.name)",
            secondaryButton: nil,
            secondaryButtonBehavior: nil
        )

        return AlarmManager.AlarmConfiguration(
            schedule: .fixed(item.date),
            attributes: AlarmAttributes(
                presentation: AlarmPresentation(alert: alert),
                metadata: PrayerAlarm(),
                tintColor: Color.orange
            ),
            sound: PhoneReminders.hasAdhanFile
                ? .named(PhoneReminders.adhanFile)
                : .default
        )
    }

    /// The same prayer on the same day always gets the same id:
    /// "2027-1-5.2" → 57415448-2027-0105-8000-000000000002
    static func id(
        for prayerKey: String
    ) -> UUID? {

        let parts = prayerKey
            .split { $0 == "-" || $0 == "." }
            .compactMap { Int($0) }

        guard parts.count == 4 else {
            return nil
        }

        return UUID(
            uuidString: String(
                format: "57415448-%04d-%02d%02d-8000-%012d",
                parts[0], parts[1], parts[2], parts[3]
            )
        )
    }
}
