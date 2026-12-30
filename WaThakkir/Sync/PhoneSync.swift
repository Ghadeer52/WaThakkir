//
//  PhoneSync.swift
//  WaThakkir
//
//  Sends the watch what it needs: the prayer times of the coming days and the
//  reminder interval the user chose in Settings.
//  Also schedules the iPhone's own prayer reminders, and syncs "prayed" both ways.
//
//  Uses SyncMessages.swift and PrayerStatus.swift from the watch folder.
//  Both must be members of the WaThakkir (iPhone) target too.
//

import Foundation
import Observation
import UIKit
import WatchConnectivity
import os

// Same raw values as the watch's Prayer (fajr = 0 … isha = 4), so both sides read the same JSON.
extension Prayer: Codable {}

@MainActor
@Observable
final class PhoneSync: NSObject {

    static let shared = PhoneSync()

    // MARK: - Watch connection (shown in onboarding and Settings)

    private(set) var isPaired = false
    private(set) var isWatchAppInstalled = false
    private(set) var isReachable = false

    /// The watch answered the last check.
    private(set) var isConnected = false

    private let service = PrayerScheduleService()
    private let log = Logger(subsystem: "WaThakkir", category: "PhoneSync")
    private let daysToSend = 30

    /// Set by PrayerViewModel when "automatic location" finds the city.
    private var locatedCity: PrayerCity?

    private var lastSent: SyncSettings?
    private var pendingSend: Task<Void, Never>?

    private var saudi: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 10800)!
        return calendar
    }

    // MARK: - Start

    /// Call once when the app starts.
    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()

        // Settings and the chosen city are saved in UserDefaults.
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in PhoneSync.shared.sendSoon() }
        }

        // A new day adds a new day to the list: when the app opens, or at midnight while it is open.
        for name in [UIApplication.didBecomeActiveNotification, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in PhoneSync.shared.sendSoon() }
            }
        }
    }

    /// PrayerViewModel calls this when the city changes.
    func cityChanged(_ city: PrayerCity?) {
        locatedCity = city
        sendSoon()
    }

    // MARK: - Send

    /// Waits a moment so several changes in a row send only once.
    func sendSoon() {
        pendingSend?.cancel()
        pendingSend = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await send()
        }
    }

    private var watchReady: Bool {
        let session = WCSession.default
        return session.activationState == .activated && session.isPaired && session.isWatchAppInstalled
    }

    private func send() async {
        let session = WCSession.default
        let settings = await makeSettings()

        await PhoneReminders.schedule(settings.days, every: settings.reminderMinutes, watchPaired: watchReady)

        guard watchReady,
              settings != lastSent,
              let data = SyncCoding.encode(settings) else { return }

        do {
            try session.updateApplicationContext([SyncKey.settings: data])
            lastSent = settings
            log.info("Sent \(settings.days.count) days to the watch")
        } catch {
            log.error("Could not send to the watch: \(error.localizedDescription)")
        }
    }

    // MARK: - Prayed

    func prayedOnPhone(_ entry: PrayerEntry) {
        PhoneReminders.cancel(entry.id)
        guard watchReady else { return }
        let record = SyncRecord(
            day: DayKey.of(entry.time, calendar: saudi),
            prayer: entry.prayer,
            status: .completed(at: .now, source: .fromPhone)
        )
        if let data = SyncCoding.encode(record) {
            WCSession.default.transferUserInfo([SyncKey.record: data])
        }
    }

    func confirmFromNotification(_ prayer: Prayer, start: Date) {
        let entry = PrayerEntry(id: PhoneReminders.key(prayer, on: start), prayer: prayer, time: start)
        var log = PrayerLog()
        log.confirm(entry, at: .now)
        NotificationCenter.default.post(name: .prayerLogChanged, object: nil)
        prayedOnPhone(entry)
    }

    fileprivate func received(_ record: SyncRecord) {
        guard case .completed(let at, _) = record.status,
              let key = PhoneReminders.key(record.prayer, dayKey: record.day) else { return }
        var log = PrayerLog()
        log.confirm(PrayerEntry(id: key, prayer: record.prayer, time: at), at: .now)
        NotificationCenter.default.post(name: .prayerLogChanged, object: nil)
        PhoneReminders.cancel(key)
    }

    fileprivate func received(_ handled: SyncHandled) {
        guard let key = PhoneReminders.key(handled.prayer, dayKey: handled.day) else { return }
        PhoneReminders.markHandled(key)
        PhoneReminders.cancel(key)
    }

    // MARK: - Check the watch

    func refreshState() {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else { return }
        isPaired = session.isPaired
        isWatchAppInstalled = session.isWatchAppInstalled
        isReachable = session.isReachable
        if !isPaired || !isWatchAppInstalled { isConnected = false }
    }

    /// Sends a ping and waits for the watch to answer. The watch app must be open.
    @discardableResult
    func checkConnection() async -> Bool {
        refreshState()
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            isConnected = false
            return false
        }

        let answered = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            session.sendMessage(
                [SyncKey.ping: true],
                replyHandler: { _ in continuation.resume(returning: true) },
                errorHandler: { _ in continuation.resume(returning: false) }
            )
        }

        isConnected = answered
        if answered {
            lastSent = nil
            sendSoon()
        }
        return answered
    }

    // MARK: - Build the message

    private var city: PrayerCity? {
        let choice = UserDefaults.standard.string(forKey: SettingsKeys.cityChoice) ?? ""
        if choice == SettingsKeys.automatic { return locatedCity }
        return PrayerCity.availableCities.first { $0.id == choice } ?? locatedCity
    }

    private var reminderMinutes: Int {
        UserDefaults.standard.object(forKey: SettingsKeys.snoozeMinutes) as? Int ?? Snooze.defaultMinutes
    }

    private func makeSettings() async -> SyncSettings {
        guard let city else {
            return SyncSettings(isSetUp: false, reminderMinutes: reminderMinutes, days: [])
        }

        let calendar = saudi
        let today = calendar.startOfDay(for: .now)

        // One extra day: Isha's end needs the next day's Fajr.
        var times: [[Date]] = []
        for offset in 0...daysToSend {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let response = try? await service.prayerTimes(for: day, city: city),
                  let dayTimes = startTimes(response, on: day) else { break }
            times.append(dayTimes)
        }

        var days: [SyncDayTimes] = []
        for index in 0..<max(times.count - 1, 0) {
            guard let day = calendar.date(byAdding: .day, value: index, to: today) else { break }
            days.append(window(day, times[index], nextFajr: times[index + 1][0], calendar: calendar))
        }

        return SyncSettings(isSetUp: !days.isEmpty, reminderMinutes: reminderMinutes, days: days)
    }

    /// Fajr, sunrise, Dhuhr, Asr, Maghrib, Isha on `day`.
    private func startTimes(_ response: PrayerAPIResponse, on day: Date) -> [Date]? {
        let t = response.prayerTimes
        let minutes = [t.fajr, t.sunrise, t.dhuhr, t.asr, t.maghrib, t.isha]
            .compactMap(PrayerScheduleService.minutes(from:))
        guard minutes.count == 6 else { return nil }
        return minutes.map { day.addingTimeInterval($0 * 60) }
    }

    // Each prayer ends when the next begins. Fajr ends at sunrise, Isha at the middle of the night.
    // TODO: [Team] Confirm these ends with a scholar.
    private func window(_ day: Date, _ t: [Date], nextFajr: Date, calendar: Calendar) -> SyncDayTimes {
        let middleOfNight = t[4].addingTimeInterval(nextFajr.timeIntervalSince(t[4]) / 2)
        return SyncDayTimes(
            day: DayKey.of(day, calendar: calendar),
            fajrStart: t[0], fajrEnd: t[1],
            dhuhrStart: t[2], dhuhrEnd: t[3],
            asrStart: t[3], asrEnd: t[4],
            maghribStart: t[4], maghribEnd: t[5],
            ishaStart: t[5], ishaEnd: middleOfNight
        )
    }
}

// MARK: - WCSessionDelegate

extension PhoneSync: WCSessionDelegate {

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        guard state == .activated else { return }
        Task { @MainActor in
            PhoneSync.shared.refreshState()
            PhoneSync.shared.sendSoon()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let record = SyncCoding.decode(SyncRecord.self, from: userInfo[SyncKey.record]) {
            Task { @MainActor in PhoneSync.shared.received(record) }
        }
        if let handled = SyncCoding.decode(SyncHandled.self, from: userInfo[SyncKey.handled]) {
            Task { @MainActor in PhoneSync.shared.received(handled) }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in PhoneSync.shared.refreshState() }
    }

    // The watch app was installed, or another watch was paired.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            PhoneSync.shared.refreshState()
            PhoneSync.shared.lastSent = nil
            PhoneSync.shared.sendSoon()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    // Required on iPhone when the user switches watches.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}
