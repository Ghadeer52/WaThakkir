import SwiftUI

/// Main screen: today's five prayers and how many are saved.
struct PrayerListView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @State private var showTest = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(viewModel.todayItems) { item in
                    if isTappable(item) {
                        // Tapping a "not confirmed" prayer asks again, in case he remembers.
                        Button { viewModel.tapInToday(item.prayer) } label: {
                            PrayerRow(item: item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("يسألك إذا صليتها")
                    } else {
                        PrayerRow(item: item)
                    }
                }

                // Test menu: try the times, the flow and the model on the watch.
                if PrayerViewModel.showDetectorDebug {
                    Button("Test") { showTest = true }
                        .font(.footnote)
                        .padding(.top, 4)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text(title)
                    .font(.footnote)
            }
        }
        .sheet(isPresented: $showTest) {
            NavigationStack { TestView(isPresented: $showTest) }
        }
    }

    private var title: String {
        String(localized: "صلاتي \(viewModel.prayedCount.arabicDigits) من \(Prayer.allCases.count.arabicDigits)")
    }

    private func isTappable(_ item: TodayItem) -> Bool {
        switch item.mark {
        case .notConfirmed, .now: true
        default: false
        }
    }
}
