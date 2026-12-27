//
//  LivePrayerDetector.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.

import Foundation

protocol LivePrayerDetector: AnyObject {
    /// A prayer ended, at this time.
    var onPrayerEnded: ((Date) -> Void)? { get set }

    /// He started moving again after an end, so he's praying more.
    var onMotionAfterEnd: (() -> Void)? { get set }

    func start()
    func stop()
}

