import Foundation
import CoreLocation
import MapKit

// MARK: - City Resolver

@MainActor
final class CityResolver {

    // MARK: - Resolve Current City

    func resolveCity(
        from location: CLLocation
    ) async throws -> PrayerCity {

        let country: String?
        let name: String?

        // MARK: Modern MapKit Geocoding

        if #available(iOS 26.0, *) {

            guard let request = MKReverseGeocodingRequest(
                location: location
            ) else {

                throw CityResolverError.cityNotFound
            }

            request.preferredLocale = Locale(
                identifier: "ar_SA"
            )

            let items = try await request.mapItems

            let address = items.first?.addressRepresentations

            country = address?.region?.identifier

            name = address?.cityName

        } else {

            // MARK: Earlier iOS Versions

            (country, name) = try await legacyAddress(
                location
            )
        }

        // MARK: - Verify Country

        guard let country else {

            throw CityResolverError.cityNotFound
        }

        guard country == "SA" else {

            throw CityResolverError.unsupportedCountry
        }

        // MARK: - Verify City Name

        guard let name else {

            throw CityResolverError.cityNotFound
        }

        let key = PrayerCity.normalized(name)

        guard !key.isEmpty else {

            throw CityResolverError.cityNotFound
        }

        // MARK: - Match Saudi City Directory

        let matches = PrayerCity.results(
            for: name
        ).filter { place in

            PrayerCity.normalized(
                place.city.nameAr
            ) == key ||

            PrayerCity.normalized(
                place.city.nameEn
            ) == key
        }

        // Avoid automatically selecting
        // an incorrect or ambiguous city

        guard matches.count == 1,
              let match = matches.first else {

            throw CityResolverError.unsupportedCity
        }

        return match.city
    }

    // MARK: - Legacy Geocoding

    @available(iOS, deprecated: 26.0)
    private func legacyAddress(
        _ point: CLLocation
    ) async throws -> (String?, String?) {

        let geocoder = CLGeocoder()

        let places = try await geocoder
            .reverseGeocodeLocation(

                point,

                preferredLocale: Locale(
                    identifier: "ar_SA"
                )
            )

        return (
            places.first?.isoCountryCode,
            places.first?.locality
        )
    }
}

// MARK: - City Resolution Errors

enum CityResolverError: LocalizedError {

    case cityNotFound

    case unsupportedCountry

    case unsupportedCity

    var errorDescription: String? {

        switch self {

        case .cityNotFound:

            return String(localized: "تعذر تحديد مدينتك. اخترها يدوياً.")

        case .unsupportedCountry:

            return String(localized: "مواقيت الصلاة متاحة حالياً داخل المملكة العربية السعودية فقط.")

        case .unsupportedCity:

            return String(localized: "تعذر تحديد المدينة بدقة. اخترها من القائمة.")
        }
    }
}
