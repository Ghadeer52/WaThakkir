import SwiftUI
import Combine
import UIKit
import CoreLocation

// MARK: - Content View

@MainActor
struct ContentView: View {

    @Environment(\.scenePhase)
    private var phase

    @State private var model: PrayerViewModel

    @StateObject private var location = LocationService()

    // MARK: - Location Preferences

    @AppStorage("WaThakkir.cityChoice")
    private var choice = ""

    @AppStorage(SettingsKeys.onboardingDone)
    private var onboarded = false

    @AppStorage(SettingsKeys.lastLocatedCity)
    private var lastLocated = ""

    // MARK: - Temporary Location Interface

    @State private var prompt = false
    @State private var showCities = false
    @State private var locating = false
    @State private var cityError: String?

    @State private var revision = 0
    @State private var wasInBackground = false
    @State private var showSettings = false
    @State private var askEntry: PrayerEntry?
    @State private var askedIDs: Set<String> = []

    private let onSettings: (() -> Void)?

    private let automatic = "automatic"

    // MARK: - Initialization

    init(
        preview: (Int, Int)? = nil,
        onSettings: (() -> Void)? = nil
    ) {

        self.onSettings = onSettings

        // Sample times for demo mode only

        let minutes = SkyViewModel.sample.times.map(\.minute)

        let vm = PrayerViewModel { _ in

            minutes
        }

        #if DEBUG

        if let preview {

            vm.simulate(
                preview.0,
                preview.1
            )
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

                    // MARK: Header

                    PrayerHeader(

                        model: model,

                        compact: compact,

                        onSettings: onSettings ?? {
                            showSettings = true
                        }
                    )

                    // MARK: Prayer Cards

                    if model.isDemo ||
                        !model.schedule.today.isEmpty {

                        PrayerPage(

                            model: model,

                            compact: compact
                        )

                        .overlay {

                            if model.tab == .yesterday &&
                                model.schedule.yesterday.isEmpty {

                                yesterdayUnavailable
                            }
                        }

                    } else {

                        // Display cards without prayer times

                        placeholders
                    }
                }
            }
        }

        // MARK: - Settings Sheet

        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }

        // MARK: - City Picker

        .sheet(isPresented: $showCities) {

            CityPickerView(

                selectedCityID: choice

            ) { city in

                choose(city.id)
            }

            .environment(
                \.layoutDirection,
                .rightToLeft
            )

            .environment(
                \.locale,
                Locale(identifier: "ar_SA")
            )

            .preferredColorScheme(.dark)
        }

        // MARK: - Onboarding

        .fullScreenCover(isPresented: .constant(!onboarded && !model.isDemo)) {
            OnboardingView()
        }

        // MARK: - Location Problems

        .alert(

            "تحديد المدينة",

            isPresented: $prompt

        ) {

            if location.authorizationStatus == .denied ||
                location.authorizationStatus == .restricted {

                Button("فتح الإعدادات") {

                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }

            } else {

                Button("استخدام موقعي") {

                    choose(automatic)
                }
            }

            Button("اختيار مدينة يدوياً") {

                showCities = true
            }

            Button("لاحقاً", role: .cancel) {}

        } message: {

            Text(

                cityError

                ?? model.loadError

                ?? "كيف تود تحديد مدينتك لعرض مواقيت الصلاة؟"
            )
        }

        // MARK: - Prayer Loading Errors

        .onChange(of: model.loadError) { _, error in

            if error != nil &&
                onboarded &&
                !model.isDemo &&
                !showCities {

                prompt = true
            }
        }

        // MARK: - Location Errors

        .onChange(of: cityError) { _, error in

            if error != nil &&
                onboarded &&
                !model.isDemo &&
                !showCities {

                prompt = true
            }
        }

        // MARK: - After Onboarding

        .onChange(of: onboarded) { _, isDone in

            if isDone &&
                choice.isEmpty &&
                !model.isDemo {

                prompt = true
            }
        }

        // MARK: - Load Saved City

        .task(

            id: "\(choice)|\(revision)|\(model.isDemo)"

        ) {

            guard !model.isDemo else {

                return
            }

            await applyChoice()
        }

        // MARK: - Returning to the App

        .onChange(of: phase) { _, newPhase in

            if newPhase == .background {

                wasInBackground = true

            } else if newPhase == .active &&
                        wasInBackground {

                wasInBackground = false

                if choice == automatic &&
                    !model.isDemo {

                    revision += 1
                }
            }
        }

        // MARK: - Live Clock

        .task(

            id: phase == .active
                ? model.clockID
                : nil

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

        // MARK: - Did You Pray

        .alert(
            "صليت \(askEntry?.prayer.name ?? "")؟",
            isPresented: Binding(
                get: { askEntry != nil },
                set: { if !$0 { askEntry = nil } }
            ),
            presenting: askEntry
        ) { entry in

            Button("نعم، صليتها") {
                model.tap(entry)
            }

            Button("لا، ليس بعد", role: .cancel) {}
        }

        .onChange(of: phase) { _, newPhase in

            if newPhase == .active {
                askIfNeeded()
            }
        }

        .onChange(of: model.schedule.today.count) { _, _ in

            askIfNeeded()
        }

        // MARK: - Arabic RTL Interface

        .environment(
            \.layoutDirection,
            .rightToLeft
        )

        .environment(
            \.locale,
            Locale(identifier: "ar_SA")
        )

        .preferredColorScheme(.dark)
    }

    // MARK: - Empty Prayer Cards

    private var placeholders: some View {

        GeometryReader { geo in

            let scale = min(
                geo.size.width,
                440
            ) / 440

            ScrollView {

                VStack(spacing: 10.5 * scale) {

                    ForEach(
                        Prayer.allCases,
                        id: \.rawValue
                    ) { prayer in

                        HStack {

                            // Prayer Name - Right

                            Text(prayer.name)

                                .font(
                                    .custom(
                                        "GeezaPro-Bold",
                                        size: 23 * scale
                                    )
                                )

                            Spacer()

                            // Empty Circle - Left

                            Circle()

                                .stroke(
                                    .white.opacity(0.55),
                                    lineWidth: 2
                                )

                                .frame(
                                    width: 38 * scale,
                                    height: 38 * scale
                                )
                        }

                        .padding(
                            .horizontal,
                            24 * scale
                        )

                        .frame(
                            width: 396 * scale,
                            height: 86 * scale
                        )

                        .background(

                            .black.opacity(0.18),

                            in: RoundedRectangle(
                                cornerRadius: 24 * scale
                            )
                        )

                        .overlay {

                            RoundedRectangle(
                                cornerRadius: 24 * scale
                            )

                            .stroke(
                                .white.opacity(0.24),
                                lineWidth: 1
                            )
                        }

                        .allowsHitTesting(false)

                        .accessibilityElement(
                            children: .ignore
                        )

                        .accessibilityLabel(

                            Text(
                                "\(prayer.name)، الوقت غير متاح"
                            )
                        )
                    }

                    // MARK: Loading Indicator

                    if locating || model.loading {

                        ProgressView()

                            .tint(.white)

                            .padding(.top, 16)
                    }
                }

                .frame(maxWidth: .infinity)
            }

            .scrollBounceBehavior(.basedOnSize)

            .environment(
                \.layoutDirection,
                .rightToLeft
            )
        }
    }

    // MARK: - Yesterday Unavailable

    private var yesterdayUnavailable: some View {

        VStack(spacing: 16) {

            if model.loading {

                ProgressView()

                    .tint(.white)

            } else {

                Text("مواقيت أمس غير متاحة")

                    .foregroundStyle(
                        .white.opacity(0.85)
                    )

                Button("إعادة المحاولة") {

                    model.refresh()
                }
            }

            Button("العودة إلى اليوم") {

                model.tab = .today
            }
        }

        .tint(

            Color(
                red: 1,
                green: 0.85,
                blue: 0.52
            )
        )
    }

    // MARK: - Ask About Current Prayer

    private func askIfNeeded() {

        guard onboarded,
              !model.isDemo,
              !prompt,
              !showSettings,
              askEntry == nil,
              let entry = model.schedule.today.last(where: { $0.time <= .now }),
              model.state(entry) == .unconfirmed,
              !askedIDs.contains(entry.id),
              !PhoneReminders.isHandled(entry.id) else {

            return
        }

        askedIDs.insert(entry.id)

        askEntry = entry
    }

    // MARK: - Save Location Preference

    private func choose(_ value: String) {

        cityError = nil

        if choice == value {

            revision += 1

        } else {

            choice = value
        }
    }

    // MARK: - Apply Location Preference

    private func applyChoice() async {

        cityError = nil

        locating = false

        // MARK: No Location Selected

        guard !choice.isEmpty else {

            model.selectCity(nil)

            return
        }

        // MARK: Manual City Selection

        guard choice == automatic else {

            let city = PrayerCity.availableCities.first {

                $0.id == choice
            }

            model.selectCity(city)

            if city == nil {

                cityError =
                    "تعذر العثور على المدينة، يرجى اختيارها من جديد"
            }

            return
        }

        // MARK: Automatic Location Detection

        let saved = PrayerCity.availableCities.first {

            $0.id == lastLocated
        }

        model.selectCity(saved)

        let allowed = location.authorizationStatus == .authorizedWhenInUse
            || location.authorizationStatus == .authorizedAlways

        guard allowed || saved == nil else {

            return
        }

        locating = saved == nil

        location.requestLocation()

        for await busy in location.$isLoading.values {

            if !busy {

                break
            }
        }

        guard !Task.isCancelled,
              choice == automatic,
              !model.isDemo else {

            return
        }

        guard let point = location.location,
              location.errorMessage == nil else {

            locating = false

            if saved == nil {

                cityError = location.errorMessage
                    ?? "تعذر تحديد موقعك"
            }

            return
        }

        // MARK: Identify Current City

        do {

            let city = try await CityResolver()
                .resolveCity(from: point)

            guard !Task.isCancelled,
                  choice == automatic,
                  !model.isDemo else {

                return
            }

            locating = false

            lastLocated = city.id

            model.selectCity(city)

        } catch {

            guard !Task.isCancelled,
                  choice == automatic,
                  !model.isDemo else {

                return
            }

            locating = false

            if saved == nil {

                cityError =

                    (error as? CityResolverError)?.errorDescription

                    ?? "تعذر تحديد مدينتك. يمكنك اختيارها يدوياً"
            }
        }
    }

    // MARK: - Live Sky Prayer Times

    private var source: SkyViewModel? {

        // Original sample times for demo mode

        if model.isDemo {

            return .sample
        }

        // Actual KACST prayer times

        guard let prayerTimes = model.todayTimes,

              let fajr = PrayerScheduleService.minutes(
                from: prayerTimes.fajr
              ),

              let sunrise = PrayerScheduleService.minutes(
                from: prayerTimes.sunrise
              ),

              let dhuhr = PrayerScheduleService.minutes(
                from: prayerTimes.dhuhr
              ),

              let asr = PrayerScheduleService.minutes(
                from: prayerTimes.asr
              ),

              let maghrib = PrayerScheduleService.minutes(
                from: prayerTimes.maghrib
              ),

              let isha = PrayerScheduleService.minutes(
                from: prayerTimes.isha
              )

        else {

            return nil
        }

        return SkyViewModel(

            fajr: fajr,

            sunrise: sunrise,

            dhuhr: dhuhr,

            asr: asr,

            maghrib: maghrib,

            isha: isha
        )
    }

    // MARK: - Dynamic Sky Background

    private var background: some View {

        ZStack {

            if let source {

                let sky = model.sky

                let from = source.times[
                    sky.from.rawValue
                ].palette

                let to = source.times[
                    sky.to.rawValue
                ].palette

                let palette = sky.amount == 0

                    ? from

                    : from.mixed(
                        with: to,
                        by: sky.amount
                    )

                SkyBackground(
                    palette: palette
                )

                if let progress = source.sunProgress(
                    atMinute: model.minuteOfDay
                ) {

                    SunGlow(
                        progress: progress
                    )
                }

            } else {

                // Default background before location selection

                SkyBackground(
                    palette: .isha
                )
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


