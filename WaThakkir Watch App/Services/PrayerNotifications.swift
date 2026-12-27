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
        case start = "START"
        case later = "LATER"
        case yes = "YES"
        case no = "NO"
    }

    private static let startCategory = "PRAYER_START"
    private static let askCategory = "PRAYER_ASK"

    // MARK: - Setup (once, at launch)

    static func register() {
        let start = UNNotificationCategory(
            identifier: startCategory,
            actions: [
                // Opens the app: a session can only start with the app open.
                UNNotificationAction(identifier: Action.start.rawValue,
                                     title: String(localized: "بصلي"), options: [.foreground]),
                UNNotificationAction(identifier: Action.later.rawValue,
                                     title: String(localized: "ذكّرني لاحقًا")),
            ],
            intentIdentifiers: [])

        let ask = UNNotificationCategory(
            identifier: askCategory,
            actions: [
                UNNotificationAction(identifier: Action.yes.rawValue, title: String(localized: "نعم، صليتها")),
                UNNotificationAction(identifier: Action.no.rawValue, title: String(localized: "لا، ما صليت")),
            ],
            intentIdentifiers: [])

        UNUserNotificationCenter.current().setNotificationCategories([start, ask])
    }

    /// Without this, no notification is ever shown.
    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    // MARK: - Schedule and cancel

    static func scheduleStart(for prayer: Prayer, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "حان وقت \(prayer.arabicName)")
        content.sound = .default
        content.categoryIdentifier = startCategory
        content.userInfo = ["prayer": prayer.rawValue]
        add(id(prayer, .start), content, at: date)
    }

    static func scheduleAsk(for prayer: Prayer, reason: AskReason, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "صليت \(prayer.arabicName)؟")
        if reason == .last { content.body = lastReminderLine(for: prayer) }
        content.sound = .default
        content.categoryIdentifier = askCategory
        content.userInfo = ["prayer": prayer.rawValue]
        add(id(prayer, .ask), content, at: date)
    }

    enum Kind: String { case start, ask }

    static func cancel(_ prayer: Prayer, _ kinds: [Kind] = [.start, .ask]) {
        let ids = kinds.map { id(prayer, $0) }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    // MARK: - Text

    /// Fajr ends at sunrise; the others at the end time sent by the iPhone.
    static func lastReminderLine(for prayer: Prayer) -> String {
        prayer == .fajr
            ? String(localized: "باقي ٣٠ دقيقة على الشروق")
            : String(localized: "باقي ٣٠ دقيقة على نهاية وقت \(prayer.arabicName)")
    }

    // MARK: - Helpers

    private static func id(_ prayer: Prayer, _ kind: Kind) -> String {
        "\(kind.rawValue)-\(prayer.rawValue)"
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
        if let action = PrayerNotifications.Action(rawValue: response.actionIdentifier),
           let number = info["prayer"] as? Int,
           let prayer = Prayer(rawValue: number) {
            DispatchQueue.main.async { self.onAction?(action, prayer) }
        }
        completionHandler()
    }
}
