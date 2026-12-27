import SwiftUI

/// Shown when a prayer time begins: pray now or remind me later.
struct PrayerAlarmView: View {
    let flow: PrayerFlowViewModel

    var body: some View {
        VStack(spacing: 4) {
            Text("حان وقت")
                .font(.footnote)
            Text(flow.prayerName)
                .font(.title)
                .foregroundStyle(Color.gold)

            ChoiceButtons(
                primaryTitle: "بصلي",
                secondaryTitle: "ذكرني لاحقاً",
                onPrimary: flow.startSession,
                onSecondary: flow.remindLater
            )
        }
    }
}
