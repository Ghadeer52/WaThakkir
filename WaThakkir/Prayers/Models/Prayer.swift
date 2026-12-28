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
        case .fajr: "الفجر"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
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
        self == .today ? "صلواتي اليوم" : "صلواتي أمس"
    }
}

// MARK: - Prayer State

enum PrayerState: Equatable {
    case future
    case upcoming(String)
    case unconfirmed
    case confirmed
}
