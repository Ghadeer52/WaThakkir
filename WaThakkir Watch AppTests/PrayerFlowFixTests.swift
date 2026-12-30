//
//  PrayerFlowFixTests.swift
//  WaThakkir Watch AppTests
//
//  One test per logic bug found in the review. Each one failed before the fix.
//  Same example as PrayerFlowTests: Asr from 0:00 to 2:17, reminders every 15 minutes.
//  Run with ⌘U.
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

private func at(_ minutes: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: minutes * 60)
}

private let end = at(137)
private let every15 = FlowSettings(reminderInterval: 15 * 60)

private func asr(_ settings: FlowSettings = every15, until windowEnd: Date = end) -> PrayerFlow {
    var flow = PrayerFlow(prayer: .asr, windowStart: at(0), windowEnd: windowEnd, settings: settings)
    flow.handle(.adhan(at(0)))
    return flow
}

struct PrayerFlowFixTests {

    // 1. The question after the time ended was wiped by the next adhan in the same tick
    //    (Asr ends exactly at Maghrib), so he never saw it.
    @Test func questionAfterTimeSurvivesNextAdhan() {
        var flow = asr(until: at(50))
        flow.handle(.tappedStart(at(20)))
        flow.handle(.windowEnded(at(50)))
        flow.handle(.nextPrayerStarted(at(50)))
        #expect(flow.phase == .askingAfterTime(.sessionEnded))

        flow.handle(.answer(yes: true, at(52)))
        #expect(flow.isFinal && flow.phase != .notConfirmed)
    }

    // 2. "Yes" from a notification he tapped late was lost if the flow had moved on.
    @Test func yesFromOldNotificationCounts() {
        var flow = asr()
        flow.handle(.askTime(at(15)))
        flow.handle(.askTime(at(30)))          // ignored, so the flow moved on
        let effects = flow.handle(.answer(yes: true, at(31)))
        #expect(effects.contains(.save(.completed(at: at(31), source: .confirmedByUser))))
    }

    @Test func yesBeforeTheAdhanDoesNotCount() {
        var flow = PrayerFlow(prayer: .asr, windowStart: at(0), windowEnd: end, settings: every15)
        #expect(flow.handle(.answer(yes: true, at(-60))).isEmpty)
        #expect(flow.phase == .upcoming)
    }

    @Test func lateYesDuringSessionStopsIt() {
        var flow = asr()
        flow.handle(.tappedStart(at(2)))
        let effects = flow.handle(.answer(yes: true, at(20)))
        #expect(effects.contains(.stopSession))
        #expect(effects.contains(.save(.completed(at: at(20), source: .confirmedByUser))))
    }

    // 3. Still praying after the 5 minutes: wait again, never buzz in the middle of a prayer.
    @Test func stillPrayingWaitsAgain() {
        var flow = asr()
        flow.handle(.tappedStart(at(1)))
        flow.handle(.liveEndDetected(at(2)))
        #expect(flow.handle(.graceElapsed(moreMotion: true, at(7))) == [.scheduleGrace(at(12))])
        #expect(flow.handle(.graceElapsed(moreMotion: false, at(12))) == [.askDetected(at(7))])
    }

    // 4. After "No" the session goes on, and a second detection is asked about again.
    //    (The flow part. The detector part is that it re-arms: test that on the watch.)
    @Test func secondDetectionAfterNo() {
        var flow = asr()
        flow.handle(.tappedStart(at(1)))
        flow.handle(.liveEndDetected(at(3)))
        flow.handle(.graceElapsed(moreMotion: false, at(8)))
        flow.handle(.answer(yes: false, at(9)))
        flow.handle(.liveEndDetected(at(30)))
        flow.handle(.graceElapsed(moreMotion: false, at(35)))
        let effects = flow.handle(.answer(yes: true, at(36)))
        #expect(effects.contains(.save(.completed(at: at(30), source: .detectedConfirmed))))
    }

    // 5. Only one reminder was ever waiting. If watchOS kept the app asleep, it never came back.
    //    Now all of them are scheduled at once, by the same rule as the flow.
    @Test func planHoldsEveryReminderUpToTheLast() {
        let plan = asr().reminderPlan(first: at(15), reason: .reminder)
        #expect(plan.map { $0.date } == [15, 30, 45, 60, 75, 90, 107].map(at))
        #expect(plan.last?.reason == .last)
    }

    @Test func planMatchesTheFlowWhenIgnored() {
        var flow = asr()
        var asked: [Date] = []
        while let next = flow.nextAskTime {
            flow.handle(.askTime(next))
            if case .asking = flow.phase { asked.append(next) }
        }
        #expect(asr().reminderPlan(first: at(15), reason: .reminder).map { $0.date } == asked)
    }

    @Test func longPlanIsCappedButKeepsTheLast() {
        let flow = asr(FlowSettings(reminderInterval: 5 * 60), until: at(360))
        let plan = flow.reminderPlan(first: at(5), reason: .reminder)
        #expect(plan.count == 11)   // 5 prayers x (adhan + 11) stay under 64
        #expect(plan.last?.date == at(330) && plan.last?.reason == .last)
    }

    @Test func lastReminderPlanIsJustItself() {
        #expect(asr().reminderPlan(first: at(107), reason: .last).map { $0.date } == [at(107)])
    }
}
