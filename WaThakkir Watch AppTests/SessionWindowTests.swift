//
//  SessionWindowTests.swift
//  WaThakkir Watch AppTests
//
//  The spec example: Asr adhan 3:00 (minute 0), ends 5:14 (minute 134),
//  last reminder 4:44 (minute 104), reminders every 10 minutes.
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

private func at(_ minutes: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: minutes * 60)
}

private let end = at(134)
private let every10 = FlowSettings(reminderInterval: 10 * 60)
private let times = DayPrayerTimes(windows: [.asr: PrayerWindow(start: at(0), end: end)])

private func asr() -> PrayerFlow {
    var flow = PrayerFlow(prayer: .asr, windowStart: at(0), windowEnd: end, settings: every10)
    flow.handle(.adhan(at(0)))
    return flow
}

private func screen(_ flow: PrayerFlow, at minutes: Double) -> WatchScreen {
    WatchScreenResolver.resolve(isSetUp: true, times: times, flows: [.asr: flow],
                                justFinished: nil, now: at(minutes))
}

/// Lets every reminder pass with no answer. Returns each one shown, with its reason.
private func ignoreAll(_ flow: inout PrayerFlow) -> [(date: Date, reason: AskReason)] {
    var shown: [(date: Date, reason: AskReason)] = []
    for _ in 0..<200 {
        guard let next = flow.nextAskTime else { break }
        flow.handle(.askTime(next))
        if case .asking(let reason, _) = flow.phase { shown.append((next, reason)) }
    }
    return shown
}

// MARK: - The 30-minute window

struct SessionWindowTests {

    @Test func windowIsThirtyMinutes() {
        let flow = asr()
        #expect(FlowSettings().sessionWindow == 30 * 60)
        #expect(flow.sessionWindowEnd == at(30))
        #expect(flow.canStartSession(at: at(29)))
        #expect(!flow.canStartSession(at: at(30)))
    }

    @Test func adhanShowsPrayerTimeScreen() {
        #expect(screen(asr(), at: 1) == .prayerTime(.asr))
    }

    @Test func noStartAfterWindow() {
        var flow = asr()
        flow.handle(.remindLater(at(25)))
        #expect(flow.handle(.tappedStart(at(31))).isEmpty)
        #expect(!flow.inSession)
    }

    // The window closes while "بصلي" is on screen: it goes away at 3:30, not at 3:35.
    @Test func windowCloseEndsPrayerTimeScreen() {
        var flow = asr()
        flow.handle(.remindLater(at(2)))
        flow.handle(.tappedInToday(at(25)))
        #expect(flow.nextAskTime == at(30))
        flow.handle(.askTime(at(30)))
        #expect(flow.phase == .due(nextAsk: at(35), reason: .reminder))
    }
}

// MARK: - "ذكرني لاحقًا" (the loop fix)

struct RemindLaterTests {

    @Test func remindLaterDoesNotLoop() {
        var flow = asr()
        #expect(flow.handle(.remindLater(at(2))) == [.scheduleAsk(at(12), .prayerTime)])
        #expect(screen(flow, at: 3) == .today)          // home, not "بصلي" again
        #expect(screen(flow, at: 11) == .today)

        flow.handle(.askTime(at(12)))
        #expect(screen(flow, at: 12) == .prayerTime(.asr))   // only at the next reminder
    }

    @Test func remindLaterNearWindowEndBecomesDidYouPray() {
        var flow = asr()
        flow.handle(.remindLater(at(25)))
        #expect(flow.phase == .due(nextAsk: at(35), reason: .reminder))
        flow.handle(.askTime(at(35)))
        #expect(screen(flow, at: 35) == .confirm(.asr, .reminder))
    }

    // "لا" or no answer on "بصلي / ذكرني" is exactly "remind me later".
    @Test func noOnPrayerTimeEqualsRemindLater() {
        var said = asr()
        var later = asr()
        said.handle(.answer(yes: false, at(4)))
        later.handle(.remindLater(at(4)))
        #expect(said.phase == later.phase)
        #expect(said.phase == .due(nextAsk: at(14), reason: .prayerTime))

        var afterWindow = asr()
        afterWindow.handle(.answer(yes: false, at(25)))
        #expect(afterWindow.phase == .due(nextAsk: at(35), reason: .reminder))
        #expect(!afterWindow.isFinal)
    }
}

// MARK: - Ignored

struct IgnoredTests {

    @Test func ignoredInWindowSaysPrayerTimeThenDidYouPray() {
        var flow = asr()
        let shown = ignoreAll(&flow)
        #expect(shown.prefix(4).map(\.date) == [10, 20, 30, 40].map(at))
        #expect(shown.prefix(4).map(\.reason) == [.prayerTime, .prayerTime, .reminder, .reminder])
    }

    @Test func planFromAdhanMatchesWhenIgnored() {
        var flow = asr()
        let shown = ignoreAll(&flow)
        let plan = asr().plannedFromAdhan
        #expect(plan.map(\.date) == shown.map(\.date))
        #expect(plan.map(\.reason) == shown.map(\.reason))
    }
}

// MARK: - After the window

struct AfterWindowTests {

    @Test func yesMarksDoneAndCancels() {
        var flow = asr()
        flow.handle(.remindLater(at(25)))
        flow.handle(.askTime(at(35)))
        let effects = flow.handle(.answer(yes: true, at(36)))
        #expect(effects.contains(.cancelAsk))
        #expect(effects.contains(.save(.completed(at: at(36), source: .confirmedByUser))))
    }

    @Test func noAsksAgainAfterInterval() {
        var flow = asr()
        flow.handle(.remindLater(at(25)))
        flow.handle(.askTime(at(35)))
        flow.handle(.answer(yes: false, at(36)))
        #expect(flow.phase == .due(nextAsk: at(46), reason: .reminder))
    }
}

// MARK: - A session past the window

struct LongSessionTests {

    @Test func sessionContinuesPastWindow() {
        var flow = asr()
        flow.handle(.tappedStart(at(25)))
        flow.handle(.askTime(at(35)))                 // in-session ask, as before
        flow.handle(.answer(yes: false, at(35)))
        #expect(flow.inSession)
        #expect(flow.pendingPlan.isEmpty)             // no notifications during a session
    }

    @Test func sessionEndAsksThenRemindersComeBack() {
        var flow = asr()
        flow.handle(.tappedStart(at(25)))
        let effects = flow.handle(.sessionEnded(at(55)))
        #expect(effects.contains(.stopSession))
        #expect(flow.phase == .asking(.sessionEnded, until: at(65)))
        #expect(effects.contains(.scheduleAsk(at(65), .reminder)))
    }
}

// MARK: - Tapping the ring

struct TapSessionTests {

    private func session() -> PrayerFlow {
        var flow = asr()
        flow.handle(.tappedStart(at(5)))
        return flow
    }

    @Test func tapAsksAndYesClosesTheSession() {
        var flow = session()
        #expect(flow.handle(.tappedSession(at(12))) == [.ask(.duringSession)])
        #expect(screen(flow, at: 12) == .confirm(.asr, .duringSession))

        let effects = flow.handle(.answer(yes: true, at(12)))
        #expect(effects.contains(.stopSession))
        #expect(effects.contains(.save(.completed(at: at(12), source: .confirmedByUser))))
    }

    @Test func noKeepsTheSessionRunning() {
        var flow = session()
        flow.handle(.tappedSession(at(12)))
        flow.handle(.answer(yes: false, at(12)))
        #expect(flow.phase == .tracking(since: at(5), nextAsk: at(22)))
    }

    // The model already counted the prayer: keep the time it saw.
    @Test func tapDuringTheWaitConfirmsTheDetectedPrayer() {
        var flow = session()
        flow.handle(.liveEndDetected(at(11)))
        #expect(flow.handle(.tappedSession(at(12))) == [.cancelGrace, .askDetected(at(11))])
        let effects = flow.handle(.answer(yes: true, at(13)))
        #expect(effects.contains(.save(.completed(at: at(11), source: .detectedConfirmed))))
    }

    @Test func tapWithoutASessionDoesNothing() {
        var flow = asr()
        #expect(flow.handle(.tappedSession(at(3))).isEmpty)
    }
}

// MARK: - Walking away after a detected prayer

struct WalkingTests {

    private func detected() -> PrayerFlow {
        var flow = asr()
        flow.handle(.tappedStart(at(5)))
        flow.handle(.liveEndDetected(at(11)))
        return flow
    }

    @Test func walkingEndsTheWaitAndAsks() {
        var flow = detected()
        #expect(flow.handle(.walkingDetected(at(12))) == [.cancelGrace, .askDetected(at(11))])
        #expect(screen(flow, at: 12) == .confirmDetected(.asr, at: at(11)))
    }

    // He prays again: the wait restarts, and the question comes after that prayer.
    @Test func anotherPrayerKeepsWaiting() {
        var flow = detected()
        #expect(flow.handle(.liveEndDetected(at(15))) == [.scheduleGrace(at(20))])
        #expect(flow.handle(.graceElapsed(moreMotion: true, at(20))) == [.scheduleGrace(at(25))])
        #expect(screen(flow, at: 20) == .inSession(.asr))
        #expect(flow.handle(.walkingDetected(at(21))).contains(.askDetected(at(20))))
    }

    @Test func noWalkingStillAsksAfterTheWait() {
        var flow = detected()
        #expect(flow.handle(.graceElapsed(moreMotion: false, at(16))) == [.askDetected(at(11))])
    }

    @Test func walkingBeforeAPrayerIsIgnored() {
        var flow = asr()
        flow.handle(.tappedStart(at(5)))
        #expect(flow.handle(.walkingDetected(at(6))).isEmpty)
        #expect(flow.phase == .tracking(since: at(5), nextAsk: at(15)))
    }
}

// MARK: - End rules (unchanged)

struct EndRuleTests {

    @Test func lastReminderThirtyMinutesBeforeEndAndSkipsCloseOnes() {
        let plan = asr().plannedFromAdhan
        // 100 would be 4 minutes before 104: skipped.
        #expect(plan.map(\.date) == [10, 20, 30, 40, 50, 60, 70, 80, 90, 104].map(at))
        #expect(plan.last?.reason == .last)
        #expect(plan.count <= PrayerNotifications.maxAsks)
    }

    @Test func noOnLastStops() {
        var flow = asr()
        flow.handle(.remindLater(at(90)))
        #expect(flow.phase == .due(nextAsk: at(104), reason: .last))
        flow.handle(.askTime(at(104)))
        flow.handle(.answer(yes: false, at(104)))
        #expect(flow.nextAskTime == nil)
        #expect(!flow.isFinal)
    }

    @Test func endWithoutYesIsNotConfirmed() {
        var flow = asr()
        flow.handle(.windowEnded(end))
        #expect(flow.phase == .notConfirmed)

        var next = asr()
        next.handle(.nextPrayerStarted(at(60)))
        #expect(next.phase == .notConfirmed)
    }

    @Test func doneOnPhoneStopsReminders() {
        var flow = asr()
        let effects = flow.handle(.savedOnPhone(at(40)))
        #expect(effects.contains(.cancelAsk))
        #expect(flow.pendingPlan.isEmpty)
    }

    @Test func lastReminderText() {
        #expect(PrayerNotifications.lastReminderLine(for: .fajr) == "باقي ٣٠ دقيقة على الشروق")
    }
}
