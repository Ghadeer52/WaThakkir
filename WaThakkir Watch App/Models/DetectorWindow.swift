//
//  DetectorWindow.swift
//  WaThakkir Watch App
//
//  The model's answer for one 5-second window. Only used by the debug view.
//

import Foundation

struct DetectorWindow: Equatable {
    let label: String
    let probability: Double

    /// A movement was seen and the count for this prayer isn't complete yet.
    let inPrayer: Bool

    /// Counts windows since the session started.
    let number: Int
}
