import Foundation
import CoreLocation
import Combine

// MARK: - Location Service

@MainActor
final class LocationService: NSObject, ObservableObject {

    private let manager = CLLocationManager()

    // MARK: - Published Properties

    @Published private(set) var location: CLLocation?

    @Published private(set) var authorizationStatus:
        CLAuthorizationStatus = .notDetermined

    @Published private(set) var isLoading = false

    @Published private(set) var errorMessage: String?

    private var pendingRequest = false

    // MARK: - Initialization

    override init() {
        super.init()

        manager.delegate = self

        manager.desiredAccuracy =
            kCLLocationAccuracyKilometer

        authorizationStatus = manager.authorizationStatus
    }

    // MARK: - Request Location

    func requestLocation() {

        guard !isLoading else { return }

        errorMessage = nil
        pendingRequest = true
        isLoading = true

        switch manager.authorizationStatus {

        case .notDetermined:
            manager.requestWhenInUseAuthorization()

        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()

        case .denied, .restricted:
            handleDeniedAccess()

        @unknown default:
            handleUnavailableLocation()
        }
    }

    // MARK: - Permission Denied

    private func handleDeniedAccess() {

        pendingRequest = false
        isLoading = false
        location = nil

        errorMessage =
            String(localized: "تعذر الوصول إلى موقعك، يمكنك اختيار المدينة يدوياً")
    }

    // MARK: - Location Unavailable

    private func handleUnavailableLocation() {

        pendingRequest = false
        isLoading = false
        location = nil

        errorMessage =
            String(localized: "تعذر تحديد موقعك الحالي، يرجى المحاولة مرة أخرى")
    }
}

// MARK: - Location Manager Delegate

extension LocationService: @preconcurrency CLLocationManagerDelegate {

    func locationManagerDidChangeAuthorization(
        _ manager: CLLocationManager
    ) {

        authorizationStatus = manager.authorizationStatus

        switch authorizationStatus {

        case .authorizedWhenInUse, .authorizedAlways:

            if pendingRequest {
                manager.requestLocation()
            }

        case .denied, .restricted:
            handleDeniedAccess()

        case .notDetermined:
            break

        @unknown default:
            handleUnavailableLocation()
        }
    }

    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {

        guard pendingRequest else { return }

        guard let latestLocation = locations.last,
              latestLocation.horizontalAccuracy >= 0,
              abs(latestLocation.timestamp.timeIntervalSinceNow) < 300
        else {
            handleUnavailableLocation()
            return
        }

        location = latestLocation

        pendingRequest = false
        isLoading = false
        errorMessage = nil
    }

    func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {

        guard pendingRequest else { return }

        handleUnavailableLocation()
    }
}
