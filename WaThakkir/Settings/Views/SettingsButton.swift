import SwiftUI

struct SettingsButton: View {
    @State private var showSettings = false  

    var body: some View {
        Button {
            showSettings = true
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.glass)            // قزاز
        .buttonBorderShape(.circle)     // دائري
        .accessibilityLabel("الإعدادات")
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
    }
}

#Preview {
    ZStack(alignment: .topTrailing) {
        SkyBackground(palette: .isha)
        SettingsButton().padding()
    }
    .environment(\.layoutDirection, .rightToLeft)
    .preferredColorScheme(.dark)
}
