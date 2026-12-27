import SwiftUI

/// One-hour prayer session with a progress ring.
struct SessionView: View {
    let flow: PrayerFlowViewModel
    @Environment(\.isLuminanceReduced) private var isDimmed

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let progress = flow.progress(at: context.date)
            let remaining = PrayerFlowViewModel.sessionDuration - flow.elapsed(at: context.date)

            ZStack {
                ProgressRing(progress: progress)
                    .animation(.linear(duration: 1), value: progress)

                VStack {
                    Text("نتابع صلاة")
                        .font(.footnote)
                    Text(flow.prayerName)
                        .font(.title2)
                    if remaining <= 10 * 60 {
                        Text(remainingText(remaining))
                            .font(.footnote)
                            .foregroundStyle(Color.gold)
                    }
                }
            }
        }
        .opacity(isDimmed ? 0.5 : 1)
        .contentShape(Circle())
        // Temporary simulation: tap = prayer detected.
        .onTapGesture { flow.ask(.detected) }
        .task {
            while !Task.isCancelled {
                flow.checkSessionTime()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .appTitle()
    }

    private func remainingText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded(.up))
        let number = minutes.formatted(.number.locale(Locale(identifier: "ar_SA")))
        switch minutes {
        case ...1: return "باقي دقيقة"
        case 2: return "باقي دقيقتين"
        default: return "باقي \(number) دقايق"
        }
    }
}
