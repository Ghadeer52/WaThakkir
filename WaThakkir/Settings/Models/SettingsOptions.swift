import Foundation

enum Madhab: String, CaseIterable, Identifiable {
    case hanbali, shafii, maliki, hanafi
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hanbali: "حنبلي"
        case .shafii:  "شافعي"
        case .maliki:  "مالكي"
        case .hanafi:  "حنفي"
        }
    }
}

enum Gender: String, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var title: String { self == .male ? "ذكر" : "أنثى" }
}

enum PrayerPosture: String, CaseIterable, Identifiable {
    case standing, sitting
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standing: "واقف"
        case .sitting:  "جالس"
        }
    }
}

enum Snooze {
    static let range = 5...60
    static let step = 5         
    static let defaultMinutes = 10
}
