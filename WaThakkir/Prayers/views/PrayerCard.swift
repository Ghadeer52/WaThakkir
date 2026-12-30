import SwiftUI

// MARK: - Prayer Card

struct PrayerCard: View {

    let name: String
    let time: String
    let state: PrayerState
    let scale: CGFloat
    var isPrayerTime: Bool = false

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

    // MARK: - Expanded State

    private var expanded: Bool {

        isPrayerTime || countdown != nil
    }

    // MARK: - Card Layout

    var body: some View {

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

            // MARK: - Expanded Card Content

            if expanded {

                VStack(spacing: 0) {

                    // Divider

                    Rectangle()
                        .fill(.white.opacity(0.24))
                        .frame(height: scale)

                    if isPrayerTime {

                        prayerTimeMessage

                    } else if let countdown {

                        countdownRow(countdown)
                    }
                }

                .padding(.leading, 28 * scale)
                .padding(.trailing, 32 * scale)
                .transition(.opacity)
            }
        }

        .lineLimit(1)

        .minimumScaleFactor(0.75)

        .environment(
            \.layoutDirection,
            .rightToLeft
        )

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
                .white.opacity(
                    expanded ? 0.56 : 0.23
                )
            )
        )
    }

    // MARK: - Prayer Time Message

    private var prayerTimeMessage: some View {

        Text("حان الآن وقت الصلاة")
            .font(
                .custom(
                    "GeezaPro-Bold",
                    fixedSize: 25 * scale
                )
            )
            .foregroundStyle(gold)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8 * scale)
            .frame(height: 89 * scale)
            .transition(.opacity)
            .accessibilityLabel(
                "حان الآن وقت صلاة \(name)"
            )
    }

    // MARK: - Countdown Row

    private func countdownRow(
        _ countdown: String
    ) -> some View {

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

            Text(verbatim: countdown)
                .font(
                    .custom(
                        "GeezaPro-Bold",
                        fixedSize: 33 * scale
                    )
                )
                .monospacedDigit()
                .foregroundStyle(gold)
                .minimumScaleFactor(0.65)
                .environment(
                    \.layoutDirection,
                    countdown.contains(":")
                        ? .leftToRight
                        : .rightToLeft
                )
        }

        .padding(.bottom, 8 * scale)
        .frame(height: 89 * scale)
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
                .accessibilityLabel(
                    "لم يحن وقت صلاة \(name)"
                )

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
                        .frame(
                            width: 44,
                            height: 44
                        )
                }

                .contentShape(Rectangle())
            }

            .buttonStyle(.plain)

            .accessibilityLabel(
                "تسجيل صلاة \(name)"
            )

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
                    .background(
                        .white,
                        in: Circle()
                    )
                    .frame(
                        width: 44,
                        height: 44
                    )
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

// MARK: - Previews

#if DEBUG

#Preview("Prayer Cards") {

    ZStack {

        SkyBackground(palette: .isha)

        VStack(spacing: 12) {

            PrayerCard(
                name: "الفجر",
                time: "٥:١٥ ص",
                state: .confirmed,
                scale: 0.9
            ) {}

            PrayerCard(
                name: "الظهر",
                time: "١١:٥٦ ص",
                state: .unconfirmed,
                scale: 0.9
            ) {}

            PrayerCard(
                name: "العصر",
                time: "٣:٠٠ م",
                state: .unconfirmed,
                scale: 0.9,
                isPrayerTime: true
            ) {}

            PrayerCard(
                name: "المغرب",
                time: "٥:١٧ م",
                state: .future,
                scale: 0.9
            ) {}

            PrayerCard(
                name: "العشاء",
                time: "٦:٤٧ م",
                state: .future,
                scale: 0.9
            ) {}
        }
        .frame(width: 356)
    }
    .environment(\.layoutDirection, .rightToLeft)
}

#Preview("Countdown With Seconds") {

    ZStack {

        SkyBackground(palette: .fajr)

        PrayerCard(
            name: "الفجر",
            time: "٥:١٥ ص",
            state: .upcoming("١:١٧:٠٠"),
            scale: 0.9
        ) {}
        .frame(width: 356)
    }
    .environment(\.layoutDirection, .rightToLeft)
}

#Preview("Countdown Under One Hour") {

    ZStack {

        SkyBackground(palette: .maghrib)

        PrayerCard(
            name: "المغرب",
            time: "٥:١٧ م",
            state: .upcoming("١٥ دقيقة"),
            scale: 0.9
        ) {}
        .frame(width: 356)
    }
    .environment(\.layoutDirection, .rightToLeft)
}

#endif
