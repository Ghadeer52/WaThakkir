//
//  WaThakkirApp.swift
//  WaThakkir Watch App
//
//  Starts everything and connects the parts.
//

import SwiftUI

@main
struct WaThakkir_Watch_AppApp: App {

    /// true: fake times with no iPhone, to try the flow. false: the real app.
    private static let testWithoutPhone = true

    @State private var viewModel: PrayerViewModel
    private let sync: WatchSync?
    private let notificationActions = NotificationActions()

    init() {
        PrayerNotifications.register()

        let viewModel: PrayerViewModel
        if Self.testWithoutPhone {
            viewModel = PrayerViewModel(store: MockStore(fastTest: true))
            sync = nil
        } else {
            let container = try! WatchPrayerStore.makeContainer()
            let store = WatchPrayerStore(container: container)
            viewModel = PrayerViewModel(store: store)

            let sync = WatchSync(store: store)
            sync.onPrayerFromPhone = { prayer, at in viewModel.savedOnPhone(prayer, at: at) }
            sync.onSettingsChanged = { viewModel.reloadDay() }
            sync.activate()
            self.sync = sync
        }

        notificationActions.onAction = { action, prayer in
            viewModel.handleNotification(action, prayer: prayer)
        }
        _viewModel = State(initialValue: viewModel)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(viewModel)
                .task {
                    await PrayerNotifications.requestPermission()
                    while !Task.isCancelled {
                        viewModel.tick()
                        try? await Task.sleep(for: .seconds(10))
                    }
                }
        }
        .backgroundTask(.appRefresh(PrayerViewModel.refreshID)) { _ in
            await MainActor.run { viewModel.tick() }
        }
    }
}
