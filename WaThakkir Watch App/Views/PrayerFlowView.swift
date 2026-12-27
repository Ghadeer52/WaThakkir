import SwiftUI

/// Switches between screens based on the current flow step.
struct PrayerFlowView: View {
    let flow: PrayerFlowViewModel

    var body: some View {
        switch flow.step {
        case .main:
            PrayerListView(
                viewModel: flow.list,
                onSelectCurrent: flow.showAlarm,
                onSelectNext: flow.nextPrayerBegins,
                onAskDidIPray: flow.askDidIPray
            )
        case .alarm:
            PrayerAlarmView(flow: flow)
        case .session:
            SessionView(flow: flow)
        case .ask(let reason):
            AskPrayedView(flow: flow, reason: reason)
        case .saved:
            SavedView(flow: flow)
        case .reminderSet:
            ReminderSetView(flow: flow)
        case .didIPray:
            DidIPrayView(flow: flow)
        }
    }
}

#Preview {
    NavigationStack {
        PrayerFlowView(flow: PrayerFlowViewModel())
    }
    .environment(\.layoutDirection, .rightToLeft)
}
