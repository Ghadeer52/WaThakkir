import SwiftUI
import UIKit
import Accessibility
import CoreLocation
import UserNotifications
import Combine
import Observation

// MARK: - Watch Settings View Model

@MainActor
@Observable
private final class WatchSettingsViewModel {

    enum VerificationState {
        case idle
        case checking
        case successful
        case failed
    }

    private(set) var state: VerificationState = .idle

    private(set) var lastSuccessfulCheck: Date?

    private(set) var reminderScheduled = false

    private(set) var schedulingReminder = false

    private(set) var reminderError: String?

    private let sync = PhoneSync.shared

    private let language = DemoLanguage.shared

    private let lastCheckKey =
        "WaThakkir.lastSuccessfulWatchCheck"

    private let reminderID =
        "WaThakkir.watchConnectionReminder"

    // MARK: - Initialization

    init() {

        lastSuccessfulCheck =
            UserDefaults.standard.object(
                forKey: lastCheckKey
            ) as? Date
    }

    // MARK: - Watch Availability

    var isPaired: Bool {
        sync.isPaired
    }

    var isInstalled: Bool {
        sync.isWatchAppInstalled
    }

    var canVerify: Bool {
        isPaired && isInstalled
    }

    var verified: Bool {

        canVerify &&
        sync.isConnected &&
        sync.isReachable &&
        state != .failed &&
        state != .checking
    }

    // MARK: - Watch Status

    var statusTitle: String {

        if !isPaired {

            return language.text(
                "غير مقترنة",
                "Not Paired"
            )
        }

        if !isInstalled {

            return language.text(
                "التطبيق غير مثبّت",
                "App Not Installed"
            )
        }

        if state == .checking {

            return language.text(
                "جارٍ التحقق",
                "Checking"
            )
        }

        if verified {

            return language.text(
                "متصلة",
                "Connected"
            )
        }

        if state == .failed {

            return language.text(
                "تعذّر الاتصال",
                "Unable to Connect"
            )
        }

        return language.text(
            "بانتظار التحقق",
            "Check Connection"
        )
    }

    var statusColor: Color {

        if !canVerify {
            return .secondary
        }

        if verified {
            return .green
        }

        if state == .failed {
            return .orange
        }

        return Color(.appYellow)
    }

    var statusSymbol: String {

        if !canVerify {
            return "minus.circle.fill"
        }

        if verified {
            return "checkmark.circle.fill"
        }

        if state == .failed {
            return "exclamationmark.circle.fill"
        }

        return "clock.fill"
    }

    var explanation: String {

        if !isPaired {

            return language.text(
                "اربط ساعتك بجهازك من تطبيق Watch.",
                "Pair your Apple Watch using the Watch app."
            )
        }

        if !isInstalled {

            return language.text(
                "ثبّت تطبيق وَذَكِّرْ على ساعتك من تطبيق Watch.",
                "Install وَذَكِّرْ on your Apple Watch using the Watch app."
            )
        }

        if state == .checking {

            return language.text(
                "جارٍ التحقق من الاتصال…",
                "Checking your watch connection…"
            )
        }

        if state == .failed {

            return language.text(
                "تأكد أن ساعتك قريبة، وافتح تطبيق وَذَكِّرْ عليها.",
                "Keep your watch nearby and open وَذَكِّرْ on it."
            )
        }

        if verified {

            return language.text(
                "تم الاتصال بالساعة",
                "Watch connection verified."
            )
        }

        return language.text(
            "افتح تطبيق وَذَكِّرْ على ساعتك للتحقق من الاتصال.",
            "Open وَذَكِّرْ on your watch to check the connection."
        )
    }

    // MARK: - Refresh Status

    func refresh() async {

        sync.refreshState()

        if !canVerify {
            state = .idle
        }

        let requests = await UNUserNotificationCenter
            .current()
            .pendingNotificationRequests()

        reminderScheduled = requests.contains {
            $0.identifier == reminderID
        }
    }

    // MARK: - Verify and Synchronize

    func verify() async {

        guard state != .checking,
              !schedulingReminder
        else {
            return
        }

        sync.refreshState()

        guard canVerify else {

            state = .idle

            return
        }

        state = .checking

        reminderError = nil

        let answered = await sync.checkConnection()

        if answered {

            let now = Date()

            lastSuccessfulCheck = now

            UserDefaults.standard.set(
                now,
                forKey: lastCheckKey
            )

            state = .successful

            cancelReminder()

            AccessibilityNotification.Announcement(
                language.text(
                    "تم الاتصال بالساعة",
                    "Watch connection verified."
                )
            ).post()

        } else {

            state = .failed

            AccessibilityNotification.Announcement(
                language.text(
                    "لم نتمكن من الاتصال بالساعة",
                    "Unable to connect to your watch."
                )
            ).post()
        }
    }

    // MARK: - Watch Reminder

    func scheduleReminder() async {

        guard !schedulingReminder,
              !reminderScheduled,
              state == .failed
        else {
            return
        }

        schedulingReminder = true

        reminderError = nil

        defer {
            schedulingReminder = false
        }

        let center = UNUserNotificationCenter.current()

        var settings = await center.notificationSettings()

        if settings.authorizationStatus == .notDetermined {

            do {

                _ = try await center.requestAuthorization(
                    options: [.alert, .sound]
                )

                settings = await center.notificationSettings()

            } catch {

                reminderError = language.text(
                    "تعذّر تفعيل التنبيهات",
                    "Unable to enable notifications."
                )

                return
            }
        }

        guard settings.authorizationStatus == .authorized ||
              settings.authorizationStatus == .provisional ||
              settings.authorizationStatus == .ephemeral
        else {

            reminderError = language.text(
                "فعّل التنبيهات من إعدادات الجهاز.",
                "Enable notifications in your device settings."
            )

            return
        }

        let content = UNMutableNotificationContent()

        content.title = language.text(
            "تذكير بالساعة",
            "Apple Watch Reminder"
        )

        content.body = language.text(
            "تأكد من اتصال ساعتك وافتح تطبيق وَذَكِّرْ عليها.",
            "Check your watch connection and open وَذَكِّرْ on it."
        )

        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: 600,
            repeats: false
        )

        let request = UNNotificationRequest(
            identifier: reminderID,
            content: content,
            trigger: trigger
        )

        do {

            try await center.add(request)

            reminderScheduled = true

            AccessibilityNotification.Announcement(
                language.text(
                    "سنذكّرك بعد عشر دقائق",
                    "We'll remind you in ten minutes."
                )
            ).post()

        } catch {

            reminderError = language.text(
                "تعذّر حفظ التذكير",
                "Unable to schedule the reminder."
            )
        }
    }

    // MARK: - Cancel Reminder

    func cancelReminder() {

        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(
                withIdentifiers: [reminderID]
            )

        reminderScheduled = false

        reminderError = nil
    }
}

// MARK: - Settings Sheet

@MainActor
struct SettingsSheet: View {

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.scenePhase)
    private var phase

    @Environment(TutorialViewModel.self)
    private var tutorial: TutorialViewModel?

    // MARK: - Language

    private let language = DemoLanguage.shared

    // MARK: - Navigation

    var focusWatch: Bool = false

    // MARK: - View Models

    @State private var vm = SettingsViewModel()

    @State private var watch =
        WatchSettingsViewModel()

    // MARK: - Services

    @StateObject private var location =
        LocationService()

    private let sync = PhoneSync.shared

    // MARK: - Interface State

    @State private var showCities = false

    @State private var showDiscard = false

    @State private var showNotificationAlert = false

    @State private var resolving = false

    @State private var cityError: String?

    @State private var requestingNotifications = false

    @State private var saving = false

    @State private var locationRequestID: UUID?

    @State private var notificationStatus =
        UNAuthorizationStatus.notDetermined

    @State private var replayAfterClosing = false

    // MARK: - Tutorial

    @State private var tutorialFrames:
        [TutorialStep: CGRect] = [:]

    // MARK: - Colors

    private let gold = Color(.appYellow)

    // MARK: - Dynamic Type

    @Environment(\.dynamicTypeSize)
    private var typeSize

    @ScaledMetric(relativeTo: .body)
    private var iconSize: CGFloat = 29

    // MARK: - Language Helper

    private func t(
        _ arabic: String,
        _ english: String
    ) -> String {

        language.text(arabic, english)
    }

    // MARK: - Display City

    private var displayCity: String {

        guard let city = vm.selectedCity else {

            return t(
                "اختر المدينة",
                "Choose a city"
            )
        }

        if language.isEnglish &&
            !city.nameEn.isEmpty {

            return city.nameEn
        }

        return city.nameAr
    }

    // MARK: - Tutorial Properties

    private var isTutorial: Bool {

        tutorial?.isSettingsTutorial == true
    }

    private var tutorialStep: TutorialStep? {

        isTutorial ? tutorial?.currentStep : nil
    }

    // MARK: - Main Interface

    /// The same key as PhoneVoice.enabledKey. Applies at once, without "save".
    @AppStorage(PhoneVoice.enabledKey)
    private var voiceOn = false

    /// True while changes are thrown away, so old values aren't read.
    @State private var discarding = false

    private var voiceSection: some View {
        Section {
            Toggle("القراءة الصوتية", isOn: $voiceOn)
                .tint(gold)
                .onChange(of: voiceOn) { _, on in
                    if on {
                        PhoneVoice.play(["voice_enabled", "voice_hint"])
                    } else {
                        PhoneVoice.stop()
                    }
                    sync.sendSoon()
                }
        }
    }

    var body: some View {

        NavigationStack {

            ScrollViewReader { proxy in

                Form {

                    voiceSection

                    locationSection

                    prayerSection

                    notificationSection

                    watchSection

                    replaySection
                }
                .formStyle(.grouped)
                // Pickers and steppers: read the new value.
                .onChange(of: vm.prayerPosture) { _, value in
                    guard !discarding else { return }
                    PhoneVoice.play(PhoneVoice.line("طريقة الصلاة") + PhoneVoice.line(value.title))
                }
                .onChange(of: vm.calendarType) { _, value in
                    guard !discarding else { return }
                    PhoneVoice.play(PhoneVoice.line("نوع التاريخ") + PhoneVoice.line(value.title))
                }
                .onChange(of: vm.snoozeMinutes) { _, value in
                    guard !discarding else { return }
                    PhoneVoice.play(["set_remind_after", "min_\(value)"])
                }
                // Dialogs: read the title and message when they open.
                .onChange(of: showDiscard) { _, shown in
                    if shown {
                        PhoneVoice.play(
                            PhoneVoice.line(t("حفظ التغييرات؟", "Save Changes?"))
                            + PhoneVoice.line(t("لديك تغييرات لم يتم حفظها، هل تود حفظها قبل الخروج؟", ""))
                        )
                    }
                }
                .onChange(of: showNotificationAlert) { _, shown in
                    if shown {
                        PhoneVoice.play(
                            PhoneVoice.line(t("التنبيهات غير مفعّلة", "Notifications Are Off"))
                            + PhoneVoice.line(t("تم حفظ وقت التذكير. فعّل التنبيهات من إعدادات الجهاز لتصلك تنبيهات الصلاة والتذكيرات.", ""))
                        )
                    }
                }

                .navigationTitle(
                    t("الإعدادات", "Settings")
                )

                .navigationBarTitleDisplayMode(.inline)

                // MARK: Initial Setup

                .task {

                    sync.refreshState()

                    if focusWatch && !isTutorial {

                        await Task.yield()

                        proxy.scrollTo(
                            TutorialStep.watchConnection,
                            anchor: .center
                        )
                    }

                    await refreshNotificationStatus()

                    await watch.refresh()
                }

                // MARK: Tutorial Scrolling

                .task(id: tutorialStep) {

                    guard let step = tutorialStep,
                          step != .saveSettings
                    else {
                        return
                    }

                    await Task.yield()

                    guard !Task.isCancelled else {
                        return
                    }

                    proxy.scrollTo(
                        step,
                        anchor: .center
                    )
                }

                // MARK: Explicit Location Request

                .task(id: locationRequestID) {

                    guard let requestID = locationRequestID
                    else {
                        return
                    }

                    await detectLocation(
                        requestID: requestID
                    )
                }

                // MARK: Returning to App

                .onChange(of: phase) { _, newPhase in

                    if newPhase == .active {

                        Task {

                            await refreshNotificationStatus()

                            await watch.refresh()
                        }
                    }
                }

                // MARK: Toolbar

                .toolbar {

                    ToolbarItem(placement: .principal) {
                        Text(t("الإعدادات", "Settings"))
                            .font(.headline)
                            .speaks(t("الإعدادات", "Settings"))
                    }


                    ToolbarItem(
                        placement: .cancellationAction
                    ) {

                        Button {
                            PhoneVoice.play(PhoneVoice.line("إغلاق"))


                            close()

                        } label: {

                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel(
                            Text(t("إغلاق", "Close"))
                        )
                        .disabled(saving)
                    }

                    ToolbarItem(
                        placement: .confirmationAction
                    ) {

                        Button {
                            PhoneVoice.play(PhoneVoice.line("حفظ التغييرات"))


                            saveSettings()

                        } label: {

                            if saving {

                                ProgressView()
                                    .tint(.white)

                            } else {

                                Image(systemName: "checkmark")
                                    .foregroundStyle(.white)
                                    .frame(
                                        width: 28,
                                        height: 28
                                    )
                                    .onGeometryChange(
                                        for: CGRect.self
                                    ) { geometry in

                                        geometry.frame(
                                            in: .global
                                        )

                                    } action: { frame in

                                        tutorialFrames[
                                            .saveSettings
                                        ] = frame
                                    }
                            }
                        }
                        .buttonStyle(.glassProminent)
                        .tint(gold)
                        .accessibilityLabel(
                            Text(
                                t(
                                    "حفظ التغييرات",
                                    "Save Changes"
                                )
                            )
                        )
                        .disabled(
                            saving ||
                            resolving ||
                            location.isLoading ||
                            locationRequestID != nil ||
                            requestingNotifications
                        )
                    }
                }

                // MARK: Unsaved Changes

                .confirmationDialog(
                    t(
                        "حفظ التغييرات؟",
                        "Save Changes?"
                    ),
                    isPresented: $showDiscard,
                    titleVisibility: .visible
                ) {

                    Button(
                        t(
                            "حفظ التغييرات",
                            "Save Changes"
                        )
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t(
                            "حفظ التغييرات",
                            "Save Changes"
                        )))


                        saveSettings()
                    }
                    .disabled(
                        resolving ||
                        location.isLoading ||
                        locationRequestID != nil ||
                        requestingNotifications
                    )

                    Button(
                        t(
                            "تجاهل التغييرات",
                            "Discard Changes"
                        ),
                        role: .destructive
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t(
                            "تجاهل التغييرات",
                            "Discard Changes"
                        )))


                        discardSettings()
                    }

                    Button(
                        t(
                            "متابعة التعديل",
                            "Keep Editing"
                        ),
                        role: .cancel
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t(
                            "متابعة التعديل",
                            "Keep Editing"
                        )))


                        replayAfterClosing = false
                    }

                } message: {

                    Text(
                        t(
                            "لديك تغييرات لم يتم حفظها، هل تود حفظها قبل الخروج؟",
                            "You have unsaved changes. Would you like to save them before leaving?"
                        )
                    )
                }

                // MARK: Notification Permission

                .alert(
                    t(
                        "التنبيهات غير مفعّلة",
                        "Notifications Are Off"
                    ),
                    isPresented: $showNotificationAlert
                ) {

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


                        AppNotifications.shared
                            .openNotificationSettings()

                        finishClosing()
                    }

                    Button(
                        t("لاحقاً", "Later"),
                        role: .cancel
                    ) {
                        PhoneVoice.play(PhoneVoice.line(t("لاحقاً", "Later")))


                        finishClosing()
                    }

                } message: {

                    Text(
                        t(
                            "تم حفظ وقت التذكير. فعّل التنبيهات من إعدادات الجهاز لتصلك تنبيهات الصلاة والتذكيرات.",
                            "Your reminder time has been saved. Enable notifications to receive prayer alerts and reminders."
                        )
                    )
                }
            }
        }

        // MARK: Tutorial Protection

        .allowsHitTesting(!isTutorial)
        .accessibilityHidden(isTutorial)

        // MARK: Tutorial Overlay

        .overlay {

            if let tutorial,
               tutorial.isSettingsTutorial {

                settingsTutorialOverlay(
                    tutorial: tutorial
                )
            }
        }

        // MARK: Swipe Dismiss Protection

        .background(

            SwipeDismissAttempt {

                if vm.hasChanges &&
                    !saving &&
                    !isTutorial {

                    replayAfterClosing = false

                    showDiscard = true
                }
            }
        )
        .interactiveDismissDisabled(
            vm.hasChanges ||
            saving ||
            isTutorial
        )

        // MARK: VoiceOver

        .onChange(of: cityError) { _, error in

            if let error {

                AccessibilityNotification.Announcement(
                    error
                ).post()
            }
        }

        // MARK: City Picker

        .sheet(isPresented: $showCities) {

            CityPickerView(
                selectedCityID: vm.selectedCityID
            ) { city in

                cancelLocationRequest()

                cityError = nil

                vm.selectCity(city.id)

                showCities = false
            }
            .demoLanguageEnvironment(language)
            .preferredColorScheme(.dark)
        }

        // MARK: Language

        .demoLanguageEnvironment(language)
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
    }

    // MARK: - Location Section

    private var locationSection: some View {

        Section {

            Toggle(
                isOn: Binding(
                    get: {

                        vm.useAutoLocation
                    },
                    set: { isOn in

                        PhoneVoice.play(["set_auto"])

                        if isOn {

                            beginLocationRequest()

                        } else {

                            cancelLocationRequest()

                            vm.useAutoLocation = false

                            cityError = nil
                        }
                    }
                )
            ) {

                row(
                    t(
                        "تحديد الموقع تلقائياً",
                        "Automatic Location"
                    ),
                    icon: "location.fill",
                    color: .blue
                )
            }
            .tint(gold)
            .disabled(
                resolving ||
                location.isLoading ||
                locationRequestID != nil
            )
            .settingsTutorialTarget(
                .automaticLocation,
                frames: $tutorialFrames
            )

            // MARK: Current City

            if resolving ||
                location.isLoading ||
                locationRequestID != nil {

                LabeledContent {

                    ProgressView()

                } label: {

                    row(
                        t("المدينة", "City"),
                        icon: "building.2.fill",
                        color: .indigo
                    )
                }

            } else if vm.useAutoLocation {

                LabeledContent {

                    Text(displayCity)
                    .speaks(displayCity)
                        .foregroundStyle(.secondary)

                } label: {

                    row(
                        t("المدينة", "City"),
                        icon: "building.2.fill",
                        color: .indigo
                    )
                }

                Button {
                    PhoneVoice.play(PhoneVoice.line(t(
                            "تحديث موقعي الحالي",
                            "Update My Location"
                        )))


                    beginLocationRequest()

                } label: {

                    Label(
                        t(
                            "تحديث موقعي الحالي",
                            "Update My Location"
                        ),
                        systemImage: "arrow.clockwise"
                    )
                    .foregroundStyle(gold)
                }
                .settingsTutorialTarget(
                    .refreshLocation,
                    frames: $tutorialFrames
                )

            } else {

                Button {
                    PhoneVoice.play(PhoneVoice.line("المدينة") + PhoneVoice.line(displayCity))


                    cityError = nil

                    showCities = true

                } label: {

                    LabeledContent {

                        HStack(spacing: 6) {

                            Text(displayCity)
                                .foregroundStyle(.secondary)

                            Image(
                                systemName: "chevron.forward"
                            )
                            .font(
                                .footnote.weight(.semibold)
                            )
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                        }

                    } label: {

                        row(
                            t("المدينة", "City"),
                            icon: "building.2.fill",
                            color: .indigo,
                            tapToRead: false
                        )
                    }
                }
                .foregroundStyle(.primary)
                .settingsTutorialTarget(
                    .manualLocation,
                    frames: $tutorialFrames
                )
            }

            if cityError != nil &&
                location.authorizationStatus == .denied {

                Button(
                    t(
                        "فتح إعدادات الجهاز",
                        "Open Device Settings"
                    )
                ) {
                    PhoneVoice.play(PhoneVoice.line(t(
                        "فتح إعدادات الجهاز",
                        "Open Device Settings"
                    )))


                    openSettings()
                }
                .foregroundStyle(gold)
            }

        } header: {

            Text(t("الموقع", "Location"))
            .speaks(t("الموقع", "Location"))

        } footer: {

            if let cityError {

                Text(cityError)
                .speaks(cityError)
                    .foregroundStyle(.orange)

            } else {

                Text(
                    vm.useAutoLocation
                    ? t(
                        "نحتفظ بآخر مدينة تم تحديدها. يمكنك تحديث موقعك عند الانتقال إلى مدينة أخرى.",
                        "Your last detected city is saved. Update your location when you move to another city."
                    )
                    : t(
                        "تُعرض مواقيت الصلاة حسب المدينة المختارة.",
                        "Prayer times are based on your selected city."
                    )
                )
                .speaks(vm.useAutoLocation
                    ? t(
                        "نحتفظ بآخر مدينة تم تحديدها. يمكنك تحديث موقعك عند الانتقال إلى مدينة أخرى.",
                        "Your last detected city is saved. Update your location when you move to another city."
                    )
                    : t(
                        "تُعرض مواقيت الصلاة حسب المدينة المختارة.",
                        "Prayer times are based on your selected city."
                    ))
            }
        }
    }

    // MARK: - Prayer Section

    private var prayerSection: some View {

        Section {

            Picker(selection: $vm.prayerPosture) {

                ForEach(PrayerPosture.allCases) { posture in

                    Text(
                        posture == .standing
                        ? t("واقف", "Standing")
                        : t("جالس", "Sitting")
                    )
                    .tag(posture)
                }

            } label: {

                row(
                    t(
                        "طريقة الصلاة",
                        "Prayer Posture"
                    ),
                    icon: "figure.stand",
                    color: .teal,
                    tapToRead: false
                )
            }
            .settingsTutorialTarget(
                .prayerPosture,
                frames: $tutorialFrames
            )

            Picker(selection: $vm.calendarType) {

                ForEach(PrayerCalendarType.allCases) { type in

                    Text(calendarTitle(type))
                        .tag(type)
                }

            } label: {

                row(
                    t(
                        "نوع التاريخ",
                        "Calendar"
                    ),
                    icon: "calendar",
                    color: .purple,
                    tapToRead: false
                )
            }
            .settingsTutorialTarget(
                .calendarType,
                frames: $tutorialFrames
            )

        } header: {

            Text(t("الصلاة", "Prayer"))
            .speaks(t("الصلاة", "Prayer"))
        }
    }

    // MARK: - Calendar Titles

    private func calendarTitle(
        _ type: PrayerCalendarType
    ) -> String {

        switch type {

        case .hijri:

            return t("هجري", "Hijri")

        case .gregorian:

            return t("ميلادي", "Gregorian")

        case .system:

            return t(
                "حسب إعدادات الجهاز",
                "Device Default"
            )
        }
    }

    // MARK: - Notification Section

    private var notificationSection: some View {

        Section {

            LabeledContent {

                if requestingNotifications {

                    ProgressView()

                } else {

                    Text(notificationStatusText)
                    .speaks(notificationStatusText)
                        .font(.subheadline)
                        .foregroundStyle(
                            notificationsEnabled
                            ? Color.green
                            : Color.secondary
                        )
                }

            } label: {

                row(
                    t(
                        "التنبيهات",
                        "Notifications"
                    ),
                    icon: "bell.badge.fill",
                    color: .orange
                )
            }

            if !notificationsEnabled {

                Button {
                    PhoneVoice.play(PhoneVoice.line(notificationStatus == .denied
                        ? t(
                            "فتح إعدادات التنبيهات",
                            "Open Notification Settings"
                        )
                        : t(
                            "تفعيل التنبيهات",
                            "Enable Notifications"
                        )))


                    enableNotifications()

                } label: {

                    Text(
                        notificationStatus == .denied
                        ? t(
                            "فتح إعدادات التنبيهات",
                            "Open Notification Settings"
                        )
                        : t(
                            "تفعيل التنبيهات",
                            "Enable Notifications"
                        )
                    )
                    .foregroundStyle(gold)
                }
                .disabled(requestingNotifications)
            }

            // MARK: Reminder Interval

            reminderLayout {

                row(
                    t(
                        "ذكّرني بعد",
                        "Remind Me After"
                    ),
                    icon: "bell.fill",
                    color: .red
                )
                .lineLimit(
                    typeSize.isAccessibilitySize ? nil : 1
                )
                .accessibilityHidden(true)

                if !typeSize.isAccessibilitySize {

                    Spacer()
                }

                Text(
                    language.isEnglish
                    ? "\(vm.snoozeMinutes) min"
                    : "\(language.digits(String(vm.snoozeMinutes))) د"
                )
                .speaks(language.isEnglish
                    ? "\(vm.snoozeMinutes) min"
                    : "\(language.digits(String(vm.snoozeMinutes))) د")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)

                Stepper(
                    "",
                    value: $vm.snoozeMinutes,
                    in: Snooze.range,
                    step: Snooze.step
                )
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel(
                    Text(
                        t(
                            "ذكّرني بعد",
                            "Remind Me After"
                        )
                    )
                )
                .accessibilityValue(
                    Text(
                        t(
                            "\(vm.snoozeMinutes) دقيقة",
                            "\(vm.snoozeMinutes) minutes"
                        )
                    )
                )
            }
            .settingsTutorialTarget(
                .reminders,
                frames: $tutorialFrames
            )

        } header: {

            Text(
                t(
                    "التنبيهات والتذكيرات",
                    "Notifications and Reminders"
                )
            )
            .speaks(t(
                    "التنبيهات والتذكيرات",
                    "Notifications and Reminders"
                ))

        } footer: {

            if notificationsEnabled {

                Text(
                    t(
                        "يصلك تنبيه عند دخول وقت الصلاة، ثم تذكير حسب المدة التي تختارها.",
                        "Receive an alert at prayer time, followed by a reminder after your chosen interval."
                    )
                )
                .speaks(t(
                        "يصلك تنبيه عند دخول وقت الصلاة، ثم تذكير حسب المدة التي تختارها.",
                        "Receive an alert at prayer time, followed by a reminder after your chosen interval."
                    ))

            } else {

                Text(
                    t(
                        "فعّل التنبيهات لتصلك مواقيت الصلاة والتذكيرات.",
                        "Enable notifications to receive prayer alerts and reminders."
                    )
                )
                .speaks(t(
                        "فعّل التنبيهات لتصلك مواقيت الصلاة والتذكيرات.",
                        "Enable notifications to receive prayer alerts and reminders."
                    ))
            }
        }
    }

    // MARK: - Apple Watch Section

    private var watchSection: some View {

        Section {

            VStack(
                alignment: .leading,
                spacing: 16
            ) {

                // MARK: Watch Identity

                watchHeader

                // MARK: Connection Details

                Text(watch.explanation)
                .speaks(watch.explanation)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(
                        horizontal: false,
                        vertical: true
                    )

                if let date = watch.lastSuccessfulCheck,
                   watch.canVerify {

                    HStack(spacing: 5) {

                        Text(
                            t(
                                "آخر اتصال ناجح",
                                "Last successful check"
                            )
                        )
                        .speaks(t(
                                "آخر اتصال ناجح",
                                "Last successful check"
                            ))

                        Text(date, style: .relative)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Divider()

                // MARK: Synchronization

                Button {
                    // Without a paired watch nothing changes, so say what to do.
                    PhoneVoice.play(PhoneVoice.line(
                        watch.canVerify ? watchButtonTitle : watch.explanation
                    ))


                    Task {

                        if watch.canVerify {

                            await watch.verify()

                        } else {

                            await watch.refresh()
                        }
                    }

                } label: {

                    HStack(spacing: 8) {

                        if watch.state == .checking {

                            ProgressView()
                                .tint(gold)

                        } else {

                            Image(
                                systemName: "arrow.triangle.2.circlepath"
                            )
                        }

                        Text(watchButtonTitle)
                            .font(.body.weight(.medium))
                    }
                    .foregroundStyle(gold)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(
                    watch.state == .checking ||
                    watch.schedulingReminder
                )

                // MARK: Optional Watch Reminder

                if watch.reminderScheduled {

                    Button {
                        PhoneVoice.play(PhoneVoice.line(t(
                                "إلغاء تذكير الساعة",
                                "Cancel Watch Reminder"
                            )))


                        watch.cancelReminder()

                    } label: {

                        Label(
                            t(
                                "إلغاء تذكير الساعة",
                                "Cancel Watch Reminder"
                            ),
                            systemImage: "bell.slash"
                        )
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)

                } else if watch.state == .failed {

                    Button {
                        PhoneVoice.play(PhoneVoice.line(t(
                                    "ذكّرني بعد ١٠ دقائق",
                                    "Remind Me in 10 Minutes"
                                )))


                        Task {

                            await watch.scheduleReminder()

                            await refreshNotificationStatus()
                        }

                    } label: {

                        HStack {

                            if watch.schedulingReminder {

                                ProgressView()

                            } else {

                                Image(systemName: "bell")
                            }

                            Text(
                                t(
                                    "ذكّرني بعد ١٠ دقائق",
                                    "Remind Me in 10 Minutes"
                                )
                            )
                        }
                        .foregroundStyle(gold)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(watch.schedulingReminder)
                }

                if let error = watch.reminderError {

                    Text(error)
                    .speaks(error)
                        .font(.subheadline)
                        .foregroundStyle(.orange)

                    if notificationStatus == .denied {

                        Button(
                            t(
                                "فتح إعدادات التنبيهات",
                                "Open Notification Settings"
                            )
                        ) {
                            PhoneVoice.play(PhoneVoice.line(t(
                                "فتح إعدادات التنبيهات",
                                "Open Notification Settings"
                            )))


                            AppNotifications.shared
                                .openNotificationSettings()
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(gold)
                    }
                }
            }
            .padding(.vertical, 10)
            .settingsTutorialTarget(
                .watchConnection,
                frames: $tutorialFrames
            )

        } header: {

            Text(t("الساعة", "Watch"))
            .speaks(t("الساعة", "Watch"))

        } footer: {

            if watch.reminderScheduled {

                Text(
                    t(
                        "تم ضبط تذكير للتحقق من اتصال الساعة.",
                        "A reminder has been scheduled to check your watch."
                    )
                )
                .speaks(t(
                        "تم ضبط تذكير للتحقق من اتصال الساعة.",
                        "A reminder has been scheduled to check your watch."
                    ))
            }
        }
    }

    // MARK: - Watch Header

    private var watchHeader: some View {

        ViewThatFits(in: .horizontal) {

            HStack(spacing: 12) {

                watchIcon

                Text("Apple Watch")
                .speaks("Apple Watch")
                    .font(.headline)
                    .fixedSize()

                Spacer(minLength: 4)

                watchStatusBadge
                    .fixedSize()
            }

            VStack(
                alignment: .leading,
                spacing: 12
            ) {

                HStack(spacing: 12) {

                    watchIcon

                    Text("Apple Watch")
                    .speaks("Apple Watch")
                        .font(.headline)
                }

                watchStatusBadge
            }
        }
    }

    // MARK: - Watch Icon

    private var watchIcon: some View {

        ZStack {

            RoundedRectangle(
                cornerRadius: 15,
                style: .continuous
            )
            .fill(
                watch.statusColor.opacity(0.13)
            )
            .frame(
                width: 50,
                height: 50
            )

            Image(systemName: "applewatch")
                .font(
                    .system(
                        size: 29,
                        weight: .medium
                    )
                )
                .foregroundStyle(
                    watch.statusColor
                )
        }
        .accessibilityHidden(true)
    }

    // MARK: - Watch Status Badge

    private var watchStatusBadge: some View {

        HStack(spacing: 5) {

            Image(systemName: watch.statusSymbol)
                .font(.caption)
                .accessibilityHidden(true)

            Text(watch.statusTitle)
            .speaks(watch.statusTitle)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(watch.statusColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            watch.statusColor.opacity(0.13),
            in: Capsule()
        )
    }

    // MARK: - Watch Button Title

    private var watchButtonTitle: String {

        if !watch.canVerify {

            return t(
                "إعادة التحقق",
                "Check Again"
            )
        }

        if watch.state == .checking {

            return t(
                "جارٍ التحقق…",
                "Checking…"
            )
        }

        if watch.state == .failed {

            return t(
                "إعادة المحاولة",
                "Try Again"
            )
        }

        return t(
            "تحقّق وزامن",
            "Check & Sync"
        )
    }

    // MARK: - Replay Tutorial

    @ViewBuilder
    private var replaySection: some View {

        if tutorial != nil {

            Section {

                Button {
                    PhoneVoice.play(PhoneVoice.line(t(
                                "إعادة عرض شرح التطبيق",
                                "Replay App Tutorial"
                            )))


                    requestTutorialReplay()

                } label: {

                    HStack(spacing: 10) {

                        Image(
                            systemName: "arrow.counterclockwise"
                        )
                        .font(.body.weight(.medium))
                        .accessibilityHidden(true)

                        Text(
                            t(
                                "إعادة عرض شرح التطبيق",
                                "Replay App Tutorial"
                            )
                        )
                        .font(.body.weight(.medium))

                        Spacer()
                    }
                    .foregroundStyle(gold)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .disabled(
                    saving ||
                    resolving ||
                    location.isLoading ||
                    requestingNotifications
                )
            }
        }
    }

    // MARK: - Request Tutorial Replay

    private func requestTutorialReplay() {

        guard tutorial != nil,
              !isTutorial,
              !saving
        else {
            return
        }

        replayAfterClosing = true

        if vm.hasChanges {

            showDiscard = true

        } else {

            finishClosing()
        }
    }

    // MARK: - Settings Tutorial Overlay

    private func settingsTutorialOverlay(
        tutorial: TutorialViewModel
    ) -> some View {

        GeometryReader { geometry in

            let screen = geometry.frame(in: .global)

            ZStack {

                if let step = tutorial.currentStep,
                   let frame = tutorialFrames[step],
                   frame.width > 0,
                   frame.height > 0,
                   screen.intersects(frame) {

                    let localFrame = CGRect(
                        x: frame.minX - screen.minX,
                        y: frame.minY - screen.minY,
                        width: frame.width,
                        height: frame.height
                    )

                    TutorialSpotlight(
                        model: tutorial,
                        target: localFrame,
                        onFinish: {

                            dismiss()
                        },
                        onReturnHome: {

                            dismiss()
                        }
                    )

                } else {

                    ZStack {

                        Color.black
                            .opacity(0.55)
                            .ignoresSafeArea()

                        VStack(spacing: 20) {

                            ProgressView()
                                .tint(gold)

                            Button(
                                t("السابق", "Back")
                            ) {
                                PhoneVoice.play(PhoneVoice.line(t("السابق", "Back")))


                                if tutorial.isFirstStep {

                                    tutorial.returnToHomeTutorial()

                                    dismiss()

                                } else {

                                    tutorial.previous()
                                }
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

                                dismiss()
                            }
                        }
                        .foregroundStyle(.white)
                    }
                }
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
        }
        .environment(
            \.layoutDirection,
            .leftToRight
        )
    }

    // MARK: - Notification Status

    private var notificationsEnabled: Bool {

        notificationStatus == .authorized ||
        notificationStatus == .ephemeral
    }

    private var notificationStatusText: String {

        switch notificationStatus {

        case .authorized, .ephemeral:

            return t(
                "مفعّلة",
                "Enabled"
            )

        case .provisional:

            return t(
                "صامتة",
                "Quiet"
            )

        case .denied:

            return t(
                "غير مفعّلة",
                "Disabled"
            )

        case .notDetermined:

            return t(
                "لم تُفعّل بعد",
                "Not Enabled"
            )

        @unknown default:

            return t(
                "غير متاحة",
                "Unavailable"
            )
        }
    }

    // MARK: - Reminder Layout

    private var reminderLayout: AnyLayout {

        typeSize.isAccessibilitySize
        ? AnyLayout(
            VStackLayout(
                alignment: .leading,
                spacing: 10
            )
        )
        : AnyLayout(HStackLayout())
    }

    // MARK: - Settings Row

    private func row(
        _ title: String,
        icon: String,
        color: Color,
        tapToRead: Bool = true
    ) -> some View {

        Label {

            if tapToRead {
                Text(verbatim: title)
                    .speaks(title)
            } else {
                Text(verbatim: title)
            }

        } icon: {

            Image(systemName: icon)
                .font(
                    .system(
                        size: iconSize * 14 / 29,
                        weight: .semibold
                    )
                )
                .foregroundStyle(.white)
                .frame(
                    width: iconSize,
                    height: iconSize
                )
                .background(
                    color.gradient,
                    in: RoundedRectangle(
                        cornerRadius: iconSize * 7 / 29
                    )
                )
                .accessibilityHidden(true)
        }
    }

    // MARK: - Begin Location Request

    private func beginLocationRequest() {

        guard !resolving,
              !location.isLoading,
              locationRequestID == nil,
              !isTutorial
        else {
            return
        }

        cityError = nil

        locationRequestID = UUID()
    }

    // MARK: - Cancel Location Request

    private func cancelLocationRequest() {

        locationRequestID = nil

        resolving = false
    }

    // MARK: - Detect Current City

    private func detectLocation(
        requestID: UUID
    ) async {

        guard locationRequestID == requestID else {
            return
        }

        resolving = true

        defer {

            if locationRequestID == requestID {

                if !Task.isCancelled {
                    PhoneVoice.play(PhoneVoice.line(cityError ?? displayCity))
                }

                resolving = false

                locationRequestID = nil
            }
        }

        location.requestLocation()

        if location.isLoading {

            for await busy in location.$isLoading.values {

                guard !Task.isCancelled else {
                    return
                }

                if !busy {
                    break
                }
            }
        }

        guard !Task.isCancelled,
              locationRequestID == requestID
        else {
            return
        }

        guard let point = location.location,
              location.errorMessage == nil
        else {

            if location.authorizationStatus == .denied ||
                location.authorizationStatus == .restricted {

                cityError = t(
                    "السماح بالوصول إلى الموقع غير مفعّل.",
                    "Location access is disabled."
                )

            } else {

                cityError = t(
                    "تعذر تحديد موقعك. حاول مرة أخرى.",
                    "Unable to determine your location. Please try again."
                )
            }

            return
        }

        do {

            let city = try await CityResolver()
                .resolveCity(from: point)

            guard !Task.isCancelled,
                  locationRequestID == requestID
            else {
                return
            }

            vm.useAutoLocation = true

            vm.setDetectedCity(city)

            cityError = nil

        } catch {

            guard !Task.isCancelled,
                  locationRequestID == requestID
            else {
                return
            }

            if let resolverError =
                error as? CityResolverError {

                switch resolverError {

                case .unsupportedCountry:

                    cityError = t(
                        "ندعم مدن المملكة العربية السعودية حالياً.",
                        "Only cities in Saudi Arabia are currently supported."
                    )

                case .unsupportedCity:

                    cityError = t(
                        "اختر مدينتك يدوياً.",
                        "Please choose your city manually."
                    )

                case .cityNotFound:

                    cityError = t(
                        "تعذّر تحديد مدينتك. اخترها يدوياً.",
                        "Unable to identify your city. Please select it manually."
                    )
                }

            } else {

                cityError = t(
                    "تعذّر تحديد مدينتك. حاول مرة أخرى.",
                    "Unable to identify your city. Please try again."
                )
            }
        }
    }

    // MARK: - Refresh Notification Status

    private func refreshNotificationStatus() async {

        notificationStatus =
            await AppNotifications.shared.status()
    }

    // MARK: - Enable Notifications

    private func enableNotifications() {

        guard !requestingNotifications,
              !isTutorial
        else {
            return
        }

        if notificationStatus == .denied {

            AppNotifications.shared
                .openNotificationSettings()

            return
        }

        requestingNotifications = true

        Task {

            await AppNotifications.shared
                .requestPermission()

            await refreshNotificationStatus()

            requestingNotifications = false

            sync.sendSoon()
        }
    }

    // MARK: - Save Settings

    private func saveSettings() {

        guard !saving,
              !resolving,
              !location.isLoading,
              locationRequestID == nil,
              !requestingNotifications,
              !isTutorial
        else {
            return
        }

        saving = true

        let reminderWasChanged = vm.reminderChanged

        vm.save()

        sync.sendSoon()

        Task {

            await refreshNotificationStatus()

            if reminderWasChanged {

                if notificationStatus == .notDetermined ||
                    notificationStatus == .provisional {

                    await AppNotifications.shared
                        .requestPermission()

                    await refreshNotificationStatus()
                }

                if !notificationsEnabled {

                    saving = false

                    showNotificationAlert = true

                    return
                }
            }

            saving = false

            finishClosing()
        }
    }

    // MARK: - Close Settings

    private func close() {

        guard !saving else {
            return
        }

        replayAfterClosing = false

        if vm.hasChanges {

            showDiscard = true

        } else {

            cancelLocationRequest()

            finishClosing()
        }
    }

    // MARK: - Finish Closing

    private func finishClosing() {

        if replayAfterClosing {

            replayAfterClosing = false

            tutorial?.replay()
        }

        dismiss()
    }

    // MARK: - Discard Changes

    private func discardSettings() {

        cancelLocationRequest()

        discarding = true

        vm.discardChanges()

        finishClosing()
    }

    // MARK: - Open System Settings

    private func openSettings() {

        guard let url = URL(
            string: UIApplication.openSettingsURLString
        ) else {
            return
        }

        UIApplication.shared.open(url)
    }
}

// MARK: - Settings Tutorial Target Modifier

private extension View {

    func settingsTutorialTarget(
        _ step: TutorialStep,
        frames: Binding<[TutorialStep: CGRect]>
    ) -> some View {

        self
            .id(step)
            .onGeometryChange(
                for: CGRect.self
            ) { geometry in

                geometry.frame(in: .global)

            } action: { frame in

                if frames.wrappedValue[step] != frame {

                    frames.wrappedValue[step] = frame
                }
            }
            .onDisappear {

                frames.wrappedValue.removeValue(
                    forKey: step
                )
            }
    }
}

// MARK: - Preview

#Preview {

    SkyBackground(palette: .isha)
        .sheet(isPresented: .constant(true)) {

            SettingsSheet()
                .environment(TutorialViewModel())
        }
        .preferredColorScheme(.dark)
}
