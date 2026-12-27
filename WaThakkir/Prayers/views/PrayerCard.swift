import SwiftUI

// MARK: - Prayer Card

struct PrayerCard: View {

    let name: String
    let time: String
    let state: PrayerState
    let scale: CGFloat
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

        let expanded = countdown != nil

        let shape = RoundedRectangle(
            cornerRadius: 25 * scale,
            style: .circular
        )

        VStack(spacing: 0) {

            // MARK: - Prayer Information

            HStack(spacing: 0) {

                Text(name)
                    .font(
                        .custom(
                            "GeezaPro-Bold",
                            fixedSize: 23 * scale
                        )
                    )
                    .frame(
                        width: expanded ? nil : 82 * scale,
                        alignment: .leading
                    )
                    .padding(
                        .trailing,
                        (expanded ? 20 : 12) * scale
                    )

                Text(time)
                    .font(
                        .custom(
                            "GeezaPro",
                            fixedSize: (expanded ? 22 : 18) * scale
                        )
                    )

                Spacer(minLength: 4)

                indicator
            }
            .padding(.leading, 28 * scale)
            .padding(.trailing, 43 * scale - 22)
            .padding(.top, expanded ? 9 * scale : 0)
            .frame(
                height: (expanded ? 90 : 86) * scale
            )

            // MARK: - Expanded Countdown

            if let countdown {

                VStack(spacing: 0) {

                    // Divider

                    Rectangle()
                        .fill(.white.opacity(0.24))
                        .frame(height: scale)

                    // Countdown Information

                    HStack(spacing: 0) {

                        Text("باقي على الأذان")
                            .font(
                                .custom(
                                    "GeezaPro",
                                    fixedSize: 19 * scale
                                )
                            )
                            .foregroundStyle(
                                .white.opacity(0.9)
                            )

                        Spacer(minLength: 8)

                        Text(countdown)
                            .font(
                                .custom(
                                    "GeezaPro-Bold",
                                    fixedSize: 33 * scale
                                )
                            )
                            .foregroundStyle(gold)
                    }
                    .padding(.bottom, 8 * scale)
                    .frame(height: 89 * scale)
                }
                .padding(.leading, 28 * scale)
                .padding(.trailing, 32 * scale)
                .transition(.opacity)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .environment(\.layoutDirection, .rightToLeft)
        .foregroundStyle(
            expanded ? gold : Color.white
        )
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

        let diameter = 40 * scale

        switch state {

        // MARK: - Future Prayer

        case .future:

            Circle()
                .strokeBorder(
                    .white.opacity(0.55),
                    lineWidth: 2.3 * scale
                )
                .frame(
                    width: diameter,
                    height: diameter
                )
                .frame(width: 44, height: 44)

        // MARK: - Upcoming Prayer

        case .upcoming:

            ZStack {

                Circle()
                    .strokeBorder(
                        gold,
                        lineWidth: 2.3 * scale
                    )

                // Custom Clock Hands

                Path { hands in

                    hands.move(
                        to: CGPoint(
                            x: 20 * scale,
                            y: 10 * scale
                        )
                    )

                    hands.addLine(
                        to: CGPoint(
                            x: 20 * scale,
                            y: 20 * scale
                        )
                    )

                    hands.addLine(
                        to: CGPoint(
                            x: 27 * scale,
                            y: 24 * scale
                        )
                    )
                }
                .stroke(
                    gold,
                    style: StrokeStyle(
                        lineWidth: 2.2 * scale,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
            .frame(
                width: diameter,
                height: diameter
            )
            .frame(width: 44, height: 44)
            .environment(
                \.layoutDirection,
                .leftToRight
            )
            .accessibilityHidden(true)

        // MARK: - Unconfirmed Prayer

        case .unconfirmed:

            Button(action: action) {

                HStack(spacing: 34 * scale - 22) {

                    Text("صليتها")
                        .font(
                            .custom(
                                "GeezaPro-Bold",
                                fixedSize: 15 * scale
                            )
                        )
                        .foregroundStyle(
                            .black.opacity(0.8)
                        )
                        .frame(
                            width: 76 * scale,
                            height: 34 * scale
                        )
                        .background(
                            .white.opacity(0.82),
                            in: Capsule()
                        )

                    Text("؟")
                        .font(
                            .system(
                                size: 16 * scale,
                                weight: .semibold
                            )
                        )
                        .foregroundStyle(gold)
                        .frame(
                            width: diameter,
                            height: diameter
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    gold,
                                    style: StrokeStyle(
                                        lineWidth: 2.3 * scale,
                                        dash: [
                                            5 * scale,
                                            5 * scale
                                        ]
                                    )
                                )
                        )
                        .frame(width: 44, height: 44)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تسجيل صلاة \(name)")

        // MARK: - Confirmed Prayer

        case .confirmed:

            Button(action: action) {

                Image(systemName: "checkmark")
                    .font(
                        .system(
                            size: 18 * scale,
                            weight: .bold
                        )
                    )
                    .foregroundStyle(
                        Color(
                            red: 0,
                            green: 0.65,
                            blue: 0.43
                        )
                    )
                    .frame(
                        width: 38 * scale,
                        height: 38 * scale
                    )
                    .background(.white, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                "تم تسجيل صلاة \(name)"
            )
            .accessibilityHint(
                "اضغط لطلب إلغاء التسجيل"
            )
        }
    }
}
