import SwiftUI
import Combine
import UIKit
import CoreLocation

// MARK: - Content View

@MainActor
struct ContentView: View {

    @Environment(\.scenePhase)
    private var phase

    @State private var model: PrayerViewModel

    @StateObject private var location = LocationService()

    // MARK: - Location Preferences

    @AppStorage("WaThakkir.cityChoice")
    private var choice = ""

    @AppStorage("WaThakkir.cityPromptSeen")
    private var seen = false

    // MARK: - Temporary Location Interface

    @State private var prompt = false
    @State private var showCities = false
    @State private var locating = false
    @State private var cityError: String?

    @State private var revision = 0
    @State private var wasInBackground = false

    private let onSettings: (() -> Void)?

    private let automatic = "automatic"

    // MARK: - Initialization

    init(
        preview: (Int, Int)? = nil,
        onSettings: (() -> Void)? = nil
    ) {

        self.onSettings = onSettings

        // Sample times for demo mode only

        let minutes = SkyViewModel.sample.times.map(\.minute)

        let vm = PrayerViewModel { _ in

            minutes
        }

        #if DEBUG

        if let preview {

            vm.simulate(
                preview.0,
                preview.1
            )
        }

        #endif

        _model = State(initialValue: vm)
    }

    // MARK: - Main Screen

    var body: some View {
        ZStack(alignment: .topTrailing) {
            SkyBackground(palette: .isha)
            SettingsButton().padding()
        }
        
    }
}


#Preview {
    ContentView()
}
