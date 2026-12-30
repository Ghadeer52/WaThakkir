import SwiftUI

/// The prayer session: a progress ring over the hour, and the time left near the end.
/// Tapping it asks "did you pray?".
struct SessionView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @Environment(\.isLuminanceReduced) private var isDimmed
    let prayer: Prayer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let session = viewModel.session

            ZStack {
                ProgressRing(progress: session.ringProgress(now: context.date))
                    .animation(.linear(duration: 1), value: session.ringProgress(now: context.date))

                VStack {
                    Text("نتابع صلاة")
                        .font(.footnote)
                    Text(prayer.arabicName)
                        .font(.title2)
                    if session.showsRemaining(now: context.date),
                       let left = session.remaining(now: context.date) {
                        Text(remainingText(left))
                            .font(.footnote)
                            .foregroundStyle(Color.gold)
                    }
                    if PrayerViewModel.showDetectorDebug { detectorDebug }
                }
            }
        }
        .opacity(isDimmed ? 0.5 : 1)
        .contentShape(Rectangle())
        .onTapGesture { viewModel.tapSession(prayer) }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("اضغط إذا خلصت صلاتك")
        .appTitle()
    }

    /// Debug only (`PrayerViewModel.showDetectorDebug`): the model's last 5-second window.
    private var detectorDebug: some View {
        VStack(spacing: 2) {
            Text(viewModel.lastWindow?.label ?? "waiting…")
                .font(.caption2.bold())
            if let window = viewModel.lastWindow {
                Text(String(format: "p(Praying) %.2f · #%d", window.probability, window.number))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text(window.inPrayer ? "counting" : "no movement yet")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func remainingText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded(.up))
        switch minutes {
        case ...1: return "باقي دقيقة"
        case 2: return "باقي دقيقتين"
        default: return "باقي \(minutes.arabicDigits) دقايق"
        }
    }
}
