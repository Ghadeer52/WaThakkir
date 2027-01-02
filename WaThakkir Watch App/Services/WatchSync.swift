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

    /// What the two sides agree on. Saved, so nothing is lost if the app closes before sending.
    private var state = SyncState.load()

    /// Something changed before the connection was ready. Sent once it is.
    private var needsSend = false

    /// The last settings applied, so a message that only carries a ✓ doesn't rebuild the day.
    private var lastSettings: SyncSettings?

    /// A ✓ was added (`.completed`) or removed (`.pending`) on the iPhone, for today.
    /// PrayerViewModel stops or restarts that prayer's reminders.
    var onPrayerFromPhone: ((Prayer, PrayerStatus) -> Void)?

    /// New settings or times arrived. PrayerViewModel reloads the day.
    var onSettingsChanged: (() -> Void)?

    init(store: WatchPrayerStore) {
        self.store = store
        super.init()
        store.onSaved = { [weak self] record in
            // "Not confirmed" stays on the watch: the iPhone works it out from the time.
            guard record.status.isCompleted else { return }
            self?.state.set(record)
            self?.saveAndSend()
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Send

    /// He answered on the watch, so the iPhone stops reminding him about this prayer.
    func sendHandled(_ prayer: Prayer) {
        guard state.markHandled(SyncHandled(day: DayKey.of(.now), prayer: prayer)) else { return }
        saveAndSend()
    }

    /// The adhan plays on the watch now, so the iPhone's alarm stops.
    /// Only sent live: a minute later it would be useless.
    func stopAdhanOnPhone(_ prayer: Prayer) {
        guard let data = SyncCoding.encode(SyncHandled(day: DayKey.of(.now), prayer: prayer)) else { return }
        Task { @MainActor in
            // The tap may have just launched the app: give the connection 3 seconds.
            for _ in 0..<30 {
                let session = WCSession.default
                if session.activationState == .activated, session.isReachable {
                    session.sendMessage([SyncKey.stopAdhan: data], replyHandler: nil, errorHandler: nil)
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func saveAndSend() {
        state.save()
        needsSend = true
        send()
    }

    private func send() {
        let session = WCSession.default
        guard needsSend, session.activationState == .activated,
              let data = SyncCoding.encode(state) else { return }
        needsSend = false

        let message = [SyncKey.state: data]
        // Right away, and it wakes the iPhone app in the background.
        if session.isReachable { session.sendMessage(message, replyHandler: nil, errorHandler: nil) }
        // Also queued, in case that message fails or the iPhone is away. Twice is harmless.
        session.transferUserInfo(message)
        try? session.updateApplicationContext(message)
    }

    /// Keeps a background launch alive until everything was received and sent (5 seconds at most).
    @MainActor func settle() async {
        for _ in 0..<50 {
            try? await Task.sleep(for: .milliseconds(100))
            let session = WCSession.default
            if session.activationState == .activated, !session.hasContentPending, !needsSend { return }
        }
    }

    // MARK: - Receive

    func session(_ session: WCSession, activationDidCompleteWith activation: WCSessionActivationState, error: Error?) {
        guard activation == .activated else { return }
        let context = session.receivedApplicationContext
        DispatchQueue.main.async {
            // What arrived while the app was closed.
            self.receive(context)
            self.send()
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        DispatchQueue.main.async { self.receive(applicationContext) }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        DispatchQueue.main.async { self.receive(userInfo) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async { self.receive(message) }
    }

    /// The iPhone's "is the watch connected?" check.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler([SyncKey.ping: true])
    }

    /// Call on the main thread. The ✓ first, so a reloaded day already knows about it.
    private func receive(_ message: [String: Any]) {
        if let incoming = SyncCoding.decode(SyncState.self, from: message[SyncKey.state]) {
            let changed = state.merge(incoming)
            state.save()
            for record in changed.records {
                store.applyFromPhone(record)
                if record.day == DayKey.of(.now) { onPrayerFromPhone?(record.prayer, record.status) }
            }
        }
        if let settings = SyncCoding.decode(SyncSettings.self, from: message[SyncKey.settings]),
           settings != lastSettings {
            lastSettings = settings
            store.apply(settings)
            onSettingsChanged?()
        }
        if let settings = SyncCoding.decode(SyncSettings.self, from: message[SyncKey.settings]),
           settings != lastSettings {
            lastSettings = settings
            // Voice-over switch from the iPhone (Reef)
            UserDefaults.standard.set(settings.voice == true, forKey: VoiceLines.enabledKey)
            store.apply(settings)
            onSettingsChanged?()
        }
    }
}
