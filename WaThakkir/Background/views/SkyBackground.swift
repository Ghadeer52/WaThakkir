import SwiftUI

struct SkyBackground: View {
    let palette: SkyPalette

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: palette.top, location: 0),
                .init(color: palette.mid, location: 0.42),
                .init(color: bottom,      location: 0.78),
                .init(color: bottom,      location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var bottom: Color {
        palette.mid.mix(with: .black, by: palette.darkness)
    }
}

#Preview("Fajr")    { SkyBackground(palette: .fajr) }
#Preview("Dhuhr")   { SkyBackground(palette: .dhuhr) }
#Preview("Asr")     { SkyBackground(palette: .asr) }
#Preview("Maghrib") { SkyBackground(palette: .maghrib) }
#Preview("Isha")    { SkyBackground(palette: .isha) }
