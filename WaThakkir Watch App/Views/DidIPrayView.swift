import SwiftUI

/// Answers "Did I pray?" for the current (or last) prayer.
struct DidIPrayView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 6) {
            switch viewModel.didIPray() {
            case .prayed(let prayer, let at):
                Image(systemName: "checkmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(Color.gold)
                    .accessibilityHidden(true)
                Text("نعم")
                .speaks("نعم")
                    .font(.title)
                Text("صليت \(prayer.arabicName) \(at.arabicTime)")
                .speaks("صليت \(prayer.arabicName) \(at.arabicTime)")
                    .font(.footnote)
                backButton

            case .notYet(let prayer):
                Image(systemName: "waveform")
                    .font(.title2)
                    .foregroundStyle(Color.gold)
                    .accessibilityHidden(true)
                Text("ما لاحظنا\nصلاة \(prayer.arabicName)")
                .speaks("ما لاحظنا\nصلاة \(prayer.arabicName)")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                // "بصلي" only in the first 30 minutes after the adhan.
                if viewModel.canStartSession(prayer) {
                    Button {
                        VoiceLines.play(VoiceLines.line("بصلي الآن"))

                        viewModel.tapStart(prayer)
                        dismiss()
                    } label: {
                        Text("بصلي الآن")
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                } else {
                    backButton
                }

            case .notConfirmed(let prayer):
                // We never say "not prayed": we just couldn't confirm it.
                Image(systemName: "circle")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("ما قدرنا نأكد\nصلاة \(prayer.arabicName)")
                .speaks("ما قدرنا نأكد\nصلاة \(prayer.arabicName)")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                backButton

            case .noPrayerYet:
                Text("ما حان وقت\nصلاة بعد")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                backButton
            }
        }
        .scrollsWhenTall()
        .appTitle()
    }

    private var backButton: some View {
        Button("رجوع") {
            VoiceLines.play(VoiceLines.line("رجوع"))
 dismiss() }
    }
}
