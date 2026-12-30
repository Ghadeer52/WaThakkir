import Foundation
import Observation

@Observable
final class SettingsViewModel {
    // نسخة مؤقتة من الإعدادات
    var madhab: Madhab
    var prayerPosture: PrayerPosture
    var snoozeMinutes: Int
    var cityChoice: String

    private var manualCityID: String
    private let original: Snapshot
    private let defaults = UserDefaults.standard

    // القيم الافتراضية
    init() {
        let defaults = UserDefaults.standard
        let city    = defaults.string(forKey: SettingsKeys.cityChoice) ?? ""
        let madhab  = Madhab(rawValue: defaults.string(forKey: SettingsKeys.madhab) ?? "") ?? .hanbali
        let posture = PrayerPosture(rawValue: defaults.string(forKey: SettingsKeys.prayerPosture) ?? "") ?? .standing
        let snooze  = defaults.object(forKey: SettingsKeys.snoozeMinutes) as? Int ?? Snooze.defaultMinutes

        cityChoice      = city
        self.madhab     = madhab
        prayerPosture   = posture
        snoozeMinutes   = snooze
        manualCityID    = city == SettingsKeys.automatic ? "" : city
        original        = Snapshot(cityChoice: city, madhab: madhab, prayerPosture: posture, snoozeMinutes: snooze)
    }

    var useAutoLocation: Bool {
        get { cityChoice == SettingsKeys.automatic }
        set { cityChoice = newValue ? SettingsKeys.automatic : manualCityID }
    }

    var cityName: String {
        PrayerCity.availableCities.first { $0.id == cityChoice }?.nameAr ?? "اختر مدينة"
    }

    func selectCity(_ id: String) {
        manualCityID = id
        cityChoice = id
    }

    // فيه تغيير ما انحفظ؟
    var hasChanges: Bool {
        Snapshot(cityChoice: cityChoice, madhab: madhab, prayerPosture: prayerPosture, snoozeMinutes: snoozeMinutes) != original
    }

    // نحفظ كل شي
    func save() {
        defaults.set(cityChoice,              forKey: SettingsKeys.cityChoice)
        defaults.set(madhab.rawValue,         forKey: SettingsKeys.madhab)
        defaults.set(prayerPosture.rawValue,  forKey: SettingsKeys.prayerPosture)
        defaults.set(snoozeMinutes,           forKey: SettingsKeys.snoozeMinutes)
    }

    private struct Snapshot: Equatable {
        let cityChoice: String
        let madhab: Madhab
        let prayerPosture: PrayerPosture
        let snoozeMinutes: Int
    }
}
