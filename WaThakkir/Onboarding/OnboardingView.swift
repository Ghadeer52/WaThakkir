import SwiftUI
import UIKit
import CoreLocation
import UserNotifications

struct OnboardingView: View {

    @Environment(\.scenePhase) private var phase

    @AppStorage(SettingsKeys.cityChoice) private var choice = ""
    @AppStorage(SettingsKeys.lastLocatedCity) private var lastLocated = ""
    @AppStorage(SettingsKeys.onboardingDone) private var done = false

    @StateObject private var location = LocationService()
    private let sync = PhoneSync.shared

    @State private var step = Step.location
    @State private var showCities = false
    @State private var resolving = false
    @State private var cityError: String?
    @State private var notificationStatus = UNAuthorizationStatus.notDetermined
    @State private var checking = false
    @State private var checkedOnce = false

    private let gold = Color(.appYellow)

    enum Step { case location, notifications, watch }

    var body: some View {
        ZStack {
            SkyBackground(palette: .isha)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                dots
                    .padding(.top, 24)

                Spacer()

                switch step {
                case .location: locationPage
                case .notifications: notificationsPage
                case .watch: watchPage
                }

                Spacer()
            }
            .padding(.horizontal, 28)
            .animation(.easeInOut, value: step)
        }
        .sheet(isPresented: $showCities) {
            CityPickerView(selectedCityID: choice) { city in
                choice = city.id
                cityError = nil
                step = .notifications
            }
            .environment(\.layoutDirection, .rightToLeft)
            .preferredColorScheme(.dark)
        }
        .onChange(of: location.location) { _, point in
            guard let point, step == .location else { return }
            Task { await resolveCity(point) }
        }
        .onChange(of: location.errorMessage) { _, error in
            if error != nil { cityError = error }
        }
        .onChange(of: sync.isReachable) { _, reachable in
            if reachable && step == .watch { Task { await check() } }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active {
                sync.refreshState()
                Task { notificationStatus = await AppNotifications.shared.status() }
            }
        }
        .task {
            sync.refreshState()
            notificationStatus = await AppNotifications.shared.status()
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    // MARK: - Pages

    private var locationPage: some View {
        VStack(spacing: 22) {
            header(
                icon: "location.fill",
                title: "وين مدينتك؟",
                text: "نحتاج مدينتك عشان نحسب أوقات الصلاة"
            )

            if let cityError {
                Text(cityError)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {
                if location.authorizationStatus == .denied || location.authorizationStatus == .restricted {
                    mainButton("فتح الإعدادات", icon: "gear") { openSettings() }
                } else {
                    mainButton("استخدام موقعي", icon: "location.fill", loading: location.isLoading || resolving) {
                        cityError = nil
                        location.requestLocation()
                    }
                }

                secondButton("اختيار مدينة يدوياً") { showCities = true }
            }
        }
    }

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
                    statusLabel("التنبيهات مفعّلة", ok: true)
                    mainButton("التالي", icon: "chevron.backward") { step = .watch }
                case .denied:
                    statusLabel("التنبيهات مقفلة", ok: false)
                    mainButton("فتح الإعدادات", icon: "gear") { openSettings() }
                    secondButton("لاحقاً") { step = .watch }
                default:
                    mainButton("السماح بالتنبيهات", icon: "bell.fill") {
                        Task {
                            await AppNotifications.shared.requestPermission()
                            notificationStatus = await AppNotifications.shared.status()
                            step = .watch
                        }
                    }
                    secondButton("لاحقاً") { step = .watch }
                }
            }
        }
    }

    private var watchPage: some View {
        VStack(spacing: 22) {
            header(
                icon: "applewatch",
                title: "اربط ساعتك",
                text: watchText
            )

            if checkedOnce || sync.isConnected {
                statusLabel(
                    sync.isConnected ? "الساعة مربوطة" : "الساعة ما ردّت",
                    ok: sync.isConnected
                )
            }

            VStack(spacing: 12) {
                if sync.isConnected {
                    mainButton("ابدأ", icon: "checkmark") { done = true }
                } else {
                    if sync.isPaired && sync.isWatchAppInstalled {
                        mainButton("تحقق من الاتصال", icon: "arrow.triangle.2.circlepath", loading: checking) {
                            Task { await check() }
                        }
                    } else if !sync.isPaired {
                        mainButton("فتح تطبيق Watch", icon: "applewatch") { openWatchApp() }
                    }
                    secondButton("لاحقاً") { done = true }
                }
            }
        }
    }

    private var watchText: String {
        if sync.isConnected { return "كل شي جاهز، بنذكّرك بالصلاة على ساعتك" }
        if !sync.isPaired { return "ما فيه ساعة مربوطة بجوالك. اربطها من تطبيق Watch وارجع هنا" }
        if !sync.isWatchAppInstalled { return "ثبّت تطبيق وذكّر على ساعتك من تطبيق Watch في الجوال" }
        return "افتح تطبيق وذكّر على ساعتك، وبعدها اضغط تحقق"
    }

    // MARK: - Parts

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach([Step.location, .notifications, .watch], id: \.self) { item in
                Capsule()
                    .fill(item == step ? gold : .white.opacity(0.3))
                    .frame(width: item == step ? 22 : 8, height: 8)
            }
        }
    }

    private func header(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 56))
                .foregroundStyle(gold)
                .frame(height: 70)

            Text(title)
                .font(.custom("GeezaPro-Bold", size: 30))

            Text(text)
                .font(.title3)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
    }

    private func statusLabel(_ text: String, ok: Bool) -> some View {
        Label(text, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
            .font(.headline)
            .foregroundStyle(ok ? .green : .orange)
    }

    private func mainButton(_ title: String, icon: String, loading: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                if loading {
                    ProgressView().tint(.black)
                } else {
                    Image(systemName: icon)
                    Text(title)
                }
            }
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.glassProminent)
        .tint(gold)
        .foregroundStyle(.black)
        .disabled(loading)
    }

    private func secondButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.glass)
        .foregroundStyle(.white)
    }

    // MARK: - Actions

    private func resolveCity(_ point: CLLocation) async {
        resolving = true
        defer { resolving = false }
        do {
            let city = try await CityResolver().resolveCity(from: point)
            lastLocated = city.id
            choice = SettingsKeys.automatic
            step = .notifications
        } catch {
            cityError = (error as? CityResolverError)?.errorDescription
                ?? "تعذر تحديد مدينتك. اخترها يدوياً."
        }
    }

    private func check() async {
        checking = true
        let connected = await sync.checkConnection()
        checking = false
        checkedOnce = true
        if connected { AppNotifications.shared.watchConnected() }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func openWatchApp() {
        if let url = URL(string: "itms-watchs://") {
            UIApplication.shared.open(url)
        }
    }
}

#Preview {
    OnboardingView()
}
