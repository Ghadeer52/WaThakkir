//
//  PhoneSync.swift
//  WaThakkir
//
//  Sends the watch the prayer times of the coming days and the reminder interval,
//  and keeps the iPhone's own reminders up to date.
//  Adding or removing a "prayed" ✓ syncs in both directions (see SyncState).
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

    private var lastSentState: SyncState?

    /// Every ✓ both sides agree on. Saved, so nothing is lost
    /// if the app closes before sending.
    @ObservationIgnored
    private var state = SyncState.load()

    /// Changed since the last send to the watch.
    @ObservationIgnored
    private var stateNeedsSend = false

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

                    await PhoneSync.shared.askForAlarms()
                }
            }
        }

        sendSoon()
    }

    /// For people who already allowed notifications before
    /// the adhan became an alarm. New ones are asked in onboarding.
    private func askForAlarms() async {

        guard UIApplication.shared.applicationState == .active,
              UserDefaults.standard.bool(
                  forKey: SettingsKeys.onboardingDone
              ),
              await AppNotifications.shared.isAuthorized()
        else {
            return
        }

        await PhoneAlarms.askIfNeeded()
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
              settings != lastSent || state != lastSentState,
              let data = SyncCoding.encode(settings),
              let stateData = SyncCoding.encode(state)
        else {
            return
        }

        do {

            try WCSession.default.updateApplicationContext(
                [
                    SyncKey.settings: data,
                    SyncKey.state: stateData
                ]
            )

            lastSent = settings

            lastSentState = state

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

        changedOnPhone(
            entry,
            to: .completed(
                at: .now,
                source: .fromPhone
            )
        )

        // Stop this prayer's reminders

        keepAlive {

            await PhoneReminders.cancel(entry.id)
        }
    }

    // MARK: - Confirmation Removed on iPhone

    func removedOnPhone(
        _ entry: PrayerEntry
    ) {

        changedOnPhone(
            entry,
            to: .pending
        )
    }

    private func changedOnPhone(
        _ entry: PrayerEntry,
        to status: PrayerStatus
    ) {

        state.set(
            SyncRecord(

                day: DayKey.of(
                    entry.time,
                    calendar: saudi
                ),

                prayer: entry.prayer,

                status: status
            )
        )

        state.save()

        stateNeedsSend = true

        sendState()

        sendSoon()
    }

    // MARK: - Send the ✓ State to the Watch

    private func sendState() {

        // Tapped right after launch, or from a notification:
        // sent once the connection is ready.

        guard stateNeedsSend,
              watchReady,
              let data = SyncCoding.encode(state)
        else {
            return
        }

        stateNeedsSend = false

        let session = WCSession.default

        let message = [SyncKey.state: data]

        // Right away while the watch app is running, as in a session.

        if session.isReachable {

            session.sendMessage(
                message,
                replyHandler: nil,
                errorHandler: nil
            )
        }

        // Also queued by the system until the watch can be reached.
        // Receiving it twice is harmless.

        session.transferUserInfo(message)
    }

    // MARK: - Background Time

    /// Asks iOS not to suspend the app until this short work is done.
    private func keepAlive(
        _ work: @escaping @MainActor () async -> Void
    ) {

        let task = UIApplication.shared
            .beginBackgroundTask()

        Task { @MainActor in

            await work()

            UIApplication.shared.endBackgroundTask(task)
        }
    }

    // MARK: - Prayer Confirmed From Notification

    func confirmFromNotification(
        _ prayerNumber: Int,
        start: Date
    ) async {

        guard let prayer = Prayer(rawValue: prayerNumber),
              start <= Date.now
        else {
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

        await PhoneReminders.cancel(entry.id)

        // The app may have just been launched for this answer:
        // give the connection up to 3 seconds to be ready.

        for _ in 0..<30 {

            guard WCSession.isSupported(),
                  WCSession.default.activationState != .activated
            else {
                break
            }

            try? await Task.sleep(
                for: .milliseconds(100)
            )
        }

        sendState()
    }

    // MARK: - State Received From Watch

    fileprivate func received(
        _ data: Data
    ) {

        guard let incoming = SyncCoding.decode(
            SyncState.self,
            from: data
        ) else {
            return
        }

        let changed = state.merge(incoming)

        guard !changed.records.isEmpty
                || !changed.handled.isEmpty
        else {
            return
        }

        state.save()

        var prayerLog = PrayerLog()

        var quiet: [String] = []

        for record in changed.records {

            guard let key = PhoneReminders.key(
                record.prayer,
                dayKey: record.day
            ) else {
                continue
            }

            switch record.status {

            case .completed(let at, _):

                // The watch's clock can be a moment ahead,
                // and a ✓ must never be dropped for that.

                let now = Date.now

                prayerLog.confirm(
                    PrayerEntry(
                        id: key,
                        prayer: record.prayer,
                        time: min(at, now)
                    ),
                    at: now
                )

                quiet.append(key)

            case .pending:

                prayerLog.remove(
                    PrayerEntry(
                        id: key,
                        prayer: record.prayer,
                        time: .now
                    )
                )

            case .notConfirmed:

                break
            }
        }

        // Answered on the watch: it reminds from here

        for handled in changed.handled {

            guard let key = PhoneReminders.key(
                handled.prayer,
                dayKey: handled.day
            ) else {
                continue
            }

            PhoneReminders.markHandled(key)

            quiet.append(key)
        }

        NotificationCenter.default.post(
            name: .prayerLogChanged,
            object: nil
        )

        keepAlive {

            for key in quiet {

                await PhoneReminders.cancel(key)
            }
        }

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

        // What the watch sent while the app was closed

        let stateData = session
            .receivedApplicationContext[SyncKey.state] as? Data

        Task { @MainActor in

            PhoneSync.shared.refreshState()

            if let stateData {

                PhoneSync.shared.received(stateData)
            }

            PhoneSync.shared.sendState()

            PhoneSync.shared.sendSoon()
        }
    }

    // MARK: Receive Watch Data

    // The same state can come in three ways, see SyncMessages

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any]
    ) {

        // He opened the prayer on the watch and the adhan plays there

        if let data = message[SyncKey.stopAdhan] as? Data {

            Task { @MainActor in

                guard let item = SyncCoding.decode(
                          SyncHandled.self,
                          from: data
                      ),
                      let key = PhoneReminders.key(
                          item.prayer,
                          dayKey: item.day
                      )
                else {
                    return
                }

                PhoneAlarms.cancel(key)
            }

            return
        }

        guard let data = message[SyncKey.state] as? Data else {
            return
        }

        Task { @MainActor in

            PhoneSync.shared.received(data)
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveUserInfo userInfo: [String: Any]
    ) {

        guard let data = userInfo[SyncKey.state] as? Data else {
            return
        }

        Task { @MainActor in

            PhoneSync.shared.received(data)
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {

        guard let data = applicationContext[SyncKey.state] as? Data else {
            return
        }

        Task { @MainActor in

            PhoneSync.shared.received(data)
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
