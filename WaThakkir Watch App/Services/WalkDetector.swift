//
//  WalkDetector.swift
//  WaThakkir Watch App
//
//  Notices that he is walking, using the watch's own activity recognition (not our model,
//  which only knows Praying and NotPraying).
//  Used only after a prayer was detected: walking away means he is done, so we can ask.
//
//  Needs the Motion & Fitness permission. Without it nothing is reported,
//  and the question simply comes after the normal 5-minute wait.
//

import Foundation
import CoreMotion

final class WalkDetector {

    /// He must keep walking this long, so a step or two between prayers doesn't count.
    static let minWalk: TimeInterval = 10

    /// Main thread. Called once per `start()`.
    var onWalking: (() -> Void)?

    private let manager = CMMotionActivityManager()
    private var walkTimer: Timer?
    private var isRunning = false

    /// Shows the permission question if it was never answered. Called at launch,
    /// so it doesn't appear in the middle of a prayer.
    func requestPermission() {
        guard CMMotionActivityManager.isActivityAvailable(),
              CMMotionActivityManager.authorizationStatus() == .notDetermined else { return }
        manager.queryActivityStarting(from: .now.addingTimeInterval(-60), to: .now, to: .main) { _, _ in }
    }

    /// Does nothing if already running, so a longer wait keeps the same watch.
    func start() {
        guard !isRunning, CMMotionActivityManager.isActivityAvailable() else { return }
        isRunning = true
        manager.startActivityUpdates(to: .main) { [weak self] activity in
            guard let self, self.isRunning, let activity else { return }
            self.update(isWalking: (activity.walking || activity.running) && activity.confidence != .low)
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        manager.stopActivityUpdates()
        walkTimer?.invalidate()
        walkTimer = nil
    }

    /// Updates come only when the activity changes, so a timer measures how long he walks.
    private func update(isWalking: Bool) {
        guard isWalking else {
            walkTimer?.invalidate()
            walkTimer = nil
            return
        }
        guard walkTimer == nil else { return }
        walkTimer = Timer.scheduledTimer(withTimeInterval: Self.minWalk, repeats: false) { [weak self] _ in
            guard let self, self.isRunning else { return }
            self.stop()
            self.onWalking?()
        }
    }
}
