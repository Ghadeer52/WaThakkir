import Foundation

// MARK: - Prayer Schedule Service

@MainActor
final class PrayerScheduleService {

    private let api = PrayerTimesService()
    private let cache = PrayerTimesCache()

    // MARK: - Saudi Calendar

    private var calendar: Calendar {

        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone =
            TimeZone(identifier: "Asia/Riyadh")
            ?? TimeZone(secondsFromGMT: 10800)!

        return calendar
    }

    // MARK: - Memory Storage

    private var schedules:
        [String: PrayerTimesCache.CachedSchedule] = [:]

    private var lastFailedAttempt: [String: Date] = [:]

    private var activeRequests:
        [String: Task<PrayerTimesCache.CachedSchedule, Error>] = [:]

    private let retryInterval: TimeInterval = 15 * 60

    // MARK: - Get Prayer Times for a Specific Date

    func prayerTimes(
        for date: Date,
        city: PrayerCity
    ) async throws -> PrayerAPIResponse {

        let components = calendar.dateComponents(
            [.year, .month, .day],
            from: date
        )

        guard let year = components.year,
              let month = components.month,
              let day = components.day
        else {
            throw PrayerScheduleError.invalidDate
        }

        let schedule = try await annualSchedule(
            city: city,
            year: year
        )

        guard let result = schedule.prayers.first(
            where: {
                $0.gregorianDate.year == year &&
                $0.gregorianDate.month == month &&
                $0.gregorianDate.day == day
            }
        ) else {
            throw PrayerScheduleError.dateUnavailable
        }

        return result
    }

    // MARK: - Annual Schedule

    private func annualSchedule(
        city: PrayerCity,
        year: Int
    ) async throws -> PrayerTimesCache.CachedSchedule {

        let key = "\(city.id)_\(year)"

        var savedSchedule = schedules[key]

        // Read local storage if needed

        if savedSchedule == nil {

            if let stored = try? cache.load(
                cityID: city.id,
                year: year
            ),
               isValidSchedule(stored.prayers, year: year) {

                savedSchedule = stored
                schedules[key] = stored
            }
        }

        // Use current saved data

        if let savedSchedule,
           !cache.needsRefresh(savedSchedule) {

            return savedSchedule
        }

        // Avoid repeated failed refresh attempts

        if let savedSchedule,
           let lastAttempt = lastFailedAttempt[key],
           Date().timeIntervalSince(lastAttempt) < retryInterval {

            return savedSchedule
        }

        // Avoid duplicate network requests

        if let request = activeRequests[key] {

            do {
                return try await request.value
            } catch {

                if let savedSchedule {
                    return savedSchedule
                }

                throw error
            }
        }

        // Download updated schedule

        let request = Task<PrayerTimesCache.CachedSchedule, Error> {

            let prayers = try await self.api.fetchPrayerTimes(
                latitude: city.latitude,
                longitude: city.longitude,
                year: year
            )

            guard self.isValidSchedule(
                prayers,
                year: year
            ) else {
                throw PrayerScheduleError.invalidSchedule
            }

            let updatedSchedule =
                PrayerTimesCache.CachedSchedule(
                    savedAt: Date(),
                    prayers: prayers
                )

            // Keep valid data in memory even if saving fails

            do {
                try self.cache.save(
                    prayers,
                    cityID: city.id,
                    year: year
                )
            } catch {
                #if DEBUG
                print("Prayer cache save failed:", error)
                #endif
            }

            return updatedSchedule
        }

        activeRequests[key] = request

        defer {
            activeRequests[key] = nil
        }

        do {

            let updatedSchedule = try await request.value

            schedules[key] = updatedSchedule
            lastFailedAttempt[key] = nil

            return updatedSchedule

        } catch {

            lastFailedAttempt[key] = Date()

            // Preserve existing data if refresh fails

            if let savedSchedule {
                return savedSchedule
            }

            throw error
        }
    }

    // MARK: - Validate Annual Schedule

    private func isValidSchedule(
        _ prayers: [PrayerAPIResponse],
        year: Int
    ) -> Bool {

        guard let firstDay = calendar.date(
            from: DateComponents(
                year: year,
                month: 1,
                day: 1
            )
        ),
        let days = calendar.range(
            of: .day,
            in: .year,
            for: firstDay
        ),
        prayers.count == days.count
        else {
            return false
        }

        var recordedDates = Set<Int>()

        for prayer in prayers {

            let date = prayer.gregorianDate

            guard date.year == year,
                  (1...12).contains(date.month),
                  (1...31).contains(date.day)
            else {
                return false
            }

            guard let actualDate = calendar.date(
                from: DateComponents(
                    year: date.year,
                    month: date.month,
                    day: date.day
                )
            ),
            calendar.component(.year, from: actualDate) == year,
            calendar.component(.month, from: actualDate) == date.month,
            calendar.component(.day, from: actualDate) == date.day
            else {
                return false
            }

            let dateKey = date.month * 100 + date.day

            guard recordedDates.insert(dateKey).inserted else {
                return false
            }

            let times = prayer.prayerTimes

            let values = [
                times.fajr,
                times.sunrise,
                times.dhuhr,
                times.asr,
                times.maghrib,
                times.isha
            ]

            let minutes = values.compactMap {
                Self.minutes(from: $0)
            }

            guard minutes.count == values.count else {
                return false
            }

            for index in 1..<minutes.count {

                guard minutes[index] > minutes[index - 1] else {
                    return false
                }
            }
        }

        return true
    }

    // MARK: - Convert API Time to Minutes

    static func minutes(from time: String) -> Double? {

        let parts = time.split(
            separator: ":",
            omittingEmptySubsequences: false
        )

        guard parts.count == 2,
              parts[0].count == 2,
              parts[1].count == 2,
              parts[0].allSatisfy({ $0.isNumber }),
              parts[1].allSatisfy({ $0.isNumber }),
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute)
        else {
            return nil
        }

        return Double(hour * 60 + minute)
    }

    // MARK: - Prepare Next Year's Schedule

    func prepareNextYearIfNeeded(
        city: PrayerCity,
        date: Date = Date()
    ) async {

        let month = calendar.component(.month, from: date)

        guard month == 12 else { return }

        let nextYear = calendar.component(.year, from: date) + 1

        let key = "\(city.id)_\(nextYear)"

        if let lastAttempt = lastFailedAttempt[key],
           Date().timeIntervalSince(lastAttempt) < retryInterval {
            return
        }

        do {

            _ = try await annualSchedule(
                city: city,
                year: nextYear
            )

        } catch {

            #if DEBUG
            print("Next year's schedule unavailable:", error)
            #endif
        }
    }
}

// MARK: - Schedule Errors

enum PrayerScheduleError: LocalizedError {

    case invalidDate
    case dateUnavailable
    case invalidSchedule

    var errorDescription: String? {

        switch self {

        case .invalidDate:
            return "تعذر تحديد التاريخ"

        case .dateUnavailable:
            return "مواقيت الصلاة غير متوفرة لهذا التاريخ"

        case .invalidSchedule:
            return "تعذر التحقق من صحة مواقيت الصلاة"
        }
    }
}
