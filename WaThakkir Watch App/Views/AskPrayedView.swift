import SwiftUI

/// Asks the user to confirm whether they prayed.
struct AskPrayedView: View {
    let flow: PrayerFlowViewModel
    let reason: PrayerFlowViewModel.AskReason

    var body: some View {
        VStack(spacing: 4) {
            if let hint {
                Text(hint)
                    .font(.footnote)
            }
            Text("صليت \(flow.prayerName)؟")
                .font(.title3)
                .foregroundStyle(Color.gold)

            ChoiceButtons(
                primaryTitle: "نعم",
                secondaryTitle: "لا",
                onPrimary: flow.answerYes,
                onSecondary: { flow.answerNo(reason) }
            )
        }
    }

    private var hint: String? {
        switch reason {
        case .detected: "لاحظنا أنك صليت"
        case .halfHour: "ما لاحظنا صلاة للحين"
        case .hourEnded, .reminder: nil
        case .lastReminder: "\(flow.nextPrayerName) بعد ٣٠ دقيقة"
        }
    }
}
