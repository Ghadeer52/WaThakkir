//
//  Untitled.swift
//  WaThakkir
//
//  Created by WajenN on 16/07/1448 AH.
//

//
//  FakeLiveDetector.swift
//  WaThakkir Watch App
//
//  TEMPORARY: delete when the model teammate's detector is ready,
//  together with the "Temporary" section in Prayer.swift.
//  Pretends a prayer ended after its rough length, without reading any movement.
//

import Foundation

final class FakeLiveDetector: LivePrayerDetector {

    var onPrayerEnded: ((Date) -> Void)?
    var onMotionAfterEnd: (() -> Void)?

    private let after: TimeInterval
    private var timer: Timer?

    init(after: TimeInterval) {
        self.after = after
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: after, repeats: false) { [weak self] _ in
            self?.onPrayerEnded?(.now)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}
