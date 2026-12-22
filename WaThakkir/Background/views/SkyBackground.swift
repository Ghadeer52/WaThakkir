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
#Preview("Slider") {
    @Previewable @State var minute: Double = 700
    let vm = SkyViewModel()

    ZStack {
        SkyBackground(palette: vm.palette(atMinute: minute))
        if let p = vm.sunProgress(atMinute: minute) {
            SunGlow(progress: p)
        }
        VStack {
            Spacer()
            Text(String(format: "%02d:%02d", Int(minute) / 60, Int(minute) % 60))
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Slider(value: $minute, in: 0...1439)
                .padding()
        }
    }
}
