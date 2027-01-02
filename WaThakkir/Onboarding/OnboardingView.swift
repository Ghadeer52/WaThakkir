import SwiftUI
import UIKit
import Accessibility
import CoreLocation
import UserNotifications
import CoreText

struct OnboardingView: View {

    @Environment(\.scenePhase) private var phase

    @AppStorage(SettingsKeys.cityChoice)
    private var choice = ""

    @AppStorage(SettingsKeys.lastLocatedCity)
    private var lastLocated = ""

    @AppStorage(SettingsKeys.onboardingDone)
    private var done = false

    @StateObject private var location = LocationService()

    private let sync = PhoneSync.shared

    @State private var step = Step.welcome
    @State private var showCities = false
    @State private var resolving = false
    @State private var cityError: String?

    @State private var notificationStatus =
        UNAuthorizationStatus.notDetermined

    @State private var checking = false
    @State private var checkedOnce = false

    private let gold = Color(.appYellow)

    // MARK: - Onboarding Steps

    enum Step: CaseIterable {
        case welcome
        case voice
        case location
        case notifications
        case watch
    }

    // MARK: - Uthmanic Quran Font

    private static let titleFont: Font = {

        let fontName = "KFGQPCHAFSUthmanicScript-Regula"

        if UIFont(name: fontName, size: 68) == nil,
           let url = Bundle.main.url(
                forResource: "UthmanicHafs1Ver18",
                withExtension: "ttf"
           ) {

            CTFontManagerRegisterFontsForURL(
                url as CFURL,
                .process,
                nil
            )
        }

        return .custom(fontName, fixedSize: 68)
    }()

    // MARK: - Main Screen

    var body: some View {

        ZStack {

            SkyBackground(palette: .isha)
                .ignoresSafeArea()

            if step == .welcome {

                welcomePage
                    .transition(.opacity)

            } else {

                scrollingPage {

                    VStack(spacing: 28) {

                        dots
                            .padding(.top, 24)
                            .opacity(step == .voice ? 0 : 1)

                        Spacer(minLength: 0)

                        switch step {

                        case .welcome:
                            EmptyView()
                        case .voice:
                            voicePage

                        case .location:
                            locationPage

                        case .notifications:
                            notificationsPage

                        case .watch:
                            watchPage
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 28)
                }
                .transition(.opacity)
            }
        }
        // Once the user chooses the voice, every page is read as it opens.
        .onChange(of: step) { _, newStep in
            PhoneVoice.play(voiceLines, force: newStep == .voice)
        }
        .animation(.easeInOut(duration: 0.35), value: step)

        // MARK: - VoiceOver

        .onChange(of: step) { _, _ in

            // Moves VoiceOver to the new page.
            AccessibilityNotification.ScreenChanged().post()
        }

        .onChange(of: cityError) { _, error in

            if let error {
                announce(error)
            }
        }

        // MARK: - Manual City Selection

        .sheet(isPresented: $showCities) {

            CityPickerView(selectedCityID: choice) { city in

                choice = city.id
                cityError = nil
                showCities = false
                step = .notifications
            }
            .environment(\.layoutDirection, .rightToLeft)
            .environment(
                \.locale,
                Locale(identifier: "ar_SA")
            )
            .preferredColorScheme(.dark)
        }

        // MARK: - Location Result

        .onChange(of: location.location) { _, point in

            guard let point,
                  step == .location,
                  !showCities,
                  !resolving
            else { return }

            Task {
                await resolveCity(point)
            }
        }

        .onChange(of: location.errorMessage) { _, error in

            guard step == .location else { return }

            if let error {
                cityError = error
            }
        }

        // MARK: - Watch Connection

        .onChange(of: sync.isReachable) { _, reachable in

            if reachable && step == .watch && !checking {
                Task {
                    await check()
                }
            }
        }

        // MARK: - App Lifecycle

        .onChange(of: phase) { _, newPhase in

            if newPhase == .active {

                sync.refreshState()

                Task {
                    notificationStatus =
                        await AppNotifications.shared.status()
                }
            }
        }

        .task {

            sync.refreshState()

            notificationStatus =
                await AppNotifications.shared.status()
        }

        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar_SA"))
        .preferredColorScheme(.dark)
    }

    // MARK: - Welcome Page

    private var welcomePage: some View {

        GeometryReader { geo in

            let compact = geo.size.height < 700

            ScrollView {

                VStack(spacing: 0) {

                    Spacer(minLength: 24)

                    // MARK: - Welcome Branding

                    VStack(spacing: 0) {

                        welcomeLogo(compact: compact)

                        Text(verbatim: "وَذَكِّرْ")
                        .speaks("وَذَكِّرْ")
                            .font(Self.titleFont)
                            .foregroundStyle(.white)
                            .fixedSize()
                            .frame(minHeight: 100)
                            .padding(.top, 8)
                            .accessibilityLabel("وذكّر")

                        // MARK: - Welcome Description

                        VStack(spacing: 10) {

                            Text("معك في كل صلاة")
                            .speaks("معك في كل صلاة")
                                .font(.title3.weight(.medium))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)

                            Text("تذكير في وقته، ومتابعة بكل يسر.")
                            .speaks("تذكير في وقته، ومتابعة بكل يسر.")
                                .font(.callout)
                                .foregroundStyle(
                                    .white.opacity(0.72)
                                )
                                .multilineTextAlignment(.center)
                                .fixedSize(
                                    horizontal: false,
                                    vertical: true
                                )
                        }
                        .padding(.top, compact ? 16 : 24)
                    }

                    Spacer(minLength: 24)

                    // MARK: - Start Button

                    mainButton("ابدأ", icon: nil) {
                        step = .voice
                    }
                    .padding(.bottom, compact ? 40 : 76)
                }
                .frame(
                    maxWidth: .infinity,
                    minHeight: geo.size.height
                )
                .padding(.horizontal, 28)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    // MARK: - Scrolling Page

    /// Fills the screen, and scrolls only when large text doesn't fit.
    private func scrollingPage<Content: View>(
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {

        GeometryReader { geo in

            ScrollView {

                content()
                    .frame(
                        maxWidth: .infinity,
                        minHeight: geo.size.height
                    )
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    // MARK: - VoiceOver Announcement

    private func announce(_ text: String) {

        AccessibilityNotification.Announcement(text).post()
    }

    // MARK: - Welcome Logo

    private func welcomeLogo(compact: Bool) -> some View {

        let size: CGFloat = compact ? 175 : 215

        return Image("WelcomeLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .mask {

                Image("WelcomeLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .brightness(0.28)
                    .contrast(4)
                    .luminanceToAlpha()
            }
            .frame(height: compact ? 105 : 130)
            .accessibilityHidden(true)
    }

    // MARK: - Voice Page

    private var voicePage: some View {

        VStack(spacing: 22) {

            header(
                icon: "speaker.wave.2.fill",
                title: "تبي التطبيق يقرأ لك بصوت؟",
                text: "إذا فعّلتها، اضغط على أي شيء وبنقرأه لك"
            )

            VStack(spacing: 12) {

                mainButton("نعم، فعّل القراءة الصوتية", icon: "speaker.wave.2.fill") {
                    chooseVoice(true)
                }

                secondButton("لا، بدون صوت") {
                    chooseVoice(false)
                }
            }
        }
    }

    private func chooseVoice(_ on: Bool) {
        PhoneVoice.stop()
        UserDefaults.standard.set(on, forKey: PhoneVoice.enabledKey)
        sync.sendSoon()
        step = .location
    }

    // MARK: - Location Page

    private var locationPage: some View {

        VStack(spacing: 22) {

            header(
                icon: "location.fill",
                title: "وين مدينتك؟",
                text: "اختر مدينتك عشان نعرض لك مواقيت الصلاة"
            )

            if let cityError {

                Text(cityError)
                .speaks(cityError)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {

                if location.authorizationStatus == .denied
                    || location.authorizationStatus == .restricted {

                    mainButton(
                        "فتح الإعدادات",
                        icon: "gear"
                    ) {
                        openSettings()
                    }

                } else {

                    mainButton(
                        "استخدام موقعي",
                        icon: "location.fill",
                        loading: location.isLoading || resolving
                    ) {
                        cityError = nil
                        location.requestLocation()
                    }
                }

                secondButton("اختيار مدينة يدوياً") {

                    cityError = nil
                    showCities = true
                }
                .disabled(location.isLoading || resolving)

                secondButton("لاحقاً") {

                    cityError = nil
                    step = .notifications
                }
                .disabled(location.isLoading || resolving)
            }
        }
    }

    // MARK: - Notifications Page

    private var notificationsPage: some View {

        VStack(spacing: 22) {

            header(
                icon: "bell.badge.fill",
                title: "التنبيهات",
                text: "نرسل لك تنبيه أول ما يدخل وقت الصلاة"
            )

            VStack(spacing: 12) {

                switch notificationStatus {

                case .authorized, .provisional, .ephemeral:

                    statusLabel(
                        "التنبيهات مفعّلة",
                        ok: true
                    )

                    mainButton(
                        "التالي",
                        icon: "chevron.backward"
                    ) {
                        step = .watch
                    }

                case .denied:

                    statusLabel(
                        "التنبيهات مقفلة",
                        ok: false
                    )

                    mainButton(
                        "فتح الإعدادات",
                        icon: "gear"
                    ) {
                        openSettings()
                    }

                    secondButton("لاحقاً") {
                        step = .watch
                    }

                default:

                    mainButton(
                        "السماح بالتنبيهات",
                        icon: "bell.fill"
                    ) {

                        Task {

                            _ = await AppNotifications
                                .shared.requestPermission()

                            notificationStatus =
                                await AppNotifications
                                    .shared.status()

                            step = .watch
                        }
                    }

                    secondButton("لاحقاً") {
                        step = .watch
                    }
                }
            }
        }
    }

    // MARK: - Apple Watch Page

    private var watchPage: some View {

        VStack(spacing: 22) {

            header(
                icon: "applewatch",
                title: "اربط ساعتك",
                text: watchText
            )

            if checkedOnce || sync.isConnected {

                statusLabel(
                    sync.isConnected
                        ? "الساعة مربوطة"
                        : "الساعة ما ردّت",
                    ok: sync.isConnected
                )
            }

            VStack(spacing: 12) {

                if sync.isConnected {

                    mainButton(
                        "ابدأ",
                        icon: "checkmark"
                    ) {
                        done = true
                    }

                } else {

                    if sync.isPaired && sync.isWatchAppInstalled {

                        mainButton(
                            "تحقق من الاتصال",
                            icon: "arrow.triangle.2.circlepath",
                            loading: checking
                        ) {
                            Task {
                                await check()
                            }
                        }

                    } else {

                        mainButton(
                            "فتح تطبيق Watch",
                            icon: "applewatch"
                        ) {
                            openWatchApp()
                        }
                    }

                    secondButton("لاحقاً") {
                        done = true
                    }
                }
            }
        }
    }

    // MARK: - Watch Description

    private var watchText: String {

        if sync.isConnected {
            return "كل شي جاهز، بنذكّرك بالصلاة على ساعتك"
        }

        if !sync.isPaired {
            return "ما فيه ساعة مربوطة بجوالك. اربطها من تطبيق Watch وارجع هنا"
        }

        if !sync.isWatchAppInstalled {
            return "ثبّت تطبيق وذكّر على ساعتك من تطبيق Watch في الجوال"
        }

        return "افتح تطبيق وذكّر على ساعتك، وبعدها اضغط تحقق"
    }

    // MARK: - Voice

    private var voiceLines: [String] {
        switch step {
        case .voice:
            return ["voice_question", "voice_hint", "voice_yes", "voice_no"]

        case .welcome:
            return ["app_name", "ob_with_you", "ob_tagline", "ob_start"]

        case .location:
            return ["ob_step1", "ob_where_city", "ob_choose_city",
                    "ios_use_location", "ios_choose_manual", "ob_later"]

        case .notifications:
            var lines = ["ob_step2", "ob_notifications", "ob_notif_desc"]
            switch notificationStatus {
            case .authorized, .provisional, .ephemeral: lines.append("ob_notif_on")
            case .denied: lines.append("ob_notif_off")
            default: lines.append("ob_allow_notif")
            }
            return lines + ["ob_later"]

        case .watch:
            var lines = ["ob_step3", "ob_link_watch"]
            if sync.isConnected {
                lines += ["ob_watch_linked", "ob_all_ready"]
            } else {
                if checkedOnce { lines.append("ob_watch_no_reply") }
                if !sync.isPaired {
                    lines.append("ob_no_watch")
                } else if !sync.isWatchAppInstalled {
                    lines.append("ob_install")
                } else {
                    lines.append("ob_open_then_check")
                }
                lines += ["ob_check", "ob_open_watch"]
            }
            return lines
        }
    }

    // MARK: - Pagination

    private var dots: some View {

        HStack(spacing: 8) {

            ForEach(
                [Step.location, .notifications, .watch],
                id: \.self
            ) { item in

                Capsule()
                    .fill(
                        item == step
                            ? gold
                            : Color.white.opacity(0.3)
                    )
                    .frame(
                        width: item == step ? 22 : 8,
                        height: 8
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "الخطوة \(stepNumber) من ٣"
        )
    }

    private var stepNumber: Int {

        switch step {
        case .welcome, .voice, .location: 1
        case .notifications: 2
        case .watch: 3
        }
    }

    // MARK: - Page Header

    private func header(
        icon: String,
        title: String,
        text: String
    ) -> some View {

        VStack(spacing: 14) {

            Image(systemName: icon)
                .font(.system(size: 56))
                .foregroundStyle(gold)
                .frame(height: 70)
                .accessibilityHidden(true)

            Text(LocalizedStringKey(title))
            .speaks(title)
                .font(
                    .custom(
                        "GeezaPro-Bold",
                        size: 30,
                        relativeTo: .title
                    )
                )
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(LocalizedStringKey(text))
            .speaks(text)
                .font(.title3)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
    }

    // MARK: - Status Label

    private func statusLabel(
        _ text: String,
        ok: Bool
    ) -> some View {

        Label(
            LocalizedStringKey(text),
            systemImage: ok
                ? "checkmark.circle.fill"
                : "exclamationmark.circle.fill"
        )
        .speaks(text)
        .font(.headline)
        .foregroundStyle(
            ok ? Color.green : Color.orange
        )
    }

    // MARK: - Primary Button

    private func mainButton(
        _ title: String,
        icon: String?,
        loading: Bool = false,
        action: @escaping () -> Void
    ) -> some View {

        Button(action: {
            PhoneVoice.play(PhoneVoice.line(title))
            action()
        }) {

            HStack(spacing: 8) {

                if loading {

                    ProgressView()
                        .tint(.black)

                } else {

                    if let icon {
                        Image(systemName: icon)
                            .accessibilityHidden(true)
                    }

                    Text(LocalizedStringKey(title))
                        .multilineTextAlignment(.center)
                }
            }
            .font(.title3.weight(.semibold))
            .frame(
                maxWidth: .infinity,
                minHeight: 56
            )
        }
        .buttonStyle(.glassProminent)
        .tint(gold)
        .foregroundStyle(.black)
        .disabled(loading)
        // The title is hidden while loading, so VoiceOver keeps it here.
        .accessibilityLabel(Text(LocalizedStringKey(title)))
        .accessibilityValue(
            loading
                ? Text("جارٍ التحميل")
                : Text(verbatim: "")
        )
    }

    // MARK: - Secondary Button

    private func secondButton(
        _ title: String,
        action: @escaping () -> Void
    ) -> some View {

        Button(action: {
            PhoneVoice.play(PhoneVoice.line(title))
            action()
        }) {

            Text(LocalizedStringKey(title))
                .font(.title3)
                .frame(
                    maxWidth: .infinity,
                    minHeight: 50
                )
        }
        .buttonStyle(.glass)
        .foregroundStyle(.white)
    }

    // MARK: - Resolve Current City

    private func resolveCity(
        _ point: CLLocation
    ) async {

        guard !resolving else { return }

        resolving = true

        defer {
            resolving = false
        }

        do {

            let city = try await CityResolver()
                .resolveCity(from: point)

            guard step == .location else { return }

            lastLocated = city.id
            choice = SettingsKeys.automatic

            cityError = nil
            step = .notifications

        } catch {

            cityError =
                (error as? CityResolverError)?.errorDescription
                ?? String(localized: "تعذر تحديد مدينتك. اخترها يدوياً.")
        }
    }

    // MARK: - Check Watch Connection

    private func check() async {

        guard !checking else { return }

        checking = true

        let connected = await sync.checkConnection()

        checking = false
        checkedOnce = true

        announce(
            sync.isConnected
                ? String(localized: "الساعة مربوطة")
                : String(localized: "الساعة ما ردّت")
        )

        if connected {
            AppNotifications.shared.watchConnected()
        }
    }

    // MARK: - Open iPhone Settings

    private func openSettings() {

        if let url = URL(
            string: UIApplication.openSettingsURLString
        ) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Open Watch App

    private func openWatchApp() {

        if let url = URL(string: "itms-watchs://") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Preview

#Preview("Welcome Page") {
    OnboardingView()
}
