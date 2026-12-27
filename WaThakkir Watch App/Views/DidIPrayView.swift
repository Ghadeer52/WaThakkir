import SwiftUI

/// Answers "Did I pray?" for the current prayer.
struct DidIPrayView: View {
    let flow: PrayerFlowViewModel

    var body: some View {
        VStack(spacing: 6) {
            if let current = flow.currentPrayer {
                Image(systemName: "waveform")
                    .font(.title2)
                    .foregroundStyle(Color.gold)
                Text("ما لاحظنا\nصلاة \(current.name)")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Button {
                    flow.startSession()
                } label: {
                    Text("بصلي الآن")
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title)
                Text("نعم")
                    .font(.title)
                Text("صليت \(flow.prayerName) \(flow.lastPrayedTime)")
                    .font(.footnote)
                Button("رجوع", action: flow.backToMain)
            }
        }
        .appTitle()
    }
}
