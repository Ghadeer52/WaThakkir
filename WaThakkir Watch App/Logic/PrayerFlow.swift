//
//  PrayerFlow.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

//  The team's watch flow for one prayer, from before the adhan until it's done.
//  Pure logic: it returns what should happen, and PrayerViewModel does it.
//  That's why every rule can be tested without a real watch (PrayerFlowTests).
//
//  One rule everywhere: no answer by his reminder interval counts as "no".
//  Only in the first 30 minutes after the adhan can he start a session.
//  After that we only ask "did you pray?".
//

import Foundation

// MARK: - Where the prayer is

enum PrayerPhase: Equatable {
    case upcoming

    /// No session. Next reminder at `nextAsk`: "حان وقت" in the window, "did you pray?" after.
    case due(nextAsk: Date, reason: AskReason)

    /// Session running. Asks "did you pray?" at `nextAsk`: halfway through, once, and only
    /// if no prayer was detected. `.distantFuture` when that question was already asked.
    case tracking(since: Date, nextAsk: Date)

    /// The model saw a prayer end. Wait a little in case he prays more.
    case grace(detectedEnd: Date, since: Date)

    case confirmingDetection(at: Date, since: Date)

    /// Asking during the session. No answer by `until` counts as "no".
    case askingInSession(since: Date, until: Date)

    /// Asking with no session. `.prayerTime` shows "بصلي / ذكرني لاحقًا".
    /// No answer by `until` counts as "no" (or "later").
    case asking(AskReason, until: Date)

    /// The time is over but we still ask once: after a session cut by the end of the time,
    /// or when he taps a "not confirmed" prayer. "No" means "not confirmed".
    case askingAfterTime(AskReason)

    case completed(at: Date, source: CompletionSource)
    case notConfirmed
}

// MARK: - What happened

enum PrayerEvent: Equatable {
    case adhan(Date)
    case tappedStart(Date)
    case remindLater(Date)
    case liveEndDetected(Date)
    case graceElapsed(moreMotion: Bool, Date)

    /// He walked away after a prayer was detected (WalkDetector).
    case walkingDetected(Date)

    /// The hour is over, or the system stopped the session.
    case sessionEnded(Date)

    /// The time in `nextAskTime` has come.
    case askTime(Date)

    case tappedInToday(Date)

    /// Tapped the ring during a session.
    case tappedSession(Date)
    case answer(yes: Bool, Date)
    case windowEnded(Date)

    /// The next prayer's adhan (or a new day, after Isha). Nothing waits for this prayer anymore.
    case nextPrayerStarted(Date)

    case savedOnPhone(Date)

    /// He removed the ✓ on the iPhone (tapped by mistake).
    case removedOnPhone(Date)
}

// MARK: - What should happen

enum PrayerEffect: Equatable {
    case notifyStart
    case scheduleAsk(Date, AskReason)
    case cancelAsk
    case startSession
    case stopSession
    case scheduleGrace(Date)
    case cancelGrace
    case ask(AskReason)
    case askDetected(Date)

    /// Saved on the watch, then synced to the iPhone.
    case save(PrayerStatus)
}

// MARK: - Timings

struct FlowSettings: Equatable {
    /// His choice in the iPhone settings: 5, 10, 15, 30 or 60 minutes.
    /// Used for the reminders outside a session. A session has its own rules.
    var reminderInterval: TimeInterval = 10 * 60

    /// Fixed for everyone: it depends on the prayer, not on his preference.
    var graceAfterEnd: TimeInterval = 5 * 60

    var sessionLength: TimeInterval = 60 * 60

    /// During a session he may be praying, so we ask only once: halfway, if nothing was detected.
    var sessionAskAfter: TimeInterval { sessionLength / 2 }

    var lastReminderBeforeEnd: TimeInterval = 30 * 60

    /// Time after the adhan when "بصلي" is offered. A session started inside it runs to its end.
    var sessionWindow: TimeInterval = 30 * 60
}

// MARK: - The flow

struct PrayerFlow {
    let prayer: Prayer

    /// The adhan, as sent by the iPhone.
    let windowStart: Date

    /// When this prayer's time ends, as sent by the iPhone.
    let windowEnd: Date

    let settings: FlowSettings
    private(set) var phase: PrayerPhase = .upcoming

    init(prayer: Prayer, windowStart: Date, windowEnd: Date, settings: FlowSettings = FlowSettings()) {
        self.prayer = prayer
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.settings = settings
    }

    /// Puts back a ✓ that was saved earlier (after the app restarts).
    mutating func restoreCompleted(at date: Date, source: CompletionSource) {
        phase = .completed(at: date, source: source)
    }

    var isFinal: Bool {
        switch phase {
        case .completed, .notConfirmed: true
        default: false
        }
    }

    var inSession: Bool {
        switch phase {
        case .tracking, .grace, .confirmingDetection, .askingInSession: true
        default: false
        }
    }

    /// When PrayerViewModel should send `.askTime`, if anything is waiting.
    var nextAskTime: Date? {
        switch phase {
        case .due(let next, _) where next != .distantFuture: next
        case .tracking(_, let next) where next != .distantFuture: next
        // "بصلي" goes away when the window closes, even before his interval.
        case .asking(.prayerTime, let until): min(until, sessionWindowEnd)
        case .askingInSession(_, let until), .asking(_, let until): until
        default: nil
        }
    }

    var lastReminderTime: Date {
        windowEnd.addingTimeInterval(-settings.lastReminderBeforeEnd)
    }

    var sessionWindowEnd: Date {
        windowStart.addingTimeInterval(settings.sessionWindow)
    }

    /// "بصلي" is offered only inside the session window, and not during a session.
    func canStartSession(at date: Date) -> Bool {
        switch phase {
        case .due, .asking: windowStart <= date && date < sessionWindowEnd
        default: false
        }
    }

    @discardableResult
    mutating func handle(_ event: PrayerEvent) -> [PrayerEffect] {

        // Saved on the iPhone: counts at any time, even after "not confirmed".
        // If it's already ✓, the first one stays.
        if case .savedOnPhone(let date) = event {
            if case .completed = phase { return [] }
            return complete(at: date, .fromPhone, save: false)
        }

        // The ✓ was removed on the iPhone: remind him again, or "not confirmed" if the time is over.
        if case .removedOnPhone(let date) = event {
            guard case .completed = phase else { return [] }
            return date < windowEnd ? waitForNextReminder(from: date) : notConfirmed()
        }

        // "Yes" on a notification still on screen after the time ended counts too.
        if case .answer(yes: true, let date) = event, case .notConfirmed = phase {
            return complete(at: date, .confirmedByUser)
        }

        // Tapping a "not confirmed" prayer on the home screen asks again,
        // in case he remembers later that he prayed. "No" leaves it as it was.
        if case .tappedInToday = event, case .notConfirmed = phase {
            phase = .askingAfterTime(.tappedInToday)
            return [.ask(.tappedInToday)]
        }

        // The next prayer doesn't wait: anything still open becomes "not confirmed".
        if case .nextPrayerStarted = event {
            guard !isFinal else { return [] }
            // A question after the time ended waits for his answer. The end of a prayer's
            // time is usually the next adhan, so without this the question is never seen.
            if case .askingAfterTime = phase { return [] }
            return notConfirmed()
        }

        if case .windowEnded = event {
            guard !isFinal else { return [] }

            // In a session: stop it and ask once more.
            if inSession {
                phase = .askingAfterTime(.sessionEnded)
                return [.stopSession, .cancelGrace, .cancelAsk, .ask(.sessionEnded)]
            }
            // Already asking after the time: wait for his answer.
            if case .askingAfterTime = phase { return [] }

            return notConfirmed()
        }

        guard !isFinal else { return [] }

        // "Yes, I prayed" always counts, even from an older notification he taps late.
        // Without this, a "yes" that arrives while the flow isn't asking is lost.
        // Not before the adhan: a notification left over from yesterday would count for today.
        if case .answer(yes: true, let date) = event, phase != .upcoming {
            if case .confirmingDetection(let at, _) = phase {
                return complete(at: at, .detectedConfirmed)
            }
            return complete(at: date, .confirmedByUser)
        }

        switch (phase, event) {

        // MARK: Adhan

        // The adhan is the first "بصلي / ذكرني لاحقًا". Ignoring it counts as "later".
        case (.upcoming, .adhan(let date)):
            phase = .asking(.prayerTime, until: afterInterval(date))
            return [.notifyStart] + scheduleEffect(nextReminder(after: date))

        // MARK: Session

        // "I'm praying": only inside the session window.
        case (.due, .tappedStart(let date)), (.asking, .tappedStart(let date)):
            guard canStartSession(at: date) else { return [] }
            phase = .tracking(since: date, nextAsk: sessionAsk(since: date, after: date))
            return [.cancelAsk, .startSession]

        // Half the session passed and no prayer was detected: ask once.
        // A detected prayer moves the flow to `.grace`, so this never comes in the middle of one.
        case (.tracking(let since, _), .askTime(let date)):
            phase = .askingInSession(since: since, until: afterInterval(date))
            return [.ask(.duringSession)]

        // No answer: back to the session quietly, without buzzing him again.
        case (.askingInSession(let since, _), .askTime(let date)):
            phase = .tracking(since: since, nextAsk: sessionAsk(since: since, after: date))
            return []

        case (.askingInSession(let since, _), .answer(let yes, let date)):
            if yes { return complete(at: date, .confirmedByUser) }
            phase = .tracking(since: since, nextAsk: sessionAsk(since: since, after: date))
            return []

        // Tapped the ring: ask now. "Yes" saves and closes the session, "no" keeps it running.
        case (.tracking(let since, _), .tappedSession(let date)):
            phase = .askingInSession(since: since, until: afterInterval(date))
            return [.ask(.duringSession)]

        // The model already saw a prayer: skip the rest of the wait and confirm it,
        // because he tapped the ring or walked away. Walking before a prayer is seen means nothing.
        case (.grace(let end, let since), .tappedSession),
             (.grace(let end, let since), .walkingDetected):
            phase = .confirmingDetection(at: end, since: since)
            return [.cancelGrace, .askDetected(end)]

        // Detected → wait 5 min, or until he walks away → ask. Another prayer restarts the wait.
        case (.tracking(let since, _), .liveEndDetected(let date)),
             (.askingInSession(let since, _), .liveEndDetected(let date)),
             (.grace(_, let since), .liveEndDetected(let date)):
            phase = .grace(detectedEnd: date, since: since)
            return [.scheduleGrace(date.addingTimeInterval(settings.graceAfterEnd))]

        case (.grace(let end, let since), .graceElapsed(let moreMotion, let date)):
            // Still praying (a long prayer, or sunnah after the fard): wait again,
            // so he's never buzzed in the middle of a prayer.
            if moreMotion {
                phase = .grace(detectedEnd: date, since: since)
                return [.scheduleGrace(date.addingTimeInterval(settings.graceAfterEnd))]
            }
            phase = .confirmingDetection(at: end, since: since)
            return [.askDetected(end)]

        // ✓ keeps the time the model saw the prayer end.
        case (.confirmingDetection(let at, let since), .answer(let yes, let date)):
            if yes { return complete(at: at, .detectedConfirmed) }
            phase = .tracking(since: since, nextAsk: sessionAsk(since: since, after: date))
            return []

        // The hour is over, nothing saved. Reminders come back if he doesn't answer.
        case (.tracking, .sessionEnded(let date)), (.askingInSession, .sessionEnded(let date)),
             (.grace, .sessionEnded(let date)), (.confirmingDetection, .sessionEnded(let date)):
            phase = .asking(.sessionEnded, until: afterInterval(date))
            return [.stopSession, .cancelGrace, .ask(.sessionEnded)] + scheduleEffect(nextReminder(after: date))

        // MARK: Reminders (no session)

        case (.due, .remindLater(let date)), (.asking(.prayerTime, _), .remindLater(let date)):
            return waitForNextReminder(from: date)

        case (.due(_, let reason), .askTime(let date)):
            // A "حان وقت" that comes after the window is a "did you pray?" instead.
            let asked = reason == .prayerTime ? reminderReason(at: date) : reason
            phase = .asking(asked, until: afterInterval(date))
            return [.ask(asked)]

        // In the window he can still start, so show "بصلي / ذكرني لاحقًا".
        case (.due, .tappedInToday(let date)):
            let asked: AskReason = canStartSession(at: date) ? .prayerTime : .tappedInToday
            phase = .asking(asked, until: afterInterval(date))
            return [.cancelAsk, .ask(asked)]

        case (.asking(let reason, _), .answer(let yes, let date)):
            if yes { return complete(at: date, .confirmedByUser) }
            return saidNo(to: reason, at: date)

        // No answer counts as "no", counted from when we asked,
        // so an ignored reminder still comes back every interval.
        case (.asking(let reason, let until), .askTime):
            return saidNo(to: reason, at: until.addingTimeInterval(-settings.reminderInterval))

        // MARK: After the time ended

        case (.askingAfterTime, .answer(let yes, let date)):
            if yes { return complete(at: date, .confirmedByUser) }
            return notConfirmed()

        default:
            return []
        }
    }

    // MARK: - Reminders planned ahead

    /// Every reminder still to come if he never answers: `first`, then the same rule as
    /// `waitForNextReminder`. They are all scheduled at once, so they still come while
    /// watchOS keeps the app asleep (background refresh is rationed and can be late).
    /// `limit` + the last one = 11 per prayer, so the five prayers with their adhans stay under 64.
    func reminderPlan(first: Date, reason: AskReason, limit: Int = 10) -> [(date: Date, reason: AskReason)] {
        var plan: [(date: Date, reason: AskReason)] = [(first, reason)]
        guard reason != .last, settings.reminderInterval > 0 else { return plan }

        var date = first
        while plan.count < limit, let next = nextReminder(after: date) {
            plan.append(next)
            if next.reason == .last { return plan }
            date = next.date
        }
        // Too many to schedule (watchOS keeps 64 at most): always keep the last one.
        if plan.last?.reason != .last, date < lastReminderTime { plan.append((lastReminderTime, .last)) }
        return plan
    }

    /// Everything to schedule before the adhan, so the reminders come even if the app is never opened.
    var plannedFromAdhan: [(date: Date, reason: AskReason)] {
        guard let first = nextReminder(after: windowStart) else { return [] }
        return reminderPlan(first: first.date, reason: first.reason)
    }

    /// What should be waiting in Notification Center now, from the phase.
    /// Used to put the reminders back after clearing them all.
    var pendingPlan: [(date: Date, reason: AskReason)] {
        switch phase {
        case .upcoming:
            return plannedFromAdhan
        case .due(let next, let reason) where next != .distantFuture:
            return reminderPlan(first: next, reason: reason)
        case .asking(_, let until):
            let asked = until.addingTimeInterval(-settings.reminderInterval)
            guard let next = nextReminder(after: asked) else { return [] }
            return reminderPlan(first: next.date, reason: next.reason)
        default:
            // In a session, waiting for an answer after the time, or final: nothing waits.
            return []
        }
    }

    // MARK: - Helpers

    private func afterInterval(_ date: Date) -> Date {
        date.addingTimeInterval(settings.reminderInterval)
    }

    /// The one question of a session that found no prayer, or never if halfway has passed.
    private func sessionAsk(since start: Date, after date: Date) -> Date {
        let halfway = start.addingTimeInterval(settings.sessionAskAfter)
        return date < halfway ? halfway : .distantFuture
    }

    private func reminderReason(at date: Date) -> AskReason {
        date < sessionWindowEnd ? .prayerTime : .reminder
    }

    private func scheduleEffect(_ next: (date: Date, reason: AskReason)?) -> [PrayerEffect] {
        next.map { [.scheduleAsk($0.date, $0.reason)] } ?? []
    }

    /// "No" on the last reminder means no more reminders until the time ends.
    /// For `.prayerTime` it's exactly "remind me later": the next reminder after his interval.
    private mutating func saidNo(to reason: AskReason, at date: Date) -> [PrayerEffect] {
        if reason == .last {
            phase = .due(nextAsk: .distantFuture, reason: .last)
            return []
        }
        return waitForNextReminder(from: date)
    }

    /// Next reminder after his interval. If it would come too close to the last
    /// reminder (less than one interval before it), skip straight to the last one,
    /// so he never gets two questions minutes apart.
    private func nextReminder(after date: Date) -> (date: Date, reason: AskReason)? {
        let next = afterInterval(date)
        let last = lastReminderTime
        if last.timeIntervalSince(next) >= settings.reminderInterval { return (next, reminderReason(at: next)) }
        if date < last { return (last, .last) }
        return nil
    }

    private mutating func waitForNextReminder(from date: Date) -> [PrayerEffect] {
        guard let next = nextReminder(after: date) else {
            phase = .due(nextAsk: .distantFuture, reason: .reminder)
            return [.cancelAsk]
        }
        phase = .due(nextAsk: next.date, reason: next.reason)
        return [.scheduleAsk(next.date, next.reason)]
    }

    private mutating func complete(at date: Date, _ source: CompletionSource, save: Bool = true) -> [PrayerEffect] {
        let stop: [PrayerEffect] = inSession ? [.stopSession, .cancelGrace] : []
        phase = .completed(at: date, source: source)
        return stop + [.cancelAsk] + (save ? [.save(.completed(at: date, source: source))] : [])
    }

    private mutating func notConfirmed() -> [PrayerEffect] {
        let stop: [PrayerEffect] = inSession ? [.stopSession, .cancelGrace] : []
        phase = .notConfirmed
        return stop + [.cancelAsk, .save(.notConfirmed)]
    }
}
