import SwiftUI

@main
struct WaThakkirApp: App {
    init() {
        // Starts sending prayer times and settings to the watch.
        PhoneSync.shared.start()
        AppNotifications.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
