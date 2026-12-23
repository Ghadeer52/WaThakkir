import Foundation
import Observation

@Observable
final class SettingsViewModel {
    // نسخة مؤقتة من الإعدادات (تتعدل في الشيت)
    var useAutoLocation: Bool
    var cityName: String
    var cityLatitude: Double
    var cityLongitude: Double
    var madhab: Madhab
    var gender: Gender
    var prayerPosture: PrayerPosture
    var snoozeMinutes: Int

    private let defaults = UserDefaults.standard

    // ١. لما ينفتح الشيت: نقرا المحفوظ (أو القيم الافتراضية)
    init() {
        useAutoLocation = defaults.object(forKey: SettingsKeys.useAutoLocation) as? Bool ?? true
        cityName        = defaults.string(forKey: SettingsKeys.cityName) ?? "الرياض"
        cityLatitude    = defaults.object(forKey: SettingsKeys.cityLatitude) as? Double ?? 24.71
        cityLongitude   = defaults.object(forKey: SettingsKeys.cityLongitude) as? Double ?? 46.67
        madhab          = Madhab(rawValue: defaults.string(forKey: SettingsKeys.madhab) ?? "") ?? .hanbali
        gender          = Gender(rawValue: defaults.string(forKey: SettingsKeys.gender) ?? "") ?? .male
        prayerPosture   = PrayerPosture(rawValue: defaults.string(forKey: SettingsKeys.prayerPosture) ?? "") ?? .standing
        snoozeMinutes   = defaults.object(forKey: SettingsKeys.snoozeMinutes) as? Int ?? Snooze.defaultMinutes
    }

    // ٢. لما يختار مدينة
    func select(_ city: City) {
        cityName      = city.name
        cityLatitude  = city.latitude
        cityLongitude = city.longitude
    }

    // ٣. لما يضغط ✓: نحفظ كل شي
    func save() {
        defaults.set(useAutoLocation,         forKey: SettingsKeys.useAutoLocation)
        defaults.set(cityName,                forKey: SettingsKeys.cityName)
        defaults.set(cityLatitude,            forKey: SettingsKeys.cityLatitude)
        defaults.set(cityLongitude,           forKey: SettingsKeys.cityLongitude)
        defaults.set(madhab.rawValue,         forKey: SettingsKeys.madhab)
        defaults.set(gender.rawValue,         forKey: SettingsKeys.gender)
        defaults.set(prayerPosture.rawValue,  forKey: SettingsKeys.prayerPosture)
        defaults.set(snoozeMinutes,           forKey: SettingsKeys.snoozeMinutes)
    }
}
