import SwiftUI

/// One row on the main screen, styled by the prayer's mark.
struct PrayerRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: TodayItem

    var body: some View {
        // Large text: the time goes under the name instead of being cut.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout())

        layout {
            Text(item.prayer.arabicName)
                .font(isHighlighted ? .title3 : .body)

            if !typeSize.isAccessibilitySize {
                Spacer()
            }

            trailing
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(textColor)
        .padding(.horizontal, 12)
        .padding(.vertical, typeSize.isAccessibilitySize ? 6 : 0)
        .frame(minHeight: isHighlighted ? 46 : 36)
        .background(background, in: RoundedRectangle(cornerRadius: 23))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var trailing: some View {
        switch item.mark {
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .accessibilityLabel("تمت")
        case .notConfirmed:
            // Never "not prayed": we only couldn't confirm it.
            Text("غير مؤكدة")
                .font(.footnote)
        case .now:
            Text("الآن")
        case .next(let at):
            Text(at.arabicTime)
                .accessibilityLabel("القادمة، \(at.arabicTime)")
        case .later:
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
                .accessibilityLabel("لم يحن وقتها")
        }
    }

    private var isHighlighted: Bool {
        switch item.mark {
        case .now, .next: true
        default: false
        }
    }

    private var textColor: Color {
        switch item.mark {
        case .done: .white
        case .now: .onGold
        case .next: .gold
        case .notConfirmed, .later: .secondary
        }
    }

    private var background: Color {
        switch item.mark {
        case .now: .gold
        case .next: .goldDim
        case .done, .notConfirmed, .later: .clear
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        PrayerRow(item: TodayItem(prayer: .dhuhr, mark: .done(at: .now)))
        PrayerRow(item: TodayItem(prayer: .asr, mark: .now))
        PrayerRow(item: TodayItem(prayer: .maghrib, mark: .next(at: .now)))
        PrayerRow(item: TodayItem(prayer: .isha, mark: .later))
    }
    .environment(\.layoutDirection, .rightToLeft)
}
