//
//  Untitled.swift
//  WaThakkir
//
//  Created by WajenN on 17/07/1448 AH.
//

//
//  PrayerFlowTests.swift
//  WaThakkir Watch AppTests
//
//  One test per rule the team agreed on. Run with ⌘U.
//  Example prayer: Asr from 0:00 to 2:17 (137 minutes), reminders every 15 minutes.
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

// MARK: - Helpers

/// Minutes after the adhan.
private func at(_ minutes: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: minutes * 60)
}

private let end = at(137)                 // Asr ends; last reminder at 107
private let every15 = FlowSettings(reminderInterval: 15 * 60)

private func asr(until windowEnd: Date = end) -> PrayerFlow {
    var flow = PrayerFlow(prayer: .asr, windowStart: at(0), windowEnd: windowEnd, settings: every15)
    flow.handle(.adhan(at(0)))
    return flow
}

/// Asking "did you pray?" at `minutes` (after the window), as if he chose "later" one interval before.
private func asked(at minutes: Double) -> PrayerFlow {
    var flow = asr()
    flow.handle(.remindLater(at(minutes - 15)))
    flow.handle(.askTime(at(minutes)))
    return flow
}

/// Lets every reminder pass with no answer. Returns when each one was shown.
private func ignoreAll(_ flow: inout PrayerFlow) -> [Date] {
    var shown: [Date] = []
    for _ in 0..<200 {
        guard let next = flow.nextAskTime else { break }
        flow.handle(.askTime(next))
        if case .asking = flow.phase { shown.append(next) }
    }
    return shown
}

// MARK: - Reminders

struct ReminderTests {

    @Test func adhanAlertsAndSchedulesFirstReminder() {
        var flow = PrayerFlow(prayer: .asr, windowStart: at(0), windowEnd: end, settings: every15)
        let effects = flow.handle(.adhan(at(0)))
        #expect(effects == [.notifyStart, .scheduleAsk(at(15), .prayerTime)])
        #expect(flow.phase == .asking(.prayerTime, until: at(15)))
    }

    @Test func ignoredReminderComesBackEveryInterval() {
        var flow = asked(at: 45)
        flow.handle(.askTime(at(60)))      // no answer
        #expect(flow.phase == .due(nextAsk: at(60), reason: .reminder))
    }

    @Test func noMeansNextReminderAfterInterval() {
        var flow = asked(at: 45)
        flow.handle(.answer(yes: false, at(46)))
        #expect(flow.phase == .due(nextAsk: at(61), reason: .reminder))
    }

    @Test func neverTwoRemindersMinutesApart() {
        var flow = asked(at: 90)
        flow.handle(.answer(yes: false, at(90)))   // next would be 105, two minutes before the last
        #expect(flow.phase == .due(nextAsk: at(107), reason: .last))
    }

    @Test func noOnLastReminderStopsReminders() {
        var flow = asked(at: 90)
        flow.handle(.answer(yes: false, at(90)))
        flow.handle(.askTime(at(107)))
        flow.handle(.answer(yes: false, at(107)))
        #expect(flow.nextAskTime == nil)
    }

    @Test func timeEndsWithoutYesMeansNotConfirmed() {
        var flow = asr()
        let effects = flow.handle(.windowEnded(end))
        #expect(flow.phase == .notConfirmed)
        #expect(effects.contains(.save(.notConfirmed)))
    }

    @Test func ishaHasALastReminder() {
        var flow = PrayerFlow(prayer: .isha, windowStart: at(0), windowEnd: at(312), settings: every15)
        flow.handle(.adhan(at(0)))
        #expect(ignoreAll(&flow).last == at(282))
    }

    @Test(arguments: [5.0, 10, 15, 30, 60])
    func everyIntervalEndsWithLastReminder(minutes: Double) {
        var flow = PrayerFlow(prayer: .maghrib, windowStart: at(0), windowEnd: at(90),
                              settings: FlowSettings(reminderInterval: minutes * 60))
        flow.handle(.adhan(at(0)))
        let asks = [at(0)] + ignoreAll(&flow)
        #expect(asks.last == at(60))
        for (a, b) in zip(asks, asks.dropFirst()) {
            #expect(b.timeIntervalSince(a) >= minutes * 60)
        }
    }
}

// MARK: - Session

struct SessionTests {

    @Test func imPrayingStartsSession() {
        var flow = asr()
        let effects = flow.handle(.tappedStart(at(2)))
        #expect(effects.contains(.startSession))
        #expect(flow.nextAskTime == at(32))   // half the hour, not his reminder interval
    }

    /// Changed: a session used to ask every interval. Now once, halfway, if nothing was detected.
    @Test func sessionAsksOnceHalfway() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        #expect(flow.handle(.askTime(at(32))) == [.ask(.duringSession)])
        flow.handle(.answer(yes: false, at(33)))
        #expect(flow.inSession)
        #expect(flow.nextAskTime == nil)
    }

    @Test func halfwayQuestionWithNoAnswerGoesAwayQuietly() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        flow.handle(.askTime(at(32)))
        #expect(flow.handle(.askTime(at(47))).isEmpty)
        #expect(flow.inSession)
        #expect(flow.nextAskTime == nil)
    }

    @Test func detectedPrayerCancelsTheHalfwayQuestion() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        flow.handle(.liveEndDetected(at(30)))
        #expect(flow.nextAskTime == nil)
        #expect(flow.handle(.askTime(at(32))).isEmpty)
    }

    @Test func yesHalfwaySavesAndStops() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        flow.handle(.askTime(at(32)))
        let saved = flow.handle(.answer(yes: true, at(33)))
        #expect(saved.contains(.stopSession))
        #expect(saved.contains(.save(.completed(at: at(33), source: .confirmedByUser))))
    }

    @Test func detectionWaitsFiveMinutesThenAsks() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        #expect(flow.handle(.liveEndDetected(at(9))) == [.scheduleGrace(at(14))])
        #expect(flow.handle(.graceElapsed(moreMotion: false, at(14))) == [.askDetected(at(9))])

        let effects = flow.handle(.answer(yes: true, at(15)))
        #expect(effects.contains(.save(.completed(at: at(9), source: .detectedConfirmed))))
    }

    @Test func detectionNoOrMoreMotionKeepsSession() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        flow.handle(.liveEndDetected(at(9)))
        flow.handle(.graceElapsed(moreMotion: true, at(11)))
        #expect(flow.inSession)

        flow.handle(.liveEndDetected(at(20)))
        flow.handle(.graceElapsed(moreMotion: false, at(25)))
        flow.handle(.answer(yes: false, at(26)))
        #expect(flow.inSession)
    }

    @Test func hourOverStopsAndAsks() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        let effects = flow.handle(.sessionEnded(at(62)))
        #expect(effects.contains(.stopSession))
        #expect(flow.phase == .asking(.sessionEnded, until: at(77)))
        #expect(effects.contains(.scheduleAsk(at(77), .reminder)))   // reminders come back
    }
}

// MARK: - When the time ends

struct TimeEndTests {

    // Maghrib-like: a short time, so a session from the window is cut by the end.
    @Test func timeEndsDuringSessionStopsAndAsksOnce() {
        var flow = asr(until: at(50))
        flow.handle(.tappedStart(at(20)))
        let effects = flow.handle(.windowEnded(at(50)))
        #expect(effects.contains(.stopSession))
        #expect(flow.phase == .askingAfterTime(.sessionEnded))
        #expect(flow.handle(.windowEnded(at(51))).isEmpty)   // checked again every tick
    }

    @Test func afterTimeYesIsDoneAndNoIsNotConfirmed() {
        var yes = asr(until: at(50))
        yes.handle(.tappedStart(at(20)))
        yes.handle(.windowEnded(at(50)))
        yes.handle(.answer(yes: true, at(51)))
        #expect(yes.isFinal && yes.phase != .notConfirmed)

        var no = asr(until: at(50))
        no.handle(.tappedStart(at(20)))
        no.handle(.windowEnded(at(50)))
        no.handle(.answer(yes: false, at(51)))
        #expect(no.phase == .notConfirmed)
    }

    /// Changed: only reminders stop at the next adhan. The question after a session cut by
    /// the end of the time now waits for his answer (see PrayerFlowFixTests).
    @Test func nextPrayerDoesNotWait() {
        var flow = asr()
        flow.handle(.askTime(at(15)))
        flow.handle(.nextPrayerStarted(end))
        #expect(flow.phase == .notConfirmed)
    }
}

// MARK: - Correcting a prayer

struct CorrectionTests {

    @Test func tappingNotConfirmedAsksAgain() {
        var flow = asr()
        flow.handle(.windowEnded(end))
        flow.handle(.tappedInToday(at(200)))
        #expect(flow.phase == .askingAfterTime(.tappedInToday))
        flow.handle(.answer(yes: true, at(201)))
        #expect(flow.isFinal && flow.phase != .notConfirmed)
    }

    @Test func tappingNotConfirmedThenNoKeepsIt() {
        var flow = asr()
        flow.handle(.windowEnded(end))
        flow.handle(.tappedInToday(at(200)))
        flow.handle(.answer(yes: false, at(201)))
        #expect(flow.phase == .notConfirmed)
    }

    @Test func iPhoneSaveTurnsNotConfirmedIntoDoneWithoutResending() {
        var flow = asr()
        flow.handle(.windowEnded(end))
        let effects = flow.handle(.savedOnPhone(at(150)))
        #expect(flow.phase == .completed(at: at(150), source: .fromPhone))
        #expect(!effects.contains { if case .save = $0 { true } else { false } })
    }

    @Test func lateYesAfterNotConfirmedCounts() {
        var flow = asr()
        flow.handle(.windowEnded(end))
        let effects = flow.handle(.answer(yes: true, at(140)))
        #expect(effects.contains(.save(.completed(at: at(140), source: .confirmedByUser))))
    }

    @Test func removedOnPhoneRemindsAgain() {
        var flow = asr()
        flow.handle(.savedOnPhone(at(40)))
        #expect(flow.handle(.removedOnPhone(at(45))) == [.scheduleAsk(at(60), .reminder)])
        #expect(flow.phase == .due(nextAsk: at(60), reason: .reminder))
    }

    @Test func removedOnPhoneAfterTheTimeIsNotConfirmed() {
        var flow = asr()
        flow.handle(.savedOnPhone(at(40)))
        flow.handle(.removedOnPhone(at(150)))
        #expect(flow.phase == .notConfirmed)
    }

    @Test func savedOnPhoneDuringSessionStopsIt() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        #expect(flow.handle(.savedOnPhone(at(10))).contains(.stopSession))
        #expect(flow.nextAskTime == nil)
    }

    @Test func firstDoneStays() {
        var flow = asr()
        flow.handle(.savedOnPhone(at(10)))
        #expect(flow.handle(.savedOnPhone(at(20))).isEmpty)
        #expect(flow.phase == .completed(at: at(10), source: .fromPhone))
    }

    @Test func tappingPrayerOnHomeInWindowOffersStart() {
        var flow = asr()
        flow.handle(.remindLater(at(2)))
        flow.handle(.tappedInToday(at(5)))
        #expect(flow.phase == .asking(.prayerTime, until: at(20)))
    }

    @Test func tappingPrayerOnHomeAfterWindowAsks() {
        var flow = asr()
        flow.handle(.remindLater(at(28)))   // next at 43, after the window
        flow.handle(.tappedInToday(at(40)))
        #expect(flow.phase == .asking(.tappedInToday, until: at(55)))
    }
}

// MARK: - Merge rule (watch and iPhone)

struct MergeRuleTests {

    @Test func firstDoneWins() {
        let done = PrayerStatus.completed(at: at(1), source: .confirmedByUser)
        #expect(!MergeRule.shouldApply(existing: done, incoming: .completed(at: at(2), source: .fromPhone)))
    }

    @Test func doneBeatsNotConfirmed() {
        #expect(MergeRule.shouldApply(existing: .notConfirmed, incoming: .completed(at: at(1), source: .fromPhone)))
    }

    @Test func nothingWeakerReplacesNotConfirmed() {
        #expect(!MergeRule.shouldApply(existing: .notConfirmed, incoming: .pending))
    }
}
