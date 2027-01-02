import SwiftUI
import Combine
import UIKit

// MARK: - Content View

@MainActor
struct ContentView: View {

    @Environment(\.scenePhase)
    private var phase

    // MARK: - View Models

    @State private var model: PrayerViewModel

    @State private var homeLocation =
        HomeLocationViewModel()

    @State private var tutorial =
        TutorialViewModel()

    // MARK: - Language

    private let language = DemoLanguage.shared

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

    @State private var focusWatch = false

    private let onSettings: (() -> Void)?

    // MARK: - Language Helper

    private func t(
        _ arabic: String,
        _ english: String
    ) -> String {

        language.text(arabic, english)
    }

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

        let minutes =
            SkyViewModel.sample.times.map(\.minute)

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

    // MARK: - Tutorial Readiness

    private var tutorialReady: Bool {

        onboarded &&
        !model.isDemo &&
        !selectedCityID.isEmpty &&
        model.city?.id == selectedCityID &&
        model.schedule.today.count == Prayer.allCases.count &&
        model.todayTimes != nil &&
        !homeLocation.showPrompt &&
        !homeLocation.showCities &&
        !homeLocation.isLocating &&
        !showSettings &&
        askEntry == nil &&
        model.pendingRemoval == nil &&
        phase == .active &&
        !tutorial.availableHomeTargets.isEmpty
    }

    // MARK: - Automatic Tutorial

    private func startTutorialIfReady() {

        guard tutorialReady,
              !tutorial.isActive,
              !tutorial.hasCompletedTutorial
        else {
            return
        }

        model.tab = .today

        tutorial.startIfNeeded(
            onboardingCompleted: onboarded,
            citySelected: !selectedCityID.isEmpty,
            prayersReady:
                model.schedule.today.count ==
                Prayer.allCases.count,
            locationPresented:
                homeLocation.showPrompt ||
                homeLocation.showCities ||
                homeLocation.isLocating,
            settingsPresented: showSettings,
            isDemo: model.isDemo,
            isAppActive: phase == .active
        )
    }

    // MARK: - Main Screen

    var body: some View {

        homeScreen

            // Protect actual prayer records
            // while practicing.

            .allowsHitTesting(!tutorial.isActive)
            .accessibilityHidden(tutorial.isActive)

            // MARK: Tutorial Overlay

            .overlayPreferenceValue(
                TutorialTargetKey.self
            ) { targets in

                tutorialOverlay(targets: targets)
            }

            // MARK: Automatic Tutorial

            .onChange(
                of: tutorialReady,
                initial: true
            ) { _, ready in

                if ready {

                    startTutorialIfReady()
                }
            }

            // MARK: Tutorial Lifecycle

            .onChange(
                of: tutorial.phase
            ) { _, newPhase in

                switch newPhase {

                case .introduction:

                    model.tab = .today

                case .home:

                    if tutorial.currentStep != .yesterday {

                        model.tab = .today
                    }

                case .settings:

                    break

                case .inactive:

                    model.tab = .today
                }
            }

            // MARK: Settings

            .sheet(
                isPresented: $showSettings,
                onDismiss: {

                    focusWatch = false

                    if tutorial.isSettingsTutorial {

                        tutorial.returnToHomeTutorial()
                    }

                    if tutorial.isIntroduction {

                        model.tab = .today
                    }

                    startTutorialIfReady()
                }
            ) {

                SettingsSheet(
                    focusWatch: focusWatch
                )
                .environment(tutorial)
                .environment(tutorial.practice)
                .demoLanguageEnvironment(language)
                .preferredColorScheme(.dark)
            }

            // MARK: City Selection

            .sheet(
                isPresented: $homeLocation.showCities,
                onDismiss: {

                    startTutorialIfReady()
                }
            ) {

                CityPickerView(
                    selectedCityID: selectedCityID
                ) { city in

                    homeLocation.selectCity(city)
                }
                .demoLanguageEnvironment(language)
                .preferredColorScheme(.dark)
            }

            // MARK: Onboarding

            .fullScreenCover(
                isPresented: .constant(
                    !onboarded && !model.isDemo
                ),
                onDismiss: {

                    guard onboarded,
                          !model.isDemo
                    else {
                        return
                    }

                    if selectedCityID.isEmpty {

                        homeLocation.onboardingFinished()

                    } else {

                        startTutorialIfReady()
                    }
                }
            ) {

                OnboardingView()
                    .demoLanguageEnvironment(language)
            }

            // MARK: Location Pop-up

            .alert(
                t(
                    "تحديد المدينة",
                    "Choose Your City"
                ),
                isPresented: $homeLocation.showPrompt
            ) {

                if homeLocation.accessDenied {

                    Button(
                        t(
                            "فتح الإعدادات",
                            "Open Settings"
                        )
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t(
                            "فتح الإعدادات",
                            "Open Settings"
                        )))


                        homeLocation.openSettings()
                    }

                } else {

                    Button(
                        t(
                            "استخدام موقعي",
                            "Use My Location"
                        )
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t(
                            "استخدام موقعي",
                            "Use My Location"
                        )))


                        homeLocation.useCurrentLocation()
                    }
                }

                Button(
                    t(
                        "اختيار مدينة يدوياً",
                        "Choose a City Manually"
                    )
                ) {
                    PhoneVoice.play(PhoneVoice.line(t(
                        "اختيار مدينة يدوياً",
                        "Choose a City Manually"
                    )))


                    homeLocation.openCityPicker()
                }

            } message: {

                Text(locationPromptMessage)
                .speaks(locationPromptMessage)
            }

            // MARK: Load Saved City

            .task(
                id: "\(selectedCityID)|\(onboarded)|\(model.isDemo)"
            ) {

                guard onboarded,
                      !model.isDemo
                else {
                    return
                }

                applySavedCity()
            }

            // MARK: Live Clock

            .task(
                id: phase == .active
                    ? model.clockID
                    : nil
            ) {

                if phase == .active {

                    await model.runClock()
                }
            }

            // MARK: Significant Time Changes

            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIApplication.significantTimeChangeNotification
                )
            ) { _ in

                model.resync()
            }

            // MARK: Real Prayer Removal

            .alert(
                item: $model.pendingRemoval
            ) { entry in

                Alert(
                    title: Text(
                        t(
                            "إلغاء تسجيل الصلاة",
                            "Remove Prayer Record"
                        )
                    ),
                    message: Text(
                        removalMessage(for: entry)
                    ),
                    primaryButton: .destructive(
                        Text(
                            t(
                                "إلغاء التسجيل",
                                "Remove Record"
                            )
                        )
                    ) {

                        guard !tutorial.isActive else {
                            return
                        }

                        model.remove(entry)

                    },
                    secondaryButton: .cancel(
                        Text(
                            t(
                                "تراجع",
                                "Cancel"
                            )
                        )
                    )
                )
            }

            // MARK: Did You Pray

            .alert(
                prayerQuestion,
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

                Button(
                    t(
                        "نعم، صليتها",
                        "Yes, I Have"
                    )
                ) {
                    PhoneVoice.play(PhoneVoice.line(t(
                        "نعم، صليتها",
                        "Yes, I Have"
                    )))


                    guard !tutorial.isActive else {
                        return
                    }

                    if model.state(entry) == .unconfirmed {

                        model.tap(entry)
                    }
                }

                Button(
                    t(
                        "لا، ليس بعد",
                        "Not Yet"
                    ),
                    role: .cancel
                ) {
                    PhoneVoice.play(PhoneVoice.line(t(
                        "لا، ليس بعد",
                        "Not Yet"
                    )))
}
            }

            // MARK: Returning to App

            .onChange(of: phase) { _, newPhase in

                if newPhase == .active {

                    startTutorialIfReady()

                    askIfNeeded()
                }
            }

            // MARK: Prayer Schedule Loaded

            .onChange(
                of: model.schedule.today.count
            ) { _, _ in

                startTutorialIfReady()

                askIfNeeded()
            }

            // MARK: Language and Appearance

            .demoLanguageEnvironment(language)
            .preferredColorScheme(.dark)
    }

    // MARK: - Home Screen Layout

    private var homeScreen: some View {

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

                            focusWatch = false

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
        .onChange(of: askEntry?.id) { _, id in
            guard id != nil, let entry = askEntry else { return }
            PhoneVoice.play(["did_pray_\(PhoneVoice.key(entry.prayer))",
                             "ios_yes_prayed", "ios_not_yet"])
        }
        .onChange(of: model.pendingRemoval?.id) { _, id in
            guard id != nil, let entry = model.pendingRemoval else { return }
            PhoneVoice.play(["unlog_\(PhoneVoice.key(entry.prayer))",
                             "ios_cancel_log", "ios_undo"])
        }
        .environment(tutorial)
        .environment(tutorial.practice)
    }

    // MARK: - Tutorial Overlay

    private func tutorialOverlay(
        targets: [TutorialStep: Anchor<CGRect>]
    ) -> some View {

        GeometryReader { geo in

            let visibleTargets = visibleTutorialTargets(
                targets,
                geometry: geo
            )

            ZStack {

                // MARK: Tutorial Introduction

                if tutorial.isIntroduction {

                    TutorialSpotlight(
                        model: tutorial,
                        target: .zero,
                        onFinish: {

                            finishTutorialInteraction()
                        }
                    )

                } else if tutorial.isHomeTutorial {

                    if let highlight = tutorial.highlightStep,
                       let anchor = targets[highlight],
                       visibleTargets.contains(highlight) {

                        // MARK: Interactive Tutorial

                        TutorialSpotlight(
                            model: tutorial,
                            target: geo[anchor],

                            onOpenSettings: {

                                openSettingsTutorial()
                            },

                            onFinish: {

                                finishTutorialInteraction()
                            },

                            onPracticeTap: { step in

                                handlePracticeTap(step)
                            },

                            onNavigate: { tab in

                                navigateDuringTutorial(
                                    to: tab
                                )
                            },

                            onOpenWatch: {

                                openWatchTutorial()
                            }
                        )

                    } else {

                        // Avoid trapping users if a target
                        // disappears during a time change.

                        unavailableTutorialTarget
                    }
                }
            }
            .frame(
                width: geo.size.width,
                height: geo.size.height
            )

            .onChange(
                of: visibleTargets,
                initial: true
            ) { _, newTargets in

                tutorial.updateHomeTargets(newTargets)

                startTutorialIfReady()
            }

            .allowsHitTesting(
                tutorial.isIntroduction ||
                tutorial.isHomeTutorial
            )
        }

        // Physical coordinates remain consistent
        // for both English and Arabic.

        .environment(
            \.layoutDirection,
            .leftToRight
        )
    }

    // MARK: - Visible Tutorial Targets

    private func visibleTutorialTargets(
        _ targets: [TutorialStep: Anchor<CGRect>],
        geometry: GeometryProxy
    ) -> Set<TutorialStep> {

        let screen = CGRect(
            origin: .zero,
            size: geometry.size
        )

        var result = Set<TutorialStep>()

        for (step, anchor) in targets {

            guard TutorialStep.homeSteps.contains(step)
            else {
                continue
            }

            let rect = geometry[anchor]

            guard rect.width > 0,
                  rect.height > 0,
                  screen.intersects(rect)
            else {
                continue
            }

            let intersection = screen.intersection(rect)

            let visibleArea =
                intersection.width * intersection.height

            let totalArea =
                rect.width * rect.height

            guard totalArea > 0,
                  visibleArea / totalArea >= 0.95
            else {
                continue
            }

            result.insert(step)
        }

        return result
    }

    // MARK: - Unavailable Tutorial Target

    private var unavailableTutorialTarget: some View {

        ZStack {

            Color.black
                .opacity(0.55)
                .ignoresSafeArea()

            VStack(spacing: 16) {

                if tutorial.canGoBack {

                    Button(
                        t("السابق", "Back")
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t("السابق", "Back")))


                        tutorial.previous()
                    }
                    .foregroundStyle(.white)
                    .frame(minHeight: 44)
                }

                Button {
                    PhoneVoice.play(PhoneVoice.line(tutorial.isLastStep
                        ? t("إنهاء", "Finish")
                        : t("التالي", "Next")))


                    if tutorial.isLastStep {

                        tutorial.finish()

                        finishTutorialInteraction()

                    } else {

                        tutorial.next()
                    }

                } label: {

                    Text(
                        tutorial.isLastStep
                        ? t("إنهاء", "Finish")
                        : t("التالي", "Next")
                    )
                    .font(.headline)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 14)
                    .background(
                        Color(.appYellow),
                        in: Capsule()
                    )
                }

                Button(
                    t(
                        "تخطي الشرح",
                        "Skip Tutorial"
                    )
                ) {
                    PhoneVoice.play(PhoneVoice.line(t(
                        "تخطي الشرح",
                        "Skip Tutorial"
                    )))


                    tutorial.skip()

                    finishTutorialInteraction()
                }
                .foregroundStyle(.white)
                .frame(minHeight: 44)
            }
        }
        .demoLanguageEnvironment(language)
    }

    // MARK: - Interactive Prayer Practice

    private func handlePracticeTap(
        _ step: TutorialStep
    ) {

        guard tutorial.isHomeTutorial,
              tutorial.currentStep == step,
              model.tab == .today
        else {
            return
        }

        switch step {

        // MARK: Practice Confirmation

        case .prayerConfirmation:

            let preparedID =
                tutorial.practice.practiceEntryID

            let prepared = model.schedule.today.first {

                $0.id == preparedID &&
                model.state($0) == .unconfirmed
            }

            let entry = prepared ??
                model.schedule.today.first {

                    model.state($0) == .unconfirmed
                }

            guard let entry else {
                return
            }

            tutorial.confirmPracticePrayer(
                entryID: entry.id
            )

        // MARK: Practice Removal

        case .prayerRemoval:

            if tutorial.practice.practiceConfirmed == true,
               let entryID =
                tutorial.practice.practiceEntryID {

                tutorial.requestPracticeRemoval(
                    entryID: entryID
                )

                return
            }

            guard let entry =
                    model.schedule.today.first(
                        where: {

                            model.state($0) == .confirmed
                        }
                    )
            else {
                return
            }

            tutorial.requestPracticeRemoval(
                entryID: entry.id
            )

        default:

            break
        }
    }

    // MARK: - Tutorial Day Navigation

    private func navigateDuringTutorial(
        to tab: PrayerTab
    ) {

        guard tutorial.isHomeTutorial,
              tutorial.currentStep == .yesterday
        else {
            return
        }

        model.tab = tab

        tutorial.recordNavigation(
            to: tab
        )
    }

    // MARK: - Open Settings Tutorial

    private func openSettingsTutorial() {

        guard tutorial.isHomeTutorial else {
            return
        }

        model.tab = .today

        focusWatch = false

        tutorial.startSettingsTutorial(
            useAutoLocation:
                choice == SettingsKeys.automatic
        )

        showSettings = true
    }

    // MARK: - Open Watch Tutorial

    private func openWatchTutorial() {

        guard tutorial.isHomeTutorial else {
            return
        }

        model.tab = .today

        focusWatch = true

        tutorial.startSettingsTutorial(
            useAutoLocation:
                choice == SettingsKeys.automatic
        )

        // Start directly at the watch section.

        if let watchIndex = tutorial.steps.firstIndex(
            of: .watchConnection
        ) {

            for _ in 0..<watchIndex {

                tutorial.next()
            }
        }

        showSettings = true
    }

    // MARK: - Finish Tutorial Interaction

    private func finishTutorialInteraction() {

        model.tab = .today

        tutorial.practice.reset()

        focusWatch = false
    }

    // MARK: - Location Prompt Message

    private var locationPromptMessage: String {

        if let error = homeLocation.errorMessage {

            if language.isEnglish {

                return homeLocation.accessDenied
                    ? "Location access is disabled. Open Settings or choose your city manually."
                    : "We couldn't determine your location. Please try again or choose your city manually."
            }

            return error
        }

        return t(
            "لعرض مواقيت الصلاة حسب مدينتك، يمكنك استخدام موقعك الحالي أو اختيار مدينتك يدوياً.",
            "Use your current location or choose your city manually to see local prayer times."
        )
    }

    // MARK: - Prayer Confirmation Question

    private var prayerQuestion: String {

        guard let entry = askEntry else {
            return ""
        }

        let name = language.prayerName(
            entry.prayer.name
        )

        return t(
            "صليت \(name)؟",
            "Have you prayed \(name)?"
        )
    }

    // MARK: - Prayer Removal Message

    private func removalMessage(
        for entry: PrayerEntry
    ) -> String {

        let name = language.prayerName(
            entry.prayer.name
        )

        return t(
            "هل تريد إلغاء تسجيل صلاة \(name)؟",
            "Would you like to remove your \(name) prayer record?"
        )
    }

    // MARK: - Load Previously Saved City

    private func applySavedCity() {

        guard !model.isDemo else {
            return
        }

        guard !selectedCityID.isEmpty else {

            if model.city != nil {

                model.selectCity(nil)
            }

            return
        }

        // Avoid reloading the same city.

        guard model.city?.id != selectedCityID else {
            return
        }

        // Retrieve the saved city without requesting GPS.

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

                            Text(
                                verbatim: language.prayerName(
                                    prayer.name
                                )
                            )
                            .speaks(language.prayerName(
                                    prayer.name
                                ))
                            .font(
                                language.isEnglish
                                    ? .system(
                                        size: 19 * scale,
                                        weight: .semibold
                                    )
                                    : .custom(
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
                                verbatim: t(
                                    "\(prayer.name)، الوقت غير متاح",
                                    "\(language.prayerName(prayer.name)), time unavailable"
                                )
                            )
                        )
                    }

                    // MARK: Loading

                    if homeLocation.isLocating ||
                        model.loading {

                        ProgressView()
                            .tint(.white)
                            .padding(.top, 16)
                            .accessibilityLabel(
                                Text(
                                    t(
                                        "جارٍ تحميل المواقيت",
                                        "Loading prayer times"
                                    )
                                )
                            )

                    } else if selectedCityID.isEmpty ||
                                model.city == nil {

                        // MARK: Select City

                        Button {
                            PhoneVoice.play(PhoneVoice.line(t(
                                    "تحديد المدينة",
                                    "Choose City"
                                )))


                            homeLocation.presentLocationOptions()

                        } label: {

                            Label(
                                t(
                                    "تحديد المدينة",
                                    "Choose City"
                                ),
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

                            Text(
                                language.isEnglish
                                    ? "Unable to load today's prayer times."
                                    : error
                            )
                            .speaks(language.isEnglish
                                    ? "Unable to load today's prayer times."
                                    : error)
                            .font(.callout)
                            .foregroundStyle(
                                .white.opacity(0.8)
                            )
                            .multilineTextAlignment(.center)

                            Button(
                                t(
                                    "إعادة المحاولة",
                                    "Try Again"
                                )
                            ) {
                                PhoneVoice.play(PhoneVoice.line(t(
                                    "إعادة المحاولة",
                                    "Try Again"
                                )))


                                model.refresh()
                            }
                            .foregroundStyle(
                                Color(.appYellow)
                            )
                        }
                        .padding(.top, 16)
                        .padding(.horizontal, 24)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .demoLanguageEnvironment(language)
        }
    }

    // MARK: - Yesterday Unavailable

    private var yesterdayUnavailable: some View {

        VStack(spacing: 16) {

            if model.loading {

                ProgressView()
                    .tint(.white)

            } else {

                Text(
                    t(
                        "مواقيت أمس غير متاحة",
                        "Yesterday's prayer times are unavailable."
                    )
                )
                .speaks(t(
                        "مواقيت أمس غير متاحة",
                        "Yesterday's prayer times are unavailable."
                    ))
                .foregroundStyle(
                    .white.opacity(0.85)
                )
                .multilineTextAlignment(.center)

                Button(
                    t(
                        "إعادة المحاولة",
                        "Try Again"
                    )
                ) {
                    PhoneVoice.play(PhoneVoice.line(t(
                        "إعادة المحاولة",
                        "Try Again"
                    )))


                    model.refresh()
                }
            }

            Button(
                t(
                    "العودة إلى اليوم",
                    "Return to Today"
                )
            ) {
                PhoneVoice.play(PhoneVoice.line(t(
                    "العودة إلى اليوم",
                    "Return to Today"
                )))


                model.tab = .today
            }
        }
        .tint(Color(.appYellow))
        .demoLanguageEnvironment(language)
    }

    // MARK: - Ask About Current Prayer

    private func askIfNeeded() {

        guard onboarded,
              !model.isDemo,
              !tutorial.isActive,
              tutorial.hasCompletedTutorial,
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
