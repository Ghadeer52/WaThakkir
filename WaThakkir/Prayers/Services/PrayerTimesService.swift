import Foundation

// MARK: - Prayer Times Service

struct PrayerTimesService {

    private let baseURL =
        "https://umqserv.kacst.gov.sa/api/v1/Prayer/GetPrayerByYear"

    // MARK: - Fetch Annual Prayer Times

    func fetchPrayerTimes(
        latitude: Double,
        longitude: Double,
        year: Int
    ) async throws -> [PrayerAPIResponse] {

        guard var components = URLComponents(string: baseURL) else {
            throw PrayerServiceError.invalidURL
        }

        components.queryItems = [
            URLQueryItem(name: "lang", value: "en"),
            URLQueryItem(name: "format", value: "24"),
            URLQueryItem(name: "yg", value: String(year)),
            URLQueryItem(name: "lat", value: String(latitude)),
            URLQueryItem(name: "lon", value: String(longitude)),
            URLQueryItem(name: "zone", value: "3")
        ]

        guard let url = components.url else {
            throw PrayerServiceError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(
            for: request
        )

        guard let httpResponse = response as? HTTPURLResponse else {
            throw PrayerServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw PrayerServiceError.serverError(
                httpResponse.statusCode
            )
        }

        let prayers = try JSONDecoder().decode(
            [PrayerAPIResponse].self,
            from: data
        )

        guard !prayers.isEmpty else {
            throw PrayerServiceError.emptyData
        }

        return prayers
    }
}

// MARK: - Service Errors

enum PrayerServiceError: LocalizedError {

    case invalidURL
    case invalidResponse
    case serverError(Int)
    case emptyData

    var errorDescription: String? {

        switch self {

        case .invalidURL:
            return String(localized: "تعذر إنشاء رابط مواقيت الصلاة")

        case .invalidResponse:
            return String(localized: "تعذر قراءة استجابة الخادم")

        case .serverError(let code):
            return String(localized: "حدث خطأ في الخادم (\(code))")

        case .emptyData:
            return String(localized: "مواقيت الصلاة غير متوفرة حالياً")
        }
    }
}
