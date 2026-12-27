//
//  Prayer.swift
//  WaThakkir Watch App
//
//  The five daily prayers.
//  Used by almost every file: flow, storage, sync, notifications.
//  Shared with the iPhone target (the two sides exchange it in sync messages).
//
//  TODO: [iPhone team] Add this file to the WaThakkir (iPhone) target too. Don't copy it.
//

import Foundation

/// The five daily prayers, in the order they happen during the day.
///
/// The raw value (0…4) gives the order, so "the prayer after this one" is easy to work out.
enum Prayer: Int, CaseIterable, Codable, Identifiable {
    case fajr, dhuhr, asr, maghrib, isha

    // MARK: - Identity

    /// Stable id for SwiftUI lists.
    var id: Int { rawValue }

    /// Name shown in notifications and on the screens.
    /// Wrapped in `String(localized:)` so Xcode adds it to the String Catalog.
    var arabicName: String {
        switch self {
        case .fajr:    String(localized: "الفجر")
        case .dhuhr:   String(localized: "الظهر")
        case .asr:     String(localized: "العصر")
        case .maghrib: String(localized: "المغرب")
        case .isha:    String(localized: "العشاء")
        }
    }
}
