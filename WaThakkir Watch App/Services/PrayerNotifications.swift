//
//  PrayerNotifications.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

import Foundation
import UserNotifications

enum PrayerNotifications {

    enum Action: String {
        /// He tapped the notification itself, not a button: the app opens.
        case open = "OPEN"
        case yes = "YES"
        case no = "NO"
    }

    private static let askCategory = "PRAYER_ASK"

    // MARK: - Setup (once, at launch)

    static func register() {
        let ask = UNNotificationCategory(
            identifier: askCategory,
            actions: [
                UNNotificationAction(identifier: Action.yes.rawValue, title: String(localized: "نعم")),
                UNNotificationAction(identifier: Action.no.rawValue, title: String(localized: "لا")),
            ],
            intentIdentifiers: [])

        UNUserNotificationCenter.current().setNotificationCategories([ask])
    }

    /// Without this, no notification is ever shown.
    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    // MARK: - Schedule and cancel

    /// The adhan. No buttons: tapping it opens the app on "بصلي / ذكرني لاحقًا".
    static func scheduleStart(for prayer: Prayer, at date: Date, day: Date) {
        add(id(prayer, .start, day), prayerTimeContent(prayer), at: date)
    }

    /// Most reminders per prayer: 5 x (adhan + 11) = 60, under the 64 watchOS keeps.
    static let maxAsks = 11

    /// Replaces this prayer's waiting reminders with `plan` (from `PrayerFlow.reminderPlan`).
    static func scheduleAsks(for prayer: Prayer, _ plan: [(date: Date, reason: AskReason)], day: Date) {
        // Only waiting ones: a reminder already on screen stays until he answers.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: askIDs(prayer, day))
        for (index, item) in plan.prefix(maxAsks).enumerated() {
            add("\(id(prayer, .ask, day))-\(index)", content(for: item.reason, prayer), at: item.date)
        }
    }

    enum Kind: String { case start, ask }

    static func cancel(_ prayer: Prayer, _ kinds: [Kind] = [.start, .ask], day: Date) {
        let ids = kinds.flatMap { $0 == .ask ? askIDs(prayer, day) : [id(prayer, $0, day)] }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// Clears every waiting notification: yesterday's, and ids from older versions.
    static func removeAllPending() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    private static func askIDs(_ prayer: Prayer, _ day: Date) -> [String] {
        (0..<maxAsks).map { "\(id(prayer, .ask, day))-\($0)" }
    }

    // MARK: - Text

    /// Fajr ends at sunrise; the others at the end time sent by the iPhone.
    static func lastReminderLine(for prayer: Prayer) -> String {
        prayer == .fajr
            ? String(localized: "باقي ٣٠ دقيقة على الشروق")
            : String(localized: "باقي ٣٠ دقيقة على نهاية وقت \(prayer.arabicName)")
    }

    private static func prayerTimeContent(_ prayer: Prayer) -> UNMutableNotificationContent {
        let content = baseContent(prayer)
        content.title = String(localized: "حان وقت صلاة \(prayer.arabicName)")
        return content
    }

    /// In the window it's the adhan again. After it, "did you pray?" with yes and no.
    private static func content(for reason: AskReason, _ prayer: Prayer) -> UNMutableNotificationContent {
        guard reason != .prayerTime else { return prayerTimeContent(prayer) }
        let content = baseContent(prayer)
        content.title = String(localized: "هل صليت \(prayer.arabicName)؟")
        if reason == .last { content.body = lastReminderLine(for: prayer) }
        content.categoryIdentifier = askCategory
        return content
    }

    /// The sound makes the watch tap his wrist. Time sensitive gets through Focus.
    private static func baseContent(_ prayer: Prayer) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["prayer": prayer.rawValue]
        return content
    }

    // MARK: - Helpers

    /// Same prayer and day, same id, so a new plan replaces the old one.
    private static func id(_ prayer: Prayer, _ kind: Kind, _ day: Date) -> String {
        "\(kind.rawValue)-\(prayer.rawValue)-\(DayKey.of(day))"
    }

    private static func add(_ id: String, _ content: UNNotificationContent, at date: Date) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

// MARK: - Button taps

/// Passes notification button taps to PrayerViewModel, even when the app wasn't open.
/// Set as the notification center's delegate at launch, and keep a reference to it.
final class NotificationActions: NSObject, UNUserNotificationCenterDelegate {

    var onAction: ((PrayerNotifications.Action, Prayer) -> Void)?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let action: PrayerNotifications.Action? = response.actionIdentifier == UNNotificationDefaultActionIdentifier
            ? .open
            : PrayerNotifications.Action(rawValue: response.actionIdentifier)
        if let action,
           let number = info["prayer"] as? Int,
           let prayer = Prayer(rawValue: number) {
            DispatchQueue.main.async { self.onAction?(action, prayer) }
        }
        completionHandler()
    }

    /// Shows the notification while the app is open too.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
