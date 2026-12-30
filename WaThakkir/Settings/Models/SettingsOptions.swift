import Foundation

enum Madhab: String, CaseIterable, Identifiable {
    case hanbali, shafii, maliki, hanafi
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hanbali: String(localized: "حنبلي")
        case .shafii:  String(localized: "شافعي")
        case .maliki:  String(localized: "مالكي")
        case .hanafi:  String(localized: "حنفي")
        }
    }
}

enum PrayerPosture: String, CaseIterable, Identifiable {
    case standing, sitting
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standing: String(localized: "واقف")
        case .sitting:  String(localized: "جالس")
        }
    }
}

enum Snooze {
    static let range = 5...60
    static let step = 5
    static let defaultMinutes = 10
}
