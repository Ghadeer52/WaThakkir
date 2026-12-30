//
//  ContentView.swift
//  WaThakkir Watch App
//
//  Root view: shows the screen the logic asks for (`viewModel.screen`),
//  with a right-to-left layout for Arabic.
//

import SwiftUI

struct ContentView: View {
    @Environment(PrayerViewModel.self) private var viewModel

    var body: some View {
        NavigationStack {
            screen
        }
        .environment(\.layoutDirection, .rightToLeft)
        // Arabic digits and plurals, whatever the watch's region is.
        .environment(\.locale, Locale(identifier: "ar_SA"))
    }

    @ViewBuilder
    private var screen: some View {
        switch viewModel.screen {
        case .setupOnPhone:
            SetupView()

        case .prayerTime(let prayer):
            PrayerAlarmView(prayer: prayer)

        case .reminderSet(let prayer, let minutes):
            ReminderSetView(prayer: prayer, minutes: minutes)

        case .inSession(let prayer):
            SessionView(prayer: prayer)

        case .confirmDetected(let prayer, _):
            AskPrayedView(prayer: prayer, question: .detected)

        case .confirm(let prayer, let reason):
            AskPrayedView(prayer: prayer, question: .reason(reason))

        case .sessionFinished(let prayer):
            SavedView(prayer: prayer)

        case .prayed, .next, .today:
            PrayerListView()
        }
    }
}
