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

    // MARK: - Confirm From Watch

    mutating func confirm(id: String) {
        ids.insert(id)
        defaults?.set(Array(ids), forKey: key)
    }

    /// The watch sends "2026-01-05", the iPhone saves "2026-1-5.2" (see PrayerSchedule).
    static func id(day: String, prayer: Prayer) -> String? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return "\(parts[0])-\(parts[1])-\(parts[2]).\(prayer.rawValue)"
    }

    // MARK: - Remove Confirmation

    mutating func remove(_ entry: PrayerEntry) {

        ids.remove(entry.id)

        defaults?.set(Array(ids), forKey: key)
    }
}
