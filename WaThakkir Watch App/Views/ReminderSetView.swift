import SwiftUI

/// Confirms that a reminder has been scheduled. Tap, or wait a few seconds, to go back.
struct ReminderSetView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    let prayer: Prayer
    let minutes: Int

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell")
                .font(.title)
                .foregroundStyle(Color.gold)
            Text("بنذكّرك بصلاة \(prayer.arabicName)")
                .font(.footnote)
            Text("بعد \(minutes.arabicDigits) دقيقة")
                .font(.title3)
                .foregroundStyle(Color.gold)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { viewModel.dismissReminderNotice() }
        .task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            viewModel.dismissReminderNotice()
        }
        .appTitle()
    }
}
