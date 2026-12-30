import Foundation
import UserNotifications

@MainActor
final class AppNotifications: NSObject, UNUserNotificationCenterDelegate {

    static let shared = AppNotifications()

    private let center = UNUserNotificationCenter.current()

    func start() {
        center.delegate = self
        PhoneReminders.register()
    }

    func status() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestPermission() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        PhoneSync.shared.sendSoon()
        return granted
    }

    func watchConnected() {
        let content = UNMutableNotificationContent()
        content.title = "تم ربط الساعة ⌚"
        content.body = "بنذكّرك بالصلاة على ساعتك"
        content.sound = .default
        let request = UNNotificationRequest(identifier: "watch-connected", content: content, trigger: nil)
        center.add(request)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        guard response.actionIdentifier == PhoneReminders.yesAction,
              let raw = info["prayer"] as? Int,
              let prayer = Prayer(rawValue: raw),
              let start = info["start"] as? Double else { return }
        let date = Date(timeIntervalSince1970: start)
        await MainActor.run {
            PhoneSync.shared.confirmFromNotification(prayer, start: date)
        }
    }
}
