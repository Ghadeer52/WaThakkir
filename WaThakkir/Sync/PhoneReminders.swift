import Foundation
import UserNotifications

// MARK: - Prayer Log Updates

extension Notification.Name {

    static let prayerLogChanged = Notification.Name(
        "WaThakkir.prayerLogChanged"
    )
}

// MARK: - Phone Reminders

@MainActor
enum PhoneReminders {

    // MARK: - Notification Identifiers

    nonisolated static let askCategory = "PHONE_ASK"

    nonisolated static let yesAction = "PHONE_YES"

    private static let startCategory = "PHONE_START"

    /// The adhan, in "WaThakkir Watch App/Sounds" (both apps include it).
    /// To replace it, stay under 30 seconds, or iOS plays the default sound:
    /// afconvert adhan.mp3 adhan-clip.caf -d LEI16 -f caff
    /// Give a new clip a new name, here and in AdhanPlayer and the project's
    /// shared files: iOS can keep playing an old file it cached.
    static let adhanFile = "adhan-clip.caf"

    static var hasAdhanFile: Bool {

        Bundle.main.url(
            forResource: adhanFile,
            withExtension: nil
        ) != nil
    }

    private static var adhanSound: UNNotificationSound {

        hasAdhanFile
            ? UNNotificationSound(
                named: UNNotificationSoundName(adhanFile)
            )
            : .default
    }

    private static let prefix = "phone-"

    private static let maxPending = 60

    private static let handledKey =
        "WaThakkir.handledByWatch"

    private static var generation = 0

    // MARK: - Saudi Calendar

    private static var calendar: Calendar {

        var calendar = Calendar(
            identifier: .gregorian
        )

        calendar.timeZone =
            TimeZone(identifier: "Asia/Riyadh")
            ?? TimeZone(secondsFromGMT: 10800)!

        return calendar
    }

    // MARK: - Notification Types

    private enum ReminderKind {

        case prayerStart
        case reminder
    }

    // MARK: - Scheduled Notification

    private struct Reminder {

        let identifier: String

        let prayer: Prayer

        let prayerKey: String

        let start: Date

        let date: Date

        let kind: ReminderKind
    }

    // MARK: - Register Notification Actions

    static func register() {

        let yes = UNNotificationAction(
            identifier: yesAction,
            title: String(localized: "نعم، صليتها"),
            options: []
        )

        let category = UNNotificationCategory(
            identifier: askCategory,
            actions: [yes],
            intentIdentifiers: [],
            options: []
        )

        // Pressing either one closes the notification and stops the adhan.
        // The "did you pray?" reminders still come after his interval.

        let start = UNNotificationCategory(
            identifier: startCategory,
            actions: [
                UNNotificationAction(
                    identifier: "PHONE_WILL_PRAY",
                    title: String(localized: "بصلي"),
                    options: []
                ),
                UNNotificationAction(
                    identifier: "PHONE_LATER",
                    title: String(localized: "ذكرني لاحقاً"),
                    options: []
                )
            ],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current()
            .setNotificationCategories([category, start])
    }

    // MARK: - Prayer Identifier

    static func key(
        _ prayer: Prayer,
        on day: Date
    ) -> String {

        let parts = calendar.dateComponents(
            [.year, .month, .day],
            from: day
        )

        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0).\(prayer.rawValue)"
    }

    static func key(
        _ prayer: Prayer,
        dayKey: String
    ) -> String? {

        let parts = dayKey.split(
            separator: "-"
        ).compactMap {

            Int($0)
        }

        guard parts.count == 3 else {
            return nil
        }

        return "\(parts[0])-\(parts[1])-\(parts[2]).\(prayer.rawValue)"
    }

    // MARK: - Watch Handling

    static func markHandled(
        _ key: String
    ) {

        var keys = UserDefaults.standard.stringArray(
            forKey: handledKey
        ) ?? []

        guard !keys.contains(key) else {
            return
        }

        keys.append(key)

        UserDefaults.standard.set(
            Array(keys.suffix(40)),
            forKey: handledKey
        )
    }

    static func isHandled(
        _ key: String
    ) -> Bool {

        let keys = UserDefaults.standard.stringArray(
            forKey: handledKey
        ) ?? []

        return keys.contains(key)
    }

    // MARK: - Check Prayer Completion

    static func isDone(
        _ key: String,
        _ prayer: Prayer
    ) -> Bool {

        if isHandled(key) {

            return true
        }

        let entry = PrayerEntry(
            id: key,
            prayer: prayer,
            time: .now
        )

        return PrayerLog().contains(entry)
    }

    // MARK: - Schedule Notifications

    static func schedule(
        _ days: [SyncDayTimes],
        every minutes: Int,
        watchPaired: Bool
    ) async {

        generation += 1

        let currentGeneration = generation

        let center = UNUserNotificationCenter.current()

        let settings = await center.notificationSettings()

        guard currentGeneration == generation,
              !Task.isCancelled
        else {
            return
        }

        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral
        else {

            PhoneAlarms.cancelAll()

            return
        }

        let now = Date.now

        let interval = TimeInterval(
            max(1, minutes) * 60
        )

        var prayerStarts: [Reminder] = []

        var firstReminders: [Reminder] = []

        var additionalReminders: [Reminder] = []

        // MARK: - Prepare Prayer Notifications

        for day in days.prefix(7) {

            for (prayer, start, end) in windows(day) {

                guard end > now,
                      end > start
                else {
                    continue
                }

                let prayerKey = key(
                    prayer,
                    on: start
                )

                guard !isDone(
                    prayerKey,
                    prayer
                ) else {
                    continue
                }

                // MARK: Exact Prayer Time

                if start > now {

                    prayerStarts.append(

                        Reminder(
                            identifier:
                                "\(prefix)\(prayerKey)-start",
                            prayer: prayer,
                            prayerKey: prayerKey,
                            start: start,
                            date: start,
                            kind: .prayerStart
                        )
                    )
                }

                // MARK: Follow-up Reminders

                var reminderDate =
                    start.addingTimeInterval(interval)

                var index = 1

                var firstAvailable = true

                while reminderDate < end {

                    if reminderDate > now {

                        let reminder = Reminder(
                            identifier:
                                "\(prefix)\(prayerKey)-reminder-\(index)",
                            prayer: prayer,
                            prayerKey: prayerKey,
                            start: start,
                            date: reminderDate,
                            kind: .reminder
                        )

                        if firstAvailable {

                            firstReminders.append(reminder)

                            firstAvailable = false

                        } else {

                            additionalReminders.append(
                                reminder
                            )
                        }
                    }

                    reminderDate =
                        reminderDate.addingTimeInterval(
                            interval
                        )

                    index += 1
                }
            }
        }

        // MARK: - Prioritize Upcoming Notifications

        prayerStarts.sort {

            $0.date < $1.date
        }

        firstReminders.sort {

            $0.date < $1.date
        }

        additionalReminders.sort {

            $0.date < $1.date
        }

        // MARK: - The Adhan Is an Alarm When Allowed

        // A prayer with an alarm gets no notification at that moment,
        // so he never gets both.

        let withAlarm = await PhoneAlarms.schedule(
            prayerStarts.map {

                PhoneAlarms.Item(
                    prayerKey: $0.prayerKey,
                    prayer: $0.prayer,
                    date: $0.date
                )
            }
        )

        prayerStarts.removeAll {

            withAlarm.contains($0.prayerKey)
        }

        let pending = await center
            .pendingNotificationRequests()

        guard currentGeneration == generation,
              !Task.isCancelled
        else {
            return
        }

        let otherCount = pending.filter {

            !$0.identifier.hasPrefix(prefix)

        }.count

        let availableSlots = max(
            0,
            min(maxPending, 64 - otherCount)
        )

        // Prioritize prayer starts and near-term reminders

        let immediateReminders = Array(
            firstReminders.prefix(10)
        )

        let remainingReminders = Array(
            firstReminders.dropFirst(10)
        )

        let upcomingReminders = (
            remainingReminders + additionalReminders
        ).sorted {

            $0.date < $1.date
        }

        let prioritized =
            prayerStarts
            + immediateReminders
            + upcomingReminders

        let selected = Array(
            prioritized.prefix(availableSlots)
        )

        // MARK: - Remove Outdated Requests

        let intendedIDs = Set(
            selected.map(\.identifier)
        )

        let outdatedIDs = pending
            .map(\.identifier)
            .filter {

                $0.hasPrefix(prefix)
                    && !intendedIDs.contains($0)
            }

        if !outdatedIDs.isEmpty {

            center.removePendingNotificationRequests(
                withIdentifiers: outdatedIDs
            )
        }

        // MARK: - Schedule Selected Requests

        for reminder in selected {

            guard currentGeneration == generation,
                  !Task.isCancelled
            else {
                return
            }

            guard reminder.date > .now,

                  !isDone(
                    reminder.prayerKey,
                    reminder.prayer
                  )

            else {
                continue
            }

            let content = notificationContent(
                for: reminder
            )

            var components = calendar.dateComponents(
                [
                    .year,
                    .month,
                    .day,
                    .hour,
                    .minute,
                    .second
                ],
                from: reminder.date
            )

            components.timeZone = calendar.timeZone
            components.calendar = calendar

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: components,
                repeats: false
            )

            let request = UNNotificationRequest(
                identifier: reminder.identifier,
                content: content,
                trigger: trigger
            )

            do {

                try await center.add(request)

                if isDone(
                    reminder.prayerKey,
                    reminder.prayer
                ) {

                    center.removePendingNotificationRequests(
                        withIdentifiers: [
                            reminder.identifier
                        ]
                    )
                }

            } catch {

                #if DEBUG

                print(
                    "Notification scheduling failed:",
                    reminder.identifier,
                    error.localizedDescription
                )

                #endif
            }
        }
    }

    // MARK: - Notification Content

    private static func notificationContent(
        for reminder: Reminder
    ) -> UNMutableNotificationContent {

        let content = UNMutableNotificationContent()

        switch reminder.kind {

        case .prayerStart:

            content.title =
                String(localized: "حان الآن وقت صلاة \(reminder.prayer.name)")

            content.sound = adhanSound

            // Focus and the scheduled summary would silence the adhan.

            content.interruptionLevel = .timeSensitive

            content.categoryIdentifier = startCategory

        case .reminder:

            content.title =
                String(localized: "صليت \(reminder.prayer.name)؟")

            content.sound = .default

            content.categoryIdentifier = askCategory
        }

        content.threadIdentifier =
            reminder.prayerKey

        content.userInfo = [

            "prayer": reminder.prayer.rawValue,

            "start": reminder.start.timeIntervalSince1970
        ]

        return content
    }

    // MARK: - Cancel Prayer Notifications

    /// Finishes only when the reminders are really gone, so a background
    /// launch can wait for it before iOS suspends the app.
    static func cancel(
        _ key: String
    ) async {

        PhoneAlarms.cancel(key)

        let start = "\(prefix)\(key)-"

        let center = UNUserNotificationCenter.current()

        // Remove pending notifications

        let pending = await center
            .pendingNotificationRequests()
            .map(\.identifier)
            .filter {

                $0.hasPrefix(start)
            }

        center.removePendingNotificationRequests(
            withIdentifiers: pending
        )

        // Remove delivered notifications

        let delivered = await center
            .deliveredNotifications()
            .map(\.request.identifier)
            .filter {

                $0.hasPrefix(start)
            }

        center.removeDeliveredNotifications(
            withIdentifiers: delivered
        )
    }

    // MARK: - Prayer Windows

    private static func windows(
        _ day: SyncDayTimes
    ) -> [(Prayer, Date, Date)] {

        [
            (
                .fajr,
                day.fajrStart,
                day.fajrEnd
            ),

            (
                .dhuhr,
                day.dhuhrStart,
                day.dhuhrEnd
            ),

            (
                .asr,
                day.asrStart,
                day.asrEnd
            ),

            (
                .maghrib,
                day.maghribStart,
                day.maghribEnd
            ),

            (
                .isha,
                day.ishaStart,
                day.ishaEnd
            )
        ]
    }
}
