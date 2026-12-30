import SwiftUI
import CoreLocation

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var vm = SettingsViewModel()
    @State private var showCities = false
    @State private var showDiscard = false
    @State private var resolving = false
    @State private var cityError: String?
    @State private var checkingWatch = false
    @StateObject private var location = LocationService()
    private let sync = PhoneSync.shared

    @AppStorage(SettingsKeys.lastLocatedCity) private var lastLocated = ""

    private let gold = Color(.appYellow)

    private var locatedCityName: String? {
        PrayerCity.availableCities.first { $0.id == lastLocated }?.nameAr
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $vm.useAutoLocation) {
                        row("تحديد الموقع تلقائياً", icon: "location.fill", color: .blue)
                    }
                    .tint(gold)

                    if vm.useAutoLocation {
                        LabeledContent {
                            if location.isLoading || resolving {
                                ProgressView()
                            } else {
                                Text(locatedCityName ?? "—")
                            }
                        } label: {
                            row("المدينة", icon: "building.2.fill", color: .indigo)
                        }
                    } else {
                        Button { showCities = true } label: {
                            LabeledContent {
                                HStack(spacing: 6) {
                                    Text(vm.cityName)
                                    Image(systemName: "chevron.forward")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                            } label: {
                                row("المدينة", icon: "building.2.fill", color: .indigo)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text("الموقع")
                } footer: {
                    if let error = location.errorMessage ?? cityError {
                        Text(error)
                    } else {
                        Text(vm.useAutoLocation
                             ? "يُستخدم موقعك لحساب أوقات الصلاة فقط"
                             : "تُحسب أوقات الصلاة حسب المدينة المختارة")
                    }
                }

                Section {
                    Picker(selection: $vm.madhab) {
                        ForEach(Madhab.allCases) { Text($0.title).tag($0) }
                    } label: {
                        row("المذهب", icon: "book.fill", color: .brown)
                    }

                    Picker(selection: $vm.prayerPosture) {
                        ForEach(PrayerPosture.allCases) { Text($0.title).tag($0) }
                    } label: {
                        row("طريقة الصلاة", icon: "figure.stand", color: .teal)
                    }
                } header: {
                    Text("الصلاة")
                } footer: {
                    Text("تساعد طريقة الصلاة الساعة على التعرف على حركات صلاتك بدقة أكبر")
                }

                Section {
                    HStack {
                        row("ذكّرني بعد", icon: "bell.fill", color: .red)
                            .lineLimit(1)
                        Spacer()
                        Text("\(vm.snoozeMinutes) د")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fixedSize()
                        Stepper("", value: $vm.snoozeMinutes, in: Snooze.range, step: Snooze.step)
                            .labelsHidden()
                            .fixedSize()
                    }
                } header: {
                    Text("التذكير")
                } footer: {
                    Text("إذا اخترت «ذكّرني لاحقاً» نذكّرك مرة ثانية بعد هذه المدة")
                }

                Section {
                    LabeledContent {
                        Text(watchStatus)
                            .foregroundStyle(sync.isConnected ? Color.green : Color.secondary)
                    } label: {
                        row("الحالة", icon: "applewatch", color: .gray)
                    }

                    if sync.isPaired && sync.isWatchAppInstalled {
                        Button {
                            Task {
                                checkingWatch = true
                                if await sync.checkConnection() { AppNotifications.shared.watchConnected() }
                                checkingWatch = false
                            }
                        } label: {
                            HStack {
                                Text("تحقق من الاتصال")
                                Spacer()
                                if checkingWatch { ProgressView() }
                            }
                        }
                        .disabled(checkingWatch)
                    }
                } header: {
                    Text("الساعة")
                } footer: {
                    if sync.isPaired && sync.isWatchAppInstalled && !sync.isConnected {
                        Text("للتحقق افتح تطبيق وذكّر على ساعتك")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                sync.refreshState()
                if vm.useAutoLocation && locatedCityName == nil {
                    location.requestLocation()
                }
            }
            .onChange(of: vm.useAutoLocation) { _, isOn in
                if isOn {
                    cityError = nil
                    location.requestLocation()
                    if location.errorMessage != nil { vm.useAutoLocation = false }
                }
            }
            .onChange(of: location.location) { _, point in
                guard let point else { return }
                Task { await resolveCity(point) }
            }
            .onChange(of: location.errorMessage) { _, error in
                if error != nil { vm.useAutoLocation = false }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { close() } label: {
                        Image(systemName: "xmark")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { vm.save(); dismiss() } label: {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.white)   // ✓ أبيض
                    }
                    .buttonStyle(.glassProminent)      // قزاز ملوّن
                    .tint(gold)                        // أصفر
                }
            }
            .confirmationDialog("تجاهل التغييرات؟", isPresented: $showDiscard, titleVisibility: .visible) {
                Button("حفظ التغييرات") { vm.save(); dismiss() }
                Button("تجاهل التغييرات", role: .destructive) { dismiss() }
                Button("متابعة التعديل", role: .cancel) {}
            } message: {
                Text("عندك تغييرات ما انحفظت")
            }
        }
        .background(SwipeDismissAttempt { showDiscard = true })
        .interactiveDismissDisabled(vm.hasChanges)
        .sheet(isPresented: $showCities) {
            CityPickerView(selectedCityID: vm.cityChoice) { city in
                vm.selectCity(city.id)
            }
            .environment(\.layoutDirection, .rightToLeft)
            .preferredColorScheme(.dark)
        }
        .environment(\.layoutDirection, .rightToLeft)  // ⬅️ عربي
        .presentationDragIndicator(.visible)
    }

    private var watchStatus: String {
        if !sync.isPaired { return "ما فيه ساعة" }
        if !sync.isWatchAppInstalled { return "التطبيق مو مثبّت" }
        return sync.isConnected ? "مربوطة" : "غير متأكد"
    }

    private func row(_ title: String, icon: String, color: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 7))
        }
    }

    private func close() {
        if vm.hasChanges {
            showDiscard = true
        } else {
            dismiss()
        }
    }

    private func resolveCity(_ point: CLLocation) async {
        resolving = true
        defer { resolving = false }
        do {
            let city = try await CityResolver().resolveCity(from: point)
            lastLocated = city.id
        } catch {
            cityError = (error as? CityResolverError)?.errorDescription
                ?? "تعذر تحديد مدينتك. اخترها يدوياً."
            vm.useAutoLocation = false
        }
    }
}

#Preview {
    SkyBackground(palette: .isha)
        .sheet(isPresented: .constant(true)) { SettingsSheet() }
        .preferredColorScheme(.dark)
}
