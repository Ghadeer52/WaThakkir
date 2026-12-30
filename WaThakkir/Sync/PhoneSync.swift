//
//  PhoneSync.swift
//  WaThakkir
//
//  Sends the watch what it needs: the prayer times of the coming days and the
//  reminder interval the user chose in Settings.
//  "Prayed" ✓ syncs in both directions. Removing a ✓ is not synced yet.
//
//  Uses SyncMessages.swift and PrayerStatus.swift from the watch folder.
//  Both must be members of the WaThakkir (iPhone) target too.
//

import Foundation
import UIKit
import WatchConnectivity
import os

extension Notification.Name {
    /// Posted after a ✓ from the watch is saved, so the screen can reload.
    static let watchPrayerSaved = Notification.Name("WaThakkir.watchPrayerSaved")
}

// Same raw values as the watch's Prayer (fajr = 0 … isha = 4), so both sides read the same JSON.
extension Prayer: Codable {}

@MainActor
final class PhoneSync: NSObject {

    static let shared = PhoneSync()

    /// Same value as `SyncKey.record`, readable from the background delegate call.
    nonisolated private static let recordKey = "record"

    private let service = PrayerScheduleService()
    private let log = Logger(subsystem: "WaThakkir", category: "PhoneSync")
    private let daysToSend = 30

    /// Set by PrayerViewModel when "automatic location" finds the city.
    private var locatedCity: PrayerCity?

    private var lastSent: SyncSettings?
    private var pendingSend: Task<Void, Never>?

    /// ✓ tapped before the connection was ready. Sent once it is.
    private var waiting: [SyncRecord] = []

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
    private func sendSoon() {
        pendingSend?.cancel()
        pendingSend = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await send()
        }
    }

    private func send() async {
        let session = WCSession.default
        guard session.activationState == .activated,
              session.isPaired,
              session.isWatchAppInstalled else { return }

        let settings = await makeSettings()
        guard settings != lastSent,
              let data = SyncCoding.encode(settings) else { return }

        do {
            try session.updateApplicationContext([SyncKey.settings: data])
            lastSent = settings
            log.info("Sent \(settings.days.count) days to the watch")
        } catch {
            log.error("Could not send to the watch: \(error.localizedDescription)")
        }
    }

    // MARK: - Prayed (both directions)

    /// A ✓ tapped on the iPhone.
    func send(_ record: SyncRecord) {
        let session = WCSession.default
        guard session.activationState == .activated else {
            waiting.append(record)
            return
        }
        guard session.isPaired,
              session.isWatchAppInstalled,
              let data = SyncCoding.encode(record) else { return }
        // Queued by the system until the watch can be reached.
        session.transferUserInfo([SyncKey.record: data])
    }

    private func sendWaiting() {
        let records = waiting
        waiting.removeAll()
        records.forEach(send)
    }

    /// A ✓ saved on the watch. The iPhone only stores ✓, so other statuses are ignored.
    private func receive(_ data: Data) {
        guard let record = SyncCoding.decode(SyncRecord.self, from: data),
              case .completed = record.status,
              let id = PrayerLog.id(day: record.day, prayer: record.prayer) else { return }
        var prayerLog = PrayerLog()
        prayerLog.confirm(id: id)
        NotificationCenter.default.post(name: .watchPrayerSaved, object: nil)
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
            PhoneSync.shared.sendWaiting()
            PhoneSync.shared.sendSoon()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let data = userInfo[Self.recordKey] as? Data else { return }
        Task { @MainActor in PhoneSync.shared.receive(data) }
    }

    // The watch app was installed, or another watch was paired.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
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
