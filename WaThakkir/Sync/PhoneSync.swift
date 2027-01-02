//
//  PhoneSync.swift
//  WaThakkir
//
//  Sends the watch the prayer times of the coming days and the reminder interval,
//  and keeps the iPhone's own reminders up to date.
//  "Prayed" ✓ syncs in both directions. Removing a ✓ is not synced yet.
//
//  Uses SyncMessages.swift and PrayerStatus.swift from the watch folder.
//  Both must be members of the WaThakkir (iPhone) target too.
//

import Foundation
import Observation
import UIKit
import WatchConnectivity
import os

// MARK: - Shared Prayer Encoding

extension Prayer: Codable {}

// MARK: - Phone Sync

@MainActor
@Observable
final class PhoneSync: NSObject {

    static let shared = PhoneSync()

    // MARK: - Watch State

    private(set) var isPaired = false

    private(set) var isWatchAppInstalled = false

    private(set) var isReachable = false

    private(set) var isConnected = false

    // MARK: - Services

    private let service = PrayerScheduleService()

    private let log = Logger(
        subsystem: "WaThakkir",
        category: "PhoneSync"
    )

    private let daysToSend = 30

    // MARK: - Saved State

    private var locatedCity: PrayerCity?

    private var lastSent: SyncSettings?

    @ObservationIgnored
    private var pendingSend: Task<Void, Never>?

    @ObservationIgnored
    private var started = false

    /// ✓ saved before the connection was ready. Sent once it is.
    @ObservationIgnored
    private var waiting: [SyncRecord] = []

    // MARK: - Saudi Calendar

    private var saudi: Calendar {

        var calendar = Calendar(
            identifier: .gregorian
        )

        calendar.timeZone =
            TimeZone(identifier: "Asia/Riyadh")
            ?? TimeZone(secondsFromGMT: 10800)!

        return calendar
    }

    // MARK: - Start Services

    func start() {

        guard !started else { return }

        started = true

        // Activate WatchConnectivity when supported

        if WCSession.isSupported() {

            WCSession.default.delegate = self

            WCSession.default.activate()
        }

        // Observe saved settings

        _ = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { _ in

            Task { @MainActor in

                PhoneSync.shared.sendSoon()
            }
        }

        // Refresh when the app opens or the day changes

        let notifications: [Notification.Name] = [

            UIApplication.didBecomeActiveNotification,

            .NSCalendarDayChanged,

            UIApplication.significantTimeChangeNotification
        ]

        for name in notifications {

            _ = NotificationCenter.default.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { _ in

                Task { @MainActor in

                    PhoneSync.shared.refreshState()

                    PhoneSync.shared.sendSoon()
                }
            }
        }

        sendSoon()
    }

    // MARK: - City Changes

    func cityChanged(
        _ city: PrayerCity?
    ) {

        locatedCity = city

        sendSoon()
    }

    // MARK: - Schedule Synchronization

    func sendSoon() {

        pendingSend?.cancel()

        pendingSend = Task { [weak self] in

            do {

                try await Task.sleep(
                    for: .milliseconds(500)
                )

            } catch {

                return
            }

            guard !Task.isCancelled else {
                return
            }

            await self?.send()
        }
    }

    // MARK: - Watch Availability

    private var watchReady: Bool {

        guard WCSession.isSupported() else {
            return false
        }

        let session = WCSession.default

        return session.activationState == .activated
            && session.isPaired
            && session.isWatchAppInstalled
    }

    // MARK: - Update Notifications and Watch

    private func send() async {

        guard !Task.isCancelled else {
            return
        }

        let selectedID = savedCityID

        let settings = await makeSettings()

        guard !Task.isCancelled,
              selectedID == savedCityID
        else {
            return
        }

        // Preserve existing notifications during
        // temporary network or schedule failures.

        if !selectedID.isEmpty &&
            settings.days.isEmpty {

            log.error(
                "Prayer schedule temporarily unavailable"
            )

            return
        }

        // Share the coming days with the home screen widget
        await writeWidget(settings.days)

        // Schedule iPhone notifications

        await PhoneReminders.schedule(
            settings.days,
            every: settings.reminderMinutes,
            watchPaired: watchReady
        )

        guard !Task.isCancelled else {
            return
        }

        // Send settings and prayer times to Watch

        guard watchReady,
              settings != lastSent,
              let data = SyncCoding.encode(settings)
        else {
            return
        }

        do {

            try WCSession.default.updateApplicationContext(
                [SyncKey.settings: data]
            )

            lastSent = settings

            log.info(
                "Sent \(settings.days.count) days to the watch"
            )

        } catch {

            log.error(
                "Watch sync failed: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Home Screen Widget

    /// Shares the coming days with the widget: each prayer's time, whether it was prayed,
    /// the official Hijri date, and the calendar chosen in Settings.
    private func writeWidget(
        _ days: [SyncDayTimes]
    ) async {

        let prayerLog = PrayerLog()

        let calendar = saudi

        let currentCity = city

        var widgetDays: [WidgetDay] = []

        for day in days {

            let starts = [
                day.fajrStart,
                day.dhuhrStart,
                day.asrStart,
                day.maghribStart,
                day.ishaStart
            ]

            var prayers: [WidgetPrayer] = []

            for (prayer, start) in zip(Prayer.allCases, starts) {

                // Same id the app uses, so "confirmed" matches the prayer cards
                let entry = PrayerEntry(
                    id: PhoneReminders.key(prayer, on: start),
                    prayer: prayer,
                    time: start
                )

                prayers.append(
                    WidgetPrayer(
                        index: prayer.rawValue,
                        time: start,
                        confirmed: prayerLog.contains(entry)
                    )
                )
            }

            // Official Hijri date from the saved API response, like the app's header
            var hijri: String? = nil

            if let currentCity,
               let response = try? await service.prayerTimes(
                   for: calendar.startOfDay(for: day.fajrStart),
                   city: currentCity
               ) {

                let date = response.hijriDate

                hijri = "\(date.day) \(date.nameAr) \(date.year)"
            }

            widgetDays.append(
                WidgetDay(
                    day: WidgetShared.dayKey(day.fajrStart),
                    prayers: prayers,
                    hijri: hijri
                )
            )
        }

        // Calendar chosen in Settings, read the same way as the app
        let saved = UserDefaults.standard.string(
            forKey: SettingsKeys.calendarType
        ) ?? ""

        let calendarType = (
            PrayerCalendarType(rawValue: saved) ?? .defaultType
        ).rawValue

        WidgetShared.save(
            WidgetSnapshot(
                days: widgetDays,
                calendarType: calendarType
            )
        )
    }

    // MARK: - Prayer Confirmed on iPhone

    func prayedOnPhone(
        _ entry: PrayerEntry
    ) {

        guard entry.time <= Date.now else {
            return
        }

        // Stop this prayer's reminders

        PhoneReminders.cancel(entry.id)

        sendSoon()

        let record = SyncRecord(

            day: DayKey.of(
                entry.time,
                calendar: saudi
            ),

            prayer: entry.prayer,

            status: .completed(
                at: .now,
                source: .fromPhone
            )
        )

        send(record)
    }

    // MARK: - Send a ✓ to the Watch

    private func send(
        _ record: SyncRecord
    ) {

        guard WCSession.isSupported() else {
            return
        }

        // Tapped right after launch, or from a notification:
        // keep it until the connection is ready.

        guard WCSession.default.activationState == .activated else {

            waiting.append(record)

            return
        }

        guard watchReady,
              let data = SyncCoding.encode(record)
        else {
            return
        }

        // Queued by the system until the watch can be reached.

        WCSession.default.transferUserInfo(
            [SyncKey.record: data]
        )
    }

    private func sendWaiting() {

        let records = waiting

        waiting.removeAll()

        for record in records {

            send(record)
        }
    }

    // MARK: - Prayer Confirmed From Notification

    func confirmFromNotification(
        _ prayer: Prayer,
        start: Date
    ) {

        guard start <= Date.now else {
            return
        }

        let entry = PrayerEntry(

            id: PhoneReminders.key(
                prayer,
                on: start
            ),

            prayer: prayer,

            time: start
        )

        var prayerLog = PrayerLog()

        prayerLog.confirm(
            entry,
            at: .now
        )

        NotificationCenter.default.post(
            name: .prayerLogChanged,
            object: nil
        )

        prayedOnPhone(entry)
    }

    // MARK: - Prayer Confirmed From Watch

    fileprivate func received(
        _ record: SyncRecord
    ) {

        guard case .completed(let at, _) = record.status,

              at <= Date.now,

              let key = PhoneReminders.key(
                record.prayer,
                dayKey: record.day
              )

        else {
            return
        }

        let entry = PrayerEntry(
            id: key,
            prayer: record.prayer,
            time: at
        )

        var prayerLog = PrayerLog()

        prayerLog.confirm(
            entry,
            at: .now
        )

        NotificationCenter.default.post(
            name: .prayerLogChanged,
            object: nil
        )

        PhoneReminders.cancel(key)

        sendSoon()
    }

    // MARK: - Prayer Handled by Watch

    fileprivate func received(
        _ handled: SyncHandled
    ) {

        guard let key = PhoneReminders.key(
            handled.prayer,
            dayKey: handled.day
        ) else {
            return
        }

        PhoneReminders.markHandled(key)

        PhoneReminders.cancel(key)

        sendSoon()
    }

    // MARK: - Refresh Watch State

    func refreshState() {

        guard WCSession.isSupported() else {

            isPaired = false
            isWatchAppInstalled = false
            isReachable = false
            isConnected = false

            return
        }

        let session = WCSession.default

        guard session.activationState == .activated
        else {
            return
        }

        isPaired = session.isPaired

        isWatchAppInstalled =
            session.isWatchAppInstalled

        isReachable = session.isReachable

        if !isPaired || !isWatchAppInstalled {

            isConnected = false
        }
    }

    // MARK: - Manual Watch Connection Check

    @discardableResult
    func checkConnection() async -> Bool {

        refreshState()

        guard watchReady else {

            isConnected = false

            return false
        }

        let session = WCSession.default

        guard session.isReachable else {

            isConnected = false

            return false
        }

        let answered = await withCheckedContinuation {
            (continuation: CheckedContinuation<Bool, Never>) in

            session.sendMessage(

                [SyncKey.ping: true],

                replyHandler: { _ in

                    continuation.resume(
                        returning: true
                    )
                },

                errorHandler: { _ in

                    continuation.resume(
                        returning: false
                    )
                }
            )
        }

        isConnected = answered

        if answered {

            lastSent = nil

            sendSoon()
        }

        return answered
    }

    // MARK: - Saved City ID

    private var savedCityID: String {

        let defaults = UserDefaults.standard

        let choice = defaults.string(
            forKey: SettingsKeys.cityChoice
        ) ?? ""

        if choice == SettingsKeys.automatic {

            return defaults.string(
                forKey: SettingsKeys.lastLocatedCity
            ) ?? ""
        }

        return choice
    }

    // MARK: - Retrieve City Without GPS

    private var city: PrayerCity? {

        let id = savedCityID

        guard !id.isEmpty else {
            return nil
        }

        if let locatedCity,
           locatedCity.id == id {

            return locatedCity
        }

        return PrayerCity.availableCities.first {

            $0.id == id
        }
    }

    // MARK: - Saved Reminder Interval

    private var reminderMinutes: Int {

        let saved = UserDefaults.standard.object(
            forKey: SettingsKeys.snoozeMinutes
        ) as? Int

        let minutes = saved ?? Snooze.defaultMinutes

        return min(
            60,
            max(5, minutes)
        )
    }

    // MARK: - Build Prayer Schedule

    private func makeSettings() async -> SyncSettings {

        let interval = reminderMinutes

        guard let city else {

            return SyncSettings(
                isSetUp: false,
                reminderMinutes: interval,
                days: [],
                voice: UserDefaults.standard.bool(forKey: "voiceOverEnabled")
            )
        }

        let calendar = saudi

        let today = calendar.startOfDay(
            for: .now
        )

        var times: [[Date]] = []

        // One additional day is needed
        // to determine the final Isha window.

        for offset in 0...daysToSend {

            guard !Task.isCancelled else {
                break
            }

            guard let day = calendar.date(
                byAdding: .day,
                value: offset,
                to: today
            ) else {
                break
            }

            guard let response = try? await service.prayerTimes(
                for: day,
                city: city,
                waitForRefresh: true
            ) else {
                break
            }

            guard let dayTimes = startTimes(
                response,
                on: day
            ) else {
                break
            }

            times.append(dayTimes)
        }

        var days: [SyncDayTimes] = []

        for index in 0..<max(times.count - 1, 0) {

            guard let day = calendar.date(
                byAdding: .day,
                value: index,
                to: today
            ) else {
                break
            }

            let dailySchedule = window(

                day,

                times[index],

                nextFajr: times[index + 1][0],

                calendar: calendar
            )

            days.append(dailySchedule)
        }

        return SyncSettings(
            isSetUp: !days.isEmpty,
            reminderMinutes: interval,
            days: days,
            voice: UserDefaults.standard.bool(forKey: "voiceOverEnabled")
        )
    }

    // MARK: - Convert Prayer Times to Dates

    private func startTimes(
        _ response: PrayerAPIResponse,
        on day: Date
    ) -> [Date]? {

        let times = response.prayerTimes

        let values = [

            times.fajr,

            times.sunrise,

            times.dhuhr,

            times.asr,

            times.maghrib,

            times.isha
        ]

        let minutes = values.compactMap {

            PrayerScheduleService.minutes(
                from: $0
            )
        }

        guard minutes.count == 6 else {
            return nil
        }

        return minutes.map {

            day.addingTimeInterval(
                $0 * 60
            )
        }
    }

    // MARK: - Prayer Windows

    private func window(
        _ day: Date,
        _ times: [Date],
        nextFajr: Date,
        calendar: Calendar
    ) -> SyncDayTimes {

        // Preserve the team's existing prayer windows.

        let middleOfNight = times[4].addingTimeInterval(

            nextFajr.timeIntervalSince(
                times[4]
            ) / 2
        )

        return SyncDayTimes(

            day: DayKey.of(
                day,
                calendar: calendar
            ),

            fajrStart: times[0],
            fajrEnd: times[1],

            dhuhrStart: times[2],
            dhuhrEnd: times[3],

            asrStart: times[3],
            asrEnd: times[4],

            maghribStart: times[4],
            maghribEnd: times[5],

            ishaStart: times[5],
            ishaEnd: middleOfNight
        )
    }
}

// MARK: - Watch Connectivity Delegate

extension PhoneSync: WCSessionDelegate {

    // MARK: Activation

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith state: WCSessionActivationState,
        error: Error?
    ) {

        guard state == .activated else {
            return
        }

        Task { @MainActor in

            PhoneSync.shared.refreshState()

            PhoneSync.shared.sendWaiting()

            PhoneSync.shared.sendSoon()
        }
    }

    // MARK: Receive Watch Data

    nonisolated func session(
        _ session: WCSession,
        didReceiveUserInfo userInfo: [String: Any]
    ) {

        let payload = userInfo.compactMapValues {

            $0 as? Data
        }

        Task { @MainActor in

            if let recordData = payload[SyncKey.record],

               let record = SyncCoding.decode(
                    SyncRecord.self,
                    from: recordData
               ) {

                PhoneSync.shared.received(record)
            }

            if let handledData = payload[SyncKey.handled],

               let handled = SyncCoding.decode(
                    SyncHandled.self,
                    from: handledData
               ) {

                PhoneSync.shared.received(handled)
            }
        }
    }
    // MARK: Reachability Changes

    nonisolated func sessionReachabilityDidChange(
        _ session: WCSession
    ) {

        Task { @MainActor in

            PhoneSync.shared.refreshState()
        }
    }

    // MARK: Watch Installation Changes

    nonisolated func sessionWatchStateDidChange(
        _ session: WCSession
    ) {

        Task { @MainActor in

            PhoneSync.shared.refreshState()

            PhoneSync.shared.lastSent = nil

            PhoneSync.shared.sendSoon()
        }
    }

    // MARK: Watch Becomes Inactive

    nonisolated func sessionDidBecomeInactive(
        _ session: WCSession
    ) {

        Task { @MainActor in

            PhoneSync.shared.isConnected = false

            PhoneSync.shared.isReachable = false
        }
    }

    // MARK: Watch Deactivation

    nonisolated func sessionDidDeactivate(
        _ session: WCSession
    ) {

        Task { @MainActor in

            PhoneSync.shared.lastSent = nil

            if WCSession.isSupported() {

                WCSession.default.activate()
            }
        }
    }
}
