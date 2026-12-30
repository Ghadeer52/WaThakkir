import Foundation

// MARK: - Prayer

enum Prayer: Int, CaseIterable {
    case fajr
    case dhuhr
    case asr
    case maghrib
    case isha

    var name: String {
        switch self {
        case .fajr: String(localized: "الفجر")
        case .dhuhr: String(localized: "الظهر")
        case .asr: String(localized: "العصر")
        case .maghrib: String(localized: "المغرب")
        case .isha: String(localized: "العشاء")
        }
    }
}

// MARK: - Prayer Entry

struct PrayerEntry: Identifiable {
    let id: String
    let prayer: Prayer
    let time: Date
}

// MARK: - Prayer Tab

enum PrayerTab: CaseIterable, Hashable {
    case yesterday
    case today

    var title: String {
        self == .today
            ? String(localized: "صلواتي اليوم")
            : String(localized: "صلواتي أمس")
    }
}

// MARK: - Prayer State

enum PrayerState: Equatable {
    case future
    case upcoming(String)
    case unconfirmed
    case confirmed
}
