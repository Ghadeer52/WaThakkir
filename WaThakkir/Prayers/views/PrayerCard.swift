import SwiftUI

// MARK: - Prayer Card

@MainActor
struct PrayerCard: View {

    let name: String
    let time: String
    let state: PrayerState
    let scale: CGFloat

    var isPrayerTime: Bool = false

    // MARK: - VoiceOver

    var spokenTime: String? = nil
    var spokenCountdown: String? = nil
    var voiceLines: [String] = []

    // MARK: - Tutorial

    var tutorialTargetsEnabled: Bool = true

    var tutorialPreviewConfirmed: Bool? = nil

    var tutorialAction: (() -> Void)? = nil

    let action: () -> Void

    // MARK: - Language

    private let language = DemoLanguage.shared

    // MARK: - Dynamic Type

    @Environment(\.dynamicTypeSize)
    private var typeSize

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @ScaledMetric(relativeTo: .title2)
    private var type: CGFloat = 1

    private var stacked: Bool {

        typeSize >= .xxxLarge ||
        (language.isEnglish && typeSize >= .xxLarge)
    }

    private func textSize(
        _ size: CGFloat
    ) -> CGFloat {

        size * scale * type
    }

    private var iconScale: CGFloat {

        scale * min(max(type, 1), 1.6)
    }

    // MARK: - Colors

    private let gold = Color(
        red: 1,
        green: 0.85,
        blue: 0.52
    )

    // MARK: - Display State

    private var displayState: PrayerState {

        guard let tutorialPreviewConfirmed else {
            return state
        }

        switch state {

        case .confirmed, .unconfirmed:

            return tutorialPreviewConfirmed
                ? .confirmed
                : .unconfirmed

        case .future, .upcoming:

            return state
        }
    }

    // MARK: - Display Name

    private var displayName: String {

        language.prayerName(name)
    }

    // MARK: - Display Time

    private var displayTime: String {

        language.prayerTime(time)
    }

    // MARK: - Countdown

    private var countdown: String? {

        if case .upcoming(let text) = displayState {

            return language.countdown(text)
        }

        return nil
    }

    // MARK: - Expanded State

    private var expanded: Bool {

        isPrayerTime || countdown != nil
    }

    // MARK: - Card Action

    private func handleAction() {

        if let tutorialAction {

            tutorialAction()

            return
        }

        guard tutorialPreviewConfirmed == nil else {
            return
        }

        if state == .unconfirmed {
            PhoneVoice.play(Array(voiceLines.prefix(1)) + ["ios_logged"])
        }

        action()
    }

    // MARK: - Card Layout

    var body: some View {

        let shape = RoundedRectangle(
            cornerRadius: 25 * scale,
            style: .circular
        )

        VStack(spacing: 0) {

            // MARK: Prayer Information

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

            // MARK: Expanded Card Content

            if expanded {

                VStack(spacing: 0) {

                    Rectangle()
                        .fill(.white.opacity(0.24))
                        .frame(height: scale)

                    if isPrayerTime {

                        prayerTimeMessage

                    } else if let countdown {

                        countdownRow(countdown)
                            .tutorialTarget(.prayerCountdown)
                    }
                }
                .padding(.horizontal, 28 * scale)
            }
        }
        .lineLimit(stacked ? nil : 1)
        .minimumScaleFactor(0.75)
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

        // Tapping the card reads it. The status button still records the prayer.
        .contentShape(shape)
        .onTapGesture {
            if tutorialPreviewConfirmed == nil {
                PhoneVoice.play(voiceLines)
            }
        }

        // MARK: Tutorial Visibility

        .transformPreference(
            TutorialTargetKey.self
        ) { targets in

            if !tutorialTargetsEnabled {

                targets.removeAll()
            }
        }

        // MARK: Tutorial Animation

        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.25),
            value: tutorialPreviewConfirmed
        )

        // MARK: VoiceOver

        .accessibilityElement(children: .ignore)

        .accessibilityLabel(
            Text(
                verbatim: language.isEnglish
                    ? "\(displayName) prayer"
                    : "صلاة \(displayName)"
            )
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

                handleAction()
            }
        }

        // MARK: Language and Direction

        .demoLanguageEnvironment(language)
    }

    // MARK: - VoiceOver Text

    private var canTap: Bool {

        displayState == .unconfirmed ||
        displayState == .confirmed
    }

    private var spokenValue: String {

        var parts = [

            language.isEnglish
                ? displayTime
                : spokenTime ?? time
        ]

        if isPrayerTime {

            parts.append(
                language.text(
                    "حان الآن وقت الصلاة",
                    "It's time to pray"
                )
            )
        }

        switch displayState {

        case .future:

            parts.append(
                language.text(
                    "لم يحن وقتها",
                    "Prayer time has not started yet"
                )
            )

        case .upcoming(let text):

            if language.isEnglish {

                parts.append(
                    "Time until Adhan: \(language.countdown(text))"
                )

            } else {

                parts.append(
                    "باقي على الأذان \(spokenCountdown ?? text)"
                )
            }

        case .unconfirmed:

            parts.append(
                language.text(
                    "لم تُسجَّل بعد",
                    "Not recorded yet"
                )
            )

        case .confirmed:

            parts.append(
                language.text(
                    "تم تسجيلها",
                    "Prayer recorded"
                )
            )
        }

        return parts.joined(
            separator: language.isEnglish
                ? ", "
                : "، "
        )
    }

    private var spokenHint: String {

        switch displayState {

        case .unconfirmed:

            return language.text(
                "يسجّل أنك صليتها",
                "Records that you have prayed"
            )

        case .confirmed:

            return language.text(
                "يطلب إلغاء التسجيل",
                "Asks whether to remove the prayer record"
            )

        case .future, .upcoming:

            return ""
        }
    }

    // MARK: - Information in One Row

    private var rowInformation: some View {

        HStack(spacing: 0) {

            nameText
                .frame(
                    width: expanded
                        ? nil
                        : textSize(
                            language.isEnglish ? 86 : 82
                        ),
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

                if displayState != .unconfirmed {

                    indicator
                }
            }

            timeText

            if displayState == .unconfirmed {

                indicator
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
    }

    // MARK: - Prayer Name

    private var nameText: some View {

        Text(verbatim: displayName)
            .font(
                language.isEnglish
                    ? .system(
                        size: textSize(19),
                        weight: .semibold
                    )
                    : .custom(
                        "GeezaPro-Bold",
                        fixedSize: textSize(23)
                    )
            )
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    // MARK: - Prayer Time

    private var timeText: some View {

        Text(verbatim: displayTime)
            .font(
                language.isEnglish
                    ? .system(
                        size: textSize(expanded ? 19 : 16),
                        weight: .regular
                    )
                    : .custom(
                        "GeezaPro",
                        fixedSize: textSize(expanded ? 22 : 18)
                    )
            )
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    // MARK: - Prayer Time Message

    private var prayerTimeMessage: some View {

        Text(
            verbatim: language.text(
                "حان الآن وقت الصلاة",
                "It's time to pray"
            )
        )
        .font(
            language.isEnglish
                ? .system(
                    size: textSize(22),
                    weight: .semibold
                )
                : .custom(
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
            : AnyLayout(
                HStackLayout(spacing: 0)
            )

        return layout {

            Text(
                verbatim: language.text(
                    "باقي على الأذان",
                    "Time until Adhan"
                )
            )
            .font(
                language.isEnglish
                    ? .system(
                        size: textSize(16),
                        weight: .regular
                    )
                    : .custom(
                        "GeezaPro",
                        fixedSize: textSize(19)
                    )
            )
            .foregroundStyle(
                .white.opacity(0.9)
            )
            .lineLimit(stacked ? nil : 1)
            .minimumScaleFactor(0.75)

            if !stacked {

                Spacer(minLength: 8)
            }

            Text(verbatim: countdown)
                .font(
                    language.isEnglish
                        ? .system(
                            size: textSize(
                                countdown.contains(":")
                                    ? 28
                                    : 23
                            ),
                            weight: .bold
                        )
                        : .custom(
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
                    countdown.contains(":") ||
                    language.isEnglish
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
        let target = max(44, diameter)

        switch displayState {

        // MARK: Future Prayer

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
                .frame(
                    width: target,
                    height: target
                )

        // MARK: Upcoming Prayer

        case .upcoming:

            ZStack {

                Circle()
                    .strokeBorder(
                        gold,
                        lineWidth: 2.3 * scale
                    )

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
            .frame(
                width: target,
                height: target
            )
            .environment(
                \.layoutDirection,
                .leftToRight
            )

        // MARK: Unconfirmed Prayer

        case .unconfirmed:

            Button {

                handleAction()

            } label: {

                HStack(
                    spacing: max(4, 34 * scale - 22)
                ) {

                    Text(
                        verbatim: language.text(
                            "صليتها",
                            "I've prayed"
                        )
                    )
                    .font(
                        language.isEnglish
                            ? .system(
                                size: textSize(13),
                                weight: .semibold
                            )
                            : .custom(
                                "GeezaPro-Bold",
                                fixedSize: textSize(15)
                            )
                    )
                    .foregroundStyle(
                        .black.opacity(0.8)
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(
                        .horizontal,
                        stacked ? 16 : 0
                    )
                    .padding(
                        .vertical,
                        stacked ? 6 : 0
                    )
                    .frame(
                        minWidth: (
                            language.isEnglish ? 84 : 76
                        ) * scale,
                        minHeight: 34 * scale
                    )
                    .background(
                        .white.opacity(0.82),
                        in: Capsule()
                    )

                    Text(
                        verbatim: language.text(
                            "؟",
                            "?"
                        )
                    )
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
            .tutorialTarget(.prayerConfirmation)
            .transition(
                .opacity.combined(
                    with: .scale(scale: 0.95)
                )
            )

        // MARK: Confirmed Prayer

        case .confirmed:

            Button {

                handleAction()

            } label: {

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
            .tutorialTarget(.prayerRemoval)
            .transition(
                .opacity.combined(
                    with: .scale(scale: 0.85)
                )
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
}

#Preview("Tutorial Practice") {

    ZStack {

        SkyBackground(palette: .dhuhr)

        PrayerCard(
            name: "الفجر",
            time: "٥:١٥ ص",
            state: .unconfirmed,
            scale: 0.9,
            tutorialPreviewConfirmed: true
        ) {}
        .frame(width: 356)
    }
}

#endif
