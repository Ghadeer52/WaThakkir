//
//  WaThakkirApp.swift
//  WaThakkir
//
//  Created by Ghadeer on 20/12/2026.
//

import SwiftUI

@main
struct WaThakkirApp: App {
    init() {
        // Starts sending prayer times and settings to the watch.
        PhoneSync.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
