import CoreLocation

enum LocationError: Error {
    case denied      // رفض الإذن
    case notFound    // ما قدرنا نحدد المكان
}

struct LocationService {
    // يطلب الإذن، ويجيب المدينة الحالية
    func currentCity() async throws -> City {
        for try await update in CLLocationUpdate.liveUpdates() {

            if update.authorizationDenied || update.authorizationDeniedGlobally {
                throw LocationError.denied
            }

            if let location = update.location {
                let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
                return City(
                    name: placemark?.locality ?? "موقعي الحالي",
                    country: placemark?.country ?? "",
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude
                )
            }
        }
        throw LocationError.notFound
    }
}
