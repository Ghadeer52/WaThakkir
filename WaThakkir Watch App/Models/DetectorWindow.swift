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

    /// A full minute of praying was seen and the prayer hasn't ended yet.
    let inPrayer: Bool

    /// Counts windows since the session started.
    let number: Int
}
