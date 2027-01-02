import SwiftUI

// MARK: - Tutorial Target Preference

struct TutorialTargetKey: PreferenceKey {

    static var defaultValue:
        [TutorialStep: Anchor<CGRect>] {
        [:]
    }

    static func reduce(
        value: inout [TutorialStep: Anchor<CGRect>],
        nextValue: () -> [TutorialStep: Anchor<CGRect>]
    ) {

        value.merge(nextValue()) { _, new in
            new
        }
    }
}

// MARK: - Tutorial Target Modifier

extension View {

    func tutorialTarget(
        _ step: TutorialStep
    ) -> some View {

        anchorPreference(
            key: TutorialTargetKey.self,
            value: .bounds
        ) { anchor in

            [step: anchor]
        }
    }
}

// MARK: - Spotlight Shape

private struct SpotlightShape: Shape {

    let target: CGRect
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {

        var path = Path()

        path.addRect(rect)

        path.addRoundedRect(
            in: target,
            cornerSize: CGSize(
                width: cornerRadius,
                height: cornerRadius
            )
        )

        return path
    }
}

// MARK: - Tutorial Spotlight

@MainActor
struct TutorialSpotlight: View {

    let model: TutorialViewModel
    let target: CGRect

    // MARK: - Actions

    var onOpenSettings: (() -> Void)? = nil

    var onFinish: (() -> Void)? = nil

    var onPracticeTap:
        ((TutorialStep) -> Void)? = nil

    var onNavigate:
        ((PrayerTab) -> Void)? = nil

    var onOpenWatch:
        (() -> Void)? = nil

    var onReturnHome:
        (() -> Void)? = nil

    // MARK: - Language

    private let language = DemoLanguage.shared

    // MARK: - Accessibility

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @Environment(\.dismiss)
    private var dismiss

    // MARK: - Interface State

    @State private var animateArrow = false

    @State private var showPracticeRemoval = false

    // MARK: - Colors

    private let gold = Color(.appYellow)

    private let navy = Color(
        red: 0.065,
        green: 0.09,
        blue: 0.19
    )

    private let successGreen = Color(
        red: 0.35,
        green: 0.89,
        blue: 0.65
    )

    // MARK: - Main Interface

    var body: some View {

        ZStack {

            if model.isIntroduction {

                introduction
                    .transition(.opacity)

            } else if let step = model.currentStep {

                spotlight(for: step)
            }
        }
        .environment(
            \.layoutDirection,
            language.layoutDirection
        )
        .environment(
            \.locale,
            language.locale
        )
        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.25),
            value: model.phase
        )
        .onAppear {

            guard !reduceMotion else {
                return
            }

            withAnimation(
                .easeInOut(duration: 0.9)
                    .repeatForever(autoreverses: true)
            ) {

                animateArrow = true
            }
        }

        // Reads each step as it appears.
        .onChange(of: model.currentMessage, initial: true) { _, message in
            PhoneVoice.play(PhoneVoice.line(message))
        }
        // MARK: Practice Removal Alert

        .alert(
            language.text(
                "إلغاء تسجيل الصلاة",
                "Remove Prayer Record"
            ),
            isPresented: $showPracticeRemoval
        ) {

            Button(
                language.text(
                    "إلغاء التسجيل",
                    "Remove Record"
                ),
                role: .destructive
            ) {
                PhoneVoice.play(PhoneVoice.line(language.text(
                    "إلغاء التسجيل",
                    "Remove Record"
                )))


                model.confirmPracticeRemoval()
            }

            Button(
                language.text(
                    "تراجع",
                    "Cancel"
                ),
                role: .cancel
            ) {
                PhoneVoice.play(PhoneVoice.line(language.text(
                    "تراجع",
                    "Cancel"
                )))


                model.cancelPracticeRemoval()
            }

        } message: {

            Text(
                verbatim: language.text(
                    "هل تريد التراجع عن تسجيل الصلاة التجريبية؟",
                    "Would you like to undo this practice entry?"
                )
            )
            .speaks(language.text(
                    "هل تريد التراجع عن تسجيل الصلاة التجريبية؟",
                    "Would you like to undo this practice entry?"
                ))
        }
    }

    // MARK: - Introduction

    private var introduction: some View {

        ZStack {

            Color.black
                .opacity(0.62)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { }

            GeometryReader { geo in

                ScrollView {

                    VStack(spacing: 0) {

                        // Illustration

                        ZStack {

                            Circle()
                                .fill(gold.opacity(0.12))
                                .frame(
                                    width: 80,
                                    height: 80
                                )

                            Image(
                                systemName: "hand.tap.fill"
                            )
                            .font(
                                .system(
                                    size: 36,
                                    weight: .medium
                                )
                            )
                            .foregroundStyle(gold)
                        }
                        .accessibilityHidden(true)
                        .padding(.bottom, 22)

                        // Title

                        Text(
                            verbatim: language.text(
                                "تعرّف على وَذَكِّرْ",
                                "Explore وَذَكِّرْ"
                            )
                        )
                        .speaks(language.text(
                                "تعرّف على وَذَكِّرْ",
                                "Explore وَذَكِّرْ"
                            ))
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 10)

                        // Description

                        Text(
                            verbatim: language.text(
                                "خلّنا نتعرّف على التطبيق بخطوات بسيطة",
                                "Learn how to use the app in a few simple steps."
                            )
                        )
                        .speaks(language.text(
                                "خلّنا نتعرّف على التطبيق بخطوات بسيطة",
                                "Learn how to use the app in a few simple steps."
                            ))
                        .font(.body)
                        .foregroundStyle(
                            .white.opacity(0.85)
                        )
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .fixedSize(
                            horizontal: false,
                            vertical: true
                        )
                        .padding(.bottom, 26)

                        // Start Tutorial

                        Button {
                            PhoneVoice.play(PhoneVoice.line(language.text(
                                    "ابدأ الشرح",
                                    "Start Tutorial"
                                )))


                            model.startHomeTutorial()

                        } label: {

                            Text(
                                verbatim: language.text(
                                    "ابدأ الشرح",
                                    "Start Tutorial"
                                )
                            )
                            .font(.headline)
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(
                                gold,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)

                        // Skip Tutorial

                        Button {
                            PhoneVoice.play(PhoneVoice.line(language.text(
                                    "تخطي",
                                    "Skip"
                                )))


                            finishTutorial()

                        } label: {

                            Text(
                                verbatim: language.text(
                                    "تخطي",
                                    "Skip"
                                )
                            )
                            .font(.body)
                            .foregroundStyle(
                                .white.opacity(0.85)
                            )
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 48)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 32)
                    .padding(.bottom, 16)
                    .background {

                        RoundedRectangle(
                            cornerRadius: 30,
                            style: .continuous
                        )
                        .fill(navy.opacity(0.97))
                        .overlay {

                            RoundedRectangle(
                                cornerRadius: 30,
                                style: .continuous
                            )
                            .strokeBorder(
                                .white.opacity(0.16),
                                lineWidth: 1
                            )
                        }
                    }
                    .frame(maxWidth: 350)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: geo.size.height
                    )
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - Spotlight

    private func spotlight(
        for step: TutorialStep
    ) -> some View {

        GeometryReader { geo in

            let highlighted = target.insetBy(
                dx: -5,
                dy: -5
            )

            let spaceAbove =
                highlighted.minY -
                geo.safeAreaInsets.top

            let spaceBelow =
                geo.size.height -
                highlighted.maxY -
                geo.safeAreaInsets.bottom

            let showBelow = spaceBelow >= spaceAbove

            let arrowX = min(
                max(highlighted.midX, 24),
                geo.size.width - 24
            )

            let availableHeight = max(
                0,
                (showBelow ? spaceBelow : spaceAbove) - 54
            )

            let instructionY = showBelow
                ? highlighted.maxY + 46 + availableHeight / 2
                : highlighted.minY - 46 - availableHeight / 2

            ZStack(alignment: .topLeading) {

                // MARK: Dimmed Background

                SpotlightShape(
                    target: highlighted,
                    cornerRadius: cornerRadius(
                        for: model.highlightStep ?? step
                    )
                )
                .fill(
                    Color.black.opacity(0.66),
                    style: FillStyle(eoFill: true)
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                // MARK: Interaction Protection

                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { }
                    .accessibilityHidden(true)

                // MARK: Highlight Border

                RoundedRectangle(
                    cornerRadius: cornerRadius(
                        for: model.highlightStep ?? step
                    ),
                    style: .continuous
                )
                .stroke(
                    model.practiceCompleted
                        ? successGreen
                        : gold.opacity(0.9),
                    lineWidth: 1.5
                )
                .frame(
                    width: highlighted.width,
                    height: highlighted.height
                )
                .position(
                    x: highlighted.midX,
                    y: highlighted.midY
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                // MARK: Interactive Target

                if isInteractive(step) {

                    Button {

                        handleTargetTap(step)

                    } label: {

                        Color.clear
                            .frame(
                                width: max(
                                    highlighted.width,
                                    44
                                ),
                                height: max(
                                    highlighted.height,
                                    44
                                )
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(
                        x: highlighted.midX,
                        y: highlighted.midY
                    )
                    .accessibilityLabel(
                        Text(
                            verbatim: model.currentMessage
                        )
                    )
                }

                // MARK: Directional Arrow

                Image(
                    systemName: showBelow
                        ? "arrow.up"
                        : "arrow.down"
                )
                .font(
                    .system(
                        size: 25,
                        weight: .semibold
                    )
                )
                .foregroundStyle(
                    model.practiceCompleted
                        ? successGreen
                        : gold
                )
                .offset(
                    y: reduceMotion
                        ? 0
                        : (animateArrow ? 3 : -3)
                )
                .position(
                    x: arrowX,
                    y: showBelow
                        ? highlighted.maxY + 23
                        : highlighted.minY - 23
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                // MARK: Tutorial Instructions

                ScrollView {

                    instructions(for: step)
                        .padding(.horizontal, 26)
                        .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .frame(
                    width: geo.size.width,
                    height: availableHeight
                )
                .defaultScrollAnchor(
                    showBelow ? .top : .bottom
                )
                .id(step)
                .position(
                    x: geo.size.width / 2,
                    y: instructionY
                )
            }
            .frame(
                width: geo.size.width,
                height: geo.size.height
            )
            .contentShape(Rectangle())

            // Preserve physical swipe directions
            // regardless of the selected language.

            .simultaneousGesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { value in

                        handleSwipe(
                            value.translation
                        )
                    }
            )
            .environment(
                \.layoutDirection,
                .leftToRight
            )
        }
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - Interactive Targets

    private func isInteractive(
        _ step: TutorialStep
    ) -> Bool {

        switch step {

        case .prayerConfirmation:

            return !model.practice.didConfirm

        case .prayerRemoval:

            return !model.practice.didRemove

        case .yesterday:

            return !model.practice.returnedToToday

        case .watchIndicator:

            return onOpenWatch != nil

        case .settings:

            return onOpenSettings != nil

        default:

            return false
        }
    }

    // MARK: - Handle Target Tap

    private func handleTargetTap(
        _ step: TutorialStep
    ) {

        guard model.currentStep == step else {
            return
        }

        switch step {

        case .prayerConfirmation:

            guard !model.practice.didConfirm else {
                return
            }

            if let onPracticeTap {

                onPracticeTap(step)

            } else if let entryID =
                        model.practice.practiceEntryID {

                model.confirmPracticePrayer(
                    entryID: entryID
                )
            }

        case .prayerRemoval:

            guard !model.practice.didRemove else {
                return
            }

            if let onPracticeTap {

                onPracticeTap(step)

            } else if let entryID =
                        model.practice.practiceEntryID {

                model.requestPracticeRemoval(
                    entryID: entryID
                )
            }

            if model.practice.showRemovalConfirmation {

                showPracticeRemoval = true
            }

        case .yesterday:

            if model.practice.visitedYesterday {

                navigate(to: .today)

            } else {

                navigate(to: .yesterday)
            }

        case .watchIndicator:

            onOpenWatch?()

        case .settings:

            onOpenSettings?()

        default:

            break
        }
    }

    // MARK: - Swipe Handling

    private func handleSwipe(
        _ translation: CGSize
    ) {

        guard model.currentStep == .yesterday,
              !model.practice.returnedToToday
        else {
            return
        }

        let horizontal = translation.width

        let vertical = translation.height

        guard abs(horizontal) > abs(vertical),
              abs(horizontal) > 45
        else {
            return
        }

        // Swipe right to view yesterday.

        if horizontal > 0 &&
            !model.practice.visitedYesterday {

            navigate(to: .yesterday)

            return
        }

        // Swipe left to return to today.

        if horizontal < 0 &&
            model.practice.visitedYesterday {

            navigate(to: .today)
        }
    }

    // MARK: - Navigate Between Days

    private func navigate(
        to tab: PrayerTab
    ) {

        guard let onNavigate else {
            return
        }

        withAnimation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.3)
        ) {

            onNavigate(tab)
        }
    }

    // MARK: - Instructions

    private func instructions(
        for step: TutorialStep
    ) -> some View {

        VStack(spacing: 16) {

            // Practice Indicator

            if step == .prayerConfirmation ||
                step == .prayerRemoval {

                practiceLabel
            }

            // Success Feedback

            if model.practiceCompleted {

                Image(
                    systemName: "checkmark.circle.fill"
                )
                .font(.system(size: 30))
                .foregroundStyle(successGreen)
                .accessibilityHidden(true)
                .transition(
                    .scale.combined(with: .opacity)
                )
            }

            // Dynamic Instructions

            Text(verbatim: model.currentMessage)
            .speaks(model.currentMessage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
                .shadow(
                    color: .black.opacity(0.35),
                    radius: 4
                )
                .accessibilityAddTraits(.isHeader)
                .contentTransition(.opacity)

            // Progress Dots

            progressDots

            // Navigation

            navigationButtons(for: step)

            // Skip or Finish

            if step == .settings {

                Button {
                    PhoneVoice.play(PhoneVoice.line(language.text(
                            "إنهاء الشرح",
                            "Finish Tutorial"
                        )))


                    finishTutorial()

                } label: {

                    Text(
                        verbatim: language.text(
                            "إنهاء الشرح",
                            "Finish Tutorial"
                        )
                    )
                    .font(.body)
                    .foregroundStyle(
                        .white.opacity(0.85)
                    )
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)

            } else if !model.isLastStep {

                Button {
                    PhoneVoice.play(PhoneVoice.line(language.text(
                            "تخطي الشرح",
                            "Skip Tutorial"
                        )))


                    finishTutorial()

                } label: {

                    Text(
                        verbatim: language.text(
                            "تخطي الشرح",
                            "Skip Tutorial"
                        )
                    )
                    .font(.body)
                    .foregroundStyle(
                        .white.opacity(0.8)
                    )
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 340)
        .padding(.vertical, 8)
        .environment(
            \.layoutDirection,
            language.layoutDirection
        )
        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.25),
            value: model.practiceCompleted
        )
    }

    // MARK: - Practice Label

    private var practiceLabel: some View {

        HStack(spacing: 6) {

            Image(systemName: "hand.tap")
                .accessibilityHidden(true)

            Text(
                verbatim: language.text(
                    "تجربة فقط، لن يتم الحفظ",
                    "Practice only. Nothing will be saved."
                )
            )
            .speaks(language.text(
                    "تجربة فقط، لن يتم الحفظ",
                    "Practice only. Nothing will be saved."
                ))
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(gold)
        .multilineTextAlignment(.center)
    }

    // MARK: - Progress Dots

    private var progressDots: some View {

        HStack(spacing: 7) {

            ForEach(
                0..<model.totalSteps,
                id: \.self
            ) { index in

                Capsule()
                    .fill(
                        index == model.currentIndex
                            ? gold
                            : Color.white.opacity(0.32)
                    )
                    .frame(
                        width: index == model.currentIndex
                            ? 19
                            : 7,
                        height: 7
                    )
            }
        }
        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.2),
            value: model.currentIndex
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text(
                verbatim: language.text(
                    "الخطوة \(model.currentIndex + 1) من \(model.totalSteps)",
                    "Step \(model.currentIndex + 1) of \(model.totalSteps)"
                )
            )
        )
    }

    // MARK: - Navigation Buttons

    private func navigationButtons(
        for step: TutorialStep
    ) -> some View {

        HStack(spacing: 12) {

            // Previous Button

            if model.canGoBack {

                Button {
                    PhoneVoice.play(PhoneVoice.line(language.text(
                            "السابق",
                            "Back"
                        )))


                    previousStep()

                } label: {

                    Text(
                        verbatim: language.text(
                            "السابق",
                            "Back"
                        )
                    )
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background {

                        Capsule()
                            .fill(
                                Color.white.opacity(0.14)
                            )
                            .overlay {

                                Capsule()
                                    .strokeBorder(
                                        .white.opacity(0.2),
                                        lineWidth: 1
                                    )
                            }
                    }
                }
                .buttonStyle(.plain)
            }

            // Next Button

            Button {
                PhoneVoice.play(PhoneVoice.line(buttonTitle(for: step)))


                nextStep(step)

            } label: {

                Text(
                    verbatim: buttonTitle(for: step)
                )
                .font(.headline)
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    gold,
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: 320)
    }

    // MARK: - Previous Step

    private func previousStep() {

        if model.isSettingsTutorial &&
            model.isFirstStep {

            model.returnToHomeTutorial()

            if let onReturnHome {

                onReturnHome()

            } else {

                dismiss()
            }

            return
        }

        if model.currentStep == .yesterday {

            onNavigate?(.today)
        }

        model.previous()
    }

    // MARK: - Next Step

    private func nextStep(
        _ step: TutorialStep
    ) {

        if step == .settings {

            onOpenSettings?()

            return
        }

        if step == .yesterday {

            onNavigate?(.today)
        }

        if model.isLastStep {

            finishTutorial()

        } else {

            model.next()
        }
    }

    // MARK: - Button Title

    private func buttonTitle(
        for step: TutorialStep
    ) -> String {

        if step == .settings {

            return language.text(
                "استكشاف الإعدادات",
                "Explore Settings"
            )
        }

        if model.isLastStep {

            return language.text(
                "إنهاء",
                "Finish"
            )
        }

        return language.text(
            "التالي",
            "Next"
        )
    }

    // MARK: - Finish Tutorial

    private func finishTutorial() {

        onNavigate?(.today)

        model.finish()

        onFinish?()
    }

    // MARK: - Highlight Shape

    private func cornerRadius(
        for step: TutorialStep
    ) -> CGFloat {

        switch step {

        case .settings,
             .watchIndicator,
             .prayerRemoval,
             .saveSettings:

            return 100

        case .prayerConfirmation:

            return 24

        case .prayerCountdown:

            return 18

        case .yesterday:

            return 22

        default:

            return 14
        }
    }
}
