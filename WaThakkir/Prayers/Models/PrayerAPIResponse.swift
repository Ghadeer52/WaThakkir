import Foundation

// MARK: - Daily Prayer Response

struct PrayerAPIResponse: Codable {

    let date: String
    let gregorianDate: APIGregorianDate
    let hijriDate: APIHijriDate
    let prayerTimes: APIPrayerTimes
}

// MARK: - Gregorian Date

struct APIGregorianDate: Codable {

    let year: Int
    let month: Int
    let day: Int
    let dayWeek: Int
}

// MARK: - Hijri Date

struct APIHijriDate: Codable {

    let year: Int
    let month: Int
    let day: Int
    let nameAr: String
}

// MARK: - Prayer Times

struct APIPrayerTimes: Codable {

    let fajr: String
    let sunrise: String
    let dhuhr: String
    let asr: String
    let maghrib: String
    let isha: String
}
