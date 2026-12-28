//
//  PrayerSessionManager.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

import Foundation
import WatchKit

final class PrayerSessionManager: NSObject {

    var length: TimeInterval = 60 * 60

    /// The hour is over, or the system stopped the session early.
    var onEnded: (() -> Void)?

    private var session: WKExtendedRuntimeSession?
    private var endTimer: Timer?
    private(set) var startedAt: Date?

    var isRunning: Bool { startedAt != nil }

    // MARK: - Start and stop

    func start(now: Date = .now) {
        guard !isRunning else { return }
        startedAt = now

        let newSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start()
        session = newSession

        endTimer = Timer.scheduledTimer(withTimeInterval: length, repeats: false) { [weak self] _ in
            self?.end()
        }
    }

    /// Stops without calling `onEnded` (used when the flow already decided).
    func stop() {
        endTimer?.invalidate()
        endTimer = nil
        if session?.state == .running { session?.invalidate() }
        session = nil
        startedAt = nil
    }

    private func end() {
        guard isRunning else { return }
        stop()
        onEnded?()
    }

    // MARK: - For the session screen

    /// 0…1 for the ring: how much of the hour has passed.
    func ringProgress(now: Date = .now) -> Double {
        guard let start = startedAt else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start)) / length)
    }

    /// Time left, or `nil` when no session is running.
    func remaining(now: Date = .now) -> TimeInterval? {
        guard let start = startedAt else { return nil }
        return max(0, length - now.timeIntervalSince(start))
    }

    /// The design shows "10 minutes left" only in the last 10 minutes.
    func showsRemaining(now: Date = .now) -> Bool {
        guard let left = remaining(now: now) else { return false }
        return left <= 10 * 60
    }
}

// MARK: - System session

extension PrayerSessionManager: WKExtendedRuntimeSessionDelegate {

    func extendedRuntimeSessionDidStart(_ session: WKExtendedRuntimeSession) {}

    func extendedRuntimeSessionWillExpire(_ session: WKExtendedRuntimeSession) {
        DispatchQueue.main.async { if session === self.session { self.end() } }
    }

    /// Ended early by the system: treat it as ended and ask him, rather than guess.
    func extendedRuntimeSession(_ session: WKExtendedRuntimeSession,
                                didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                error: Error?) {
        // If this prints right after "I'm praying", the session never started
        // (app not on screen, or the physical-therapy background mode is missing).
        print("Session stopped: reason \(reason.rawValue), \(String(describing: error))")
        // Only the current session: an old one we stopped ourselves reports here too.
        DispatchQueue.main.async { if session === self.session { self.end() } }
    }
}
