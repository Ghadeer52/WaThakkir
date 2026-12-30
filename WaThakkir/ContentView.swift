import SwiftUI
import Combine
import UIKit

// MARK: - Content View

@MainActor
struct ContentView: View {

    @Environment(\.scenePhase)
    private var phase

    @State private var model: PrayerViewModel

    @State private var homeLocation = HomeLocationViewModel()

    // MARK: - Saved Preferences

    @AppStorage(SettingsKeys.cityChoice)
    private var choice = ""

    @AppStorage(SettingsKeys.onboardingDone)
    private var onboarded = false

    @AppStorage(SettingsKeys.lastLocatedCity)
    private var lastLocated = ""

    // MARK: - Interface State

    @State private var showSettings = false

    @State private var askEntry: PrayerEntry?

    @State private var askedIDs: Set<String> = []

    private let onSettings: (() -> Void)?

    // MARK: - Current City

    private var selectedCityID: String {

        choice == SettingsKeys.automatic
            ? lastLocated
            : choice
    }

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

            background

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

                        placeholders
                    }
                }
            }
        }

        // MARK: - Settings

        .sheet(isPresented: $showSettings) {

            SettingsSheet()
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

        // MARK: - City Selection

        .sheet(isPresented: $homeLocation.showCities) {

            CityPickerView(
                selectedCityID: selectedCityID
            ) { city in

                homeLocation.selectCity(city)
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

        .fullScreenCover(
            isPresented: .constant(
                !onboarded && !model.isDemo
            ),
            onDismiss: {

                guard onboarded,
                      !model.isDemo,
                      selectedCityID.isEmpty
                else { return }

                homeLocation.onboardingFinished()
            }
        ) {

            OnboardingView()
        }

        // MARK: - Location Pop-up

        .alert(
            "تحديد المدينة",
            isPresented: $homeLocation.showPrompt
        ) {

            if homeLocation.accessDenied {

                Button("فتح الإعدادات") {

                    homeLocation.openSettings()
                }

            } else {

                Button("استخدام موقعي") {

                    homeLocation.useCurrentLocation()
                }
            }

            Button("اختيار مدينة يدوياً") {

                homeLocation.openCityPicker()
            }

        } message: {

            Text(
                homeLocation.errorMessage
                ?? String(localized: "لعرض مواقيت الصلاة حسب مدينتك، يمكنك استخدام موقعك الحالي أو اختيار مدينتك يدوياً.")
            )
        }
        // MARK: - Load Saved City

        .task(
            id: "\(selectedCityID)|\(onboarded)|\(model.isDemo)"
        ) {

            guard onboarded,
                  !model.isDemo
            else { return }

            applySavedCity()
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

        // MARK: - Remove Prayer Confirmation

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
                get: {
                    askEntry != nil
                },
                set: {
                    if !$0 {
                        askEntry = nil
                    }
                }
            ),
            presenting: askEntry
        ) { entry in

            Button("نعم، صليتها") {

                if model.state(entry) == .unconfirmed {

                    model.tap(entry)
                }
            }

            Button(
                "لا، ليس بعد",
                role: .cancel
            ) {}
        }

        // MARK: - Returning to the App

        .onChange(of: phase) { _, newPhase in

            if newPhase == .active {

                askIfNeeded()
            }
        }

        .onChange(
            of: model.schedule.today.count
        ) { _, _ in

            askIfNeeded()
        }

        // MARK: - Arabic Interface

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

    // MARK: - Load Previously Saved City

    private func applySavedCity() {

        guard !model.isDemo else { return }

        guard !selectedCityID.isEmpty else {

            if model.city != nil {

                model.selectCity(nil)
            }

            return
        }

        // Avoid reloading the same city

        guard model.city?.id != selectedCityID else {

            return
        }

        // Retrieve saved city without requesting GPS

        guard let city = homeLocation.savedCity() else {

            if model.city != nil {

                model.selectCity(nil)
            }

            return
        }

        model.selectCity(city)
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

                            // Prayer Name

                            Text(prayer.name)
                                .font(
                                    .custom(
                                        "GeezaPro-Bold",
                                        size: 23 * scale,
                                        relativeTo: .title2
                                    )
                                )

                            Spacer()

                            // Empty Circle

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

                        .padding(
                            .vertical,
                            8 * scale
                        )

                        .frame(width: 396 * scale)

                        .frame(
                            minHeight: 86 * scale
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

                    // MARK: Loading

                    if homeLocation.isLocating ||
                        model.loading {

                        ProgressView()
                            .tint(.white)
                            .padding(.top, 16)

                    } else if selectedCityID.isEmpty ||
                                model.city == nil {

                        // MARK: Select City

                        Button {

                            homeLocation.presentLocationOptions()

                        } label: {

                            Label(
                                "تحديد المدينة",
                                systemImage: "location.fill"
                            )
                            .font(.headline)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }

                        .buttonStyle(.glass)
                        .foregroundStyle(Color(.appYellow))
                        .padding(.top, 20)

                    } else if let error = model.loadError {

                        // MARK: Prayer Schedule Error

                        VStack(spacing: 12) {

                            Text(error)
                                .font(.callout)
                                .foregroundStyle(
                                    .white.opacity(0.8)
                                )
                                .multilineTextAlignment(.center)

                            Button("إعادة المحاولة") {

                                model.refresh()
                            }
                            .foregroundStyle(Color(.appYellow))
                        }
                        .padding(.top, 16)
                        .padding(.horizontal, 24)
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

        .tint(Color(.appYellow))
    }

    // MARK: - Ask About Current Prayer

    private func askIfNeeded() {

        guard onboarded,
              !model.isDemo,
              !homeLocation.showPrompt,
              !homeLocation.showCities,
              !homeLocation.isLocating,
              !showSettings,
              askEntry == nil,
              model.pendingRemoval == nil,
              let entry = model.schedule.today.last(
                where: {
                    $0.time <= .now
                }
              ),
              Date.now.timeIntervalSince(entry.time) >= 900,
              model.state(entry) == .unconfirmed,
              !askedIDs.contains(entry.id),
              !PhoneReminders.isHandled(entry.id)
        else {

            return
        }

        askedIDs.insert(entry.id)

        askEntry = entry
    }

    // MARK: - Live Sky Prayer Times

    private var source: SkyViewModel? {

        if model.isDemo {

            return .sample
        }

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
