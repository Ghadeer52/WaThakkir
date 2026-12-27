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

private func asr() -> PrayerFlow {
    var flow = PrayerFlow(prayer: .asr, windowEnd: end, settings: every15)
    flow.handle(.adhan(at(0)))
    return flow
}

// MARK: - Reminders

struct ReminderTests {

    @Test func adhanAlertsAndSchedulesFirstReminder() {
        var flow = PrayerFlow(prayer: .asr, windowEnd: end, settings: every15)
        let effects = flow.handle(.adhan(at(0)))
        #expect(effects == [.notifyStart, .scheduleAsk(at(15), .reminder)])
    }

    @Test func ignoredReminderComesBackEveryInterval() {
        var flow = asr()
        flow.handle(.askTime(at(15)))      // asked
        flow.handle(.askTime(at(30)))      // no answer
        #expect(flow.phase == .due(nextAsk: at(30), reason: .reminder))
    }

    @Test func noMeansNextReminderAfterInterval() {
        var flow = asr()
        flow.handle(.askTime(at(15)))
        flow.handle(.answer(yes: false, at(16)))
        #expect(flow.phase == .due(nextAsk: at(31), reason: .reminder))
    }

    @Test func neverTwoRemindersMinutesApart() {
        var flow = asr()
        flow.handle(.askTime(at(90)))
        flow.handle(.answer(yes: false, at(90)))   // next would be 105, two minutes before the last
        #expect(flow.phase == .due(nextAsk: at(107), reason: .last))
    }

    @Test func noOnLastReminderStopsReminders() {
        var flow = asr()
        flow.handle(.askTime(at(90)))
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
        let ishaEnd = at(312)
        var flow = PrayerFlow(prayer: .isha, windowEnd: ishaEnd, settings: every15)
        flow.handle(.adhan(at(0)))
        while case .due(let next, .reminder) = flow.phase {
            flow.handle(.askTime(next))
            flow.handle(.answer(yes: false, next))
        }
        #expect(flow.phase == .due(nextAsk: at(282), reason: .last))
    }

    @Test(arguments: [5.0, 10, 15, 30, 60])
    func everyIntervalEndsWithLastReminder(minutes: Double) {
        var flow = PrayerFlow(prayer: .maghrib, windowEnd: at(90),
                              settings: FlowSettings(reminderInterval: minutes * 60))
        flow.handle(.adhan(at(0)))
        var asks: [Date] = []
        while case .due(let next, _) = flow.phase, next != .distantFuture, asks.count < 50 {
            asks.append(next)
            flow.handle(.askTime(next))
            if case .asking(_, let until) = flow.phase { flow.handle(.askTime(until)) }   // ignored
        }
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
        #expect(flow.nextAskTime == at(17))
    }

    @Test func sessionAsksEveryIntervalUntilYes() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        flow.handle(.askTime(at(17)))
        flow.handle(.answer(yes: false, at(17)))
        #expect(flow.nextAskTime == at(32))

        let effects = flow.handle(.answer(yes: true, at(20)))   // ignored: not asking right now
        #expect(effects.isEmpty)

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
    }
}

// MARK: - When the time ends

struct TimeEndTests {

    @Test func timeEndsDuringSessionStopsAndAsksOnce() {
        var flow = asr()
        flow.handle(.tappedStart(at(125)))
        let effects = flow.handle(.windowEnded(end))
        #expect(effects.contains(.stopSession))
        #expect(flow.phase == .askingAfterTime(.sessionEnded))
        #expect(flow.handle(.windowEnded(at(138))).isEmpty)   // checked again every tick
    }

    @Test func afterTimeYesIsDoneAndNoIsNotConfirmed() {
        var yes = asr()
        yes.handle(.tappedStart(at(125)))
        yes.handle(.windowEnded(end))
        yes.handle(.answer(yes: true, at(138)))
        #expect(yes.isFinal && yes.phase != .notConfirmed)

        var no = asr()
        no.handle(.tappedStart(at(125)))
        no.handle(.windowEnded(end))
        no.handle(.answer(yes: false, at(138)))
        #expect(no.phase == .notConfirmed)
    }

    @Test func nextPrayerDoesNotWait() {
        var flow = asr()
        flow.handle(.tappedStart(at(125)))
        flow.handle(.windowEnded(end))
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

    @Test func firstDoneStays() {
        var flow = asr()
        flow.handle(.savedOnPhone(at(10)))
        #expect(flow.handle(.savedOnPhone(at(20))).isEmpty)
        #expect(flow.phase == .completed(at: at(10), source: .fromPhone))
    }

    @Test func tappingPrayerOnHomeAsks() {
        var flow = asr()
        flow.handle(.tappedInToday(at(5)))
        #expect(flow.phase == .asking(.tappedInToday, until: at(20)))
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
