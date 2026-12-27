import SwiftUI

/// Main screen: today's five prayers and how many are saved.
struct PrayerListView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @State private var showDidIPray = false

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
                    } else {
                        PrayerRow(item: item)
                    }
                }

                // Entry point until the watch face complication is added.
                Button("هل صليت؟") { showDidIPray = true }
                    .padding(.top, 8)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text(title)
                    .font(.footnote)
            }
        }
        .sheet(isPresented: $showDidIPray) {
            NavigationStack { DidIPrayView() }
        }
    }

    private var title: String {
        "صلاتي \(viewModel.prayedCount.arabicDigits) من \(Prayer.allCases.count.arabicDigits)"
    }

    private func isTappable(_ item: TodayItem) -> Bool {
        switch item.mark {
        case .notConfirmed, .now: true
        default: false
        }
    }
}
