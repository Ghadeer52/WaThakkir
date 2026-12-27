import SwiftUI

// MARK: - Prayer Card

struct PrayerCard: View {

    let name: String
    let time: String
    let state: PrayerState
    let compact: Bool
    let action: () -> Void

    // MARK: - Colors

    private let gold = Color(
        red: 1,
        green: 0.85,
        blue: 0.52
    )

    // MARK: - Countdown

    private var countdown: String? {

        if case .upcoming(let text) = state {
            return text
        }

        return nil
    }

    // MARK: - Card Layout

    var body: some View {

        let shape = RoundedRectangle(
            cornerRadius: 22,
            style: .continuous
        )

        let expanded = countdown != nil

        VStack(spacing: 0) {

            // MARK: - Prayer Information

            HStack(spacing: 8) {

                Text(name)
                    .font(.custom("GeezaPro-Bold", size: 21))
                    .frame(
                        minWidth: 60,
                        alignment: .leading
                    )

                Text(time)
                    .font(.custom("GeezaPro", size: 16))

                Spacer(minLength: 0)

                indicator
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(minHeight: compact ? 62 : 76)

            // MARK: - Expanded Countdown

            if let countdown {

                VStack(spacing: 1) {

                    Rectangle()
                        .fill(.white.opacity(0.24))
                        .frame(height: 1)

                    Text(countdown)
                        .font(
                            .custom("GeezaPro-Bold", size: 32)
                        )
                        .padding(.top, compact ? 4 : 10)

                    Text("متبقي على صلاة \(name)")
                        .font(
                            .custom("GeezaPro", size: 14)
                        )
                }
                .padding(.bottom, compact ? 6 : 12)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, compact ? 14 : 20)
        .foregroundStyle(expanded ? gold : Color.white)
        .background(
            expanded
                ? Color.white.opacity(0.23)
                : Color.black.opacity(0.19),
            in: shape
        )
        .overlay(
            shape.strokeBorder(
                .white.opacity(expanded ? 0.56 : 0.23)
            )
        )
    }

    // MARK: - Prayer Status Indicator

    @ViewBuilder
    private var indicator: some View {

        switch state {

        // MARK: - Future Prayer

        case .future:

            Circle()
                .strokeBorder(
                    .white.opacity(0.55),
                    lineWidth: 2
                )
                .frame(width: 35, height: 35)

        // MARK: - Upcoming Prayer

        case .upcoming:

            Image(systemName: "clock")
                .font(
                    .system(size: 35, weight: .light)
                )

        // MARK: - Unconfirmed Prayer

        case .unconfirmed:

            Button(action: action) {

                HStack(spacing: 10) {

                    Text("صليتها")
                        .font(
                            .custom("GeezaPro-Bold", size: 14)
                        )
                        .foregroundStyle(.black.opacity(0.8))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            .white.opacity(0.82),
                            in: Capsule()
                        )

                    Text("؟")
                        .foregroundStyle(gold)
                        .frame(width: 35, height: 35)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    gold,
                                    style: StrokeStyle(
                                        lineWidth: 2,
                                        dash: [4, 4]
                                    )
                                )
                        )
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تسجيل صلاة \(name)")

        // MARK: - Confirmed Prayer

        case .confirmed:

            Button(action: action) {

                Image(systemName: "checkmark")
                    .font(
                        .system(size: 17, weight: .bold)
                    )
                    .foregroundStyle(
                        Color(
                            red: 0,
                            green: 0.65,
                            blue: 0.43
                        )
                    )
                    .frame(width: 35, height: 35)
                    .background(.white, in: Circle())
                    .frame(
                        width: 44,
                        height: 44,
                        alignment: .trailing
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تم تسجيل صلاة \(name)")
            .accessibilityHint("اضغط لطلب إلغاء التسجيل")
        }
    }
}
