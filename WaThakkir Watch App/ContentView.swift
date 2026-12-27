//
//  ContentView.swift
//  WaThakkir Watch App
//
//  Created by Ghadeer on 20/12/2026.
//

import SwiftUI

/// Root view of the watch app. Shows setup or the prayer flow,
/// and forces a right-to-left layout for Arabic.
struct ContentView: View {
    @State private var viewModel = AppViewModel()
    @State private var flow = PrayerFlowViewModel()

    var body: some View {
        NavigationStack {
            if viewModel.isSetUp {
                PrayerFlowView(flow: flow)
            } else {
                SetupView()
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

#Preview {
    ContentView()
}
