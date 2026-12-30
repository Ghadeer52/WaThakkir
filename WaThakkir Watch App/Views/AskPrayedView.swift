import SwiftUI

/// "Did you pray?" with Yes and No. The line above changes with the reason we ask.
struct AskPrayedView: View {
    enum Question {
        /// The model noticed a prayer; he confirms it.
        case detected
        case reason(AskReason)
    }

    @Environment(PrayerViewModel.self) private var viewModel
    let prayer: Prayer
    let question: Question

    var body: some View {
        VStack(spacing: 4) {
            if let hint {
                Text(hint)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            Text("صليت \(prayer.arabicName)؟")
                .font(.title3)
                .foregroundStyle(Color.gold)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            ChoiceButtons(
                primaryTitle: "نعم",
                secondaryTitle: "لا",
                onPrimary: { viewModel.answer(true, for: prayer) },
                onSecondary: { viewModel.answer(false, for: prayer) }
            )
        }
        .scrollsWhenTall()
    }

    private var hint: String? {
        switch question {
        case .detected:
            return String(localized: "لاحظنا أنك صليت")
        case .reason(.duringSession):
            return String(localized: "ما لاحظنا صلاة للحين")
        case .reason(.last):
            return PrayerNotifications.lastReminderLine(for: prayer)
        case .reason:
            return nil
        }
    }
}
