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
                .font(.headline)

            Text("نجهّز مدينتك وأوقات الصلاة")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .scrollsWhenTall()
        .appTitle()
    }
}

#Preview {
    NavigationStack {
        SetupView()
    }
    .environment(\.layoutDirection, .rightToLeft)
}
