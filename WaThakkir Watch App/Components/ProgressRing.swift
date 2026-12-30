import SwiftUI

/// Circular progress ring. `progress` goes from 0 to 1.
struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.goldDim, lineWidth: 8)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.gold, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(4)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
