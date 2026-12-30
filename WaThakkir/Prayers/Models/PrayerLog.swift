import Foundation

// MARK: - Prayer Log

struct PrayerLog {

    private let key = "WaThakkir.sample.confirmations.v1"
    private let defaults: UserDefaults?
    private var ids: Set<String>

    // MARK: - Initialization

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        ids = Set(defaults?.stringArray(forKey: key) ?? [])
    }

    // MARK: - Check Prayer Status

    func contains(_ entry: PrayerEntry) -> Bool {
        ids.contains(entry.id)
    }

    // MARK: - Confirm Prayer

    mutating func confirm(_ entry: PrayerEntry, at now: Date) {

        guard entry.time <= now else { return }

        ids.insert(entry.id)

        defaults?.set(Array(ids), forKey: key)
    }

    // MARK: - Remove Confirmation

    mutating func remove(_ entry: PrayerEntry) {

        ids.remove(entry.id)

        defaults?.set(Array(ids), forKey: key)
    }
}
