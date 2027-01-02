import SwiftUI

/// Shown when a prayer time begins: pray now or remind me later.
struct PrayerAlarmView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    let prayer: Prayer

    var body: some View {
        VStack(spacing: 4) {
            // One VoiceOver element: "حان وقت، الفجر".
            VStack(spacing: 4) {
                Text("حان وقت")
                .speaks("حان وقت")
                    .font(.footnote)
                Text(prayer.arabicName)
                .speaks(prayer.arabicName)
                    .font(.title)
                    .foregroundStyle(Color.gold)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ChoiceButtons(
                primaryTitle: "بصلي",
                secondaryTitle: "ذكرني لاحقاً",
                onPrimary: { viewModel.tapStart(prayer) },
                onSecondary: { viewModel.remindLater(prayer) }
            )
        }
        .scrollsWhenTall()
        .readsOnAppear { ["time_\(prayer.voiceKey)", "will_pray", "remind_later"] }
    }
}
