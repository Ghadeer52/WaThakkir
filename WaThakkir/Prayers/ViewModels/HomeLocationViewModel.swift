import Foundation
import Observation
import CoreLocation
import Combine
import UIKit

// MARK: - Home Location View Model

@MainActor
@Observable
final class HomeLocationViewModel {

    // MARK: - Interface State

    var showPrompt = false
    var showCities = false

    private(set) var isLocating = false
    private(set) var errorMessage: String?

    // MARK: - Services

    @ObservationIgnored
    private let location = LocationService()

    @ObservationIgnored
    private let resolver = CityResolver()

    @ObservationIgnored
    private let defaults = UserDefaults.standard

    @ObservationIgnored
    private var locationTask: Task<Void, Never>?

    // MARK: - Location Permissions

    var accessDenied: Bool {

        location.authorizationStatus == .denied
            || location.authorizationStatus == .restricted
    }

    // MARK: - Saved City

    var savedCityID: String {

        let choice = defaults.string(
            forKey: SettingsKeys.cityChoice
        ) ?? ""

        if choice == SettingsKeys.automatic {

            return defaults.string(
                forKey: SettingsKeys.lastLocatedCity
            ) ?? ""
        }

        return choice
    }

    var hasSavedCity: Bool {
        !savedCityID.isEmpty
    }

    // MARK: - After Onboarding

    func onboardingFinished() {

        guard !hasSavedCity else { return }

        errorMessage = nil
        showPrompt = true
    }

    // MARK: - Show Location Options

    func presentLocationOptions() {

        guard !isLocating else { return }

        errorMessage = nil
        showPrompt = true
    }

    // MARK: - Choose Later

    func postpone() {

        showPrompt = false
        errorMessage = nil
    }

    // MARK: - Open City Picker

    func openCityPicker() {

        guard !isLocating else { return }

        errorMessage = nil
        showPrompt = false
        showCities = true
    }

    // MARK: - Save Manually Selected City

    func selectCity(_ city: PrayerCity) {

        locationTask?.cancel()

        isLocating = false
        errorMessage = nil

        defaults.set(
            city.id,
            forKey: SettingsKeys.cityChoice
        )

        showCities = false
        showPrompt = false
    }

    // MARK: - Request Location Once

    func useCurrentLocation() {

        guard !isLocating else { return }

        showPrompt = false
        errorMessage = nil

        if accessDenied {

            openSettings()
            return
        }

        isLocating = true

        locationTask?.cancel()

        locationTask = Task { [weak self] in

            guard let self else { return }

            defer {
                self.isLocating = false
            }

            self.location.requestLocation()

            if self.location.isLoading {

                for await loading in self.location.$isLoading.values {

                    guard !Task.isCancelled else {
                        return
                    }

                    if !loading {
                        break
                    }
                }
            }

            guard !Task.isCancelled else { return }

            guard let point = self.location.location,
                  self.location.errorMessage == nil
            else {

                self.errorMessage =
                    self.location.errorMessage
                    ?? String(localized: "تعذر تحديد موقعك، يمكنك اختيار مدينتك يدوياً.")

                self.showPrompt = true

                return
            }

            do {

                let city = try await self.resolver
                    .resolveCity(from: point)

                guard !Task.isCancelled else { return }

                self.saveDetectedCity(city)

            } catch {

                guard !Task.isCancelled else { return }

                self.errorMessage =
                    (error as? CityResolverError)?
                        .errorDescription
                    ?? String(localized: "تعذر تحديد مدينتك، يمكنك اختيارها يدوياً.")

                self.showPrompt = true
            }
        }
    }

    // MARK: - Save Automatically Detected City

    private func saveDetectedCity(_ city: PrayerCity) {

        defaults.set(
            city.id,
            forKey: SettingsKeys.lastLocatedCity
        )

        defaults.set(
            SettingsKeys.automatic,
            forKey: SettingsKeys.cityChoice
        )

        errorMessage = nil
        showPrompt = false
        showCities = false
    }

    // MARK: - Retrieve Saved City Without GPS

    func savedCity() -> PrayerCity? {

        let id = savedCityID

        guard !id.isEmpty else { return nil }

        return PrayerCity.availableCities.first {
            $0.id == id
        }
    }

    // MARK: - Open iPhone Settings

    func openSettings() {

        guard let url = URL(
            string: UIApplication.openSettingsURLString
        ) else {
            return
        }

        UIApplication.shared.open(url)
    }
}
