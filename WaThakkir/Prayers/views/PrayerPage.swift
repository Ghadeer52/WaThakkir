import SwiftUI
import UIKit
import Observation

// MARK: - Tutorial Practice View Model

@MainActor
@Observable
final class TutorialPractice {

    private(set) var practiceEntryID: PrayerEntry.ID?

    private(set) var practiceConfirmed: Bool?

    private(set) var didConfirm = false

    private(set) var didRemove = false

    private(set) var visitedYesterday = false

    private(set) var returnedToToday = false

    var showRemovalConfirmation = false

    // MARK: - Begin Practice

    func prepare(
        entryID: PrayerEntry.ID
    ) {

        guard practiceEntryID == nil else {
            return
        }

        practiceEntryID = entryID
        practiceConfirmed = nil
    }

    // MARK: - Practice Confirmation

    func confirm(
        entryID: PrayerEntry.ID
    ) {

        practiceEntryID = entryID
        practiceConfirmed = true

        didConfirm = true
        didRemove = false
    }

    // MARK: - Request Practice Removal

    func requestRemoval(
        entryID: PrayerEntry.ID
    ) {

        practiceEntryID = entryID
        showRemovalConfirmation = true
    }

    // MARK: - Confirm Practice Removal

    func removeConfirmation() {

        practiceConfirmed = false
        showRemovalConfirmation = false

        didRemove = true
    }

    // MARK: - Cancel Practice Removal

    func cancelRemoval() {

        showRemovalConfirmation = false
    }

    // MARK: - Practice Display State

    func confirmationState(
        for entryID: PrayerEntry.ID
    ) -> Bool? {

        guard entryID == practiceEntryID else {
            return nil
        }

        return practiceConfirmed
    }

    // MARK: - Yesterday Navigation

    func recordNavigation(
        to tab: PrayerTab
    ) {

        switch tab {

        case .yesterday:

            visitedYesterday = true

        case .today:

            if visitedYesterday {

                returnedToToday = true
            }
        }
    }

    // MARK: - Reset Practice

    func reset() {

        practiceEntryID = nil
        practiceConfirmed = nil

        didConfirm = false
        didRemove = false

        visitedYesterday = false
        returnedToToday = false

        showRemovalConfirmation = false
    }
}

// MARK: - Prayer Page

@MainActor
struct PrayerPage: View {

    @Bindable var model: PrayerViewModel

    let compact: Bool

    // MARK: - Language

    private let language = DemoLanguage.shared

    // MARK: - Tutorial

    @Environment(TutorialViewModel.self)
    private var tutorial: TutorialViewModel?

    @Environment(TutorialPractice.self)
    private var practice: TutorialPractice?

    // MARK: - Environment

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @Environment(\.scenePhase)
    private var phase

    // MARK: - Interface State

    @State private var showWatchSettings = false

    @State private var visiblePrayerIDs:
        Set<PrayerEntry.ID> = []

    private let sync = PhoneSync.shared

    // MARK: - Tutorial State

    private var isTutorial: Bool {

        tutorial?.isHomeTutorial == true
    }

    private var tutorialStep: TutorialStep? {

        tutorial?.currentStep
    }

    private var isPracticeStep: Bool {

        tutorialStep == .prayerConfirmation ||
        tutorialStep == .prayerRemoval
    }

    // MARK: - Watch Indicator Visibility

    private var showWatchIndicator: Bool {

        guard !model.isDemo else {
            return false
        }

        return !sync.isPaired ||
            !sync.isWatchAppInstalled
    }

    // MARK: - Page Layout

    var body: some View {

        VStack(spacing: 0) {

            // MARK: Swipe Navigation

            TabView(selection: $model.tab) {

                // Yesterday

                cards(
                    model.schedule.yesterday,
                    isToday: false
                )
                .accessibilityHidden(
                    model.tab != .yesterday
                )
                .tag(PrayerTab.yesterday)

                // Today

                cards(
                    model.schedule.today,
                    isToday: true
                )
                .accessibilityHidden(
                    model.tab != .today
                )
                .tag(PrayerTab.today)
            }
            .tabViewStyle(
                .page(indexDisplayMode: .never)
            )

            // MARK: Bottom Navigation

            bottomNavigation
        }

        // Preserve the physical swipe direction
        // in both languages.

        .environment(
            \.layoutDirection,
            language.pageDirection
        )

        // MARK: Watch Status

        .onAppear {

            sync.refreshState()
        }

        .onChange(of: phase) { _, newPhase in

            if newPhase == .active {

                sync.refreshState()
            }
        }

        // MARK: Tutorial Navigation

        .onChange(of: model.tab) { _, newTab in

            guard isTutorial,
                  tutorialStep == .yesterday
            else {
                return
            }

            practice?.recordNavigation(
                to: newTab
            )
        }

        // MARK: Prepare Tutorial Interaction

        .onChange(
            of: tutorialStep,
            initial: true
        ) { _, step in

            prepareTutorialStep(step)
        }

        // MARK: Reset Temporary Practice

        .onChange(
            of: tutorial?.isActive
        ) { _, active in

            if active == false {

                practice?.reset()

                if model.tab != .today {

                    model.tab = .today
                }
            }
        }

        // MARK: Watch Settings

        .sheet(isPresented: $showWatchSettings) {

            SettingsSheet(focusWatch: true)
                .demoLanguageEnvironment(language)
                .preferredColorScheme(.dark)
        }
    }

    // MARK: - Bottom Navigation

    private var bottomNavigation: some View {

        ZStack {

            // Centered Pagination Dots

            paginationDots
                .tutorialTarget(.yesterday)

            // Watch Indicator

            HStack(spacing: 0) {

                if showWatchIndicator {

                    watchButton
                        .tutorialTarget(.watchIndicator)
                        .transition(.opacity)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.25),
            value: showWatchIndicator
        )

        // Watch remains on the physical left.

        .environment(
            \.layoutDirection,
            .leftToRight
        )
    }

    // MARK: - Pagination Dots

    private var paginationDots: some View {

        HStack(spacing: 0) {

            ForEach(
                PrayerTab.allCases,
                id: \.self
            ) { tab in

                Button {

                    guard !isTutorial ||
                            tutorialStep == .yesterday
                    else {
                        return
                    }

                    withAnimation(
                        reduceMotion
                            ? nil
                            : .easeInOut(duration: 0.25)
                    ) {

                        model.tab = tab
                    }

                } label: {

                    Circle()
                        .fill(
                            .white.opacity(
                                model.tab == tab
                                    ? 1
                                    : 0.36
                            )
                        )
                        .frame(
                            width: 6,
                            height: 6
                        )
                        .padding(.horizontal, 5)
                        .frame(
                            width: 44,
                            height: 44,
                            alignment: tab == .today
                                ? .leading
                                : .trailing
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    Text(
                        verbatim: tab == .today
                            ? language.text(
                                "صلواتي اليوم",
                                "Today's Prayers"
                            )
                            : language.text(
                                "صلواتي أمس",
                                "Yesterday's Prayers"
                            )
                    )
                )
                .accessibilityAddTraits(
                    model.tab == tab
                        ? .isSelected
                        : []
                )
            }
        }
    }

    // MARK: - Apple Watch Button

    private var watchButton: some View {

        Button {

            guard !isTutorial else {
                return
            }

            showWatchSettings = true

        } label: {

            watchIcon
                .font(
                    .system(
                        size: 22,
                        weight: .regular
                    )
                )
                .foregroundStyle(
                    .white.opacity(0.65)
                )
                .frame(
                    width: 44,
                    height: 44
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(
                verbatim: sync.isPaired
                    ? language.text(
                        "تطبيق الساعة غير مثبت",
                        "Watch app is not installed"
                    )
                    : language.text(
                        "الساعة غير مقترنة",
                        "Apple Watch is not paired"
                    )
            )
        )
        .accessibilityHint(
            Text(
                verbatim: language.text(
                    "يفتح الإعدادات",
                    "Opens settings"
                )
            )
        )
        .accessibilityShowsLargeContentViewer {

            Label(
                language.text(
                    "الساعة",
                    "Apple Watch"
                ),
                systemImage: "applewatch"
            )
        }
    }

    // MARK: - Watch Icon

    @ViewBuilder
    private var watchIcon: some View {

        if UIImage(
            systemName: "applewatch.slash"
        ) != nil {

            Image(systemName: "applewatch.slash")

        } else {

            ZStack {

                Image(systemName: "applewatch")

                Rectangle()
                    .frame(
                        width: 1.7,
                        height: 27
                    )
                    .rotationEffect(.degrees(-40))
            }
        }
    }

    // MARK: - First Visible Unconfirmed Prayer

    private var firstUnconfirmed: PrayerEntry? {

        model.schedule.today.first { entry in

            visiblePrayerIDs.contains(entry.id) &&
            model.state(entry) == .unconfirmed
        }
    }

    // MARK: - First Visible Confirmed Prayer

    private var firstConfirmed: PrayerEntry? {

        model.schedule.today.first { entry in

            visiblePrayerIDs.contains(entry.id) &&
            model.state(entry) == .confirmed
        }
    }

    // MARK: - Prepare Tutorial Step

    private func prepareTutorialStep(
        _ step: TutorialStep?
    ) {

        guard isTutorial else {
            return
        }

        if step != .yesterday &&
            model.tab != .today {

            model.tab = .today
        }

        switch step {

        case .prayerConfirmation:

            if let entry = firstUnconfirmed {

                practice?.prepare(
                    entryID: entry.id
                )
            }

        case .prayerRemoval:

            if practice?.practiceEntryID == nil,
               let entry = firstConfirmed {

                practice?.prepare(
                    entryID: entry.id
                )
            }

        default:

            break
        }
    }

    // MARK: - Tutorial Target Selection

    private func tutorialEnabled(
        for entry: PrayerEntry,
        isToday: Bool
    ) -> Bool {

        guard isToday,
              model.tab == .today,
              !model.isDemo,
              visiblePrayerIDs.contains(entry.id)
        else {
            return false
        }

        let state = model.state(entry)

        switch state {

        case .upcoming:

            return true

        case .unconfirmed:

            if isTutorial,
               let practiceID = practice?.practiceEntryID,
               practiceID == entry.id {

                return true
            }

            return firstUnconfirmed?.id == entry.id

        case .confirmed:

            if isTutorial,
               practice?.practiceConfirmed == true {

                return practice?.practiceEntryID == entry.id
            }

            return firstConfirmed?.id == entry.id

        case .future:

            return false
        }
    }

    // MARK: - Tutorial Confirmation State

    private func previewConfirmation(
        for entry: PrayerEntry,
        isToday: Bool
    ) -> Bool? {

        guard isToday,
              isTutorial,
              let practice
        else {
            return nil
        }

        return practice.confirmationState(
            for: entry.id
        )
    }

    // MARK: - Tutorial Interaction

    private func practiceAction(
        for entry: PrayerEntry,
        isToday: Bool
    ) -> (() -> Void)? {

        guard isTutorial else {
            return nil
        }

        return {

            guard isToday,
                  isPracticeStep,
                  let practice
            else {
                return
            }

            switch tutorialStep {

            case .prayerConfirmation:

                guard model.state(entry) == .unconfirmed
                else {
                    return
                }

                practice.confirm(
                    entryID: entry.id
                )

            case .prayerRemoval:

                guard model.state(entry) == .confirmed ||
                        practice.confirmationState(
                            for: entry.id
                        ) == true
                else {
                    return
                }

                practice.requestRemoval(
                    entryID: entry.id
                )

            default:

                break
            }
        }
    }

    // MARK: - Prayer Cards

    private func cards(
        _ entries: [PrayerEntry],
        isToday: Bool
    ) -> some View {

        GeometryReader { proxy in

            // Responsive Design Scale

            let scale = min(
                max(proxy.size.width, 308),
                440
            ) / 440

            ScrollView(
                .vertical,
                showsIndicators: false
            ) {

                VStack(
                    spacing: (compact ? 9 : 10.5) * scale
                ) {

                    ForEach(entries) { entry in

                        PrayerCard(
                            name: entry.prayer.name,
                            time: model.time(entry),
                            state: model.state(entry),
                            scale: scale,

                            isPrayerTime: isToday &&
                                model.isPrayerTime(entry),

                            spokenTime:
                                model.spokenTime(entry),

                            spokenCountdown:
                                model.spokenCountdown(entry),

                            voiceLines: model.voiceLines(entry),

                            tutorialTargetsEnabled:
                                tutorialEnabled(
                                    for: entry,
                                    isToday: isToday
                                ),

                            tutorialPreviewConfirmed:
                                previewConfirmation(
                                    for: entry,
                                    isToday: isToday
                                ),

                            tutorialAction:
                                practiceAction(
                                    for: entry,
                                    isToday: isToday
                                )

                        ) {

                            // Real prayer records are protected
                            // during tutorial practice.

                            guard tutorial?.isActive != true else {
                                return
                            }

                            model.tap(entry)
                        }

                        // MARK: Visible Tutorial Targets

                        .onScrollVisibilityChange(
                            threshold: 0.99
                        ) { visible in

                            guard isToday else {
                                return
                            }

                            if visible {

                                visiblePrayerIDs.insert(
                                    entry.id
                                )

                            } else {

                                visiblePrayerIDs.remove(
                                    entry.id
                                )
                            }
                        }
                    }
                }

                // MARK: Card Width

                .frame(width: 396 * scale)
                .frame(maxWidth: .infinity)

                // MARK: Card Expansion Animation

                .animation(
                    reduceMotion
                        ? nil
                        : .easeInOut(duration: 0.45),
                    value: isToday
                        ? model.expandedPrayerID
                        : nil
                )

                // MARK: Prayer Time Transition

                .animation(
                    reduceMotion
                        ? nil
                        : .easeInOut(duration: 0.3),
                    value: isToday
                        ? model.activePrayer?.id
                        : nil
                )
            }
            .scrollBounceBehavior(.basedOnSize)

            // Card content follows the selected language.

            .environment(
                \.layoutDirection,
                language.layoutDirection
            )
            .environment(
                \.locale,
                language.locale
            )
        }
    }
}
