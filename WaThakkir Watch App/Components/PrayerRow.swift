import SwiftUI

/// One row in the prayer list, styled by the prayer status.
struct PrayerRow: View {
    let prayer: Prayer

    var body: some View {
        HStack {
            Text(prayer.name)
                .font(isHighlighted ? .title3 : .body)

            Spacer()

            trailing
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, 12)
        .frame(minHeight: isHighlighted ? 46 : 36)
        .background(background, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var trailing: some View {
        switch prayer.status {
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .accessibilityLabel("تمت")
        case .now:
            Text("الآن")
        case .next:
            Text(prayer.time)
        case .upcoming:
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
                .accessibilityLabel("لم يحن وقتها")
        case .missed:
            Image(systemName: "circle")
                .accessibilityLabel("ما تسجلت")
        }
    }

    private var isHighlighted: Bool {
        prayer.status == .now || prayer.status == .next
    }

    private var textColor: Color {
        switch prayer.status {
        case .done: .white
        case .now: .onGold
        case .next: .gold
        case .upcoming, .missed: .secondary
        }
    }

    private var background: Color {
        switch prayer.status {
        case .now: .gold
        case .next: .goldDim
        case .done, .upcoming, .missed: .clear
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        PrayerRow(prayer: Prayer(name: "الظهر", time: "١١:٥٦", status: .done))
        PrayerRow(prayer: Prayer(name: "العصر", time: "٢:٤٩", status: .now))
        PrayerRow(prayer: Prayer(name: "المغرب", time: "٥:١٢", status: .next))
        PrayerRow(prayer: Prayer(name: "العشاء", time: "٦:٤٢", status: .upcoming))
    }
    .environment(\.layoutDirection, .rightToLeft)
}
