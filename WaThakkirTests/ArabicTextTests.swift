import Foundation
import Testing
@testable import WaThakkir

/// Checks that Localizable.xcstrings is in the app and gives the right Arabic plurals.
@MainActor
struct ArabicTextTests {

    @Test func arabicIsTheOnlyLanguage() {
        #expect(Bundle.main.localizations.filter { $0 != "Base" } == ["ar"])
    }

    @Test(arguments: [
        (1, "دقيقة واحدة"),
        (2, "دقيقتان"),
        (5, "٥ دقائق"),
        (15, "١٥ دقيقة"),
    ])
    func minutesPlural(minutes: Int, expected: String) {
        let text = String(
            localized: "\(minutes) دقيقة",
            locale: Locale(identifier: "ar_SA")
        )
        #expect(text == expected)
    }
}
