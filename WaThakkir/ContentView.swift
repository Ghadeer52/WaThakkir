

import SwiftUI
import Combine
import UIKit

// MARK: - Content View

struct ContentView: View {

    @Environment(\.scenePhase)
    private var phase

    @State private var model: PrayerViewModel

    private let source = SkyViewModel.sample

    private let onSettings: (() -> Void)?

    // MARK: - Initialization

    init(
        preview: (Int, Int)? = nil,
        onSettings: (() -> Void)? = nil
    ) {

        self.onSettings = onSettings

        let minutes = SkyViewModel.sample.times.map(\.minute)

        let vm = PrayerViewModel { _ in
            minutes
        }

        #if DEBUG

        if let preview {
            vm.simulate(preview.0, preview.1)
        }

        #endif

        _model = State(initialValue: vm)
    }

    // MARK: - Main Screen

    var body: some View {

        ZStack {

            // Dynamic Background

            background

            // Prayer Interface

            GeometryReader { geo in

                let compact = geo.size.height < 700
                    || geo.size.width < 360

                VStack(spacing: 0) {

                    PrayerHeader(
                        model: model,
                        compact: compact,
                        onSettings: onSettings
                    )

                    PrayerPage(
                        model: model,
                        compact: compact
                    )
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .environment(
            \.locale,
            Locale(identifier: "ar_SA")
        )
        .preferredColorScheme(.dark)

        // MARK: - Live Clock

        .task(
            id: phase == .active ? model.clockID : nil
        ) {

            if phase == .active {
                await model.runClock()
            }
        }

        // MARK: - Significant Time Changes

        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.significantTimeChangeNotification
            )
        ) { _ in

            model.resync()
        }

        // MARK: - Remove Confirmation Alert

        .alert(item: $model.pendingRemoval) { entry in

            Alert(
                title: Text("إلغاء تسجيل الصلاة"),

                message: Text(
                    "هل تريد إلغاء تسجيل صلاة \(entry.prayer.name)؟"
                ),

                primaryButton: .destructive(
                    Text("إلغاء التسجيل")
                ) {
                    model.remove(entry)
                },

                secondaryButton: .cancel(
                    Text("تراجع")
                )
            )
        }
    }

    // MARK: - Dynamic Sky Background

    private var background: some View {

        let sky = model.sky

        let from = source.times[sky.from.rawValue].palette

        let to = source.times[sky.to.rawValue].palette

        let palette = sky.amount == 0
            ? from
            : from.mixed(with: to, by: sky.amount)

        return ZStack {

            SkyBackground(palette: palette)

            if let progress = source.sunProgress(
                atMinute: model.minuteOfDay
            ) {

                SunGlow(progress: progress)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Fajr") {
    ContentView(preview: (4, 58))
}

#Preview("Dhuhr") {
    ContentView(preview: (11, 30))
}

#Preview("Asr") {
    ContentView(preview: (13, 36))
}

#Preview("Maghrib") {
    ContentView(preview: (17, 2))
}

#Preview("Isha") {
    ContentView(preview: (18, 31))
}

#Preview("After Isha") {
    ContentView(preview: (21, 0))
}

#endif
