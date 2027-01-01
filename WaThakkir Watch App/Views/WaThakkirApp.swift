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
    private static let testWithoutPhone = false
 
    /// true (only with `testWithoutPhone`): no prayer starts by itself, so nothing
    /// interrupts while you test the model from the Test menu. false: the first fake
    /// prayer starts one minute after launch, then the next ones, to try the whole flow.
    private static let quietTest = true
 
    @State private var viewModel: PrayerViewModel
    private let sync: WatchSync?
    private let notificationActions = NotificationActions()
 
    init() {
        PrayerNotifications.register()
 
        let viewModel: PrayerViewModel
        if Self.testWithoutPhone {
            let mock = MockStore(fastTest: true)
            // A week away: every prayer stays "upcoming" and nothing rings.
            if Self.quietTest { mock.restart(firstPrayerIn: 7 * 24 * 60 * 60) }
            viewModel = PrayerViewModel(store: mock)
            sync = nil
        } else {
            let container = try! WatchPrayerStore.makeContainer()
            let store = WatchPrayerStore(container: container)
            viewModel = PrayerViewModel(store: store)
 
            let sync = WatchSync(store: store)
            sync.onPrayerFromPhone = { prayer, status in viewModel.changedOnPhone(prayer, to: status) }
            sync.onSettingsChanged = { viewModel.reloadDay() }
            viewModel.onHandled = { [weak sync] prayer in sync?.sendHandled(prayer) }    // 🐝
            viewModel.onAdhanStarted = { [weak sync] prayer in sync?.stopAdhanOnPhone(prayer) }
            sync.activate()
            self.sync = sync
            notificationActions.settle = { [weak sync] in await sync?.settle() }
        }

        notificationActions.shouldShow = { viewModel.shouldShowReminder($0) }
 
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
                    viewModel.requestMotionPermission()
                    while !Task.isCancelled {
                        viewModel.tick()
                        try? await Task.sleep(for: .seconds(10))
                    }
                }
        }
        .backgroundTask(.appRefresh(PrayerViewModel.refreshID)) { _ in
            await MainActor.run { viewModel.tick() }
        }
        // A ✓ from the iPhone while the app is closed. Without this, watchOS suspends the app
        // before the ✓ is read, and the watch keeps reminding him.
        .backgroundTask(.watchConnectivity) {
            await settleSync()
        }
    }

    private func settleSync() async {
        await sync?.settle()
    }
}
 
