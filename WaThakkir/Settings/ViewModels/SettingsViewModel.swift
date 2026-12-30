import Foundation
import Observation

// MARK: - Settings View Model

@MainActor
@Observable
final class SettingsViewModel {

    // MARK: - Settings Snapshot

    private struct Snapshot: Equatable {

        var choice: String

        var locatedID: String

        var madhab: Madhab

        var posture: PrayerPosture

        var minutes: Int

        var calendarType: PrayerCalendarType
    }

    // MARK: - Storage

    private let defaults: UserDefaults

    private var original: Snapshot

    private var draft: Snapshot

    private var previousManualCityID: String

    // MARK: - Initialization

    init(defaults: UserDefaults = .standard) {

        self.defaults = defaults

        let savedChoice = defaults.string(
            forKey: SettingsKeys.cityChoice
        ) ?? ""

        let savedLocation = defaults.string(
            forKey: SettingsKeys.lastLocatedCity
        ) ?? ""

        let savedMadhab = defaults.string(
            forKey: SettingsKeys.madhab
        ) ?? ""

        let savedPosture = defaults.string(
            forKey: SettingsKeys.prayerPosture
        ) ?? ""

        let savedMinutes = defaults.object(
            forKey: SettingsKeys.snoozeMinutes
        ) as? Int ?? Snooze.defaultMinutes

        let savedCalendar = defaults.string(
            forKey: SettingsKeys.calendarType
        ) ?? ""

        let saved = Snapshot(

            choice: savedChoice,

            locatedID: savedLocation,

            madhab: Madhab(
                rawValue: savedMadhab
            ) ?? .hanbali,

            posture: PrayerPosture(
                rawValue: savedPosture
            ) ?? .standing,

            minutes: savedMinutes,

            calendarType: PrayerCalendarType(
                rawValue: savedCalendar
            ) ?? .defaultType
        )

        original = saved

        draft = saved

        previousManualCityID =
            savedChoice == SettingsKeys.automatic
            ? ""
            : savedChoice
    }

    // MARK: - Calendar Preference

    var calendarType: PrayerCalendarType {

        get {
            draft.calendarType
        }

        set {
            draft.calendarType = newValue
        }
    }

    // MARK: - Madhab

    var madhab: Madhab {

        get {
            draft.madhab
        }

        set {
            draft.madhab = newValue
        }
    }

    // MARK: - Prayer Posture

    var prayerPosture: PrayerPosture {

        get {
            draft.posture
        }

        set {
            draft.posture = newValue
        }
    }

    // MARK: - Reminder Interval

    var snoozeMinutes: Int {

        get {
            draft.minutes
        }

        set {

            guard Snooze.range.contains(newValue),

                  newValue.isMultiple(
                    of: Snooze.step
                  )

            else {
                return
            }

            draft.minutes = newValue
        }
    }

    // MARK: - Location Preference

    var cityChoice: String {

        draft.choice
    }

    var useAutoLocation: Bool {

        get {

            draft.choice == SettingsKeys.automatic
        }

        set {

            guard newValue != useAutoLocation else {
                return
            }

            if newValue {

                if !draft.choice.isEmpty {

                    previousManualCityID = draft.choice
                }

                draft.choice = SettingsKeys.automatic

            } else {

                let fallback = draft.locatedID.isEmpty
                    ? previousManualCityID
                    : draft.locatedID

                selectCity(fallback)
            }
        }
    }

    // MARK: - Selected City

    var selectedCityID: String {

        useAutoLocation
            ? draft.locatedID
            : draft.choice
    }

    var selectedCity: PrayerCity? {

        guard !selectedCityID.isEmpty else {
            return nil
        }

        return PrayerCity.availableCities.first {

            $0.id == selectedCityID
        }
    }

    var cityName: String {

        selectedCity?.nameAr ?? String(localized: "اختر مدينة")
    }

    var hasSelectedCity: Bool {

        selectedCity != nil
    }

    // MARK: - Manual City Selection

    func selectCity(_ id: String) {

        draft.choice = id

        previousManualCityID = id

        draft.locatedID = original.locatedID
    }

    // MARK: - Automatically Detected City

    func setDetectedCity(_ city: PrayerCity) {

        guard useAutoLocation else {
            return
        }

        draft.locatedID = city.id
    }

    // MARK: - Unsaved Changes

    var hasChanges: Bool {

        draft != original
    }

    var reminderChanged: Bool {

        draft.minutes != original.minutes
    }

    var locationChanged: Bool {

        draft.choice != original.choice ||
        draft.locatedID != original.locatedID
    }

    var calendarChanged: Bool {

        draft.calendarType != original.calendarType
    }

    // MARK: - Discard Changes

    func discardChanges() {

        draft = original

        previousManualCityID =
            original.choice == SettingsKeys.automatic
            ? ""
            : original.choice
    }

    // MARK: - Save Settings

    func save() {

        // Save calendar preference

        if calendarChanged {

            defaults.set(
                draft.calendarType.rawValue,
                forKey: SettingsKeys.calendarType
            )
        }

        // Save detected city

        if draft.locatedID != original.locatedID {

            defaults.set(
                draft.locatedID,
                forKey: SettingsKeys.lastLocatedCity
            )
        }

        // Save city selection

        if draft.choice != original.choice {

            defaults.set(
                draft.choice,
                forKey: SettingsKeys.cityChoice
            )
        }

        // Preserve existing madhab preference

        if draft.madhab != original.madhab {

            defaults.set(
                draft.madhab.rawValue,
                forKey: SettingsKeys.madhab
            )
        }

        // Save prayer posture

        if draft.posture != original.posture {

            defaults.set(
                draft.posture.rawValue,
                forKey: SettingsKeys.prayerPosture
            )
        }

        // Save reminder interval

        if reminderChanged {

            defaults.set(
                draft.minutes,
                forKey: SettingsKeys.snoozeMinutes
            )
        }

        // Update saved snapshot

        original = draft
    }
}
