import SwiftUI

/// Confirmation screen: closes the ring, then shows an animated checkmark.
struct SavedView: View {
    let flow: PrayerFlowViewModel

    @State private var progress: Double = 0
    @State private var showCheck = false
    @State private var bounce = 0

    var body: some View {
        ZStack {
            ProgressRing(progress: progress)

            VStack {
                Button {
                    bounce += 1
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 44))
                        .symbolEffect(.bounce, value: bounce)
                }
                .buttonStyle(.plain)
                .scaleEffect(showCheck ? 1 : 0.3)
                .opacity(showCheck ? 1 : 0)

                Text("صليت \(flow.prayerName)")
                    .font(.headline)
                Text("تقبّل الله")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Circle())
        .onTapGesture { flow.backToMain() }
        .sensoryFeedback(.success, trigger: bounce)
        .task {
            progress = flow.savedStartProgress
            withAnimation(.easeInOut(duration: 0.8)) {
                progress = 1
            }
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.5, bounce: 0.45)) {
                showCheck = true
            }
            bounce += 1
        }
        .appTitle()
    }
}
