import Foundation

// Arabic-Indic digits for numbers and times shown on the watch.
private let arabicLocale = Locale(identifier: "ar_SA")

extension Int {
    var arabicDigits: String {
        formatted(.number.locale(arabicLocale))
    }
}

extension Date {
    /// Short time such as "٢:٤٩ م".
    var arabicTime: String {
        formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: arabicLocale))
    }
}
