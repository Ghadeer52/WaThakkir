import Foundation
import UserNotifications

extension Notification.Name {
    static let prayerLogChanged = Notification.Name("WaThakkir.prayerLogChanged")
}

enum PhoneReminders {

    static let askCategory = "PHONE_ASK"
    static let yesAction = "PHONE_YES"

    private static let prefix = "phone-"
    private static let maxPending = 60
    private static let watchDelay: TimeInterval = 2 * 60
    private static let handledKey = "WaThakkir.handledByWatch"

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
        return calendar
    }

    // MARK: - Setup

    static func register() {
        let ask = UNNotificationCategory(
            identifier: askCategory,
            actions: [
                UNNotificationAction(identifier: yesAction, title: "نعم، صليتها")
            ],
            intentIdentifiers: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([ask])
    }

    // MARK: - Keys

    static func key(_ prayer: Prayer, on day: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0).\(prayer.rawValue)"
    }

    static func key(_ prayer: Prayer, dayKey: String) -> String? {
        let parts = dayKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return "\(parts[0])-\(parts[1])-\(parts[2]).\(prayer.rawValue)"
    }

    // MARK: - Done

    static func markHandled(_ key: String) {
        var keys = UserDefaults.standard.stringArray(forKey: handledKey) ?? []
        guard !keys.contains(key) else { return }
        keys.append(key)
        UserDefaults.standard.set(Array(keys.suffix(40)), forKey: handledKey)
    }

    static func isHandled(_ key: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: handledKey) ?? []).contains(key)
    }

    static func isDone(_ key: String, _ prayer: Prayer) -> Bool {
        isHandled(key) || PrayerLog().contains(PrayerEntry(id: key, prayer: prayer, time: .now))
    }

    // MARK: - Schedule

    static func schedule(_ days: [SyncDayTimes], every minutes: Int, watchPaired: Bool) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)

        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let now = Date.now
        let interval = TimeInterval(max(minutes, 1) * 60)
        var count = 0

        for day in days {
            for (prayer, start, end) in windows(day) where end > now {
                let key = key(prayer, on: start)
                guard !isDone(key, prayer) else { continue }

                var dates = [watchPaired ? start + watchDelay : start]
                var next = start + interval
                while next < end {
                    dates.append(next)
                    next += interval
                }

                for (index, date) in dates.enumerated() where date > now {
                    guard count < maxPending else { return }
                    let content = content(prayer, start: start, first: index == 0, watchPaired: watchPaired)
                    let trigger = UNTimeIntervalNotificationTrigger(
                        timeInterval: max(1, date.timeIntervalSince(now)),
                        repeats: false
                    )
                    try? await center.add(UNNotificationRequest(
                        identifier: "\(prefix)\(key)-\(index)",
                        content: content,
                        trigger: trigger
                    ))
                    count += 1
                }
            }
        }
    }

    static func cancel(_ key: String) {
        let center = UNUserNotificationCenter.current()
        let start = "\(prefix)\(key)-"
        center.getPendingNotificationRequests { requests in
            center.removePendingNotificationRequests(
                withIdentifiers: requests.map(\.identifier).filter { $0.hasPrefix(start) }
            )
        }
        center.getDeliveredNotifications { notifications in
            center.removeDeliveredNotifications(
                withIdentifiers: notifications.map(\.request.identifier).filter { $0.hasPrefix(start) }
            )
        }
    }

    // MARK: - Text

    private static func content(_ prayer: Prayer, start: Date, first: Bool, watchPaired: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        if first && watchPaired {
            content.title = "البس ساعتك ⌚"
            content.body = "عشان نتابع صلاة \(prayer.name)"
        } else if first {
            content.title = "حان وقت صلاة \(prayer.name)"
        } else {
            content.title = "صليت \(prayer.name)؟"
        }
        content.sound = .default
        content.categoryIdentifier = askCategory
        content.userInfo = ["prayer": prayer.rawValue, "start": start.timeIntervalSince1970]
        return content
    }

    private static func windows(_ day: SyncDayTimes) -> [(Prayer, Date, Date)] {
        [
            (.fajr, day.fajrStart, day.fajrEnd),
            (.dhuhr, day.dhuhrStart, day.dhuhrEnd),
            (.asr, day.asrStart, day.asrEnd),
            (.maghrib, day.maghribStart, day.maghribEnd),
            (.isha, day.ishaStart, day.ishaEnd)
        ]
    }
}
