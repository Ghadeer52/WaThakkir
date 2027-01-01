import Foundation
import Observation

// MARK: - Tutorial View Model

@MainActor
@Observable
final class TutorialViewModel {

    // MARK: - Tutorial Phase

    enum Phase {

        case inactive
        case introduction
        case home
        case settings
    }

    // MARK: - Properties

    private(set) var phase: Phase = .inactive

    private(set) var currentIndex = 0

    private(set) var steps: [TutorialStep] = []

    private(set) var availableHomeTargets:
        Set<TutorialStep> = []

    // MARK: - Interactive Practice

    let practice = TutorialPractice()

    // MARK: - Settings State

    private(set) var useAutoLocation = false

    // MARK: - Preserved Home Tutorial

    private var savedHomeSteps: [TutorialStep] = []

    private var savedHomeIndex = 0

    // MARK: - Storage

    private static let completionKey =
        "hasCompletedTutorial"

    // MARK: - Tutorial State

    var isActive: Bool {

        phase != .inactive
    }

    var isIntroduction: Bool {

        phase == .introduction
    }

    var isHomeTutorial: Bool {

        phase == .home
    }

    var isSettingsTutorial: Bool {

        phase == .settings
    }

    var hasCompletedTutorial: Bool {

        UserDefaults.standard.bool(
            forKey: Self.completionKey
        )
    }

    // MARK: - Current Step

    var currentStep: TutorialStep? {

        guard steps.indices.contains(currentIndex)
        else {
            return nil
        }

        return steps[currentIndex]
    }

    var isFirstStep: Bool {

        currentIndex == 0
    }

    var isLastStep: Bool {

        !steps.isEmpty &&
        currentIndex == steps.count - 1
    }

    var totalSteps: Int {

        steps.count
    }

    // MARK: - Interactive Tutorial Message

    var currentMessage: String {

        guard let currentStep else {
            return ""
        }

        return currentStep.interactiveMessage(
            practice: practice,
            useAutoLocation: useAutoLocation
        )
    }

    // MARK: - Practice Completion

    var practiceCompleted: Bool {

        guard let currentStep else {
            return false
        }

        return currentStep.practiceCompleted(
            practice: practice
        )
    }

    var supportsPractice: Bool {

        currentStep?.supportsPractice == true
    }

    // MARK: - Previous Button Availability

    var canGoBack: Bool {

        if isSettingsTutorial {
            return true
        }

        return isHomeTutorial && currentIndex > 0
    }

    // MARK: - Current Highlight

    var highlightStep: TutorialStep? {

        guard let currentStep else {
            return nil
        }

        switch currentStep {

        case .prayerConfirmation:

            // Follow the temporary green checkmark
            // after practicing confirmation.

            if practice.practiceConfirmed == true {

                return .prayerRemoval
            }

            return .prayerConfirmation

        case .prayerRemoval:

            // Follow the restored confirmation button
            // after practicing removal.

            if practice.didRemove {

                return .prayerConfirmation
            }

            return .prayerRemoval

        default:

            return currentStep
        }
    }

    // MARK: - Available Home Steps

    private var availableHomeSteps: [TutorialStep] {

        TutorialStep.homeSteps.filter { step in

            availableHomeTargets.contains(step)
        }
    }

    // MARK: - Automatic Tutorial

    func startIfNeeded(
        onboardingCompleted: Bool,
        citySelected: Bool,
        prayersReady: Bool,
        locationPresented: Bool,
        settingsPresented: Bool,
        isDemo: Bool,
        isAppActive: Bool
    ) {

        guard !hasCompletedTutorial,
              !isActive,
              onboardingCompleted,
              citySelected,
              prayersReady,
              !locationPresented,
              !settingsPresented,
              !isDemo,
              isAppActive,
              !availableHomeTargets.isEmpty
        else {
            return
        }

        showIntroduction()
    }

    // MARK: - Update Visible Tutorial Targets

    func updateHomeTargets(
        _ targets: Set<TutorialStep>
    ) {

        let homeTargets = targets.intersection(
            Set(TutorialStep.homeSteps)
        )

        guard homeTargets != availableHomeTargets
        else {
            return
        }

        availableHomeTargets = homeTargets

        guard isHomeTutorial else {
            return
        }

        // Preserve the tutorial sequence while
        // the user is practicing navigation.

        if currentStep == .yesterday {

            return
        }

        // Preserve the instruction while the
        // confirmation button changes appearance.

        if currentStep == .prayerConfirmation &&
            practice.didConfirm {

            return
        }

        if currentStep == .prayerRemoval &&
            practice.didRemove {

            return
        }

        refreshHomeSteps()
    }

    // MARK: - Refresh Home Steps

    private func refreshHomeSteps() {

        guard isHomeTutorial else {
            return
        }

        guard !availableHomeTargets.isEmpty else {
            return
        }

        let previousStep = currentStep

        let previousIndex = currentIndex

        var updatedSteps = availableHomeSteps

        // Keep completed practice steps available
        // when navigating backward.

        if practice.didConfirm {

            if !updatedSteps.contains(
                .prayerConfirmation
            ) {

                updatedSteps.insert(
                    .prayerConfirmation,
                    at: 0
                )
            }

            if !updatedSteps.contains(
                .prayerRemoval
            ) {

                let insertionIndex = min(
                    1,
                    updatedSteps.count
                )

                updatedSteps.insert(
                    .prayerRemoval,
                    at: insertionIndex
                )
            }
        }

        guard !updatedSteps.isEmpty else {
            return
        }

        steps = updatedSteps

        // Preserve the current instruction.

        if let previousStep,
           let newIndex = steps.firstIndex(
               of: previousStep
           ) {

            currentIndex = newIndex

            return
        }

        // Find the next available instruction.

        if let previousStep,
           let originalIndex = TutorialStep.homeSteps
            .firstIndex(of: previousStep) {

            let followingSteps =
                TutorialStep.homeSteps.dropFirst(
                    originalIndex + 1
                )

            if let nextStep = followingSteps.first(
                where: { steps.contains($0) }
            ),
               let newIndex = steps.firstIndex(
                   of: nextStep
               ) {

                currentIndex = newIndex

                return
            }
        }

        currentIndex = min(
            previousIndex,
            steps.count - 1
        )
    }

    // MARK: - Introduction

    private func showIntroduction() {

        practice.reset()

        currentIndex = 0

        steps = []

        savedHomeSteps = []

        savedHomeIndex = 0

        phase = .introduction
    }

    // MARK: - Start Home Tutorial

    func startHomeTutorial() {

        let availableSteps = availableHomeSteps

        guard !availableSteps.isEmpty else {
            return
        }

        practice.reset()

        steps = availableSteps

        currentIndex = 0

        phase = .home
    }

    // MARK: - Practice Prayer Confirmation

    func confirmPracticePrayer(
        entryID: PrayerEntry.ID
    ) {

        guard isHomeTutorial,
              currentStep == .prayerConfirmation,
              !practice.didConfirm
        else {
            return
        }

        practice.confirm(
            entryID: entryID
        )

        // Allow the user to practice undoing
        // the confirmation they just made.

        if !steps.contains(.prayerRemoval) {

            let insertionIndex = min(
                currentIndex + 1,
                steps.count
            )

            steps.insert(
                .prayerRemoval,
                at: insertionIndex
            )
        }
    }

    // MARK: - Request Practice Removal

    func requestPracticeRemoval(
        entryID: PrayerEntry.ID
    ) {

        guard isHomeTutorial,
              currentStep == .prayerRemoval,
              !practice.didRemove
        else {
            return
        }

        practice.requestRemoval(
            entryID: entryID
        )
    }

    // MARK: - Confirm Practice Removal

    func confirmPracticeRemoval() {

        guard isHomeTutorial,
              currentStep == .prayerRemoval,
              practice.showRemovalConfirmation
        else {
            return
        }

        practice.removeConfirmation()
    }

    // MARK: - Cancel Practice Removal

    func cancelPracticeRemoval() {

        practice.cancelRemoval()
    }

    // MARK: - Yesterday Navigation

    func recordNavigation(
        to tab: PrayerTab
    ) {

        guard isHomeTutorial,
              currentStep == .yesterday
        else {
            return
        }

        practice.recordNavigation(
            to: tab
        )
    }

    // MARK: - Start Settings Tutorial

    func startSettingsTutorial(
        useAutoLocation: Bool
    ) {

        if isHomeTutorial {

            savedHomeSteps = steps

            savedHomeIndex = currentIndex
        }

        self.useAutoLocation = useAutoLocation

        steps = TutorialStep.settingsSteps(
            useAutoLocation: useAutoLocation
        )

        currentIndex = 0

        phase = .settings
    }

    // MARK: - Return to Home Tutorial

    func returnToHomeTutorial() {

        guard !savedHomeSteps.isEmpty else {

            showIntroduction()

            return
        }

        steps = savedHomeSteps

        currentIndex = min(
            savedHomeIndex,
            steps.count - 1
        )

        phase = .home

        refreshHomeSteps()
    }

    // MARK: - Next Step

    func next() {

        guard isActive else {
            return
        }

        if isIntroduction {

            startHomeTutorial()

            return
        }

        // Settings exploration remains optional.

        if currentStep == .settings {

            return
        }

        // Do not move while the practice
        // confirmation dialog is displayed.

        if practice.showRemovalConfirmation {

            return
        }

        if isLastStep {

            finish()

            return
        }

        currentIndex += 1
    }

    // MARK: - Previous Step

    func previous() {

        guard isActive else {
            return
        }

        if practice.showRemovalConfirmation {

            practice.cancelRemoval()

            return
        }

        if currentIndex > 0 {

            currentIndex -= 1

            restorePracticeForCurrentStep()

            return
        }

        if isSettingsTutorial {

            returnToHomeTutorial()

        } else if isHomeTutorial {

            showIntroduction()
        }
    }

    // MARK: - Restore Practice State

    private func restorePracticeForCurrentStep() {

        guard isHomeTutorial else {
            return
        }

        switch currentStep {

        case .prayerConfirmation:

            practice.reset()

        case .prayerRemoval:

            if practice.didConfirm,
               let entryID = practice.practiceEntryID {

                practice.confirm(
                    entryID: entryID
                )
            }

        default:

            break
        }
    }

    // MARK: - Finish Tutorial

    func finish() {

        UserDefaults.standard.set(
            true,
            forKey: Self.completionKey
        )

        resetState()
    }

    // MARK: - Skip Tutorial

    func skip() {

        finish()
    }

    // MARK: - Replay Tutorial

    func replay() {

        showIntroduction()
    }

    // MARK: - Reset Temporary State

    private func resetState() {

        practice.reset()

        phase = .inactive

        currentIndex = 0

        steps = []

        savedHomeSteps = []

        savedHomeIndex = 0

        useAutoLocation = false
    }
}
