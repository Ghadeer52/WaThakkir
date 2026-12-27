import SwiftUI

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var vm = SettingsViewModel()

    private let gold = Color(.appYellow)

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - الموقع
                Section {
                    Toggle("تحديد الموقع تلقائياً", isOn: $vm.useAutoLocation)
                        .tint(gold)

                    if vm.useAutoLocation {
                        LabeledContent("المدينة") {
                            if vm.isLocating {
                                ProgressView()          // ⏳ يدوّر
                            } else {
                                HStack(spacing: 6) {
                                    Image(systemName: "location.fill")
                                    Text(vm.cityName)
                                }
                            }
                        }
                    } else {
                        NavigationLink {
                            CityPickerView(selectedName: vm.cityName) { city in
                                vm.select(city)
                            }                        } label: {
                            LabeledContent("المدينة", value: vm.cityName)
                        }
                    }

                    Picker("المذهب", selection: $vm.madhab) {
                        ForEach(Madhab.allCases) { Text($0.title).tag($0) }
                    }
                } footer: {
                    if vm.locationDenied {
                        Text("ما قدرنا نحدد موقعك. اختر مدينتك من القائمة")
                    } else {
                        Text(vm.useAutoLocation
                             ? "يُستخدم موقعك لحساب أوقات الصلاة فقط"
                             : "تُحسب أوقات الصلاة حسب المدينة المختارة")
                    }
                }

                // MARK: - معلوماتي
                Section {
                    Picker("الجنس", selection: $vm.gender) {
                        ForEach(Gender.allCases) { Text($0.title).tag($0) }
                    }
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
            .task {
                await vm.updateLocation()
            }
            .onChange(of: vm.useAutoLocation) { _, isOn in
                if isOn { Task { await vm.updateLocation() } }   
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
