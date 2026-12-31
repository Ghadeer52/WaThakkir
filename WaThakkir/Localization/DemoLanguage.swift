import SwiftUI
import Observation

// MARK: - Demo Language

@MainActor
@Observable
final class DemoLanguage {

    // MARK: - Shared Instance

    static let shared = DemoLanguage()

    private init() {}

    // MARK: - Supported Languages

    enum Language: String {

        case arabic = "ar"
        case english = "en"
    }

    // MARK: - Current Language

    #if DEBUG

    private(set) var current: Language = .arabic

    #else

    let current: Language = .arabic

    #endif

    // MARK: - Language State

    var isEnglish: Bool {

        current == .english
    }

    var isArabic: Bool {

        current == .arabic
    }

    // MARK: - Locale

    var locale: Locale {

        switch current {

        case .arabic:

            return Locale(identifier: "ar_SA")

        case .english:

            return Locale(identifier: "en_US")
        }
    }

    // MARK: - Interface Direction

    var layoutDirection: LayoutDirection {

        isEnglish
            ? .leftToRight
            : .rightToLeft
    }

    // MARK: - Prayer Page Navigation

    // Keep the same physical swipe direction
    // in both Arabic and English.

    var pageDirection: LayoutDirection {

        .leftToRight
    }

    // MARK: - Demo Language Menu

    var switchTitle: String {

        isEnglish
            ? "العربية"
            : "English"
    }

    // MARK: - Language Switching

    #if DEBUG

    func toggle() {

        current = isEnglish
            ? .arabic
            : .english
    }

    func useArabic() {

        current = .arabic
    }

    func useEnglish() {

        current = .english
    }

    #endif

    // MARK: - Dynamic Text

    func text(
        _ arabic: String,
        _ english: String
    ) -> String {

        isEnglish ? english : arabic
    }

    // MARK: - Number Formatting

    func digits(_ value: String) -> String {

        let arabicDigits = Array("٠١٢٣٤٥٦٧٨٩")

        let englishDigits = Array("0123456789")

        return String(

            value.map { character in

                if isEnglish {

                    if let index = arabicDigits.firstIndex(
                        of: character
                    ) {

                        return englishDigits[index]
                    }

                } else {

                    if let index = englishDigits.firstIndex(
                        of: character
                    ) {

                        return arabicDigits[index]
                    }
                }

                return character
            }
        )
    }

    // MARK: - Prayer Names

    func prayerName(_ name: String) -> String {

        guard isEnglish else {
            return name
        }

        switch name {

        case "الفجر":
            return "Fajr"

        case "الظهر":
            return "Dhuhr"

        case "العصر":
            return "Asr"

        case "المغرب":
            return "Maghrib"

        case "العشاء":
            return "Isha"

        default:
            return name
        }
    }

    // MARK: - Prayer Time Formatting

    func prayerTime(_ time: String) -> String {

        guard isEnglish else {
            return time
        }

        return digits(time)
            .replacingOccurrences(
                of: "ص",
                with: "AM"
            )
            .replacingOccurrences(
                of: "م",
                with: "PM"
            )
    }

    // MARK: - Countdown Formatting

    func countdown(_ value: String) -> String {

        guard isEnglish else {
            return value
        }

        let formatted = digits(value)

        if formatted.contains(":") {

            return formatted
        }

        if formatted.contains("أقل من دقيقة") {

            return "Less than a minute"
        }

        if formatted.contains("دقيقت") {

            return "2 minutes"
        }

        if let minutes = Int(
            formatted.filter(\.isNumber)
        ) {

            return minutes == 1
                ? "1 minute"
                : "\(minutes) minutes"
        }

        if formatted.contains("دقيقة") {

            return "1 minute"
        }

        return formatted
    }
}

// MARK: - Demo Language Environment

extension View {

    @MainActor
    func demoLanguageEnvironment(
        _ language: DemoLanguage
    ) -> some View {

        self
            .environment(language)
            .environment(
                \.locale,
                language.locale
            )
            .environment(
                \.layoutDirection,
                language.layoutDirection
            )
    }
}
