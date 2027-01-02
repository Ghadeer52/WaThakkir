import SwiftUI

/// Asks the user to finish setup on the iPhone.
struct SetupView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone")
                .font(.system(size: 44))
                .foregroundStyle(Color.gold)
                .accessibilityHidden(true)

            Text("افتح التطبيق\nفي جوالك")
            .speaks("افتح التطبيق\nفي جوالك")
                .font(.headline)

            Text("نجهّز مدينتك وأوقات الصلاة")
            .speaks("نجهّز مدينتك وأوقات الصلاة")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .scrollsWhenTall()
        .appTitle()
        .readsOnAppear { ["open_on_phone", "preparing_times"] }
    }
}

#Preview {
    NavigationStack {
        SetupView()
    }
    .environment(\.layoutDirection, .rightToLeft)
}
