import Foundation

// MARK: - Prayer Schedule Service

@MainActor
final class PrayerScheduleService {

    private typealias Schedule = PrayerTimesCache.CachedSchedule

    private let cache = PrayerTimesCache()
    private let api = PrayerTimesService()

    // MARK: - Shared Memory Storage

    private static var saved: [String: Schedule] = [:]

    private static var requests:
        [String: Task<Schedule, Error>] = [:]

    private static var failures: [String: Date] = [:]

    // MARK: - Saudi Calendar

    private var calendar: Calendar {

        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone =
            TimeZone(identifier: "Asia/Riyadh")
            ?? TimeZone(secondsFromGMT: 10800)!

        return calendar
    }

    // MARK: - Get Prayer Times

    func prayerTimes(
        for date: Date,
        city: PrayerCity,
        waitForRefresh: Bool = false
    ) async throws -> PrayerAPIResponse {

        let parts = calendar.dateComponents(
            [.year, .month, .day],
            from: date
        )

        guard let year = parts.year,
              let month = parts.month,
              let day = parts.day
        else {
            throw PrayerScheduleError.invalidDate
        }

        let key = "\(city.id)_\(year)"

        let local = stored(
            city.id,
            year,
            key
        )

        let schedule: Schedule

        // MARK: Use Saved Schedule First

        if let local {

            schedule = local

            // Refresh silently when needed

            if cache.needsRefresh(local),
               canRetry(key) {

                let task = download(
                    city,
                    year,
                    key
                )

                if waitForRefresh,
                   let fresh = try? await task.value {

                    return try lookup(
                        fresh,
                        year,
                        month,
                        day
                    )
                }
            }

        } else {

            // First download for this city and year

            schedule = try await download(
                city,
                year,
                key
            ).value
        }

        return try lookup(
            schedule,
            year,
            month,
            day
        )
    }

    // MARK: - Find Exact Date

    private func lookup(
        _ schedule: Schedule,
        _ year: Int,
        _ month: Int,
        _ day: Int
    ) throws -> PrayerAPIResponse {

        guard let result = schedule.prayers.first(
            where: {

                let date = $0.gregorianDate

                return date.year == year &&
                    date.month == month &&
                    date.day == day
            }
        ) else {

            throw PrayerScheduleError.dateUnavailable
        }

        return result
    }

    // MARK: - Read Saved Schedule

    private func stored(
        _ id: String,
        _ year: Int,
        _ key: String
    ) -> Schedule? {

        // Check memory first

        if let local = Self.saved[key] {

            return local
        }

        // Read local file only when necessary

        guard let local = try? cache.load(
            cityID: id,
            year: year
        ),
        valid(local.prayers, year)
        else {

            return nil
        }

        Self.saved[key] = local

        return local
    }

    // MARK: - Prevent Repeated Failed Requests

    private func canRetry(
        _ key: String
    ) -> Bool {

        guard let last = Self.failures[key] else {

            return true
        }

        return Date.now.timeIntervalSince(last) >= 900
    }

    // MARK: - Download Annual Schedule

    private func download(
        _ city: PrayerCity,
        _ year: Int,
        _ key: String
    ) -> Task<Schedule, Error> {

        // Reuse an existing download

        if let task = Self.requests[key] {

            return task
        }

        let task = Task<Schedule, Error> { @MainActor in

            defer {

                Self.requests[key] = nil
            }

            do {

                let rows = try await self.api.fetchPrayerTimes(
                    latitude: city.latitude,
                    longitude: city.longitude,
                    year: year
                )

                // Validate before replacing saved data

                guard self.valid(rows, year) else {

                    throw PrayerScheduleError.invalidSchedule
                }

                let fresh = Schedule(
                    savedAt: .now,
                    prayers: rows
                )

                Self.saved[key] = fresh
                Self.failures[key] = nil

                // Save for future launches

                do {

                    try self.cache.save(
                        rows,
                        cityID: city.id,
                        year: year
                    )

                } catch {

                    #if DEBUG

                    print(
                        "Prayer cache save failed:",
                        error
                    )

                    #endif
                }

                return fresh

            } catch {

                Self.failures[key] = .now

                throw error
            }
        }

        Self.requests[key] = task

        return task
    }

    // MARK: - Prepare Next Year's Schedule

    func prepareNextYearIfNeeded(
        city: PrayerCity,
        date: Date = .now
    ) async {

        guard calendar.component(
            .month,
            from: date
        ) == 12 else {

            return
        }

        let year = calendar.component(
            .year,
            from: date
        ) + 1

        guard canRetry("\(city.id)_\(year)"),

              let january = calendar.date(
                from: DateComponents(
                    year: year,
                    month: 1,
                    day: 1
                )
              )
        else {

            return
        }

        _ = try? await prayerTimes(
            for: january,
            city: city
        )
    }

    // MARK: - Validate Annual Schedule

    private func valid(
        _ rows: [PrayerAPIResponse],
        _ year: Int
    ) -> Bool {

        let leap =
            year % 400 == 0 ||
            (year % 4 == 0 && year % 100 != 0)

        let lengths = [
            31,
            leap ? 29 : 28,
            31,
            30,
            31,
            30,
            31,
            31,
            30,
            31,
            30,
            31
        ]

        guard rows.count == lengths.reduce(0, +) else {

            return false
        }

        var seen = Set<Int>()

        for row in rows {

            let date = row.gregorianDate

            // Validate Gregorian date

            guard date.year == year,

                  (1...12).contains(date.month),

                  (1...lengths[date.month - 1])
                    .contains(date.day),

                  seen.insert(
                    date.month * 100 + date.day
                  ).inserted

            else {

                return false
            }

            // Validate prayer times

            let times = row.prayerTimes

            let values = [
                times.fajr,
                times.sunrise,
                times.dhuhr,
                times.asr,
                times.maghrib,
                times.isha
            ]

            var previous = -1.0

            for time in values {

                guard let value = Self.minutes(
                    from: time
                ),
                value > previous
                else {

                    return false
                }

                previous = value
            }
        }

        return true
    }

    // MARK: - Convert API Time to Minutes

    static func minutes(
        from time: String
    ) -> Double? {

        let parts = time.split(
            separator: ":",
            omittingEmptySubsequences: false
        )

        guard parts.count == 2,

              parts[0].count == 2,
              parts[1].count == 2,

              parts[0].allSatisfy({
                  $0.isNumber
              }),

              parts[1].allSatisfy({
                  $0.isNumber
              }),

              let hour = Int(parts[0]),
              let minute = Int(parts[1]),

              (0...23).contains(hour),
              (0...59).contains(minute)

        else {

            return nil
        }

        return Double(hour * 60 + minute)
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

            return String(localized: "تعذر تحديد التاريخ")

        case .dateUnavailable:

            return String(localized: "مواقيت الصلاة غير متوفرة لهذا التاريخ")

        case .invalidSchedule:

            return String(localized: "تعذر التحقق من صحة مواقيت الصلاة")
        }
    }
}
