import SwiftUI

/// Shown when a prayer time begins: pray now or remind me later.
struct PrayerAlarmView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    let prayer: Prayer

    var body: some View {
        VStack(spacing: 4) {
            Text("حان وقت")
                .font(.footnote)
            Text(prayer.arabicName)
                .font(.title)
                .foregroundStyle(Color.gold)

            ChoiceButtons(
                primaryTitle: "بصلي",
                secondaryTitle: "ذكرني لاحقاً",
                onPrimary: { viewModel.tapStart(prayer) },
                onSecondary: { viewModel.remindLater(prayer) }
            )
        }
    }
}
