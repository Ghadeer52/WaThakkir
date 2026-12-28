import Foundation

// MARK: - Prayer Times Cache

struct PrayerTimesCache {

    // MARK: - Cached Data

    struct CachedSchedule: Codable {

        let savedAt: Date
        let prayers: [PrayerAPIResponse]
    }

    // MARK: - File Location

    private func fileURL(
        cityID: String,
        year: Int
    ) throws -> URL {

        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let folder = directory.appendingPathComponent(
            "PrayerSchedules",
            isDirectory: true
        )

        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )

        let safeID = Data(cityID.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")

        return folder.appendingPathComponent(
            "\(safeID)_\(year).json"
        )
    }

    // MARK: - Save Prayer Times

    func save(
        _ prayers: [PrayerAPIResponse],
        cityID: String,
        year: Int
    ) throws {

        guard !prayers.isEmpty else {
            throw PrayerServiceError.emptyData
        }

        let schedule = CachedSchedule(
            savedAt: Date(),
            prayers: prayers
        )

        let data = try JSONEncoder().encode(schedule)

        let url = try fileURL(
            cityID: cityID,
            year: year
        )

        try data.write(to: url, options: .atomic)
    }

    // MARK: - Load Prayer Times

    func load(
        cityID: String,
        year: Int
    ) throws -> CachedSchedule? {

        let url = try fileURL(
            cityID: cityID,
            year: year
        )

        guard FileManager.default.fileExists(
            atPath: url.path
        ) else {
            return nil
        }

        let data = try Data(contentsOf: url)

        return try JSONDecoder().decode(
            CachedSchedule.self,
            from: data
        )
    }

    // MARK: - Refresh Check

    func needsRefresh(
        _ schedule: CachedSchedule
    ) -> Bool {

        let sevenDays: TimeInterval = 7 * 24 * 60 * 60

        return Date().timeIntervalSince(
            schedule.savedAt
        ) >= sevenDays
    }
}
