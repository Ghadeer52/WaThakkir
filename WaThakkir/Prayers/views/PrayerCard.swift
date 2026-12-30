import SwiftUI

// MARK: - Prayer Card

struct PrayerCard: View {

    let name: String
    let time: String
    let state: PrayerState
    let scale: CGFloat
    var isPrayerTime: Bool = false

    /// What VoiceOver says for the time and the countdown,
    /// because "٥:١٥ ص" and "١:١٧:٠٠" aren't clear when read aloud.
    var spokenTime: String? = nil
    var spokenCountdown: String? = nil

    let action: () -> Void

    // MARK: - Dynamic Type

    @Environment(\.dynamicTypeSize)
    private var typeSize

    /// 1 at the default text size, and grows with the user's setting.
    @ScaledMetric(relativeTo: .title2)
    private var type: CGFloat = 1

    /// One row can't hold the name, the time and the button at these sizes.
    private var stacked: Bool {

        typeSize >= .xxxLarge
    }

    /// Design size x card width x the user's text size.
    private func textSize(
        _ size: CGFloat
    ) -> CGFloat {

        size * scale * type
    }

    /// The circles grow too, but less than the text.
    private var iconScale: CGFloat {

        scale * min(max(type, 1), 1.6)
    }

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

            Group {

                if stacked {

                    stackedInformation

                } else {

                    rowInformation
                }
            }

            .padding(.leading, 28 * scale)

            .padding(.trailing, 43 * scale - 22)

            .padding(.top, expanded ? 9 * scale : 0)

            .padding(.vertical, stacked ? 14 * scale : 0)

            .frame(
                minHeight: (expanded ? 90 : 86) * scale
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

        .lineLimit(stacked ? nil : 1)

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

        // MARK: - VoiceOver

        // The whole card is one element: name, time, then state.
        .accessibilityElement(children: .ignore)

        .accessibilityLabel(
            Text("صلاة \(name)")
        )

        .accessibilityValue(
            Text(verbatim: spokenValue)
        )

        .accessibilityHint(
            Text(verbatim: spokenHint)
        )

        .accessibilityAddTraits(
            canTap ? .isButton : []
        )

        .accessibilityAction {

            if canTap {

                action()
            }
        }
    }

    // MARK: - VoiceOver Text

    private var canTap: Bool {

        state == .unconfirmed || state == .confirmed
    }

    private var spokenValue: String {

        var parts = [spokenTime ?? time]

        if isPrayerTime {

            parts.append(
                String(localized: "حان الآن وقت الصلاة")
            )
        }

        switch state {

        case .future:

            parts.append(
                String(localized: "لم يحن وقتها")
            )

        case .upcoming(let text):

            parts.append(
                String(localized: "باقي على الأذان \(spokenCountdown ?? text)")
            )

        case .unconfirmed:

            // Never "not prayed": it only isn't recorded.
            parts.append(
                String(localized: "لم تُسجَّل بعد")
            )

        case .confirmed:

            parts.append(
                String(localized: "تم تسجيلها")
            )
        }

        return parts.joined(separator: "، ")
    }

    private var spokenHint: String {

        switch state {

        case .unconfirmed:

            String(localized: "يسجّل أنك صليتها")

        case .confirmed:

            String(localized: "يطلب إلغاء التسجيل")

        case .future, .upcoming:

            ""
        }
    }

    // MARK: - Information in One Row

    private var rowInformation: some View {

        HStack(spacing: 0) {

            nameText
                .frame(
                    width: expanded ? nil : textSize(82),
                    alignment: .leading
                )
                .padding(
                    .trailing,
                    (expanded ? 20 : 12) * scale
                )

            timeText

            Spacer(minLength: 4)

            indicator
        }
    }

    // MARK: - Information for Large Text

    private var stackedInformation: some View {

        VStack(
            alignment: .leading,
            spacing: 8 * scale
        ) {

            HStack(spacing: 8) {

                nameText

                Spacer(minLength: 4)

                if state != .unconfirmed {

                    indicator
                }
            }

            timeText

            if state == .unconfirmed {

                indicator
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
    }

    private var nameText: some View {

        Text(name)
            .font(
                .custom(
                    "GeezaPro-Bold",
                    fixedSize: textSize(23)
                )
            )
            .lineLimit(1)
    }

    private var timeText: some View {

        Text(time)
            .font(
                .custom(
                    "GeezaPro",
                    fixedSize: textSize(expanded ? 22 : 18)
                )
            )
            .lineLimit(1)
    }

    // MARK: - Prayer Time Message

    private var prayerTimeMessage: some View {

        Text("حان الآن وقت الصلاة")
            .font(
                .custom(
                    "GeezaPro-Bold",
                    fixedSize: textSize(25)
                )
            )
            .foregroundStyle(gold)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, stacked ? 12 * scale : 0)
            .padding(.bottom, (stacked ? 14 : 8) * scale)
            .frame(minHeight: 89 * scale)
            .transition(.opacity)
    }

    // MARK: - Countdown Row

    private func countdownRow(
        _ countdown: String
    ) -> some View {

        let layout = stacked
            ? AnyLayout(
                VStackLayout(
                    alignment: .leading,
                    spacing: 6 * scale
                )
            )
            : AnyLayout(HStackLayout(spacing: 0))

        return layout {

            Text("باقي على الأذان")
                .font(
                    .custom(
                        "GeezaPro",
                        fixedSize: textSize(19)
                    )
                )
                .foregroundStyle(
                    .white.opacity(0.9)
                )

            if !stacked {

                Spacer(minLength: 8)
            }

            Text(verbatim: countdown)
                .font(
                    .custom(
                        "GeezaPro-Bold",
                        fixedSize: textSize(33)
                    )
                )
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(gold)
                .minimumScaleFactor(0.65)
                .environment(
                    \.layoutDirection,
                    countdown.contains(":")
                        ? .leftToRight
                        : .rightToLeft
                )
        }

        .padding(.top, stacked ? 12 * scale : 0)
        .padding(.bottom, (stacked ? 14 : 8) * scale)
        .frame(
            maxWidth: .infinity,
            minHeight: 89 * scale,
            alignment: .leading
        )
    }

    // MARK: - Prayer Status Indicator

    @ViewBuilder
    private var indicator: some View {

        let scale = iconScale

        let diameter = 40 * scale

        // Never smaller than the 44-point touch target.
        let target = max(44, diameter)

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
                .frame(width: target, height: target)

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

            .frame(width: target, height: target)

            .environment(
                \.layoutDirection,
                .leftToRight
            )

        // MARK: - Unconfirmed Prayer

        case .unconfirmed:

            Button(action: action) {

                HStack(spacing: max(4, 34 * scale - 22)) {

                    Text("صليتها")
                        .font(
                            .custom(
                                "GeezaPro-Bold",
                                fixedSize: textSize(15)
                            )
                        )
                        .foregroundStyle(
                            .black.opacity(0.8)
                        )
                        .padding(.horizontal, stacked ? 16 : 0)
                        .padding(.vertical, stacked ? 6 : 0)
                        .frame(
                            minWidth: 76 * scale,
                            minHeight: 34 * scale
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
                            width: target,
                            height: target
                        )
                }

                .contentShape(Rectangle())
            }

            .buttonStyle(.plain)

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
                        width: target,
                        height: target
                    )
                    .contentShape(Rectangle())
            }

            .buttonStyle(.plain)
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

#Preview("Largest Text") {

    ZStack {

        SkyBackground(palette: .isha)

        ScrollView {

            VStack(spacing: 12) {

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
                    state: .upcoming("١:١٧:٠٠"),
                    scale: 0.9
                ) {}

                PrayerCard(
                    name: "العشاء",
                    time: "٦:٤٧ م",
                    state: .confirmed,
                    scale: 0.9
                ) {}
            }
            .frame(width: 356)
        }
    }
    .environment(\.layoutDirection, .rightToLeft)
    .dynamicTypeSize(.accessibility5)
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
