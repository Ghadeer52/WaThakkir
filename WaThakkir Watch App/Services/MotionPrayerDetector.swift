//
//  MotionPrayerDetector.swift
//  WaThakkir Watch App
//
//  Connects the Core ML PrayerMotionDetector to the flow's LivePrayerDetector.
//  "Prayer detected" → `onPrayerEnded`; the flow then waits 5 minutes and asks.
//  The model has no "he moved again" signal, so `onMotionAfterEnd` is never called.
//

import Foundation
import Observation

final class MotionPrayerDetector: LivePrayerDetector {

    var onPrayerEnded: ((Date) -> Void)?
    var onMotionAfterEnd: (() -> Void)?

    private let motion = PrayerMotionDetector()

    init() {
        motion.onPrayerDetected = { [weak self] time in
            self?.onPrayerEnded?(time)
        }
        motion.onWindowResult = { label, probability in
            DetectorDebugState.shared.update(label: label, probability: probability)
        }
    }

    func start() {
        DetectorDebugState.shared.reset()
        motion.start()
    }

    func stop() {
        motion.stop()
    }
}

// MARK: - Debug

/// Turn on to show the last 5-second window result on the session screen.
enum DetectorDebugFlag {
    #if DEBUG
    static let isOn = true
    #else
    static let isOn = false
    #endif
}

/// Last window result. Updated on the main thread (PrayerMotionDetector calls back on main).
@Observable
final class DetectorDebugState {
    static let shared = DetectorDebugState()

    private(set) var label: String?
    private(set) var probability: Double = 0
    private(set) var windows = 0

    func update(label: String, probability: Double) {
        self.label = label
        self.probability = probability
        windows += 1
    }

    func reset() {
        label = nil
        probability = 0
        windows = 0
    }
}
