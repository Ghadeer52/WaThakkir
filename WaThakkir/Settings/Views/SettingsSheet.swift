import SwiftUI
 
struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var vm = SettingsViewModel()
    @State private var showCities = false
    @StateObject private var location = LocationService()
 
    private let gold = Color(.appYellow)
    var currentCity: String? = nil
 
    var body: some View {
        NavigationStack {
            Form {
                // MARK: - الموقع
                Section {
                    Toggle("تحديد الموقع تلقائياً", isOn: $vm.useAutoLocation)
                        .tint(gold)
 
                    if vm.useAutoLocation {
                        LabeledContent("المدينة") {
                            if let currentCity {
                                HStack(spacing: 6) {
                                    Image(systemName: "location.fill")
                                    Text(currentCity)
                                }
                            } else {
                                ProgressView()
                            }
                        }
                    } else {
                        Button { showCities = true } label: {
                            HStack {
                                Text("المدينة")
                                Spacer()
                                Text(vm.cityName)
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.forward")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .foregroundStyle(.white)
                    }
 
                    Picker("المذهب", selection: $vm.madhab) {
                        ForEach(Madhab.allCases) { Text($0.title).tag($0) }
                    }
                } footer: {
                    if let error = location.errorMessage {
                        Text(error)
                    } else {
                        Text(vm.useAutoLocation
                             ? "يُستخدم موقعك لحساب أوقات الصلاة فقط"
                             : "تُحسب أوقات الصلاة حسب المدينة المختارة")
                    }
                }
 
                // MARK: - معلوماتي
                Section {
                    Picker("طريقة الصلاة", selection: $vm.prayerPosture) {
                        ForEach(PrayerPosture.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("معلوماتي")
                } footer: {
                    Text("تساعد هذه المعلومات الساعة على التعرف على حركات صلاتك بدقة أكبر")
                }
 
                // MARK: - تذكير الصلاة
                Section {
                    Stepper(value: $vm.snoozeMinutes, in: Snooze.range, step: Snooze.step) {
                        LabeledContent("ذكّرني بعد", value: "\(vm.snoozeMinutes) دقيقة")
                    }
                } header: {
                    Text("تذكير الصلاة")
                } footer: {
                    Text("إذا اخترت «ذكّرني لاحقاً» نذكّرك مرة ثانية بعد هذه المدة")
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: vm.useAutoLocation) { _, isOn in
                if isOn { location.requestLocation() }
            }
            .onChange(of: location.errorMessage) { _, error in
                if error != nil { vm.useAutoLocation = false }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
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
        }
        .sheet(isPresented: $showCities) {
            CityPickerView(selectedCityID: vm.cityChoice) { city in
                vm.cityChoice = city.id
            }
            .environment(\.layoutDirection, .rightToLeft)
            .preferredColorScheme(.dark)
        }
        .environment(\.layoutDirection, .rightToLeft)  // ⬅️ عربي
        .presentationBackground(.ultraThinMaterial)
        .presentationDragIndicator(.visible)
    }
}
 
#Preview {
    SkyBackground(palette: .isha)
        .sheet(isPresented: .constant(true)) { SettingsSheet() }
        .preferredColorScheme(.dark)
}
 
