import SwiftUI

/// Main screen: today's prayers and how many are done.
struct PrayerListView: View {
    let viewModel: PrayerListViewModel
    var onSelectCurrent: () -> Void = {}
    var onSelectNext: () -> Void = {}
    var onAskDidIPray: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(viewModel.prayers) { prayer in
                    if prayer.status == .now {
                        Button(action: onSelectCurrent) {
                            PrayerRow(prayer: prayer)
                        }
                        .buttonStyle(.plain)
                    } else if prayer.status == .next {
                        // Temporary simulation: tap = prayer time begins.
                        Button(action: onSelectNext) {
                            PrayerRow(prayer: prayer)
                        }
                        .buttonStyle(.plain)
                    } else {
                        PrayerRow(prayer: prayer)
                    }
                }

                // Temporary entry point until the watch face complication is added.
                Button("هل صليت؟", action: onAskDidIPray)
                    .padding(.top, 8)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text(viewModel.title)
                    .font(.footnote)
            }
        }
    }
}

#Preview {
    NavigationStack {
        PrayerListView(viewModel: PrayerListViewModel())
    }
    .environment(\.layoutDirection, .rightToLeft)
}
