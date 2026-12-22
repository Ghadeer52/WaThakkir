import SwiftUI

struct SunGlow: View {
    let progress: Double   // 0 شروق ← 1 غروب

    var intensity: Double = 0.35   // 🎛️ قوة الضوء: 0.2 خفيف جداً، 0.5 أوضح

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let x = w * (0.1 + 0.8 * progress)              // يسار ← يمين
            let y = h * (0.12 - 0.12 * sin(.pi * progress)) // قريب من أعلى الشاشة

            Circle()
                .fill(RadialGradient(
                    colors: [
                        .white.opacity(intensity),
                        Color(red: 1, green: 0.9, blue: 0.7).opacity(intensity * 0.4),
                        .clear
                    ],
                    center: .center, startRadius: 0, endRadius: w * 0.75))
                .frame(width: w * 1.5, height: w * 1.5)
                .blur(radius: 40)
                .position(x: x, y: y)
                .opacity(min(1, sin(.pi * progress) * 3))   // تختفي بنعومة عند الشروق والغروب
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }
}

#Preview { ZStack { SkyBackground(palette: .dhuhr); SunGlow(progress: 0.3) } }
