import Foundation

// MARK: - Prayer Schedule

struct PrayerSchedule {

    let calendar: Calendar
    let start: Date
    let previousStart: Date

    let yesterday: [PrayerEntry]
    let today: [PrayerEntry]
    let tomorrow: [PrayerEntry]

    // MARK: - Initialization

    init(
        date: Date,
        zone: TimeZone,
        times: (Date) -> [Double]
    ) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone

        calendar = cal

        let day = cal.startOfDay(for: date)

        start = day

        previousStart = cal.date(
            byAdding: .day,
            value: -1,
            to: day
        )!

        let nextDay = cal.date(
            byAdding: .day,
            value: 1,
            to: day
        )!

        // MARK: - Generate Prayer Entries

        func entries(_ date: Date) -> [PrayerEntry] {

            let key = [Calendar.Component.year, .month, .day]
                .map { String(cal.component($0, from: date)) }
                .joined(separator: "-")

            return zip(Prayer.allCases, times(date))
                .compactMap { prayer, value in

                    guard (0..<1440).contains(value) else {
                        return nil
                    }

                    let m = Int(value)

                    guard let time = cal.date(
                        bySettingHour: m / 60,
                        minute: m % 60,
                        second: 0,
                        of: date
                    ) else {
                        return nil
                    }

                    return PrayerEntry(
                        id: "\(key).\(prayer.rawValue)",
                        prayer: prayer,
                        time: time
                    )
                }
        }

        // MARK: - Daily Schedules

        yesterday = entries(previousStart)
        today = entries(day)
        tomorrow = entries(nextDay)
    }
}
