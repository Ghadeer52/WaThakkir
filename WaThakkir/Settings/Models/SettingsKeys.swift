import Foundation

// MARK: - Settings Storage Keys

enum SettingsKeys {

    static let cityChoice = "WaThakkir.cityChoice"

    static let automatic = "automatic"

    static let lastLocatedCity = "WaThakkir.lastLocatedCity"

    static let onboardingDone = "WaThakkir.onboardingDone"

    static let madhab = "madhab"

    static let prayerPosture = "prayerPosture"

    static let snoozeMinutes = "snoozeMinutes"

    static let calendarType = "WaThakkir.calendarType"
}

// MARK: - Calendar Preference

enum PrayerCalendarType: String, CaseIterable, Identifiable {

    case system
    case hijri
    case gregorian

    var id: String {
        rawValue
    }

    var title: String {

        switch self {

        case .system:
            return String(localized: "حسب إعدادات الجهاز")

        case .hijri:
            return String(localized: "هجري")

        case .gregorian:
            return String(localized: "ميلادي")
        }
    }

    static let defaultType: PrayerCalendarType = .system

    // MARK: - Resolve Display Calendar

    var resolved: PrayerCalendarType {

        switch self {

        case .hijri:
            return .hijri

        case .gregorian:
            return .gregorian

        case .system:

            switch Calendar.autoupdatingCurrent.identifier {

            case .islamic,
                 .islamicCivil,
                 .islamicTabular,
                 .islamicUmmAlQura:

                return .hijri

            default:

                return .gregorian
            }
        }
    }
}
