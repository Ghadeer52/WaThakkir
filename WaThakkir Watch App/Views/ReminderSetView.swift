import SwiftUI

/// Confirms that a reminder has been scheduled.
struct ReminderSetView: View {
    let flow: PrayerFlowViewModel

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell")
                .font(.title)
                .foregroundStyle(Color.gold)
            Text("بنذكّرك بصلاة \(flow.prayerName)")
                .font(.footnote)
            Text("بعد ١٥ دقيقة")
                .font(.title3)
                .foregroundStyle(Color.gold)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        // Temporary simulation: tap = reminder is due, long press = last reminder.
        .onTapGesture { flow.ask(.reminder) }
        .onLongPressGesture { flow.ask(.lastReminder) }
        .appTitle()
    }
}
