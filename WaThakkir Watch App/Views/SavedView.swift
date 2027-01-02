import SwiftUI

/// Confirmation screen: closes the ring, then shows an animated checkmark.
/// Tap, or wait a few seconds, to go back to the main screen.
/// The success haptic is played by PrayerViewModel when the prayer is saved.
struct SavedView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let prayer: Prayer

    @State private var progress: Double = 0
    @State private var showCheck = false
    @State private var bounce = 0

    var body: some View {
        ZStack {
            ProgressRing(progress: progress)

            VStack {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .symbolEffect(.bounce, value: bounce)
                    .scaleEffect(showCheck ? 1 : 0.3)
                    .opacity(showCheck ? 1 : 0)
                    .accessibilityHidden(true)

                Text("صليت \(prayer.arabicName)")
                    .font(.headline)
                Text("تقبّل الله")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            // Large text shrinks a little to stay inside the ring.
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 20)
        }
        .contentShape(Circle())
        .onTapGesture { viewModel.dismissFinished() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("يرجع للشاشة الرئيسية")
        .accessibilityAction { viewModel.dismissFinished() }
        .task {
            withAnimation(.easeInOut(duration: 0.8)) {
                progress = 1
            }
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.5, bounce: 0.45)) {
                showCheck = true
            }
            bounce += 1

            try? await Task.sleep(for: .seconds(voiceOver ? 10 : 3))
            guard !Task.isCancelled else { return }
            viewModel.dismissFinished()
        }
        .appTitle()
        .readsOnAppear { ["prayed_\(prayer.voiceKey)"] }
    }
}
