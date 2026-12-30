import Foundation
import CoreLocation

// MARK: - Prayer City

struct PrayerCity: Codable, Identifiable, Hashable {

    let id: String
    let nameAr: String
    let nameEn: String
    let latitude: Double
    let longitude: Double

    // MARK: - Coordinates

    var coordinate: CLLocationCoordinate2D {

        CLLocationCoordinate2D(
            latitude: latitude,
            longitude: longitude
        )
    }

    // MARK: - Location

    var location: CLLocation {

        CLLocation(
            latitude: latitude,
            longitude: longitude
        )
    }

    // MARK: - Original City Coordinates

    static let riyadh = PrayerCity(
        id: "sa-riyadh",
        nameAr: "الرياض",
        nameEn: "Riyadh",
        latitude: 24.67,
        longitude: 46.69
    )

    static let jeddah = PrayerCity(
        id: "sa-jeddah",
        nameAr: "جدة",
        nameEn: "Jeddah",
        latitude: 21.50,
        longitude: 39.17
    )

    static let makkah = PrayerCity(
        id: "sa-makkah",
        nameAr: "مكة المكرمة",
        nameEn: "Makkah",
        latitude: 21.426666,
        longitude: 39.831666
    )

    static let madinah = PrayerCity(
        id: "sa-madinah",
        nameAr: "المدينة المنورة",
        nameEn: "Madinah",
        latitude: 24.54,
        longitude: 39.63
    )

    static let dammam = PrayerCity(
        id: "sa-dammam",
        nameAr: "الدمام",
        nameEn: "Dammam",
        latitude: 26.44,
        longitude: 50.10
    )

    // MARK: - Saudi City JSON Structure

    private struct Row: Decodable {

        let city_id: Int
        let region_id: Int
        let name_ar: String
        let name_en: String
        let center: [Double]
    }

    // MARK: - City Selection Information

    struct Place: Identifiable {

        let city: PrayerCity
        let region: String
        let searchKey: String
        let detail: String

        var id: String {
            city.id
        }
    }

    // MARK: - Search Normalization

    static func normalized(_ text: String) -> String {

        text.lowercased()

            .replacingOccurrences(
                of: "[أإآٱ]",
                with: "ا",
                options: .regularExpression
            )

            .replacingOccurrences(
                of: "ة",
                with: "ه"
            )

            .replacingOccurrences(
                of: "ى",
                with: "ي"
            )

            .filter {
                ($0.isLetter || $0.isNumber) && $0 != "ـ"
            }
    }

    // MARK: - Load Saudi Cities

    static let places: [Place] = {

        guard let url = Bundle.main.url(
            forResource: "SaudiCities",
            withExtension: "json"
        ),

        let data = try? Data(contentsOf: url),

        let rows = try? JSONDecoder().decode(
            [Row].self,
            from: data
        )

        else {

            return []
        }

        // MARK: Saudi Regions

        let regions = [

            "",

            "منطقة الرياض",

            "منطقة مكة المكرمة",

            "منطقة المدينة المنورة",

            "منطقة القصيم",

            "المنطقة الشرقية",

            "منطقة عسير",

            "منطقة تبوك",

            "منطقة حائل",

            "منطقة الحدود الشمالية",

            "منطقة جازان",

            "منطقة نجران",

            "منطقة الباحة",

            "منطقة الجوف"
        ]

        // Preserve previously used coordinates
        // and existing saved city identifiers

        let original: [Int: PrayerCity] = [

            3: .riyadh,

            6: .makkah,

            13: .dammam,

            14: .madinah,

            18: .jeddah
        ]

        // Identify repeated city names

        let groups = Dictionary(grouping: rows) {

            "\($0.region_id):\($0.name_ar)"
        }

        let locale = Locale(identifier: "ar_SA")

        return rows.compactMap { row -> Place? in

            guard (1...13).contains(row.region_id),
                  row.center.count == 2 else {

                return nil
            }

            let city = original[row.city_id] ?? PrayerCity(

                id: "sa-locality-\(row.city_id)",

                nameAr: row.name_ar,

                nameEn: row.name_en,

                latitude: row.center[0],

                longitude: row.center[1]
            )

            let region = regions[row.region_id]

            let repeated = (

                groups[
                    "\(row.region_id):\(row.name_ar)"
                ]?.count ?? 0

            ) > 1

            let coordinates = String(

                format: "%.4f, %.4f",

                city.latitude,

                city.longitude
            )

            let key = [

                city.nameAr,

                city.nameEn,

                region

            ]
            .map { normalized($0) }
            .joined(separator: "|")

            return Place(

                city: city,

                region: region,

                searchKey: key,

                detail: repeated
                    ? "\(region) • \(coordinates)"
                    : region
            )

        }.sorted {

            $0.city.nameAr.compare(
                $1.city.nameAr,
                locale: locale
            ) == .orderedAscending
        }

    }()

    // MARK: - Search Cities

    static func results(
        for text: String
    ) -> [Place] {

        let query = normalized(text)

        guard !query.isEmpty else {

            return places
        }

        var exact = [Place]()

        var partial = [Place]()

        var areas = [Place]()

        for item in places
        where item.searchKey.contains(query) {

            let fields = item.searchKey.components(
                separatedBy: "|"
            )

            if fields[0] == query ||
                fields[1] == query {

                exact.append(item)

            } else if fields[0].contains(query) ||
                        fields[1].contains(query) {

                partial.append(item)

            } else {

                areas.append(item)
            }
        }

        return exact + partial + areas
    }

    // MARK: - Available Cities

    static let availableCities: [PrayerCity] = {

        guard let url = Bundle.main.url(
            forResource: "SaudiCities",
            withExtension: "json"
        ),

        let data = try? Data(contentsOf: url),

        let rows = try? JSONDecoder().decode(
            [Row].self,
            from: data
        )

        else {

            return []
        }

        // Preserve existing saved city identifiers

        let original: [Int: PrayerCity] = [

            3: .riyadh,
            6: .makkah,
            13: .dammam,
            14: .madinah,
            18: .jeddah
        ]

        return rows.compactMap { row in

            guard (1...13).contains(row.region_id),
                  row.center.count == 2
            else {

                return nil
            }

            return original[row.city_id] ?? PrayerCity(

                id: "sa-locality-\(row.city_id)",

                nameAr: row.name_ar,

                nameEn: row.name_en,

                latitude: row.center[0],

                longitude: row.center[1]
            )
        }

    }()}

// MARK: - Location Selection Method

enum LocationSelectionMode: String, Codable {

    case automatic
    case manual
}
