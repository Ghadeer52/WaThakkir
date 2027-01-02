//
//  WatchSync.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//
 
import Foundation
import WatchConnectivity
 
final class WatchSync: NSObject, WCSessionDelegate {
 
    private let store: WatchPrayerStore
 
    /// Saved before the connection was ready. Sent once it is.
    private var waiting: [SyncRecord] = []
 
    /// A ✓ saved on the iPhone arrived for today. PrayerViewModel stops that prayer's reminders.
    var onPrayerFromPhone: ((Prayer, Date) -> Void)?
 
    /// New settings or times arrived. PrayerViewModel reloads the day.
    var onSettingsChanged: (() -> Void)?
 
    init(store: WatchPrayerStore) {
        self.store = store
        super.init()
        store.onSaved = { [weak self] record in self?.send(record) }
    }
 
    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }
 
    // MARK: - Send
 
    private func send(_ record: SyncRecord) {
        guard WCSession.default.activationState == .activated else {
            waiting.append(record)
            return
        }
        guard let data = SyncCoding.encode(record) else { return }
        // Queued by the system until the iPhone can be reached.
        WCSession.default.transferUserInfo([SyncKey.record: data])
    }
 
    // 🐝
    func sendHandled(_ prayer: Prayer) {
        guard WCSession.default.activationState == .activated,
              let data = SyncCoding.encode(SyncHandled(day: DayKey.of(.now), prayer: prayer)) else { return }
        WCSession.default.transferUserInfo([SyncKey.handled: data])
    }
 
    // MARK: - Receive
 
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        DispatchQueue.main.async {
            // Settings that arrived while the app was closed.
            self.receiveSettings(session.receivedApplicationContext)
 
            let toSend = self.waiting
            self.waiting.removeAll()
            toSend.forEach(self.send)
        }
    }
 
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        DispatchQueue.main.async {
            self.receiveSettings(applicationContext)
        }
    }
 
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let record = SyncCoding.decode(SyncRecord.self, from: userInfo[SyncKey.record]) else { return }
        DispatchQueue.main.async {
            guard self.store.applyFromPhone(record),
                  record.day == DayKey.of(.now),
                  case .completed(let at, _) = record.status else { return }
            self.onPrayerFromPhone?(record.prayer, at)
        }
    }
 
    // 🐝
    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler([SyncKey.ping: true])
    }
 
    /// Call on the main thread.
    private func receiveSettings(_ applicationContext: [String: Any]) {
        guard let settings = SyncCoding.decode(SyncSettings.self, from: applicationContext[SyncKey.settings]) else {
            return
        }
        UserDefaults.standard.set(settings.voice == true, forKey: VoiceLines.enabledKey)
        store.apply(settings)
        onSettingsChanged?()
    }
}
 
