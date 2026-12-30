import SwiftUI
import UIKit
import Accessibility
import CoreLocation
import UserNotifications
import Combine

// MARK: - Settings Sheet

@MainActor
struct SettingsSheet: View {

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.scenePhase)
    private var phase

    // MARK: - Navigation

    var focusWatch: Bool = false

    // MARK: - View Model

    @State private var vm = SettingsViewModel()

    // MARK: - Services

    @StateObject private var location = LocationService()

    private let sync = PhoneSync.shared

    // MARK: - Interface State

    @State private var showCities = false
    @State private var showDiscard = false
    @State private var showNotificationAlert = false

    @State private var resolving = false
    @State private var cityError: String?

    @State private var checkingWatch = false
    @State private var requestingNotifications = false

    @State private var saving = false

    @State private var locationRequestID: UUID?

    @State private var notificationStatus =
        UNAuthorizationStatus.notDetermined

    // MARK: - Colors

    private let gold = Color(.appYellow)

    // MARK: - Dynamic Type

    @Environment(\.dynamicTypeSize)
    private var typeSize

    /// The row icons grow with the text beside them.
    @ScaledMetric(relativeTo: .body)
    private var iconSize: CGFloat = 29

    // MARK: - Main Interface

    var body: some View {

        NavigationStack {

            ScrollViewReader { proxy in

                Form {

                    locationSection

                    prayerSection

                    notificationSection

                    watchSection
                }

                .formStyle(.grouped)

                .navigationTitle("الإعدادات")

                .navigationBarTitleDisplayMode(.inline)

                // MARK: - Initial Setup

                .task {

                    sync.refreshState()

                    if focusWatch {

                        await Task.yield()

                        proxy.scrollTo(
                            "watchSection",
                            anchor: .center
                        )
                    }

                    await refreshNotificationStatus()
                }

                // MARK: - Explicit Location Request

                .task(id: locationRequestID) {

                    guard let requestID = locationRequestID
                    else {
                        return
                    }

                    await detectLocation(
                        requestID: requestID
                    )
                }

                // MARK: - Returning From Settings

                .onChange(of: phase) { _, newPhase in

                    if newPhase == .active {

                        sync.refreshState()

                        Task {

                            await refreshNotificationStatus()
                        }
                    }
                }

                // MARK: - Toolbar

                .toolbar {

                    ToolbarItem(
                        placement: .cancellationAction
                    ) {

                        Button {

                            close()

                        } label: {

                            Image(systemName: "xmark")
                        }

                        .accessibilityLabel("إغلاق")

                        .disabled(saving)
                    }

                    ToolbarItem(
                        placement: .confirmationAction
                    ) {

                        Button {

                            saveSettings()

                        } label: {

                            if saving {

                                ProgressView()
                                    .tint(.white)

                            } else {

                                Image(systemName: "checkmark")
                                    .foregroundStyle(.white)
                            }
                        }

                        .buttonStyle(.glassProminent)

                        .tint(gold)

                        .accessibilityLabel("حفظ التغييرات")

                        .disabled(
                            saving ||
                            resolving ||
                            location.isLoading ||
                            locationRequestID != nil ||
                            requestingNotifications
                        )
                    }
                }

                // MARK: - Unsaved Changes

                .confirmationDialog(

                    "حفظ التغييرات؟",

                    isPresented: $showDiscard,

                    titleVisibility: .visible

                ) {

                    Button("حفظ التغييرات") {

                        saveSettings()
                    }

                    .disabled(
                        resolving ||
                        location.isLoading ||
                        locationRequestID != nil ||
                        requestingNotifications
                    )

                    Button(
                        "تجاهل التغييرات",
                        role: .destructive
                    ) {

                        discardSettings()
                    }

                    Button(
                        "متابعة التعديل",
                        role: .cancel
                    ) {}

                } message: {

                    Text(
                        "لديك تغييرات لم يتم حفظها، هل تود حفظها قبل الخروج؟"
                    )
                }

                // MARK: - Notification Permission Alert

                .alert(

                    "التنبيهات غير مفعّلة",

                    isPresented: $showNotificationAlert

                ) {

                    Button("فتح الإعدادات") {

                        AppNotifications.shared
                            .openNotificationSettings()
                    }

                    Button("لاحقاً", role: .cancel) {

                        dismiss()
                    }

                } message: {

                    Text(
                        "تم حفظ وقت التذكير. فعّل التنبيهات من إعدادات الجهاز لتصلك تنبيهات الصلاة والتذكيرات."
                    )
                }
            }
        }

        // MARK: - Swipe Dismiss Protection

        .background(

            SwipeDismissAttempt {

                if vm.hasChanges && !saving {

                    showDiscard = true
                }
            }
        )

        .interactiveDismissDisabled(
            vm.hasChanges || saving
        )

        // MARK: - VoiceOver Announcements

        .onChange(of: cityError) { _, error in

            if let error {

                announce(error)
            }
        }

        // MARK: - City Picker

        .sheet(isPresented: $showCities) {

            CityPickerView(
                selectedCityID: vm.selectedCityID
            ) { city in

                cancelLocationRequest()

                cityError = nil

                vm.selectCity(city.id)

                showCities = false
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

        .presentationDragIndicator(.visible)
    }

    // MARK: - Location Section

    private var locationSection: some View {

        Section {

            // MARK: - Automatic Location

            Toggle(

                isOn: Binding(

                    get: {

                        vm.useAutoLocation
                    },

                    set: { isOn in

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
                    "تحديد الموقع تلقائياً",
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

            // MARK: - Current City

            if resolving ||
                location.isLoading ||
                locationRequestID != nil {

                LabeledContent {

                    ProgressView()

                } label: {

                    row(
                        "المدينة",
                        icon: "building.2.fill",
                        color: .indigo
                    )
                }

            } else if vm.useAutoLocation {

                LabeledContent {

                    Text(vm.cityName)
                        .foregroundStyle(.secondary)

                } label: {

                    row(
                        "المدينة",
                        icon: "building.2.fill",
                        color: .indigo
                    )
                }

                // MARK: - Explicit Location Refresh

                Button {

                    beginLocationRequest()

                } label: {

                    HStack {

                        Image(
                            systemName: "arrow.clockwise"
                        )
                        .accessibilityHidden(true)

                        Text("تحديث موقعي الحالي")
                    }
                    .foregroundStyle(gold)
                }

            } else {

                // MARK: - Manual City Selection

                Button {

                    cityError = nil

                    showCities = true

                } label: {

                    LabeledContent {

                        HStack(spacing: 6) {

                            Text(vm.cityName)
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
                            "المدينة",
                            icon: "building.2.fill",
                            color: .indigo
                        )
                    }
                }

                .foregroundStyle(.primary)
            }

            // MARK: - Location Permission Recovery

            if cityError != nil &&
                location.authorizationStatus == .denied {

                Button("فتح إعدادات الجهاز") {

                    openSettings()
                }

                .foregroundStyle(gold)
            }

        } header: {

            Text("الموقع")

        } footer: {

            if let cityError {

                Text(cityError)
                    .foregroundStyle(.orange)

            } else {

                Text(
                    vm.useAutoLocation
                    ? "نحتفظ بآخر مدينة تم تحديدها. يمكنك تحديث موقعك عند الانتقال إلى مدينة أخرى."
                    : "تُعرض مواقيت الصلاة حسب المدينة المختارة."
                )
            }
        }
    }

    // MARK: - Prayer Section

    private var prayerSection: some View {

        Section {

            // MARK: - Prayer Posture

            Picker(selection: $vm.prayerPosture) {

                ForEach(PrayerPosture.allCases) { posture in

                    Text(posture.title)
                        .tag(posture)
                }

            } label: {

                row(
                    "طريقة الصلاة",
                    icon: "figure.stand",
                    color: .teal
                )
            }

            // MARK: - Calendar Preference

            Picker(selection: $vm.calendarType) {

                ForEach(PrayerCalendarType.allCases) { type in

                    Text(type.title)
                        .tag(type)
                }

            } label: {

                row(
                    "نوع التاريخ",
                    icon: "calendar",
                    color: .purple
                )
            }

        } header: {

            Text("الصلاة")
        }
    }

    // MARK: - Notifications Section

    private var notificationSection: some View {

        Section {

            // MARK: - Notification Status

            LabeledContent {

                if requestingNotifications {

                    ProgressView()

                } else {

                    Text(notificationStatusText)
                        .font(.subheadline)
                        .foregroundStyle(
                            notificationsEnabled
                                ? Color.green
                                : Color.secondary
                        )
                }

            } label: {

                row(
                    "التنبيهات",
                    icon: "bell.badge.fill",
                    color: .orange
                )
            }

            // MARK: - Enable Notifications

            if !notificationsEnabled {

                Button {

                    enableNotifications()

                } label: {

                    Text(
                        notificationStatus == .denied
                        ? "فتح إعدادات التنبيهات"
                        : "تفعيل التنبيهات"
                    )
                    .foregroundStyle(gold)
                }

                .disabled(requestingNotifications)
            }

            // MARK: - Reminder Interval

            reminderLayout {

                row(
                    "ذكّرني بعد",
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

                // The stepper reads the label and the value.
                Text("\(vm.snoozeMinutes) د")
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
                .accessibilityLabel("ذكّرني بعد")
                .accessibilityValue(
                    "\(vm.snoozeMinutes) دقيقة"
                )
            }

        } header: {

            Text("التنبيهات والتذكيرات")

        } footer: {

            if notificationsEnabled {

                Text(
                    "يصلك تنبيه عند دخول وقت الصلاة، ثم تذكير حسب المدة التي تختارها."
                )

            } else {

                Text(
                    "فعّل التنبيهات لتصلك مواقيت الصلاة والتذكيرات."
                )
            }
        }
    }

    // MARK: - Apple Watch Section

    private var watchSection: some View {

        Section {

            LabeledContent {

                Text(watchStatus)
                    .font(.subheadline)
                    .foregroundStyle(
                        sync.isConnected
                            ? Color.green
                            : Color.secondary
                    )

            } label: {

                row(
                    "Apple Watch",
                    icon: "applewatch",
                    color: .gray
                )
            }

            .id("watchSection")

            // MARK: - Verify Watch Connection

            if sync.isPaired &&
                sync.isWatchAppInstalled {

                Button {

                    Task {

                        await checkWatchConnection()
                    }

                } label: {

                    HStack {

                        Text("تحقق من الاتصال")

                        Spacer()

                        if checkingWatch {

                            ProgressView()
                        }
                    }
                }

                .foregroundStyle(gold)

                .disabled(checkingWatch)

            } else {

                Button("فتح تطبيق Watch") {

                    openWatchApp()
                }

                .foregroundStyle(gold)
            }

        } header: {

            Text("الساعة")

        } footer: {

            if !sync.isPaired {

                Text(
                    "اربط ساعة Apple Watch بجهازك للاستفادة من ميزات الساعة."
                )

            } else if !sync.isWatchAppInstalled {

                Text(
                    "ثبّت تطبيق وذكّر على ساعتك من تطبيق Watch."
                )

            } else if !sync.isConnected {

                Text(
                    "للتحقق من الاتصال، افتح تطبيق وذكّر على ساعتك."
                )
            }
        }
    }

    // MARK: - VoiceOver

    /// Results that appear on screen without moving VoiceOver.
    private func announce(_ text: String) {

        AccessibilityNotification.Announcement(text).post()
    }

    // MARK: - Notification Status

    private var notificationsEnabled: Bool {

        notificationStatus == .authorized ||
        notificationStatus == .ephemeral
    }

    private var notificationStatusText: String {

        switch notificationStatus {

        case .authorized, .ephemeral:

            return String(localized: "مفعّلة")

        case .provisional:

            return String(localized: "صامتة")

        case .denied:

            return String(localized: "غير مفعّلة")

        case .notDetermined:

            return String(localized: "لم تُفعّل بعد")

        @unknown default:

            return String(localized: "غير متاحة")
        }
    }

    // MARK: - Watch Status

    private var watchStatus: String {

        if !sync.isPaired {

            return String(localized: "غير مربوطة")
        }

        if !sync.isWatchAppInstalled {

            return String(localized: "التطبيق غير مثبّت")
        }

        if sync.isConnected {

            return String(localized: "مربوطة")
        }

        return String(localized: "بانتظار التحقق")
    }

    // MARK: - Reminder Row Layout

    /// One row, or stacked at the accessibility text sizes.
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
        _ title: LocalizedStringKey,
        icon: String,
        color: Color
    ) -> some View {

        Label {

            Text(title)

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
              locationRequestID == nil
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

            cityError = location.errorMessage
                ?? String(localized: "تعذر تحديد موقعك")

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

            cityError =
                (error as? CityResolverError)?.errorDescription
                ?? String(localized: "تعذر تحديد مدينتك. اخترها يدوياً.")
        }
    }

    // MARK: - Refresh Notification Status

    private func refreshNotificationStatus() async {

        notificationStatus =
            await AppNotifications.shared.status()
    }

    // MARK: - Enable Notifications

    private func enableNotifications() {

        guard !requestingNotifications else {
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
              !requestingNotifications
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

            dismiss()
        }
    }

    // MARK: - Close Settings

    private func close() {

        guard !saving else {
            return
        }

        if vm.hasChanges {

            showDiscard = true

        } else {

            cancelLocationRequest()

            dismiss()
        }
    }

    // MARK: - Discard Changes

    private func discardSettings() {

        cancelLocationRequest()

        vm.discardChanges()

        dismiss()
    }

    // MARK: - Check Apple Watch Connection

    private func checkWatchConnection() async {

        guard !checkingWatch else {
            return
        }

        checkingWatch = true

        let connected = await sync.checkConnection()

        checkingWatch = false

        announce(watchStatus)

        if connected {

            AppNotifications.shared.watchConnected()
        }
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

    // MARK: - Open Watch App

    private func openWatchApp() {

        guard let url = URL(
            string: "itms-watchs://"
        ) else {
            return
        }

        UIApplication.shared.open(url)
    }
}

// MARK: - Preview

#Preview {

    SkyBackground(palette: .isha)

        .sheet(isPresented: .constant(true)) {

            SettingsSheet()
        }

        .preferredColorScheme(.dark)
}
