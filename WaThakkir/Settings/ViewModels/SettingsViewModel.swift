import Foundation
import Observation

@Observable
final class SettingsViewModel {
    // نسخة مؤقتة من الإعدادات
    var madhab: Madhab
    var prayerPosture: PrayerPosture
    var snoozeMinutes: Int
    var cityChoice: String

    private let defaults = UserDefaults.standard

    // القيم الافتراضية
    init() {
        cityChoice = defaults.string(forKey: SettingsKeys.cityChoice) ?? ""
        madhab          = Madhab(rawValue: defaults.string(forKey: SettingsKeys.madhab) ?? "") ?? .hanbali
        prayerPosture   = PrayerPosture(rawValue: defaults.string(forKey: SettingsKeys.prayerPosture) ?? "") ?? .standing
        snoozeMinutes   = defaults.object(forKey: SettingsKeys.snoozeMinutes) as? Int ?? Snooze.defaultMinutes
    }
    var useAutoLocation: Bool {
        get { cityChoice == SettingsKeys.automatic }
        set { cityChoice = newValue ? SettingsKeys.automatic : "" }
    }

    var cityName: String {
        PrayerCity.availableCities.first { $0.id == cityChoice }?.nameAr ?? "اختر مدينة"
    }
    
    // نحفظ كل شي
    func save() {
        defaults.set(cityChoice, forKey: SettingsKeys.cityChoice)
        defaults.set(madhab.rawValue,         forKey: SettingsKeys.madhab)
        defaults.set(prayerPosture.rawValue,  forKey: SettingsKeys.prayerPosture)
        defaults.set(snoozeMinutes,           forKey: SettingsKeys.snoozeMinutes)
    }
}
