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
    
    struct SkyPalette {
        let top: Color
        let mid: Color
        let darkness: Double  //نغمق من تحت
        static let fajr    = SkyPalette(top: Color(.fajrTop),    mid: Color(.fajrMid),    darkness: 0.3)
        static let dhuhr   = SkyPalette(top: Color(.dhuhrTop),   mid: Color(.dhuhrMid),   darkness: 0.4)
        static let asr     = SkyPalette(top: Color(.asrTop),     mid: Color(.asrMid),     darkness: 0.5)
        static let maghrib = SkyPalette(top: Color(.maghribTop), mid: Color(.maghribMid), darkness: 0.5)
        static let isha    = SkyPalette(top: Color(.ishaTop),    mid: Color(.ishaMid),    darkness: 0.3)
    }
}

#Preview("Fajr")    { SkyBackground(palette: .fajr) }
#Preview("Dhuhr")   { SkyBackground(palette: .dhuhr) }
#Preview("Asr")     { SkyBackground(palette: .asr) }
#Preview("Maghrib") { SkyBackground(palette: .maghrib) }
#Preview("Isha")    { SkyBackground(palette: .isha) }
