import SwiftUI

/// Confirms that a reminder has been scheduled. Tap, or wait a few seconds, to go back.
struct ReminderSetView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let prayer: Prayer
    let minutes: Int

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell")
                .font(.title)
                .foregroundStyle(Color.gold)
                .accessibilityHidden(true)
            Text("بنذكّرك بصلاة \(prayer.arabicName)")
            .speaks("بنذكّرك بصلاة \(prayer.arabicName)")
                .font(.footnote)
            // The plural forms (دقيقة، دقيقتين، دقايق) are in Localizable.xcstrings.
            Text("بعد \(minutes) دقيقة")
            .speaks("بعد \(minutes) دقيقة")
                .font(.title3)
                .foregroundStyle(Color.gold)
        }
        .multilineTextAlignment(.center)
        .scrollsWhenTall()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { viewModel.dismissReminderNotice() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("يرجع للشاشة الرئيسية")
        .accessibilityAction { viewModel.dismissReminderNotice() }
        .task {
            // VoiceOver needs time to finish reading.
            try? await Task.sleep(for: .seconds(voiceOver ? 10 : 4))
            guard !Task.isCancelled else { return }
            viewModel.dismissReminderNotice()
        }
        .appTitle()
        .readsOnAppear {
            ["remind_\(prayer.voiceKey)", "word_after"] + VoiceLines.minutes(minutes)
        }
    }
}
