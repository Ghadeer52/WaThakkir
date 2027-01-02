import Foundation
import UserNotifications
import UIKit

// MARK: - App Notifications

@MainActor
final class AppNotifications: NSObject,
                              UNUserNotificationCenterDelegate {

    static let shared = AppNotifications()

    private let center = UNUserNotificationCenter.current()

    private var started = false

    // MARK: - Initialization

    private override init() {

        super.init()
    }

    // MARK: - Start Notification Services

    func start() {

        guard !started else { return }

        started = true

        center.delegate = self

        PhoneReminders.register()
    }

    // MARK: - Authorization Status

    func status() async -> UNAuthorizationStatus {

        let settings = await center.notificationSettings()

        return settings.authorizationStatus
    }

    // MARK: - Check Notification Permission

    func isAuthorized() async -> Bool {

        let authorization = await status()

        switch authorization {

        case .authorized, .provisional, .ephemeral:

            return true

        default:

            return false
        }
    }

    // MARK: - Request Notification Permission

    @discardableResult
    func requestPermission() async -> Bool {

        let currentStatus = await status()

        switch currentStatus {

        case .authorized, .ephemeral:

            await PhoneAlarms.askIfNeeded()

            PhoneSync.shared.sendSoon()

            return true

        case .denied:

            return false

        case .notDetermined, .provisional:

            do {

                let granted = try await center
                    .requestAuthorization(
                        options: [
                            .alert,
                            .sound,
                            .badge
                        ]
                    )

                if granted {

                    PhoneReminders.register()

                    await PhoneAlarms.askIfNeeded()

                    PhoneSync.shared.sendSoon()
                }

                return granted

            } catch {

                #if DEBUG

                print(
                    "Notification permission failed:",
                    error.localizedDescription
                )

                #endif

                return false
            }

        @unknown default:

            return false
        }
    }

    // MARK: - Open Notification Settings

    func openNotificationSettings() {

        guard let url = URL(
            string: UIApplication
                .openNotificationSettingsURLString
        ) else {
            return
        }

        UIApplication.shared.open(url)
    }

    // MARK: - Watch Connected Notification

    func watchConnected() {

        Task {

            guard await isAuthorized() else {
                return
            }

            let content = UNMutableNotificationContent()

            content.title = String(localized: "تم ربط الساعة ⌚")

            content.body =
                String(localized: "بنذكّرك بالصلاة على ساعتك")

            content.sound = .default

            let request = UNNotificationRequest(

                identifier: "watch-connected",

                content: content,

                trigger: nil
            )

            do {

                try await center.add(request)

            } catch {

                #if DEBUG

                print(
                    "Watch notification failed:",
                    error.localizedDescription
                )

                #endif
            }
        }
    }

    // MARK: - Foreground Notifications

    // Completion-handler version on purpose: the async version lets
    // Swift call UIKit's completion handler off the main thread,
    // which crashes UIKit. Here we always call it on the main actor.

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {

        let info = notification.request.content.userInfo

        let raw = info["prayer"] as? Int

        let start = info["start"] as? Double

        Task { @MainActor in

            // Stay silent if this prayer was already handled

            if let raw,

               let start,

               let prayer = Prayer(
                   rawValue: raw
               ),

               PhoneReminders.isDone(
                   PhoneReminders.key(
                       prayer,
                       on: Date(
                           timeIntervalSince1970: start
                       )
                   ),
                   prayer
               ) {

                completionHandler([])

                return
            }

            completionHandler([
                .banner,
                .list,
                .sound
            ])
        }
    }

    // MARK: - Notification Actions

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler:
            @escaping () -> Void
    ) {

        let isYes = response.actionIdentifier ==
            PhoneReminders.yesAction

        let info = response.notification.request.content.userInfo

        let raw = info["prayer"] as? Int

        let start = info["start"] as? Double

        Task { @MainActor in

            // Always tell UIKit we're done, on the main thread

            defer { completionHandler() }

            // Only explicit confirmation marks a prayer complete

            guard isYes,

                  let raw,

                  let start,

                  start.isFinite

            else {
                return
            }

            let date = Date(
                timeIntervalSince1970: start
            )

            guard date <= Date.now else {
                return
            }

            // Finishing lets iOS suspend the app, so wait until the
            // reminders are cancelled and the watch was told.

            await PhoneSync.shared.confirmFromNotification(
                raw,
                start: date
            )
        }
    }
}
